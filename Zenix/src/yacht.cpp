// Zenix - Yacht (Spawner > Yacht, 1.25.0): a 72 m yacht of Zenix's own (tools\models\yacht.py), five decks, a lounge you
// walk into, two helipads, a pool open to the sea, LED strips, and a helm.
//
// How it works:
//   - the picture: a real boat of the game carries it. The bundled model loader (VIper Model Replacement, Zenix's build:
//     tools\models\loader.patch) writes the yacht's mesh into that boat's model, so the game lights it, shades it and
//     draws it like any boat. The boat floats and drives with the game's own physics;
//   - the floor: a mesh has no collision. A hidden flat vehicle of the game, measured with downward probes first, is kept
//     under your feet at the height of the deck or the stairs you're on (floorAt), and two more under a helicopter over a
//     pad. The boat is frozen level while you're aboard, so a tile only moves when you near its edge;
//   - the pool: a well through the hull. The water in it is the game's sea, so swimming works;
//   - the LEDs: the game's own lights, drawn each frame while you're near.
// Walls and rails don't stop you: they are picture only.
#include "kerosene.h"

#include <algorithm>
#include <cmath>
#include <cstring>

// ============================================================================================
//  meshhost: the model loader's settings file (it reads it again when it changes)
// ============================================================================================
namespace meshhost {
namespace {
std::wstring engineDir() {
    std::wstring e = util::moduleDir();
    while (!e.empty() && (e.back() == L'\\' || e.back() == L'/')) e.pop_back();
    const size_t slash = e.find_last_of(L"\\/");
    return slash == std::wstring::npos ? std::wstring() : e.substr(0, slash);
}
// VODKA-VIper gives its mods <engine>\\viper as the game folder: the loader's settings are beside its DLL and its models in
// viper\\mods\\models. (1.25.0 wrote both under mods\\, where nothing reads them.)
std::wstring configPath() { return engineDir() + L"\\viper\\mods\\Zenix\\viper_model_replacement.toml"; }
std::wstring modelsDir() { return engineDir() + L"\\viper\\mods\\models\\"; }
}  // namespace

bool ready(const std::vector<std::wstring>& models) {
    const std::wstring engine = engineDir();
    bool ok = !engine.empty() && util::fileExists(util::moduleDir() + L"VODKA-VIper.dll") &&
              util::fileExists(engine + L"\\viper\\mods\\Zenix\\viper_model_replacement.dll");
    if (!ok) util::log("meshhost: the model loader isn't installed");
    for (const std::wstring& m : models) {
        // A model Zenix ships in its own folder goes to the loader's the first time, and again when it changed.
        const std::wstring own = util::dataDir() + L"models\\" + m, there = modelsDir() + m;
        const auto size = [](const std::wstring& p) {
            WIN32_FILE_ATTRIBUTE_DATA d{};
            return GetFileAttributesExW(p.c_str(), GetFileExInfoStandard, &d) ? (uint64_t(d.nFileSizeHigh) << 32 | d.nFileSizeLow) : 0;
        };
        if (ok && size(own) && size(own) != size(there)) {
            CreateDirectoryW(modelsDir().c_str(), nullptr);
            if (!CopyFileW(own.c_str(), there.c_str(), FALSE)) util::log("meshhost: %s couldn't be copied (%lu)", util::toUtf8(m).c_str(), GetLastError());
        }
        if (!util::fileExists(modelsDir() + m)) {
            util::log("meshhost: model missing: %s", util::toUtf8(m).c_str());
            ok = false;
        }
    }
    return ok;
}

std::vector<std::string> settings() { return util::readLines(configPath()); }

// Sets keys of the [mod] section; every other line stays as it is. An empty value removes the key.
bool set(const std::vector<std::pair<std::string, std::string>>& keys) {
    const std::vector<std::string> old = util::readLines(configPath());
    std::vector<std::string> lines;
    std::vector<bool> done(keys.size(), false);
    bool inMod = false, found = false;
    auto flush = [&] {
        for (size_t i = 0; i < keys.size(); ++i)
            if (!done[i]) {
                if (!keys[i].second.empty()) lines.push_back(keys[i].first + " = " + keys[i].second);
                done[i] = true;
            }
    };
    for (const std::string& line : old) {
        const std::string t = util::trim(line);
        if (t.size() >= 2 && t.front() == '[' && t.back() == ']') {
            if (inMod) flush();
            inMod = util::lower(t.substr(1, t.size() - 2)) == "mod";
            found = found || inMod;
        } else if (inMod) {
            const size_t eq = t.find('=');
            const std::string k = eq == std::string::npos || t[0] == '#' ? std::string() : util::lower(util::trim(t.substr(0, eq)));
            bool ours = false;
            for (size_t i = 0; i < keys.size(); ++i)
                if (!k.empty() && k == keys[i].first) {
                    if (!done[i] && !keys[i].second.empty()) lines.push_back(keys[i].first + " = " + keys[i].second);
                    done[i] = ours = true;
                }
            if (ours) continue;
        }
        lines.push_back(line);
    }
    if (!found) lines.push_back("[mod]");
    if (inMod || !found) flush();
    std::string text;
    for (const std::string& l : lines) text += l + "\r\n";
    return util::writeFile(configPath(), text);
}

// The loader's last "zenix-mesh:" line ("" when none).
std::string status() {
    std::string last;
    for (const std::string& l : util::readLines(engineDir() + L"\\viper\\mods\\Zenix\\viper-model-replacement.log")) {
        const size_t p = l.find("zenix-mesh: ");
        if (p != std::string::npos) last = l.substr(p + 12);
    }
    return last;
}
size_t statusCount() {
    size_t n = 0;
    for (const std::string& l : util::readLines(engineDir() + L"\\viper\\mods\\Zenix\\viper-model-replacement.log"))
        if (l.find("zenix-mesh: INSTALLED") != std::string::npos || l.find("zenix-mesh: FAILED") != std::string::npos) ++n;
    return n;
}
}  // namespace meshhost

