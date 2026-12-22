// Zenix - gestures (1.33.0). The powers move the character: hands, back, head and, in the air, the legs. This kit has no
// native that plays one of the game's animations, so the movements are Zenix's own (gestures.inc), and the 3D loader puts
// them on the live skeleton (tools/models/loader: gesture.rs) from the small block of memory written here. Without the
// loader nothing moves and nothing breaks. UI fiber.
#include "kerosene.h"

#include <cmath>

namespace gestures {
namespace {
struct Pose { float hand[2][3]; char tip[2]; float pitch, yaw, head; };
struct Key { float t; Pose p; };
struct Act { const char* name; bool hold; float shake; bool hover; std::vector<Key> keys; };
const std::vector<Act>& acts() {
    static const std::vector<Act> list = [] {
        std::vector<Act> v;
#define g(name, hold, shake, hover) v.push_back({#name, hold != 0, float(shake), hover != 0, {}});
#define k(t, lx, ly, lz, rx, ry, rz, lt, rt, pitch, yaw, head) v.back().keys.push_back({t, {{{lx, ly, lz}, {rx, ry, rz}}, {lt, rt}, pitch, yaw, head}});
#include "gestures.inc"
#undef g
#undef k
        return v;
    }();
    return list;
}
constexpr uint32_t kMagic = 0x53504E5A;  // checked by gesture.rs
constexpr int kWords = 96, kOut = 64;
volatile float* g_block = nullptr;
bool g_tried = false;
const Act* g_act = nullptr;
bool g_mirror = false;
double g_start = 0, g_ending = 0;
float g_weight = 0, g_from = 0, g_endFrom = 0, g_legs = 0;
Pose g_pose{}, g_old{};
uint32_t g_beat = 0;
int g_told = 0;
double g_last = 0;

void open() {
    if (g_tried) return;
    g_tried = true;
    wchar_t name[64];
    swprintf(name, 64, L"Local\\ZenixPose.%lu", GetCurrentProcessId());
    HANDLE h = CreateFileMappingW(INVALID_HANDLE_VALUE, nullptr, PAGE_READWRITE, 0, kWords * 4, name);
    if (h) g_block = static_cast<volatile float*>(MapViewOfFile(h, FILE_MAP_ALL_ACCESS, 0, 0, kWords * 4));
    if (!g_block) util::log("gestures: no shared block (%lu)", GetLastError());
}
void word(int i, uint32_t v) { reinterpret_cast<volatile uint32_t*>(g_block)[i] = v; }
uint32_t word(int i) { return reinterpret_cast<volatile uint32_t*>(g_block)[i]; }
void tipOf(char c, int side, float* out) {
    const float s = side ? 1.f : -1.f;
    out[0] = out[1] = out[2] = 0;
    switch (c) {
    case 'u': out[1] = 0.25f; out[2] = 1.f; break;
    case 'f': out[1] = 1.f; break;
    case 'o': out[0] = 0.8f * s; out[1] = 0.2f; out[2] = 0.6f; break;
    case 'd': out[0] = 0.35f * s; out[1] = 0.3f; out[2] = -1.f; break;
    case 'i': out[0] = -1.f * s; out[1] = 0.2f; out[2] = 0.35f; break;
    default: break;
    }
}
Pose mirrored(const Pose& p) {
    Pose o = p;
    for (int i = 0; i < 2; ++i) {
        o.hand[i][0] = -p.hand[1 - i][0];
        o.hand[i][1] = p.hand[1 - i][1];
        o.hand[i][2] = p.hand[1 - i][2];
        o.tip[i] = p.tip[1 - i];
    }
    o.yaw = -p.yaw;
    return o;
}
Pose blend(const Pose& a, const Pose& b, float u) {
    Pose o = b;
    for (int i = 0; i < 2; ++i) for (int c = 0; c < 3; ++c) o.hand[i][c] = a.hand[i][c] + (b.hand[i][c] - a.hand[i][c]) * u;
    o.pitch = a.pitch + (b.pitch - a.pitch) * u;
    o.yaw = a.yaw + (b.yaw - a.yaw) * u;
    o.head = a.head + (b.head - a.head) * u;
    return o;
}
}  // namespace

void play(const char* name, bool mirror) {
    for (const Act& a : acts())
        if (!strcmp(a.name, name)) {
            g_from = g_weight;
            g_old = g_pose;
            g_act = &a;
            g_mirror = mirror;
            g_start = util::now();
            g_ending = 0;
            return;
        }
    util::log("gestures: no movement called %s", name);
}
void stop(const char* name) {  // lets a held movement go (only that one, when named)
    if (!g_act || g_ending > 0 || (name && strcmp(g_act->name, name))) return;
    g_ending = util::now();
    g_endFrom = g_weight;
}
bool playing(const char* name) { return g_act && !g_ending && !strcmp(g_act->name, name); }

// Where the hands are asked to be now, in the world: between them (-1: left, 1: right), `ahead` metres further.
Vector3 hand(int side, float ahead) {
    const Ped me = game::me();
    if (!g_act || g_weight < 0.05f) return game::offset(me, side * 0.2f, 0.45f + ahead, 0.30f);
    const auto& h = g_pose.hand;
    const float* l = h[0];
    const float* r = h[1];
    const float x = side < 0 ? l[0] : side > 0 ? r[0] : (l[0] + r[0]) * 0.5f, y = side < 0 ? l[1] : side > 0 ? r[1] : (l[1] + r[1]) * 0.5f,
                z = side < 0 ? l[2] : side > 0 ? r[2] : (l[2] + r[2]) * 0.5f;
    return game::offset(me, x, y + ahead, z);
}

void tick(double now) {
    open();
    if (!g_block) return;
    const float dt = float(std::clamp(now - g_last, 0.0, 0.1));
    g_last = now;
    if (!g_act) return;
    const double t = now - g_start;
    const std::vector<Key>& keys = g_act->keys;
    if (!g_ending && !g_act->hold && t > keys.back().t) { g_ending = now; g_endFrom = g_weight; }
    if (g_ending > 0) g_weight = g_endFrom * std::max(0.f, 1.f - float((now - g_ending) / 0.35));
    else g_weight = std::min(1.f, g_from + float(t / std::max(0.05f, std::min(0.18f, keys[0].t))));
    const bool carried = g_from > 0.05f;
    auto at = [&](size_t i) { return g_mirror ? mirrored(keys[i].p) : keys[i].p; };
    size_t i = 0;
    while (i < keys.size() && t >= keys[i].t) ++i;
    if (i >= keys.size()) g_pose = at(keys.size() - 1);
    else if (i == 0 && !carried) g_pose = at(0);
    else {
        const float a = i ? keys[i - 1].t : 0.f, u = std::clamp(float((t - a) / (keys[i].t - a)), 0.f, 1.f);
        g_pose = blend(i ? at(i - 1) : g_old, at(i), u * u * (3.f - 2.f * u));
    }
    g_legs += ((g_act->hover && !g_ending ? 1.f : 0.f) - g_legs) * std::min(1.f, dt * 5.f);
    if (g_ending > 0 && g_weight <= 0.001f) {
        if (g_told < 6) {  // proof of what happened, for the first few
            ++g_told;
            auto f = [&](int k) { return g_block[k]; };
            util::log("gestures: %s: frames posed %u (kept from the frame before %u), hands off target %.3f / %.3f m, the game's own right hand was at "
                      "%.2f %.2f %.2f, asked %.2f %.2f %.2f", g_act->name, word(kOut), word(kOut + 1), f(kOut + 2), f(kOut + 3), f(kOut + 7), f(kOut + 8),
                      f(kOut + 9), g_pose.hand[1][0], g_pose.hand[1][1], g_pose.hand[1][2]);
        }
        g_act = nullptr;
        g_weight = 0;
        g_block[2] = 0;
        word(1, ++g_beat);
        return;
    }
    const bool ok = !game::vehicle().valid();
    const float tm = float(std::fmod(now, 1000.0)), sh = 0.006f * g_act->shake;
    for (int s = 0; s < 2; ++s) {
        const int k = 3 + s * 10;
        const float out = s ? 1.f : -1.f;
        const float j[3] = {std::sin(tm * 61.f + s * 2.f), std::sin(tm * 53.f + s), std::sin(tm * 71.f + 1.f + s)};
        for (int c = 0; c < 3; ++c) g_block[k + c] = g_pose.hand[s][c] + j[c] * sh;
        g_block[k + 3] = 0.55f * out;  // elbows out and down
        g_block[k + 4] = -0.35f;
        g_block[k + 5] = -0.80f;
        float tip[3];
        tipOf(g_pose.tip[s], s, tip);
        for (int c = 0; c < 3; ++c) g_block[k + 6 + c] = tip[c];
        g_block[k + 9] = g_pose.tip[s] == 'x' ? 0.f : 1.f;
        // In the air: one knee up, the other leg trailing, both drifting a little.
        const int f = 23 + s * 10;
        const float drift = std::sin(tm * 1.7f + s * 1.4f);
        g_block[f] = 0.11f * out;
        g_block[f + 1] = (s ? 0.10f : -0.24f) + 0.03f * drift;
        g_block[f + 2] = (s ? -0.66f : -0.84f) + 0.02f * drift;
        g_block[f + 3] = 0.1f * out;
        g_block[f + 4] = 1.f;
        g_block[f + 5] = 0.f;
        g_block[f + 6] = 0.f;
        g_block[f + 7] = 0.45f;
        g_block[f + 8] = -0.9f;
        g_block[f + 9] = g_legs;
    }
    g_block[43] = g_pose.pitch + 0.4f * sh * std::sin(tm * 47.f);
    g_block[44] = g_pose.yaw;
    g_block[45] = 0.f;
    g_block[46] = g_pose.head;
    g_block[2] = ok ? g_weight : 0.f;
    word(0, kMagic);
    word(1, ++g_beat);
}
}  // namespace gestures
