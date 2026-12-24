// Zenix - Mobile Lab (1.15.0): a small crime-empire game in the menu, in the spirit of a TV series about a chemistry
// teacher (an idea only: no name, character, image or text of it). Everything is a game mechanic: the "recipe" is
// three made-up ingredients, a temperature and a time scored against a secret profile, nothing chemical.
//
// Built only on what Zenix already uses and has seen work in game:
//   - vans: the Vehicle Spawner (vehicles::spawnWith), paid from the story wallet (wallet::read / wallet::set);
//   - the back of the van: the ped is put in a rear seat (engine::ped::putInVehicle), the Lab page opens;
//   - buyers: a ped made at a named place (locations::find, game::createPed) with a map blip, paid with wallet::credit;
//   - the police: the wanted level the game raises itself (PLAYER::VI_RAISE_PLAYER_WANTED_LEVEL, as Player does).
// 1.32.0: the back of the van is a room you stand in (camper.cpp), with a station for each job; what you buy comes out of
// your cash, else BuckMe, else it goes on a slate your sales pay back.
// UI fiber (cartel::tick from the main loop, menu callbacks); spawning and pay run on the worker fiber (jobs::post).
#include "kerosene.h"

#include <algorithm>
#include <cmath>
#include <cstdlib>

namespace cartel {
namespace {
using engine::Handle;

// ---- what you own (saved in Kerosene\mobile_lab.ini) --------------------------------------------------------------
struct Van { const char* name; const char* model; int price; };
const Van kVans[] = {
    {"Journey (camper)", "journey", 9000},
    {"Youga XL (camper van)", "yougaxl", 6500},
    {"Taco Van", "taco", 5000},
    {"Boxville (box van)", "boxville", 7500},
};
constexpr int kVanCount = int(sizeof(kVans) / sizeof(kVans[0]));

struct Ingredient { const char* name; int price; };
const Ingredient kIngredients[3] = {{"Cobalt Base", 40}, {"Green Catalyst", 60}, {"Z Stabilizer", 25}};

int g_ownedVan = -1;          // index in kVans, -1 none
int g_stock[3] = {0, 0, 0};   // ingredient units
int g_crystal = 0;            // product units
float g_crystalPurity = 0.f;  // average purity of the product in stock
int g_herb = 0;               // greenhouse harvest units
float g_suspicion = 0.f;      // 0 .. 100: at 100 the police come for the lab
int64_t g_earned = 0;
int g_batches = 0;
std::string g_productName = "Blue Crystal";

// The recipe you set (menu values) and the secret one it is scored against (made once, saved).
int g_a = 5, g_b = 5, g_c = 5, g_temp = 100, g_time = 5;
int g_ia = 0, g_ib = 0, g_ic = 0, g_itemp = 0, g_itime = 0;
float g_bestPurity = 0.f;

// Greenhouse: six pots, each growth 0..100 and water 0..100.
struct Pot { bool planted = false; float growth = 0.f, water = 0.f; };
Pot g_pots[6];
constexpr int kSeedPrice = 50, kHerbPrice = 30, kHerbPerPot = 5;

// Couriers: hired people who take product out and bring the money back (or get caught).
struct Run { bool active = false; int units = 0; float purity = 0.f; double until = 0; };
int g_couriers = 0;
Run g_runs[3];
constexpr int kCourierHire = 750, kCourierUnits = 5;
constexpr double kRunSeconds = 150.0;
int g_packed = 0;             // units packed at the table: they sell for a quarter more
int g_debt = 0;               // bought on credit, paid back by half of what you earn
constexpr int kDebtMax = 25000;
float g_care = 0.f;           // purity won or lost while looking after the batch
double g_askAt = 0, g_askUntil = 0;  // the stove needs you
int g_ask = 0;
// 1.34.0: what the lab has been fitted with, its name in town, special orders, your best recipe.
struct Upgrade { const char* name; const char* desc; int price; };
const Upgrade kUpgrades[] = {
    {"Bigger Cooker", "Batches of 20 units instead of 10, with the same ingredients.", 15000},
    {"Air Filter", "Cooking raises the police's suspicion half as fast.", 10000},
    {"Automatic Stirrer", "The stove looks after itself: it never asks for you, and you keep the purity.", 20000},
    {"Packing Machine", "Every batch comes out already packed: it sells for 25% more.", 12000},
};
enum { kBigCooker = 1, kFilter = 2, kStirrer = 4, kPacker = 8 };
int g_upgrades = 0, g_soldUnits = 0;
int g_ba = 0, g_bb = 0, g_bc = 0, g_btemp = 0, g_btime = 0;  // the recipe of your best batch
int g_orderPurity = 0;        // a special order: the least purity they take (0: an ordinary buyer)
uint32_t g_anim = 0;
double g_animUntil = 0, g_packUntil = 0;

// ---- this session -------------------------------------------------------------------------------------------------
Vehicle g_van;
int g_vanBlip = 0;
bool g_cooking = false;
double g_cookDone = 0, g_cookLeft = 0;  // seconds of cooking left (it pauses when you leave or drive)
bool g_paused = false;
int g_labMenu = -1;

Ped g_buyer;
int g_buyerBlip = 0;
Vector3 g_buyerSite{};
std::string g_buyerPlace;
bool g_buyerWanted = false, g_buyerSpawning = false;
int g_buyerWants = 0;
double g_nextTick = 0, g_lastTick = 0;
bool g_loaded = false;

std::wstring iniPath() { return util::dataDir() + L"mobile_lab.ini"; }

void save() {
    util::Ini ini;
    ini.load(iniPath());
    ini.seti("van", g_ownedVan);
    for (int i = 0; i < 3; ++i) ini.seti(util::fmt("stock%d", i), g_stock[i]);
    ini.seti("crystal", g_crystal);
    ini.setf("crystal_purity", g_crystalPurity);
    ini.seti("herb", g_herb);
    ini.seti("packed", g_packed);
    ini.seti("debt", g_debt);
    ini.setf("suspicion", g_suspicion);
    ini.set("earned", std::to_string((long long)g_earned));
    ini.seti("batches", g_batches);
    ini.set("product_name", g_productName);
    ini.seti("a", g_a); ini.seti("b", g_b); ini.seti("c", g_c); ini.seti("temp", g_temp); ini.seti("time", g_time);
    ini.seti("ia", g_ia); ini.seti("ib", g_ib); ini.seti("ic", g_ic); ini.seti("itemp", g_itemp); ini.seti("itime", g_itime);
    ini.setf("best_purity", g_bestPurity);
    for (int i = 0; i < 6; ++i) {
        ini.seti(util::fmt("pot%d", i), g_pots[i].planted ? 1 : 0);
        ini.setf(util::fmt("pot%d_growth", i), g_pots[i].growth);
        ini.setf(util::fmt("pot%d_water", i), g_pots[i].water);
    }
    ini.seti("couriers", g_couriers);
    ini.seti("upgrades", g_upgrades);
    ini.seti("sold_units", g_soldUnits);
    ini.seti("ba", g_ba); ini.seti("bb", g_bb); ini.seti("bc", g_bc); ini.seti("btemp", g_btemp); ini.seti("btime", g_btime);
    ini.saveSoon(iniPath(), "# Zenix Mobile Lab (written by the menu; safe to edit while the game is closed)\n");
}

void load() {
    if (g_loaded) return;
    g_loaded = true;
    util::Ini ini;
    if (ini.load(iniPath())) {
        g_ownedVan = std::max(-1, std::min(kVanCount - 1, ini.geti("van", -1)));
        for (int i = 0; i < 3; ++i) g_stock[i] = std::max(0, ini.geti(util::fmt("stock%d", i), 0));
        g_crystal = std::max(0, ini.geti("crystal", 0));
        g_crystalPurity = ini.getf("crystal_purity", 0.f);
        g_herb = std::max(0, ini.geti("herb", 0));
        g_packed = std::max(0, std::min(g_crystal, ini.geti("packed", 0)));
        g_debt = std::max(0, std::min(kDebtMax, ini.geti("debt", 0)));
        g_suspicion = std::max(0.f, std::min(100.f, ini.getf("suspicion", 0.f)));
        g_earned = std::atoll(ini.get("earned", "0").c_str());
        g_batches = ini.geti("batches", 0);
        g_productName = ini.get("product_name", g_productName);
        g_a = ini.geti("a", g_a); g_b = ini.geti("b", g_b); g_c = ini.geti("c", g_c);
        g_temp = ini.geti("temp", g_temp); g_time = ini.geti("time", g_time);
        g_ia = ini.geti("ia", 0); g_ib = ini.geti("ib", 0); g_ic = ini.geti("ic", 0);
        g_itemp = ini.geti("itemp", 0); g_itime = ini.geti("itime", 0);
        g_bestPurity = ini.getf("best_purity", 0.f);
        for (int i = 0; i < 6; ++i) {
            g_pots[i].planted = ini.geti(util::fmt("pot%d", i), 0) != 0;
            g_pots[i].growth = ini.getf(util::fmt("pot%d_growth", i), 0.f);
            g_pots[i].water = ini.getf(util::fmt("pot%d_water", i), 0.f);
        }
        g_couriers = std::max(0, std::min(3, ini.geti("couriers", 0)));
        g_upgrades = ini.geti("upgrades", 0) & 15;
        g_soldUnits = std::max(0, ini.geti("sold_units", 0));
        g_ba = std::clamp(ini.geti("ba", 0), 0, 9); g_bb = std::clamp(ini.geti("bb", 0), 0, 9); g_bc = std::clamp(ini.geti("bc", 0), 0, 9);
        g_btemp = std::clamp(ini.geti("btemp", 0), 0, 140); g_btime = std::clamp(ini.geti("btime", 0), 0, 10);
    }
    if (g_ia < 1 || g_ib < 1 || g_ic < 1 || g_itemp < 60 || g_itime < 1) {
        // Your own secret recipe: found by trying, with the hints each batch gives.
        g_ia = 1 + rand() % 9; g_ib = 1 + rand() % 9; g_ic = 1 + rand() % 9;
        g_itemp = 60 + 5 * (rand() % 17);  // 60 .. 140
        g_itime = 3 + rand() % 6;          // 3 .. 8
        save();
    }
}

bool alive(const Ped& p) { return game::exists(p) && !PED::IS_PED_DEAD_OR_DYING(p, TRUE); }
Vector3 myPos() { return game::coords(game::me()); }
void dropBlip(int& b) { if (b) engine::blips::remove(b); }

struct Fame { const char* name; int units; };
const Fame kFame[] = {{"Unknown", 0}, {"Heard of", 30}, {"Known in town", 100}, {"Respected", 250}, {"Legend", 600}};
int fame() {
    int f = 0;
    while (f + 1 < 5 && g_soldUnits >= kFame[f + 1].units) ++f;
    return f;
}
int unitPrice(float purity) { return (20 + int(purity * 0.8f)) * (100 + fame() * 8) / 100; }  // $20 .. $99 a unit, up to a third more with your name
void sold(int units) {
    const int before = fame();
    g_soldUnits += units;
    if (fame() > before) util::notify("Your reputation: %s. Everyone pays %d%% more", i18n::tr(kFame[fame()].name).c_str(), fame() * 8);
}

// Your cash when it covers it, else BuckMe (the game keeps at least $1 in either), else the slate: a purchase always buys.
bool pay(int amount, const char* what) {
    const std::string name = i18n::tr(what);
    for (const wallet::Bucket b : {wallet::Bucket::Wallet, wallet::Bucket::Bank}) {
        int64_t have = 0;
        const wallet::Result r = wallet::readBucket(b, &have);
        if (r != wallet::Result::Ok || have <= amount) {
            util::log("mobile lab: %s for $%d: %s has %lld (%s)", what, amount, b == wallet::Bucket::Wallet ? "cash" : "BuckMe", (long long)have, wallet::text(r));
            continue;
        }
        const wallet::Result s = wallet::set(have - amount, nullptr, nullptr, b);
        if (s == wallet::Result::Ok) return true;
        util::log("mobile lab: %s: payment refused: %s", what, wallet::text(s));
    }
    if (g_debt + amount > kDebtMax) {
        util::notify("Your slate is full ($%d): sell some product first", g_debt);
        return false;
    }
    g_debt += amount;
    save();
    util::notify("%s: on your slate. You owe $%d, half of each sale pays it back", name.c_str(), g_debt);
    return true;
}

void earn(int64_t amount, const char* why) {
    if (amount <= 0) return;
    g_earned += amount;
    if (g_debt > 0) {
        const int back = int(std::min<int64_t>(g_debt, (amount + 1) / 2));
        g_debt -= back;
        amount -= back;
        util::notify("$%d paid back, you still owe $%d", back, g_debt);
    }
    save();
    if (amount <= 0) return;
    std::string unavailable;
    if (!wallet::creditSupported(&unavailable)) return util::notify("Earned $%lld, but cash is unavailable: %s", (long long)amount, unavailable.c_str());
    const std::string label = why;
    jobs::post("Mobile Lab pay", [amount, label] {
        const wallet::Result r = wallet::credit(game::me(), amount);
        if (r == wallet::Result::Ok) util::notify("+$%lld (%s)", (long long)amount, i18n::tr(label).c_str());
        else util::notify("The money could not be added: %s", wallet::text(r));
    });
}

void addSuspicion(float v) { g_suspicion = std::max(0.f, std::min(100.f, g_suspicion + v)); }

void callPolice(int stars, const char* why) {
    const Ped me = game::me();
    if (!game::exists(me)) return;
    if (engine::world::wantedLevel() < stars) PLAYER::VI_RAISE_PLAYER_WANTED_LEVEL(me, stars);
    util::notify("%s: %d wanted stars", i18n::tr(why).c_str(), stars);
}

// ---- the van ------------------------------------------------------------------------------------------------------
bool vanHere() { return game::exists(g_van) && !ENTITY::IS_ENTITY_DEAD(g_van); }

void markVan() {
    dropBlip(g_vanBlip);
    if (!vanHere() || !engine::blips::available()) return;
    g_vanBlip = engine::blips::addAt(toVec3(game::coords(g_van)), util::joaat("blip_style_friendly"));
    if (!g_vanBlip) return;
    engine::blips::setIcon(g_vanBlip, util::joaat("blip_car"));
    engine::blips::attach(g_vanBlip, toHandle(g_van));
}

void spawnVan(int idx, bool buying) {
    const Van van = kVans[idx];
    const uint64_t key = util::modelKey(van.model);
    if (!key) return;
    if (camper::inside() || camper::building()) return util::notify("Get out of the van first");
    if (vanHere() && game::spawnedByKerosene(g_van)) { Entity e = g_van; game::deleteEntity(e); }
    dropBlip(g_vanBlip);
    vehicles::spawnWith(key, van.name, "", [idx, buying](const Vehicle& v) {
        if (buying && !pay(kVans[idx].price, kVans[idx].name)) {
            Entity e = v;
            game::deleteEntity(e);
            return;
        }
        g_van = v;
        ENTITY::SET_ENTITY_AS_MISSION_ENTITY(g_van, TRUE, TRUE);
        if (buying) { g_ownedVan = idx; save(); }
        markVan();
        util::notify(buying ? "Bought: %s. Walk to its back door and press E (Right on the d-pad) to go in"
                            : "%s is here (green on the map)", kVans[idx].name);
    });
}

bool inBack() { return vanHere() && camper::inside(); }

void act(uint32_t scenario, double seconds) {  // the character works with their hands for a while
    g_anim = scenario;
    g_animUntil = util::now() + seconds;
    anims::playOn(game::me(), scenario);
}
void useSpot(camper::Spot s);
void goInBack() {
    if (!vanHere()) return util::notify("No lab van here: buy one (Vehicle Dealer) or call yours (Bring My Van)");
    if (camper::inside()) return util::notify("You're in the lab already");
    if (camper::building()) return;
    const Ped me = game::me();
    if (engine::ped::inAnyVehicle(toHandle(me))) return util::notify("Get out of the vehicle, then go in by the back");
    if (game::dist(myPos(), game::coords(g_van)) > 8.f) return util::notify("Walk to the back of your van (within 7 m)");
    if (ENTITY::GET_ENTITY_SPEED(g_van) > 1.f) return util::notify("Stop the van first");
    ui::close();
    camper::enter(g_van, useSpot);
}
void leaveBack() {
    if (!camper::inside()) return util::notify("You're not in the back of the van");
    camper::leave();
}

// ---- cooking ------------------------------------------------------------------------------------------------------
float purityOf(int a, int b, int c, int temp, int time) {
    const float off = 6.f * (std::abs(a - g_ia) + std::abs(b - g_ib) + std::abs(c - g_ic)) +
                      3.f * (std::abs(temp - g_itemp) / 5.f) + 5.f * std::abs(time - g_itime);
    return std::max(5.f, std::min(99.f, 100.f - off));
}

void startCook() {
    if (!inBack()) return util::notify("Cook in the back of your van: Lab > Go in the Back");
    if (g_cooking) return util::notify("A batch is already cooking");
    if (g_stock[0] < g_a || g_stock[1] < g_b || g_stock[2] < g_c)
        return util::notify("Not enough ingredients for this recipe: buy them in the Supplier app");
    g_stock[0] -= g_a; g_stock[1] -= g_b; g_stock[2] -= g_c;
    g_cooking = true;
    g_paused = false;
    act(0x254CE80Au, 4.0);
    g_care = 0.f;
    g_ask = 0;
    g_askAt = util::now() + 7.0;
    g_cookLeft = 20.0 + 10.0 * g_time;  // 30 s .. 120 s of play
    save();
    util::notify("Cooking %s: %d s. Stay by the stove: it will need you", g_productName.c_str(), int(g_cookLeft));
}

void finishCook() {
    g_cooking = false;
    const float purity = std::max(5.f, std::min(99.f, purityOf(g_a, g_b, g_c, g_temp, g_time) + g_care));
    const int kBatch = g_upgrades & kBigCooker ? 20 : 10;
    g_crystalPurity = g_crystal + kBatch > 0 ? (g_crystalPurity * g_crystal + purity * kBatch) / float(g_crystal + kBatch) : purity;
    g_crystal += kBatch;
    ++g_batches;
    if (g_upgrades & kPacker) g_packed = g_crystal;
    if (purity >= g_bestPurity || !g_btemp) { g_ba = g_a; g_bb = g_b; g_bc = g_c; g_btemp = g_temp; g_btime = g_time; }
    g_bestPurity = std::max(g_bestPurity, purity);
    // A hint, as a cook would get from the batch: the largest miss.
    const char* hint = "perfect, nothing to change";
    float worst = 0.f;
    auto check = [&](float miss, const char* text) { if (miss > worst) { worst = miss; hint = text; } };
    check(3.f * std::abs(g_temp - g_itemp) / 5.f, g_temp > g_itemp ? "too hot" : "too cold");
    check(5.f * std::abs(g_time - g_itime), g_time > g_itime ? "cooked too long" : "not cooked long enough");
    check(6.f * std::abs(g_a - g_ia), g_a > g_ia ? "too much Cobalt Base" : "not enough Cobalt Base");
    check(6.f * std::abs(g_b - g_ib), g_b > g_ib ? "too much Green Catalyst" : "not enough Green Catalyst");
    check(6.f * std::abs(g_c - g_ic), g_c > g_ic ? "too much Z Stabilizer" : "not enough Z Stabilizer");
    save();
    util::notify("Batch ready: %d units of %s, %d%% pure ($%d a unit). Hint: %s", kBatch, g_productName.c_str(), int(purity), unitPrice(purity),
                 i18n::tr(hint).c_str());
}

void raid() {
    const int lost = g_cooking ? 10 : 0;
    g_cooking = false;
    g_suspicion = 50.f;
    save();
    camper::leave();  // outside, where they come for you
    callPolice(3, lost ? "Someone reported a chemical smell: the police are coming for the lab, the batch is lost"
                       : "Someone reported the lab: the police are coming");
}

// While it cooks, the stove asks for something now and then: answered in time, the batch gains; missed, it loses.
const char* const kAsks[] = {"The mix is boiling over: turn it down!", "It sticks to the bottom: stir!", "Smoke! Open the hood!"};
void tickAsk(double now) {
    if (g_upgrades & kStirrer) return;
    if (g_ask) {
        if (now < g_askUntil) return;
        g_ask = 0;
        g_care -= 4.f;
        addSuspicion(4.f);
        g_askAt = now + 8.0 + rand() % 6;
        return util::notify("Too late: the batch loses purity");
    }
    if (now < g_askAt || g_cookLeft < 8.0) return;
    g_ask = 1 + rand() % 3;
    g_askUntil = now + 6.0;
    util::toast("%s", i18n::tr(kAsks[g_ask - 1]).c_str());
}
bool answerStove() {
    if (!g_ask) return false;
    g_ask = 0;
    g_care = std::min(8.f, g_care + 2.f);
    g_askAt = util::now() + 8.0 + rand() % 6;
    act(0x254CE80Au, 2.5);  // the game's own "busy at a table"
    util::notify("Well done: +2%% purity");
    return true;
}

// ---- greenhouse ---------------------------------------------------------------------------------------------------
void tickPots(float dt) {
    for (Pot& p : g_pots) {
        if (!p.planted) continue;
        if (p.water > 0.f) {
            p.growth = std::min(100.f, p.growth + dt * (100.f / 600.f));  // 10 minutes of play, watered
            p.water = std::max(0.f, p.water - dt * (100.f / 240.f));      // a full can lasts 4 minutes
        }
    }
}

// ---- buyers -------------------------------------------------------------------------------------------------------
void clearBuyer(bool notify, const char* why = nullptr) {
    dropBlip(g_buyerBlip);
    if (alive(g_buyer)) {
        engine::ped::clearTasks(toHandle(g_buyer), false);
        ENTITY::SET_ENTITY_AS_MISSION_ENTITY(g_buyer, FALSE, TRUE);
    }
    g_buyer = Ped{};
    g_buyerWanted = g_buyerSpawning = false;
    g_orderPurity = 0;
    if (notify && why) util::notify("Deal %s", i18n::tr(why).c_str());
}

void findBuyer(bool special = false) {
    if (g_buyerWanted) return util::notify("A buyer is already waiting for you (yellow on the map)");
    if (special && g_batches < 1) return util::notify("Nobody knows your product yet: cook a first batch");
    if (!special && g_crystal <= 0 && g_herb <= 0) return util::notify("Nothing to sell: cook a batch or harvest the greenhouse");
    const Vector3 at = myPos();
    std::vector<locations::Place> spots;
    for (const locations::Place& p : locations::find("", at, 120)) {
        const float d = game::dist(p.pos, at);
        if (d >= 200.f && d <= 1500.f) spots.push_back(p);
    }
    if (spots.empty()) return util::notify("No buyer within 1.5 km: move to another district");
    const locations::Place& p = spots[size_t(rand()) % spots.size()];
    g_buyerSite = p.pos;
    g_buyerPlace = p.name;
    g_buyerWanted = true;
    g_buyerWants = special ? 10 + 5 * (rand() % 3) : 3 + rand() % 6;
    g_orderPurity = special ? std::clamp(int(g_bestPurity) - 5 * (rand() % 4), 30, 95) : 0;
    dropBlip(g_buyerBlip);
    if (engine::blips::available()) {
        g_buyerBlip = engine::blips::addAt(toVec3(g_buyerSite), util::joaat("blip_style_objective"));
        if (g_buyerBlip) engine::blips::setIcon(g_buyerBlip, util::joaat("blip_objective"));
    }
    if (special) return util::notify("Special order: %d units, at least %d%% pure, at %s, %d m away. They pay double", g_buyerWants, g_orderPurity, p.name.c_str(), int(game::dist(p.pos, at)));
    util::notify("A buyer wants %d units at %s, %d m away (objective on the map)", g_buyerWants, p.name.c_str(), int(game::dist(p.pos, at)));
}

void spawnBuyer() {
    if (!g_buyerWanted || !g_buyerSpawning) return;
    Vector3 pos = g_buyerSite;
    float z = 0.f;
    if (game::groundZ(pos, &z)) pos.z = z + 0.1f; else pos.z += 1.f;
    const char* const models[] = {"a_m_y_aa_criminalinnercity_casual_mixed_low_00", "a_m_y_aa_criminalscammer_casual_mixed_low_00",
                                  "a_m_x_aa_criminalcity_casual_mixed_mid_00"};
    for (const char* name : models) {
        const uint64_t key = util::modelKey(name);
        if (!game::loadModel(key, 8000)) { game::releaseModel(key); continue; }
        Ped p;
        const bool made = game::createPed(key, pos, 0.f, &p);
        game::releaseModel(key);
        if (made && alive(p)) {
            ENTITY::SET_ENTITY_AS_MISSION_ENTITY(p, TRUE, TRUE);
            PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(p, TRUE);
            engine::ped::standStill(toHandle(p));
            g_buyer = p;
            dropBlip(g_buyerBlip);
            if (engine::blips::available()) {
                g_buyerBlip = engine::blips::addAt(toVec3(game::coords(p)), util::joaat("blip_style_objective"));
                if (g_buyerBlip) { engine::blips::setIcon(g_buyerBlip, util::joaat("blip_npc_target")); engine::blips::attach(g_buyerBlip, toHandle(p)); }
            }
            util::notify("The buyer is waiting: walk up to them and use Sell to the Buyer");
            g_buyerSpawning = false;
            return;
        }
    }
    g_buyerSpawning = false;  // try again on the next ticks
}

void sellToBuyer() {
    if (!g_buyerWanted) return util::notify("No buyer: use Find a Buyer first");
    if (!alive(g_buyer)) return util::notify("Get to the meeting point first (objective on the map)");
    if (game::dist(myPos(), game::coords(g_buyer)) > 4.f) return util::notify("Walk up to the buyer (4 m)");
    if (game::vehicle().valid() && game::exists(game::vehicle())) return util::notify("Get out of the vehicle to make the deal");
    if (g_orderPurity > 0) {  // a known customer: no undercover officer, but they check the goods
        if (g_crystal < g_buyerWants) return util::notify("They want %d units: you have %d", g_buyerWants, g_crystal);
        if (int(g_crystalPurity) < g_orderPurity) return util::notify("Not pure enough: %d%%, they want %d%%", int(g_crystalPurity), g_orderPurity);
        const int units = g_buyerWants;
        const int64_t money = int64_t(units) * unitPrice(g_crystalPurity) * 2;
        g_crystal -= units;
        g_packed = std::min(g_packed, g_crystal);
        if (g_crystal == 0) g_crystalPurity = 0.f;
        addSuspicion(6.f);
        clearBuyer(false);
        util::notify("Special order delivered: %d units at double price", units);
        sold(units);
        return earn(money, "a special order");
    }
    // An undercover officer: more likely when the police already suspect you.
    if (rand() % 100 < 5 + int(g_suspicion / 3.f)) {
        const Ped cop = g_buyer;
        clearBuyer(false);
        if (alive(cop)) engine::ped::fight(toHandle(cop), toHandle(game::me()));
        addSuspicion(15.f);
        save();
        return callPolice(2, "It was an undercover cop");
    }
    int units = 0;
    int64_t money = 0;
    if (g_crystal > 0) {
        units = std::min(g_crystal, g_buyerWants);
        const int bags = std::min(units, g_packed);
        g_crystal -= units;
        g_packed -= bags;
        money = int64_t(units) * unitPrice(g_crystalPurity) + int64_t(bags) * unitPrice(g_crystalPurity) / 4;
        if (g_crystal == 0) g_crystalPurity = 0.f;
    } else {
        units = std::min(g_herb, g_buyerWants);
        g_herb -= units;
        money = int64_t(units) * kHerbPrice;
    }
    addSuspicion(4.f);
    clearBuyer(false);
    util::notify("Sold %d units", units);
    sold(units);
    earn(money, "a deal");
}

// ---- 1.34.0: a word with someone --------------------------------------------------------------------------------------
constexpr int kBribe = 2500;
void bribe() {
    if (g_suspicion < 10.f) return util::notify("The police have nothing on you: keep your money");
    if (!pay(kBribe, "a bribe")) return;
    if (rand() % 100 < 15) {
        addSuspicion(12.f);
        util::notify("They took the money and wrote down your name: suspicion %d%%", int(g_suspicion));
    } else {
        addSuspicion(-45.f);
        util::notify("The file got lost: suspicion %d%%", int(g_suspicion));
    }
    save();
}
void bestRecipe() {
    if (!g_btemp) return util::notify("No batch cooked since this version: your best recipe is kept from the next one");
    g_a = std::max(1, g_ba); g_b = std::max(1, g_bb); g_c = std::max(1, g_bc); g_temp = std::max(60, g_btemp); g_time = std::max(1, g_btime);
    save();
    util::notify("Recipe of your best batch: %d / %d / %d, %d C, %d", g_a, g_b, g_c, g_temp, g_time);
}
int buildUpgrades() {
    const int id = ui::create("Upgrades", "mobile_lab_upgrades");
    ui::get(id).rebuild = [](ui::Menu& m) {
        for (int i = 0; i < 4; ++i)
            m.action(kUpgrades[i].name, kUpgrades[i].desc, [i] {
                 if (g_ownedVan < 0) return util::notify("You don't own a lab van yet");
                 if (g_upgrades & (1 << i)) return util::notify("Fitted already");
                 if (!pay(kUpgrades[i].price, kUpgrades[i].name)) return;
                 g_upgrades |= 1 << i;
                 save();
                 util::notify("Fitted: %s", i18n::tr(kUpgrades[i].name).c_str());
                 ui::refresh();
             }).val([i] { return g_upgrades & (1 << i) ? i18n::tr("Fitted") : util::fmt("$%d", kUpgrades[i].price); });
    };
    ui::get(id).newIn = "1.34.0";
    return id;
}

// ---- couriers -----------------------------------------------------------------------------------------------------
void hireCourier() {
    if (g_couriers >= 3) return util::notify("You already have 3 couriers");
    if (!pay(kCourierHire, "a courier")) return;
    ++g_couriers;
    save();
    util::notify("Courier hired (%d of 3). Send them out with product from the Couriers app", g_couriers);
}

void sendCourier() {
    if (g_couriers <= 0) return util::notify("Hire a courier first");
    if (g_crystal < kCourierUnits) return util::notify("A run takes %d units of product", kCourierUnits);
    int busy = 0;
    for (const Run& r : g_runs) busy += r.active ? 1 : 0;
    if (busy >= g_couriers) return util::notify("All your couriers are out");
    for (Run& r : g_runs) {
        if (r.active) continue;
        r.active = true;
        r.units = kCourierUnits;
        r.purity = g_crystalPurity;
        r.until = util::now() + kRunSeconds;
        g_crystal -= kCourierUnits;
        g_packed = std::min(g_packed, g_crystal);
        if (g_crystal == 0) g_crystalPurity = 0.f;
        save();
        return util::notify("A courier left with %d units: back in %d s", kCourierUnits, int(kRunSeconds));
    }
}

void tickRuns(double now) {
    for (Run& r : g_runs) {
        if (!r.active || now < r.until) continue;
        r.active = false;
        if (rand() % 100 < 8 + int(g_suspicion / 4.f)) {
            g_couriers = std::max(0, g_couriers - 1);
            addSuspicion(15.f);
            save();
            util::notify("A courier was arrested: %d units lost, and the police know more about you", r.units);
            continue;
        }
        // Couriers keep a quarter.
        sold(r.units);
        earn(int64_t(r.units) * unitPrice(r.purity) * 3 / 4, "courier run");
    }
}

// ---- the stations of the room -------------------------------------------------------------------------------------
void buySupplies() {  // what the recipe still misses, for two batches
    const int want[3] = {g_a * 2, g_b * 2, g_c * 2};
    int cost = 0;
    for (int i = 0; i < 3; ++i) cost += std::max(0, want[i] - g_stock[i]) * kIngredients[i].price;
    if (!cost) return util::notify("You have enough for two batches: %d / %d / %d", g_stock[0], g_stock[1], g_stock[2]);
    if (!pay(cost, "Supplies")) return;
    for (int i = 0; i < 3; ++i) g_stock[i] = std::max(g_stock[i], want[i]);
    save();
    util::notify("Supplies for two batches: $%d", cost);
}
void potWork() {
    int planted = 0, watered = 0, cut = 0;
    for (Pot& p : g_pots) {
        if (p.planted && p.growth >= 100.f) { p = Pot{}; g_herb += kHerbPerPot; ++cut; }
        if (!p.planted) {
            if (!pay(kSeedPrice, "a seed")) break;
            p = Pot{true, 0.f, 100.f};
            ++planted;
        } else { p.water = 100.f; ++watered; }
    }
    save();
    util::notify("Plants: %d harvested, %d planted, %d watered", cut, planted, watered);
}
void pack() {
    if (g_crystal - g_packed <= 0) return util::notify("Nothing to pack: cook a batch first");
    if (g_packUntil > 0) return;
    g_packUntil = util::now() + 5.0;
    act(0x5AD7D015u, 5.0);  // the game's own "bagging at a table"
}
void useSpot(camper::Spot s) {
    using camper::Spot;
    switch (s) {
        case Spot::Bench: if (g_labMenu >= 0) { ui::open(); ui::push(g_labMenu); } break;
        case Spot::Stove: if (g_cooking) answerStove(); else startCook(); break;
        case Spot::Table: pack(); break;
        case Spot::Shelf: buySupplies(); break;
        case Spot::Plants: potWork(); break;
        case Spot::Door: camper::leave(); break;
        default: break;
    }
}

// ---- menus --------------------------------------------------------------------------------------------------------
int buildDealer() {
    const int id = ui::create("Vehicle Dealer", "mobile_lab_dealer");
    ui::get(id).rebuild = [](ui::Menu& m) {
        for (int i = 0; i < kVanCount; ++i) {
            m.action(util::fmt("%s - $%d", kVans[i].name, kVans[i].price),
                     "Buy this van as your mobile lab, paid from your pocket cash. It appears beside you.", [i] { spawnVan(i, true); });
        }
        m.action("Bring My Van", "The van you bought, here again (free).", [] {
            if (g_ownedVan < 0) return util::notify("You don't own a lab van yet");
            spawnVan(g_ownedVan, false);
        });
    };
    return id;
}

int buildSupplier() {
    const int id = ui::create("Supplier", "mobile_lab_supplier");
    ui::get(id).rebuild = [](ui::Menu& m) {
        for (int i = 0; i < 3; ++i) {
            for (int n : {5, 20}) {
                const int cost = kIngredients[i].price * n;
                m.action(util::fmt("%s x%d - $%d", i18n::tr(kIngredients[i].name).c_str(), n, cost), "Made-up lab ingredient for your recipe.",
                         [i, n, cost] {
                             if (!pay(cost, kIngredients[i].name)) return;
                             g_stock[i] += n;
                             save();
                             util::notify("Bought: %s x%d (in stock: %d)", i18n::tr(kIngredients[i].name).c_str(), n, g_stock[i]);
                             ui::refresh();
                         });
            }
        }
        m.info("In Stock", "Ingredient units you have.", [] {
            return util::fmt("%d / %d / %d", g_stock[0], g_stock[1], g_stock[2]);
        });
    };
    return id;
}

int buildLab() {
    g_labMenu = ui::create("Lab", "mobile_lab_cook");
    ui::get(g_labMenu)
        .action("Go in the Back", "Walk to the back of your van: you stand inside, with a station for each job. E (Right on the d-pad) does the same at its back door.", [] { goInBack(); })
        .action("Leave the Back", "Step out of the van.", [] { leaveBack(); })
        .integer("Cobalt Base", &g_a, 1, 9, 1, "%d", "Units per batch. Your own recipe: find the right amounts.", [] { save(); })
        .integer("Green Catalyst", &g_b, 1, 9, 1, "%d", "Units per batch.", [] { save(); })
        .integer("Z Stabilizer", &g_c, 1, 9, 1, "%d", "Units per batch.", [] { save(); })
        .integer("Temperature", &g_temp, 60, 140, 5, "%d C", "Each batch tells you if it was too hot or too cold.", [] { save(); })
        .integer("Cooking Time", &g_time, 1, 10, 1, "%d", "Longer is not always better.", [] { save(); })
        .action("Name My Product", "The name your product sells under.", [] {
            ui::textInput("Product name", g_productName, [](const std::string& s) { if (!s.empty()) { g_productName = s.substr(0, 32); save(); } });
        })
        .action("Use My Best Recipe", "Sets the recipe back to the one of your purest batch.", [] { bestRecipe(); }).markNew("1.34.0")
        .action("Start Cooking", "Uses the ingredients of the recipe; 10 units a batch (20 with the Bigger Cooker). Parked, in the back of the van.", [] { startCook(); })
        .info("Batch", "Cooking progress.", [] {
            if (!g_cooking) return i18n::tr("Not cooking");
            return util::fmt(i18n::tr(g_paused ? "Paused, %d s left" : "%d s left").c_str(), int(g_cookLeft));
        })
        .info("Best Purity", "Your best batch so far.", [] { return util::fmt("%d%%", int(g_bestPurity)); })
        .info("Police Suspicion", "Cooking near people raises it; at 100% the police raid the lab. It falls slowly.", [] {
            return util::fmt("%d%%", int(g_suspicion));
        });
    return g_labMenu;
}

int buildGreenhouse() {
    const int id = ui::create("Greenhouse", "mobile_lab_greenhouse");
    ui::get(id).rebuild = [](ui::Menu& m) {
        for (int i = 0; i < 6; ++i) {
            const Pot& p = g_pots[i];
            std::string label = !p.planted ? util::fmt(i18n::tr("Pot %d: empty (seed $%d)").c_str(), i + 1, kSeedPrice)
                                : p.growth >= 100.f ? util::fmt(i18n::tr("Pot %d: ready to harvest").c_str(), i + 1)
                                                    : util::fmt(i18n::tr("Pot %d: %d%% grown, water %d%%").c_str(), i + 1, int(p.growth), int(p.water));
            m.action(label, "Empty: plant a seed. Growing: water it (it only grows with water). Ready: harvest 5 units.", [i] {
                Pot& p = g_pots[i];
                if (!p.planted) {
                    if (!pay(kSeedPrice, "a seed")) return;
                    p = Pot{true, 0.f, 100.f};
                    util::notify("Planted in pot %d and watered", i + 1);
                } else if (p.growth >= 100.f) {
                    p = Pot{};
                    g_herb += kHerbPerPot;
                    util::notify("Harvested: %d units (%d in stock)", kHerbPerPot, g_herb);
                } else {
                    p.water = 100.f;
                    util::notify("Pot %d watered", i + 1);
                }
                save();
                ui::refresh();
            });
        }
        m.info("Harvest in Stock", "Units ready to sell ($30 each).", [] { return util::fmt("%d", g_herb); });
    };
    return id;
}

int buildCouriers() {
    const int id = ui::create("Couriers", "mobile_lab_couriers");
    ui::get(id)
        .action(util::fmt("Hire a Courier - $%d", kCourierHire), "Up to 3. They deliver for you and keep a quarter.", [] { hireCourier(); })
        .action("Send a Courier Out", "5 units of product; back with the money after a while, unless the police catch them.", [] { sendCourier(); })
        .info("Couriers", "Hired / out on a run.", [] {
            int busy = 0;
            for (const Run& r : g_runs) busy += r.active ? 1 : 0;
            return util::fmt("%d / %d", g_couriers, busy);
        });
    return id;
}
}  // namespace

// On foot, within reach of the van's back.
bool atBackDoor() {
    if (!vanHere() || camper::inside() || camper::building()) return false;
    static double s_at = 0;
    static bool s_near = false;
    const double now = util::now();
    if (now - s_at < 0.2 && now >= s_at) return s_near;
    s_at = now;
    s_near = !engine::ped::inAnyVehicle(toHandle(game::me())) && ENTITY::GET_ENTITY_SPEED(g_van) < 0.5f &&
             game::dist(myPos(), game::offset(g_van, 0.f, -3.4f, 0.f)) < 2.6f;
    return s_near;
}

int buildMenu() {
    load();
    const int dealer = buildDealer();
    const int supplier = buildSupplier();
    const int lab = buildLab();
    const int greenhouse = buildGreenhouse();
    const int couriers = buildCouriers();
    const int sell = ui::create("Deals", "mobile_lab_deals");
    ui::get(sell)
        .action("Find a Buyer", "A buyer at a place 200 m to 1.5 km away (objective on the map).", [] { findBuyer(); })
        .action("Special Order", "A demanding customer: more units, a minimum purity, and double the price. No undercover police.", [] { findBuyer(true); }).markNew("1.34.0")
        .action("Sell to the Buyer", "Within 4 m of them, on foot. Some buyers are undercover police.", [] { sellToBuyer(); })
        .action("Cancel the Deal", "The buyer leaves.", [] { clearBuyer(true, "cancelled"); });
    const int upgrades = buildUpgrades();
    const int id = ui::create("Mobile Lab", "mobile_lab");
    ui::get(id)
        .link("App: Vehicle Dealer", dealer, "Buy a camper or a van for your lab, or bring yours.")
        .link("App: Supplier", supplier, "Buy the ingredients of your recipe.")
        .link("Lab (Back of the Van)", lab, "Get in the back, set your own recipe, cook.")
        .link("App: Upgrades", upgrades, "A bigger cooker, an air filter, an automatic stirrer, a packing machine.")
        .link("App: Greenhouse", greenhouse, "Six pots to plant, water and harvest (in the app: no 3D plants on this game build).")
        .link("App: Deals", sell, "Find a buyer and sell. The police may be waiting.")
        .link("App: Couriers", couriers, "Pay people to deliver for you.")
        .info("Product", "Units in stock and their purity.", [] {
            return util::fmt("%s: %d (%d%%)", g_productName.c_str(), g_crystal, int(g_crystalPurity));
        })
        .info("Police Suspicion", "At 100% the police raid the lab.", [] { return util::fmt("%d%%", int(g_suspicion)); })
        .action("Bribe an Officer", "$2,500: the file on you usually gets lost (-45% suspicion). Sometimes it goes wrong.", [] { bribe(); }).markNew("1.34.0")
        .info("Reputation", "Grows with every unit sold. Each step, everyone pays 8% more.", [] {
            const int f = fame();
            return f < 4 ? util::fmt("%s, %d / %d", i18n::tr(kFame[f].name).c_str(), g_soldUnits, kFame[f + 1].units) : util::fmt("%s, %d", i18n::tr(kFame[f].name).c_str(), g_soldUnits);
        }).markNew("1.34.0")
        .info("Your Slate", "What you bought on credit. Half of each sale pays it back.", [] { return util::fmt("$%d", g_debt); })
        .info("Earned", "Money the lab has made.", [] { return util::fmt("$%lld", (long long)g_earned); });
    ui::get(id).newIn = "1.15.0";
    return id;
}

void tick(double now) {
    camper::tick(now);
    // ---- the back door: E, or Right on the d-pad ----
    static bool s_pad = false;
    const bool pad = !ui::isOpen() && ui::padHeld(0x0008) && !ui::padHeld(ui::kPadLT) && !ui::padHeld(0x0200);
    const bool press = (pad && !s_pad) || (!ui::isOpen() && ui::keyPressed('E'));
    s_pad = pad;
    if (press && atBackDoor()) goInBack();
    if (g_animUntil > 0 && now >= g_animUntil && camper::inside()) { TASK::CLEAR_PED_TASKS(game::me(), FALSE, FALSE); g_animUntil = 0; }
    if (g_packUntil > 0 && now >= g_packUntil) {
        g_packUntil = 0;
        if (camper::inside()) {
            g_packed = g_crystal;
            save();
            util::notify("Packed: %d units, they sell for 25%% more", g_packed);
        }
    }
    if (now < g_nextTick) return;
    g_nextTick = now + 0.5;
    const float dt = g_lastTick > 0 ? float(std::min(5.0, now - g_lastTick)) : 0.f;
    g_lastTick = now;
    load();

    if (g_cooking) {
        const bool canCook = inBack() && ENTITY::GET_ENTITY_SPEED(g_van) < 1.f;
        if (!vanHere()) { g_cooking = false; util::notify("The van is gone: the batch is lost"); save(); }
        else if (!canCook) {
            if (!g_paused) util::notify("Cooking paused: get back in the back of the van and park");
            g_paused = true;
        } else {
            if (g_paused) util::notify("Cooking again");
            g_paused = false;
            g_cookLeft -= dt;
            tickAsk(now);
            int people = 0;  // around the van, not around the room
            for (const Ped& p : game::nearbyPeds(110.f, 40)) {
                const Vector3 a = game::coords(p), b = game::coords(g_van);
                people += std::hypot(a.x - b.x, a.y - b.y) < 40.f ? 1 : 0;
            }
            addSuspicion(dt * (0.4f + 0.12f * float(people)) * (g_upgrades & kFilter ? 0.5f : 1.f));
            if (g_suspicion >= 100.f) raid();
            else if (g_cookLeft <= 0.0) finishCook();
        }
    } else {
        addSuspicion(-dt * 0.15f);
    }
    tickPots(dt);
    tickRuns(now);

    if (g_buyerWanted) {
        if (!g_buyer.valid()) {
            if (!g_buyerSpawning && game::dist(myPos(), g_buyerSite) <= 90.f) {
                g_buyerSpawning = true;
                if (!jobs::post("Lab buyer", [] { spawnBuyer(); })) g_buyerSpawning = false;
            }
        } else if (!alive(g_buyer)) {
            clearBuyer(true, "off: the buyer is down");
        } else if (game::dist(myPos(), game::coords(g_buyer)) > 600.f) {
            clearBuyer(true, "off: you left");
        }
    }
    if (g_vanBlip && !vanHere()) dropBlip(g_vanBlip);
}

void draw() {
    if (atBackDoor() && !ui::isOpen() && !ui::hidden()) {
        const float a = ui::winAspect();
        ui::rect(0.5f - 0.24f / a, 0.845f, 0.48f / a, 0.044f, 0x0A0713C8);
        ui::text("E   " + i18n::tr("Go into the lab"), 0.5f, 0.868f, 0.019f, 0xFFFFFFFF, 1);
    }
    if (!camper::inside()) return;
    std::string s;
    if (g_ask) s = i18n::tr(kAsks[g_ask - 1]);
    else if (g_cooking) s = util::fmt(i18n::tr("Cooking: %d s left").c_str(), int(g_cookLeft));
    else s = util::fmt(i18n::tr("Stock %d / %d / %d   Product %d (%d packed)").c_str(), g_stock[0], g_stock[1], g_stock[2], g_crystal, g_packed);
    camper::draw(s);
}

void reset() {
    camper::reset();
    clearBuyer(false);
    dropBlip(g_vanBlip);
    g_van = Vehicle{};
    if (g_cooking) { g_cooking = false; save(); }
}
}  // namespace cartel
