// Zenix - Mobile Lab (1.15.0): a small crime-empire game in the menu, in the spirit of a TV series about a chemistry
// teacher (an idea only: no name, character, image or text of it). Everything is a game mechanic: the "recipe" is
// three made-up ingredients, a temperature and a time scored against a secret profile, nothing chemical.
//
// Built only on what Zenix already uses and has seen work in game:
//   - vans: the Vehicle Spawner (vehicles::spawnWith), paid from the story wallet (wallet::read / wallet::set);
//   - the back of the van: the ped is put in a rear seat (engine::ped::putInVehicle), the Lab page opens;
//   - buyers: a ped made at a named place (locations::find, game::createPed) with a map blip, paid with wallet::credit;
//   - the police: the wanted level the game raises itself (PLAYER::VI_RAISE_PLAYER_WANTED_LEVEL, as Player does).
// Not possible on this build, so not pretended: a walk-in interior (the van has seats, not a room) and plants or lab gear
// as 3D objects (GTA VI 1.0.2.1 gives plugins no object-creation native). The greenhouse lives in the app.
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

int unitPrice(float purity) { return 20 + int(purity * 0.8f); }  // $20 .. $99 a unit

// Pocket cash: the game leaves at least $1 in the wallet item, so a price needs one dollar more than itself.
bool pay(int amount, const char* what) {
    int64_t cash = 0;
    const wallet::Result r = wallet::read(&cash);
    if (r != wallet::Result::Ok) { util::notify("Payment impossible: %s", wallet::text(r)); return false; }
    if (cash <= amount) { util::notify("Not enough cash for %s: $%d needed, you have $%lld", i18n::tr(what).c_str(), amount + 1, (long long)cash); return false; }
    const wallet::Result s = wallet::set(cash - amount);
    if (s != wallet::Result::Ok) { util::notify("Payment impossible: %s", wallet::text(s)); return false; }
    return true;
}

void earn(int64_t amount, const char* why) {
    if (amount <= 0) return;
    g_earned += amount;
    save();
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
    if (buying) {
        int64_t cash = 0;
        if (wallet::read(&cash) != wallet::Result::Ok || cash <= van.price)
            return util::notify("Not enough cash for %s: $%d needed, you have $%lld", van.name, van.price + 1, (long long)cash);
    }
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
        util::notify(buying ? "Bought: %s. Your lab van is on the map (green). Lab > Go in the Back to cook"
                            : "%s is here (green on the map)", kVans[idx].name);
    });
}

bool inBack() {
    if (!vanHere()) return false;
    const Ped me = game::me();
    if (!(toEntity(engine::ped::vehicleUsing(toHandle(me))) == g_van && engine::ped::inAnyVehicle(toHandle(me)))) return false;
    return !game::driverSeat();
}

void goInBack() {
    if (!vanHere()) return util::notify("No lab van here: buy one (Vehicle Dealer) or call yours (Bring My Van)");
    if (inBack()) { if (g_labMenu >= 0) ui::push(g_labMenu); return; }
    const Ped me = game::me();
    const bool inside = (toEntity(engine::ped::vehicleUsing(toHandle(me))) == g_van && engine::ped::inAnyVehicle(toHandle(me)));
    if (!inside && game::dist(myPos(), game::coords(g_van)) > 7.f) return util::notify("Walk to the back of your van (within 7 m)");
    if (ENTITY::GET_ENTITY_SPEED(g_van) > 1.f) return util::notify("Stop the van first");
    // Rear seats first (1, 2), then the passenger seat: the van's back is where its rear seats are.
    for (int seat : {1, 2, 0}) {
        if (!engine::vehicle::seatFree(toHandle(g_van), seat)) continue;
        if (engine::ped::putInVehicle(toHandle(me), toHandle(g_van), seat)) {
            util::notify("In the back of the van. Set your recipe and start cooking (Lab)");
            if (g_labMenu >= 0) ui::push(g_labMenu);
            return;
        }
    }
    util::notify("No free seat in the back of this van");
}

void leaveBack() {
    if (!inBack()) return util::notify("You're not in the back of the van");
    engine::ped::leaveVehicle(toHandle(game::me()));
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
    g_cookLeft = 20.0 + 10.0 * g_time;  // 30 s .. 120 s of play
    save();
    util::notify("Cooking %s: %d s. Stay in the back, parked. Crowds nearby raise suspicion", g_productName.c_str(), int(g_cookLeft));
}

void finishCook() {
    g_cooking = false;
    const float purity = purityOf(g_a, g_b, g_c, g_temp, g_time);
    constexpr int kBatch = 10;
    g_crystalPurity = g_crystal + kBatch > 0 ? (g_crystalPurity * g_crystal + purity * kBatch) / float(g_crystal + kBatch) : purity;
    g_crystal += kBatch;
    ++g_batches;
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
    util::notify("Batch ready: 10 units of %s, %d%% pure ($%d a unit). Hint: %s", g_productName.c_str(), int(purity), unitPrice(purity),
                 i18n::tr(hint).c_str());
}

