// Zenix - Police Mode (1.9.0): play as a police officer, in the spirit of LSPDFR on GTA V (an ergonomics idea only,
// none of its code or files). Built only on what Zenix already uses elsewhere:
//   - on duty: Police Ignore You (player.cpp) plus a wanted level cleared every second;
//   - stations: the police stations of Kerosene\locations.txt, teleport and a 60 m range for the locker;
//   - uniform: Become in Look of a police model (wardrobe.cpp), weapons with weapons::giveTo, vehicles with the
//     Vehicle Spawner's police versions (presets from vehicles.txt);
//   - stops and arrests: TASK_HANDS_UP and the follow / seat helpers the NPC Inspector and Bodyguards use;
//   - search: the weapons the person really carries (weapons::inventory);
//   - booking: the person is removed at a station and the game pays you (wallet::credit).
// GTA VI 1.0.2.1 has no handcuff or arrest animation for a plugin (no TASK_PLAY_ANIM), so a cuffed person keeps
// their hands up. Task rows are EXP (corroborated natives, not yet checked in game for this page).
#include "kerosene.h"

namespace police {
namespace {
using engine::Handle;

bool g_duty = false;
bool g_prevIgnore = false;
bool g_lockerAnywhere = false;
bool g_callouts = false;      // automatic callouts while on duty
int g_calloutMinutes = 3;

Ped g_sus;                    // the person you're dealing with
int g_susBlip = 0;
int g_step = 0;               // 0 none, 1 stopped, 2 cuffed, 3 escorted, 4 in your vehicle
Ped g_call;                   // the suspect of the current callout
int g_callBlip = 0;
int g_arrests = 0, g_callsDone = 0;
int64_t g_earned = 0;
double g_nextTick = 0, g_nextCallout = 0;

constexpr float kStationRange = 60.f;
constexpr int64_t kBookingPay = 500, kCalloutBonus = 1000;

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
bool storyMission(const Ped& p) { return ENTITY::GET_ENTITY_POPULATION_TYPE(p) == 7; }
Vector3 myPos() { return game::coords(game::me()); }
float distTo(const Ped& p) { return game::dist(game::coords(p), myPos()); }

void hold(const Ped& p) {
    PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(p, TRUE);  // fear and shock events don't cancel our task
    PED::SET_PED_KEEP_TASK(p, TRUE);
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

void forgetSuspect() {
    dropBlip(g_susBlip);
    g_sus = Ped{};
    g_step = 0;
}

// The nearest police station (Police, Sheriff or VCPD in its name) and how far it is.
bool nearestStation(locations::Place* out, float* metres) {
    const Vector3 at = myPos();
    bool found = false;
    float best = 1e9f;
    for (const char* q : {"Police", "Sheriff", "VCPD"})
        for (const locations::Place& p : locations::find(q, at, 3)) {
            const float d = game::dist(p.pos, at);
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

// The person to deal with: the one you aim at (or aimed at in the last 3 s), else the one you face within 10 m.
Ped pickTarget() {
    Ped p = game::recentAimedPed(3.0);
    if (!alive(p) || p == game::me()) p = peds::clothingCandidate();
    if (!alive(p) || distTo(p) > 25.f) return Ped{};
    if (bodyguards::isBodyguard(p)) return Ped{};
    return p;
}
bool needSuspect() {
    if (alive(g_sus)) return true;
    forgetSuspect();
    util::notify("Stop someone first: aim at them (or face them) and use Stop the Person");
    return false;
}

void stopPerson() {
    const Ped p = pickTarget();
    if (!game::exists(p)) return util::notify("Nobody to stop: aim at a person within 25 m, or face them");
    if (storyMission(p)) return util::notify("Story mission characters cannot be stopped");
    if (!(g_sus == p)) forgetSuspect();
    g_sus = p;
    hold(p);
    if (engine::ped::inAnyVehicle(toHandle(p))) {
        engine::ped::leaveVehicle(toHandle(p));
        util::notify("Police! Step out of the vehicle (then Stop the Person again for hands up)");
    } else {
        TASK::TASK_HANDS_UP(p, 60000, game::me(), -1, 0);
        util::notify("Police! Hands up");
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
    hold(g_sus);
    TASK::TASK_HANDS_UP(g_sus, 600000, game::me(), -1, 0);  // no handcuff animation in this build: hands stay up
    g_step = 2;
    util::notify("Cuffed: they stay put with their hands up. Escort them or put them in your vehicle");
}

void escort() {
    if (!needSuspect()) return;
    if (g_step < 2) return util::notify("Cuff them first");
    engine::ped::clearTasks(toHandle(g_sus), false);
    hold(g_sus);
    engine::ped::follow(toHandle(g_sus), toHandle(game::me()), engine::Vec3{0.8f, -1.2f, 0.f}, 1.f);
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
            g_step = 4;
            return util::notify("In the vehicle. Drive to a police station and Book Them");
        }
    }
    util::notify("No free passenger seat in that vehicle");
}

void book() {
    if (!needSuspect()) return;
    if (g_step < 2) return util::notify("Cuff them first");
    locations::Place st;
    float d = 0;
    if (!nearestStation(&st, &d) || d > kStationRange)
        return util::notify("Book them at a police station: drive within 60 m of one (Police Stations)");
    if (distTo(g_sus) > 25.f) return util::notify("Bring them with you (within 25 m)");
    const bool wasCall = g_sus == g_call;
    Entity e = g_sus;
    dropBlip(g_susBlip);
    if (!game::deleteEntity(e)) return util::notify("The game kept them: try again in a moment");
    g_sus = Ped{};
    g_step = 0;
    ++g_arrests;
    int64_t pay = kBookingPay;
    if (wasCall) {
        dropBlip(g_callBlip);
        g_call = Ped{};
        ++g_callsDone;
        pay += kCalloutBonus;
    }
    util::notify("Booked at %s. Arrests: %d", st.name.c_str(), g_arrests);
    std::string why;
    if (!wallet::creditSupported(&why)) return util::notify("Booking recorded; police pay is unavailable: %s", why.c_str());
    jobs::post("Police pay", [pay] {
        const wallet::Result result = wallet::credit(game::me(), pay);
        if (result == wallet::Result::Ok) {
            g_earned += pay;
            util::notify("Paid $%lld for the arrest", (long long)pay);
        } else util::notify("Booking recorded, but pay was not issued: %s", wallet::text(result));
    });
}

void release() {
    if (!needSuspect()) return;
    const Ped p = g_sus;
    engine::ped::clearTasks(toHandle(p), false);
    PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(p, FALSE);
    PED::SET_PED_KEEP_TASK(p, FALSE);
    TASK::TASK_WANDER_STANDARD(p, 10.f, 10);
    forgetSuspect();
    if (p == g_call) {
        dropBlip(g_callBlip);
        g_call = Ped{};
    }
    util::notify("Released: they're free to go");
}

void dutyChanged() {
    player::State& s = player::state();
    if (g_duty) {
        g_prevIgnore = s.policeIgnore;
        s.policeIgnore = true;
        PLAYER::SET_POLICE_IGNORE_PLAYER(game::me(), TRUE);
        PLAYER::CLEAR_PLAYER_WANTED_LEVEL(game::me());
        g_nextCallout = util::now() + 60.0 * g_calloutMinutes;
        util::notify("On duty: the police are your colleagues. Police Stations has your locker");
    } else {
        s.policeIgnore = g_prevIgnore;
        PLAYER::SET_POLICE_IGNORE_PLAYER(game::me(), s.policeIgnore ? TRUE : FALSE);
        util::notify("Off duty. Arrests this shift: %d, callouts: %d", g_arrests, g_callsDone);
    }
}

// A callout: someone around you becomes a suspect, marked red on the map. Half flee, half fight.
void callout() {
    if (!g_duty) return util::notify("Go on duty before taking a callout");
    if (alive(g_call)) return util::notify("Finish the current callout first (red on the map)");
    const Vector3 at = myPos();
    std::vector<Ped> pool;
    for (const Ped& p : game::nearbyPeds(160.f, 64)) {
        if (!alive(p) || bodyguards::isBodyguard(p) || storyMission(p) || !PED::IS_PED_HUMAN(p)) continue;
        const float d = game::dist(game::coords(p), at);
        if (d >= 35.f && d <= 160.f) pool.push_back(p);
    }
    if (pool.empty()) return util::notify("Dispatch: quiet here. Drive somewhere busier and try again");
    const Ped p = pool[size_t(rand()) % pool.size()];
    g_call = p;
    hold(p);
    blipOn(p, g_callBlip, "blip_style_heat_vehicle");
    const int metres = int(game::dist(game::coords(p), at));
    if (rand() % 2 == 0) {
        TASK::TASK_FLEE_PED(p, game::me(), 0, 0);
        util::notify("Dispatch: suspect fleeing %d m from you (red on the map). Catch them and stop them", metres);
    } else {
        jobs::post("Callout", [p] {
            if (!alive(p)) return;
            weapons::giveTo(p, 0xC911BFE8u);
            TASK::TASK_COMBAT_PED(p, game::me(), 0, 0, 0, 0);
        });
        util::notify("Dispatch: armed suspect %d m from you (red on the map). Careful", metres);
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
            return game::dist(a.pos, at) < game::dist(b.pos, at);
        });
        if (all.empty()) { m.action("No police station in locations.txt", "", {}).na(); return; }
        for (const locations::Place& p : all) {
            const std::string name = p.name;
            const Vector3 pos = p.pos;
            m.action(util::fmt("%s  (%.1f km)", name.c_str(), game::dist(pos, at) / 1000.f),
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
                         jobs::post("Police uniform", [model] { wardrobe::becomeInLook(util::modelKey(model), 0); });
                     }).exp();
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
    const int id = ui::create("Station Locker", "police_locker");
    ui::get(id)
        .link("Uniform", uniforms, "Police uniforms: you become an officer.")
        .action("Service Weapons", "Baton, Compact Pistol, Combat Shotgun and Carbine Rifle.", [] {
            if (!atStation(true)) return;
            jobs::post("Service weapons", [] {
                int given = 0;
                for (const Weapon& w : kServiceWeapons) given += weapons::giveTo(game::me(), w.hash) ? 1 : 0;
                util::notify("Service weapons: %d of 4", given);
            });
        })
        .link("Service Vehicles", cars, "Police cars in their police livery.")
        .toggle("Locker Anywhere", &g_lockerAnywhere, "Off: the locker only works within 60 m of a police station, as in LSPDFR. "
                                                    "On: anywhere.");
    return id;
}
}  // namespace

int buildMenu() {
    const int stations = buildStations();
    const int locker = buildLocker();
    const int id = ui::create("Police Mode", "police");
    ui::get(id)
        .toggle("On Duty", &g_duty, "You're a police officer: the police ignore you and your wanted level stays at 0. Off "
                                    "puts Police Ignore You back as it was.", [] { dutyChanged(); }).noSave()
        .link("Police Stations", stations, "Every police and sheriff station, nearest first: teleport there.")
        .link("Station Locker", locker, "At a station: uniform, service weapons, service vehicles.")
        .action("Stop the Person", "Aim at someone (or face them): hands up. A driver steps out of the vehicle first.",
                [] { stopPerson(); }).exp()
        .action("Search", "What they really carry (their weapons).", [] { search(); }).exp()
        .action("Cuff", "They stay put with their hands up (GTA VI has no handcuff animation for plugins).", [] { cuff(); }).exp()
        .action("Escort", "They walk behind you.", [] { escort(); }).exp()
        .action("Put in My Vehicle", "Into a back seat of your vehicle, or of the nearest one.", [] { putInCar(); }).exp()
        .action("Book Them", "At a police station (within 60 m): the suspect is removed from the scene. The game's cash system "
                             "pays $500 (+ $1,000 for a callout suspect) when available.", [] { book(); }).exp()
        .action("Release", "Let them go.", [] { release(); }).exp()
        .action("Take a Callout", "Dispatch picks someone 35 to 160 m away: a fleeing or an armed suspect, red on the map.",
                [] { callout(); }).exp()
        .toggle("Automatic Callouts", &g_callouts, "While on duty, a callout comes by itself every few minutes.")
        .info("Shift", "Arrests and callouts since the game started, and what the force paid you.", [] {
            return util::fmt("%d arrests, %d callouts, $%lld", g_arrests, g_callsDone, (long long)g_earned);
        });
    return id;
}

void tick(double now) {
    if (now < g_nextTick) return;
    g_nextTick = now + 0.5;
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
        } else if (g_step == 1 && distTo(g_sus) > 120.f) {
            util::notify("They got away");
            forgetSuspect();
        }
    }
    if (game::exists(g_call) || g_callBlip) {
        if (!alive(g_call)) {
            if (game::exists(g_call)) {
                ++g_callsDone;
                util::notify("Callout over: suspect down");
            }
            dropBlip(g_callBlip);
            g_call = Ped{};
        } else if (distTo(g_call) > 400.f) {
            util::notify("Callout over: the suspect got away");
            dropBlip(g_callBlip);
            g_call = Ped{};
        }
    }
    if (g_duty && g_callouts && !game::exists(g_call) && now >= g_nextCallout) {
        g_nextCallout = now + 60.0 * g_calloutMinutes;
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
    g_callouts = false;
    g_lockerAnywhere = false;
    if (game::exists(g_sus)) {
        engine::ped::clearTasks(toHandle(g_sus), false);
        PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(g_sus, FALSE);
        PED::SET_PED_KEEP_TASK(g_sus, FALSE);
    }
    if (game::exists(g_call) && !(g_call == g_sus)) {
        engine::ped::clearTasks(toHandle(g_call), false);
        PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(g_call, FALSE);
        PED::SET_PED_KEEP_TASK(g_call, FALSE);
        TASK::TASK_WANDER_STANDARD(g_call, 10.f, 10);
    }
    dropBlip(g_susBlip);
    dropBlip(g_callBlip);
    g_sus = Ped{};
    g_call = Ped{};
    g_step = 0;
}
}  // namespace police