namespace yacht {
namespace {
// ---- the model's plan: the same numbers as tools\models\yacht.py -------------------------------------------------------
struct Deck { float y0, y1, half, z; const char* name; };
constexpr Deck kDecks[] = {{-36.f, -20.f, 5.9f, 0.9f, "Beach club"}, {-24.f, 31.f, 6.1f, 3.4f, "Main deck"}, {-19.f, 9.f, 5.7f, 6.4f, "Upper deck"},
                           {-14.f, 5.f, 5.5f, 9.4f, "Bridge deck"}, {-4.5f, 1.5f, 4.2f, 12.2f, "Sun deck"}};
constexpr float kLanding[5] = {3.3f, 5.35f, -4.55f, -3.3f, 12.2f};  // x0, x1, y0, y1, z: the top of the sun deck's stairs
struct Ramp { float y0, y1, x, z0, z1; };
constexpr Ramp kRamps[] = {{-29.f, -24.f, 4.9f, 0.9f, 3.4f}, {-29.f, -24.f, -4.9f, 0.9f, 3.4f}, {-24.f, -19.f, 3.9f, 3.4f, 6.4f},
                           {-19.f, -14.f, -3.7f, 6.4f, 9.4f}, {-9.1f, -4.5f, 4.7f, 9.4f, 12.2f}};
constexpr float kPool[4] = {-2.6f, 2.6f, -34.f, -28.f};
struct Pad { float x, y, r, z; };
constexpr Pad kPads[] = {{0.f, 21.f, 5.2f, 3.4f}, {-1.f, -9.4f, 3.9f, 9.4f}};
constexpr float kFootAbove = 1.0f;  // a ped's origin above its feet

float hullHalf(float y) {
    if (y >= 37.f) return 0.f;
    const float t = std::max(0.f, (y - 4.f) / 33.f);
    return 6.35f * std::pow(1.f - std::pow(t, 2.3f), 0.9f) * (1.f - 0.06f * std::max(0.f, (-20.f - y) / 16.f)) - 0.15f;
}

// The walkable height at (x, y): the highest surface at or below `feet` + a step. False: open air, or the pool.
bool floorAt(float x, float y, float feet, float* out) {
    float best = -100.f;
    for (const Ramp& r : kRamps)
        if (std::fabs(x - r.x) <= 0.65f && y >= r.y0 && y <= r.y1) {
            const float z = r.z0 + (r.z1 - r.z0) * (y - r.y0) / (r.y1 - r.y0);
            if (z <= feet + 0.75f) best = std::max(best, z);
        }
    if (x > kLanding[0] && x < kLanding[1] && y > kLanding[2] && y < kLanding[3] && kLanding[4] <= feet + 0.75f) best = std::max(best, kLanding[4]);
    for (int i = 0; i < 5; ++i) {
        const Deck& d = kDecks[i];
        if (y < d.y0 || y > d.y1 || d.z > feet + 0.75f) continue;
        if (std::fabs(x) > (i < 2 ? std::min(d.half, hullHalf(y)) : d.half)) continue;
        if (i == 0 && x > kPool[0] && x < kPool[1] && y > kPool[2] && y < kPool[3]) continue;
        best = std::max(best, d.z);
    }
    *out = best;
    return best > -99.f;
}

// ---- state ---------------------------------------------------------------------------------------------------------------
enum class Phase { None, Launching, Dressing, Ready, Leaving };
Phase g_phase = Phase::None;
Vehicle g_boat;
float g_boatZ = 0.f;      // the boat's origin above the water when it floats (so the mesh sits at -g_boatZ)
double g_phaseAt = 0;
size_t g_statusBefore = 0;
bool g_anchored = true;
Vector3 g_pos{};          // where it's held while anchored
float g_head = 0.f;
bool g_wasDriving = false;
int g_carrier = 0;
struct Carrier { const char* model; const char* title; };
constexpr Carrier kCarriers[] = {{"marquis", "Marquis"}, {"seaenchantress", "Sea Enchantress"}, {"calder", "Calder"}, {"torlan", "Torlan"}, {"rhode", "Rhode"}};
int g_tries = 0;

struct Tile {
    Vehicle v;
    float x = 0, y = 0, z = 0;  // where its flat part's middle is, in the yacht's space
    bool placed = false;
};
Tile g_foot, g_pad[2];
struct Flat { bool known = false; float cx = 0, cy = 0, hx = 0, hy = 0, top = 0; std::string model; } g_flat;
int g_padUsed = -1;
double g_padUntil = 0;

bool g_leds = true, g_cabin = true, g_farCam = true;
int g_colour = 0;
struct Rgb { int r, g, b; };
constexpr Rgb kColours[] = {{30, 130, 255}, {255, 255, 255}, {170, 60, 255}, {255, 40, 40}, {40, 255, 110}, {255, 150, 40}};
int g_cam = -1;

Vector3 world(float x, float y, float z) { return game::offset(g_boat, x, y, z - g_boatZ); }
Vector3 local(Vector3 w) {
    Vector3 l = ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS(g_boat, w);
    l.z += g_boatZ;
    return l;
}
bool waterAt(Vector3 at, float* z) {
    alignas(16) float h[4] = {};
    at.z = 100.f;
    if (!WATER::GET_WATER_HEIGHT_NO_WAVES(at, reinterpret_cast<Any>(h)) || !std::isfinite(h[0])) return false;
    *z = h[0];
    return true;
}
bool deepWater(Vector3 at, float* z) {
    float ground = 0;
    if (!waterAt(at, z)) return false;
    return !game::groundZ(at, &ground) || ground < *z - 3.f;
}
void hold(const Vehicle& v, Vector3 at, float heading) {
    ENTITY::SET_ENTITY_COORDS_NO_OFFSET(v, at, FALSE, FALSE, TRUE, 0.f);
    ENTITY::SET_ENTITY_HEADING(v, heading);
}

// ---- the camera at the helm --------------------------------------------------------------------------------------------------
void dropCam() {
    if (g_cam < 0) return;
    CAM::RENDER_SCRIPT_CAMS(FALSE, FALSE, 0, TRUE, FALSE, 0);
    CAM::SET_CAM_ACTIVE(g_cam, FALSE);
    CAM::DESTROY_CAM(g_cam, FALSE);
    g_cam = -1;
}
void helmCam() {
    if (!g_farCam || freecam::active()) return dropCam();
    const Vector3 rot = CAM::GET_GAMEPLAY_CAM_ROT(2);  // your own look, from further away
    if (g_cam < 0) {
        util::Ini ini;
        ini.load(util::dataDir() + L"settings.ini");
        uint32_t h = uint32_t(strtoul(ini.get("freecam_cam_hash", "0").c_str(), nullptr, 0));
        g_cam = CAM::CREATE_CAMERA(h ? h : util::joaat("DEFAULT_SCRIPTED_CAMERA"), FALSE);
        if (g_cam < 0) { g_farCam = false; util::log("yacht: no script camera: the game's own view stays"); return; }
        CAM::SET_CAM_FOV(g_cam, 55.f);
        CAM::SET_CAM_ACTIVE(g_cam, TRUE);
        CAM::RENDER_SCRIPT_CAMS(TRUE, FALSE, 0, TRUE, FALSE, 0);
    }
    const Vector3 d = game::rotToDir(rot), t = world(0, -2, 9);
    Vector3 at = game::vec(t.x - d.x * 62.f, t.y - d.y * 62.f, t.z - d.z * 62.f);
    float w = 0;
    if (waterAt(at, &w)) at.z = std::max(at.z, w + 3.f);
    CAM::SET_CAM_COORD(g_cam, at, FALSE);
    CAM::SET_CAM_ROT(g_cam, rot, 2, FALSE);
}

// ---- tiles ----------------------------------------------------------------------------------------------------------------------
void park(Tile& t) {  // out of the way, under the sea bed's reach of anyone
    if (!t.placed || !game::exists(t.v)) { t.placed = false; return; }
    ENTITY::SET_ENTITY_COLLISION(t.v, FALSE, FALSE, FALSE);
    const Vector3 p = world(0, 0, -60);
    ENTITY::SET_ENTITY_COORDS_NO_OFFSET(t.v, p, FALSE, FALSE, TRUE, 0.f);
    t.placed = false;
}
void place(Tile& t, float x, float y, float z) {
    if (!game::exists(t.v)) return;
    // the flat part's middle goes to (x, y), its top to z; the tile is turned like the yacht
    hold(t.v, world(x - g_flat.cx, y - g_flat.cy, z - g_flat.top), game::heading(g_boat));
    if (!t.placed) ENTITY::SET_ENTITY_COLLISION(t.v, TRUE, TRUE, FALSE);
    t.x = x; t.y = y; t.z = z; t.placed = true;
}
bool probe(Vector3 from, float down, float* z) {
    alignas(16) uint64_t hit[2] = {}, normal[2] = {}, ent[2] = {};
    alignas(16) float at[4] = {};
    const Vector3 to = game::vec(from.x, from.y, from.z - down);
    const int h = SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE(from, to, -1, game::me(), 7);
    const uint32_t st = vh::invoke<uint32_t>(0xAEF704E212175383ull, h, hit, at, normal, ent, FALSE);  // as weapons.cpp's
    static int s_said = 0;
    if (s_said < 3) { ++s_said; util::log("yacht: probe handle %d, status %u, hit %u, at %.1f %.1f %.1f", h, st, unsigned(hit[0] & 0xFF), at[0], at[1], at[2]); }
    if (st != 2 || !(hit[0] & 0xFF) || !std::isfinite(at[2]) || at[2] > from.z + 0.1f || at[2] < to.z - 0.1f) return false;
    *z = at[2];
    return true;
}
bool makeHidden(const char* model, Vector3 at, float heading, Vehicle* out) {
    const uint64_t key = util::modelKey(model);
    if (!game::modelIsVehicle(key) || !game::loadModel(key, 6000)) return false;
    const bool ok = game::createVehicle(key, at, heading, out);
    game::releaseModel(key);
    if (!ok) return false;
    ENTITY::SET_ENTITY_AS_MISSION_ENTITY(*out, TRUE, TRUE);
    ENTITY::FREEZE_ENTITY_POSITION(*out, TRUE);
    ENTITY::SET_ENTITY_INVINCIBLE(*out, TRUE);
    VEHICLE::SET_VEHICLE_DOORS_LOCKED(*out, 2);
    return true;
}
// Measures a vehicle's flat top with a grid of probes: the largest level rectangle with nothing standing above it.
bool measure(const char* model, Vector3 at, float heading, Vehicle* out) {
    Vehicle v;
    if (!makeHidden(model, at, heading, &v)) return false;
    WAIT(400);
    constexpr int NX = 9, NY = 21;
    constexpr float SX = 0.4f, SY = 0.6f;
    float z[NX][NY];
    bool ok[NX][NY];
    int hits = 0;
    float top = -100.f;
    for (int i = 0; i < NX; ++i) {
        for (int j = 0; j < NY; ++j) {
            const Vector3 p = game::offset(v, (i - NX / 2) * SX, (j - NY / 2) * SY, 5.f);
            float w = 0;
            ok[i][j] = probe(p, 10.f, &w);
            z[i][j] = ok[i][j] ? w - game::coords(v).z : -100.f;
            if (ok[i][j]) { ++hits; top = std::max(top, z[i][j]); }
        }
        WAIT(0);
    }
    float area = 0;
    Flat best;
    for (int i0 = 0; i0 < NX; ++i0) for (int j0 = 0; j0 < NY; ++j0) {
        if (!ok[i0][j0] || z[i0][j0] < top - 0.35f) continue;
        for (int i1 = i0 + 2; i1 < NX; ++i1) for (int j1 = j0 + 3; j1 < NY; ++j1) {
            float lo = 100, hi = -100;
            bool good = true;
            for (int i = i0; i <= i1 && good; ++i) for (int j = j0; j <= j1; ++j) {
                if (!ok[i][j]) { good = false; break; }
                lo = std::min(lo, z[i][j]); hi = std::max(hi, z[i][j]);
            }
            const float a = (i1 - i0) * SX * (j1 - j0) * SY;
            if (!good || hi - lo > 0.07f || a <= area) continue;
            area = a;
            best = Flat{true, ((i0 + i1) * 0.5f - NX / 2) * SX, ((j0 + j1) * 0.5f - NY / 2) * SY, (i1 - i0) * SX * 0.5f, (j1 - j0) * SY * 0.5f, hi, model};
        }
    }
    util::log("yacht: floor test %s: %d of %d probes hit, top %.2f, flat part %.1f x %.1f m at (%.1f, %.1f) height %.2f", model, hits, NX * NY, top,
              best.hx * 2, best.hy * 2, best.cx, best.cy, best.top);
    if (area > 2.0f && best.hx >= 0.6f && best.hy >= 0.9f && area > g_flat.hx * g_flat.hy * 4.f) {
        g_flat = best;
        *out = v;
        return true;
    }
    game::deleteEntity(v);
    return false;
}
void makeFloor(Vector3 at, float h, Vehicle* made) {  // worker fiber: the first tile, measured once a session
    if (!g_flat.known) {
        Vehicle keep;
        for (const char* m : {"traileruld1", "traileruld2", "flatdeck", "trailercar", "trailerwyman", "trailergooseneck", "freightcar", "pontoon"}) {
            Vehicle got;
            if (measure(m, at, h, &got)) {
                if (game::exists(keep)) game::deleteEntity(keep);
                keep = got;
            }
            if (g_flat.known && g_flat.hx * g_flat.hy * 4.f > 9.f) break;  // large enough
        }
        *made = keep;
    } else {
        makeHidden(g_flat.model.c_str(), at, h, made);
    }
    if (!g_flat.known) {  // the probes say nothing here: the flatdeck by its own dimensions
        const uint64_t key = util::modelKey("flatdeck");
        alignas(16) float mn[8] = {}, mx[8] = {};
        vh::invoke<void>(0x2FAB58182347222Aull, key, reinterpret_cast<Any>(mn), reinterpret_cast<Any>(mx));
        const float w = mx[0] - mn[0], l = mx[1] - mn[1];
        if (w > 1.5f && w < 15.f && l > 2.f && l < 40.f && makeHidden("flatdeck", at, h, made)) {
            g_flat = Flat{true, (mn[0] + mx[0]) * 0.5f, (mn[1] + mx[1]) * 0.5f, w * 0.42f, l * 0.42f, mx[2], "flatdeck"};
            util::log("yacht: floor by dimensions: flatdeck %.1f x %.1f m, top %.2f", w, l, mx[2]);
        }
    }
}
void makeTiles() {  // worker fiber
    const Vector3 at = world(0, 0, 70);
    const float h = game::heading(g_boat);
    makeFloor(at, h, &g_foot.v);
    if (!g_flat.known) {
        util::log("yacht: no flat vehicle found: the decks can't be walked on in this game");
        util::notify("Yacht: the game gave no usable floor: the decks can't be walked on. Send ViceHook.log.");
        return;
    }
    for (Tile& t : g_pad) makeHidden(g_flat.model.c_str(), at, h, &t.v);
    for (Tile* t : {&g_foot, &g_pad[0], &g_pad[1]})
        if (game::exists(t->v)) {
            ENTITY::SET_ENTITY_VISIBLE(t->v, FALSE);
            t->placed = true;
            park(*t);
        }
    util::log("yacht: floor is %s, %.1f x %.1f m", g_flat.model.c_str(), g_flat.hx * 2, g_flat.hy * 2);
}

void footing(float x, float y, float feet) {
    float z = 0;
    if (!floorAt(x, y, feet, &z) || feet < z - 0.75f) return park(g_foot);
    // Beside an opening (the pool, a deck's edge) the tile stays on the deck's side of it.
    const float mx = std::max(0.15f, g_flat.hx - 0.55f), my = std::max(0.2f, g_flat.hy - 0.65f);
    if (g_foot.placed && std::fabs(g_foot.z - z) < 0.035f && std::fabs(x - g_foot.x) < mx && std::fabs(y - g_foot.y) < my) return;
    place(g_foot, x, y, z);
}

void goTo(float x, float y, float z) {  // onto a deck, with the floor there first
    if (!game::exists(g_foot.v)) return util::notify("Yacht: its floor isn't ready yet");
    place(g_foot, x, y, z);
    const Ped me = game::me();
    ENTITY::SET_ENTITY_COORDS_NO_OFFSET(me, world(x, y, z + kFootAbove + 0.05f), FALSE, FALSE, TRUE, 0.f);
    ENTITY::SET_ENTITY_HEADING(me, game::heading(g_boat));
}

bool isReady() {
    if (g_phase == Phase::Ready && game::exists(g_boat)) return true;
    util::notify(g_phase == Phase::None ? "Yacht: launch it first" : "Yacht: a moment, it's still being made ready");
    return false;
}

void anchor(bool on) {
    g_anchored = on;
    g_pos = game::coords(g_boat);
    g_head = game::heading(g_boat);
    if (on) {
        float w = 0;
        if (waterAt(g_pos, &w)) g_pos.z = w + g_boatZ;
        ENTITY::SET_ENTITY_VELOCITY(g_boat, game::vec(0, 0, 0));
        hold(g_boat, g_pos, g_head);
        // the small boat's own shape would stand in the lounge
        ENTITY::SET_ENTITY_COLLISION(g_boat, FALSE, FALSE, FALSE);
    } else {
        park(g_foot);
        for (Tile& t : g_pad) park(t);
        ENTITY::SET_ENTITY_COLLISION(g_boat, TRUE, TRUE, FALSE);
    }
    ENTITY::FREEZE_ENTITY_POSITION(g_boat, on ? TRUE : FALSE);
}

// Aircraft standing on a pad go along with the yacht.
std::vector<Vehicle> g_cargo;
void lash(bool on) {
    if (!on) {
        for (Vehicle& v : g_cargo) if (game::exists(v)) ENTITY::DETACH_ENTITY(v, TRUE, TRUE);
        g_cargo.clear();
        return;
    }
    for (const Vehicle& v : game::nearbyVehicles(60.f, 24)) {
        if (v == g_boat || v == g_foot.v || v == g_pad[0].v || v == g_pad[1].v) continue;
        const Vector3 l = local(game::coords(v));
        for (const Pad& p : kPads)
            if (std::hypot(l.x - p.x, l.y - p.y) < p.r + 1.f && l.z > p.z - 0.5f && l.z < p.z + 4.f) {
                const float turn = game::heading(v) - game::heading(g_boat);  // both in the game's own unit
                ENTITY::ATTACH_ENTITY_TO_ENTITY(v, g_boat, 0, game::vec(l.x, l.y, l.z - g_boatZ), game::vec(0, 0, turn), FALSE, FALSE, FALSE, FALSE, 2);
                g_cargo.push_back(v);
                break;
            }
    }
}

void takeHelm() {
    if (!isReady()) return;
    if (game::vehicle() == g_boat) return util::notify("Yacht: you have the helm");
    lash(true);
    anchor(false);
    PED::SET_PED_INTO_VEHICLE(game::me(), g_boat, -1);
    VEHICLE::SET_VEHICLE_ENGINE_ON(g_boat, TRUE, TRUE, FALSE);
    g_wasDriving = false;
    g_phaseAt = util::now();
    util::notify("Yacht: you have the helm. Leave the seat as in any boat to drop anchor.");
}

void despawn() {
    if (g_phase == Phase::None || g_phase == Phase::Leaving) return;
    dropCam();
    if (game::vehicle() == g_boat && g_foot.v.valid()) { lash(false); anchor(true); goTo(0, -20.5f, 3.4f); }
    lash(false);
    g_phase = Phase::Leaving;
    meshhost::set({{"vehicle_glb", "\"off\""}});  // the loader puts the boat's own model back before the boat goes
    jobs::post("yacht away", [] {
        WAIT(2500);
        for (Tile* t : {&g_foot, &g_pad[0], &g_pad[1]}) { game::deleteEntity(t->v); *t = Tile{}; }
        game::deleteEntity(g_boat);
        g_boat = Vehicle{};
        meshhost::set({{"vehicle_glb", ""}, {"vehicle_model", ""}, {"vehicle_offset", ""}, {"vehicle_dims", ""}});
        g_phase = Phase::None;
        util::notify("Yacht: put away");
        ui::refresh();
    });
}

bool findSea(Vector3 from, Vector3* at, float* heading, float* z) {
    for (float d = 55.f; d < 700.f; d += 35.f)
        for (int k = 0; k < 24; ++k) {
            const float a = k * 0.2617994f;
            const Vector3 p = game::vec(from.x + std::cos(a) * d, from.y + std::sin(a) * d, from.z);
            if (!deepWater(p, z)) continue;
            for (int m = 0; m < 6; ++m) {  // room for 72 m along some heading
                const float h = m * 0.5235988f, sx = -std::sin(h), sy = std::cos(h);
                bool ok = true;
                float w = 0;
                for (float s : {-40.f, -20.f, 20.f, 42.f})
                    ok = ok && deepWater(game::vec(p.x + sx * s, p.y + sy * s, p.z), &w);
                if (ok) { *at = p; *heading = h; return true; }
            }
        }
    return false;
}

const std::vector<std::wstring> kFiles = {L"zenix-yacht-0.glb", L"zenix-yacht-0.tex", L"zenix-yacht-1.glb", L"zenix-yacht-1.tex", L"zenix-yacht-2.glb", L"zenix-yacht-2.tex"};

void dress() {  // worker fiber: the mesh onto g_boat
    const uint64_t key = util::modelKey(kCarriers[g_carrier].model);
    alignas(16) float mn[8] = {}, mx[8] = {};
    vh::invoke<void>(0x2FAB58182347222Aull, key, reinterpret_cast<Any>(mn), reinterpret_cast<Any>(mx));  // the whole 64-bit key (the wrapper cuts it)
    g_statusBefore = meshhost::statusCount();
    const bool ok = meshhost::set({{"vehicle_model", util::fmt("\"%s\"", kCarriers[g_carrier].model)},
                                   {"vehicle_offset", util::fmt("\"0,0,%.3f\"", -g_boatZ)},
                                   {"vehicle_dims", util::fmt("\"%.5f,%.5f,%.5f,%.5f,%.5f,%.5f\"", mn[0], mn[1], mn[2], mx[0], mx[1], mx[2])},
                                   {"vehicle_glb", "\"zenix-yacht-0.glb,zenix-yacht-1.glb,zenix-yacht-2.glb\""}});
    util::log("yacht: carrier %s, %.1f x %.1f m, floats %.2f m from its origin; settings %s", kCarriers[g_carrier].model, mx[1] - mn[1], mx[0] - mn[0],
              g_boatZ, ok ? "written" : "NOT written");
    g_phase = Phase::Dressing;
    g_phaseAt = util::now();
}

bool launchBoat(Vector3 at, float heading, float water) {  // worker fiber
    const uint64_t key = util::modelKey(kCarriers[g_carrier].model);
    if (!game::modelIsVehicle(key) || !game::loadModel(key, 8000)) return false;
    const bool made = game::createVehicle(key, game::vec(at.x, at.y, water + 0.6f), heading, &g_boat);
    game::releaseModel(key);
    if (!made) return false;
    ENTITY::SET_ENTITY_AS_MISSION_ENTITY(g_boat, TRUE, TRUE);
    ENTITY::SET_ENTITY_INVINCIBLE(g_boat, TRUE);
    // where it floats: its height over the calm sea, averaged once it has settled
    WAIT(2500);
    float sum = 0;
    int n = 0;
    for (int i = 0; i < 20 && game::exists(g_boat); ++i) {
        float w = 0;
        const Vector3 p = game::coords(g_boat);
        if (waterAt(p, &w)) { sum += p.z - w; ++n; }
        WAIT(100);
    }
    if (!n || std::fabs(sum / n) > 4.f) { util::log("yacht: %s didn't settle on the water (%d readings)", kCarriers[g_carrier].model, n); return false; }
    g_boatZ = sum / n;
    anchor(true);
    return true;
}

void launch() {
    if (g_phase != Phase::None) return util::notify("Yacht: it's already out. Put it away first.");
    if (!meshhost::ready(kFiles)) return util::notify("Yacht: its files are missing. Reinstall Zenix's 3D models.");
    if (camper::inside() || camper::building()) return util::notify("Get out of the van first");
    camper::reset();  // the loader holds one mesh at a time
    g_phase = Phase::Launching;
    g_tries = 0;
    util::notify("Yacht: looking for open sea near you");
    if (!jobs::post("yacht", [] {
            Vector3 at{};
            float h = 0, w = 0;
            if (!findSea(game::coords(game::me()), &at, &h, &w)) {
                g_phase = Phase::None;
                return util::notify("Yacht: no open sea within 700 m. Go to the coast and try again.");
            }
            if (!launchBoat(at, h, w)) {
                game::deleteEntity(g_boat);
                g_phase = Phase::None;
                return util::notify("Yacht: the boat that carries it couldn't be made. Pick another one below.");
            }
            dress();
            makeTiles();
        }))
        g_phase = Phase::None;
}

std::string stateText() {
    switch (g_phase) {
        case Phase::None: return "Not out";
        case Phase::Launching: return "Launching...";
        case Phase::Dressing: return "Building...";
        case Phase::Leaving: return "Leaving...";
        default: return g_anchored ? "At anchor" : "Under way";
    }
}
}  // namespace

// The same floor for the camper's room (camper.cpp).
bool out() { return g_phase != Phase::None; }
bool floorTile(Vector3 at, float heading, Vehicle* made) {
    makeFloor(at, heading, made);
    if (!g_flat.known || !game::exists(*made)) return false;
    ENTITY::SET_ENTITY_VISIBLE(*made, FALSE);
    return true;
}
void putTile(const Vehicle& tile, const Vehicle& frame, float x, float y, float z) {
    ENTITY::SET_ENTITY_COORDS_NO_OFFSET(tile, game::offset(frame, x - g_flat.cx, y - g_flat.cy, z - g_flat.top), FALSE, FALSE, TRUE, 0.f);
    ENTITY::SET_ENTITY_HEADING(tile, game::heading(frame));
}

bool isTile(const Entity& e) { return e.valid() && (e == g_foot.v || e == g_pad[0].v || e == g_pad[1].v); }

void tick(double now) {
    static bool s_cleaned = false;
    if (!s_cleaned) {  // a session that ended with the yacht out left its keys: the next boat of that model would wear it
        s_cleaned = true;
        for (const std::string& l : meshhost::settings())
            if (util::trim(l).rfind("vehicle_glb", 0) == 0) {
                meshhost::set({{"vehicle_glb", ""}, {"vehicle_model", ""}, {"vehicle_offset", ""}, {"vehicle_dims", ""}});
                break;
            }
    }
    if (g_phase == Phase::None || g_phase == Phase::Launching || g_phase == Phase::Leaving) return;
    if (!game::exists(g_boat)) {
        util::log("yacht: the boat is gone (the game removed it)");
        g_anchored = true;
        return despawn();
    }
    if (g_phase == Phase::Dressing) {
        static double s_next = 0;
        if (now < s_next) return;
        s_next = now + 1.0;
        if (meshhost::statusCount() == g_statusBefore) {
            if (now - g_phaseAt < 40) return;
            util::log("yacht: the model loader didn't answer in 40 s");
            util::notify("Yacht: the 3D loader didn't answer. The boat stays as it is; put it away and send ViceHook.log.");
            g_phase = Phase::Ready;
            return;
        }
        const std::string s = meshhost::status();
        util::log("yacht: loader: %s", s.c_str());
        if (s.rfind("INSTALLED", 0) == 0) {
            g_phase = Phase::Ready;
            util::notify("Yacht: ready. Yacht > Go Aboard, or swim to its stern.");
            ui::refresh();
            return;
        }
        // this boat can't carry it: the next one, in the same place
        if (++g_tries >= int(std::size(kCarriers))) {
            util::notify("Yacht: no boat of the game could carry the model. Send ViceHook.log.");
            return despawn();
        }
        g_phase = Phase::Launching;
        jobs::post("yacht carrier", [] {
            const Vector3 at = g_pos;
            const float h = g_head, w = g_pos.z - g_boatZ;
            for (Tile* t : {&g_foot, &g_pad[0], &g_pad[1]}) { game::deleteEntity(t->v); *t = Tile{}; }
            meshhost::set({{"vehicle_glb", "\"off\""}});
            WAIT(1500);
            game::deleteEntity(g_boat);
            for (; g_tries < int(std::size(kCarriers)); ++g_tries) {
                g_carrier = (g_carrier + 1) % int(std::size(kCarriers));
                if (launchBoat(at, h, w)) { dress(); makeTiles(); return; }
                game::deleteEntity(g_boat);
            }
            g_phase = Phase::None;
            util::notify("Yacht: no boat of the game could carry the model. Send ViceHook.log.");
        });
        return;
    }

    const Ped me = game::me();
    if (!game::exists(me)) return;
    const Vehicle mine = game::vehicle();
    const Vector3 l = local(game::coords(game::mover()));
    const float away = std::sqrt(l.x * l.x + l.y * l.y + l.z * l.z);

    // ---- the helm -----------------------------------------------------------------------------------------------------------
    if (!g_anchored) {
        if (mine == g_boat) {
            g_wasDriving = true;
            helmCam();
        } else if (g_wasDriving || now - g_phaseAt > 6) {  // you left the seat: anchor, and you stand on the bridge
            dropCam();
            anchor(true);
            lash(false);
            for (int i = 0; i < 2; ++i) g_padUntil = now + 5;
            if (g_wasDriving && away < 25.f && !ENTITY::IS_ENTITY_DEAD(me)) goTo(0.f, -0.4f, 9.4f);
            g_wasDriving = false;
        }
    } else if (mine == g_boat) {  // got in by the boat's own door
        anchor(false);
        g_phaseAt = now;
    } else {
        // ---- the floor ---------------------------------------------------------------------------------------------------------
        if (away < 60.f && !mine.valid() && game::exists(g_foot.v)) footing(l.x, l.y, l.z - kFootAbove);
        else park(g_foot);
        // ---- helicopter pads: the tiles go under an aircraft that comes down, and stay while one stands there -------------------
        int want = -1;
        if (mine.valid())
            for (int i = 0; i < 2; ++i)
                if (std::hypot(l.x - kPads[i].x, l.y - kPads[i].y) < kPads[i].r + 2.f && l.z > kPads[i].z - 0.5f && l.z < kPads[i].z + 30.f) want = i;
        static double s_look = 0;
        if (want >= 0) g_padUsed = want, g_padUntil = now + 3;
        else if (g_padUsed >= 0 && now > s_look) {
            s_look = now + 1;
            const Pad& p = kPads[g_padUsed];
            for (const Vehicle& v : game::nearbyVehicles(80.f, 24)) {
                if (v == g_boat || isTile(v)) continue;
                const Vector3 q = local(game::coords(v));
                if (std::hypot(q.x - p.x, q.y - p.y) < p.r + 1.f && q.z > p.z - 0.5f && q.z < p.z + 5.f) g_padUntil = now + 3;
            }
        }
        if (g_padUsed >= 0 && now < g_padUntil) {
            const Pad& p = kPads[g_padUsed];
            for (int i = 0; i < 2; ++i) {
                const float x = p.x + (i ? 1.f : -1.f) * g_flat.hx;
                if (!g_pad[i].placed || std::fabs(g_pad[i].x - x) > 0.01f || std::fabs(g_pad[i].y - p.y) > 0.01f) place(g_pad[i], x, p.y, p.z);
            }
        } else if (g_padUsed >= 0) {
            for (Tile& t : g_pad) park(t);
            g_padUsed = -1;
        }
        // ---- on foot: E at the helm, E in the water by the stern --------------------------------------------------------------------
        if (!mine.valid() && away < 60.f && !ui::isOpen()) {
            const bool helm = l.z > 9.8f && l.z < 11.4f && std::fabs(l.x) < 1.6f && l.y > -0.8f && l.y < 1.9f;
            const bool swim = l.z < 1.2f && l.y > -42.f && l.y < -24.f && std::fabs(l.x) < 10.f && PED::IS_PED_SWIMMING(me);
            static int s_told = 0;
            const int spot = helm ? 1 : swim ? 2 : 0;
            if (spot && spot != s_told) util::toast(helm ? "E: take the helm" : "E: climb aboard");
            s_told = spot;
            if (spot && ui::keyPressed('E')) helm ? takeHelm() : goTo(4.4f, -31.f, 0.9f);
        }
    }

    // ---- lights: only near, and never all at once -----------------------------------------------------------------------------------
    if (away > 260.f) return;
    const Rgb& c = kColours[std::clamp(g_colour, 0, int(std::size(kColours)) - 1)];
    if (g_leds) {
        for (int i = 0; i < 7; ++i) {
            const float y = -33.f + i * 10.5f, x = std::max(0.6f, hullHalf(y) + 1.0f);
            for (float s : {-1.f, 1.f}) GRAPHICS::DRAW_LIGHT_WITH_RANGE(world(s * x, y, 0.55f), c.r, c.g, c.b, 9.f, 6.f);
        }
        GRAPHICS::DRAW_LIGHT_WITH_RANGE(world(0, -31, 0.4f), c.r, c.g, c.b, 7.f, 7.f);
    }
    if (g_cabin) {
        for (float y : {-10.f, -2.f, 6.f}) GRAPHICS::DRAW_LIGHT_WITH_RANGE(world(0, y, 5.6f), 255, 190, 120, 9.f, 3.5f);
        for (float y : {-5.f, 3.f}) GRAPHICS::DRAW_LIGHT_WITH_RANGE(world(0, y, 8.6f), 255, 190, 120, 8.f, 3.f);
        GRAPHICS::DRAW_LIGHT_WITH_RANGE(world(0, 0, 11.4f), 255, 200, 140, 7.f, 2.5f);
        GRAPHICS::DRAW_LIGHT_WITH_RANGE(world(0, -22.3f, 2.7f), 255, 190, 120, 7.f, 3.f);
    }
}

int buildMenu() {
    const int id = ui::create("Yacht", "yacht");
    ui::get(id).rebuild = [](ui::Menu& m) {
        m.info("Yacht", "A 72 m yacht with five decks, a lounge, two helipads, a pool and a helm. First version: it hasn't been tried in every place.",
               [] { return i18n::tr(stateText()); });
        m.action("Launch the Yacht", "Puts it on the nearest open sea, within 700 m. It takes about 15 seconds the first time.", [] { launch(); }).exp().markNew("1.25.0");
        m.action("Go Aboard", "To the main deck, by the lounge doors.", [] { if (isReady()) { if (!g_anchored) return util::notify("Yacht: drop anchor first"); goTo(0.f, -20.5f, 3.4f); } }).exp();
        m.action("Take the Helm", "Drive it like any boat. On the bridge, E does the same. Leave the seat to drop anchor.", [] { takeHelm(); }).exp();
        static int s_deck = 1;
        std::vector<std::string> names;
        for (const Deck& d : kDecks) names.push_back(d.name);
        m.list("Go to Deck", &s_deck, names, "Select it to go there. The stairs outside join the decks too.")
            .onEnter([] {
                if (!isReady()) return;
                if (!g_anchored) return util::notify("Yacht: drop anchor first");
                constexpr float kSpot[5][2] = {{0, -25}, {0, -20.5f}, {0, -15}, {3.2f, -4.6f}, {0.4f, -3.4f}};
                goTo(kSpot[s_deck][0], kSpot[s_deck][1], kDecks[s_deck].z);
            }).noSave().exp();
        m.toggle("LED Strips", &g_leds, "The light along the water line and in the pool.");
        m.list("LED Colour", &g_colour, {"Blue", "White", "Purple", "Red", "Green", "Orange"}, "The colour the strips throw on the water.");
        m.toggle("Cabin Lights", &g_cabin, "Warm lights in the lounge, the cabin, the bridge and the bar.");
        m.toggle("Far Camera at the Helm", &g_farCam, "Sees the whole yacht while you drive. Off: the game's own camera, which is inside the hull.");
        std::vector<std::string> boats;
        for (const Carrier& c : kCarriers) boats.push_back(c.title);
        m.list("Carrier Boat", &g_carrier, boats, "The game's boat that carries the yacht: its engine and its handling. If one can't, the next is tried.");
        m.action("Put the Yacht Away", "Removes it and gives the carrier boat its own look back.", [] { despawn(); });
        m.info("Helicopters", "Come down on a painted H, the bow's or the bridge deck's. When you take the helm, an aircraft on a pad comes along.");
        m.info("What it can't do", "Walls and rails don't stop you, only floors and stairs hold you. Other boats of the carrier's model look like the yacht while it's out.");
    };
    return id;
}
}  // namespace yacht
