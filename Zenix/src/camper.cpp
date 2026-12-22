// Zenix - the inside of the lab van (1.32.0): a room you stand and walk in (tools\models\camper.py).
//
// The game gives a camper seats, not a room, and lets no plugin create objects. So, as the yacht does: a real vehicle of
// the game carries Zenix's own mesh through the bundled model loader, and a hidden flat vehicle under your feet is the
// floor. The room hangs in the open air above your van, where nothing stands in it; its walls are drawn from the inside
// only, so the camera behind you sees in. You are kept in the aisle, as walls made of a mesh stop nobody.
// Where the loader can't put the mesh on, you stand in the van itself, attached to its floor: the same work, no walking.
#include "kerosene.h"

#include <algorithm>
#include <cmath>

namespace camper {
namespace {
constexpr float kUp = 60.f, kFeet = 1.0f;                     // above the van; a ped's origin above its feet
constexpr float kAisle = 0.50f, kBack = -2.15f, kFront = 2.45f;  // where you can walk
const char* const kCarriers[] = {"marquis", "seaenchantress", "calder", "torlan", "rhode"};
const std::vector<std::wstring> kFiles = {L"zenix-camper-0.glb", L"zenix-camper-0.tex"};
enum class Phase { Out, Building, Room, Van };
Phase g_phase = Phase::Out;
Vehicle g_van, g_host, g_floor;
Vector3 g_origin{};      // the middle of the room's floor
float g_head = 0.f;
bool g_dressed = false;  // the mesh is on g_host
int g_carrier = 0, g_spot = -1, g_vanSpot = 0;
double g_floorAt = 0;
std::function<void(Spot)> g_use;

struct Place { Spot spot; float x, y, reach; const char* text; };
const Place kPlaces[] = {
    {Spot::Bench, -0.45f, 0.6f, 0.75f, "Mix the recipe"},   {Spot::Stove, -0.45f, 1.95f, 0.60f, "Cook"},
    {Spot::Table, 0.45f, 0.9f, 0.70f, "Pack the product"},  {Spot::Shelf, 0.45f, -0.4f, 0.50f, "Order supplies"},
    {Spot::Plants, 0.0f, -2.1f, 0.65f, "Take care of the plants"}, {Spot::Door, 0.45f, -1.35f, 0.50f, "Get out"},
};
Vector3 world(float x, float y, float z) { return game::offset(g_host, x, y, z); }

void dropModel() {
    if (g_dressed) meshhost::set({{"vehicle_glb", ""}, {"vehicle_model", ""}, {"vehicle_offset", ""}, {"vehicle_dims", ""}});
    g_dressed = false;
}
void removeRoom() {  // worker fiber
    if (g_dressed) {
        meshhost::set({{"vehicle_glb", "\"off\""}});  // the loader gives the carrier its own model back before it goes
        WAIT(2000);
    }
    dropModel();
    if (game::exists(g_floor)) game::deleteEntity(g_floor);
    if (game::exists(g_host)) game::deleteEntity(g_host);
    g_floor = g_host = Vehicle{};
}

// One carrier, held still in the air, and the loader's answer.
bool dress(const char* model) {
    const uint64_t key = util::modelKey(model);
    if (!game::modelIsVehicle(key) || !game::loadModel(key, 6000)) return false;
    const bool made = game::createVehicle(key, g_origin, g_head, &g_host);
    game::releaseModel(key);
    if (!made) return false;
    ENTITY::SET_ENTITY_AS_MISSION_ENTITY(g_host, TRUE, TRUE);
    ENTITY::FREEZE_ENTITY_POSITION(g_host, TRUE);
    ENTITY::SET_ENTITY_INVINCIBLE(g_host, TRUE);
    ENTITY::SET_ENTITY_COLLISION(g_host, FALSE, FALSE, FALSE);
    ENTITY::SET_ENTITY_COORDS_NO_OFFSET(g_host, g_origin, FALSE, FALSE, TRUE, 0.f);
    ENTITY::SET_ENTITY_HEADING(g_host, g_head);
    VEHICLE::SET_VEHICLE_DOORS_LOCKED(g_host, 2);
    alignas(16) float mn[8] = {}, mx[8] = {};
    vh::invoke<void>(0x2FAB58182347222Aull, key, reinterpret_cast<Any>(mn), reinterpret_cast<Any>(mx));
    const size_t before = meshhost::statusCount();
    g_dressed = true;
    meshhost::set({{"vehicle_model", util::fmt("\"%s\"", model)},
                   {"vehicle_offset", "\"0,0,0\""},
                   {"vehicle_dims", util::fmt("\"%.5f,%.5f,%.5f,%.5f,%.5f,%.5f\"", mn[0], mn[1], mn[2], mx[0], mx[1], mx[2])},
                   {"vehicle_glb", "\"zenix-camper-0.glb\""}});
    for (int i = 0; i < 40; ++i) {
        WAIT(400);
        if (meshhost::statusCount() != before) break;
    }
    const std::string s = meshhost::statusCount() != before ? meshhost::status() : "no answer in 16 s";
    util::log("camper: on %s: %s", model, s.c_str());
    return s.rfind("INSTALLED", 0) == 0;
}

bool makeRoom() {  // worker fiber
    if (!meshhost::ready(kFiles)) return false;
    if (yacht::out()) { util::log("camper: the yacht is out: the loader holds one mesh at a time"); return false; }
    const Vector3 at = game::coords(g_van);
    g_origin = game::vec(at.x, at.y, at.z + kUp);
    g_head = game::heading(g_van);
    bool ok = false;
    for (int i = 0; i < 2 && !ok; ++i) {  // two carriers at most: you're waiting outside
        const char* model = kCarriers[(g_carrier + i) % int(std::size(kCarriers))];
        ok = dress(model);
        if (ok) g_carrier = (g_carrier + i) % int(std::size(kCarriers));
        else removeRoom();
    }
    if (!ok) { g_carrier = (g_carrier + 2) % int(std::size(kCarriers)); return false; }
    if (!yacht::floorTile(game::vec(g_origin.x, g_origin.y, g_origin.z + 12.f), g_head, &g_floor)) { removeRoom(); return false; }
    return true;
}

void placeFloor(float x, float y) { yacht::putTile(g_floor, g_host, x, y, 0.f); }

void standInRoom() {
    placeFloor(0.f, -1.2f);
    const Ped me = game::me();
    ENTITY::SET_ENTITY_COORDS_NO_OFFSET(me, world(0.2f, -1.3f, kFeet + 0.03f), FALSE, FALSE, TRUE, 0.f);
    ENTITY::SET_ENTITY_HEADING(me, g_head);
    g_phase = Phase::Room;
    util::notify("In your lab. Walk to a station, then press E (Right on the d-pad)");
}
void standInVan() {
    const Ped me = game::me();
    ENTITY::ATTACH_ENTITY_TO_ENTITY(me, g_van, 0, game::vec(0.f, -0.9f, 0.55f), game::vec(0, 0, 0), FALSE, FALSE, FALSE, FALSE, 2);
    g_vanSpot = 0;
    g_phase = Phase::Van;
    util::notify("In the back of your van. Left and Right on the d-pad choose a station, E (Down) uses it");
}
void leaveNow() {
    const Ped me = game::me();
    if (g_phase == Phase::Van) ENTITY::DETACH_ENTITY(me, TRUE, TRUE);
    TASK::CLEAR_PED_TASKS(me, FALSE, FALSE);
    const Phase was = g_phase;
    g_phase = Phase::Out;
    g_spot = -1;
    Vector3 to = game::exists(g_van) ? game::offset(g_van, 2.2f, -1.2f, 0.4f) : game::vec(g_origin.x, g_origin.y, g_origin.z - kUp + 1.f);
    if (was == Phase::Room || was == Phase::Van) game::teleport(me, to);
}
int spotCount() { return int(std::size(kPlaces)); }
}  // namespace

bool inside() { return g_phase == Phase::Room || g_phase == Phase::Van; }
bool building() { return g_phase == Phase::Building; }
Spot at() { return g_spot >= 0 ? kPlaces[g_spot].spot : Spot::None; }

void enter(const Vehicle& van, std::function<void(Spot)> use) {
    if (g_phase != Phase::Out) return;
    g_use = std::move(use);
    const bool again = game::exists(g_host) && game::exists(g_floor) && g_dressed && van == g_van;
    g_van = van;
    if (again) {  // the room is still there: over the van, wherever you parked it
        const Vector3 p = game::coords(van);
        g_origin = game::vec(p.x, p.y, p.z + kUp);
        g_head = game::heading(van);
        ENTITY::SET_ENTITY_COORDS_NO_OFFSET(g_host, g_origin, FALSE, FALSE, TRUE, 0.f);
        ENTITY::SET_ENTITY_HEADING(g_host, g_head);
        return standInRoom();
    }
    g_phase = Phase::Building;
    util::notify("Opening your lab: a few seconds the first time");
    if (!jobs::post("Mobile lab", [] {
            const bool room = makeRoom();
            const Ped me = game::me();
            if (!game::exists(g_van) || !game::exists(me) || PED::IS_PED_DEAD_OR_DYING(me, TRUE) || game::dist(game::coords(me), game::coords(g_van)) > 25.f) {
                removeRoom();
                g_phase = Phase::Out;
                return util::notify("You walked away from the van");
            }
            room ? standInRoom() : standInVan();
        }))
        g_phase = Phase::Out;
}
void leave() { if (inside()) leaveNow(); }

void tick(double now) {
    static double s_look = 0;
    if (g_phase == Phase::Out) {  // nobody needs the room any more once the van is gone or far away
        if (now < s_look) return;
        s_look = now + 2.0;
        if (game::exists(g_host) && (!game::exists(g_van) || game::dist(game::coords(game::me()), game::coords(g_van)) > 250.f)) {
            g_van = Vehicle{};
            jobs::post("Mobile lab away", [] { if (g_phase == Phase::Out) removeRoom(); });
        }
        return;
    }
    if (g_phase == Phase::Building) return;
    const Ped me = game::me();
    if (!game::exists(me) || PED::IS_PED_DEAD_OR_DYING(me, TRUE)) {
        if (g_phase == Phase::Van && game::exists(me)) ENTITY::DETACH_ENTITY(me, TRUE, TRUE);
        g_phase = Phase::Out;
        return;
    }
    static bool s_right = false, s_left = false, s_down = false;
    const bool menu = ui::isOpen();
    const auto edge = [&](int button, bool& was) { const bool is = !menu && ui::padHeld(button); const bool went = is && !was; was = is; return went; };
    const bool right = edge(0x0008, s_right), left = edge(0x0004, s_left), down = edge(0x0002, s_down), key = !menu && ui::keyPressed('E');
    if (g_phase == Phase::Van) {
        if (!game::exists(g_van)) return leaveNow();
        if (right) g_vanSpot = (g_vanSpot + 1) % spotCount();
        if (left) g_vanSpot = (g_vanSpot + spotCount() - 1) % spotCount();
        g_spot = g_vanSpot;
        if ((key || down) && g_use) g_use(kPlaces[g_spot].spot);
        return;
    }
    if (!game::exists(g_host) || !game::exists(g_floor)) { util::log("camper: the game removed the room"); return leaveNow(); }
    Vector3 l = ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS(g_host, game::coords(me));
    if (std::fabs(l.x) > 6.f || std::fabs(l.y) > 8.f || std::fabs(l.z) > 8.f) {  // teleported away, or fell a long way
        if (l.z < -3.f && std::fabs(l.x) < 6.f && std::fabs(l.y) < 8.f) return standInRoom();
        g_phase = Phase::Out;
        g_spot = -1;
        return;
    }
    // ---- walls, and the floor under your feet ----
    const float cx = std::clamp(l.x, -kAisle, kAisle), cy = std::clamp(l.y, kBack, kFront);
    const bool out = std::fabs(cx - l.x) > 0.02f || std::fabs(cy - l.y) > 0.02f, fell = l.z < kFeet - 0.35f;
    if (now >= g_floorAt || fell) { g_floorAt = now + 0.1; placeFloor(cx, cy); }
    if (out || fell) ENTITY::SET_ENTITY_COORDS_NO_OFFSET(me, world(cx, cy, fell ? kFeet + 0.03f : l.z), FALSE, FALSE, TRUE, 0.f);
    // ---- light: the mesh has lamps, the game's own lights make them shine ----
    for (float y : {-1.4f, 0.4f, 1.9f}) GRAPHICS::DRAW_LIGHT_WITH_RANGE(world(0, y, 1.9f), 255, 214, 160, 3.6f, 3.0f);
    GRAPHICS::DRAW_LIGHT_WITH_RANGE(world(0, -2.4f, 1.0f), 200, 90, 255, 2.6f, 3.0f);
    g_spot = -1;
    float best = 9.f;
    for (int i = 0; i < spotCount(); ++i) {
        const float d = std::hypot(kPlaces[i].x - cx, kPlaces[i].y - cy);
        if (d < kPlaces[i].reach && d < best) { best = d; g_spot = i; }
    }
    if (g_spot >= 0 && (key || right) && g_use) g_use(kPlaces[g_spot].spot);
}

void draw(const std::string& status) {
    if (!inside() || ui::hidden() || ui::isOpen()) return;
    const float a = ui::winAspect();
    if (!status.empty()) {
        ui::rect(0.5f - 0.30f / a, 0.030f, 0.60f / a, 0.034f, 0x0A0713C8);
        ui::text(status, 0.5f, 0.048f, 0.017f, 0xFFFFFFFF, 1);
    }
    if (g_spot < 0) return;
    ui::rect(0.5f - 0.24f / a, 0.845f, 0.48f / a, 0.044f, 0x0A0713C8);
    ui::rect(0.5f - 0.24f / a, 0.845f, 0.48f / a, ui::PY(2), ui::accent());
    const std::string text = i18n::tr(kPlaces[g_spot].text);
    ui::text(g_phase == Phase::Van ? "<   " + text + "   >" : "E   " + text, 0.5f, 0.868f, 0.019f, 0xFFFFFFFF, 1);
}

void reset() {
    if (inside()) leaveNow();
    g_phase = Phase::Out;
    dropModel();
    if (game::exists(g_floor)) game::deleteEntity(g_floor);
    if (game::exists(g_host)) game::deleteEntity(g_host);
    g_floor = g_host = g_van = Vehicle{};
}
}  // namespace camper
