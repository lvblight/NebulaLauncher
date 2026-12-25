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
#include <fstream>
#include <cmath>
#include <deque>

namespace police {
namespace {
using engine::Handle;

bool g_duty = false;
bool g_radar = false;           // reads the speed of the vehicle ahead; on with the duty
bool g_prevIgnore = false;
bool g_lockerAnywhere = true;
bool g_callouts = true;       // callouts come in by themselves while on duty
constexpr double kFirstCallout = 20.0;
int g_every = 100;            // seconds between two calls
int g_sceneSize = 1, g_giveUp = 1;  // how many suspects, how easily they give up: 0 less, 1 normal, 2 more
bool g_teamArrests = true, g_shield = true, g_byCar = false;  // 1.33.0: the team acts by itself, your shots don't hurt it, it comes by car
  // seconds: after going on duty, after the last one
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

// 1.32.0: six kinds of call, seen from the street, and a team of your own.
enum Op { kBank, kStore, kDrugs, kHouse, kAttack, kSwat, kOfficer, kBrawl, kThief, kOpCount };
struct OpInfo {
    const char* title;
    const char* call;       // what the radio says (officer number, place)
    const char* notice;     // what the corner says (place, metres)
    int suspects;
    bool hostages, hot, evidence, alarm;  // hot: they shoot at the first officer they see
    int64_t bonus;
    bool armed = true;
};
const OpInfo kOps[] = {
    {"Bank robbery", "Dispatch to officer %s. Bank robbery in progress, %s. Armed suspects, hostages. Respond at once.",
     "Bank robbery at %s, %d m away (pink objective)", 4, true, false, false, true, 4000},
    {"Store robbery", "Dispatch to officer %s. Store robbery in progress, %s. Armed suspects, hostages. Respond at once.",
     "Store robbery at %s, %d m away (pink objective)", 2, true, false, false, true, 2000},
    {"Drug recovery", "Dispatch to officer %s. Drug deal reported at %s. Stop the dealers and seize the goods.",
     "Drug recovery at %s, %d m away: stop the dealers, then seize the goods", 4, false, false, true, false, 3000},
    {"House raid", "Dispatch to officer %s. You have a warrant for %s. Knock, announce yourself, search the place.",
     "House raid at %s, %d m away: go to the door and announce yourself", 3, false, false, true, false, 3000},
    {"Armed attack", "Dispatch to officer %s. Shots fired at %s! People are hurt. All units respond.",
     "Armed attack at %s, %d m away: stop the shooters", 4, false, true, false, false, 4000},
    {"SWAT raid", "Dispatch to officer %s. SWAT raid on a gang at %s. Your team meets you on site.",
     "SWAT raid at %s, %d m away: your team meets you there", 6, false, false, true, false, 6000},
    {"Officer in trouble", "Dispatch to officer %s. Officers under fire, %s! Respond at once.",
     "Officers under fire at %s, %d m away: help them", 3, false, false, false, false, 4000},
    {"Street fight", "Dispatch to officer %s. Fight in the street, %s. Separate them and make your arrests.",
     "Street fight at %s, %d m away: separate them", 4, false, false, false, false, 1500, false},
    {"Bag thief", "Dispatch to officer %s. A thief on foot, %s. Catch up with him.",
     "Bag thief at %s, %d m away: he runs when he sees you", 1, false, false, false, false, 1500, false},
};
int g_op = kStore;
std::vector<Ped> g_gang;      // the suspects after the first two
std::vector<int> g_gangBlips;
std::vector<Ped> g_held;      // in handcuffs on the pavement: a patrol takes them when you leave
std::vector<Ped> g_victims;   // passers-by who scream and run
bool g_breached = false;      // house raid: you announced yourself
int g_evidence = 0;           // 0 none, 1 to seize, 2 seized
bool g_useInside = true;      // Robberies Inside (only where locations.txt says you can walk in)
// 1.35.0: scenes that live, getaways, pursuits with police cars, papers to judge, police allies
Vector3 g_site{};             // the building itself, and whether you can walk into it
bool g_siteOpen = false;
enum Part { pThreat, pLoot, pWatch };
struct Role { Ped p; int part = pThreat; double next = 0; bool begun = false; };
std::vector<Role> g_roles;
std::vector<Vector3> g_room;  // the free places of the scene
double g_liveAt = 0, g_seenAt = 0, g_decideAt = 0;
int g_getaway = 0;            // 0 no, 1 running to the car, 2 driving, 3 on foot
double g_getawayAt = 0;
Vehicle g_getCar;
struct Unit { Vehicle v; Ped cop[2]; int blip = 0; double told = 0, slow = 0; bool plain = false; };
std::vector<Unit> g_units;
bool g_unitsAsked = false, g_chaseFoot = false;
double g_chaseAt = 0, g_chaseTold = 0, g_chaseSlow = 0, g_bailAt = 0;
Vector3 g_chaseTo{};
Vehicle g_stopCar;            // the vehicle you pulled over
Vector3 g_pullTo{};
double g_pullAt = 0, g_showPapers = 0;
struct Ally { Ped p; int blip = 0; };
std::vector<Ally> g_allies;
double g_allyAt = 0;
int g_pick = 0;               // the choice shown near a person
// 1.36.0: what you and the suspect play together: 1 the handcuffs, 2 into the cell.
struct Motion { int kind = 0, stage = 0; double at = 0, still = 0; Ped p; Vector3 door{}, last{}; };
Motion g_motion;
float g_black = 0.f;          // the screen, while the cell door closes
std::string g_card;
double g_cardUntil = 0;
struct Post { Vehicle v; Ped cop[2]; int blip[2] = {}; double told = 0; };
std::vector<Post> g_cordon;   // the police cars around a scene
double g_cordonAt = 0, g_askAt = -60;
std::vector<uint32_t> g_putAway;  // your own handguns, given back when you go off duty
void dropCordon();
void makeCordon();
void roles();
void startGetaway();
bool startChase(const Ped& drv);
void dropUnits();
void suspectSays(const char* line) { if (g_voice) voice::say(voice::Who::Suspect, i18n::tr(line), 85); }
double g_screamAt = 0, g_helpAt = 0, g_alarmEnd = 0;
int g_teamKind = 0, g_teamSize = 4;
bool g_teamHold = false;
std::vector<double> g_mateAt; // when each officer was last told something
// 1.33.0: what each officer of the team is doing. The game's own police AI is taken off them (it turns on you), so
// everything they do is decided here: follow, aim, fight, walk up to someone and arrest them, arrive by car.
enum Job { jFollow, jAim, jFight, jArrest, jRide };
struct Mate { Job job = jFollow; Ped target; double since = 0, told = 0, reached = 0; };
std::vector<Mate> g_mates;
std::vector<Ped> g_yield;     // suspects with their hands up, waiting for handcuffs
struct CuffLook { Ped p; double at; int tries; };
std::vector<CuffLook> g_cuffLooks;
struct TeamCar { Vehicle v; double until; };
std::vector<TeamCar> g_teamCars;
bool g_assault = false;       // SWAT raid: you gave the assault
double g_stunEnd = 0, g_flashAt = -10, g_talkAt = 0, g_oursAt = 0;
double g_sayAt = 0;           // the last "drive to the station"

constexpr float kStationRange = 60.f;
constexpr int64_t kBookingPay = 500, kCalloutBonus = 1000, kTicketPay = 150, kPursuitBonus = 1500;
constexpr int kPursuitStyle = 1074528293 | 256 | 512 | 2097152;  // Auto Drive's "Aggressive" style: fast, cuts through
constexpr int kCalmStyle = 786603;                               // Auto Drive's "Calm" style: obeys traffic

struct Weapon { uint32_t hash; const char* name; };
const Weapon kServiceWeapons[] = {
    {0x5BCC9B46u, "Stun Gun"}, {0xC911BFE8u, "Compact Pistol"}, {0x304358EDu, "Baton"}, {0xF83634D3u, "Combat Shotgun"}, {0xB4CEB6BDu, "Carbine Rifle"},
    {0xEBA4BBDEu, "Flashlight"},
};
constexpr int kServiceCount = int(sizeof kServiceWeapons / sizeof kServiceWeapons[0]);
// Worker fiber: what an officer carries. The body has two places for handguns: yours are put away for the shift and given
// back when you go off duty (also after a restart). Long guns and melee go only in free places.
std::wstring putAwayPath() { return util::dataDir() + L"police_put_away.txt"; }
void loadPutAway() {
    if (!g_putAway.empty()) return;
    std::ifstream in(putAwayPath());
    uint32_t w = 0;
    while (in >> w) if (w) g_putAway.push_back(w);
}
void giveService(bool tell) {
    loadPutAway();
    std::vector<uint32_t> kit;
    for (const Weapon& w : kServiceWeapons) kit.push_back(w.hash);
    const std::vector<uint32_t> away = weapons::kitOn(game::me(), kit);
    for (uint32_t w : away) if (std::find(g_putAway.begin(), g_putAway.end(), w) == g_putAway.end()) g_putAway.push_back(w);
    if (!away.empty()) {
        std::ofstream out(putAwayPath());
        for (uint32_t w : g_putAway) out << w << "\n";
    }
    const std::vector<uint32_t> have = weapons::carriedList(game::me());
    int n = 0;
    for (uint32_t w : kit) n += std::find(have.begin(), have.end(), w) != have.end() ? 1 : 0;
    if (tell || n) util::notify("Service weapons: %d of %d (stun gun included)", n, kServiceCount);
}
void giveBack() {
    loadPutAway();
    if (g_putAway.empty()) return;
    weapons::kitOn(game::me(), g_putAway);
    const std::vector<uint32_t> have = weapons::carriedList(game::me());
    for (uint32_t w : g_putAway) if (std::find(have.begin(), have.end(), w) == have.end()) return;  // not all: tried again next time
    g_putAway.clear();
    DeleteFileW(putAwayPath().c_str());
}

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
    // 1.35.0: every other police version of vehicles.txt (the team's cars are the first ten: keep their order)
    {"Police Stanier", 0xBF0A70C52349C98Full, 0x8BDE041Cu}, {"Police Stanier (2)", 0xBF0A70C52349C98Full, 0x2CA274DEu},
    {"Police Stanier (3)", 0xBF0A70C52349C98Full, 0x7F8AE636u}, {"Police Stanier (4)", 0xBF0A70C52349C98Full, 0xD75192A7u},
    {"Police Buffalo (2)", 0x006FB8715D528CAEull, 0x84F29776u}, {"Police Buffalo (3)", 0x006FB8715D528CAEull, 0x6FCFC207u},
    {"Police Lowline (2)", 0xE72C86983FEF4C16ull, 0xFEB8CA15u}, {"Police Lowline (3)", 0xE72C86983FEF4C16ull, 0xF8C7DE61u},
    {"Police Lowline (4)", 0xE72C86983FEF4C16ull, 0xA8CE1EF9u}, {"Police Lowline (5)", 0xE72C86983FEF4C16ull, 0x8FAD92A8u},
    {"Police Lowline (6)", 0xE72C86983FEF4C16ull, 0xAA183385u}, {"Police Gauntlet (2)", 0x1E4C5B339626C217ull, 0x829DF565u},
    {"Police Bison 1800 (2)", 0x090032E09079F6FEull, 0x916E4C03u}, {"Police Riot (2)", 0x0BB9FDEFC4BDE3DBull, 0x178648E1u},
    {"Police Riot (3)", 0x0BB9FDEFC4BDE3DBull, 0x07EC61DCu}, {"Police Blast", 0xFDA9BEA1D416F987ull, 0x825481B7u},
    {"Police Brigade", 0x813B4B530E463889ull, 0x86A3B6EDu}, {"Police APC", 0x3E44C05A19E2EBBDull, 0xC1445B20u},
    {"Police Rhode", util::modelKey("rhode"), 0xAD63973Au}, {"Police Verus", util::modelKey("verus"), 0xB129588Au},
    {"Police Buzzard", 0x964E35F77D2E6F77ull, 0xFB5578D8u}, {"Police Lurepredator (boat)", 0x4788466D317AC90Cull, 0x283E04D0u},
    {"Coast Guard Granger 3600LX", 0xEAA63C6E490A96D5ull, 0x09BB8533u},
};

struct Uniform { const char* name; const char* model; };
const Uniform kUniforms[] = {
    {"Mendez", "cs_mendez"},
    {"Patrol Officer (man)", "ie_copsc_m_00"}, {"Patrol Officer (woman)", "ie_copsc_f_00"},
    {"Officer (man, 2)", "ie_copsc_m_01"}, {"Officer (woman, 2)", "ie_copsc_f_01"},
    {"Deputy Preci", "cs_deputy_preci"}, {"Deputy Giordano", "cs_deputy_giordano"},
    {"Vice City Police (man)", "s_m_x_vc_policedispatch_00"}, {"Vice City Police (woman)", "s_f_x_vc_policedispatch_00"},
    {"Vice City Motorcycle Police (man)", "s_m_x_vc_policebike_00"}, {"Vice City Motorcycle Police (woman)", "s_f_x_vc_policebike_00"},
    {"Vice City Police Pilot", "s_m_x_vc_policehelicopter_00"}, {"Vice City Tactical Officer", "s_m_x_vc_tacticallight_00"},
    {"Vice Beach Police (man)", "s_m_x_vb_policedispatch_00"}, {"Vice Beach Police (woman)", "s_f_x_vb_policedispatch_00"},
    {"Vice Beach Beach Patrol (man)", "s_m_x_vb_policebeach_00"}, {"Vice Beach Beach Patrol (woman)", "s_f_x_vb_policebeach_00"},
    {"Airport Police (man)", "s_m_x_vd_policeairport_00"}, {"Airport Police (woman)", "s_f_x_vd_policeairport_00"},
    {"Airport Tactical Officer", "s_m_x_vd_policeairporttacticallight_00"},
    {"SWAT (heavy)", "s_m_x_aa_armoredswat_00"}, {"SWAT (light)", "s_m_x_aa_lightarmoredswat_00"}, {"SWAT (assault)", "s_m_x_vd_tacticalheavy_00"},
    {"Kelly County Police", "s_m_x_kc_policedispatch_00"}, {"Kelly County Police Boat Crew", "s_m_x_kc_policeboat_00"},
    {"Leonard County Police", "s_m_x_lc_policedispatch_00"}, {"Watson Bay Police", "s_m_x_wb_policedispatch_00"},
    {"Hamlet Police", "s_m_x_ha_policedispatch_00"}, {"Belville Police", "s_m_x_bv_policedispatch_00"},
    {"Capri Police", "s_m_x_ca_policedispatch_00"}, {"Waning Sands Police", "s_m_x_ws_policedispatch_00"},
    {"Park Ranger (man)", "s_m_x_aa_parkranger_00"}, {"Park Ranger (woman)", "s_f_x_aa_parkranger_00"},
    {"Wilderness Ranger", "s_m_x_aa_wildernessranger_00"},
};

bool alive(const Ped& p) { return game::exists(p) && !PED::IS_PED_DEAD_OR_DYING(p, TRUE); }
// A character of the mission being played. Anyone Zenix made or took over is kept by the same mark, so the robbers and
// the pursuit's driver were taken for one until 1.30.0 and couldn't be arrested.
bool storyMission(const Ped& p) {
    if (game::spawnedByKerosene(p)) return false;
    for (const Ped& ours : {g_sus, g_waiting, g_call, g_call2, g_hostage, g_pursuit}) if (p == ours) return false;
    if (std::find(g_gang.begin(), g_gang.end(), p) != g_gang.end()) return false;
    return ENTITY::GET_ENTITY_POPULATION_TYPE(p) == 7;
}
bool in(const std::vector<Ped>& v, const Ped& p) { return std::find(v.begin(), v.end(), p) != v.end(); }
bool robber(const Ped& p) { return p.valid() && (p == g_call || p == g_call2 || in(g_gang, p)); }
std::vector<Ped> robbers() {
    std::vector<Ped> all;
    for (const Ped& p : {g_call, g_call2}) if (p.valid()) all.push_back(p);
    all.insert(all.end(), g_gang.begin(), g_gang.end());
    return all;
}
bool hostage(const Ped& p) {
    return p.valid() && (p == g_hostage || std::find(g_crowd.begin(), g_crowd.end(), p) != g_crowd.end());
}
void drawGun(const Ped& p);  // the best weapon they carry, in hand
bool inCustody(const Ped& p) { return p.valid() && (p == g_waiting || in(g_held, p) || in(g_yield, p) || (p == g_sus && g_step >= 1)); }

std::string spokenRio() {
    std::string s;
    for (char c : g_rio) { if (!s.empty()) s += ", "; s += c; }
    return s;
}
bool onFoot() { return !engine::ped::inAnyVehicle(toHandle(game::me())); }
void gesture(const char* name) { if (onFoot()) gestures::play(name); }  // your own movement (gestures.inc)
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

int robbersAlive() { int n = 0; for (const Ped& p : robbers()) n += alive(p) ? 1 : 0; return n; }
int robbersFree() { int n = 0; for (const Ped& p : robbers()) n += alive(p) && !inCustody(p) ? 1 : 0; return n; }
bool anyRobberAlive() { return robbersAlive() > 0; }
void clearRobberyBlips() {
    dropBlip(g_callBlip);
    dropBlip(g_call1Blip);
    dropBlip(g_call2Blip);
    dropBlip(g_hostageBlip);
    for (int& b : g_gangBlips) dropBlip(b);
    g_gangBlips.clear();
}
void clearRobbery(bool notify, const char* why = nullptr) {
    g_yield.clear();  // never handcuffed: they go
    g_roles.clear();
    g_room.clear();
    g_seenAt = g_decideAt = g_liveAt = 0;
    g_getaway = 0;
    if (game::exists(g_getCar)) ENTITY::SET_ENTITY_AS_MISSION_ENTITY(g_getCar, FALSE, TRUE);
    g_getCar = Vehicle{};
    g_assault = false;
    g_stunEnd = 0;
    std::vector<Ped> people = robbers();
    people.push_back(g_hostage);
    people.insert(people.end(), g_crowd.begin(), g_crowd.end());
    for (const Ped& p : people) if (alive(p) && !inCustody(p)) {  // until 1.30.0 a suspect in your car was let go here
        letGo(p);
        TASK::TASK_WANDER_STANDARD(p, 10.f, 10);
    }
    g_crowd.clear();
    for (const Ped& p : g_victims) if (game::exists(p)) ENTITY::SET_ENTITY_AS_MISSION_ENTITY(p, FALSE, TRUE);
    g_victims.clear();
    g_gang.clear();
    g_breached = false;
    g_evidence = 0;
    g_alarmEnd = 0;
    alarm::stop();
    g_inside = g_fight = false;
    g_nextCallout = (std::max)(g_nextCallout, util::now() + double(g_every));
    clearRobberyBlips();
    g_call = Ped{};
    g_call2 = Ped{};
    g_hostage = Ped{};
    g_robbery = g_sceneSpawned = g_sceneSpawning = g_hostageSafe = false;
    g_robberyName.clear();
    dropCordon();
    if (notify) util::notify("Call %s", i18n::tr(why ? why : "cleared").c_str());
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
    g_stopCar = Vehicle{};
    g_pullAt = g_showPapers = 0;
    g_pick = 0;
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

bool interiorsKnown();
bool isInterior(int id);
bool floorUnder(const Vector3& p, Vector3* out);
bool insideSpot(const Vector3& site, float streetZ, Vector3* out, int* interior);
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
    Vector3 floor;
    if (interiorsKnown() && isInterior(INTERIOR::GET_INTERIOR_FROM_ENTITY(game::me()))) pos = game::offset(game::me(), 0.f, 2.5f, 0.f);  // inside with you
    else if (streetSpot(st.pos, &pos)) { if (floorUnder(game::vec(pos.x, pos.y, pos.z + 1.6f), &floor)) pos.z = floor.z + 1.f; }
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
        for (const Ped& r : robbers())  // at a robbery: its robbers before the passers-by
            if (alive(r) && (!inCustody(r) || in(g_yield, r)) && distTo(r) < 25.f && (!alive(p) || distTo(r) < distTo(p))) p = r;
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
    gesture("Halt");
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
        if (robber(g_sus) && g_step == 2 && robber(p)) {  // stays put, in handcuffs
            if (alive(g_waiting)) g_held.push_back(g_waiting);
            g_waiting = g_sus;
        }
        else if (alive(g_sus) && g_step >= 2) return util::notify("Finish with the suspect you have first, or release them");
        forgetSuspect();
    } else if (g_step >= 2) return util::notify("They are in handcuffs already");
    g_sus = p;
    if (in(g_yield, p)) {  // hands up already
        g_yield.erase(std::find(g_yield.begin(), g_yield.end(), p));
        for (Mate& m : g_mates) if (m.job == jArrest && m.target == p) m.job = jFollow;
        g_step = 1;
        g_orderAt = util::now();
        blipOn(p, g_susBlip, "blip_style_heat_vehicle");
        return util::notify("They surrender: hands up. Walk up and cuff them");
    }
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
    gesture("Frisk");
    const std::string found = weapons::inventory(g_sus);
    util::notify("Search: %s", found.empty() ? i18n::tr("nothing found").c_str() : found.c_str());
}

