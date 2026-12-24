// Zenix - Fun (1.34.0): silly things to do to the city, a "chaos roulette" that picks them for you, and human bowling.
// Original to Zenix. Built only on what other pages already use: nearby peds and vehicles, tasks, scenarios
// (animations.cpp), SET_ENTITY_VELOCITY (aster.cpp), gravity and time scale (world.cpp).
// Everything is undone when it stops: tasks cleared, peds unfrozen, gravity and speed back to World's own values.
// UI fiber (fun::tick, fun::draw); the pins are made on the worker fiber.
#include "kerosene.h"

#include <algorithm>
#include <cmath>
#include <cstdlib>

namespace fun {
namespace {
double g_now = 0;
float rnd() { return float(rand()) / float(RAND_MAX); }

// Ordinary people of the street: never you, a guard, someone the story or another Zenix page is using.
bool fair(const Ped& p) {
    return game::exists(p) && !(p == game::me()) && !(p == game::basePed()) && !PED::IS_PED_A_PLAYER(p) && engine::ped::isHuman(toHandle(p)) &&
           !PED::IS_PED_DEAD_OR_DYING(p, TRUE) && !bodyguards::isBodyguard(p) && !game::spawnedByKerosene(p) &&
           ENTITY::GET_ENTITY_POPULATION_TYPE(p) != 7;
}
bool fairCar(const Vehicle& v) {
    return game::exists(v) && !(v == game::vehicle()) && !yacht::isTile(v) && !game::spawnedByKerosene(v) &&
           ENTITY::GET_ENTITY_POPULATION_TYPE(v) != 7;
}

// ---- the crowd ------------------------------------------------------------------------------------------------------
enum Mood { kCalm, kParade, kDance, kHands, kRun, kStatues, kMoodCount };
const char* const kMoodNames[] = {"Normal", "Follow Me", "Dance", "Hands Up", "Run Away", "Red Light, Green Light"};
struct Soul { Ped p; double told; bool still; };
std::vector<Soul> g_crowd;
int g_mood = kCalm, g_active = kCalm;  // what you chose, and what is on now (the roulette may override it)
int g_crowdMax = 12;
double g_nextCrowd = 0;

void free(Soul& s) {
    if (!game::exists(s.p)) return;
    if (s.still) ENTITY::FREEZE_ENTITY_POSITION(s.p, FALSE);
    s.still = false;
    engine::ped::clearTasks(toHandle(s.p), false);
    PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(s.p, FALSE);
    PED::SET_PED_KEEP_TASK(s.p, FALSE);
}
void freeAll() {
    for (Soul& s : g_crowd) free(s);
    g_crowd.clear();
}
void order(Soul& s, size_t place) {
    const Ped me = game::me();
    s.told = g_now;
    switch (g_active) {
    case kParade:  // one behind the other
        engine::ped::follow(toHandle(s.p), toHandle(me), engine::Vec3{0.f, -1.6f - 1.3f * float(place), 0.f}, 2.f);
        break;
    case kDance: {
        static const unsigned kDances[] = {0x24B4D1A8u, 0x2D4B22B4u, 0xA9227024u, 0x4C47DFD6u};  // animations_data.inc: men and women
        anims::playOn(s.p, kDances[rand() % 4]);
        break;
    }
    case kHands: TASK::TASK_HANDS_UP(s.p, 30000, me, -1, 0); break;
    case kRun: TASK::TASK_FLEE_PED(s.p, me, 0, 0); break;
    case kStatues: engine::ped::follow(toHandle(s.p), toHandle(me), engine::Vec3{(place % 2 ? 1.f : -1.f) * (0.8f + 0.25f * float(place)), -1.f, 0.f}, 2.f); break;
    default: break;
    }
}
void crowdTick() {
    if (g_active == kCalm) return;
    if (g_now >= g_nextCrowd) {
        g_nextCrowd = g_now + 0.6;
        const Vector3 at = game::coords(game::me());
        for (size_t i = 0; i < g_crowd.size();) {
            Soul& s = g_crowd[i];
            const bool here = game::exists(s.p) && !PED::IS_PED_DEAD_OR_DYING(s.p, TRUE);
            if (here && game::dist(game::coords(s.p), at) < 70.f) { ++i; continue; }
            free(s);
            g_crowd.erase(g_crowd.begin() + long(i));
        }
        for (const Ped& p : game::nearbyPeds(35.f, 30)) {
            if (int(g_crowd.size()) >= g_crowdMax) break;
            if (!fair(p) || engine::ped::inAnyVehicle(toHandle(p))) continue;
            if (std::any_of(g_crowd.begin(), g_crowd.end(), [&](const Soul& s) { return s.p == p; })) continue;
            PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(p, TRUE);
            PED::SET_PED_KEEP_TASK(p, TRUE);
            g_crowd.push_back({p, 0, false});
            order(g_crowd.back(), g_crowd.size() - 1);
        }
        const double again = g_active == kHands ? 25.0 : g_active == kRun ? 12.0 : 1e9;
        for (size_t i = 0; i < g_crowd.size(); ++i) if (g_now - g_crowd[i].told > again) order(g_crowd[i], i);
    }
    if (g_active != kStatues) return;
    for (size_t i = 0; i < g_crowd.size(); ++i) {  // seen: a statue. Look away and they come
        Soul& s = g_crowd[i];
        if (!game::exists(s.p)) continue;
        float x = 0, y = 0;
        Vector3 at = game::coords(s.p);
        const bool seen = game::worldToScreen(at, &x, &y) && x > -0.03f && x < 1.03f && y > -0.1f && y < 1.1f;
        if (seen == s.still) continue;
        s.still = seen;
        ENTITY::FREEZE_ENTITY_POSITION(s.p, seen ? TRUE : FALSE);
        if (!seen) order(s, i);
    }
}
void setMood(int m) {
    if (m == g_active) return;
    freeAll();
    g_active = m;
    g_nextCrowd = 0;
}

// ---- the traffic ----------------------------------------------------------------------------------------------------
enum Traffic { kRoad, kHop, kFloat, kField, kQuake };
const char* const kTrafficNames[] = {"Normal", "Kangaroos", "Balloons", "Force Field", "Earthquake"};
int g_traffic = kRoad, g_cars = kRoad;
struct Kick { Vehicle v; Vector3 speed; double until; };
std::vector<Kick> g_kicks;           // a speed is held a moment, or the game brakes it at once
std::vector<Vehicle> g_near;
double g_nextNear = 0, g_nextBeat = 0;

Vector3 rolling(const Vehicle& v, float keep, float up) {
    const Vector3 f = ENTITY::GET_ENTITY_FORWARD_VECTOR(v);
    const float s = ENTITY::GET_ENTITY_SPEED(v) * keep;
    return game::vec(f.x * s, f.y * s, up);
}
void kick(const Vehicle& v, Vector3 speed, double hold) {
    for (Kick& k : g_kicks) if (k.v == v) { k = {v, speed, g_now + hold}; return; }
    if (g_kicks.size() < 20) g_kicks.push_back({v, speed, g_now + hold});
}
void trafficTick() {
    for (size_t i = 0; i < g_kicks.size();) {
        if (g_now > g_kicks[i].until || !game::exists(g_kicks[i].v)) { g_kicks.erase(g_kicks.begin() + long(i)); continue; }
        ENTITY::SET_ENTITY_VELOCITY(g_kicks[i].v, g_kicks[i].speed);
        ++i;
    }
    if (g_cars == kRoad) return;
    if (g_now >= g_nextNear) {
        g_nextNear = g_now + 0.4;
        g_near.clear();
        for (const Vehicle& v : game::nearbyVehicles(g_cars == kField ? 25.f : 60.f, 16)) if (fairCar(v)) g_near.push_back(v);
    }
    const Vector3 me = game::coords(game::me());
    if (g_cars == kFloat) {
        for (const Vehicle& v : g_near) if (game::exists(v)) {
            const float h = ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND(v, TRUE);
            ENTITY::SET_ENTITY_VELOCITY(v, rolling(v, 0.6f, h < 6.f ? 1.8f : 0.35f * float(std::sin(g_now * 2.0))));
        }
        return;
    }
    if (g_cars == kField) {
        for (const Vehicle& v : g_near) if (game::exists(v)) {
            const Vector3 at = game::coords(v);
            const float dx = at.x - me.x, dy = at.y - me.y, d = std::max(0.5f, std::hypot(dx, dy));
            if (d < 11.f) kick(v, game::vec(dx / d * 13.f, dy / d * 13.f, 3.f), 0.2);
        }
        return;
    }
    if (g_now < g_nextBeat) return;
    g_nextBeat = g_now + (g_cars == kQuake ? 0.45 : 1.4);
    for (const Vehicle& v : g_near)
        if (game::exists(v) && !ENTITY::IS_ENTITY_IN_AIR(v)) kick(v, rolling(v, 1.f, g_cars == kQuake ? 0.8f + 1.2f * rnd() : 4.f + 2.5f * rnd()), 0.08);
    if (g_cars == kQuake) CAM::SHAKE_GAMEPLAY_CAM(0, 0.5f);
}
void setCars(int t) {
    if (t == g_cars) return;
    g_cars = t;
    g_kicks.clear();
    g_near.clear();
    g_nextNear = g_nextBeat = 0;
}
void shockwave() {
    int n = 0;
    const Vector3 me = game::coords(game::me());
    for (const Vehicle& v : game::nearbyVehicles(28.f, 16)) {
        if (!fairCar(v)) continue;
        const Vector3 at = game::coords(v);
        const float dx = at.x - me.x, dy = at.y - me.y, d = std::max(0.5f, std::hypot(dx, dy));
        kick(v, game::vec(dx / d * 16.f, dy / d * 16.f, 7.f), 0.25);
        ++n;
    }
    CAM::SHAKE_GAMEPLAY_CAM(0, 1.f);
    n ? util::notify("Shockwave: %d vehicles sent flying", n) : util::notify("No vehicle around to send flying (28 m)");
}

// ---- one-punch --------------------------------------------------------------------------------------------------------
bool g_punch = false;
double g_nextPunch = 0;
struct Fly { Ped p; Vector3 speed; double until; };
std::vector<Fly> g_flying;
void punchTick() {
    for (size_t i = 0; i < g_flying.size();) {
        if (g_now > g_flying[i].until || !game::exists(g_flying[i].p)) { g_flying.erase(g_flying.begin() + long(i)); continue; }
        ENTITY::SET_ENTITY_VELOCITY(g_flying[i].p, g_flying[i].speed);
        ++i;
    }
    if (!g_punch || g_now < g_nextPunch) return;
    g_nextPunch = g_now + 0.05;
    const Ped me = game::me();
    if (!PED::IS_PED_IN_MELEE_COMBAT(me)) return;
    for (const Ped& p : game::nearbyPeds(3.5f, 6)) {
        if (!fair(p) || !engine::entity::damagedBy(toHandle(p), toHandle(me))) continue;
        engine::entity::clearDamage(toHandle(p));
        const Vector3 f = ENTITY::GET_ENTITY_FORWARD_VECTOR(me);
        PED::SET_PED_CAN_RAGDOLL(p, TRUE);
        PED::APPLY_DAMAGE_TO_PED(p, 1000, 0, me, FALSE, util::joaat("weapon_unarmed"));  // knocked out, so the body flies
        if (g_flying.size() < 8) g_flying.push_back({p, game::vec(f.x * 22.f, f.y * 22.f, 11.f), g_now + 0.35});
        CAM::SHAKE_GAMEPLAY_CAM(0, 0.6f);
    }
}

// ---- chaos roulette ---------------------------------------------------------------------------------------------------
struct Event { const char* name; int seconds; int mood, cars, gravity; float speed; };  // -1: left as it is
const Event kEvents[] = {
    {"Everyone follows you", 25, kParade, -1, -1, 0}, {"The whole street dances", 25, kDance, -1, -1, 0},
    {"Hands up, everybody!", 15, kHands, -1, -1, 0}, {"They're all afraid of you", 15, kRun, -1, -1, 0},
    {"Red light, green light: don't look away", 30, kStatues, -1, -1, 0}, {"Kangaroo traffic", 20, -1, kHop, -1, 0},
    {"Balloon cars", 18, -1, kFloat, -1, 0}, {"You have a force field", 20, -1, kField, -1, 0},
    {"Earthquake!", 12, -1, kQuake, -1, 0}, {"Moon gravity", 20, -1, -1, 2, 0},
    {"Slow motion", 12, -1, -1, -1, 0.45f}, {"Everything speeds up", 15, -1, -1, -1, 1.4f},
    {"Dance floor on the moon", 20, kDance, kFloat, 1, 0},
};
constexpr int kEventCount = int(sizeof kEvents / sizeof kEvents[0]);
bool g_chaos = false;
int g_every = 30, g_event = -1, g_last = -1, g_seen = 0;
double g_eventEnd = 0, g_nextEvent = 0;

void stopEvent() {
    if (g_event < 0) return;
    const Event& e = kEvents[g_event];
    g_event = -1;
    if (e.gravity >= 0) MISC::SET_GRAVITY_LEVEL(world::gravity());
    if (e.speed > 0) MISC::SET_TIME_SCALE(world::speed());
    setMood(g_mood);
    setCars(g_traffic);
}
void startEvent(int i) {
    stopEvent();
    g_event = g_last = i;
    ++g_seen;
    const Event& e = kEvents[i];
    g_eventEnd = g_now + e.seconds;
    if (e.mood >= 0) setMood(e.mood);
    if (e.cars >= 0) setCars(e.cars);
    if (e.gravity >= 0) MISC::SET_GRAVITY_LEVEL(e.gravity);
    util::log("fun: %s, %d s", e.name, e.seconds);
}
void spin() {
    int i = rand() % kEventCount;
    if (i == g_last) i = (i + 1) % kEventCount;
    startEvent(i);
    g_nextEvent = g_eventEnd + g_every;
}

// ---- human bowling ------------------------------------------------------------------------------------------------------
struct Pin { Ped p; Vector3 at; bool down; };
std::vector<Pin> g_pins;
bool g_setting = false, g_scored = false;
double g_laneAt = 0, g_firstHit = 0, g_clearAt = 0, g_nextPin = 0;
int g_down = 0, g_best = 0;
std::wstring iniPath() { return util::dataDir() + L"fun.ini"; }
void clearPins() {
    for (Pin& p : g_pins) if (game::exists(p.p)) { Entity e = p.p; game::deleteEntity(e); }
    g_pins.clear();
    g_scored = false;
    g_down = 0;
}
void setPins() {  // worker fiber
    clearPins();
    const uint64_t key = util::modelKey("a_f_x_aa_genpop_casual_mixed_mid_00");
    if (!key || !game::loadModel(key, 8000)) {
        game::releaseModel(key);
        g_setting = false;
        return util::notify("The pins couldn't be made: try again in a moment");
    }
    const Ped me = game::me();
    std::vector<Pin> made;
    for (int row = 0; row < 4; ++row)
        for (int k = 0; k <= row; ++k) {
            Vector3 at = game::offset(me, (float(k) - float(row) * 0.5f) * 1.25f, 24.f + 1.1f * float(row), 0.f);
            float z = 0.f;
            if (game::groundZ(at, &z) && std::fabs(z - at.z) < 6.f) at.z = z + 0.1f;
            Ped p;
            if (!game::createPed(key, at, 0.f, &p) || !game::exists(p)) continue;
            PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(p, TRUE);
            PED::SET_PED_CAN_RAGDOLL(p, TRUE);
            engine::ped::standStill(toHandle(p));
            made.push_back({p, at, false});
        }
    game::releaseModel(key);
    WAIT(400);
    for (Pin& p : made) if (game::exists(p.p)) p.at = game::coords(p.p);  // where they really stand
    g_pins = made;
    g_firstHit = g_clearAt = 0;
    g_laneAt = util::now();
    g_setting = false;
    made.empty() ? util::notify("The pins couldn't be made here: find a flat street")
                 : util::notify("%d pins, 24 m ahead: roll over them with anything!", int(made.size()));
}
void bowl() {
    if (g_setting) return;
    g_setting = true;
    if (!jobs::post("Bowling pins", [] { setPins(); })) g_setting = false;
}
void pinsTick() {
    if (g_setting || g_pins.empty() || g_now < g_nextPin) return;
    g_nextPin = g_now + 0.15;
    if (g_clearAt > 0) { if (g_now > g_clearAt) clearPins(); return; }
    int down = 0;
    for (Pin& p : g_pins) {
        if (!p.down) p.down = !game::exists(p.p) || PED::IS_PED_DEAD_OR_DYING(p.p, TRUE) || PED::IS_PED_RAGDOLL(p.p) || game::dist(game::coords(p.p), p.at) > 1.3f;
        down += p.down;
    }
    g_down = down;
    if (down && g_firstHit <= 0) g_firstHit = g_now;
    const bool over = down == int(g_pins.size()) || (g_firstHit > 0 && g_now - g_firstHit > 5.0) || g_now - g_laneAt > 120.0;
    if (!over) return;
    g_clearAt = g_now + 6.0;
    g_scored = true;
    if (down > g_best) {
        g_best = down;
        util::Ini ini;
        ini.seti("bowling_best", g_best);
        ini.saveSoon(iniPath(), "# Zenix Fun (written by the menu)\n");
    }
    if (down == int(g_pins.size())) util::notify("STRIKE! All %d pins down", down);
    else util::notify("%d of %d pins down (best: %d)", down, int(g_pins.size()), g_best);
}
}  // namespace

void reset() {
    g_chaos = g_punch = false;
    stopEvent();
    g_mood = kCalm;
    g_traffic = kRoad;
    setMood(kCalm);
    setCars(kRoad);
    clearPins();
    g_flying.clear();
}

int buildMenu() {
    util::Ini ini;
    if (ini.load(iniPath())) g_best = std::clamp(ini.geti("bowling_best", 0), 0, 10);
    const int id = ui::create("Fun", "fun");
    ui::get(id)
        .toggle("Chaos Roulette", &g_chaos, "Every now and then something silly happens around you, chosen at random, with a countdown. Nobody is hurt by it on purpose, and everything goes back to normal after.",
                [] { g_chaos ? void(g_nextEvent = util::now() + 3.0) : stopEvent(); }).noSave()
        .integer("Calm Between Two", &g_every, 10, 180, 10, "%d s", "How long the street stays normal between two surprises.")
        .action("Surprise Me Now", "One spin of the roulette, right away.", [] { g_now = util::now(); spin(); })
        .list("The Crowd", &g_mood, {kMoodNames[0], kMoodNames[1], kMoodNames[2], kMoodNames[3], kMoodNames[4], kMoodNames[5]},
              "What the people around you do. Red Light, Green Light: they come for you when you look away, and turn to statues when you look at them.",
              [] { if (g_event < 0) setMood(g_mood); }).noSave()
        .integer("Crowd Size", &g_crowdMax, 4, 20, 2, "%d", "How many people at most take part. Fewer is lighter for the processor.")
        .list("Traffic Around You", &g_traffic, {kTrafficNames[0], kTrafficNames[1], kTrafficNames[2], kTrafficNames[3], kTrafficNames[4]},
              "What the vehicles around you do: they hop, float, are pushed away from you, or shake.", [] { if (g_event < 0) setCars(g_traffic); }).noSave()
        .action("Shockwave", "Sends every vehicle within 28 m flying away from you.", [] { g_now = util::now(); shockwave(); })
        .toggle("One Punch", &g_punch, "Whoever you hit with your fists flies across the street. It knocks them out for good: the police may not laugh.").noSave()
        .action("Human Bowling", "Ten people line up like pins, 24 m in front of you. Drive, run, or throw something: the score is counted.", [] { bowl(); })
        .val([] { return g_best ? util::fmt(i18n::tr("best: %d").c_str(), g_best) : std::string(); })
        .action("Back to Normal", "Stops everything on this page.", [] { reset(); util::notify("Everything is back to normal"); });
    ui::get(id).newIn = "1.34.0";
    return id;
}

void tick(double now) {
    g_now = now;
    const bool on = g_chaos || g_event >= 0 || g_active != kCalm || g_cars != kRoad || g_punch || !g_kicks.empty() || !g_flying.empty() || !g_pins.empty();
    if (!on) return;
    const Ped me = game::me();
    if (!game::exists(me) || PED::IS_PED_DEAD_OR_DYING(me, TRUE) || CAM::IS_SCREEN_FADED_OUT()) {
        if (g_event >= 0) stopEvent();
        g_nextEvent = now + 10.0;
        return;
    }
    if (g_event >= 0) {
        if (now >= g_eventEnd) stopEvent();
        else if (kEvents[g_event].speed > 0) MISC::SET_TIME_SCALE(kEvents[g_event].speed);
    } else if (g_chaos && now >= g_nextEvent) spin();
    crowdTick();
    trafficTick();
    punchTick();
    pinsTick();
}

void draw() {
    if (ui::hidden()) return;
    const float a = ui::winAspect();
    if (g_event >= 0) {
        const float left = std::clamp(float((g_eventEnd - util::now()) / kEvents[g_event].seconds), 0.f, 1.f), w = 0.52f / a, x = 0.5f - w * 0.5f, y = 0.076f;
        ui::rect(x, y, w, 0.046f, 0x0A0713C8);
        ui::rect(x, y + 0.046f - ui::PY(3), w * left, ui::PY(3), 0xFF5FA8FF);
        ui::text(i18n::tr(kEvents[g_event].name), 0.5f, y + 0.021f, 0.021f, 0xFFFFFFFF, 1);
    }
    if (!g_pins.empty() && !g_setting) {
        const float w = 0.22f / a, y = 0.128f;
        ui::rect(0.5f - w * 0.5f, y, w, 0.036f, 0x0A0713C8);
        ui::text(util::fmt(i18n::tr("Pins: %d / %d").c_str(), g_down, int(g_pins.size())), 0.5f, y + 0.018f, 0.018f, g_scored ? 0xFFC94DFF : 0xFFFFFFFF, 1);
    }
}
}  // namespace fun