void raid() {
    const int lost = g_cooking ? 10 : 0;
    g_cooking = false;
    g_suspicion = 50.f;
    save();
    callPolice(3, lost ? "Someone reported a chemical smell: the police are coming for the lab, the batch is lost"
                       : "Someone reported the lab: the police are coming");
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
    if (notify && why) util::notify("Deal %s", i18n::tr(why).c_str());
}

void findBuyer() {
    if (g_buyerWanted) return util::notify("A buyer is already waiting for you (yellow on the map)");
    if (g_crystal <= 0 && g_herb <= 0) return util::notify("Nothing to sell: cook a batch or harvest the greenhouse");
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
    g_buyerWants = 3 + rand() % 6;
    dropBlip(g_buyerBlip);
    if (engine::blips::available()) {
        g_buyerBlip = engine::blips::addAt(toVec3(g_buyerSite), util::joaat("blip_style_objective"));
        if (g_buyerBlip) engine::blips::setIcon(g_buyerBlip, util::joaat("blip_objective"));
    }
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
        g_crystal -= units;
        money = int64_t(units) * unitPrice(g_crystalPurity);
        if (g_crystal == 0) g_crystalPurity = 0.f;
    } else {
        units = std::min(g_herb, g_buyerWants);
        g_herb -= units;
        money = int64_t(units) * kHerbPrice;
    }
    addSuspicion(4.f);
    clearBuyer(false);
    util::notify("Sold %d units", units);
    earn(money, "a deal");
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
        earn(int64_t(r.units) * unitPrice(r.purity) * 3 / 4, "courier run");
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
        .action("Go in the Back", "Walk to your van and get in the back (a rear seat): the lab.", [] { goInBack(); })
        .action("Leave the Back", "Step out of the van.", [] { leaveBack(); })
        .integer("Cobalt Base", &g_a, 1, 9, 1, "%d", "Units per batch. Your own recipe: find the right amounts.", [] { save(); })
        .integer("Green Catalyst", &g_b, 1, 9, 1, "%d", "Units per batch.", [] { save(); })
        .integer("Z Stabilizer", &g_c, 1, 9, 1, "%d", "Units per batch.", [] { save(); })
        .integer("Temperature", &g_temp, 60, 140, 5, "%d C", "Each batch tells you if it was too hot or too cold.", [] { save(); })
        .integer("Cooking Time", &g_time, 1, 10, 1, "%d", "Longer is not always better.", [] { save(); })
        .action("Name My Product", "The name your product sells under.", [] {
            ui::textInput("Product name", g_productName, [](const std::string& s) { if (!s.empty()) { g_productName = s.substr(0, 32); save(); } });
        })
        .action("Start Cooking", "Uses the ingredients of the recipe; 10 units a batch. Parked, in the back of the van.", [] { startCook(); })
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
        .action("Sell to the Buyer", "Within 4 m of them, on foot. Some buyers are undercover police.", [] { sellToBuyer(); })
        .action("Cancel the Deal", "The buyer leaves.", [] { clearBuyer(true, "cancelled"); });
    const int id = ui::create("Mobile Lab", "mobile_lab");
    ui::get(id)
        .link("App: Vehicle Dealer", dealer, "Buy a camper or a van for your lab, or bring yours.")
        .link("App: Supplier", supplier, "Buy the ingredients of your recipe.")
        .link("Lab (Back of the Van)", lab, "Get in the back, set your own recipe, cook.")
        .link("App: Greenhouse", greenhouse, "Six pots to plant, water and harvest (in the app: no 3D plants on this game build).")
        .link("App: Deals", sell, "Find a buyer and sell. The police may be waiting.")
        .link("App: Couriers", couriers, "Pay people to deliver for you.")
        .info("Product", "Units in stock and their purity.", [] {
            return util::fmt("%s: %d (%d%%)", g_productName.c_str(), g_crystal, int(g_crystalPurity));
        })
        .info("Police Suspicion", "At 100% the police raid the lab.", [] { return util::fmt("%d%%", int(g_suspicion)); })
        .info("Earned", "Money the lab has made.", [] { return util::fmt("$%lld", (long long)g_earned); });
    ui::get(id).newIn = "1.15.0";
    return id;
}

void tick(double now) {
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
            const int people = int(game::nearbyPeds(40.f, 30).size());
            addSuspicion(dt * (0.4f + 0.12f * float(people)));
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

void reset() {
    clearBuyer(false);
    dropBlip(g_vanBlip);
    g_van = Vehicle{};
    if (g_cooking) { g_cooking = false; save(); }
}
}  // namespace cartel
