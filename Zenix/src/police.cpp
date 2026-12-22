// Zenix - Police Mode (1.11.0): play as a police officer, in the spirit of LSPDFR on GTA V (an ergonomics idea only,
// none of its code or files). Built only on what Zenix already uses elsewhere:
//   - on duty: Police Ignore You (player.cpp) plus a wanted level cleared every second;
//   - stations: the police stations of Kerosene\locations.txt, teleport and a 60 m range for the locker;
//   - uniform: Become in Look of a police model (wardrobe.cpp), weapons with weapons::giveTo, vehicles with the
//     Vehicle Spawner's police versions (presets from vehicles.txt);
//   - stops and arrests: TASK_HANDS_UP and the follow / seat helpers the NPC Inspector and Bodyguards use;
//   - search: the weapons the person really carries (weapons::inventory);
//   - booking: the person is removed at a station and the game pays you (wallet::credit).
// 1.30.0: warnings, the radio's voice (voice.cpp), robberies inside the building, and the game's own handcuffs
// (SET_ENABLE_HANDCUFFS, CUFF_PED). IS_PED_CUFFED tells whether they took; where they didn't, the hands stay up.
#include "kerosene.h"

#include <algorithm>
#include <cmath>

namespace police {
namespace {
using engine::Handle;

bool g_duty = false;
bool g_prevIgnore = false;
bool g_lockerAnywhere = false;
bool g_callouts = true;       // callouts come in by themselves while on duty
constexpr double kFirstCallout = 20.0, kBetweenCallouts = 100.0;  // seconds: after going on duty, after the last one
bool g_voice = true;          // the radio and your warnings are spoken
std::string g_rio;            // your seven-figure officer number (the French RIO), settings.ini police_rio

// Models most often used by Police Mode are requested from the game's streamer as soon as the
// officer goes on duty. Loading happens over normal game frames, so neither the menu nor the job
// worker waits for the first car / uniform / robbery scene.
std::vector<uint64_t> g_preloaded;
bool g_preloadReadyReported = false;
Ped g_deskOfficer;
int g_deskBlip = 0;
int g_officeMenu = -1;

Ped g_sus;                    // the person you're dealing with
int g_susBlip = 0;
int g_step = 0;               // 0 none, 1 stopped, 2 cuffed, 3 escorted, 4 in your vehicle
Ped g_call;                   // first robber in the current robbery
Ped g_call2;                  // second robber
Ped g_hostage;
int g_callBlip = 0;
int g_call1Blip = 0, g_call2Blip = 0, g_hostageBlip = 0;
Vector3 g_robberySite{};
std::string g_robberyName;
bool g_robbery = false, g_sceneSpawned = false, g_sceneSpawning = false, g_hostageSafe = false;
int g_sceneTries = 0;          // failed attempts at making the current robbery scene (3 end the callout)
int g_arrests = 0, g_callsDone = 0;
int64_t g_earned = 0;
double g_nextTick = 0, g_nextCallout = 0;

// 1.11.0: traffic stops and tickets, backup officers, vehicle pursuits.
Ped g_pursuit;                // the driver of the current pursuit callout
int g_pursuitBlip = 0;
std::vector<Ped> g_backup;    // officers following you
std::vector<int> g_backupBlips;
bool g_backupEngaged = false; // sent at the current robbery's armed suspect already
int g_tickets = 0;

// 1.29.0: the steps of an arrest follow each other by themselves, and an order is given again before it runs out.
bool g_assist = true;
// 1.30.0
int g_warn = 0;               // warnings given to the person you're dealing with
double g_answerAt = 0;        // when they answer the last one (0: nothing awaited)
double g_cuffCheck = 0;       // when to look whether the handcuffs took (0: nothing to check)
int g_cuffTry = 0;            // 0 the game's switch, 1 its task, 2 neither: hands up
Vehicle g_car;                // the vehicle your suspect sits in, and the seat
int g_carSeat = 0, g_carTries = 0;
Ped g_waiting;                // a robber in handcuffs while you see to the other one
std::vector<Ped> g_crowd;     // more hostages than the first
bool g_inside = false;        // the scene is inside the building
bool g_fight = false;         // the robbers are shooting
double g_sceneAt = 0;         // when to look for the building's inside again
double g_aimAt = 0;           // when the robbers were last told to cover the hostages
bool g_orderedOut = false;    // told to leave the vehicle: hands up as soon as they stand outside
double g_orderAt = 0;         // when the current order (hands up, stay stopped) was last given
double g_followAt = 0;        // when the last escort, seat or booking step was tried
int g_stationBlip = 0;        // the station to drive a suspect to

constexpr float kStationRange = 60.f;
constexpr int64_t kBookingPay = 500, kCalloutBonus = 1000, kTicketPay = 150, kPursuitBonus = 1500;
constexpr int kPursuitStyle = 1074528293 | 256 | 512 | 2097152;  // Auto Drive's "Aggressive" style: fast, cuts through
constexpr int kCalmStyle = 786603;                               // Auto Drive's "Calm" style: obeys traffic

struct Weapon { uint32_t hash; const char* name; };
const Weapon kServiceWeapons[] = {
    {0x304358EDu, "Baton"}, {0xC911BFE8u, "Compact Pistol"}, {0xF83634D3u, "Combat Shotgun"}, {0xB4CEB6BDu, "Carbine Rifle"},
};

struct Car { const char* name; uint64_t key; uint32_t preset; };
const Car kCars[] = {
    {"Police Buffalo", 0x006FB8715D528CAEull, 0x845C4327u},
    {"Police Buffalo Classic", 0x4A107770FE63D53Aull, 0x1FD2CC6Cu},
    {"Police Granger", 0x1226EFAFEE3CCE80ull, 0xF6263CCAu},
    {"Police Landstalker", 0x0969E976D376E60Bull, 0x82D4A58Cu},
    {"Police Lowline", 0xE72C86983FEF4C16ull, 0x25A217E7u},
    {"Police Gauntlet", 0x1E4C5B339626C217ull, 0x087D0BC4u},
    {"Police Coquette", 0x96F79E5E3405B7E9ull, 0x5E3E0034u},
    {"Police Bison 1800", 0x090032E09079F6FEull, 0x272B583Fu},
    {"Police Montagne", 0xAB8A9425D879B1C4ull, 0xB6213FB3u},
    {"Police Riot", 0x0BB9FDEFC4BDE3DBull, 0x0948AC66u},
};

struct Uniform { const char* name; const char* model; };
const Uniform kUniforms[] = {
    {"Patrol Officer (man)", "ie_copsc_m_00"}, {"Patrol Officer (woman)", "ie_copsc_f_00"},
    {"Officer (man, 2)", "ie_copsc_m_01"}, {"Officer (woman, 2)", "ie_copsc_f_01"},
    {"Deputy Preci", "cs_deputy_preci"}, {"Deputy Giordano", "cs_deputy_giordano"},
};

bool alive(const Ped& p) { return game::exists(p) && !PED::IS_PED_DEAD_OR_DYING(p, TRUE); }
// A character of the mission being played. Anyone Zenix made or took over is kept by the same mark, so the robbers and
// the pursuit's driver were taken for one until 1.30.0 and couldn't be arrested.
bool storyMission(const Ped& p) {
    if (game::spawnedByKerosene(p)) return false;
    for (const Ped& ours : {g_sus, g_waiting, g_call, g_call2, g_hostage, g_pursuit}) if (p == ours) return false;
    return ENTITY::GET_ENTITY_POPULATION_TYPE(p) == 7;
}
bool robber(const Ped& p) { return p.valid() && (p == g_call || p == g_call2); }
bool hostage(const Ped& p) {
    return p.valid() && (p == g_hostage || std::find(g_crowd.begin(), g_crowd.end(), p) != g_crowd.end());
}
bool inCustody(const Ped& p) { return p.valid() && (p == g_waiting || (p == g_sus && g_step >= 1)); }

std::string spokenRio() {
    std::string s;
    for (char c : g_rio) { if (!s.empty()) s += ", "; s += c; }
    return s;
}
void radio(const std::string& line) { if (g_voice) voice::say(voice::Who::Dispatch, line, 80); }
void shout(const char* line) { if (g_voice) voice::say(voice::Who::Officer, i18n::tr(line), 90); }

std::wstring iniPath() { return util::dataDir() + L"settings.ini"; }
bool validRio(const std::string& s) {
    return s.size() == 7 && std::all_of(s.begin(), s.end(), [](char c) { return c >= '0' && c <= '9'; });
}
void saveRio() {
    util::Ini ini;
    ini.load(iniPath());  // keep everything else in settings.ini
    ini.set("police_rio", g_rio);
    ini.save(iniPath(), nullptr);
}
void loadRio() {
    util::Ini ini;
    ini.load(iniPath());
    g_rio = ini.get("police_rio");
    if (validRio(g_rio)) return;
    g_rio.clear();
    uint64_t v = uint64_t(GetTickCount64()) * 0x9E3779B97F4A7C15ull;
    for (int i = 0; i < 7; ++i, v = v * 6364136223846793005ull + 1) g_rio += char('0' + (v >> 40) % 10);
    saveRio();
}
Vector3 myPos() { return game::coords(game::me()); }
float distTo(const Ped& p) { return game::dist(game::coords(p), myPos()); }
// The places in locations.txt have no height: distances to them are measured on the map.
float flatDist(const Vector3& a, const Vector3& b) { return std::hypot(a.x - b.x, a.y - b.y); }

// Where people can stand in front of a place. Its coordinates are the middle of the building and carry no height, and
// the ground probe comes from the sky, so it finds the roof: until 1.29.0 the robbers, the hostage and the desk officer
// were put up there. The nearest road gives the street's height; the spot is beside it, on the building's side.
constexpr uint64_t kClosestNode = 0x34DBCCABDC3002B3ull;
bool streetSpot(const Vector3& site, Vector3* out) {
    if (!game::nativeOk(kClosestNode)) return false;
    float best = 90.f;
    Vector3 node{};
    for (float z : {myPos().z, 5.f, 40.f}) {
        alignas(16) float pos[8] = {};
        alignas(16) float hdg[4] = {};
        if (!PATHFIND::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING(game::vec(site.x, site.y, z), reinterpret_cast<Any>(pos),
                                                             reinterpret_cast<Any>(hdg), 1, 3.0f, FALSE)) continue;
        if (!std::isfinite(pos[0]) || !std::isfinite(pos[1]) || !std::isfinite(pos[2])) continue;
        const Vector3 at = game::vec(pos[0], pos[1], pos[2]);
        const float d = flatDist(at, site);
        if (d < best) { best = d; node = at; }
    }
    if (best >= 90.f) return false;
    const float in = std::min(7.f, best * 0.5f);
    *out = best < 1.f ? node : game::vec(node.x + (site.x - node.x) / best * in, node.y + (site.y - node.y) / best * in, node.z);
    return true;
}

void hold(const Ped& p) {
    PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(p, TRUE);  // fear and shock events don't cancel our task
    PED::SET_PED_KEEP_TASK(p, TRUE);
}

// ---- 1.30.0: handcuffs ----
constexpr uint64_t kEnableCuffs = 0x2A9ABD0520E5074Aull, kCuffPed = 0x69182E8B867EFC85ull, kUncuffPed = 0x707803B098BF90D3ull,
                   kIsCuffed = 0x436EF97A8B1AA64Cull, kFleeAttributes = 0x837128368F5D2EECull;
bool cuffed(const Ped& p) { return game::nativeOk(kIsCuffed) && TASK::IS_PED_CUFFED(p); }
void cuffsOff(const Ped& p) {
    if (!cuffed(p)) return;
    if (game::nativeOk(kEnableCuffs)) PED::SET_ENABLE_HANDCUFFS(p, FALSE, FALSE);
    if (cuffed(p) && game::nativeOk(kUncuffPed)) TASK::UNCUFF_PED(p);
}
void neverFlee(const Ped& p) { if (game::nativeOk(kFleeAttributes)) PED::SET_PED_FLEE_ATTRIBUTES(p, 0, FALSE); }
// Free again: no cuffs, no order, nothing held back.
void letGo(const Ped& p) {
    cuffsOff(p);
    engine::ped::clearTasks(toHandle(p), false);
    PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(p, FALSE);
    PED::SET_PED_KEEP_TASK(p, FALSE);
}

void dropBlip(int& b) { if (b) engine::blips::remove(b); }
void blipOn(const Ped& p, int& b, const char* style) {
    dropBlip(b);
    if (!engine::blips::available()) return;
    b = engine::blips::addAt(toVec3(game::coords(p)), util::joaat(style));
    if (!b) return;
    engine::blips::setIcon(b, util::joaat("blip_npc_target"));
    engine::blips::attach(b, toHandle(p));
}
void blipAt(Vector3 pos, int& b, const char* style, const char* icon) {
    dropBlip(b);
    if (!engine::blips::available()) return;
    b = engine::blips::addAt(toVec3(pos), util::joaat(style));
    if (b && icon) engine::blips::setIcon(b, util::joaat(icon));
}

void beginPreload() {
    if (!g_preloaded.empty()) return;
    const uint64_t keys[] = {
        util::modelKey("ie_copsc_m_00"), util::modelKey("ie_copsc_f_00"),
        kCars[0].key,
        util::modelKey("a_m_x_aa_criminalcitycrime_casual_mixed_mid_00"),
        util::modelKey("a_m_y_aa_criminalinnercity_casual_mixed_low_00"),
        util::modelKey("a_f_x_aa_genpop_casual_mixed_mid_00"),
    };
    for (uint64_t key : keys) {
        if (!key) continue;
        game::requestModel(key);
        g_preloaded.push_back(key);  // keep one request held; each actual spawn releases its own request
    }
    util::log("police: requested %zu service and robbery models without blocking the UI", g_preloaded.size());
}

bool anyRobberAlive() { return alive(g_call) || alive(g_call2); }
void clearRobberyBlips() {
    dropBlip(g_callBlip);
    dropBlip(g_call1Blip);
    dropBlip(g_call2Blip);
    dropBlip(g_hostageBlip);
}
void clearRobbery(bool notify, const char* why = nullptr) {
    std::vector<Ped> people = {g_call, g_call2, g_hostage};
    people.insert(people.end(), g_crowd.begin(), g_crowd.end());
    for (const Ped& p : people) if (alive(p) && !inCustody(p)) {  // until 1.30.0 a suspect in your car was let go here
        letGo(p);
        TASK::TASK_WANDER_STANDARD(p, 10.f, 10);
    }
    g_crowd.clear();
    g_inside = g_fight = false;
    g_nextCallout = (std::max)(g_nextCallout, util::now() + kBetweenCallouts);
    clearRobberyBlips();
    g_call = Ped{};
    g_call2 = Ped{};
    g_hostage = Ped{};
    g_robbery = g_sceneSpawned = g_sceneSpawning = g_hostageSafe = false;
    g_robberyName.clear();
    if (notify) util::notify("Robbery callout %s", i18n::tr(why ? why : "cleared").c_str());
}
void finishRobberyIfReady();

void forgetSuspect() {
    dropBlip(g_susBlip);
    dropBlip(g_stationBlip);
    g_orderedOut = false;
    g_sus = Ped{};
    g_step = 0;
    g_warn = 0;
    g_answerAt = g_cuffCheck = 0;
    g_car = Vehicle{};
}

// The nearest police station (Police, Sheriff or VCPD in its name) and how far it is.
bool nearestStation(locations::Place* out, float* metres) {
    const Vector3 at = myPos();
    bool found = false;
    float best = 1e9f;
    for (const char* q : {"Police", "Sheriff", "VCPD"})
        for (const locations::Place& p : locations::find(q, at, 3)) {
            const float d = flatDist(p.pos, at);
            if (d < best) { best = d; *out = p; found = true; }
        }
    if (metres) *metres = best;
    return found;
}
bool atStation(bool tell) {
    if (g_lockerAnywhere) return true;
    locations::Place p;
    float d = 0;
    if (nearestStation(&p, &d) && d <= kStationRange) return true;
    if (tell) util::notify("Go to a police station first (Police Mode > Police Stations), or turn on Locker Anywhere");
    return false;
}

void spawnDeskOfficer() {
    locations::Place st;
    float d = 0.f;
    if (!nearestStation(&st, &d) || d > kStationRange)
        return util::notify("Go within 60 m of a police station before calling its desk officer");
    if (alive(g_deskOfficer) && flatDist(game::coords(g_deskOfficer), st.pos) < 60.f)
        return util::notify("The desk officer is already at %s (blue marker)", st.name.c_str());
    if (game::exists(g_deskOfficer)) { Entity old = g_deskOfficer; game::deleteEntity(old); }
    dropBlip(g_deskBlip);

    const uint64_t model = util::modelKey("ie_copsc_m_00");
    if (!game::loadModel(model, 4000)) {
        game::releaseModel(model);
        return util::notify("Couldn't load the station officer model");
    }
    Vector3 pos;
    if (streetSpot(st.pos, &pos)) pos.z += 0.3f;
    else pos = game::offset(game::me(), 0.f, 3.f, 0.f);  // no road known here: in front of you
    Ped officer;
    const bool made = game::createPed(model, pos, 0.f, &officer);
    game::releaseModel(model);
    if (!made || !alive(officer)) return util::notify("The station desk officer couldn't be placed here");
    ENTITY::SET_ENTITY_AS_MISSION_ENTITY(officer, TRUE, TRUE);
    hold(officer);
    TASK::TASK_STAND_STILL(officer, -1);
    g_deskOfficer = officer;
    blipOn(officer, g_deskBlip, "blip_style_cop_persistent");
    util::notify("Desk officer on post at %s. Walk up to the blue marker and use Talk to Officer", st.name.c_str());
}

void talkToDesk() {
    if (!alive(g_deskOfficer)) return util::notify("Call a desk officer from Police Mode > Station Locker first");
    if (distTo(g_deskOfficer) > 6.f) return util::notify("Walk within 6 m of the desk officer (blue marker)");
    if (g_officeMenu >= 0) ui::push(g_officeMenu);
}

// The person to deal with: the one you aim at (or aimed at in the last 3 s), else the one you face within 10 m.
Ped pickTarget() {
    Ped p = game::recentAimedPed(3.0);
    if (!alive(p) || p == game::me() || hostage(p) || distTo(p) > 40.f) {
        p = Ped{};
        for (const Ped& r : {g_call, g_call2})  // at a robbery: its robbers before the passers-by
            if (alive(r) && !inCustody(r) && distTo(r) < 25.f && (!alive(p) || distTo(r) < distTo(p))) p = r;
    }
    if (!alive(p)) p = peds::clothingCandidate();
    if (!alive(p) || hostage(p) || distTo(p) > 40.f) return Ped{};
    if (bodyguards::isBodyguard(p)) return Ped{};
    return p;
}
bool needSuspect() {
    if (alive(g_sus)) return true;
    forgetSuspect();
    util::notify("Stop someone first: aim at them (or face them) and use Stop the Person");
    return false;
}

// Hands up, whatever they were doing: a fight or a flight is dropped first, else the order is ignored.
void handsUp(const Ped& p, int ms) {
    engine::ped::clearTasks(toHandle(p), false);
    hold(p);
    TASK::TASK_HANDS_UP(p, ms, game::me(), -1, 0);
    g_orderAt = util::now();
}

// The person in handcuffs who waited is the one you deal with again.
void takeBack(const Ped p) {
    forgetSuspect();
    g_sus = p;
    g_waiting = Ped{};
    g_step = 2;
    g_orderAt = util::now();
    blipOn(p, g_susBlip, "blip_style_heat_vehicle");
    util::notify("Back to the suspect in handcuffs: escort them");
}

// A warning, said aloud: they answer a moment later (answer()).
void warn() {
    static const char* const said[] = {"Police! Stop right there! Hands up!", "Second warning! Hands up, now!",
                                       "Last warning! Get on with it, hands in the air, or I will shoot!"};
    static const char* const shown[] = {"First warning", "Second warning", "Third and last warning"};
    const double now = util::now();
    if (g_answerAt > now) return;
    if (distTo(g_sus) > 40.f) return util::notify("Too far for them to hear you (40 m)");
    g_warn = g_warn >= 3 ? 1 : g_warn + 1;
    g_answerAt = now + 2.2;
    shout(said[g_warn - 1]);
    util::notify("%s: police, hands up!", i18n::tr(shown[g_warn - 1]).c_str());
}

void stopPerson() {
    if (alive(g_sus) && g_step == 0) {  // warned already: again, unless you turned to someone else
        const Ped other = game::recentAimedPed(0.5);
        if (!alive(other) || other == g_sus || hostage(other)) return warn();
    }
    const Ped p = pickTarget();
    if (!game::exists(p)) return util::notify("Nobody to stop: aim at a person within 25 m, or face them");
    if (storyMission(p)) return util::notify("Story mission characters cannot be stopped");
    if (p == g_waiting) return takeBack(p);
    if (!(g_sus == p)) {
        if (robber(g_sus) && g_step == 2 && robber(p) && !alive(g_waiting)) g_waiting = g_sus;  // stays put, in handcuffs
        else if (alive(g_sus) && g_step >= 2) return util::notify("Finish with the suspect you have first, or release them");
        forgetSuspect();
    } else if (g_step >= 2) return util::notify("They are in handcuffs already");
    g_sus = p;
    ENTITY::SET_ENTITY_AS_MISSION_ENTITY(p, TRUE, TRUE);  // the game doesn't take them away while you deal with them
    if (!engine::ped::inAnyVehicle(toHandle(p))) {
        blipOn(p, g_susBlip, "blip_style_heat_vehicle");
        g_answerAt = 0;
        return warn();
    }
    hold(p);
    if (engine::ped::inAnyVehicle(toHandle(p))) {
        engine::ped::leaveVehicle(toHandle(p));
        g_orderedOut = true;
        g_orderAt = util::now();
        shout("Police! Step out of the vehicle!");
        util::notify("Police! Step out of the vehicle");
    }
    g_step = 1;
    blipOn(p, g_susBlip, "blip_style_heat_vehicle");
}

void search() {
    if (!needSuspect()) return;
    if (distTo(g_sus) > 5.f) return util::notify("Get closer to search them (5 m)");
    const std::string found = weapons::inventory(g_sus);
    util::notify("Search: %s", found.empty() ? i18n::tr("nothing found").c_str() : found.c_str());
}

void cuff() {
    if (!needSuspect()) return;
    if (distTo(g_sus) > 4.f) return util::notify("Get closer to cuff them (4 m)");
    if (engine::ped::inAnyVehicle(toHandle(g_sus))) return util::notify("Get them out of the vehicle first");
    if (g_step < 1) return util::notify("They haven't surrendered: give the next warning");
    engine::ped::clearTasks(toHandle(g_sus), false);
    hold(g_sus);
    neverFlee(g_sus);
    TASK::TASK_STAND_STILL(g_sus, -1);
    if (game::nativeOk(kEnableCuffs)) PED::SET_ENABLE_HANDCUFFS(g_sus, TRUE, FALSE);
    g_cuffTry = 0;
    g_cuffCheck = util::now() + 0.6;
    g_orderAt = util::now();
    g_step = 2;
    shout("You are under arrest.");
    util::notify("In handcuffs. Escort them or put them in your vehicle");
}

void escort() {
    if (!needSuspect()) return;
    if (g_step < 2) return util::notify("Cuff them first");
    engine::ped::clearTasks(toHandle(g_sus), false);
    hold(g_sus);
    engine::ped::follow(toHandle(g_sus), toHandle(game::me()), engine::Vec3{0.8f, -1.2f, 0.f}, 2.f);
    g_followAt = util::now();
    g_step = 3;
    util::notify("Escorting: they walk behind you");
}

void putInCar() {
    if (!needSuspect()) return;
    if (g_step < 2) return util::notify("Cuff them first");
    Vehicle v = game::vehicle();
    if (!game::exists(v)) {
        const std::vector<Vehicle> nearby = game::nearbyVehicles(10.f, 1);
        if (!nearby.empty()) v = nearby[0];
    }
    if (!game::exists(v)) return util::notify("No vehicle within 10 m");
    if (distTo(g_sus) > 15.f) return util::notify("Bring them within 15 m of the vehicle (Escort)");
    for (int seat : {2, 1, 0}) {
        if (!engine::vehicle::seatFree(toHandle(v), seat)) continue;
        engine::ped::clearTasks(toHandle(g_sus), true);
        if (engine::ped::putInVehicle(toHandle(g_sus), toHandle(v), seat)) {
            hold(g_sus);
            neverFlee(g_sus);
            g_car = v;
            g_carSeat = seat;
            g_carTries = 0;
            g_step = 4;
            g_followAt = util::now();
            locations::Place st;
            float d = 0;
            if (nearestStation(&st, &d)) {
                blipAt(st.pos, g_stationBlip, "blip_style_objective", "blip_objective");
                return util::notify("In the vehicle. Drive to %s, %d m away (marked on the map)", st.name.c_str(), int(d));
            }
            return util::notify("In the vehicle. Drive to a police station and Book Them");
        }
    }
    util::notify("No free passenger seat in that vehicle");
}

// The person leaves the scene in custody: counted, paid, and the callout they belong to moves on.
bool bookPerson(const Ped booked, const std::string& where) {
    const bool wasCall = robber(booked), wasPursuit = booked == g_pursuit;
    Entity e = booked;
    if (!game::deleteEntity(e)) return false;
    ++g_arrests;
    int64_t pay = kBookingPay;
    if (wasCall) {
        if (booked == g_call) { g_call = Ped{}; dropBlip(g_call1Blip); }
        else { g_call2 = Ped{}; dropBlip(g_call2Blip); }
        pay += kCalloutBonus;
        finishRobberyIfReady();
    }
    if (wasPursuit) {
        g_pursuit = Ped{};
        dropBlip(g_pursuitBlip);
        ++g_callsDone;
        pay += kPursuitBonus;
    }
    g_nextCallout = (std::max)(g_nextCallout, util::now() + kBetweenCallouts);
    util::notify("Booked at %s. Arrests: %d", where.c_str(), g_arrests);
    std::string why;
    if (!wallet::creditSupported(&why)) {
        util::notify("Booking recorded; police pay is unavailable: %s", why.c_str());
        return true;
    }
    jobs::post("Police pay", [pay] {
        const wallet::Result result = wallet::credit(game::me(), pay);
        if (result == wallet::Result::Ok) {
            g_earned += pay;
            util::notify("Paid $%lld for the arrest", (long long)pay);
        } else util::notify("Booking recorded, but pay was not issued: %s", wallet::text(result));
    });
    return true;
}

void book() {
    if (!needSuspect()) return;
    if (g_step < 2) return util::notify("Cuff them first");
    locations::Place st;
    float d = 0;
    if (!nearestStation(&st, &d) || d > kStationRange)
        return util::notify("Book them at a police station: drive within 60 m of one (Police Stations)");
    if (distTo(g_sus) > 25.f) return util::notify("Bring them with you (within 25 m)");
    if (!bookPerson(g_sus, st.name)) return util::notify("The game kept them: try again in a moment");
    forgetSuspect();
}

void release() {
    if (!needSuspect()) return;
    const Ped p = g_sus;
    letGo(p);
    TASK::TASK_WANDER_STANDARD(p, 10.f, 10);
    forgetSuspect();
    if (p == g_call || p == g_call2) clearRobbery(true, "cancelled");
    util::notify("Released: they're free to go");
}

void dutyChanged() {
    player::State& s = player::state();
    if (g_duty) {
        beginPreload();
        g_prevIgnore = s.policeIgnore;
        s.policeIgnore = true;
        PLAYER::SET_POLICE_IGNORE_PLAYER(game::me(), TRUE);
        PLAYER::CLEAR_PLAYER_WANTED_LEVEL(game::me());
        g_nextCallout = util::now() + kFirstCallout;
        radio(util::fmt(i18n::tr("Dispatch to officer %s: you are on duty. Stand by for calls.").c_str(), spokenRio().c_str()));
        util::notify("On duty, officer %s. Calls come in by themselves", g_rio.c_str());
    } else {
        s.policeIgnore = g_prevIgnore;
        PLAYER::SET_POLICE_IGNORE_PLAYER(game::me(), s.policeIgnore ? TRUE : FALSE);
        voice::hush();
        util::notify("Off duty. Arrests this shift: %d, callouts: %d", g_arrests, g_callsDone);
    }
}

std::vector<locations::Place> robberyPlaces(bool bank) {
    std::vector<locations::Place> out;
    const Vector3 at = myPos();
    const char* const bankQueries[] = {"state bank", "brothers bank", "fleeca", "national bank", "lombank"};  // "bank" also finds Riverbank and Fairbanks
    const char* const storeQueries[] = {"convenience", "supermarket", "grocery", "market", "food mart", "general store"};
    const char* const* queries = bank ? bankQueries : storeQueries;
    const size_t queryCount = bank ? sizeof(bankQueries) / sizeof(bankQueries[0]) : sizeof(storeQueries) / sizeof(storeQueries[0]);
    for (size_t q = 0; q < queryCount; ++q) {
        for (const locations::Place& p : locations::find(queries[q], at, 40)) {
            if (flatDist(p.pos, at) < 180.f) continue;
            const bool dup = std::any_of(out.begin(), out.end(), [&](const locations::Place& x) { return flatDist(x.pos, p.pos) < 5.f; });
            if (!dup) out.push_back(p);
        }
    }
    // In town: any within 2.5 km. In the country there may be none that near: the three nearest then.
    std::sort(out.begin(), out.end(), [&](const locations::Place& a, const locations::Place& b) { return flatDist(a.pos, at) < flatDist(b.pos, at); });
    size_t inTown = 0;
    while (inTown < out.size() && flatDist(out[inTown].pos, at) <= 2500.f) ++inTown;
    out.resize((std::min)(out.size(), (std::max)(inTown, size_t(3))));
    // One you can walk into, when there is one: the robbers are inside with the hostages.
    if (std::any_of(out.begin(), out.end(), [](const locations::Place& p) { return p.inside; }))
        out.erase(std::remove_if(out.begin(), out.end(), [](const locations::Place& p) { return !p.inside; }), out.end());
    return out;
}

void startRobbery(bool bank) {
    if (!g_duty) return util::notify("Go on duty before taking a callout");
    if (g_robbery) return util::notify("Finish the current robbery callout first (objective marker on the map)");
    std::vector<locations::Place> places = robberyPlaces(bank);
    if (places.empty()) return util::notify("Dispatch: no %s known around here",
                                             i18n::tr(bank ? "bank" : "store").c_str());
    const locations::Place& p = places[size_t(rand()) % places.size()];
    g_robbery = true;
    g_sceneSpawned = g_sceneSpawning = g_hostageSafe = false;
    g_sceneTries = 0;
    g_robberySite = p.pos;
    g_robberyName = p.name;
    g_call = Ped{};
    g_call2 = Ped{};
    g_hostage = Ped{};
    blipAt(g_robberySite, g_callBlip, "blip_style_objective", "blip_objective");
    g_nextCallout = util::now() + kBetweenCallouts;
    const int metres = int(flatDist(g_robberySite, myPos()));
    radio(util::fmt(i18n::tr(bank ? "Dispatch to officer %s. Bank robbery in progress, %s. Armed suspects, hostages inside. Respond at once."
                                  : "Dispatch to officer %s. Store robbery in progress, %s. Armed suspects, hostages inside. Respond at once.").c_str(),
                    spokenRio().c_str(), p.name.c_str()));
    util::notify("Dispatch: %s robbery at %s, %d m away. Get there and secure the scene (pink objective)",
                 i18n::tr(bank ? "bank" : "store").c_str(), p.name.c_str(), metres);
}

// Each role tries its models in order (all listed in peds.txt for this build). 1.11.1 and earlier asked for a hostage
// model this build doesn't have, so every scene failed and the robber already made was removed again.
bool createRobberyPed(std::initializer_list<const char*> models, Vector3 pos, Ped* out) {
    for (const char* name : models) {
        const uint64_t key = util::modelKey(name);
        if (!key) continue;
        if (!game::loadModel(key, 8000)) { game::releaseModel(key); continue; }
        const bool made = game::createPed(key, pos, 0.f, out);
        game::releaseModel(key);
        if (made && alive(*out)) {
            ENTITY::SET_ENTITY_AS_MISSION_ENTITY(*out, TRUE, TRUE);
            return true;
        }
    }
    return false;
}

// ---- 1.30.0: inside the building ----
constexpr uint64_t kInteriorAt = 0xA3B96F8F322C9361ull, kInteriorOf = 0xA89B909E4BE89767ull, kInteriorValid = 0xA6086093FE83E4CEull,
                   kProbe = 0x5CE1AA79C886F927ull, kAimAt = 0xC7A4753FEECEA54Cull;
bool interiorsKnown() { return game::nativeOk(kInteriorAt) && game::nativeOk(kInteriorOf) && game::nativeOk(kInteriorValid); }
bool isInterior(int id) { return id != 0 && INTERIOR::IS_VALID_INTERIOR(id); }

// What a straight line between two points meets first; false: nothing in the way.
bool meets(const Vector3& from, const Vector3& to, Vector3* at) {
    const int h = SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE(from, to, -1, game::me(), 7);
    alignas(16) uint64_t hit[2] = {}, end[2] = {}, normal[2] = {}, ent[2] = {};
    if (vh::invoke<uint32_t>(0xAEF704E212175383ull, h, hit, end, normal, ent, FALSE) != 2 || !(hit[0] & 0xFF)) return false;
    if (at) memcpy(at, end, sizeof(Vector3));
    return true;
}
bool floorUnder(const Vector3& p, Vector3* out) {
    return meets(game::vec(p.x, p.y, p.z + 0.4f), game::vec(p.x, p.y, p.z - 4.f), out) && std::isfinite(out->z);
}

// A spot on the floor inside the building. Best where the game has put someone already (a clerk, a customer): there is
// a real floor under them. Else the building's middle and around it, at the street's height.
bool insideSpot(const Vector3& site, float streetZ, Vector3* out, int* interior) {
    if (!interiorsKnown() || !game::nativeOk(kProbe)) return false;
    float best = 35.f;
    for (const Ped& p : game::nearbyPeds(100.f, 64)) {
        const Vector3 at = game::coords(p);
        const float d = flatDist(at, site);
        if (d >= best || !alive(p) || std::fabs(at.z - streetZ) > 8.f) continue;
        const int id = INTERIOR::GET_INTERIOR_FROM_ENTITY(p);
        if (!isInterior(id)) continue;
        best = d;
        *out = game::vec(at.x, at.y, at.z);
        *interior = id;
    }
    if (best < 35.f) { floorUnder(*out, out); return true; }
    for (float r : {0.f, 4.f, 8.f, 12.f})
        for (int a = 0; a < (r > 0.f ? 8 : 1); ++a)
            for (float up : {1.f, 2.f, 0.2f, 3.5f, -1.f}) {
                const Vector3 p = game::vec(site.x + r * std::cos(a * 0.7854f), site.y + r * std::sin(a * 0.7854f), streetZ + up);
                const int id = INTERIOR::GET_INTERIOR_AT_COORDS(p);
                if (!isInterior(id) || !floorUnder(p, out)) continue;
                *interior = id;
                return true;
            }
    return false;
}

// Free floor around a spot in the same interior: nothing between the two, no step.
std::vector<Vector3> roomAround(const Vector3& at, int interior) {
    std::vector<Vector3> out;
    for (float r : {1.8f, 3.f, 4.5f})
        for (int a = 0; a < 8; ++a) {
            const Vector3 p = game::vec(at.x + r * std::cos(a * 0.7854f), at.y + r * std::sin(a * 0.7854f), at.z + 1.f);
            Vector3 floor;
            if (INTERIOR::GET_INTERIOR_AT_COORDS(p) != interior || meets(game::vec(at.x, at.y, at.z + 1.f), p, nullptr) ||
                !floorUnder(p, &floor) || std::fabs(floor.z - at.z) > 0.5f) continue;
            if (std::any_of(out.begin(), out.end(), [&](const Vector3& o) { return flatDist(o, floor) < 1.2f; })) continue;
            out.push_back(floor);
        }
    return out;
}

float headingTo(const Vector3& from, const Vector3& to) { return std::atan2(-(to.x - from.x), to.y - from.y) * 57.29578f; }

// The robbers keep the hostages covered until somebody shoots, comes too close or a last warning is refused.
void coverHostages() {
    g_aimAt = util::now();
    std::vector<Ped> held;
    if (alive(g_hostage)) held.push_back(g_hostage);
    for (const Ped& p : g_crowd) if (alive(p)) held.push_back(p);
    size_t i = 0;
    for (const Ped& r : {g_call, g_call2}) {
        if (!alive(r) || inCustody(r)) continue;
        const Vector3 at = game::coords(r);
        const Vector3 look = held.empty() ? myPos() : game::coords(held[i++ % held.size()]);
        WEAPON::SET_CURRENT_PED_WEAPON(r, 0xC911BFE8u, TRUE, 0, FALSE, FALSE, 0);
        if (game::nativeOk(kAimAt))  // walks to where he stands, aiming; the zeros: no shooting, no flags
            TASK::TASK_GO_TO_COORD_WHILE_AIMING_AT_COORD(r, at, look, 1.f, 0.f, 0, 0, 0, Entity{});
        else TASK::TASK_STAND_STILL(r, -1);
    }
}
void openFire() {
    if (g_fight) return;
    g_fight = true;
    for (const Ped& r : {g_call, g_call2}) {
        if (!alive(r) || inCustody(r)) continue;
        engine::ped::clearTasks(toHandle(r), false);
        hold(r);
        TASK::TASK_COMBAT_PED(r, game::me(), 0, 0, 0, 0);
    }
    radio(i18n::tr("Shots fired! Shots fired! Backup is allowed to engage."));
    util::notify("The robbers open fire!");
}

void spawnRobberyScene() {
    if (!g_robbery || !g_sceneSpawning) return;
    Vector3 street;
    if (!streetSpot(g_robberySite, &street)) {
        util::log("police: no road within 90 m of %s", g_robberyName.c_str());
        return clearRobbery(true, "no way to reach that place by road");
    }
    util::log("police: robbery scene on the street at (%.1f, %.1f, %.1f), %.0f m from the middle of the building", street.x, street.y,
              street.z, flatDist(street, g_robberySite));
    const Vector3 building = g_robberySite;
    int interior = 0;
    Vector3 floor;
    std::vector<Vector3> room;
    g_inside = insideSpot(building, street.z, &floor, &interior);
    if (g_inside) {
        room = roomAround(floor, interior);
        if (room.size() < 2) g_inside = false;
    }
    // The game loads a building's inside as you come near: from further off, look again in a moment.
    if (!g_inside && flatDist(myPos(), building) > 30.f) {
        g_sceneSpawning = false;
        g_sceneAt = util::now() + 1.5;
        return;
    }
    util::log("police: %s: %s (interior %d, %zu free places)", g_robberyName.c_str(), g_inside ? "scene inside" : "no way in found, scene in the street",
              interior, room.size());
    g_robberySite = g_inside ? floor : street;
    blipAt(g_robberySite, g_callBlip, "blip_style_objective", "blip_objective");
    size_t used = 0;
    auto ground = [&](float dx, float dy) {
        if (!g_inside) return game::vec(street.x + dx, street.y + dy, street.z + 0.3f);
        const Vector3 p = used < room.size() ? room[used] : floor;
        ++used;
        return game::vec(p.x, p.y, p.z + 0.15f);
    };
    std::vector<Ped> here;  // customers and clerks the game has inside: they are the hostages
    if (g_inside)
        for (const Ped& p : game::nearbyPeds(100.f, 64))
            if (here.size() < 4 && alive(p) && PED::IS_PED_HUMAN(p) && ENTITY::GET_ENTITY_POPULATION_TYPE(p) != 7 &&
                !bodyguards::isBodyguard(p) && INTERIOR::GET_INTERIOR_FROM_ENTITY(p) == interior) here.push_back(p);
    Ped a, b, h;
    const bool madeA = createRobberyPed({"a_m_x_aa_criminalcitycrime_casual_mixed_mid_00",
                                         "a_m_x_aa_criminalcity_casual_mixed_mid_00"}, ground(-3.f, 2.f), &a);
    if (!madeA) {
        // Streaming is busy (city, high texture use): try again on the next ticks instead of ending the callout.
        g_sceneSpawning = false;
        if (++g_sceneTries >= 3) { g_sceneTries = 0; clearRobbery(true, "couldn't load the scene models"); }
        return;
    }
    g_sceneTries = 0;
    // The second robber and the hostage are a bonus: a scene with only the armed robber still plays out.
    createRobberyPed({"a_m_y_aa_criminalinnercity_casual_mixed_low_00",
                      "a_m_y_aa_criminalscammer_casual_mixed_low_00"}, ground(3.f, 4.f), &b);
    if (here.empty()) createRobberyPed({"a_f_x_aa_genpop_casual_mixed_mid_00",
                                        "a_f_x_aa_daywear_casual_mixed_mid_00"}, ground(0.f, -3.f), &h);
    else h = here[0];
    if (!alive(h)) g_hostageSafe = true;  // no hostage made: nothing to rescue
    g_call = a;
    g_call2 = b;
    g_hostage = h;
    g_sceneSpawned = true;
    g_sceneSpawning = false;
    g_fight = false;
    for (const Ped& r : {a, b}) {
        if (!alive(r)) continue;
        hold(r);
        weapons::giveTo(r, 0xC911BFE8u);  // compact pistol
        if (alive(h)) ENTITY::SET_ENTITY_HEADING(r, headingTo(game::coords(r), game::coords(h)));
        blipOn(r, r == a ? g_call1Blip : g_call2Blip, "blip_style_heat_vehicle");
    }
    for (size_t i = 1; i < here.size(); ++i) g_crowd.push_back(here[i]);
    for (const Ped& p : here) ENTITY::SET_ENTITY_AS_MISSION_ENTITY(p, TRUE, TRUE);
    if (alive(h)) {
        hold(h);
        TASK::TASK_HANDS_UP(h, 600000, a, -1, 0);
        blipOn(h, g_hostageBlip, "blip_style_friendly");
    }
    for (const Ped& p : g_crowd) {
        engine::ped::clearTasks(toHandle(p), false);
        hold(p);
        TASK::TASK_COWER(p, 600000, a, 0);
    }
    coverHostages();
    radio(i18n::tr("They are holding hostages at gunpoint. Give your warnings before you shoot."));
    util::log("police: robbery scene at %s: armed robber 1, second robber %d, hostage %d", g_robberyName.c_str(),
              alive(b) ? 1 : 0, alive(h) ? 1 : 0);
    if (alive(b) && alive(h))
        util::notify(g_inside ? "%s: 2 armed robbers inside, hostages at gunpoint (%d). Warn the robbers, then cuff them"
                              : "%s: 2 armed robbers in front, hostages at gunpoint (%d). Warn the robbers, then cuff them",
                     g_robberyName.c_str(), 1 + int(g_crowd.size()));
    else
        util::notify("Robbery in progress at %s: stop the armed suspect", g_robberyName.c_str());
}

void rescueHostage() {
    if (!g_robbery || !g_sceneSpawned) return util::notify("Take a robbery callout and reach the pink marker first");
    if (g_hostageSafe) return util::notify("The hostage is already safe");
    if (!alive(g_hostage)) return util::notify("The hostage is down. Secure the suspects to finish the scene");
    if (distTo(g_hostage) > 12.f) return util::notify("Get within 12 m of the hostage to secure them");
    g_crowd.push_back(g_hostage);
    for (const Ped& p : g_crowd) if (alive(p)) {
        letGo(p);
        TASK::TASK_WANDER_STANDARD(p, 10.f, 10);
    }
    g_crowd.clear();
    g_hostageSafe = true;
    radio(i18n::tr("Hostages safe. Good work."));
    dropBlip(g_hostageBlip);
    util::notify("Hostage safe. Arrest the suspects and take them to a station");
    finishRobberyIfReady();
}

void finishRobberyIfReady() {
    if (!g_robbery || !g_sceneSpawned || anyRobberAlive() || (alive(g_hostage) && !g_hostageSafe)) return;
    ++g_callsDone;
    clearRobbery(true, g_hostageSafe ? "completed" : "closed: hostage lost");
}

// Every intervention is an actual bank / convenience-store robbery. The dispatch marker leads to the business;
// suspects and a hostage are created when the player gets close enough for the scene to stream correctly.
// ---- 1.11.0: traffic stops, tickets, backup, pursuits -------------------------------------------------------------

void blipFollow(const Ped& p, int& b, const char* style, const char* icon) {
    dropBlip(b);
    if (!engine::blips::available()) return;
    b = engine::blips::addAt(toVec3(game::coords(p)), util::joaat(style));
    if (!b) return;
    engine::blips::setIcon(b, util::joaat(icon));
    engine::blips::attach(b, toHandle(p));
}

void payOfficer(int64_t amount, const char* what) {
    std::string why;
    if (!wallet::creditSupported(&why)) return;
    const std::string label = what;
    jobs::post("Police pay", [amount, label] {
        if (wallet::credit(game::me(), amount) == wallet::Result::Ok) {
            g_earned += amount;
            util::notify("Paid $%lld (%s)", (long long)amount, i18n::tr(label).c_str());
        }
    });
}

Ped driverOf(const Vehicle& v) { return toEntity(engine::vehicle::pedInSeat(toHandle(v), -1)); }

// The vehicle to pull over: the one the person you aim at drives, else the nearest one with a driver ahead of you.
Vehicle stopTargetVehicle() {
    const Ped aimed = game::recentAimedPed(3.0);
    if (alive(aimed) && engine::ped::inAnyVehicle(toHandle(aimed))) {
        const Handle v = engine::ped::vehicleUsing(toHandle(aimed));
        if (v.valid()) return toEntity(v);
    }
    const Vehicle mine = game::vehicle();
    const Vector3 ahead = game::offset(game::me(), 0.f, 14.f, 0.f);
    Vehicle best;
    float bestDist = 1e9f;
    for (const Vehicle& v : game::nearbyVehicles(35.f, 16)) {
        if (!game::exists(v) || v == mine) continue;
        const Ped d = driverOf(v);
        if (!alive(d) || d == game::me()) continue;
        const float dd = game::dist(game::coords(v), ahead);
        if (dd < bestDist) { bestDist = dd; best = v; }
    }
    return best;
}

void trafficStop() {
    if (!g_duty) return util::notify("Go on duty first");
    const Vehicle v = stopTargetVehicle();
    if (!game::exists(v)) return util::notify("No vehicle with a driver ahead of you (35 m): drive behind it, or aim at the driver");
    const Ped driver = driverOf(v);
    if (!alive(driver) || storyMission(driver)) return util::notify("That driver can't be stopped");
    if (!(g_sus == driver)) forgetSuspect();
    g_sus = driver;
    hold(driver);
    TASK::TASK_VEHICLE_TEMP_ACTION(driver, v, 27, 30000);  // brake and stay stopped for 30 s
    VEHICLE::BRING_VEHICLE_TO_HALT(v, 6.f, 30, FALSE, FALSE);
    g_step = 1;
    g_orderedOut = false;
    g_orderAt = util::now();
    shout("Police! Pull over!");
    blipOn(driver, g_susBlip, "blip_style_heat_vehicle");
    util::notify("Traffic stop: the vehicle pulls over. Stop the Person orders the driver out; Give a Ticket ends the stop");
}

void giveTicket() {
    if (!needSuspect()) return;
    if (distTo(g_sus) > 8.f) return util::notify("Walk up to them to write the ticket (8 m)");
    if (g_sus == g_call || g_sus == g_call2 || g_sus == g_pursuit)
        return util::notify("A callout suspect is arrested, not ticketed: Cuff, then Book Them");
    const Ped p = g_sus;
    letGo(p);
    const Handle v = engine::ped::inAnyVehicle(toHandle(p)) ? engine::ped::vehicleUsing(toHandle(p)) : Handle{};
    if (v.valid()) TASK::TASK_VEHICLE_DRIVE_WANDER(p, toEntity(v), 12.f, Hash(kCalmStyle), FALSE);
    else TASK::TASK_WANDER_STANDARD(p, 10.f, 10);
    forgetSuspect();
    ++g_tickets;
    util::notify("Ticket written (%d this shift): they go on their way", g_tickets);
    payOfficer(kTicketPay, "ticket");
}

// The stopped driver (not whoever you aim at): out of the vehicle, then hands up.
void orderOut() {
    if (!needSuspect()) return;
    if (distTo(g_sus) > 12.f) return util::notify("Walk up to the vehicle first (12 m)");
    hold(g_sus);
    if (engine::ped::inAnyVehicle(toHandle(g_sus))) {
        engine::ped::leaveVehicle(toHandle(g_sus));
        g_orderedOut = true;
        g_orderAt = util::now();
        shout("Step out of the vehicle! Hands where I can see them!");
        util::notify("Step out of the vehicle!");
    } else {
        handsUp(g_sus, 60000);
        util::notify("Police! Hands up");
    }
    if (g_step < 1) g_step = 1;
}

int backupAlive() {
    int n = 0;
    for (const Ped& p : g_backup) n += alive(p) ? 1 : 0;
    return n;
}

// Worker fiber: two officers appear behind you and follow you. Their law role is removed (engine::ped::stripLaw),
// as a police model kept as a follower otherwise turns on the player (KNOWN-LIMITS.md).
void callBackup() {
    if (!g_duty) return util::notify("Go on duty first");
    if (backupAlive() >= 4) return util::notify("4 officers are already with you: Dismiss Backup first");
    const uint64_t model = util::modelKey((rand() % 2) ? "ie_copsc_m_00" : "ie_copsc_f_00");
    if (!game::loadModel(model, 4000)) {
        game::releaseModel(model);
        return util::notify("Couldn't load the officer model");
    }
    int made = 0;
    for (int i = 0; i < 2; ++i) {
        Vector3 pos = game::offset(game::me(), i ? 2.5f : -2.5f, -3.f, 0.f);
        float z = 0.f;
        if (game::groundZ(pos, &z)) pos.z = z + 0.1f;
        Ped cop;
        if (!game::createPed(model, pos, 0.f, &cop) || !alive(cop)) continue;
        ENTITY::SET_ENTITY_AS_MISSION_ENTITY(cop, TRUE, TRUE);
        engine::ped::stripLaw(toHandle(cop));
        hold(cop);
        weapons::giveTo(cop, 0xC911BFE8u);
        engine::ped::follow(toHandle(cop), toHandle(game::me()), engine::Vec3{i ? 1.8f : -1.8f, -2.5f, 0.f}, 2.f);
        int b = 0;
        blipFollow(cop, b, "blip_style_cop_persistent", "blip_npc");
        g_backup.push_back(cop);
        g_backupBlips.push_back(b);
        ++made;
    }
    game::releaseModel(model);
    if (!made) return util::notify("Backup couldn't be placed here");
    util::notify("Backup on scene: %d officers follow you (blue on the map)", made);
}

// The suspect the backup goes after: the armed robber, the pursuit driver, else the person you stopped.
Ped backupTarget() {
    if (alive(g_call)) return g_call;
    if (alive(g_call2)) return g_call2;
    if (alive(g_pursuit) && !engine::ped::inAnyVehicle(toHandle(g_pursuit))) return g_pursuit;
    if (alive(g_sus) && g_step < 2) return g_sus;
    return Ped{};
}

void backupEngage() {
    const Ped target = backupTarget();
    if (!alive(target)) return util::notify("No suspect for the backup: stop someone or take a callout");
    int sent = 0;
    for (const Ped& cop : g_backup) {
        if (!alive(cop)) continue;
        engine::ped::clearTasks(toHandle(cop), false);
        TASK::TASK_COMBAT_PED(cop, target, 0, 0, 0, 0);
        ++sent;
    }
    if (!sent) return util::notify("No backup with you: Call Backup first");
    util::notify("Backup: %d officers go after the suspect", sent);
}

void backupFollow() {
    int n = 0;
    for (size_t i = 0; i < g_backup.size(); ++i) {
        const Ped& cop = g_backup[i];
        if (!alive(cop)) continue;
        engine::ped::clearTasks(toHandle(cop), false);
        engine::ped::follow(toHandle(cop), toHandle(game::me()), engine::Vec3{(i % 2) ? 1.8f : -1.8f, -2.5f - float(i / 2), 0.f}, 2.f);
        ++n;
    }
    util::notify(n ? "Backup: back on you" : "No backup with you: Call Backup first");
}

void dismissBackup() {
    for (int& b : g_backupBlips) dropBlip(b);
    for (const Ped& cop : g_backup)
        if (game::exists(cop) && game::spawnedByKerosene(cop)) { Entity e = cop; game::deleteEntity(e); }
    const bool any = !g_backup.empty();
    g_backup.clear();
    g_backupBlips.clear();
    if (any) util::notify("Backup dismissed");
}

// A pursuit: a driver 40 to 220 m away takes off in their vehicle, fast and reckless, marked red on the map.
bool startPursuit(bool quiet = false) {
    if (!g_duty) { util::notify("Go on duty before taking a callout"); return false; }
    if (alive(g_pursuit)) { util::notify("Finish the current pursuit first (red on the map)"); return false; }
    const Vector3 at = myPos();
    const Vehicle mine = game::vehicle();
    std::vector<Vehicle> pool;
    for (const Vehicle& v : game::nearbyVehicles(220.f, 48)) {
        if (!game::exists(v) || v == mine) continue;
        const float d = game::dist(game::coords(v), at);
        if (d < 40.f || d > 220.f) continue;
        const Ped drv = driverOf(v);
        if (!alive(drv) || drv == game::me() || storyMission(drv) || bodyguards::isBodyguard(drv) || !PED::IS_PED_HUMAN(drv)) continue;
        pool.push_back(v);
    }
    if (pool.empty()) {
        if (!quiet) util::notify("Dispatch: no traffic around for a pursuit. Try a busier road");
        return false;
    }
    const Vehicle v = pool[size_t(rand()) % pool.size()];
    const Ped drv = driverOf(v);
    g_pursuit = drv;
    ENTITY::SET_ENTITY_AS_MISSION_ENTITY(drv, TRUE, TRUE);
    hold(drv);
    TASK::TASK_VEHICLE_DRIVE_WANDER(drv, v, 32.f, Hash(kPursuitStyle), FALSE);
    TASK::SET_DRIVE_TASK_CRUISE_SPEED(drv, 32.f);
    blipFollow(drv, g_pursuitBlip, "blip_style_heat_vehicle", "blip_npc_target");
    g_nextCallout = util::now() + kBetweenCallouts;
    radio(util::fmt(i18n::tr("Dispatch to officer %s. Stolen vehicle fleeing near you. Stop the driver.").c_str(), spokenRio().c_str()));
    util::notify("Dispatch: stolen vehicle fleeing %d m from you (red on the map). Stop it, then arrest the driver",
                 int(game::dist(game::coords(v), at)));
    return true;
}

void clearPursuit(const char* why) {
    if (alive(g_pursuit) && !(g_pursuit == g_sus)) {
        PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(g_pursuit, FALSE);
        PED::SET_PED_KEEP_TASK(g_pursuit, FALSE);
    }
    dropBlip(g_pursuitBlip);
    g_pursuit = Ped{};
    if (why) util::notify("Pursuit over: %s", i18n::tr(why).c_str());
}

// Random callouts: bank robbery, store robbery or vehicle pursuit.
void callout() {
    const int r = rand() % 3;
    if (r == 2 && !alive(g_pursuit) && startPursuit(true)) return;
    startRobbery(r == 0);  // also when no car is around for a pursuit
}

// ---- 1.29.0: one row (or one key: Settings > Key Bindings) for the whole arrest --------------------------------------

bool nearStation() {
    locations::Place st;
    float d = 0;
    return nearestStation(&st, &d) && d <= kStationRange;
}
const char* nextText() {
    if (!g_duty) return "Go on duty";
    if (!alive(g_sus)) return "Stop someone";
    if (g_step == 0) return g_answerAt > 0 ? "Wait for their answer" : g_warn == 1 ? "Second warning" : g_warn == 2 ? "Third warning" : "Warn again";
    if (g_step == 1) return engine::ped::inAnyVehicle(toHandle(g_sus)) ? "Order out" : "Cuff";
    if (g_step == 2) return "Escort";
    if (g_step == 3) return nearStation() ? "Book" : "Put in the vehicle";
    return nearStation() ? "Book" : "Drive to the station";
}
void nextStep() {
    if (!g_duty) { g_duty = true; return dutyChanged(); }
    if (!alive(g_sus)) {
        const Ped p = pickTarget();
        if (alive(p) && !engine::ped::inAnyVehicle(toHandle(p)) && (!engine::ped::inAnyVehicle(toHandle(game::me())) || robber(p)))
            return stopPerson();
        if (game::exists(stopTargetVehicle())) return trafficStop();
        if (alive(p)) return stopPerson();
        return util::notify("Nobody to stop: aim at a person within 25 m, or drive behind a vehicle");
    }
    if (g_step == 0) return stopPerson();
    if (g_step == 1) return engine::ped::inAnyVehicle(toHandle(g_sus)) ? orderOut() : cuff();
    if (g_step == 2) {
        const Ped aimed = game::recentAimedPed(1.0);  // the other robber still has a weapon
        if (robber(aimed) && alive(aimed) && !inCustody(aimed)) return stopPerson();
        return escort();
    }
    if (nearStation()) return book();
    if (g_step == 3) return putInCar();
    locations::Place st;
    float d = 0;
    if (nearestStation(&st, &d)) util::notify("Drive to %s, %d m away (marked on the map)", st.name.c_str(), int(d));
}

// Their answer to a warning. The more warnings, the likelier the hands go up; an armed robber is harder to convince.
void answer() {
    g_answerAt = 0;
    const bool armed = robber(g_sus);
    static const int kPassers[] = {70, 90, 100}, kRobbers[] = {35, 60, 85};
    const int chance = (armed ? kRobbers : kPassers)[std::clamp(g_warn, 1, 3) - 1];
    if (rand() % 100 < chance) {
        g_step = 1;
        if (armed) WEAPON::SET_CURRENT_PED_WEAPON(g_sus, 0xA2719263u, TRUE, 0, FALSE, FALSE, 0);  // empty hands
        handsUp(g_sus, 60000);
        return util::notify("They surrender: hands up. Walk up and cuff them");
    }
    if (armed) {
        if (g_warn < 3) return util::notify("They refuse! Give the next warning");
        openFire();
        return;
    }
    hold(g_sus);
    TASK::TASK_FLEE_PED(g_sus, game::me(), 0, 0);
    util::notify("They run! Go after them and give the next warning");
}

// Did the handcuffs take? The game's switch first, then its task, else the hands stay up.
void cuffTick(double now) {
    if (g_cuffCheck <= 0 || now < g_cuffCheck) return;
    g_cuffCheck = 0;
    if (cuffed(g_sus)) return util::log("police: handcuffs on (%s)", g_cuffTry ? "CUFF_PED" : "SET_ENABLE_HANDCUFFS");
    if (g_cuffTry == 0 && game::nativeOk(kCuffPed)) {
        TASK::CUFF_PED(g_sus);
        g_cuffTry = 1;
        g_cuffCheck = now + 1.5;
        return;
    }
    g_cuffTry = 2;
    util::log("police: the game put no handcuffs on: hands up instead");
    if (g_step == 2) handsUp(g_sus, 600000);
}

// The scene while it lasts: who covers whom, when the shooting starts, when the hostages are free.
void sceneTick(double now) {
    const auto threat = [](const Ped& r) { return alive(r) && !inCustody(r); };
    if (!threat(g_call) && !threat(g_call2)) {
        if (!g_hostageSafe && alive(g_hostage) && distTo(g_hostage) <= 12.f) rescueHostage();
        return;
    }
    if (g_fight) return;
    const float d = (std::min)(threat(g_call) ? distTo(g_call) : 1e9f, threat(g_call2) ? distTo(g_call2) : 1e9f);
    if ((d < 60.f && PED::IS_PED_SHOOTING(game::me())) || d < 2.f) return openFire();
    if (now - g_aimAt > 10.0) coverHostages();
}

// Every half second, for the person you're dealing with.
void suspectTick(double now) {
    if (g_step == 0) {
        if (g_answerAt > 0 && now >= g_answerAt) answer();
        return;
    }
    cuffTick(now);
    const bool seated = engine::ped::inAnyVehicle(toHandle(g_sus));
    const Handle me = toHandle(game::me());
    if (g_step == 1 && seated && !g_orderedOut && now - g_orderAt > 20.0) {  // the stop order lasts 30 s
        const Handle v = engine::ped::vehicleUsing(toHandle(g_sus));
        if (v.valid()) TASK::TASK_VEHICLE_TEMP_ACTION(g_sus, toEntity(v), 27, 30000);
        g_orderAt = now;
    } else if (g_step == 1 && seated && g_orderedOut && now - g_orderAt > 5.0) {  // still inside: say it again
        engine::ped::leaveVehicle(toHandle(g_sus));
        g_orderAt = now;
    } else if (g_step == 1 && !seated && (g_orderedOut || now - g_orderAt > 50.0)) {
        g_orderedOut = false;
        handsUp(g_sus, 60000);
    } else if (g_step == 2 && g_cuffTry == 2 && now - g_orderAt > 500.0) {
        handsUp(g_sus, 600000);
    } else if (g_step == 3 && g_assist && now - g_followAt > 3.0 && engine::ped::inAnyVehicle(me) && distTo(g_sus) <= 15.f) {
        g_followAt = now;  // no free seat: asked again in 3 s, not twice a second
        putInCar();
    } else if (g_step == 3 && distTo(g_sus) > 12.f && now - g_followAt > 5.0) {  // left behind (a door, a fence)
        engine::ped::follow(toHandle(g_sus), me, engine::Vec3{0.8f, -1.2f, 0.f}, 2.f);
        g_followAt = now;
    } else if (g_step == 4 && !seated && g_carTries < 6 && game::exists(g_car) &&
               game::dist(game::coords(g_sus), game::coords(g_car)) < 30.f) {
        ++g_carTries;  // they got out: back on the same seat at once
        engine::ped::clearTasks(toHandle(g_sus), true);
        const bool back = engine::ped::putInVehicle(toHandle(g_sus), toHandle(g_car), g_carSeat);
        hold(g_sus);
        util::log("police: the suspect left the seat: put back (%d, try %d)", back ? 1 : 0, g_carTries);
        g_followAt = now;
    } else if (g_step == 4 && !seated && now - g_followAt > 4.0 && distTo(g_sus) <= 25.f) {
        escort();  // the vehicle is gone, or they can't sit in it: behind you
    } else if (g_step == 4 && seated && g_carTries && now - g_followAt > 10.0) {
        g_carTries = 0;
        g_followAt = now;
    } else if (g_step == 4 && g_assist && now - g_followAt > 4.0 && nearStation() && ENTITY::GET_ENTITY_SPEED(game::me()) < 1.5f) {
        g_followAt = now;
        book();
    }
}

int buildStations() {
    const int id = ui::create("Police Stations", "police_stations");
    ui::get(id).rebuild = [](ui::Menu& m) {
        std::vector<locations::Place> all;
        const Vector3 at = myPos();
        for (const char* q : {"Police", "Sheriff", "VCPD"})
            for (const locations::Place& p : locations::find(q, at, 20)) {
                bool dup = false;
                for (const locations::Place& x : all) if (x.name == p.name) { dup = true; break; }
                if (!dup) all.push_back(p);
            }
        std::sort(all.begin(), all.end(), [&](const locations::Place& a, const locations::Place& b) {
            return flatDist(a.pos, at) < flatDist(b.pos, at);
        });
        if (all.empty()) { m.action("No police station in locations.txt", "", {}).na(); return; }
        for (const locations::Place& p : all) {
            const std::string name = p.name;
            const Vector3 pos = p.pos;
            m.action(util::fmt("%s  (%.1f km)", name.c_str(), flatDist(pos, at) / 1000.f),
                     "Teleport to this station. Its locker (uniform, weapons, vehicles) works within 60 m.", [name, pos] {
                         teleport::Request r;
                         r.to = pos;
                         r.label = name;
                         teleport::go(r);
                     });
        }
    };
    return id;
}

int buildLocker() {
    const int uniforms = ui::create("Uniform", "police_uniform");
    ui::get(uniforms).rebuild = [](ui::Menu& m) {
        for (const Uniform& u : kUniforms) {
            const std::string model = u.model;
            m.action(u.name, "Become a police officer of this model, in their uniform. Player > Restore Original Character "
                             "brings you back (do it before a story mission).",
                     [model] {
                         if (!atStation(true)) return;
                         jobs::post("Police uniform", [model] { wardrobe::becomeInLook(util::modelKey(model), -1); });
                     });
        }
        m.action("Back to My Character", "Your story character again (the same as Player > Restore Original Character).", [] {
            jobs::post("Restore character", [] {
                std::string why;
                if (!game::restoreOriginal(&why)) util::notify("Not possible now: %s", why.c_str());
            });
        });
    };
    const int cars = ui::create("Service Vehicles", "police_vehicles");
    ui::get(cars).rebuild = [](ui::Menu& m) {
        for (const Car& c : kCars) {
            const Car car = c;
            m.action(car.name, "Spawn this police car beside you, in its police livery (the Vehicle Spawner's police version).", [car] {
                if (!atStation(true)) return;
                vpresets::Setup s;
                s.name = car.name;
                s.preset = car.preset;
                vehicles::spawnWith(car.key, car.name, vpresets::encode(s), {});
            });
        }
    };
    g_officeMenu = ui::create("Police Desk", "police_desk");
    ui::get(g_officeMenu)
        .link("Uniform", uniforms, "Police uniforms: you become an officer.")
        .action("Service Weapons", "Baton, Compact Pistol, Combat Shotgun and Carbine Rifle.", [] {
            if (!atStation(true)) return;
            jobs::post("Service weapons", [] {
                int given = 0;
                for (const Weapon& w : kServiceWeapons) given += weapons::giveTo(game::me(), w.hash) ? 1 : 0;
                util::notify("Service weapons: %d of 4", given);
            });
        })
        .link("Service Vehicles", cars, "Police cars in their police livery.");
    const int id = ui::create("Station Locker", "police_locker");
    ui::get(id)
        .action("Call Desk Officer", "Place a police officer at this station. Walk to the blue map marker to talk and use the service locker.",
                [] { jobs::post("Station desk officer", [] { spawnDeskOfficer(); }); })
        .action("Talk to Desk Officer", "You must be within 6 m of the officer at the station desk.", [] { talkToDesk(); })
        .link("Uniform", uniforms, "Become an officer in the model's default police uniform.")
        .action("Service Weapons", "Baton, Compact Pistol, Combat Shotgun and Carbine Rifle.", [] {
            if (!atStation(true)) return;
            jobs::post("Service weapons", [] {
                int given = 0;
                for (const Weapon& w : kServiceWeapons) given += weapons::giveTo(game::me(), w.hash) ? 1 : 0;
                util::notify("Service weapons: %d of 4", given);
            });
        })
        .link("Service Vehicles", cars, "Police cars in their police livery.")
        .toggle("Locker Anywhere", &g_lockerAnywhere, "Off: the locker only works within 60 m of a police station. On: anywhere.");
    return id;
}
}  // namespace

int buildMenu() {
    loadRio();
    const int stations = buildStations();
    const int locker = buildLocker();
    const int dispatch = ui::create("Dispatch Calls", "police_dispatch");
    ui::get(dispatch)
        .action("Bank Robbery", "Dispatch you to a nearby bank. On arrival, two robbers and a hostage are placed at the scene.",
                [] { startRobbery(true); })
        .action("Store Robbery", "Dispatch you to a nearby convenience store or market, with two suspects and a hostage.",
                [] { startRobbery(false); })
        .action("Vehicle Pursuit", "A driver near you takes off in their vehicle: chase them, stop them and arrest the driver "
                                   "($1,500 bonus at the station).", [] { startPursuit(); }).exp()
        .action("Random Callout", "Dispatch chooses a bank robbery, a store robbery or a pursuit.", [] { callout(); });
    const int backup = ui::create("Backup", "police_backup");
    ui::get(backup)
        .action("Call Backup", "Two officers appear behind you and follow you (up to 4). They only fight your suspects.",
                [] { jobs::post("Police backup", [] { callBackup(); }); }).exp()
        .action("Backup: Go After the Suspect", "The armed robber, the pursuit driver once out of the vehicle, or the person you stopped.",
                [] { backupEngage(); }).exp()
        .action("Backup: Follow Me", "The officers come back and follow you.", [] { backupFollow(); }).exp()
        .action("Dismiss Backup", "The officers leave.", [] { dismissBackup(); })
        .info("Officers With You", "Backup officers still standing.", [] { return util::fmt("%d", backupAlive()); });
    const int traffic = ui::create("Traffic Stop", "police_traffic");
    ui::get(traffic)
        .action("Pull Over the Vehicle", "The vehicle ahead of you (35 m), or the one whose driver you aim at, brakes and stops.",
                [] { trafficStop(); }).exp()
        .action("Order Out, Hands Up", "The stopped driver steps out of the vehicle; use it again for hands up.", [] { orderOut(); }).exp()
        .action("Search", "What they really carry (their weapons).", [] { search(); })
        .action("Give a Ticket", "Ends the stop: they drive or walk off, and the game pays you $150.", [] { giveTicket(); }).exp()
        .action("Cuff", "Arrest them instead of writing a ticket.", [] { cuff(); });
    const int id = ui::create("Police Mode", "police");
    ui::get(id)
        .toggle("On Duty", &g_duty, "You're a police officer: the police ignore you and your wanted level stays at 0. Off "
                                    "puts Police Ignore You back as it was.", [] { dutyChanged(); }).noSave()
        .action("Next Step", "The one row to know: it does what comes next. On duty, stop the person you aim at or the vehicle "
                             "ahead, order out, cuff, escort, put in your vehicle, book. On a pad, without the menu: hold L2 (LT) and press Right. "
                             "A key can be set in Settings > Key Bindings.",
                [] { nextStep(); }).markNew("1.29.0")
        .val([] { return i18n::tr(nextText()); })
        .toggle("Arrest Assist", &g_assist, "An escorted suspect gets in when you do, and is booked when you stop at a station.")
        .markNew("1.29.0")
        .link("Police Stations", stations, "Every police and sheriff station, nearest first: teleport there.")
        .link("Station Locker", locker, "Call a real desk officer at the station, talk to them, and use the uniform, weapons and vehicle locker.")
        .link("Dispatch Calls", dispatch, "Bank and store robberies with two suspects and a hostage, and vehicle pursuits.")
        .link("Traffic Stop", traffic, "Pull a vehicle over, order the driver out, search, ticket or arrest.")
        .link("Backup", backup, "Officers who follow you and go after your suspects.")
        .action("Stop the Person", "Aim at someone (or face them): a first, second, then third warning, until their hands go up or they run. A driver steps out first.",
                [] { stopPerson(); })
        .action("Search", "What they really carry (their weapons).", [] { search(); })
        .action("Cuff", "The game's own handcuffs; where the game refuses them, the hands stay up.", [] { cuff(); })
        .action("Escort", "They walk behind you.", [] { escort(); })
        .action("Put in My Vehicle", "Into a back seat of your vehicle, or of the nearest one.", [] { putInCar(); })
        .action("Book Them", "At a police station (within 60 m): the suspect is removed from the scene. The game's cash system "
                             "pays $500 (+ $1,000 for a callout suspect) when available.", [] { book(); })
        .action("Release", "Let them go.", [] { release(); })
        .action("Rescue Hostage", "At the robbery scene, within 12 m. By itself once no robber is free.", [] { rescueHostage(); })
        .action("Take a Callout", "Dispatch picks a nearby bank or store robbery with two suspects and a hostage.",
                [] { callout(); })
        .toggle("Automatic Callouts", &g_callouts, "While on duty, calls come in by themselves: robberies and pursuits, one after the other.")
        .toggle("Radio and Voice", &g_voice, "Dispatch calls you by your officer number and your warnings are said aloud, with the voices installed in Windows.",
                [] { if (!g_voice) voice::hush(); }).markNew("1.30.0")
        .action("My Officer Number (RIO)...", "The seven figures dispatch calls you by.", [] {
            ui::textInput(i18n::tr("Officer number (7 figures):"), g_rio, [](const std::string& typed) {
                if (!validRio(util::trim(typed))) return util::notify("The officer number has 7 figures");
                g_rio = util::trim(typed);
                saveRio();
                radio(util::fmt(i18n::tr("Dispatch to officer %s: radio check, loud and clear.").c_str(), spokenRio().c_str()));
            });
        }).val([] { return g_rio; }).markNew("1.30.0")
        .info("Robbery Scene", "Current dispatch objective and scene status.", [] {
            if (!g_robbery) return i18n::tr("No active robbery callout");
            if (!g_sceneSpawned) return util::fmt(i18n::tr("En route to %s").c_str(), g_robberyName.c_str());
            return util::fmt(i18n::tr("%d suspects remaining; hostage %s").c_str(), int(alive(g_call)) + int(alive(g_call2)),
                             g_hostageSafe ? i18n::tr("safe").c_str() : alive(g_hostage) ? i18n::tr("held").c_str() : i18n::tr("down").c_str());
        })
        .info("Shift", "Arrests, tickets and callouts since the game started, and what the force paid you.", [] {
            return util::fmt(i18n::tr("%d arrests, %d tickets, %d callouts, $%lld").c_str(), g_arrests, g_tickets, g_callsDone,
                             (long long)g_earned);
        });
    return id;
}

// L2 and Right on the pad: the next step without the menu.
constexpr int kStepCombo = ui::kPadLT | 0x0008;

void draw() {
    if (!g_duty || ui::isOpen() || ui::hidden() || !ui::padHeld(ui::kPadLT)) return;
    static double s_at = -1;
    static std::string line;
    const double now = util::now();
    if (now - s_at >= 0.25 || now < s_at) {
        s_at = now;
        line = ui::padComboName(kStepCombo) + "   " + i18n::tr(nextText());
    }
    const float w = 0.34f / ui::winAspect(), h = 0.036f, x = 0.5f - w * 0.5f, y = 0.86f;
    ui::rect(x, y, w, h, 0x0A0713C8);
    ui::rect(x, y, w, ui::PY(2), ui::accent());
    ui::text(line, 0.5f, y + h * 0.54f, 0.017f, 0xFFFFFFFF, 1);
}

void tick(double now) {
    if (g_duty && !ui::isOpen() && ui::padComboPressed(kStepCombo)) nextStep();
    if (now < g_nextTick) return;
    g_nextTick = now + 0.5;
    if (g_duty && !g_preloaded.empty() && !g_preloadReadyReported &&
        std::all_of(g_preloaded.begin(), g_preloaded.end(), [](uint64_t key) { return game::modelLoaded(key); })) {
        g_preloadReadyReported = true;
        util::log("police: service models ready");
    }
    if (g_duty) {
        player::State& s = player::state();
        if (!s.policeIgnore) {
            s.policeIgnore = true;
            PLAYER::SET_POLICE_IGNORE_PLAYER(game::me(), TRUE);
        }
        if (engine::world::wantedLevel() > 0) PLAYER::CLEAR_PLAYER_WANTED_LEVEL(game::me());
    }
    if (game::exists(g_sus) || g_susBlip) {
        if (!alive(g_sus)) {
            if (game::exists(g_sus)) util::notify("The person you stopped is down");
            forgetSuspect();
        } else if (g_step <= 1 && distTo(g_sus) > 120.f) {
            util::notify("They got away");
            forgetSuspect();
        } else suspectTick(now);
    }
    if (g_waiting.valid()) {
        if (!alive(g_waiting)) g_waiting = Ped{};
        else if (distTo(g_waiting) > 150.f) {  // you left with the other one: a patrol takes this one in
            const Ped p = g_waiting;
            if (bookPerson(p, i18n::tr("the station, by a patrol"))) g_waiting = Ped{};
        } else if (!alive(g_sus) && distTo(g_waiting) < 25.f) takeBack(g_waiting);
    }
    if (g_robbery) {
        if (g_sceneSpawned) {
            sceneTick(now);
            if (g_call.valid() && !alive(g_call)) {
                if (game::exists(g_call)) util::notify("Armed robber is down");
                g_call = Ped{}; dropBlip(g_call1Blip);
            }
            if (g_call2.valid() && !alive(g_call2)) {
                if (game::exists(g_call2)) util::notify("Fleeing robber is down");
                g_call2 = Ped{}; dropBlip(g_call2Blip);
            }
            if (!g_hostageSafe && g_hostage.valid() && !alive(g_hostage)) {
                util::notify("Hostage is down. Secure the scene and arrest any surviving suspects");
                dropBlip(g_hostageBlip);
            }
            finishRobberyIfReady();
        } else if (!g_sceneSpawning && now >= g_sceneAt && flatDist(myPos(), g_robberySite) <= 70.f) {
            g_sceneSpawning = true;
            if (!jobs::post("Robbery scene", [] { spawnRobberyScene(); })) g_sceneSpawning = false;
        }
        const bool custody = inCustody(g_call) || inCustody(g_call2);  // on the way to the station with one of them
        if (g_sceneSpawned && !custody && flatDist(myPos(), g_robberySite) > 450.f) {
            clearRobbery(true, "abandoned");
        }
    }
    if (g_pursuit.valid()) {
        if (!alive(g_pursuit)) {
            const bool existed = game::exists(g_pursuit);
            if (existed) ++g_callsDone;
            if (g_sus == g_pursuit) forgetSuspect();
            clearPursuit(existed ? "suspect down" : nullptr);
        } else if (!(g_sus == g_pursuit) && distTo(g_pursuit) > 700.f) {
            clearPursuit("the suspect got away");
        }
    }
    for (size_t i = 0; i < g_backup.size();) {
        if (alive(g_backup[i])) { ++i; continue; }
        if (i < g_backupBlips.size()) { dropBlip(g_backupBlips[i]); g_backupBlips.erase(g_backupBlips.begin() + long(i)); }
        g_backup.erase(g_backup.begin() + long(i));
    }
    if (!g_robbery) g_backupEngaged = false;
    else if (g_sceneSpawned && g_fight && !g_backupEngaged && backupAlive() > 0 && alive(g_call) &&
             flatDist(myPos(), g_robberySite) < 100.f) {
        g_backupEngaged = true;  // once per scene: the backup goes after the armed robber by itself
        backupEngage();
    }
    if (alive(g_sus) || alive(g_waiting)) g_nextCallout = (std::max)(g_nextCallout, now + 20.0);  // one thing at a time
    if (g_duty && g_callouts && !g_robbery && !alive(g_pursuit) && now >= g_nextCallout) {
        g_nextCallout = now + kBetweenCallouts;
        callout();
    }
}

void reset() {
    if (g_duty) {
        player::State& s = player::state();
        s.policeIgnore = g_prevIgnore;
        if (game::exists(game::me())) PLAYER::SET_POLICE_IGNORE_PLAYER(game::me(), s.policeIgnore ? TRUE : FALSE);
    }
    g_duty = false;
    voice::hush();
    g_lockerAnywhere = false;
    dropBlip(g_stationBlip);
    g_orderedOut = false;
    for (const Ped& p : {g_sus, g_waiting}) if (game::exists(p)) letGo(p);
    for (const Ped& p : g_crowd) if (game::exists(p)) letGo(p);
    if (game::exists(g_hostage)) letGo(g_hostage);
    g_crowd.clear();
    g_waiting = Ped{};
    g_car = Vehicle{};
    g_warn = 0;
    g_answerAt = g_cuffCheck = 0;
    g_inside = g_fight = false;
    for (Ped p : {g_call, g_call2, g_hostage, g_deskOfficer})
        if (game::exists(p) && game::spawnedByKerosene(p)) { Entity e = p; game::deleteEntity(e); }
    dropBlip(g_susBlip);
    clearRobberyBlips();
    dropBlip(g_deskBlip);
    dismissBackup();
    dropBlip(g_pursuitBlip);
    g_pursuit = Ped{};
    g_backupEngaged = false;
    g_tickets = 0;
    for (uint64_t key : g_preloaded) game::releaseModel(key);
    g_preloaded.clear();
    g_preloadReadyReported = false;
    g_sus = Ped{};
    g_call = Ped{};
    g_call2 = Ped{};
    g_hostage = Ped{};
    g_deskOfficer = Ped{};
    g_robbery = g_sceneSpawned = g_sceneSpawning = g_hostageSafe = false;
    g_step = 0;
}
}  // namespace police