void cuff() {
    if (!needSuspect()) return;
    if (distTo(g_sus) > 4.f) return util::notify("Get closer to cuff them (4 m)");
    if (engine::ped::inAnyVehicle(toHandle(g_sus))) return util::notify("Get them out of the vehicle first");
    if (g_step < 1) return util::notify("They haven't surrendered: give the next warning");
    if (g_motion.kind) return;
    g_motion = Motion{};
    g_motion.kind = 1;
    g_motion.at = util::now();
    g_motion.p = g_sus;
    shout("Turn around! Hands behind your back!");
    if (onFoot() && distTo(g_sus) > 1.1f) TASK::TASK_GO_TO_ENTITY(game::me(), g_sus, 2500, 0.7f, 1.f);
}
// The handcuffs close: called once you stand behind them.
void cuffsOn() {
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
    if (g_motion.kind) return;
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
    if (g_step == 4 && engine::ped::inAnyVehicle(toHandle(g_sus))) return;  // sits there already
    Vehicle v = game::vehicle();
    if (!game::exists(v)) {
        const std::vector<Vehicle> nearby = game::nearbyVehicles(10.f, 1);
        if (!nearby.empty()) v = nearby[0];
    }
    if (!game::exists(v)) return util::notify("No vehicle within 10 m");
    if (distTo(g_sus) > 15.f) return util::notify("Bring them within 15 m of the vehicle (Escort)");
    for (int seat : {2, 1, 0}) {
        if (!engine::vehicle::seatFree(toHandle(v), seat)) continue;
        engine::ped::clearTasks(toHandle(g_sus), false);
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

Vector3 frontOf(const Vector3& site, const Vector3& street);
int64_t papersBonus(const Ped& p);  // 1.34.0, with the career
int64_t rankPay(int64_t amount);

// The person leaves the scene in custody: counted, paid, and the callout they belong to moves on.
bool bookPerson(const Ped booked, const std::string& where) {
    const bool wasCall = robber(booked), wasPursuit = booked == g_pursuit;
    Entity e = booked;
    if (!game::deleteEntity(e)) return false;
    ++g_arrests;
    int64_t pay = kBookingPay + papersBonus(booked);
    if (wasCall) {
        if (booked == g_call) { g_call = Ped{}; dropBlip(g_call1Blip); }
        else if (booked == g_call2) { g_call2 = Ped{}; dropBlip(g_call2Blip); }
        else for (size_t i = 0; i < g_gang.size(); ++i) if (g_gang[i] == booked) {
            if (i < g_gangBlips.size()) { dropBlip(g_gangBlips[i]); g_gangBlips.erase(g_gangBlips.begin() + long(i)); }
            g_gang.erase(g_gang.begin() + long(i));
            break;
        }
        pay += kCalloutBonus;
        finishRobberyIfReady();
    }
    if (wasPursuit) {
        g_pursuit = Ped{};
        dropBlip(g_pursuitBlip);
        ++g_callsDone;
        pay += kPursuitBonus;
    }
    g_nextCallout = (std::max)(g_nextCallout, util::now() + double(g_every));
    util::notify("Booked at %s. Arrests: %d", where.c_str(), g_arrests);
    pay = rankPay(pay);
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
    if (g_motion.kind) return;
    g_motion = Motion{};
    g_motion.kind = 2;
    g_motion.at = g_motion.still = util::now();
    g_motion.p = g_sus;
    Vector3 street;
    g_motion.door = game::offset(game::me(), 0.f, 7.f, 0.f);
    if (streetSpot(st.pos, &street)) {
        const Vector3 at = frontOf(st.pos, street);
        if (flatDist(at, myPos()) < 45.f && std::fabs(at.z - myPos().z) < 6.f) g_motion.door = at;
    }
    if (engine::ped::inAnyVehicle(toHandle(g_sus))) engine::ped::leaveVehicle(toHandle(g_sus));
    if (!onFoot()) engine::ped::leaveVehicle(toHandle(game::me()));
    util::notify("Take them to the door: into the cell");
}

void release() {
    if (!needSuspect()) return;
    const Ped p = g_sus;
    letGo(p);
    TASK::TASK_WANDER_STANDARD(p, 10.f, 10);
    forgetSuspect();
    if (robber(p)) clearRobbery(true, "cancelled");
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
        g_radar = true;
        jobs::post("Service weapons", [] { giveService(false); });
    } else {
        s.policeIgnore = g_prevIgnore;
        PLAYER::SET_POLICE_IGNORE_PLAYER(game::me(), s.policeIgnore ? TRUE : FALSE);
        voice::hush();
        g_motion = Motion{};
        g_black = 0.f;
        dropCordon();
        jobs::post("Your weapons", [] { giveBack(); });
        util::notify("Off duty. Arrests this shift: %d, callouts: %d", g_arrests, g_callsDone);
    }
}

std::vector<locations::Place> opPlaces(int op) {
    static const std::vector<const char*> kWhere[] = {
        {"state bank", "brothers bank", "fleeca", "national bank", "lombank"},  // "bank" also finds Riverbank and Fairbanks
        {"convenience", "supermarket", "grocery", "market", "food mart", "general store", "ltd", "xero"},
        {"warehouse", "storage", "junkyard", "scrap", "salvage", "dock", "motel", "self storage", "industrial"},
        {"apartment", "house", "villa", "mansion", "trailer", "condo", "residence", "motel"},
        {"mall", "plaza", "shopping", "club", "bar", "hotel", "park", "pier"},
        {"mansion", "warehouse", "factory", "storage", "villa", "hangar", "salvage", "industrial"},
        {"motel", "liquor", "gas", "garage", "warehouse", "store", "market"},
        {"bar", "club", "beach", "park", "pier", "plaza", "motel"},
        {"mall", "plaza", "market", "shopping", "park", "hotel", "store"},
    };
    std::vector<locations::Place> out;
    const Vector3 at = myPos();
    const auto add = [&](const std::vector<locations::Place>& found) {
        for (const locations::Place& p : found) {
            if (flatDist(p.pos, at) < 180.f) continue;
            if (std::none_of(out.begin(), out.end(), [&](const locations::Place& x) { return flatDist(x.pos, p.pos) < 5.f; })) out.push_back(p);
        }
    };
    for (const char* q : kWhere[op]) add(locations::find(q, at, 40));
    // In town: any within 2.5 km. In the country there may be none that near: the three nearest then.
    const auto nearer = [&](const locations::Place& a, const locations::Place& b) { return flatDist(a.pos, at) < flatDist(b.pos, at); };
    std::sort(out.begin(), out.end(), nearer);
    size_t inTown = 0;
    while (inTown < out.size() && flatDist(out[inTown].pos, at) <= 2500.f) ++inTown;
    out.resize((std::min)(out.size(), (std::max)(inTown, size_t(3))));
    // A scene needs a street: a place without a road beside it is no call at all.
    out.erase(std::remove_if(out.begin(), out.end(), [](const locations::Place& p) { Vector3 s; return !streetSpot(p.pos, &s); }), out.end());
    return out;
}

void startOp(int op) {
    if (!g_duty) return util::notify("Go on duty before taking a callout");
    if (g_robbery) return util::notify("Finish the current call first (objective marker on the map)");
    const std::vector<locations::Place> places = opPlaces(op);
    if (places.empty()) return util::notify("Dispatch: nowhere for that call around here");
    std::vector<locations::Place> open;  // a robbery: rather where you can walk in
    if (g_useInside && kOps[op].hostages) for (const locations::Place& x : places) if (x.inside) open.push_back(x);
    const std::vector<locations::Place>& from = !open.empty() && rand() % 100 < 75 ? open : places;
    const locations::Place p = from[size_t(rand()) % from.size()];
    g_site = p.pos;
    g_siteOpen = p.inside;
    g_roles.clear();
    g_seenAt = g_decideAt = g_liveAt = 0;
    g_getaway = 0;
    Vector3 street = p.pos;
    streetSpot(p.pos, &street);
    g_op = op;
    g_robbery = true;
    g_sceneSpawned = g_sceneSpawning = g_hostageSafe = g_breached = false;
    g_sceneTries = g_evidence = 0;
    g_robberySite = street;
    g_robberyName = p.name;
    g_call = g_call2 = g_hostage = Ped{};
    g_gang.clear();
    g_yield.clear();
    g_assault = false;
    g_stunEnd = 0;
    gesture("Radio");
    blipAt(g_robberySite, g_callBlip, "blip_style_objective", "blip_objective");
    g_nextCallout = util::now() + double(g_every);
    radio(util::fmt(i18n::tr(kOps[op].call).c_str(), spokenRio().c_str(), p.name.c_str()));
    util::notify(kOps[op].notice, p.name.c_str(), int(flatDist(g_robberySite, myPos())));
}
void startRobbery(bool bank) { startOp(bank ? kBank : kStore); }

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

// Radians, the game's own unit (1.35.0: it was degrees, so everybody faced anywhere).
float headingTo(const Vector3& from, const Vector3& to) { return std::atan2(-(to.x - from.x), to.y - from.y); }
// Made too low (the pavement is higher than the road): back up, feet on the floor found before they were there.
void settle(const Ped& p, float floorZ) {
    static float s_feet = 1.f;
    Vector3 under;
    const Vector3 me = myPos();
    if (onFoot() && floorUnder(me, &under) && me.z - under.z > 0.6f && me.z - under.z < 1.3f) s_feet = me.z - under.z;
    const Vector3 at = game::coords(p);
    if (at.z < floorZ + s_feet - 0.2f || at.z > floorZ + s_feet + 1.f) game::teleport(p, game::vec(at.x, at.y, floorZ + s_feet + 0.03f));
}
// In front of the building's wall, not beside the road: from the road towards it, three metres before what stops the look.
Vector3 frontOf(const Vector3& site, const Vector3& street) {
    const float d = flatDist(site, street);
    Vector3 wall, floor;
    if (d < 4.f) return street;
    if (!meets(game::vec(street.x, street.y, street.z + 1.6f), game::vec(site.x, site.y, street.z + 1.6f), &wall)) return street;
    const float w = flatDist(wall, street) - 3.f;
    if (w < 1.f) return street;
    const Vector3 at = game::vec(street.x + (site.x - street.x) / d * w, street.y + (site.y - street.y) / d * w, street.z + 1.6f);
    return floorUnder(at, &floor) ? floor : street;
}

// The robbers keep the hostages covered until somebody shoots, comes too close or a last warning is refused.
[[maybe_unused]] void coverHostages() {
    g_aimAt = util::now();
    std::vector<Ped> held;
    if (alive(g_hostage)) held.push_back(g_hostage);
    for (const Ped& p : g_crowd) if (alive(p)) held.push_back(p);
    size_t i = 0;
    for (const Ped& r : robbers()) {
        if (!alive(r) || inCustody(r)) continue;
        const Vector3 at = game::coords(r);
        const Vector3 look = held.empty() ? myPos() : game::coords(held[i++ % held.size()]);
        if (kOps[g_op].armed) drawGun(r);
        if (kOps[g_op].armed && game::nativeOk(kAimAt))  // walks to where he stands, aiming; the zeros: no shooting, no flags
            TASK::TASK_GO_TO_COORD_WHILE_AIMING_AT_COORD(r, at, look, 1.f, 0.f, 0, 0, 0, Entity{});
        else TASK::TASK_STAND_STILL(r, -1);
    }
}
int backupAlive();
void finishRobberyIfReady();
void backupEngage();
void callTeam(int kind, int size);
void openFire() {
    if (g_fight) return;
    g_fight = true;
    std::vector<Ped> foes{game::me()};  // you, and the officers with you: they don't all shoot at one person
    for (const Ped& cop : g_backup) if (alive(cop)) foes.push_back(cop);
    size_t k = 0;
    for (const Ped& r : robbers()) {
        if (!alive(r) || inCustody(r)) continue;
        engine::ped::clearTasks(toHandle(r), false);
        hold(r);
        bodyguards::fighter(r, false);
        TASK::TASK_COMBAT_PED(r, foes[k++ % foes.size()], 0, 0, 0, 0);
    }
    if (!g_hostageSafe) {  // the hostages get down
        std::vector<Ped> down = g_crowd;
        down.push_back(g_hostage);
        for (const Ped& h : down) if (alive(h) && k) TASK::TASK_COWER(h, 600000, game::me(), 0);
    }
    if (!kOps[g_op].armed) return util::notify("They fight back!");
    radio(i18n::tr("Shots fired! Shots fired! Backup is allowed to engage."));
    util::notify("The suspects open fire!");
}

// The game's own loadout first: it arms anyone at once. One by one only where that gave nothing.
// By the game's own loadouts, in one frame each. 1.33.0 handed over one chosen pistol instead: the game took it back from
// everyone but you, after eight seconds of trying per person (log of 2026-12-22, 23:02).
constexpr uint32_t kBareHands = 0xA2719263u;
uint32_t gunOf(const Ped& p) { return WEAPON::GET_BEST_PED_WEAPON(p, FALSE, FALSE); }
void drawGun(const Ped& p) {
    const uint32_t gun = gunOf(p);
    if (gun && gun != kBareHands) WEAPON::SET_CURRENT_PED_WEAPON(p, gun, TRUE, 0, FALSE, FALSE, 0);
}
bool arm(const Ped& p, bool rifle = false) {
    for (int set : {rifle ? 2 : 0, 1, rifle ? 0 : 2}) {
        game::giveWeaponSet(p, set);
        WAIT(0);
        if (!alive(p)) return false;
        const uint32_t gun = gunOf(p);
        if (!gun || gun == kBareHands) continue;
        static int s_told = 0;
        if (s_told++ < 12) util::log("police: armed with loadout %d: best %08X, carries %s", set, gun, weapons::inventory(p).c_str());
        return true;
    }
    util::log("police: no loadout gave a weapon");
    return false;
}

// Spots you can see and walk to around a point of the street: a floor under each, nothing between it and the middle.
std::vector<Vector3> openSpots(const Vector3& c) {
    std::vector<Vector3> out;
    if (!game::nativeOk(kProbe)) return out;
    Vector3 mid = c;
    if (!floorUnder(game::vec(c.x, c.y, c.z + 1.f), &mid)) return out;
    for (float r : {2.5f, 5.f, 8.f, 11.f})
        for (int a = 0; a < 10; ++a) {
            const Vector3 p = game::vec(mid.x + r * std::cos(a * 0.6283f), mid.y + r * std::sin(a * 0.6283f), mid.z + 1.2f);
            Vector3 floor;
            if (meets(game::vec(mid.x, mid.y, mid.z + 1.2f), p, nullptr) || !floorUnder(p, &floor) || std::fabs(floor.z - mid.z) > 1.2f) continue;
            if (std::any_of(out.begin(), out.end(), [&](const Vector3& o) { return flatDist(o, floor) < 2.f; })) continue;
            out.push_back(floor);
        }
    return out;
}

std::initializer_list<const char*> suspectModels(int op, int i) {
    static const std::initializer_list<const char*> kCrime[] = {
        {"a_m_x_aa_criminalcitycrime_casual_mixed_mid_00", "a_m_x_aa_criminalcity_casual_mixed_mid_00"},
        {"a_m_y_aa_criminalinnercity_casual_mixed_low_00", "a_m_y_aa_criminalscammer_casual_mixed_low_00"}};
    static const std::initializer_list<const char*> kDealers[] = {
        {"g_m_m_cmp_drgkp_grd_00", "a_m_x_aa_criminalcitycrime_casual_mixed_mid_00"},
        {"g_m_m_cmp_ccart_grd_00", "a_m_y_aa_criminalinnercity_casual_mixed_low_00"}};
    static const std::initializer_list<const char*> kCartel[] = {
        {"g_m_m_coa_cartel_00", "a_m_x_aa_criminalcitycrime_casual_mixed_mid_00"},
        {"g_m_m_finalchapter_grd_00", "a_m_y_aa_criminalinnercity_casual_mixed_low_00"}};
    return op == kSwat ? kCartel[i % 2] : op == kDrugs || op == kHouse ? kDealers[i % 2] : kCrime[i % 2];
}

void addSuspect(const Ped& p) {
    hold(p);
    if (!g_call.valid()) { g_call = p; return blipOn(p, g_call1Blip, "blip_style_heat_vehicle"); }
    if (!g_call2.valid()) { g_call2 = p; return blipOn(p, g_call2Blip, "blip_style_heat_vehicle"); }
    int b = 0;
    blipOn(p, b, "blip_style_heat_vehicle");
    g_gang.push_back(p);
    g_gangBlips.push_back(b);
}

// The people around who aren't in the scene: they scream and run from it.
void panic(const Vector3& at, const Ped& from) {
    int n = 0;
    for (const Ped& p : game::nearbyPeds(110.f, 64)) {
        if (n >= 8 || !alive(p) || robber(p) || hostage(p) || in(g_backup, p) || !PED::IS_PED_HUMAN(p) || flatDist(game::coords(p), at) > 45.f ||
            engine::ped::inAnyVehicle(toHandle(p)) || ENTITY::GET_ENTITY_POPULATION_TYPE(p) == 7 || bodyguards::isBodyguard(p)) continue;
        TASK::TASK_FLEE_PED(p, from, 0, 0);
        g_victims.push_back(p);
        ++n;
    }
}

void spawnRobberyScene() {
    if (!g_robbery || !g_sceneSpawning) return;
    const OpInfo& op = kOps[g_op];
    const Vector3 building = g_site;
    Vector3 street;
    if (!streetSpot(building, &street)) {
        util::log("police: no road within 90 m of %s", g_robberyName.c_str());
        return clearRobbery(true, "ended: no way to reach that place by road");
    }
    int interior = 0;
    Vector3 floor;
    std::vector<Vector3> room;
    g_inside = g_useInside && g_siteOpen && op.hostages && insideSpot(building, street.z, &floor, &interior);
    if (g_inside) {
        room = roomAround(floor, interior);
        if (room.size() < 4) g_inside = false;
    }
    if (!g_inside) {
        // An inside that isn't loaded yet from this far: look again as you come nearer.
        if (g_useInside && g_siteOpen && op.hostages && flatDist(myPos(), building) > 35.f) {
            g_sceneSpawning = false;
            g_sceneAt = util::now() + 1.0;
            return;
        }
        street = frontOf(building, street);
        room = openSpots(street);
        // The ground is loaded as you come near: from further off, look again in a moment.
        if (room.size() < 5 && flatDist(myPos(), street) > 40.f) {
            g_sceneSpawning = false;
            g_sceneAt = util::now() + 1.0;
            return;
        }
    }
    const size_t found = room.size();
    const int suspects = op.suspects < 2 ? op.suspects : std::clamp(int(op.suspects * (g_sceneSize == 0 ? 0.6f : g_sceneSize == 2 ? 1.5f : 1.f) + 0.5f), 1, 9);
    const int people = suspects + (op.hostages ? 3 : 0) + 3;
    for (int i = int(room.size()); i < people; ++i) {  // too few free places: close together, each on the floor that is there
        Vector3 at = game::vec(street.x + float(i % 4) * 1.6f - 2.4f, street.y + float(i / 4) * 1.6f - 1.6f, street.z), on;
        if (floorUnder(game::vec(at.x, at.y, at.z + 1.6f), &on)) at = on;
        room.push_back(at);
    }
    g_room = room;
    g_robberySite = g_inside ? floor : street;
    blipAt(g_robberySite, g_callBlip, "blip_style_objective", "blip_objective");
    if (g_op == kHouse && !g_breached) {  // they come out when you announce yourself
        g_sceneSpawned = true;
        g_sceneSpawning = false;
        g_hostageSafe = true;
        util::log("police: house raid at %s, door at (%.1f, %.1f, %.1f), %zu free places", g_robberyName.c_str(), street.x, street.y, street.z, found);
        return util::notify("%s: walk to the door and use Next Step to announce yourself", g_robberyName.c_str());
    }
    if (g_op == kHouse)  // not on top of you
        std::sort(room.begin(), room.end(), [](const Vector3& a, const Vector3& b) { return flatDist(a, myPos()) > flatDist(b, myPos()); });
    size_t used = 0;
    float ground = 0;
    const auto place = [&] {
        const Vector3 p = room[used++ % room.size()];
        ground = p.z;
        return game::vec(p.x, p.y, p.z + 0.15f);
    };
    int made = 0, armed = 0;
    for (int i = 0; i < suspects; ++i) {
        Ped p;
        if (!createRobberyPed(suspectModels(g_op, i), place(), &p)) {
            if (i) continue;
            // Streaming is busy (city, high texture use): try again on the next ticks instead of ending the callout.
            g_sceneSpawning = false;
            if (++g_sceneTries >= 3) { g_sceneTries = 0; clearRobbery(true, "ended: couldn't load the scene models"); }
            return;
        }
        if (!g_robbery) { Entity e = p; game::deleteEntity(e); return; }  // cancelled meanwhile
        settle(p, ground);
        addSuspect(p);
        ++made;
        if (op.armed) armed += arm(p) ? 1 : 0;
        bodyguards::fighter(p, false);
    }
    g_sceneTries = 0;
    if (op.hostages)
        for (int i = 0; i < 3; ++i) {
            Ped h;
            if (!createRobberyPed({i % 2 ? "a_f_x_aa_daywear_casual_mixed_mid_00" : "a_f_x_aa_genpop_casual_mixed_mid_00",
                                   "a_f_x_aa_genpop_casual_mixed_mid_00"}, place(), &h)) continue;
            settle(h, ground);
            hold(h);
            if (!g_hostage.valid()) {
                g_hostage = h;
                TASK::TASK_HANDS_UP(h, 600000, g_call, -1, 0);
                blipOn(h, g_hostageBlip, "blip_style_friendly");
            } else {
                g_crowd.push_back(h);
                TASK::TASK_COWER(h, 600000, g_call, 0);
            }
        }
    if (!alive(g_hostage)) g_hostageSafe = true;  // nobody to rescue
    if (g_op != kHouse && g_op != kDrugs && !g_inside)
        for (int i = 0; i < 3; ++i) {  // passers-by who run, so the street is never empty
            Ped v;
            if (g_op == kOfficer) {  // the officers who need you, behind what they found
                if (i == 2 || !createRobberyPed({i ? "s_f_x_vc_policedispatch_00" : "s_m_x_vc_policedispatch_00", "s_m_x_vd_policedispatch_00"}, place(), &v)) continue;
                settle(v, ground);
                bodyguards::ours(v, true);
                arm(v);
                bodyguards::fighter(v, true);
                engine::entity::setHealth(toHandle(v), 400);
                g_victims.push_back(v);
                continue;
            }
            if (!createRobberyPed({"a_f_x_aa_genpop_casual_mixed_mid_00"}, place(), &v)) continue;
            settle(v, ground);
            TASK::TASK_FLEE_PED(v, g_call, 0, 0);
            g_victims.push_back(v);
        }
    for (const Ped& r : robbers())
        if (alive(r)) ENTITY::SET_ENTITY_HEADING(r, headingTo(game::coords(r), alive(g_hostage) ? game::coords(g_hostage) : myPos()));
    g_sceneSpawned = true;
    g_sceneSpawning = false;
    g_fight = false;
    if (g_op != kDrugs && g_op != kHouse && g_op != kThief && g_op != kBrawl) panic(g_robberySite, g_call);
    if (op.alarm) {
        g_alarmEnd = util::now() + 1e9;
        int cars = 0;
        for (const Vehicle& v : game::nearbyVehicles(110.f, 32))
            if (cars < 3 && game::exists(v) && !(v == game::vehicle()) && flatDist(game::coords(v), g_robberySite) < 30.f) {
                VEHICLE::SET_VEHICLE_ALARM(v, TRUE);
                ++cars;
            }
    }
    if (g_op == kOfficer && !g_victims.empty()) {
        size_t i = 0;
        const std::vector<Ped> gang = robbers();
        for (const Ped& r : gang) if (alive(r)) TASK::TASK_COMBAT_PED(r, g_victims[i++ % g_victims.size()], 0, 0, 0, 0);
        i = 0;
        for (const Ped& c : g_victims) if (alive(c)) TASK::TASK_COMBAT_PED(c, gang[i++ % gang.size()], 0, 0, 0, 0);
    } else if (g_op == kBrawl) {  // one against the next
        const std::vector<Ped> gang = robbers();
        for (size_t i = 0; i < gang.size(); ++i) if (gang.size() > 1 && alive(gang[i])) TASK::TASK_COMBAT_PED(gang[i], gang[(i ^ 1) < gang.size() ? i ^ 1 : 0], 0, 0, 0, 0);
    } else if (g_op == kThief) {
        for (const Ped& r : robbers()) if (alive(r)) TASK::TASK_WANDER_STANDARD(r, 10.f, 10);
    } else if (g_op == kAttack && !g_victims.empty()) {  // they shoot at the crowd until they see you
        size_t i = 0;
        for (const Ped& r : robbers()) if (alive(r)) TASK::TASK_COMBAT_PED(r, g_victims[i++ % g_victims.size()], 0, 0, 0, 0);
    } else if (g_op == kHouse) {
        if (rand() % 100 < 65) openFire();
        else for (const Ped& r : robbers()) if (alive(r)) TASK::TASK_FLEE_PED(r, game::me(), 0, 0);
    } else roles();
    if (op.hostages) radio(i18n::tr("They are holding hostages at gunpoint. Give your warnings before you shoot."));
    if (g_op == kSwat && backupAlive() < 2) callTeam(1, (std::max)(g_teamSize, 4));
    util::log("police: %s at %s: %s, %zu free places, suspects %d of %d (%d armed), hostages %d, passers-by %zu", op.title, g_robberyName.c_str(),
              g_inside ? "inside" : "in the street", found, made, suspects, armed, int(alive(g_hostage)) + int(g_crowd.size()), g_victims.size());
    makeCordon();
    util::notify(op.armed ? "%s: %d armed suspects" : "%s: %d suspects, no weapon seen", g_robberyName.c_str(), made);
    if (g_op == kSwat) util::notify("Your team is in place. Next Step gives the assault");
}

// House raid: at the door, "Police, open up!". What's behind it comes out.
void breach() {
    if (g_breached || g_sceneSpawning) return;
    g_breached = true;
    g_sceneSpawning = true;
    gesture("Knock");
    shout("Police! Open the door!");
    util::notify("Police! Open the door!");
    if (!jobs::post("House raid", [] { WAIT(1800); spawnRobberyScene(); })) g_breached = g_sceneSpawning = false;
}
bool atAssault() { return g_robbery && g_op == kSwat && g_sceneSpawned && !g_assault && !g_fight && robbersFree() > 0 && flatDist(myPos(), g_robberySite) < 70.f; }

// They give up: weapon down, hands up, until someone puts the handcuffs on.
void yield(const Ped& p) {
    if (!alive(p) || inCustody(p)) return;
    g_yield.push_back(p);
    if (kOps[g_op].armed) WEAPON::SET_CURRENT_PED_WEAPON(p, 0xA2719263u, TRUE, 0, FALSE, FALSE, 0);
    handsUp(p, 600000);
    neverFlee(p);
    for (Mate& m : g_mates) if (m.job == jFight && m.target == p) m.job = jFollow, m.told = 0;
}
bool roll(int percent) { return rand() % 100 < percent * (g_giveUp == 0 ? 4 : g_giveUp == 2 ? 18 : 10) / 10; }

// A flashbang: a loud blast that hurts nobody; the suspects near it cower for a few seconds, and some give up.
void flashbang() {
    const double now = util::now();
    if (!g_robbery || !g_sceneSpawned || !robbersFree()) return util::notify("No suspects to use a flashbang on");
    if (now - g_flashAt < 8.0) return util::notify("Wait a moment before the next flashbang");
    Ped near_;
    for (const Ped& r : robbers()) if (alive(r) && !inCustody(r) && (!near_.valid() || distTo(r) < distTo(near_))) near_ = r;
    if (distTo(near_) > 45.f) return util::notify("Too far for a flashbang (45 m)");
    g_flashAt = now;
    g_stunEnd = now + 3.5;
    gesture("Signal");
    const Vector3 at = game::coords(near_);
    if (distTo(near_) > 5.f) FIRE::ADD_EXPLOSION(game::vec(at.x + 1.5f, at.y, at.z), 0, 0.f, TRUE, FALSE, 0.5f);
    int n = 0;
    for (const Ped& r : robbers()) {
        if (!alive(r) || inCustody(r) || game::dist(game::coords(r), at) > 11.f) continue;
        if (roll(30)) { yield(r); ++n; continue; }
        engine::ped::clearTasks(toHandle(r), false);
        TASK::TASK_COWER(r, 3500, game::me(), 0);
    }
    util::notify(n ? "Flashbang! %d of them give up" : "Flashbang! They can't see a thing: move in", n);
}
void assault() {
    if (g_assault) return;
    g_assault = true;
    shout("SWAT! Go, go, go!");
    flashbang();
    if (g_stunEnd <= util::now()) { g_stunEnd = util::now() + 1.0; gesture("Signal"); }
}
bool atDoor() { return g_robbery && g_op == kHouse && g_sceneSpawned && !g_breached && flatDist(myPos(), g_robberySite) < 9.f; }
bool atEvidence() { return g_robbery && g_evidence == 1 && flatDist(myPos(), g_robberySite) < 6.f; }
void payOfficer(int64_t amount, const char* what);
void seize() {
    g_evidence = 2;
    const int kilos = 2 + rand() % 19;
    util::notify("Seized: %d kg of drugs, and the weapons", kilos);
    radio(i18n::tr("Goods seized. Good work."));
    payOfficer(int64_t(kilos) * 100, "seizure");
    finishRobberyIfReady();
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
    g_alarmEnd = util::now() + 20.0;
    util::notify("Hostage safe. Arrest the suspects and take them to a station");
    finishRobberyIfReady();
}

void finishRobberyIfReady() {
    if (!g_robbery || !g_sceneSpawned || g_sceneSpawning || robbersFree() || !g_yield.empty() || (alive(g_hostage) && !g_hostageSafe)) return;
    if (alive(g_sus) && robber(g_sus) && g_step < 2) return;  // one more pair of handcuffs
    // Until 1.33.0 a call lasted as long as a suspect in handcuffs stood there. Now it ends, and a patrol takes them in.
    if (g_op == kHouse && !g_breached) return;
    if (kOps[g_op].evidence && g_evidence < 2) return;
    ++g_callsDone;
    const int64_t bonus = kOps[g_op].bonus;
    const bool good = g_hostageSafe;
    clearRobbery(true, good ? "completed" : "closed: hostage lost");
    if (good) payOfficer(bonus, "call completed");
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

// ---- 1.34.0: a career (kept in police_career.ini), papers, breath test, speed radar ----------------------------------
struct Rank { const char* name; int points; };
const Rank kRanks[] = {{"Cadet", 0}, {"Officer", 60}, {"Senior Officer", 180}, {"Sergeant", 400}, {"Lieutenant", 800}, {"Captain", 1500}, {"Chief", 2800}};
constexpr int kRankCount = int(sizeof kRanks / sizeof kRanks[0]);
int g_points = 0, g_lifeArrests = 0, g_lifeTickets = 0, g_lifeCalls = 0;
int g_sawArrests = 0, g_sawTickets = 0, g_sawCalls = 0;
int rankOf(int points) {
    int r = 0;
    while (r + 1 < kRankCount && points >= kRanks[r + 1].points) ++r;
    return r;
}
std::wstring careerPath() { return util::dataDir() + L"police_career.ini"; }
void loadCareer() {
    util::Ini ini;
    if (!ini.load(careerPath())) return;
    g_points = (std::max)(0, ini.geti("points", 0));
    g_lifeArrests = (std::max)(0, ini.geti("arrests", 0));
    g_lifeTickets = (std::max)(0, ini.geti("tickets", 0));
    g_lifeCalls = (std::max)(0, ini.geti("calls", 0));
}
// What the shift's counters gained since the last look: 10 points an arrest, 3 a ticket, 15 a call.
void careerTick() {
    const int a = (std::max)(0, g_arrests - g_sawArrests), t = (std::max)(0, g_tickets - g_sawTickets), c = (std::max)(0, g_callsDone - g_sawCalls);
    g_sawArrests = g_arrests; g_sawTickets = g_tickets; g_sawCalls = g_callsDone;
    if (!a && !t && !c) return;
    const int before = rankOf(g_points);
    g_points += a * 10 + t * 3 + c * 15;
    g_lifeArrests += a; g_lifeTickets += t; g_lifeCalls += c;
    util::Ini ini;
    ini.seti("points", g_points); ini.seti("arrests", g_lifeArrests); ini.seti("tickets", g_lifeTickets); ini.seti("calls", g_lifeCalls);
    ini.saveSoon(careerPath(), "# Zenix Police Mode: your career (written by the menu)\n");
    const int now = rankOf(g_points);
    if (now > before) {
        util::notify("Promoted: %s! Your pay goes up by %d%%", i18n::tr(kRanks[now].name).c_str(), now * 10);
        radio(util::fmt(i18n::tr("Dispatch to officer %s: congratulations on your promotion.").c_str(), spokenRio().c_str()));
    }
}
int64_t rankPay(int64_t amount) { return amount * (100 + rankOf(g_points) * 10) / 100; }

// The papers of the person you deal with: made up once per person, so asking twice gives the same answer.
struct Papers { Ped p; std::string name; int born = 0; bool wanted = false, checked = false, tested = false, speeding = false; int breath = 0;
    bool fake = false, shown = false, judged = false, caughtFake = false, searched = false, found = false;  // 1.35.0
    int flaw = 0, goods = 0, asked = 0, expires = 0;
    std::string number;
};
Papers g_papers;
Papers& papersOf(const Ped& p) {
    if (g_papers.p == p) return g_papers;
    static const char* const men[] = {"Marcus", "Diego", "Kevin", "Andre", "Luis", "Trent", "Bobby", "Hector", "Wade", "Omar"};
    static const char* const women[] = {"Carla", "Denise", "Maria", "Tasha", "Brenda", "Ivy", "Rosa", "Kim", "Paula", "Jade"};
    static const char* const last[] = {"Delgado", "Whitman", "Reyes", "Coleman", "Barnes", "Ortiz", "Hollis", "Vance", "Mercer", "Pruitt", "Salazar", "Boone"};
    g_papers = Papers{};
    g_papers.p = p;
    g_papers.name = std::string((PED::IS_PED_MALE(p) ? men : women)[rand() % 10]) + " " + last[rand() % 12];
    g_papers.born = 1958 + rand() % 48;
    g_papers.wanted = robber(p) || rand() % 100 < 22;
    g_papers.breath = rand() % 100 < 30 ? 9 + rand() % 16 : rand() % 6;  // hundredths of a percent; 8 is the limit
    SYSTEMTIME t;
    GetLocalTime(&t);
    g_papers.fake = rand() % 100 < 24;
    g_papers.flaw = g_papers.fake ? 1 + rand() % 3 : 0;  // 1 the number, 2 the state's name, 3 the date
    g_papers.goods = rand() % 100 < (g_papers.wanted || g_papers.fake ? 50 : 14) ? 1 + rand() % 4 : 0;
    g_papers.expires = int(t.wYear) + (g_papers.flaw == 3 ? 11 + rand() % 9 : 1 + rand() % 7);
    g_papers.number = util::fmt("%02d-%04d-%03d", (g_papers.born + (g_papers.flaw == 1 ? 3 + rand() % 40 : 0)) % 100, rand() % 10000, rand() % 1000);
    return g_papers;
}
constexpr int kBreathLimit = 8;
// What the checks you really made add to the booking.
int64_t papersBonus(const Ped& p) {
    if (!(g_papers.p == p)) return 0;
    const int64_t bonus = (g_papers.checked && g_papers.wanted ? 600 : 0) + (g_papers.tested && g_papers.breath >= kBreathLimit ? 300 : 0) +
                          (g_papers.caughtFake ? 400 : 0) + (g_papers.found ? 500 : 0);
    g_papers = Papers{};  // paid once
    return bonus;
}
bool nearSuspect(const char* what) {
    if (!alive(g_sus)) {
        util::notify("Stop someone first: aim at them (or face them) and use Stop the Person");
        return false;
    }
    if (g_step >= 1 && distTo(g_sus) <= 6.f) return true;
    util::notify("%s", i18n::tr(what).c_str());
    return false;
}
void checkPapers() {
    if (!nearSuspect("They must be stopped, and you within 6 m, to check their papers")) return;
    Papers& f = papersOf(g_sus);
    f.checked = true;
    gesture("Radio");
    if (f.wanted) {
        radio(util::fmt(i18n::tr("Dispatch to officer %s: %s has an open warrant. Arrest them.").c_str(), spokenRio().c_str(), f.name.c_str()));
        util::notify("%s, born in %d: WANTED. Cuff them (+$600 at the station)", f.name.c_str(), f.born);
    } else {
        radio(util::fmt(i18n::tr("Dispatch to officer %s: %s, nothing on file.").c_str(), spokenRio().c_str(), f.name.c_str()));
        util::notify("%s, born in %d: nothing on file", f.name.c_str(), f.born);
    }
}
void breathTest() {
    if (!nearSuspect("They must be stopped, and you within 6 m, for the breath test")) return;
    Papers& f = papersOf(g_sus);
    f.tested = true;
    gesture("Point");
    if (f.breath >= kBreathLimit) util::notify("Breath test: 0.%02d%%, over the limit of 0.08%%. Cuff them (+$300 at the station)", f.breath);
    else util::notify("Breath test: 0.%02d%%, under the limit of 0.08%%", f.breath);
}

// The radar: the real speed of the vehicle ahead of you, or whose driver you aim at.
int g_limit = 90;                // km/h
Vehicle g_radarCar, g_caught;    // read now; the last one caught
float g_radarKmh = 0.f, g_caughtKmh = 0.f;
double g_nextRadar = 0;

void payOfficer(int64_t amount, const char* what) {
    amount = rankPay(amount);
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
    for (const Vehicle& v : game::nearbyVehicles(onFoot() ? 60.f : 35.f, 24)) {
        if (!game::exists(v) || v == mine) continue;
        const Ped d = driverOf(v);
        if (!alive(d) || d == game::me()) continue;
        const float dd = game::dist(game::coords(v), ahead);
        if (dd < bestDist) { bestDist = dd; best = v; }
    }
    return best;
}

void radarTick(double now) {
    if (!g_radar || !g_duty) { g_radarCar = Vehicle{}; return; }
    if (now < g_nextRadar) return;
    g_nextRadar = now + 0.25;
    g_radarCar = stopTargetVehicle();
    g_radarKmh = game::exists(g_radarCar) ? ENTITY::GET_ENTITY_SPEED(g_radarCar) * 3.6f : 0.f;
    if (g_radarKmh <= float(g_limit) + 3.f) return;
    if (g_radarCar == g_caught) { g_caughtKmh = (std::max)(g_caughtKmh, g_radarKmh); return; }
    g_caught = g_radarCar;
    g_caughtKmh = g_radarKmh;
    static double s_said = 0;
    if (now - s_said < 12.0 && now >= s_said) return;
    s_said = now;
    util::notify("Radar: %d km/h for a limit of %d. Pull them over, the ticket is worth more", int(g_radarKmh), g_limit);
}
void trafficStop() {
    if (!g_duty) return util::notify("Go on duty first");
    const Vehicle v = stopTargetVehicle();
    if (!game::exists(v)) return util::notify("No vehicle with a driver ahead of you (35 m): drive behind it, or aim at the driver");
    const Ped driver = driverOf(v);
    if (!alive(driver) || storyMission(driver)) return util::notify("That driver can't be stopped");
    if (driver == g_pursuit || robber(driver)) {  // in a pursuit nobody pulls over because you ask
        shout("Police! Pull over!");
        return util::notify("They don't stop! Block them or ram them: they get out when the vehicle stops");
    }
    if (!(g_sus == driver)) forgetSuspect();
    g_sus = driver;
    hold(driver);
    const Papers& f = papersOf(driver);
    g_stopCar = v;
    if (!alive(g_pursuit) && rand() % 100 < (f.wanted ? 40 : f.goods ? 25 : 4)) {  // they have something to hide
        shout("Police! Pull over!");
        if (startChase(driver)) {
            radio(i18n::tr("The driver is fleeing! Pursuit in progress."));
            return util::notify("The driver takes off! Get in your car and go after them (red on the map)");
        }
    }
    // To the edge of the road: up to the barrier or wall on the right, else one lane over.
    const float speed = ENTITY::GET_ENTITY_SPEED(v), ahead = 16.f + speed * 1.8f;
    float right = 4.f;
    Vector3 wall;
    const Vector3 from = game::offset(v, 1.6f, ahead, 0.7f), to = game::offset(v, 17.f, ahead, 0.7f);
    if (meets(from, to, &wall)) right = std::clamp(flatDist(from, wall) + 1.6f - 1.9f, 0.f, 14.f);
    g_pullTo = game::offset(v, right, ahead, 0.f);
    TASK::TASK_VEHICLE_DRIVE_TO_COORD(driver, v, g_pullTo, 9.f, 0, Hash(0), kCalmStyle, 3.f, -1.f);
    g_pullAt = util::now();
    g_step = 1;
    g_orderedOut = false;
    g_orderAt = util::now();
    gesture("Halt");
    shout("Police! Pull over!");
    blipOn(driver, g_susBlip, "blip_style_heat_vehicle");
    util::notify("Traffic stop: the vehicle pulls over at the edge of the road. Follow it");
}

void giveTicket() {
    if (!needSuspect()) return;
    if (distTo(g_sus) > 8.f) return util::notify("Walk up to them to write the ticket (8 m)");
    if (g_sus == g_call || g_sus == g_call2 || g_sus == g_pursuit)
        return util::notify("A callout suspect is arrested, not ticketed: Cuff, then Book Them");
    const Ped p = g_sus;
    letGo(p);
    const Handle v = engine::ped::inAnyVehicle(toHandle(p)) ? engine::ped::vehicleUsing(toHandle(p)) : Handle{};
    // A speeder is paid by how far over the limit the radar read them, once.
    const bool speeder = v.valid() && g_caught.valid() && toEntity(v) == g_caught;
    const int64_t fine = kTicketPay + (speeder ? (std::min)(int64_t(600), int64_t(g_caughtKmh - float(g_limit)) * 8) : 0);
    if (speeder) g_caught = Vehicle{};
    if (v.valid()) TASK::TASK_VEHICLE_DRIVE_WANDER(p, toEntity(v), 12.f, Hash(kCalmStyle), FALSE);
    else TASK::TASK_WANDER_STANDARD(p, 10.f, 10);
    forgetSuspect();
    gesture("Write");
    ++g_tickets;
    util::notify("Ticket written (%d this shift): they go on their way", g_tickets);
    payOfficer(fine, speeder ? "speeding ticket" : "ticket");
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
        gesture("Point");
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

// Worker fiber: your team. Real uniformed officers of the game's own dispatch (1.33.0: until then the "patrol" was a pair of
// scene models that don't look like police). Their law role and their side are taken off and kept off (bodyguards::ours):
// the game otherwise puts them back with its own police, and they stop obeying.
constexpr int kTeamMax = 8;
struct TeamKind { const char* name; const char* models[4]; int health, aim, car; bool rifle; };
const TeamKind kTeams[] = {
    {"Patrol", {"s_m_x_vc_policedispatch_00", "s_f_x_vc_policedispatch_00", "s_m_x_vd_policedispatch_00", "s_f_x_vd_policedispatch_00"}, 250, 60, 0, false},
    {"SWAT", {"s_m_x_aa_armoredswat_00", "s_m_x_aa_lightarmoredswat_00", "s_m_x_aa_armoredswat_00", "s_m_x_vd_tacticalheavy_00"}, 500, 85, 9, true},
    {"Tactical Officers", {"s_m_x_vc_tacticallight_00", "s_m_x_vd_tacticallight_00", "s_m_x_lx_policelighttactical_00", "s_m_x_vb_tacticallight_00"}, 350, 75, 2, true},
    {"Motorcycle Officers", {"s_m_x_vc_policebike_00", "s_f_x_vc_policebike_00", "s_m_x_vd_policebike_00", "s_f_x_vd_policebike_00"}, 250, 60, 0, false},
    {"Beach Officers", {"s_m_x_vb_policebeach_00", "s_f_x_vb_policebeach_00", "s_m_x_vb_policeambient_00", "s_f_x_vb_policeambient_00"}, 250, 60, 2, false},
};
void followMe(size_t i) {
    const float side = (i % 2) ? 1.8f : -1.8f;
    engine::ped::follow(toHandle(g_backup[i]), toHandle(game::me()), engine::Vec3{side, -2.5f - 1.6f * float(i / 2), 0.f}, 2.f);
}
// Where a car can come from: a road 60 to 120 m from you.
bool roadAway(Vector3* at, float* heading) {
    if (!game::nativeOk(kClosestNode)) return false;
    for (float back : {-75.f, 75.f, -100.f, 100.f}) {
        const Vector3 from = game::offset(game::me(), 0.f, back, 0.f);
        alignas(16) float pos[8] = {};
        alignas(16) float hdg[4] = {};
        if (!PATHFIND::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING(from, reinterpret_cast<Any>(pos), reinterpret_cast<Any>(hdg), 1, 3.0f, FALSE)) continue;
        *at = game::vec(pos[0], pos[1], pos[2] + 0.5f);
        *heading = hdg[0];
        const float d = game::dist(*at, myPos());
        if (std::isfinite(d) && d > 45.f && d < 140.f) return true;
    }
    return false;
}
void callTeam(int kind, int size) {
    if (!g_duty) return util::notify("Go on duty first");
    if (backupAlive() >= kTeamMax) return util::notify("Your team is full (%d officers)", kTeamMax);
    const TeamKind& t = kTeams[std::clamp(kind, 0, int(std::size(kTeams)) - 1)];
    Vehicle car;
    if (g_byCar) {
        Vector3 at;
        float heading = 0;
        const Car& c = kCars[t.car];
        if (roadAway(&at, &heading) && game::loadModel(c.key, 5000) && game::createVehicle(c.key, at, heading, &car)) {
            for (int i = 0; i < 3 && game::exists(car); ++i) WAIT(0);
            vpresets::applyKeepingBody(car, c.preset);
            VEHICLE::SET_VEHICLE_ENGINE_ON(car, TRUE, TRUE, FALSE);
        }
        game::releaseModel(c.key);
    }
    int made = 0, riding = 0;
    for (int i = 0; i < size && backupAlive() < kTeamMax; ++i) {
        Ped cop;
        bool ok = false;
        for (int k = 0; k < 4 && !ok; ++k) {  // its models in turn: one the game won't load is skipped
            const uint64_t model = util::modelKey(t.models[(i + k) % 4]);
            if (game::loadModel(model, 4000)) {
                Vector3 pos = game::offset(game::me(), (i % 2) ? 2.2f : -2.2f, -3.f - 1.6f * float(i / 2), 0.f), floor;
                if (floorUnder(game::vec(pos.x, pos.y, pos.z + 1.f), &floor)) pos.z = floor.z + 0.15f;
                ok = game::createPed(model, pos, game::heading(game::me()), &cop) && alive(cop);
                if (ok) util::log("police: team officer %d: %s", i + 1, t.models[(i + k) % 4]);
            } else util::log("police: %s didn't load", t.models[(i + k) % 4]);
            game::releaseModel(model);
        }
        if (!ok) continue;
        ENTITY::SET_ENTITY_AS_MISSION_ENTITY(cop, TRUE, TRUE);
        bodyguards::ours(cop, g_shield);
        engine::ped::setAim(toHandle(cop), t.aim, 100);
        engine::entity::setHealth(toHandle(cop), t.health);
        hold(cop);
        neverFlee(cop);
        arm(cop, t.rifle);
        drawGun(cop);
        bodyguards::fighter(cop, true);
        int b = 0;
        blipFollow(cop, b, "blip_style_cop_persistent", "blip_npc");
        Mate m;
        m.since = util::now();
        if (game::exists(car))
            for (int seat = -1; seat < 6; ++seat) {
                if (!engine::vehicle::seatFree(toHandle(car), seat) || !engine::ped::putInVehicle(toHandle(cop), toHandle(car), seat)) continue;
                m.job = jRide;
                ++riding;
                break;
            }
        g_backup.push_back(cop);
        g_backupBlips.push_back(b);
        g_mateAt.push_back(0);
        g_mates.resize(g_backup.size() - 1);
        g_mates.push_back(m);
        if (m.job != jRide) followMe(g_backup.size() - 1);
        ++made;
    }
    g_teamHold = false;
    if (game::exists(car)) {
        const Ped driver = driverOf(car);
        if (alive(driver)) {
            TASK::TASK_VEHICLE_DRIVE_TO_COORD(driver, car, myPos(), 20.f, 0, Hash(0), kPursuitStyle, 10.f, -1.f);
            g_teamCars.push_back({car, util::now() + 40.0});
        } else { Entity e = car; game::deleteEntity(e); }
    }
    if (!made) return util::notify("Your team couldn't be placed here");
    radio(i18n::tr(riding ? "Your team is on its way." : kind == 1 ? "SWAT team on site, at your orders." : "Patrol on site, at your orders."));
    util::notify(riding ? "%s: %d officers arrive by car (blue on the map)" : "%s: %d officers follow you (blue on the map)", i18n::tr(t.name).c_str(), made);
    if (g_fight) backupEngage();
}

// In handcuffs, out of the way: a patrol takes them in once you leave.
void custody(const Ped& p) {
    const auto y = std::find(g_yield.begin(), g_yield.end(), p);
    if (y != g_yield.end()) g_yield.erase(y);
    if (g_sus == p) forgetSuspect();
    engine::ped::clearTasks(toHandle(p), false);
    hold(p);
    neverFlee(p);
    TASK::TASK_STAND_STILL(p, -1);
    if (game::nativeOk(kEnableCuffs)) PED::SET_ENABLE_HANDCUFFS(p, TRUE, FALSE);
    g_cuffLooks.push_back({p, util::now() + 0.7, 0});
    ENTITY::SET_ENTITY_AS_MISSION_ENTITY(p, TRUE, TRUE);
    if (!in(g_held, p)) g_held.push_back(p);
    util::notify("Your team has a suspect in handcuffs");
    finishRobberyIfReady();
}
void cuffLooks(double now) {
    for (size_t i = 0; i < g_cuffLooks.size();) {
        CuffLook& c = g_cuffLooks[i];
        if (now < c.at) { ++i; continue; }
        if (alive(c.p) && !cuffed(c.p)) {
            if (c.tries++ == 0 && game::nativeOk(kCuffPed)) { TASK::CUFF_PED(c.p); c.at = now + 1.5; ++i; continue; }
            handsUp(c.p, 600000);  // the game put none on
        }
        g_cuffLooks.erase(g_cuffLooks.begin() + long(i));
    }
}

// One officer goes and arrests that person: runs after them, takes them, and the handcuffs go on.
bool sendToArrest(const Ped& p) {
    int best = -1;
    float d = 1e9f;
    for (size_t i = 0; i < g_backup.size() && i < g_mates.size(); ++i) {
        if (!alive(g_backup[i]) || g_mates[i].job == jRide || engine::ped::inAnyVehicle(toHandle(g_backup[i]))) continue;
        if (g_mates[i].job == jArrest) { if (g_mates[i].target == p) return true; continue; }
        const float to = game::dist(game::coords(g_backup[i]), game::coords(p));
        if (to < d) { d = to; best = int(i); }
    }
    if (best < 0) return false;
    Mate& m = g_mates[size_t(best)];
    m = Mate{jArrest, p, util::now(), 0, 0};
    engine::ped::clearTasks(toHandle(g_backup[size_t(best)]), false);
    return true;
}
void arrestStep(size_t i, double now) {
    Mate& m = g_mates[i];
    const Ped cop = g_backup[i], p = m.target;
    const auto back = [&] { m = Mate{}; m.since = now; if (!g_teamHold) followMe(i); };
    if (!alive(p) || in(g_held, p) || p == g_waiting || (p == g_sus && g_step >= 2) || now - m.since > 60.0) return back();
    if (engine::ped::inAnyVehicle(toHandle(p))) {
        if (now - m.told > 5.0) { m.told = now; engine::ped::leaveVehicle(toHandle(p)); }
        return;
    }
    const float d = game::dist(game::coords(cop), game::coords(p));
    if (m.reached > 0) {
        if (now - m.reached > 2.4) { custody(p); back(); }
        return;
    }
    if (d < 2.6f) {
        m.reached = now;
        if (!in(g_yield, p)) handsUp(p, 60000);
        TASK::TASK_TURN_PED_TO_FACE_ENTITY(cop, p, 1000, 0.f, 0.f, 0.f);
        static const bool s_arrest = game::nativeOk(0xE87A8D4E0C465875ull);
        if (s_arrest) TASK::TASK_ARREST_PED(cop, p);  // the game's own arrest, when it plays; the handcuffs follow either way
        if (g_voice) voice::say(voice::Who::Officer, i18n::tr("You are under arrest."), int(80.f * (std::max)(0.2f, 1.f - distTo(cop) / 60.f)));
        return;
    }
    if (now - m.told > 1.8) {
        m.told = now;
        TASK::TASK_GO_TO_ENTITY(cop, p, -1, 1.3f, 3.f);
    }
}

float nearestLoose() {
    float d = 1e9f;
    for (const Ped& r : robbers()) if (alive(r) && !inCustody(r)) d = (std::min)(d, distTo(r));
    return d;
}
// What the team decides by itself, twice a second: cover the suspects and talk them down, fight when it starts, and put
// the handcuffs on whoever gives up.
void teamThink(double now) {
    g_mates.resize(g_backup.size());
    if (now - g_oursAt > 2.0) {
        g_oursAt = now;
        for (const Ped& cop : g_backup) if (alive(cop)) bodyguards::ours(cop, g_shield);
    }
    for (size_t k = 0; k < g_teamCars.size();) {  // here: everybody out
        const TeamCar c = g_teamCars[k];
        const bool here = !game::exists(c.v) || now > c.until || game::dist(game::coords(c.v), myPos()) < 20.f;
        if (!here) { ++k; continue; }
        for (size_t i = 0; i < g_backup.size(); ++i)
            if (g_mates[i].job == jRide && alive(g_backup[i])) {
                g_mates[i] = Mate{};
                g_mateAt[i] = now;
                engine::ped::leaveVehicle(toHandle(g_backup[i]));
            }
        g_teamCars.erase(g_teamCars.begin() + long(k));
    }
    for (Mate& m : g_mates) if (m.job == jRide && g_teamCars.empty() && now - m.since > 45.0) m = Mate{};  // no car any more
    if (g_teamArrests) {
        for (const Ped& p : std::vector<Ped>(g_yield)) if (alive(p)) sendToArrest(p);
        if (alive(g_sus) && g_step == 1 && distTo(g_sus) > 12.f && now - g_orderAt > 4.0) sendToArrest(g_sus);
    }
    for (size_t i = 0; i < g_backup.size(); ++i) if (alive(g_backup[i]) && g_mates[i].job == jArrest) arrestStep(i, now);
    if (!g_robbery || !g_sceneSpawned || g_teamHold) return;
    std::vector<Ped> loose;
    for (const Ped& r : robbers()) if (alive(r) && !inCustody(r) && !(r == g_sus)) loose.push_back(r);
    if (loose.empty()) return;
    const auto nearest = [&](const Ped& cop, size_t i) {  // the nearest, but not all on the same one
        std::sort(loose.begin(), loose.end(), [&](const Ped& a, const Ped& b) {
            return game::dist(game::coords(a), game::coords(cop)) < game::dist(game::coords(b), game::coords(cop)); });
        return loose[i % (std::min)(loose.size(), size_t(2))];
    };
    const int team = backupAlive();
    if (g_fight || g_op == kOfficer || g_op == kAttack) {
        for (size_t i = 0; i < g_backup.size(); ++i) {
            Mate& m = g_mates[i];
            if (!alive(g_backup[i]) || m.job == jArrest || m.job == jRide || engine::ped::inAnyVehicle(toHandle(g_backup[i]))) continue;
            const bool lost = m.job != jFight || !alive(m.target) || inCustody(m.target);
            if (!lost && (now - m.told < 6.0 || PED::IS_PED_IN_COMBAT(g_backup[i], m.target))) continue;
            if (flatDist(game::coords(g_backup[i]), g_robberySite) > 130.f) continue;
            m.job = jFight;
            m.target = nearest(g_backup[i], i);
            m.told = now;
            hold(g_backup[i]);
            bodyguards::fighter(g_backup[i], true);
            TASK::TASK_COMBAT_PED(g_backup[i], m.target, 0, 0, 0, 0);
        }
        if (team && g_teamArrests && now - g_talkAt > 3.0) {  // hurt, or the last one against several: they may stop
            g_talkAt = now;
            const Ped p = loose[size_t(rand()) % loose.size()];
            const int hp = engine::entity::health(toHandle(p)), full = (std::max)(1, engine::entity::maxHealth(toHandle(p)));
            if (roll(hp * 2 < full ? 40 : loose.size() == 1 && team > 1 ? 30 : team > int(loose.size()) * 2 ? 12 : 4)) {
                yield(p);
                util::notify("A suspect drops the weapon and gives up");
            }
        }
        return;
    }
    if (!g_teamArrests || !team || g_op == kSwat || nearestLoose() > 45.f || now - g_talkAt < 5.0) return;
    g_talkAt = now;
    if (g_op == kThief) for (const Ped& p : loose) sendToArrest(p);  // one of them runs after the thief
    int near_ = 0;
    for (size_t i = 0; i < g_backup.size(); ++i) {  // spread out, weapons on them, about ten metres away
        Mate& m = g_mates[i];
        const Ped cop = g_backup[i];
        if (!alive(cop) || m.job == jArrest || m.job == jRide || engine::ped::inAnyVehicle(toHandle(cop))) continue;
        ++near_;
        const Ped r = nearest(cop, i);
        const Vector3 at = game::coords(r), from = game::coords(cop);
        const float d = (std::max)(0.5f, flatDist(at, from)), a = std::atan2(from.y - at.y, from.x - at.x) + (float(i) - float(team - 1) * 0.5f) * (m.job == jAim ? 0.f : 0.35f);
        Vector3 to = from, floor;
        if (d > 13.f || d < 6.f) {
            to = game::vec(at.x + std::cos(a) * 9.5f, at.y + std::sin(a) * 9.5f, at.z);
            if (floorUnder(game::vec(to.x, to.y, to.z + 1.f), &floor)) to.z = floor.z;
        }
        m.job = jAim;
        m.target = r;
        if (game::nativeOk(kAimAt)) TASK::TASK_GO_TO_COORD_WHILE_AIMING_AT_COORD(cop, to, at, 2.f, 0.f, 0, 0, 0, Entity{});
    }
    if (!near_) return;
    static const char* const kSaid[] = {"Drop your weapon! Do it now!", "You are surrounded! Hands up!", "It's over! Get your hands in the air!"};
    if (g_voice) voice::say(voice::Who::Officer, i18n::tr(kSaid[rand() % 3]), 75);
    const Ped p = loose[size_t(rand()) % loose.size()];
    if (roll((kOps[g_op].armed ? 10 : 35) + 6 * near_)) {
        yield(p);
        util::notify("A suspect drops the weapon and gives up");
    }
}

// They get in and out of vehicles with you, and catch up when they are left behind.
void teamTick(double now) {
    const Ped me = game::me();
    const Vehicle mine = game::vehicle();
    const bool riding = engine::ped::inAnyVehicle(toHandle(me)) && game::exists(mine);
    g_mateAt.resize(g_backup.size(), 0);
    g_mates.resize(g_backup.size());
    if (g_teamHold) return;
    const bool scene = g_robbery && g_sceneSpawned && robbersFree() > 0 && ((std::min)(flatDist(myPos(), g_robberySite), nearestLoose()) < 60.f);
    for (size_t i = 0; i < g_backup.size(); ++i) {
        const Ped cop = g_backup[i];
        if (!alive(cop) || now - g_mateAt[i] < 2.5 || g_mates[i].job == jArrest || g_mates[i].job == jRide) continue;
        if (g_mates[i].job != jFollow) {  // the scene is over, or you left it: back to you
            if (scene && !riding) continue;
            g_mates[i] = Mate{};
            engine::ped::clearTasks(toHandle(cop), false);
            if (!riding) followMe(i);
        }
        const bool seated = engine::ped::inAnyVehicle(toHandle(cop));
        const float d = distTo(cop);
        if (riding && !seated && d < 30.f && ENTITY::GET_ENTITY_SPEED(mine) < 3.f) {
            g_mateAt[i] = now;
            const bool keepSeat = alive(g_sus) && g_step >= 2;  // one stays free for the suspect
            for (int seat : {0, 1, 3, 4, 5, 6, 2}) {
                if ((seat == 2 && keepSeat) || !engine::vehicle::seatFree(toHandle(mine), seat)) continue;
                if (engine::ped::putInVehicle(toHandle(cop), toHandle(mine), seat)) { hold(cop); break; }
            }
        } else if (!riding && seated) {
            g_mateAt[i] = now;
            engine::ped::leaveVehicle(toHandle(cop));
        } else if (!seated && d > 60.f && (!riding || ENTITY::GET_ENTITY_SPEED(mine) < 1.f)) {
            g_mateAt[i] = now;
            Vector3 to = game::offset(me, (i % 2) ? 2.2f : -2.2f, -6.f, 0.f), floor;
            if (floorUnder(game::vec(to.x, to.y, to.z + 1.f), &floor)) to.z = floor.z + 0.15f;
            game::teleport(cop, to);
            followMe(i);
        } else if (!seated && !riding && d > 9.f) {
            g_mateAt[i] = now;
            followMe(i);
        }
    }
}

void backupEngage() {
    if (!backupAlive()) return util::notify("No backup with you: Call Backup first");
    g_teamHold = false;
    if (g_robbery && g_sceneSpawned && robbersFree() > 0) {
        gesture("Signal");
        if (!g_fight) openFire();
        for (Mate& m : g_mates) if (m.job != jArrest && m.job != jRide) m.job = jFollow, m.told = 0;  // teamThink sends them in
        return util::notify("Backup: %d officers go after the suspect", backupAlive());
    }
    // Someone you stopped, or the driver of the pursuit: arrested, not shot.
    const Ped target = alive(g_sus) && g_step < 2 ? g_sus : alive(g_pursuit) ? g_pursuit : pickTarget();
    if (!alive(target) || storyMission(target)) return util::notify("No suspect for the backup: stop someone or take a callout");
    gesture("Point");
    ENTITY::SET_ENTITY_AS_MISSION_ENTITY(target, TRUE, TRUE);
    util::notify(sendToArrest(target) ? "An officer goes to arrest them" : "Your officers are busy: a moment");
}

void backupFollow() {
    int n = 0;
    g_teamHold = false;
    g_mates.resize(g_backup.size());
    for (size_t i = 0; i < g_backup.size(); ++i) {
        if (!alive(g_backup[i]) || g_mates[i].job == jRide) continue;
        if (g_mates[i].job == jArrest && g_mates[i].reached > 0) continue;
        g_mates[i] = Mate{};
        engine::ped::clearTasks(toHandle(g_backup[i]), false);
        followMe(i);
        ++n;
    }
    util::notify(n ? "Backup: back on you" : "No backup with you: Call Backup first");
}

void teamHold() {
    int n = 0;
    for (const Ped& cop : g_backup) {
        if (!alive(cop)) continue;
        engine::ped::clearTasks(toHandle(cop), false);
        TASK::TASK_STAND_STILL(cop, -1);
        ++n;
    }
    for (Mate& m : g_mates) if (m.job != jRide) m = Mate{};
    g_teamHold = n > 0;
    if (n) gesture("Fist");
    util::notify(n ? "Your team holds this position" : "No backup with you: Call Backup first");
}

void dismissBackup() {
    for (int& b : g_backupBlips) dropBlip(b);
    for (const Ped& cop : g_backup)
        if (game::exists(cop) && game::spawnedByKerosene(cop)) { Entity e = cop; game::deleteEntity(e); }
    for (const TeamCar& c : g_teamCars) if (game::exists(c.v) && !(c.v == game::vehicle())) { Entity e = c.v; game::deleteEntity(e); }
    const bool any = !g_backup.empty();
    g_teamCars.clear();
    g_backup.clear();
    g_backupBlips.clear();
    g_mateAt.clear();
    g_mates.clear();
    g_teamHold = false;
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
    startChase(drv);
    g_nextCallout = util::now() + double(g_every);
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
    dropUnits();
    if (why) util::notify("Pursuit over: %s", i18n::tr(why).c_str());
}

// Random calls: every kind, never the same twice in a row.
void callout() {
    static int s_last = -1;
    int r = rand() % (kOpCount + 3);  // three chances in twelve of a pursuit
    if (r >= kOpCount) r = kOpCount;
    if (r == s_last) r = (r + 1) % (kOpCount + 1);
    s_last = r;
    if (r == kOpCount) {
        if (!alive(g_pursuit) && startPursuit(true)) return;
        r = kStore;  // no car around for a pursuit
    }
    if (opPlaces(r).empty()) r = opPlaces(kStore).empty() ? kHouse : kStore;
    startOp(r);
}

// ---- 1.29.0: one row (or one key: Settings > Key Bindings) for the whole arrest --------------------------------------

bool nearStation() {
    locations::Place st;
    float d = 0;
    return nearestStation(&st, &d) && d <= kStationRange;
}
const char* nextText() {
    if (!g_duty) return "Go on duty";
    if (atDoor()) return "Announce yourself";
    if (atAssault()) return "Give the assault";
    if (!alive(g_sus) && atEvidence()) return "Seize the goods";
    if (!alive(g_sus)) return "Stop someone";
    if (g_step == 0) return g_answerAt > 0 ? "Wait for their answer" : g_warn == 1 ? "Second warning" : g_warn == 2 ? "Third warning" : "Warn again";
    if (g_step == 1) return engine::ped::inAnyVehicle(toHandle(g_sus)) ? "Order out" : "Cuff";
    if (g_step == 2) return "Escort";
    if (g_step == 3) return nearStation() ? "Book" : "Put in the vehicle";
    return nearStation() ? "Book" : "Drive to the station";
}
void nextStep() {
    if (!g_duty) { g_duty = true; return dutyChanged(); }
    if (atDoor()) return breach();
    if (atAssault()) return assault();
    if (!alive(g_sus)) {
        if (atEvidence()) return seize();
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
    if (util::now() - g_sayAt < 4.0) return;
    g_sayAt = util::now();
    locations::Place st;
    float d = 0;
    if (nearestStation(&st, &d)) util::notify("Drive to %s, %d m away (marked on the map)", st.name.c_str(), int(d));
}

// Their answer to a warning. The more warnings, the likelier the hands go up; an armed robber is harder to convince.
void answer() {
    g_answerAt = 0;
    const bool armed = robber(g_sus) && kOps[g_op].armed;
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


// ---- 1.35.0: a scene that lives. Everyone has a part: one threatens the hostages, one fills the bag, the others watch
// the way in. They notice you, talk back, and decide: give up, shoot, or run for the car that waits outside.
constexpr uint32_t kRummage = 0xF8C95634u, kCount = 0xD5BA327Du, kGuard = 0x8FB274F4u, kCrossed = 0x209CE39Du;
void play(const Ped& p, uint32_t scenario) { TASK::TASK_START_SCENARIO_IN_PLACE_HASH(p, scenario, -1, TRUE, 0, -1.0f, FALSE); }
void walkAiming(const Ped& p, const Vector3& to, const Vector3& look) {
    drawGun(p);
    if (game::nativeOk(kAimAt)) TASK::TASK_GO_TO_COORD_WHILE_AIMING_AT_COORD(p, to, look, 1.f, 0.f, 0, 0, 0, Entity{});
    else TASK::TASK_TURN_PED_TO_FACE_COORD(p, look, 2000);
}
Vehicle carOf(const Ped& p) { return engine::ped::inAnyVehicle(toHandle(p)) ? Vehicle(toEntity(engine::ped::vehicleUsing(toHandle(p)))) : Vehicle{}; }

void roles() {
    g_roles.clear();
    int i = 0;
    for (const Ped& r : robbers()) {
        if (!alive(r)) continue;
        Role x;
        x.p = r;
        x.part = i == 1 ? pLoot : i == 0 || i == 3 ? pThreat : pWatch;
        g_roles.push_back(x);
        ++i;
    }
    g_liveAt = util::now();
    g_seenAt = g_decideAt = 0;
    if (g_op != kBank && g_op != kStore) return;
    // The getaway car, at the kerb.
    Vector3 kerb;
    if (!streetSpot(g_site, &kerb)) return;
    alignas(16) float pos[8] = {};
    alignas(16) float hdg[4] = {};
    if (!PATHFIND::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING(kerb, reinterpret_cast<Any>(pos), reinterpret_cast<Any>(hdg), 1, 3.0f, FALSE)) return;
    const uint64_t key = kCars[rand() % 2 ? 5 : 1].key;  // the plain model: no police version on it
    const Vector3 at = game::vec(pos[0] + (kerb.x - pos[0]) * 0.45f, pos[1] + (kerb.y - pos[1]) * 0.45f, pos[2] + 0.5f);
    if (game::loadModel(key, 5000) && game::createVehicle(key, at, hdg[0], &g_getCar)) {
        ENTITY::SET_ENTITY_AS_MISSION_ENTITY(g_getCar, TRUE, TRUE);
        VEHICLE::SET_VEHICLE_ENGINE_ON(g_getCar, TRUE, TRUE, FALSE);
        if (!g_robbery) { Entity e = g_getCar; game::deleteEntity(e); g_getCar = Vehicle{}; }  // cancelled meanwhile
    }
    game::releaseModel(key);
}

void liveScene(double now, float d) {
    std::vector<Ped> held;
    if (alive(g_hostage) && !g_hostageSafe) held.push_back(g_hostage);
    for (const Ped& p : g_crowd) if (alive(p)) held.push_back(p);
    if (g_seenAt <= 0 && d < (g_inside ? 14.f : 26.f)) {  // they see you
        g_seenAt = now;
        g_decideAt = now + 16.0 + rand() % 14;
        static const char* const kBack[] = {"Cops! Stay back or somebody gets hurt!", "Police! Nobody move! Back off!", "One more step and I shoot!"};
        suspectSays(kBack[rand() % 3]);
        util::notify("They have seen you! Give your warnings, use a flashbang, or send your team");
        for (Role& r : g_roles) r.next = 0, r.begun = false;
    }
    for (size_t i = 0; i < g_roles.size(); ++i) {
        Role& r = g_roles[i];
        if (!alive(r.p) || inCustody(r.p) || r.p == g_sus || now < r.next) continue;
        const Vector3 at = game::coords(r.p);
        if (g_seenAt > 0 && (r.part != pThreat || held.empty() || i % 2)) {  // on you, shifting from one place to another
            Vector3 to = at;
            if (!g_room.empty() && rand() % 3) to = g_room[size_t(rand()) % g_room.size()];
            walkAiming(r.p, to, myPos());
            r.next = now + 4.0 + rand() % 4;
        } else if (!kOps[g_op].hostages) {  // a deal, a gang: one counts, the others keep watch
            if (!r.begun) play(r.p, i % 3 == 1 ? kCount : i % 3 == 2 ? kCrossed : kGuard);
            r.begun = true;
            r.next = now + 25.0 + rand() % 15;
            if (i % 3 == 0 && !g_room.empty()) { r.begun = false; walkAiming(r.p, g_room[size_t(rand()) % g_room.size()], at); r.next = now + 8.0; }
        } else if (r.part == pThreat && !held.empty()) {  // from one hostage to the next
            const Vector3 h = game::coords(held[size_t(rand()) % held.size()]);
            const float far_ = (std::max)(0.1f, flatDist(h, at));
            walkAiming(r.p, game::vec(h.x + (at.x - h.x) / far_ * 1.7f, h.y + (at.y - h.y) / far_ * 1.7f, at.z), h);
            r.next = now + 5.0 + rand() % 4;
            if (distTo(r.p) < 45.f && rand() % 3 == 0) {
                static const char* const kOrder[] = {"On the ground! Now!", "Nobody be a hero!", "Hurry up! Fill the bag!", "Don't look at me!"};
                suspectSays(kOrder[rand() % 4]);
            }
        } else if (r.part == pLoot) {  // on one knee over the bag
            if (!r.begun) { engine::ped::clearTasks(toHandle(r.p), false); play(r.p, kRummage); }
            r.begun = true;
            r.next = now + 20.0;
        } else {
            walkAiming(r.p, g_room.empty() ? at : g_room[size_t(rand()) % g_room.size()], myPos());
            r.next = now + 6.0 + rand() % 4;
        }
    }
    if (g_answerAt > now) return;  // you're talking to one of them
    if (g_seenAt <= 0) {
        if (kOps[g_op].hostages && now - g_liveAt > 100.0 && d < 110.f) startGetaway();  // the bag is full
        return;
    }
    if (now < g_decideAt) return;
    g_decideAt = now + 14.0 + rand() % 12;
    const int r = rand() % 100, calm = g_giveUp == 0 ? 10 : g_giveUp == 2 ? 50 : 28;
    if (r < calm) {
        for (const Role& x : g_roles) if (alive(x.p) && !inCustody(x.p) && !(x.p == g_sus)) {
            yield(x.p);
            suspectSays("All right! All right! Don't shoot!");
            return util::notify("A suspect drops the weapon and gives up");
        }
    }
    if (r < calm + 38) return startGetaway();
    openFire();
}

void startGetaway() {
    g_getaway = game::exists(g_getCar) ? 1 : 3;
    g_getawayAt = util::now();
    if (!g_hostageSafe) {  // they leave the hostages behind
        if (alive(g_hostage)) g_crowd.push_back(g_hostage);
        for (const Ped& p : g_crowd) if (alive(p)) { letGo(p); TASK::TASK_FLEE_PED(p, g_call.valid() ? g_call : game::me(), 0, 0); }
        g_crowd.clear();
        g_hostageSafe = true;
        dropBlip(g_hostageBlip);
    }
    int seat = -1;
    for (const Ped& r : robbers()) {
        if (!alive(r) || inCustody(r)) continue;
        engine::ped::clearTasks(toHandle(r), false);
        hold(r);
        static const bool s_enter = game::nativeOk(0xB92F63573DF1AF55ull);  // without it they are seated a little later
        if (g_getaway == 1 && !s_enter) TASK::TASK_GO_TO_ENTITY(r, g_getCar, -1, 2.f, 3.f);
        else if (g_getaway == 1 && seat < 3) TASK::TASK_ENTER_VEHICLE(r, g_getCar, 20000, seat++, 2.f, 1);
        else TASK::TASK_FLEE_PED(r, game::me(), 0, 0);
    }
    suspectSays("Go, go, go! To the car!");
    radio(i18n::tr("Suspects are leaving the scene! All units, stop them!"));
    util::notify(g_getaway == 1 ? "They run for their car! Stop them before they leave" : "They run away on foot! Go after them");
}
void getawayTick(double now) {
    if (g_getaway != 1) return;
    std::vector<Ped> left;
    for (const Ped& r : robbers()) if (alive(r) && !inCustody(r)) left.push_back(r);
    const Ped driver = game::exists(g_getCar) ? driverOf(g_getCar) : Ped{};
    size_t seated = 0;
    for (const Ped& r : left) seated += engine::ped::inAnyVehicle(toHandle(r)) ? 1 : 0;
    const double t = now - g_getawayAt;
    if (robber(driver) && alive(driver) && (seated == left.size() || t > 12.0)) {
        g_getaway = 2;
        for (const Ped& r : left) if (!engine::ped::inAnyVehicle(toHandle(r))) TASK::TASK_FLEE_PED(r, game::me(), 0, 0);
        startChase(driver);
        return;
    }
    if (t > 9.0 && t < 9.6 && game::exists(g_getCar))  // the door is in the way: whoever stands beside the car sits down
        for (size_t i = 0; i < left.size() && i < 4; ++i)
            if (!engine::ped::inAnyVehicle(toHandle(left[i])) && game::dist(game::coords(left[i]), game::coords(g_getCar)) < 5.f)
                for (int seat = -1; seat < 3; ++seat)
                    if (engine::vehicle::seatFree(toHandle(g_getCar), seat) && engine::ped::putInVehicle(toHandle(left[i]), toHandle(g_getCar), seat)) break;
    if (t > 22.0) {
        g_getaway = 3;
        for (const Ped& r : left) TASK::TASK_FLEE_PED(r, game::me(), 0, 0);
        util::notify("They run away on foot! Go after them");
    }
}

// ---- 1.35.0: pursuits. The driver runs from you by road, police cars join, and it ends: a crash, a stop, on foot.
bool nodeNear(const Vector3& from, Vector3* at, float* heading) {
    if (!game::nativeOk(kClosestNode)) return false;
    alignas(16) float pos[8] = {};
    alignas(16) float hdg[4] = {};
    if (!PATHFIND::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING(from, reinterpret_cast<Any>(pos), reinterpret_cast<Any>(hdg), 1, 3.0f, FALSE)) return false;
    *at = game::vec(pos[0], pos[1], pos[2] + 0.5f);
    *heading = hdg[0];
    return std::isfinite(pos[0]) && std::isfinite(pos[1]) && std::isfinite(pos[2]);
}
bool startChase(const Ped& drv) {
    if (alive(g_pursuit) && !(g_pursuit == drv)) return false;
    const double now = util::now();
    if (g_sus == drv) forgetSuspect();
    g_pursuit = drv;
    ENTITY::SET_ENTITY_AS_MISSION_ENTITY(drv, TRUE, TRUE);
    engine::ped::clearTasks(toHandle(drv), false);
    hold(drv);
    g_chaseAt = now;
    g_chaseTold = g_chaseSlow = g_bailAt = 0;
    g_chaseFoot = g_unitsAsked = false;
    blipFollow(drv, g_pursuitBlip, "blip_style_heat_vehicle", "blip_npc_target");
    return true;
}
// Worker fiber: one police car with two officers, on a road behind the suspect.
void makeUnit() {
    if (!alive(g_pursuit) || g_units.size() >= 3) return;
    Vector3 at;
    float h = 0;
    bool ok = false;
    for (float back : {-90.f, -130.f, 110.f}) {
        ok = nodeNear(game::offset(g_pursuit, 0.f, back, 0.f), &at, &h) && game::dist(at, game::coords(g_pursuit)) > 45.f && game::dist(at, myPos()) > 25.f;
        if (ok) break;
    }
    if (!ok) return;
    const Car& c = kCars[(rand() % 2) ? 0 : 5];
    Unit u;
    const bool made = game::loadModel(c.key, 5000) && game::createVehicle(c.key, at, h, &u.v);
    game::releaseModel(c.key);
    if (!made) return;
    for (int i = 0; i < 3; ++i) WAIT(0);
    vpresets::applyKeepingBody(u.v, c.preset);
    ENTITY::SET_ENTITY_AS_MISSION_ENTITY(u.v, TRUE, TRUE);
    VEHICLE::SET_VEHICLE_ENGINE_ON(u.v, TRUE, TRUE, FALSE);
    static const bool s_siren = game::nativeOk(0x313396396BBC68B5ull);
    if (s_siren) VEHICLE::SET_VEHICLE_ACT_AS_IF_HAS_SIREN_ON(u.v, TRUE);
    for (int i = 0; i < 2; ++i) {
        if (!createRobberyPed({i ? "s_f_x_vc_policedispatch_00" : "s_m_x_vc_policedispatch_00", "s_m_x_vd_policedispatch_00"}, game::vec(at.x + 3.f, at.y, at.z + 0.3f), &u.cop[i])) continue;
        bodyguards::ours(u.cop[i], g_shield);
        hold(u.cop[i]);
        neverFlee(u.cop[i]);
        arm(u.cop[i]);
        engine::ped::putInVehicle(toHandle(u.cop[i]), toHandle(u.v), i - 1);
    }
    if (!alive(u.cop[0]) || !(driverOf(u.v) == u.cop[0])) {
        for (Ped& p : u.cop) if (game::exists(p)) { Entity e = p; game::deleteEntity(e); }
        Entity e = u.v;
        game::deleteEntity(e);
        return;
    }
    blipFollow(u.cop[0], u.blip, "blip_style_cop_persistent", "blip_npc");
    g_units.push_back(u);
    util::notify("A police car joins the pursuit (blue on the map)");
}
void dropUnits() {
    for (Unit& u : g_units) {
        dropBlip(u.blip);
        const bool far_ = !game::exists(u.v) || game::dist(game::coords(u.v), myPos()) > 90.f;
        for (Ped& p : u.cop) {
            if (!game::exists(p) || in(g_backup, p)) continue;
            if (far_) { Entity e = p; game::deleteEntity(e); }
            else if (alive(p) && driverOf(u.v) == p) TASK::TASK_VEHICLE_DRIVE_WANDER(p, u.v, 14.f, Hash(kCalmStyle), FALSE);
            if (game::exists(p)) ENTITY::SET_ENTITY_AS_MISSION_ENTITY(p, FALSE, TRUE);
        }
        if (far_ && game::exists(u.v)) { Entity e = u.v; game::deleteEntity(e); }
        else if (game::exists(u.v)) ENTITY::SET_ENTITY_AS_MISSION_ENTITY(u.v, FALSE, TRUE);
    }
    g_units.clear();
}
void joinTeam(const Ped& cop) {
    if (!alive(cop) || in(g_backup, cop) || int(g_backup.size()) >= kTeamMax) return;
    ENTITY::SET_ENTITY_AS_MISSION_ENTITY(cop, TRUE, TRUE);
    bodyguards::ours(cop, g_shield);
    hold(cop);
    neverFlee(cop);
    bodyguards::fighter(cop, true);
    int b = 0;
    blipFollow(cop, b, "blip_style_cop_persistent", "blip_npc");
    g_backup.push_back(cop);
    g_backupBlips.push_back(b);
    g_mateAt.push_back(util::now());
    g_mates.resize(g_backup.size());
}
// The suspect's car is done for: everybody out. Some give up, the others run, and the officers go after them.
void bail(const Vehicle& v) {
    g_chaseFoot = true;
    g_bailAt = util::now() + 2.5;
    std::vector<Ped> aboard = robbers();
    if (!in(aboard, g_pursuit)) aboard.push_back(g_pursuit);
    for (const Ped& p : aboard) if (alive(p) && carOf(p) == v) engine::ped::leaveVehicle(toHandle(p));
    for (Unit& u : g_units) {
        dropBlip(u.blip);
        for (const Ped& cop : u.cop) if (alive(cop)) { engine::ped::leaveVehicle(toHandle(cop)); joinTeam(cop); }
    }
    if (g_getaway == 2) g_getaway = 3;
    radio(i18n::tr("The vehicle has stopped. Suspects on foot."));
    util::notify("The vehicle has stopped: they get out! Aim and warn them");
}
void chaseTick(double now) {
    if (!alive(g_pursuit)) { if (!g_units.empty()) dropUnits(); return; }
    if (g_chaseFoot) {
        if (g_bailAt > 0 && now >= g_bailAt) {
            g_bailAt = 0;
            std::vector<Ped> aboard = robbers();
            if (!in(aboard, g_pursuit)) aboard.push_back(g_pursuit);
            for (const Ped& p : aboard) {
                if (!alive(p) || inCustody(p) || distTo(p) > 250.f) continue;
                if (roll(45)) { yield(p); util::notify("A suspect drops the weapon and gives up"); }
                else { hold(p); TASK::TASK_FLEE_PED(p, game::me(), 0, 0); }
            }
            g_chaseTold = now;
        } else if (g_bailAt <= 0 && g_teamArrests && now - g_chaseTold > 3.0) {
            g_chaseTold = now;
            if (!inCustody(g_pursuit)) sendToArrest(g_pursuit);
        }
        return;
    }
    const Vehicle v = carOf(g_pursuit);
    if (g_sus == g_pursuit && g_step >= 1) return;  // you have them
    if (!game::exists(v)) { g_chaseFoot = true; g_bailAt = now + 0.5; return; }
    const Vector3 at = game::coords(v);
    if (!g_unitsAsked && now - g_chaseAt > 5.0) {
        g_unitsAsked = true;
        jobs::post("Police cars", [] { makeUnit(); makeUnit(); });
    }
    if (now - g_chaseTold > 9.0 || flatDist(at, g_chaseTo) < 90.f) {  // away from you, by road, a little less fast as time goes
        g_chaseTold = now;
        const Vector3 me = myPos();
        const float a = std::atan2(at.y - me.y, at.x - me.x) + (float(rand() % 80) - 40.f) * 0.01745f;
        float h = 0;
        if (nodeNear(game::vec(at.x + std::cos(a) * 420.f, at.y + std::sin(a) * 420.f, at.z), &g_chaseTo, &h)) {
            const float pace = (std::max)(19.f, 36.f - float(now - g_chaseAt) / 10.f);
            TASK::TASK_VEHICLE_DRIVE_TO_COORD(g_pursuit, v, g_chaseTo, pace, 0, Hash(0), kPursuitStyle, 15.f, -1.f);
        } else TASK::TASK_VEHICLE_DRIVE_WANDER(g_pursuit, v, 30.f, Hash(kPursuitStyle), FALSE);
    }
    float close = game::dist(at, myPos());
    static const bool s_chase = game::nativeOk(0xFC9C4CACC3F7571Cull);
    for (size_t i = 0; i < g_units.size(); ++i) {
        Unit& u = g_units[i];
        if (!alive(u.cop[0]) || !game::exists(u.v)) continue;
        const Vector3 my = game::coords(u.v);
        const float d = game::dist(my, at);
        close = (std::min)(close, d);
        if (ENTITY::GET_ENTITY_SPEED(u.v) > 2.f) u.slow = now;
        if (s_chase && u.told > 0 && !u.plain && now - (std::max)(u.slow, u.told) > 7.0) u.plain = true, u.told = 0;  // the chase task did nothing here
        if (d > 260.f && game::dist(my, myPos()) > 90.f) {  // left behind, out of your sight: back on the road behind them
            Vector3 to;
            float h = 0;
            if (nodeNear(game::offset(v, 0.f, -110.f - 25.f * float(i), 0.f), &to, &h) && game::dist(to, myPos()) > 70.f) {
                game::teleport(u.v, to);
                ENTITY::SET_ENTITY_HEADING(u.v, headingTo(to, at));
                static const bool s_push = game::nativeOk(0x60ED09180606D50Bull);
                if (s_push) VEHICLE::SET_VEHICLE_FORWARD_SPEED(u.v, 18.f, FALSE);
                u.told = 0;
            }
        }
        if (s_chase && !u.plain) {
            if (u.told <= 0) { u.told = u.slow = now; TASK::TASK_VEHICLE_CHASE(u.cop[0], g_pursuit, 0); }
        } else if (now - u.told > 2.0) {
            u.told = now;
            TASK::TASK_VEHICLE_DRIVE_TO_COORD(u.cop[0], u.v, at, 40.f, 0, Hash(0), kPursuitStyle, 6.f, -1.f);
        }
    }
    static const bool s_engine = game::nativeOk(0xBC4DDF7E6F240053ull), s_roof = game::nativeOk(0xBE5526B5EF621C25ull);
    const bool wreck = (s_engine && VEHICLE::GET_VEHICLE_ENGINE_HEALTH(v) < 200.f) || (s_roof && ENTITY::IS_ENTITY_UPSIDEDOWN(v));
    if (ENTITY::GET_ENTITY_SPEED(v) > 2.5f && !wreck) g_chaseSlow = now;
    if (now - g_chaseAt > 6.0 && close < 35.f && now - g_chaseSlow > (wreck ? 1.0 : 3.5)) bail(v);
}

// ---- 1.35.0: the roadside check: talk, papers you judge yourself, the vehicle searched, some who drive off.
int thisYear() { SYSTEMTIME t; GetLocalTime(&t); return int(t.wYear); }
void personSays(const char* line) {
    util::notify("\"%s\"", i18n::tr(line).c_str());
    if (g_voice) voice::say(PED::IS_PED_MALE(g_sus) ? voice::Who::Suspect : voice::Who::Victim, i18n::tr(line), 75);
}
void runsOff() {
    const Ped p = g_sus;
    if (game::exists(carOf(p))) {
        if (!startChase(p)) return;
        radio(i18n::tr("The driver is fleeing! Pursuit in progress."));
        return util::notify("The driver takes off! Get in your car and go after them (red on the map)");
    }
    g_step = 0;
    g_warn = 0;
    hold(p);
    TASK::TASK_FLEE_PED(p, game::me(), 0, 0);
    util::notify("They run! Go after them and give the next warning");
}
void talkTo() {
    if (!nearSuspect("They must be stopped, and you within 6 m, to talk to them")) return;
    Papers& f = papersOf(g_sus);
    static const char* const kAsk[] = {"Good evening. Do you know why I stopped you?", "Where are you going?", "Is this vehicle yours?", "Anything in the vehicle I should know about?", "Have you been drinking?"};
    static const char* const kCalm[] = {"No, officer. Is something wrong?", "Home. I just finished work.", "Yes, I've had it for two years.", "No, nothing. You can look.", "No, officer. Only water."};
    static const char* const kTense[] = {"What? No. I didn't do anything!", "Nowhere. Just driving. Why?", "It's... it's a friend's.", "No! I mean, no. Why would you ask?", "Maybe one. Or two."};
    const int q = f.asked++ % 5;
    const bool tense = q == 4 ? f.breath >= kBreathLimit : f.wanted || f.fake || f.goods;
    gesture("Point");
    TASK::TASK_TURN_PED_TO_FACE_ENTITY(g_sus, game::me(), 2000, 0.f, 0.f, 0.f);
    personSays((tense ? kTense : kCalm)[q]);
    shout(kAsk[q]);  // yours is said first: the officer's line goes to the front
}
void askPapers() {
    if (!nearSuspect("They must be stopped, and you within 6 m, to check their papers")) return;
    papersOf(g_sus).shown = true;
    g_showPapers = util::now() + 40.0;
    gesture("Point");
    shout("License and registration, please.");
    util::notify("Look at the papers on the right, then say: real or fake");
}
void judge(bool fake) {
    if (!nearSuspect("They must be stopped, and you within 6 m, to check their papers")) return;
    Papers& f = papersOf(g_sus);
    if (!f.shown) return askPapers();
    if (f.judged) return util::notify("You have judged these papers already");
    f.judged = true;
    g_showPapers = 0;
    if (fake != f.fake) return util::notify(f.fake ? "Wrong: those papers were fake, and you let them pass" : "Wrong: those papers are real");
    if (!fake) { util::notify("Right: the papers are real"); return payOfficer(50, "papers checked"); }
    f.caughtFake = true;
    util::notify("Right: fake papers! Arrest them (+$400 at the station)");
    if (rand() % 100 < 35) runsOff();
}
void searchCar() {
    if (!needSuspect()) return;
    const Vehicle v = game::exists(g_stopCar) ? g_stopCar : carOf(g_sus);
    if (!game::exists(v)) return util::notify("They have no vehicle to search");
    if (game::dist(game::coords(v), myPos()) > 6.f || !onFoot()) return util::notify("Walk up to their vehicle to search it (6 m)");
    if (papersOf(g_sus).searched) return util::notify("You have searched this vehicle already");
    papersOf(g_sus).searched = true;
    util::notify("Searching the vehicle...");
    jobs::post("Vehicle search", [v] {
        static const bool s_open = game::nativeOk(0x5B98DBEDAAF31C6Dull), s_shut = game::nativeOk(0xE02F15F695C3DB46ull);
        for (int door : {5, 1}) if (s_open) VEHICLE::SET_VEHICLE_DOOR_OPEN(v, door, FALSE, FALSE);
        for (int i = 0; i < 3; ++i) { gesture("Frisk"); WAIT(1100); }
        if (game::exists(v) && s_shut) for (int door : {5, 1}) VEHICLE::SET_VEHICLE_DOOR_SHUT(v, door, FALSE);
        if (!alive(g_sus)) return;
        Papers& f = papersOf(g_sus);
        static const char* const kGoods[] = {"", "bags of drugs under the seat", "an unregistered weapon", "a bag of stolen cash", "stolen phones and jewelry"};
        if (!f.goods) return util::notify("Vehicle searched: nothing illegal");
        f.found = true;
        util::notify("Found: %s! Arrest them (+$500 at the station)", i18n::tr(kGoods[f.goods]).c_str());
        radio(i18n::tr("Illegal goods found in the vehicle. Arrest in progress."));
        if (rand() % 100 < 30) runsOff();
    });
}
// The stopped vehicle drives to the edge of the road, and stays there.
void pullTick(double now) {
    if (g_pullAt <= 0 || !alive(g_sus)) return;
    const Vehicle v = carOf(g_sus);
    if (!game::exists(v)) { g_pullAt = 0; return; }
    const double t = now - g_pullAt;
    if (t < 14.0 && flatDist(game::coords(v), g_pullTo) > 5.f && (t < 4.0 || ENTITY::GET_ENTITY_SPEED(v) > 0.8f)) { g_orderAt = now; return; }
    g_pullAt = 0;
    g_orderAt = now;
    TASK::TASK_VEHICLE_TEMP_ACTION(g_sus, v, 27, 30000);
    VEHICLE::BRING_VEHICLE_TO_HALT(v, 3.f, 5, FALSE, FALSE);
    util::notify("They have pulled over. Walk up to the window: talk, ask for the papers, search");
}
// Worker fiber: your police car at the roadside, two officers, and the radar on.
void radarInHand() {  // the game has no radar gun: the flashlight is held out, the reading is on the screen
    g_radar = true;
    const std::vector<uint32_t> have = weapons::carriedList(game::me());
    for (uint32_t w : {0xEBA4BBDEu, 0x5BCC9B46u})
        if (std::find(have.begin(), have.end(), w) != have.end()) { WEAPON::SET_CURRENT_PED_WEAPON(game::me(), w, TRUE, 0, FALSE, FALSE, 0); break; }
    gesture("Point");
    util::notify("Radar on: aim at a vehicle to read its speed");
}
void roadside() {
    if (!onFoot()) return util::notify("Get out and stand at the edge of the road first");
    const Car& c = kCars[0];
    Vehicle v;
    Vector3 at = game::offset(game::me(), 0.f, -7.f, 0.f), floor;
    if (floorUnder(game::vec(at.x, at.y, at.z + 1.f), &floor)) at.z = floor.z + 0.6f;
    if (game::loadModel(c.key, 5000) && game::createVehicle(c.key, at, game::heading(game::me()), &v)) {
        for (int i = 0; i < 3; ++i) WAIT(0);
        vpresets::applyKeepingBody(v, c.preset);
    }
    game::releaseModel(c.key);
    radarInHand();
    if (backupAlive() < 2) callTeam(0, 2);
    util::notify("Roadside check in place. Face the traffic: the radar reads each car, Next Step pulls one over");
}

// ---- 1.35.0: the city's police are your allies: blue on the map, and you can talk to them or take them along.
bool policeModel(uint64_t key) {
    static std::vector<uint64_t> s_keys;
    if (s_keys.empty()) {
        for (const models::Model& m : models::list(models::PEDS)) {
            const std::string& n = m.name;
            if (n.compare(0, 2, "s_") && n.compare(0, 5, "ie_co") && n.compare(0, 9, "cs_deputy")) continue;
            if (n.find("police") != n.npos || n.find("copsc") != n.npos || n.find("cs_deputy") != n.npos || n.find("swat") != n.npos ||
                n.find("tacticallight") != n.npos || n.find("tacticalheavy") != n.npos) s_keys.push_back(m.key ? m.key : util::modelKey(n.c_str()));
        }
        s_keys.push_back(1);
        std::sort(s_keys.begin(), s_keys.end());
    }
    return key && std::binary_search(s_keys.begin(), s_keys.end(), key);
}
void dropAllies() { for (Ally& a : g_allies) dropBlip(a.blip); g_allies.clear(); }
void allyTick(double now) {
    if (!g_duty) { if (!g_allies.empty()) dropAllies(); return; }
    if (now < g_allyAt) return;
    g_allyAt = now + 2.0;
    for (size_t i = 0; i < g_allies.size();) {
        if (alive(g_allies[i].p) && distTo(g_allies[i].p) < 140.f && !in(g_backup, g_allies[i].p)) { ++i; continue; }
        dropBlip(g_allies[i].blip);
        g_allies.erase(g_allies.begin() + long(i));
    }
    for (const Ped& p : game::nearbyPeds(120.f, 64)) {
        if (g_allies.size() >= 12) break;
        if (!alive(p) || p == game::me() || in(g_backup, p) || in(g_victims, p) || p == g_deskOfficer || p == g_sus || robber(p) || !policeModel(game::modelOf(p))) continue;
        if (std::any_of(g_allies.begin(), g_allies.end(), [&](const Ally& a) { return a.p == p; })) continue;
        if (std::any_of(g_units.begin(), g_units.end(), [&](const Unit& u) { return u.cop[0] == p || u.cop[1] == p; })) continue;
        if (std::any_of(g_cordon.begin(), g_cordon.end(), [&](const Post& c) { return c.cop[0] == p || c.cop[1] == p; })) continue;
        Ally a;
        a.p = p;
        blipFollow(p, a.blip, "blip_style_cop_persistent", "blip_npc");
        g_allies.push_back(a);
    }
}
Ped allyNear() {
    Ped best;
    float d = 5.f;
    const auto look = [&](const Ped& p) { if (alive(p) && distTo(p) < d && !engine::ped::inAnyVehicle(toHandle(p))) { d = distTo(p); best = p; } };
    for (const Ally& a : g_allies) look(a.p);
    for (const Ped& p : g_backup) look(p);
    for (const Post& c : g_cordon) for (const Ped& p : c.cop) look(p);
    look(g_deskOfficer);
    return best;
}
void talkAlly() {
    const Ped p = allyNear();
    if (!alive(p)) return util::notify("No officer within 5 m (blue on the map)");
    static const char* const kSay[] = {"Quiet night so far. Stay safe out there.", "Watch the bridge, they drive like madmen.", "Good to see you. Need a hand?", "We had two robberies this week already.", "Coffee after the shift?"};
    TASK::TASK_TURN_PED_TO_FACE_ENTITY(p, game::me(), 3000, 0.f, 0.f, 0.f);
    gesture("Signal");
    const char* line = kSay[rand() % 5];
    util::notify("\"%s\"", i18n::tr(line).c_str());
    if (g_voice) voice::say(PED::IS_PED_MALE(p) ? voice::Who::Suspect : voice::Who::Victim, i18n::tr(line), 75);
}
void takeAlong() {
    const Ped p = allyNear();
    if (!alive(p) || in(g_backup, p) || p == g_deskOfficer) return util::notify("No other officer within 5 m (blue on the map)");
    if (int(g_backup.size()) >= kTeamMax) return util::notify("Your team is full (%d officers)", kTeamMax);
    engine::ped::clearTasks(toHandle(p), false);
    for (Post& c : g_cordon) for (int i = 0; i < 2; ++i) if (c.cop[i] == p) { dropBlip(c.blip[i]); c.cop[i] = Ped{}; }
    joinTeam(p);
    followMe(g_backup.size() - 1);
    util::notify("The officer comes with you");
}

// ---- 1.36.0: police cars close the street around a scene, their officers behind them, weapons on the building -----------
int cordonAlive() { int n = 0; for (const Post& c : g_cordon) for (const Ped& p : c.cop) n += alive(p) ? 1 : 0; return n; }
void dropCordon() {
    for (Post& c : g_cordon) {
        const bool far_ = !game::exists(c.v) || game::dist(game::coords(c.v), myPos()) > 90.f;
        for (int i = 0; i < 2; ++i) {
            dropBlip(c.blip[i]);
            const Ped p = c.cop[i];
            if (!game::exists(p) || in(g_backup, p)) continue;
            if (far_) { Entity e = p; game::deleteEntity(e); continue; }
            if (alive(p)) { engine::ped::clearTasks(toHandle(p), false); TASK::TASK_WANDER_STANDARD(p, 10.f, 10); }
            ENTITY::SET_ENTITY_AS_MISSION_ENTITY(p, FALSE, TRUE);
        }
        if (!game::exists(c.v)) continue;
        if (far_ && !(c.v == game::vehicle())) { Entity e = c.v; game::deleteEntity(e); }
        else ENTITY::SET_ENTITY_AS_MISSION_ENTITY(c.v, FALSE, TRUE);
    }
    g_cordon.clear();
}
// Worker fiber, at the end of the scene's own making.
void makeCordon() {
    if (g_op == kThief || g_op == kBrawl || g_op == kOfficer || !g_cordon.empty()) return;
    const int cars = g_op == kBank || g_op == kSwat || g_op == kAttack ? 3 : g_op == kStore ? 2 : 1;
    const Vector3 c = g_robberySite;
    std::vector<Vector3> used;
    for (int k = 0; k < 8 && int(g_cordon.size()) < cars; ++k) {
        const float a = float(k) * 0.785f + 0.3f;
        Vector3 at;
        float h = 0;
        if (!nodeNear(game::vec(c.x + std::cos(a) * 26.f, c.y + std::sin(a) * 26.f, c.z), &at, &h)) continue;
        const float d = flatDist(at, c);
        if (d < 12.f || d > 48.f || std::fabs(at.z - c.z) > 7.f || flatDist(at, myPos()) < 8.f) continue;
        if (std::any_of(used.begin(), used.end(), [&](const Vector3& u) { return flatDist(u, at) < 11.f; })) continue;
        const Car& car = kCars[g_cordon.size() % 2 ? 5 : 0];
        Post p;
        const bool made = game::loadModel(car.key, 5000) && game::createVehicle(car.key, at, h, &p.v);
        game::releaseModel(car.key);
        if (!made) continue;
        used.push_back(at);
        for (int i = 0; i < 3; ++i) WAIT(0);
        vpresets::applyKeepingBody(p.v, car.preset);
        ENTITY::SET_ENTITY_AS_MISSION_ENTITY(p.v, TRUE, TRUE);
        const float across = headingTo(at, c) + 1.571f;  // side on to the scene: a shield, and the road is closed
        ENTITY::SET_ENTITY_HEADING(p.v, across);
        VEHICLE::SET_VEHICLE_ENGINE_ON(p.v, TRUE, TRUE, FALSE);
        static const bool s_siren = game::nativeOk(0x313396396BBC68B5ull);
        if (s_siren) VEHICLE::SET_VEHICLE_ACT_AS_IF_HAS_SIREN_ON(p.v, TRUE);
        const float ux = (at.x - c.x) / d, uy = (at.y - c.y) / d;
        for (int i = 0; i < 2; ++i) {
            const float side = i ? 1.5f : -1.5f;
            Vector3 stand = game::vec(at.x + ux * 2.4f - uy * side, at.y + uy * 2.4f + ux * side, at.z), floor;
            if (floorUnder(game::vec(stand.x, stand.y, stand.z + 1.5f), &floor)) stand = floor;
            const bool heavy = g_op == kSwat || (g_op == kBank && g_cordon.empty());
            if (!createRobberyPed({heavy ? "s_m_x_aa_armoredswat_00" : i ? "s_f_x_vc_policedispatch_00" : "s_m_x_vc_policedispatch_00", "s_m_x_vd_policedispatch_00"},
                                  game::vec(stand.x, stand.y, stand.z + 0.15f), &p.cop[i])) continue;
            const Ped cop = p.cop[i];
            settle(cop, stand.z);
            ENTITY::SET_ENTITY_AS_MISSION_ENTITY(cop, TRUE, TRUE);
            bodyguards::ours(cop, g_shield);
            hold(cop);
            neverFlee(cop);
            arm(cop, heavy);
            ENTITY::SET_ENTITY_HEADING(cop, headingTo(stand, c));
            blipFollow(cop, p.blip[i], "blip_style_cop_persistent", "blip_npc");
            walkAiming(cop, stand, c);
        }
        g_cordon.push_back(p);
        if (!g_robbery) return dropCordon();  // cancelled meanwhile
    }
    util::log("police: cordon: %zu cars, %d officers around %s", g_cordon.size(), cordonAlive(), g_robberyName.c_str());
    if (!g_cordon.empty()) {
        radio(util::fmt(i18n::tr("Units on site. %d officers hold the perimeter.").c_str(), cordonAlive()));
        util::notify("Perimeter in place: %d officers around the scene (blue on the map). Talk to one of them", cordonAlive());
    }
}
void cordonTick(double now) {
    if (g_cordon.empty() || now - g_cordonAt < 2.0) return;
    g_cordonAt = now;
    if (!g_robbery) return dropCordon();
    if (g_getaway == 2 && alive(g_pursuit)) {  // the suspects drive off: the perimeter becomes the pursuit
        for (Post& c : g_cordon) {
            if (g_units.size() >= 3 || !game::exists(c.v) || !alive(c.cop[0])) continue;
            Unit u;
            u.v = c.v;
            for (int i = 0; i < 2; ++i) {
                dropBlip(c.blip[i]);
                u.cop[i] = c.cop[i];
                if (!alive(c.cop[i])) continue;
                engine::ped::clearTasks(toHandle(c.cop[i]), false);
                engine::ped::putInVehicle(toHandle(c.cop[i]), toHandle(c.v), i - 1);
            }
            blipFollow(u.cop[0], u.blip, "blip_style_cop_persistent", "blip_npc");
            g_units.push_back(u);
            g_unitsAsked = true;
            c = Post{};
        }
        g_cordon.erase(std::remove_if(g_cordon.begin(), g_cordon.end(), [](const Post& c) { return !c.v.valid(); }), g_cordon.end());
        return util::notify("The perimeter cars join the pursuit");
    }
    std::vector<Ped> loose;
    for (const Ped& r : robbers()) if (alive(r) && !inCustody(r) && !(r == g_sus)) loose.push_back(r);
    size_t k = 0;
    for (Post& c : g_cordon)
        for (int i = 0; i < 2; ++i) {
            const Ped cop = c.cop[i];
            if (!alive(cop)) { dropBlip(c.blip[i]); continue; }
            if (!g_yield.empty() && g_teamArrests && backupAlive() < 2) {  // somebody gave up: two of them come and arrest
                dropBlip(c.blip[i]);
                c.cop[i] = Ped{};
                engine::ped::clearTasks(toHandle(cop), false);
                joinTeam(cop);
                continue;
            }
            if (loose.empty()) continue;
            const Ped r = loose[k++ % loose.size()];
            if (g_fight && !g_inside) {
                if (now - c.told > 6.0 && !PED::IS_PED_IN_COMBAT(cop, r)) { bodyguards::fighter(cop, true); TASK::TASK_COMBAT_PED(cop, r, 0, 0, 0, 0); }
            } else if (now - c.told > 12.0) walkAiming(cop, game::coords(cop), game::coords(r));
        }
    for (Post& c : g_cordon) if (now - c.told > 12.0 || (g_fight && now - c.told > 6.0)) c.told = now;
}
// "Come out with your hands up": each call may bring one of them out; the more police around, the better it works.
void askSurrender() {
    const double now = util::now();
    if (!g_robbery || !g_sceneSpawned || !robbersFree()) return util::notify("Nobody to call out to here");
    if (nearestLoose() > 60.f) return util::notify("Get closer to the scene (60 m)");
    if (now - g_askAt < 9.0) return util::notify("Give them a moment to think");
    g_askAt = now;
    gesture("Halt");
    shout("You are surrounded! Come out with your hands up!");
    const int police = cordonAlive() + backupAlive();
    for (const Ped& r : robbers()) {
        if (!alive(r) || inCustody(r) || !roll((g_fight ? 6 : 14) + 3 * police)) continue;
        yield(r);
        return util::notify("One of them gives up: %d left", robbersFree());
    }
    suspectSays("Never! Stay back!");
    util::notify("They refuse. Try again, or move in with your team");
}
void situation() {
    const Ped p = allyNear();
    if (alive(p)) TASK::TASK_TURN_PED_TO_FACE_ENTITY(p, game::me(), 3000, 0.f, 0.f, 0.f);
    gesture("Signal");
    std::string line;
    if (g_robbery && g_sceneSpawned && robbersFree() > 0)
        line = util::fmt(i18n::tr(alive(g_hostage) && !g_hostageSafe ? "%d suspects, and they have hostages. We hold the street, you give the order."
                                                                 : "%d suspects. We hold the street, you give the order.").c_str(), robbersFree());
    else if (g_robbery && !g_sceneSpawned) line = util::fmt(i18n::tr("We are expected at %s. Let's go!").c_str(), g_robberyName.c_str());
    else if (g_robbery) line = i18n::tr("The scene is secure. Let's take them to the station.");
    else if (alive(g_pursuit)) line = i18n::tr("The suspect is on the run. Stay on him, we cut him off!");
    else line = util::fmt(i18n::tr("All quiet. %d arrests this shift, good work.").c_str(), g_arrests);
    util::notify("\"%s\"", line.c_str());
    if (g_voice) voice::say(voice::Who::Officer, line, 80);
}
// ---- 1.36.0: the handcuffs and the cell, played with the suspect ---------------------------------------------------------
float turnTo(float from, float to, float most) {
    const float d = std::remainder(to - from, 6.2831853f);
    return from + std::clamp(d, -most, most);
}
void motionTick(double now) {
    static double s_last = 0;
    const float dt = float(std::clamp(now - s_last, 0.0, 0.1));
    s_last = now;
    Motion& m = g_motion;
    if (!m.kind) { if (g_black > 0.f) g_black = (std::max)(0.f, g_black - dt * 1.6f); return; }
    const Ped me = game::me();
    const double t = now - m.at;
    const auto next = [&] { ++m.stage; m.at = m.still = now; };
    const auto end = [&] { if (onFoot()) engine::ped::clearTasks(toHandle(me), false); m = Motion{}; };
    if (!alive(me) || !alive(m.p) || (!(m.p == g_sus)) || distTo(m.p) > 60.f) return end();
    const auto away = [&] {  // both look the same way: they turn their back to you
        const float h = headingTo(myPos(), game::coords(m.p));
        ENTITY::SET_ENTITY_HEADING(m.p, turnTo(game::heading(m.p), h, dt * 4.5f));
        ENTITY::SET_ENTITY_HEADING(me, turnTo(game::heading(me), h, dt * 7.f));
        return std::fabs(std::remainder(game::heading(m.p) - h, 6.2831853f)) < 0.15f;
    };
    if (m.kind == 1) {
        if (distTo(m.p) > 8.f) return end();
        if (m.stage == 0) {
            const bool back = away();
            if ((back && distTo(m.p) < 1.35f) || t > 2.8) {
                if (onFoot()) engine::ped::clearTasks(toHandle(me), false);
                gesture("Cuff");
                next();
            }
        } else {
            away();
            if (m.stage == 1 && t > 0.75) { const Ped p = m.p; cuffsOn(); ENTITY::SET_ENTITY_HEADING(p, game::heading(p)); next(); }
            else if (m.stage == 2 && t > 0.6) m = Motion{};
        }
        return;
    }
    static const bool s_walk = game::nativeOk(0xB0E190742894A84Bull);
    if (m.stage == 0) {  // out of the vehicle
        const bool in_ = engine::ped::inAnyVehicle(toHandle(m.p)) || !onFoot();
        if (in_ && t < 8.0) return;
        if (in_) { util::notify("Get out of the vehicle, then try again"); return end(); }
        engine::ped::clearTasks(toHandle(m.p), false);
        hold(m.p);
        if (s_walk) TASK::TASK_GO_STRAIGHT_TO_COORD(m.p, m.door.x, m.door.y, m.door.z, 1.f, Any(20000), 0, Any(0), 0.5f, 0.f, 0);
        TASK::TASK_GO_TO_ENTITY(me, m.p, 20000, 1.1f, 1.f);
        m.last = game::coords(m.p);
        next();
    } else if (m.stage == 1) {  // to the door, you behind them
        const Vector3 at = game::coords(m.p);
        if (flatDist(at, m.last) > 0.35f) { m.last = at; m.still = now; }
        if (flatDist(at, m.door) > 1.8f && now - m.still < 2.5 && t < 20.0) return;
        engine::ped::clearTasks(toHandle(m.p), false);
        engine::ped::clearTasks(toHandle(me), false);
        hold(m.p);
        next();
    } else if (m.stage == 2) {
        away();
        if (t < 0.5) return;
        gesture("Fling");
        shout("In the cell! Move!");
        next();
    } else if (m.stage == 3) {  // the push, then the door closes
        if (t < 0.45) return;
        const float h = game::heading(me);
        static const bool s_push = game::nativeOk(0x91692E90E3664484ull);
        if (s_push) ENTITY::SET_ENTITY_VELOCITY(m.p, game::vec(-std::sin(h) * 4.5f, std::cos(h) * 4.5f, 0.8f));
        g_card = papersOf(m.p).name;
        next();
    } else if (m.stage == 4) {
        if (t < 0.5) return;
        g_black = (std::min)(1.f, g_black + dt * 2.2f);
        if (g_black < 1.f) return;
        locations::Place st;
        float d = 0;
        nearestStation(&st, &d);
        if (!bookPerson(m.p, st.name)) { util::notify("The game kept them: try again in a moment"); g_card.clear(); return end(); }
        forgetSuspect();
        engine::ped::clearTasks(toHandle(me), false);
        const double at = now;
        m = Motion{};
        g_cardUntil = at + 2.2;
    }
}
void drawCell() {
    const double now = util::now();
    if (now < g_cardUntil) g_black = 1.f;
    if (g_black <= 0.f) return;
    ui::rect(0.f, 0.f, 1.f, 1.f, uint32_t(g_black * 255.f));
    if (now >= g_cardUntil) return;
    for (int i = 0; i < 9; ++i) ui::rect(0.30f + 0.05f * float(i), 0.f, 0.006f, 1.f, 0x2A2D36FF);
    ui::rect(0.30f, 0.44f, 0.41f, 0.13f, 0x0A0713F0);
    ui::text(i18n::tr("IN CUSTODY"), 0.505f, 0.485f, 0.034f, 0xFFFFFFFF, 1);
    ui::text(g_card, 0.505f, 0.535f, 0.022f, 0x9FD0FFFF, 1);
}

// The stun gun: whoever it brings down has given up.
void stunTick() {
    static const bool s_ok = game::nativeOk(0x4BEC7117B045331Cull);
    if (!s_ok || !g_duty) return;
    const auto down = [](const Ped& p) { return alive(p) && distTo(p) < 40.f && PED::IS_PED_BEING_STUNNED(p, 0); };
    for (const Ped& r : robbers()) if (!inCustody(r) && down(r)) { yield(r); util::notify("Stunned: they give up. Put the handcuffs on"); }
    if (alive(g_pursuit) && !robber(g_pursuit) && !inCustody(g_pursuit) && down(g_pursuit)) { yield(g_pursuit); util::notify("Stunned: they give up. Put the handcuffs on"); }
    Ped p = g_sus;
    if (!alive(p)) p = game::recentAimedPed(3.0);
    if (!alive(p) || robber(p) || inCustody(p) || p == game::me() || in(g_backup, p) || policeModel(game::modelOf(p)) || storyMission(p) || !down(p)) return;
    if (!(g_sus == p)) forgetSuspect();
    g_sus = p;
    g_step = 1;
    g_answerAt = 0;
    ENTITY::SET_ENTITY_AS_MISSION_ENTITY(p, TRUE, TRUE);
    blipOn(p, g_susBlip, "blip_style_heat_vehicle");
    handsUp(p, 60000);
    util::notify("Stunned: they give up. Put the handcuffs on");
}

// The scene while it lasts: the noise, who covers whom, when the shooting starts, when the hostages are free.
void sceneTick(double now) {
    const float away = flatDist(myPos(), g_robberySite);
    const int loose = robbersFree();
    if (now < g_alarmEnd && away < 220.f) alarm::ring(int(70.f * std::pow(1.f - away / 220.f, 1.6f)));
    if (loose > 0 && now >= g_screamAt && away < 130.f) {  // the game's own screams, from the people there
        g_screamAt = now + 1.5 + (rand() % 20) * 0.1;
        std::vector<Ped> who;
        for (const std::vector<Ped>* v : {&g_crowd, &g_victims}) for (const Ped& p : *v) if (alive(p)) who.push_back(p);
        if (alive(g_hostage) && !g_hostageSafe) who.push_back(g_hostage);
        static const bool s_pain = game::nativeOk(0xFC75A31343651E99ull);
        if (!who.empty() && s_pain) AUDIO::PLAY_PAIN(who[size_t(rand()) % who.size()], 6 + rand() % 3, 0.f, FALSE, FALSE);
        if (!who.empty() && g_voice && away < 60.f && now >= g_helpAt) {  // and one you understand
            static const char* const kCry[] = {"Help! They have guns!", "Please, don't shoot!", "Police! Over here! Help us!", "Run! Run!"};
            g_helpAt = now + 9.0;
            voice::say(voice::Who::Victim, i18n::tr(kCry[rand() % 4]), int(80.f * (1.f - away / 75.f)));
        }
    }
    if (!loose) {
        if (g_op == kHouse && !g_breached) return;
        if (g_alarmEnd > now + 20.0) g_alarmEnd = now + 20.0;
        if (!g_hostageSafe && alive(g_hostage) && distTo(g_hostage) <= 12.f) rescueHostage();
        if (kOps[g_op].evidence && !g_evidence && !g_sceneSpawning) {
            g_evidence = 1;
            blipAt(g_robberySite, g_callBlip, "blip_style_objective", "blip_objective");
            util::notify("Scene secured. Seize the goods at the pink marker (Next Step)");
        }
        return;
    }
    // One who ran far enough is gone: until 1.33.0 the call waited for them for ever.
    for (const Ped& p : robbers())
        if (alive(p) && !inCustody(p) && !(p == g_sus) && flatDist(game::coords(p), g_robberySite) > 120.f && distTo(p) > (g_getaway == 2 ? 650.f : 200.f)) {
            letGo(p);
            if (p == g_call) { g_call = Ped{}; dropBlip(g_call1Blip); }
            else if (p == g_call2) { g_call2 = Ped{}; dropBlip(g_call2Blip); }
            else for (size_t i = 0; i < g_gang.size(); ++i) if (g_gang[i] == p) {
                if (i < g_gangBlips.size()) { dropBlip(g_gangBlips[i]); g_gangBlips.erase(g_gangBlips.begin() + long(i)); }
                g_gang.erase(g_gang.begin() + long(i));
                break;
            }
            return util::notify("A suspect got away");
        }
    if (g_fight) return;
    if (g_getaway) return getawayTick(now);
    if (g_stunEnd > 0) {
        if (now < g_stunEnd) return;
        g_stunEnd = 0;
        return openFire();
    }
    if (g_op == kThief || g_op == kBrawl) {
        for (const Ped& r : robbers()) {
            if (!alive(r) || inCustody(r) || r == g_sus || distTo(r) > 22.f || PED::IS_PED_FLEEING(r)) continue;
            if (g_op == kBrawl && !roll(4)) continue;  // most keep fighting until you order them to stop
            hold(r);
            TASK::TASK_FLEE_PED(r, game::me(), 0, 0);
        }
        return;
    }
    float d = 1e9f;
    for (const Ped& r : robbers()) if (alive(r) && !inCustody(r)) d = (std::min)(d, distTo(r));
    if ((d < 60.f && PED::IS_PED_SHOOTING(game::me())) || d < 2.f || (kOps[g_op].hot && d < 38.f) || (g_op == kSwat && d < 12.f)) return openFire();
    if (g_op != kAttack && g_op != kOfficer && g_op != kHouse) liveScene(now, d);
}

// Every half second, for the person you're dealing with.
void suspectTick(double now) {
    if (g_motion.kind) return;
    if (g_step == 0) {
        if (g_answerAt > 0 && now >= g_answerAt) answer();
        return;
    }
    cuffTick(now);
    pullTick(now);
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
    } else if (g_step == 4 && !seated && g_carTries < 2 && now - g_followAt > 1.5 && game::exists(g_car) &&
               game::dist(game::coords(g_sus), game::coords(g_car)) < 30.f) {
        ++g_carTries;  // they got out: back on the same seat, twice at most; then they walk behind you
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
                for (const locations::Place& x : all) if (x.name == p.name && flatDist(x.pos, p.pos) < 80.f) { dup = true; break; }
                if (!dup) all.push_back(p);
            }
        std::sort(all.begin(), all.end(), [&](const locations::Place& a, const locations::Place& b) {
            return flatDist(a.pos, at) < flatDist(b.pos, at);
        });
        if (all.empty()) { m.action("No police station in locations.txt", "", {}).na(); return; }
        m.action("Go Inside the Nearest Station", "Puts you inside when the game has rooms in that building. Some stations are only a front: the menu tells you.", [] {
            jobs::post("Police station", [] {
                locations::Place st;
                float d = 0;
                if (!nearestStation(&st, &d) || d > 150.f) return util::notify("Go to a station first: choose one in this list");
                Vector3 in_, street;
                int id = 0;
                float z = myPos().z;
                if (streetSpot(st.pos, &street)) z = street.z;
                if (!insideSpot(st.pos, z, &in_, &id)) return util::notify("%s has no rooms in the game: use its locker outside", st.name.c_str());
                teleport::Request r;
                r.to = game::vec(in_.x, in_.y, in_.z + 1.f);
                r.mode = teleport::Mode::Exact;
                r.label = st.name;
                teleport::land(r);
            });
        }).markNew("1.35.0");
        for (const locations::Place& p : all) {
            const std::string name = p.name;
            const Vector3 pos = p.pos;
            m.action(util::fmt(p.inside ? "%s  (%.1f km, open)" : "%s  (%.1f km)", name.c_str(), flatDist(pos, at) / 1000.f),
                     "Takes you to the street in front of this station (never on its roof).", [name, pos] {
                         jobs::post("Police station", [name, pos] {
                             teleport::Request r;
                             Vector3 street;
                             const bool known = streetSpot(pos, &street);
                             r.to = known ? street : pos;
                             r.label = name;
                             if (!teleport::land(r).ok) return;
                             WAIT(500);
                             Vector3 floor;  // the middle of the building was a roof: down to the street
                             if (!streetSpot(pos, &street)) return;
                             if (known && std::fabs(myPos().z - street.z) < 3.f) return;
                             if (floorUnder(game::vec(street.x, street.y, street.z + 1.6f), &floor)) street.z = floor.z;
                             game::teleport(game::me(), game::vec(street.x, street.y, street.z + 1.1f));
                         });
                     });
        }
    };
    return id;
}

// The uniform puts you on duty, with the service weapons and the radar.
void becomeOfficer(const std::string& model) {
    jobs::post("Police uniform", [model] {
        wardrobe::becomeInLook(util::modelKey(model), -1);
        if (game::modelOf(game::me()) != util::modelKey(model)) return;
        WAIT(300);
        if (g_duty) return giveService(true);
        g_duty = true;
        dutyChanged();
    });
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
                         becomeOfficer(model);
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
        .action("Service Weapons", "Baton, stun gun, pistol, shotgun, rifle and flashlight. You also get them by going on duty or putting on a uniform.", [] {
            if (!atStation(true)) return;
            jobs::post("Service weapons", [] { giveService(true); });
        })
        .link("Service Vehicles", cars, "Police cars in their police livery.");
    const int id = ui::create("Station Locker", "police_locker");
    ui::get(id)
        .action("Call Desk Officer", "Place a police officer at this station. Walk to the blue map marker to talk and use the service locker.",
                [] { jobs::post("Station desk officer", [] { spawnDeskOfficer(); }); })
        .action("Talk to Desk Officer", "You must be within 6 m of the officer at the station desk.", [] { talkToDesk(); })
        .link("Uniform", uniforms, "Become an officer in the model's default police uniform.")
        .action("Service Weapons", "Baton, stun gun, pistol, shotgun, rifle and flashlight. You also get them by going on duty or putting on a uniform.", [] {
            if (!atStation(true)) return;
            jobs::post("Service weapons", [] { giveService(true); });
        })
        .link("Service Vehicles", cars, "Police cars in their police livery.")
        .toggle("Locker Anywhere", &g_lockerAnywhere, "Off: the locker only works within 60 m of a police station. On: anywhere.");
    return id;
}
}  // namespace

void team(bool swat) {
    if (!g_duty) { g_duty = true; dutyChanged(); }
    jobs::post("Police backup", [swat] { callTeam(swat ? 1 : 0, g_teamSize); });
}

int buildMenu() {
    loadRio();
    loadCareer();
    const int stations = buildStations();
    const int locker = buildLocker();
    const int dispatch = ui::create("Dispatch Calls", "police_dispatch");
    ui::get(dispatch)
        .action("Bank Robbery", "Four armed robbers and three hostages in front of a bank, with the alarm ringing.", [] { startOp(kBank); })
        .action("Store Robbery", "Two armed robbers and three hostages in front of a store.", [] { startOp(kStore); })
        .action("Drug Recovery", "Four dealers around their goods: stop them, then seize the goods.", [] { startOp(kDrugs); }).markNew("1.32.0")
        .action("House Raid", "Walk to the door and announce yourself (Next Step). They run, or they shoot.", [] { startOp(kHouse); }).markNew("1.32.0")
        .action("Armed Attack", "Four shooters in a busy place, people running everywhere.", [] { startOp(kAttack); }).markNew("1.32.0")
        .action("SWAT Raid", "Six gang members, and your SWAT team meets you on site.", [] { startOp(kSwat); }).markNew("1.32.0")
        .action("Officer in Trouble", "Two officers under fire: help them before it's too late.", [] { startOp(kOfficer); }).markNew("1.33.0")
        .action("Street Fight", "Four people fighting, no weapons: warn them, separate them, arrest them.", [] { startOp(kBrawl); }).markNew("1.33.0")
        .action("Bag Thief", "One thief on foot who runs when you come near: chase them, or send an officer.", [] { startOp(kThief); }).markNew("1.33.0")
        .action("Vehicle Pursuit", "A driver near you takes off in their vehicle: chase them, stop them and arrest the driver "
                                   "($1,500 bonus at the station).", [] { startPursuit(); }).exp()
        .action("Random Callout", "Dispatch chooses: any of these calls.", [] { callout(); })
        .action("Cancel the Call", "Dispatch sends someone else.", [] { if (g_robbery) clearRobbery(true, "cancelled"); })
        .list("Number of Suspects", &g_sceneSize, {"Fewer", "Normal", "More"}, "How many suspects each call has.").markNew("1.33.0")
        .list("Suspects Give Up", &g_giveUp, {"Rarely", "Normal", "Often"}, "How easily they put their hands up in front of your team.").markNew("1.33.0")
        .integer("Time Between Calls", &g_every, 30, 600, 30, "%d s", "How long dispatch leaves you alone between two calls.").markNew("1.33.0")
        .toggle("Robberies Inside", &g_useInside, "On: inside the banks and stores you can walk into, in front of the others. Off: always in front.").markNew("1.35.0");
    const int backup = ui::create("My Team", "police_backup");
    ui::get(backup)
        .action("Call My Team", "They appear behind you, follow you, get in your vehicle with you and fight your suspects.",
                [] { jobs::post("Police backup", [] { callTeam(g_teamKind, g_teamSize); }); }).markNew("1.32.0")
        .list("Team", &g_teamKind, {"Patrol", "SWAT", "Tactical Officers", "Motorcycle Officers", "Beach Officers"}, "The game's own officers, in uniform. The SWAT and the tactical officers have rifles.").markNew("1.33.0")
        .integer("Team Size", &g_teamSize, 1, kTeamMax, 1, "%d", "How many officers come. Your vehicle needs the seats.").markNew("1.32.0")
        .toggle("Arrive by Car", &g_byCar, "They come in a police car from the nearest road and get out near you. Off: right behind you.").markNew("1.33.0").exp()
        .toggle("Team Arrests by Itself", &g_teamArrests, "They cover the suspects, order them to surrender, and put the handcuffs on.").markNew("1.33.0")
        .toggle("Safe From Your Shots", &g_shield, "Your bullets don't hurt your officers. Off: they can be hurt by you.").markNew("1.33.0")
        .action("Flashbang", "At a call, within 45 m: it hurts nobody, but the suspects cower for a few seconds and some give up.", [] { flashbang(); }).markNew("1.33.0")
        .action("Talk to an Officer", "Any officer within 5 m: the city's police are blue on the map while you're on duty.", [] { talkAlly(); }).markNew("1.35.0")
        .action("Take an Officer Along", "The officer beside you joins your team.", [] { takeAlong(); }).markNew("1.35.0")
        .action("Team: Hold Position", "They stay where they are.", [] { teamHold(); }).markNew("1.32.0")
        .action("Backup: Go After the Suspect", "At a call: the whole team moves in. Else one officer runs to the person you stopped or aim at, and arrests them.",
                [] { backupEngage(); })
        .action("Backup: Follow Me", "The officers come back and follow you.", [] { backupFollow(); })
        .action("Dismiss Backup", "The officers leave.", [] { dismissBackup(); })
        .info("Officers With You", "Backup officers still standing.", [] { return util::fmt("%d", backupAlive()); });
    const int traffic = ui::create("Traffic Stop", "police_traffic");
    ui::get(traffic)
        .action("Pull Over the Vehicle", "The vehicle ahead of you (35 m), or the one whose driver you aim at, brakes and stops.",
                [] { trafficStop(); }).exp()
        .action("Roadside Check", "Stand at the edge of a road or motorway: your police car and two officers come, the radar is on, and Next Step pulls over the car you face.",
                [] { if (!g_duty) { g_duty = true; dutyChanged(); } jobs::post("Roadside check", [] { roadside(); }); }).markNew("1.35.0")
        .action("Talk to Them", "A different question each time. Someone who hides something answers badly.", [] { talkTo(); }).markNew("1.35.0")
        .action("Ask for the Papers", "They show their license, on the right of the screen: look for what is wrong.", [] { askPapers(); }).markNew("1.35.0")
        .action("The Papers Are Real", "Your verdict.", [] { judge(false); }).markNew("1.35.0")
        .action("The Papers Are Fake", "Your verdict. If you're right, you can arrest them.", [] { judge(true); }).markNew("1.35.0")
        .action("Search the Vehicle", "Within 6 m, on foot: drugs, weapons, stolen money... or nothing.", [] { searchCar(); }).markNew("1.35.0")
        .action("Order Out, Hands Up", "The stopped driver steps out of the vehicle; use it again for hands up.", [] { orderOut(); }).exp()
        .action("Check Their Papers", "Dispatch looks up their name: some are wanted, and that is worth more at the station.", [] { checkPapers(); }).markNew("1.34.0")
        .action("Breath Test", "Over 0.08% they are arrested, and that is worth more at the station.", [] { breathTest(); }).markNew("1.34.0")
        .action("Search", "What they really carry (their weapons).", [] { search(); })
        .toggle("Speed Radar", &g_radar, "On duty: reads the real speed of the vehicle ahead of you (35 m), or whose driver you aim at, and calls out the speeders.").markNew("1.34.0")
        .integer("Speed Limit", &g_limit, 30, 200, 10, "%d km/h", "Above it, the radar catches them. The faster they went, the bigger the ticket.").markNew("1.34.0")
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
        .action("Become Officer Mendez", "Mendez, on duty at once, with the service weapons and the radar.", [] { becomeOfficer("cs_mendez"); }).markNew("1.36.0")
        .toggle("Arrest Assist", &g_assist, "An escorted suspect gets in when you do, and is booked when you stop at a station.")
        .markNew("1.29.0")
        .link("Police Stations", stations, "Every police and sheriff station, nearest first: teleport there.")
        .link("Station Locker", locker, "Call a real desk officer at the station, talk to them, and use the uniform, weapons and vehicle locker.")
        .link("Dispatch Calls", dispatch, "Robberies, drug recovery, house raids, armed attacks, SWAT raids and pursuits.")
        .link("Traffic Stop", traffic, "Pull a vehicle over, order the driver out, search, ticket or arrest.")
        .link("My Team", backup, "Your own patrol or SWAT team: they follow you, ride with you and go after your suspects.")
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
        .action("Take a Callout", "Dispatch picks a call near you.",
                [] { callout(); })
        .toggle("Automatic Callouts", &g_callouts, "While on duty, calls of every kind come in by themselves, one after the other.")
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
        .info("Current Call", "Current dispatch objective and scene status.", [] {
            if (!g_robbery) return i18n::tr("No active call");
            if (!g_sceneSpawned) return util::fmt(i18n::tr("En route to %s").c_str(), g_robberyName.c_str());
            return util::fmt(i18n::tr("%d suspects remaining; hostage %s").c_str(), robbersAlive(),
                             g_hostageSafe ? i18n::tr("safe").c_str() : alive(g_hostage) ? i18n::tr("held").c_str() : i18n::tr("down").c_str());
        })
        .action("Check Their Papers", "Dispatch looks up their name: some are wanted, and that is worth more at the station.", [] { checkPapers(); }).markNew("1.34.0")
        .action("Breath Test", "Over 0.08% they are arrested, and that is worth more at the station.", [] { breathTest(); }).markNew("1.34.0")
        .info("Rank", "Arrests (10 points), tickets (3) and calls (15) earn promotions, kept between sessions. Each rank pays 10% more.", [] {
            const int r = rankOf(g_points);
            return r + 1 < kRankCount ? util::fmt("%s, %d / %d", i18n::tr(kRanks[r].name).c_str(), g_points, kRanks[r + 1].points)
                                      : util::fmt("%s, %d", i18n::tr(kRanks[r].name).c_str(), g_points);
        }).markNew("1.34.0")
        .info("Career", "Arrests, tickets and calls since the beginning.", [] {
            return util::fmt("%d / %d / %d", g_lifeArrests, g_lifeTickets, g_lifeCalls);
        }).markNew("1.34.0")
        .info("Shift", "Arrests, tickets and callouts since the game started, and what the force paid you.", [] {
            return util::fmt(i18n::tr("%d arrests, %d tickets, %d callouts, $%lld").c_str(), g_arrests, g_tickets, g_callsDone,
                             (long long)g_earned);
        });
    return id;
}

// L2 and Right on the pad: the next step without the menu.
constexpr int kStepCombo = ui::kPadLT | 0x0008;

// The call on screen: its name and distance at the top, and a marker over the place itself.
void drawCall() {
    if (!g_robbery || ui::hidden()) return;
    const float d = flatDist(myPos(), g_robberySite);
    std::string line = util::fmt("%s - %s - %d m", i18n::tr(kOps[g_op].title).c_str(), g_robberyName.c_str(), int(d));
    if (g_sceneSpawned && robbersFree()) line += " - " + util::fmt(i18n::tr("%d suspects").c_str(), robbersFree());
    if (g_evidence == 1) line += " - " + i18n::tr("Seize the goods");
    ui::rect(0.5f - 0.36f / ui::winAspect(), 0.030f, 0.72f / ui::winAspect(), 0.034f, 0x0A0713B0);
    ui::text(line, 0.5f, 0.048f, 0.017f, 0xFFFFFFFF, 1);
    float sx = 0, sy = 0;
    if (d < 5.f || !game::worldToScreen(game::vec(g_robberySite.x, g_robberySite.y, g_robberySite.z + 3.f), &sx, &sy)) return;
    ui::rect(sx - 0.004f / ui::winAspect(), sy, 0.008f / ui::winAspect(), 0.030f, 0xFF4FA3E0);
    ui::text(util::fmt("%d m", int(d)), sx, sy - 0.014f, 0.016f, 0xFF9FD0FF, 1);
}

// 1.35.0: what you can do with the person in front of you, without the menu: L2 + Up / Down chooses, L2 + Right does it
// (keyboard: Alt + the arrows).
struct Choice { const char* label; void (*fn)(); };
bool asking() {  // L2 / LT or Alt held: every choice, even with nobody in front of you
    DWORD pid = 0;
    GetWindowThreadProcessId(GetForegroundWindow(), &pid);
    return ui::padHeld(ui::kPadLT) || (pid == GetCurrentProcessId() && (GetAsyncKeyState(VK_MENU) & 0x8000));
}
void policeCar() {
    vpresets::Setup set;
    const Car& c = kCars[0];
    set.name = c.name;
    set.preset = c.preset;
    vehicles::spawnWith(c.key, c.name, vpresets::encode(set), {});
}
std::vector<Choice> choices() {
    std::vector<Choice> v;
    if (!g_duty || g_motion.kind || atDoor() || atAssault()) return v;
    const bool held = asking();
    if (alive(g_sus)) {
        const float d = distTo(g_sus);
        if (g_step == 1 && d <= 8.f && !robber(g_sus)) {
            const Papers& f = papersOf(g_sus);
            const bool showing = f.shown && !f.judged;
            if (showing) { v.push_back({"The papers are real", [] { judge(false); }}); v.push_back({"The papers are fake", [] { judge(true); }}); }
            else if (!f.shown) v.push_back({"Ask for the papers", askPapers});
            v.push_back({"Talk", talkTo});
            v.push_back({"Call dispatch about the name", checkPapers});
            v.push_back({"Breath test", breathTest});
            if (game::exists(g_stopCar) && !f.searched) v.push_back({"Search the vehicle", searchCar});
            if (game::exists(carOf(g_sus))) v.push_back({"Order out", orderOut});
            else { v.push_back({"Search the person", search}); v.push_back({"Cuff", cuff}); }
            v.push_back({"Give a ticket", giveTicket});
            v.push_back({"Let them go", release});
        } else if (g_step == 1 && d <= 8.f) {
            v.push_back({"Cuff", cuff});
            v.push_back({"Search the person", search});
        } else if ((g_step == 2 || g_step == 3) && (d <= 8.f || held)) {
            if (robbersFree() > 0 && nearestLoose() < 40.f) v.push_back({"Arrest the next one", stopPerson});
            if (nearStation()) v.push_back({"Put in the cell", book});
            if (g_step == 2) v.push_back({"Escort", escort});
            v.push_back({"Put in the vehicle", putInCar});
            v.push_back({"Search the person", search});
            v.push_back({"Let them go", release});
        } else if (g_step == 4 && nearStation()) v.push_back({"Put in the cell", book});
        return v;
    }
    if (atEvidence()) return v;
    const bool scene = g_robbery && g_sceneSpawned && robbersFree() > 0 && nearestLoose() < 60.f;
    const Ped ally = allyNear();
    if (alive(ally) && (held || !in(g_backup, ally)) && (!scene || nearestLoose() > 9.f)) {
        v.push_back({"Ask about the situation", situation});
        if (!scene) v.push_back({"Talk to the officer", talkAlly});
        if (!in(g_backup, ally) && !(ally == g_deskOfficer)) v.push_back({"Take the officer along", takeAlong});
    }
    if (!held) return v;
    if (scene) {
        v.insert(v.begin(), Choice{"Stop someone", nextStep});
        v.push_back({"Order them to come out", askSurrender});
        if (backupAlive()) v.push_back({"Send the team in", backupEngage});
        v.push_back({"Throw a flashbang", flashbang});
    } else v.push_back({"Stop someone", nextStep});
    if (backupAlive()) { if (g_teamHold) v.push_back({"Team: follow me", backupFollow}); else v.push_back({"Team: hold here", teamHold}); }
    else v.push_back(Choice{"Call my team", [] { team(false); }});
    if (scene) return v;
    v.push_back({"Radar in hand", radarInHand});
    if (onFoot()) {
        v.push_back({"Roadside check", [] { jobs::post("Roadside check", [] { roadside(); }); }});
        v.push_back({"Bring me a police car", policeCar});
    }
    if (!g_robbery && !alive(g_pursuit)) v.push_back({"Take a callout", callout});
    return v;
}
bool altKey(int vk) {
    static bool s_down[256] = {};
    DWORD pid = 0;
    GetWindowThreadProcessId(GetForegroundWindow(), &pid);
    const bool now = pid == GetCurrentProcessId() && (GetAsyncKeyState(VK_MENU) & 0x8000) && (GetAsyncKeyState(vk) & 0x8000), hit = now && !s_down[vk];
    s_down[vk] = now;
    return hit;
}
void drawPapers() {
    if (util::now() > g_showPapers || !alive(g_sus) || ui::hidden()) return;
    const Papers& f = papersOf(g_sus);
    const float w = 0.40f / ui::winAspect(), x = 0.97f - w, y = 0.30f;
    ui::rect(x, y, w, 0.250f, 0xF2EAD8F4);
    ui::rect(x, y, w, 0.040f, 0x1F4E8CFF);
    ui::text(f.flaw == 2 ? "LEONYDA  DRIVER LICENSE" : "LEONIDA  DRIVER LICENSE", x + w * 0.5f, y + 0.021f, 0.018f, 0xFFFFFFFF, 1);
    const std::string lines[] = {f.name, util::fmt(i18n::tr("Born in %d").c_str(), f.born), util::fmt(i18n::tr("Number %s").c_str(), f.number.c_str()),
                                 util::fmt(i18n::tr("Valid until %d").c_str(), f.expires)};
    for (int i = 0; i < 4; ++i) ui::text(lines[i], x + w * 0.5f, y + 0.066f + 0.030f * float(i), 0.019f, 0x14181FFF, 1);
    ui::text(i18n::tr("Real: LEONIDA, number starts with the year of birth,"), x + w * 0.5f, y + 0.200f, 0.0125f, 0x3A3F4AFF, 1);
    ui::text(i18n::tr("valid for 8 years at most"), x + w * 0.5f, y + 0.222f, 0.0125f, 0x3A3F4AFF, 1);
}
void drawChoices() {
    const std::vector<Choice> v = choices();
    if (v.empty() || ui::hidden()) return;
    const float w = 0.40f / ui::winAspect(), x = 0.97f - w, y = 0.57f, h = 0.030f;
    const int pick = std::clamp(g_pick, 0, int(v.size()) - 1);
    ui::rect(x, y, w, h * float(v.size()) + 0.030f, 0x0A0713C8);
    for (int i = 0; i < int(v.size()); ++i) {
        if (i == pick) ui::rect(x, y + h * float(i), w, h, ui::accent());
        ui::text(i18n::tr(v[size_t(i)].label), x + w * 0.5f, y + h * (float(i) + 0.53f), 0.016f, 0xFFFFFFFF, 1);
    }
    ui::text(i18n::tr("L2 / LT (or Alt) + Up / Down: choose, Right: do it"), x + w * 0.5f, y + h * float(v.size()) + 0.016f, 0.012f, 0xFFFFFFB0, 1);
}

void draw() {
    drawCell();
    if (!g_duty || ui::isOpen()) return;
    drawCall();
    drawPapers();
    drawChoices();
    if (g_radar && !ui::hidden() && game::exists(g_radarCar)) {
        const bool over = g_radarKmh > float(g_limit) + 3.f;
        const float rw = 0.20f / ui::winAspect(), rx = 0.5f - rw * 0.5f, ry = 0.785f;
        ui::rect(rx, ry, rw, 0.058f, 0x0A0713C8);
        ui::rect(rx, ry, rw, ui::PY(2), over ? 0xFF5468FF : 0x5BE38AFF);
        ui::text(util::fmt("%d km/h", int(g_radarKmh)), 0.5f, ry + 0.023f, 0.026f, over ? 0xFF7A8AFF : 0xFFFFFFFF, 1);
        ui::text(util::fmt(i18n::tr("RADAR  limit %d").c_str(), g_limit), 0.5f, ry + 0.046f, 0.013f, 0xFFFFFFB0, 1);
    }
    if (ui::hidden() || !choices().empty() || (!ui::padHeld(ui::kPadLT) && !atDoor() && !atEvidence() && !atAssault())) return;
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
    if (g_duty && !ui::isOpen()) {
        const bool go = ui::padComboPressed(kStepCombo) || altKey(VK_RIGHT);
        const int move = (ui::padComboPressed(ui::kPadLT | 0x0002) || altKey(VK_DOWN) ? 1 : 0) - (ui::padComboPressed(ui::kPadLT | 0x0001) || altKey(VK_UP) ? 1 : 0);
        if (go || move) {
            const std::vector<Choice> v = choices();
            const int n = int(v.size());
            if (n) g_pick = (std::clamp(g_pick, 0, n - 1) + move + n) % n;
            if (go && n) { const auto fn = v[size_t(g_pick)].fn; g_pick = 0; fn(); }
            else if (go) nextStep();
        }
        static size_t s_n = 0;
        const size_t n = choices().size();
        if (n != s_n) { s_n = n; g_pick = 0; }  // another list: from its first line
    } else if (!g_duty && !ui::isOpen() && alive(game::me()) && (ui::padComboPressed(kStepCombo) || altKey(VK_RIGHT)) && policeModel(game::modelOf(game::me()))) nextStep();
    motionTick(now);
    radarTick(now);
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
    for (size_t i = 0; i < g_held.size();) {
        const Ped p = g_held[i];
        if (alive(p) && distTo(p) <= 90.f) { ++i; continue; }
        if (alive(p) && !bookPerson(p, i18n::tr("the station, by a patrol"))) { ++i; continue; }
        g_held.erase(g_held.begin() + long(i));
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
            const int before = int(g_call.valid()) + int(g_call2.valid()) + int(g_gang.size());
            if (g_call.valid() && !alive(g_call)) { g_call = Ped{}; dropBlip(g_call1Blip); }
            if (g_call2.valid() && !alive(g_call2)) { g_call2 = Ped{}; dropBlip(g_call2Blip); }
            for (size_t i = 0; i < g_gang.size();) {
                if (alive(g_gang[i])) { ++i; continue; }
                if (i < g_gangBlips.size()) { dropBlip(g_gangBlips[i]); g_gangBlips.erase(g_gangBlips.begin() + long(i)); }
                g_gang.erase(g_gang.begin() + long(i));
            }
            const int left = int(g_call.valid()) + int(g_call2.valid()) + int(g_gang.size());
            if (left < before) {
                util::notify("Suspect down. %d left", left);
                if (g_fight && left == 1 && !alive(g_sus) && rand() % 2) {  // the last one may give up
                    for (const Ped& r : robbers()) if (alive(r) && !inCustody(r)) {
                        g_sus = r;
                        g_step = 1;
                        blipOn(r, g_susBlip, "blip_style_heat_vehicle");
                        handsUp(r, 60000);
                        util::notify("The last suspect gives up: cuff them");
                    }
                }
            }
            for (size_t i = 0; i < g_yield.size();) { if (alive(g_yield[i])) ++i; else g_yield.erase(g_yield.begin() + long(i)); }
            if (!g_hostageSafe && g_hostage.valid() && !alive(g_hostage) && g_hostageBlip) {  // said once
                util::notify("Hostage is down. Secure the scene and arrest any surviving suspects");
                dropBlip(g_hostageBlip);
            }
            finishRobberyIfReady();
        } else if (!g_sceneSpawning && now >= g_sceneAt && flatDist(myPos(), g_robberySite) <= 110.f) {
            g_sceneSpawning = true;
            if (!jobs::post("Robbery scene", [] { spawnRobberyScene(); })) g_sceneSpawning = false;
        }
        const bool withYou = alive(g_sus) && robber(g_sus) && g_step >= 2;  // on the way to the station with one of them
        if (g_sceneSpawned && !withYou && !g_getaway && flatDist(myPos(), g_robberySite) > 450.f) {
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
        if (i < g_mateAt.size()) g_mateAt.erase(g_mateAt.begin() + long(i));
        if (i < g_mates.size()) g_mates.erase(g_mates.begin() + long(i));
        util::notify("Officer down! %d with you", int(g_backup.size()) - 1);
        g_backup.erase(g_backup.begin() + long(i));
    }
    careerTick();
    chaseTick(now);
    cordonTick(now);
    allyTick(now);
    stunTick();
    cuffLooks(now);
    if (!g_backup.empty()) {
        teamThink(now);
        teamTick(now);
    }
    if (alive(g_sus) || alive(g_waiting)) g_nextCallout = (std::max)(g_nextCallout, now + 20.0);  // one thing at a time
    if (g_duty && g_callouts && !g_robbery && !alive(g_pursuit) && now >= g_nextCallout) {
        g_nextCallout = now + double(g_every);
        callout();
    }
}

bool onDuty() { return g_duty; }

void reset() {
    g_radar = false;
    g_motion = Motion{};
    g_black = 0.f;
    dropCordon();
    g_radarCar = g_caught = Vehicle{};
    dropAllies();
    g_pursuit = Ped{};
    dropUnits();
    if (game::exists(g_getCar) && !(g_getCar == game::vehicle())) { Entity e = g_getCar; game::deleteEntity(e); }
    g_getCar = Vehicle{};
    g_roles.clear();
    g_getaway = 0;
    g_pullAt = g_showPapers = g_seenAt = 0;
    g_stopCar = Vehicle{};
    g_papers = Papers{};
    if (g_duty) {
        player::State& s = player::state();
        s.policeIgnore = g_prevIgnore;
        if (game::exists(game::me())) PLAYER::SET_POLICE_IGNORE_PLAYER(game::me(), s.policeIgnore ? TRUE : FALSE);
    }
    g_duty = false;
    voice::hush();
    dropBlip(g_stationBlip);
    g_orderedOut = false;
    for (const Ped& p : {g_sus, g_waiting}) if (game::exists(p)) letGo(p);
    for (Ped p : g_held) if (game::exists(p) && game::spawnedByKerosene(p)) { Entity e = p; game::deleteEntity(e); }
    for (Ped p : g_gang) if (game::exists(p) && game::spawnedByKerosene(p)) { Entity e = p; game::deleteEntity(e); }
    g_held.clear();
    g_gang.clear();
    g_victims.clear();
    g_breached = false;
    g_evidence = 0;
    alarm::stop();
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
    g_yield.clear();
    g_cuffLooks.clear();
    g_assault = false;
    g_stunEnd = 0;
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
