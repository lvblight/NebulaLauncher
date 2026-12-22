// Zenix - Aster (1.31.0): an original armoured energy fighter. The model (tools/models/aster.py), the glow pictures
// (tools/models/aster_glow.py, planets.py) and every sound below are Zenix's own. Jason wears the 3D armour; the powers work for
// anyone. This kit can't start the game's particles, so the energy is soft glowing pictures placed in the world, with the
// game's own lights, explosions and fire. UI fiber.
#include "kerosene.h"

#include <mmsystem.h>

#include <atomic>
#include <cmath>
#include <deque>
#include <functional>
#include <map>

namespace aster {
namespace {
constexpr int kLB = 0x0100, kRB = 0x0200, kA = 0x1000, kB = 0x2000, kX = 0x4000, kY = 0x8000;
constexpr int kBeam = ui::kPadRT | kRB, kPunch = kRB | kX, kDart = kRB | kB, kPulse = kRB | kY, kBlink = kRB | kA,
              kStar = ui::kPadRT | kY, kNextForm = kLB | kRB, kWorlds = kLB | ui::kPadRT, kHole = kLB | kX, kRain = kLB | kY;
constexpr float kPi = 3.14159265f;

struct Form { const char* label; const char* file; int r, g, b; float power; };
const Form kForms[] = {{"Calm", "calm", 39, 224, 200, 1.0f}, {"Nova", "nova", 255, 79, 176, 1.5f}, {"Eclipse", "eclipse", 141, 91, 255, 2.2f}};

bool g_on = false, g_aura = true, g_dark = true, g_tough = true;
int g_form = 0, g_volume = 70;
double g_now = 0;
float g_frame = 0.03f;  // seconds a frame, smoothed: the effects thin out by themselves when the game is slow
bool slow() { return g_frame > 0.045f; }

// ---- small maths ---------------------------------------------------------------------------------------------------
Vector3 add(Vector3 a, Vector3 b, float k = 1.f) { return game::vec(a.x + b.x * k, a.y + b.y * k, a.z + b.z * k); }
Vector3 lerp(Vector3 a, Vector3 b, float t) { return game::vec(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t); }
float dot(Vector3 a, Vector3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
Vector3 toward(Vector3 a, Vector3 b) {
    const float l = std::max(0.01f, game::dist(a, b));
    return game::vec((b.x - a.x) / l, (b.y - a.y) / l, (b.z - a.z) / l);
}
float rnd() {
    static uint32_t s = 0x2545F491u;
    s ^= s << 13; s ^= s >> 17; s ^= s << 5;
    return float(s & 0xFFFFFF) / 16777216.f;
}
Vector3 aimDir() { return game::rotToDir(CAM::GET_GAMEPLAY_CAM_ROT(2)); }
const Form& form() { return kForms[g_form]; }

// ---- sounds: made here, each on a short-lived thread, so the game never waits ----------------------------------------
enum Sfx { Charge, Beam, Punch, Dart, Blink, Burst, Pulse, Impact, Collapse };
constexpr int kRate = 44100;
std::atomic<int> g_playing{0}, g_cut{0};
struct Job { Sfx kind; int volume, cut; float power; HMODULE self; };

std::vector<int16_t> synth(const Job& j) {
    static const float kLength[] = {3.0f, 2.8f, 0.6f, 0.45f, 0.4f, 1.8f, 1.1f, 2.4f, 5.0f};
    const float len = kLength[j.kind];
    std::vector<int16_t> out(size_t(len * kRate));
    uint32_t seed = 0x9E3779B9u ^ (uint32_t(j.kind) * 7919u);
    float low = 0, mid = 0, ph = 0, ph2 = 0, ph3 = 0;
    const float deep = 1.f / std::sqrt(j.power);  // the stronger the form, the deeper it sounds
    for (size_t i = 0; i < out.size(); ++i) {
        const float t = float(i) / kRate, u = t / len;
        seed = seed * 1664525u + 1013904223u;
        const float n = float(int32_t(seed)) / 2147483648.f;
        float f = 100, f2 = 0, s = 0;
        auto osc = [&](float hz, float& p) { p += hz / kRate; p -= std::floor(p); return std::sin(p * 2 * kPi); };
        switch (j.kind) {
        case Charge:
            f = (90.f + 520.f * u * u) * deep; f2 = f * 1.503f;
            low += 0.08f * (n - low);
            s = (0.45f * osc(f, ph) + 0.3f * osc(f2, ph2) + 0.9f * low) * (0.25f + 0.75f * u) * (0.8f + 0.2f * osc(9.f + 14.f * u, ph3));
            break;
        case Beam:
            low += 0.05f * (n - low); mid += 0.35f * (n - mid);
            s = 2.2f * low + 0.35f * (mid - low) + 0.5f * osc(58.f * deep, ph) + 0.25f * osc(233.f * deep + 9.f * std::sin(t * 41.f), ph2);
            s *= std::min(1.f, t * 30.f) * std::min(1.f, (len - t) * 2.5f);
            break;
        case Punch:
            low += 0.25f * (n - low);
            s = 1.3f * osc(48.f + 130.f * std::exp(-t * 28.f), ph) * std::exp(-t * 8.f) + 1.6f * low * std::exp(-t * 32.f);
            break;
        case Dart: s = 0.8f * osc(1500.f * std::exp(-t * 7.f) + 160.f, ph) * std::exp(-t * 8.f) + 0.3f * n * std::exp(-t * 26.f); break;
        case Blink: s = 0.6f * osc(320.f + 2600.f * u * u, ph) * std::sin(u * kPi) + 0.2f * n * std::sin(u * kPi); break;
        case Burst:
            low += 0.12f * (n - low);
            s = 1.2f * osc(42.f + 190.f * std::exp(-t * 6.f), ph) * std::exp(-t * 2.2f) + 1.8f * low * std::exp(-t * 3.2f) +
                0.22f * osc(880.f * deep, ph2) * std::exp(-t * 2.6f) + 0.16f * osc(1320.f * deep, ph3) * std::exp(-t * 2.0f);
            break;
        case Pulse:
            low += 0.10f * (n - low);
            s = 1.1f * osc(36.f + 90.f * std::exp(-t * 9.f), ph) * std::exp(-t * 3.6f) + 2.2f * low * std::exp(-t * 5.f);
            break;
        case Collapse:
            low += 0.03f * (n - low);
            s = 1.5f * osc(26.f + 60.f * std::exp(-t * 2.5f), ph) * std::exp(-t * 0.8f) + 5.0f * low * std::exp(-t * 0.9f) +
                0.5f * osc(41.f, ph2) * std::exp(-t * 0.6f);
            break;
        case Impact:
            low += 0.04f * (n - low);
            s = 1.3f * osc(30.f + 70.f * std::exp(-t * 5.f), ph) * std::exp(-t * 1.7f) + 4.0f * low * std::exp(-t * 1.9f);
            break;
        }
        const float edge = std::min(1.f, std::min(t * 400.f, (len - t) * 60.f));  // no click at either end
        out[i] = int16_t(std::tanh(s) * edge * 30000.f * float(j.volume) / 100.f);
    }
    return out;
}
void playNow(const Job& j) {
    const std::vector<int16_t> pcm = synth(j);
    WAVEFORMATEX f{};
    f.wFormatTag = WAVE_FORMAT_PCM;
    f.nChannels = 1;
    f.nSamplesPerSec = kRate;
    f.wBitsPerSample = 16;
    f.nBlockAlign = 2;
    f.nAvgBytesPerSec = kRate * 2;
    HWAVEOUT dev = nullptr;
    if (waveOutOpen(&dev, WAVE_MAPPER, &f, 0, 0, CALLBACK_NULL) != MMSYSERR_NOERROR) return;
    WAVEHDR h{};
    h.lpData = reinterpret_cast<LPSTR>(const_cast<int16_t*>(pcm.data()));
    h.dwBufferLength = DWORD(pcm.size() * 2);
    if (waveOutPrepareHeader(dev, &h, sizeof(h)) == MMSYSERR_NOERROR) {
        if (waveOutWrite(dev, &h, sizeof(h)) == MMSYSERR_NOERROR) {
            const ULONGLONG end = GetTickCount64() + pcm.size() * 1000 / kRate + 1500;
            while (!(h.dwFlags & WHDR_DONE) && GetTickCount64() < end && !(j.kind == Charge && g_cut.load() != j.cut)) Sleep(10);
        }
        waveOutReset(dev);
        waveOutUnprepareHeader(dev, &h, sizeof(h));
    }
    waveOutClose(dev);
}
void work(Job* own) {
    const Job j = *own;
    delete own;
    playNow(j);
    --g_playing;
}
DWORD WINAPI soundThread(void* p) {
    const HMODULE self = static_cast<Job*>(p)->self;
    work(static_cast<Job*>(p));
    FreeLibraryAndExitThread(self, 0);
}
void sound(Sfx kind) {
    if (g_volume <= 0 || g_playing.load() >= 6) return;
    HMODULE self = nullptr;
    if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, reinterpret_cast<LPCWSTR>(&soundThread), &self)) return;
    Job* j = new Job{kind, g_volume, g_cut.load(), form().power, self};
    ++g_playing;
    HANDLE t = CreateThread(nullptr, 0, soundThread, j, 0, nullptr);
    if (!t) { --g_playing; delete j; FreeLibrary(self); return; }
    CloseHandle(t);
}

// ---- glowing pictures in the world -----------------------------------------------------------------------------------
enum Pic { Halo, Spark, Ring, Dark, Boom, Rock, Wave };  // Boom: fire turning to smoke; Rock: torn stone; Wave: a ring on the ground
const char* const kWorldNames[] = {"Cendra", "Glaciel", "Verdane", "Orage", "Obscura"};
constexpr int kWorldCount = 5;
int loadPicture(const std::string& name) {
    const std::wstring path = util::dataDir() + L"aster\\" + util::toWide(name + ".png");
    const int tex = util::fileExists(path) ? createTexture(util::toUtf8(path).c_str()) : -1;
    if (tex < 0) util::log("aster: picture %s missing", name.c_str());
    return tex;
}
int picture(Pic k) {
    static int s_tex[4][3];
    static bool s_tried[4][3];
    const int f = k == Dark ? 0 : g_form;
    if (!s_tried[k][f]) {
        s_tried[k][f] = true;
        static const char* const names[] = {"halo", "spark", "ring"};
        s_tex[k][f] = loadPicture(k == Dark ? std::string("dark") : util::fmt("%s_%s", names[k], form().file));
    }
    return s_tex[k][f];
}
// Pictures that turn or burn (tools/models/planets.py, rendered in Blender): read a few a frame, so the game never stops
// for them, and only the ones a power needs.
std::map<std::string, int> g_pics;
std::deque<std::string> g_wanted;
int pic(const std::string& name) {
    const auto at = g_pics.find(name);
    if (at != g_pics.end()) return at->second;
    g_pics[name] = -1;
    g_wanted.push_back(name);
    return -1;
}
void picturesTick() {
    for (int i = 0; i < (slow() ? 2 : 4) && !g_wanted.empty(); ++i) {
        const std::string n = g_wanted.front();
        g_wanted.pop_front();
        g_pics[n] = loadPicture(n);
    }
}
constexpr int kBoomFrames = 12, kPlasmaFrames = 8, kRockFrames = 6, kTurnFrames = 12, kPieces = 12, kPieceFrames = 6;
int boomPic(int f) { return pic(util::fmt("boom_%02d", std::clamp(f, 0, kBoomFrames - 1))); }
int plasmaPic(float t) { return pic(util::fmt("plasma_%s_%d", form().file, int(t) & (kPlasmaFrames - 1))); }
int rockPic(float t) { return pic(util::fmt("rock_%d", int(t) % kRockFrames)); }
int piecePic(int w, int k, float t) { return pic(util::fmt("piece%d_%02d_%d", w, k, int(t) % kPieceFrames)); }
void want(int w, bool pieces) {
    for (int f = 0; f < kTurnFrames; ++f) pic(util::fmt("world%d_%02d", w, f));
    if (pieces) for (int f = 0; f < kPieceFrames; ++f) for (int k = 0; k < kPieces; ++k) piecePic(w, k, float(f));
}
// Each planet's twelve pieces: the middle and the radius of each, for a planet of radius 1.
const float kPieceAt[kWorldCount][kPieces][4] = {
    {{-0.534f, 0.284f, 0.179f, 0.639f}, {0.450f, -0.175f, 0.396f, 0.735f}, {-0.087f, -0.609f, 0.213f, 0.694f}, {0.119f, 0.081f, -0.608f, 0.696f}, {-0.468f, -0.257f, 0.441f, 0.603f}, {0.500f, -0.281f, -0.166f, 0.705f}, {0.393f, 0.380f, -0.169f, 0.706f}, {-0.090f, 0.014f, 0.608f, 0.706f}, {-0.274f, 0.449f, -0.333f, 0.729f}, {-0.052f, -0.427f, -0.352f, 0.734f}, {0.105f, 0.479f, 0.307f, 0.734f}, {-0.517f, -0.140f, -0.191f, 0.709f}},
    {{-0.198f, -0.418f, -0.577f, 0.669f}, {0.606f, 0.154f, 0.358f, 0.771f}, {0.099f, -0.121f, 0.608f, 0.831f}, {0.075f, 0.501f, 0.274f, 0.867f}, {0.510f, -0.108f, -0.540f, 0.687f}, {0.390f, -0.588f, 0.274f, 0.669f}, {-0.511f, 0.365f, -0.070f, 0.826f}, {0.510f, 0.301f, -0.197f, 0.750f}, {-0.418f, -0.440f, 0.351f, 0.820f}, {-0.002f, 0.388f, -0.490f, 0.777f}, {-0.563f, -0.214f, -0.107f, 0.699f}, {0.268f, -0.560f, -0.268f, 0.686f}},
    {{-0.449f, 0.352f, 0.214f, 0.735f}, {0.122f, -0.558f, 0.106f, 0.744f}, {0.348f, -0.236f, -0.455f, 0.744f}, {0.494f, 0.325f, 0.024f, 0.698f}, {0.601f, -0.236f, 0.148f, 0.708f}, {-0.151f, 0.604f, -0.089f, 0.691f}, {-0.403f, 0.002f, -0.435f, 0.724f}, {0.148f, -0.012f, 0.535f, 0.714f}, {0.129f, 0.304f, -0.494f, 0.701f}, {-0.486f, -0.181f, 0.218f, 0.766f}, {-0.376f, -0.549f, -0.153f, 0.682f}, {0.042f, 0.506f, 0.443f, 0.690f}},
    {{-0.036f, 0.281f, 0.439f, 0.837f}, {-0.093f, -0.037f, -0.675f, 0.710f}, {0.154f, 0.446f, -0.107f, 0.840f}, {-0.267f, -0.550f, 0.038f, 0.683f}, {0.619f, -0.161f, 0.077f, 0.735f}, {-0.610f, 0.019f, 0.194f, 0.760f}, {-0.383f, 0.286f, -0.333f, 0.764f}, {0.203f, -0.543f, 0.305f, 0.708f}, {0.202f, -0.437f, -0.380f, 0.633f}, {-0.526f, -0.280f, -0.311f, 0.646f}, {-0.213f, -0.215f, 0.578f, 0.838f}, {0.593f, 0.163f, -0.291f, 0.737f}},
    {{-0.076f, 0.099f, 0.620f, 0.763f}, {-0.402f, -0.365f, -0.410f, 0.725f}, {0.432f, 0.277f, -0.299f, 0.757f}, {0.035f, -0.603f, -0.028f, 0.748f}, {0.078f, 0.585f, 0.206f, 0.658f}, {-0.466f, 0.371f, 0.093f, 0.694f}, {0.148f, -0.230f, -0.606f, 0.808f}, {0.582f, 0.227f, 0.276f, 0.718f}, {-0.090f, 0.435f, -0.422f, 0.687f}, {0.444f, -0.269f, 0.344f, 0.805f}, {-0.300f, -0.472f, 0.430f, 0.731f}, {-0.706f, -0.007f, -0.099f, 0.685f}},
};
struct View { Vector3 at; float scale, tilt; } g_view;  // scale: screen heights a metre takes one metre away
void look() {
    g_view.at = CAM::GET_FINAL_RENDERED_CAM_COORD();
    float fov = CAM::GET_FINAL_RENDERED_CAM_FOV();
    if (!(fov > 1.f && fov < 170.f)) fov = 50.f;
    g_view.scale = 0.5f / std::tan(fov * 0.5f * kPi / 180.f);
    g_view.tilt = std::clamp(std::fabs(aimDir().z), 0.12f, 1.f);  // how round a circle on the ground looks
}
int g_left = 0;  // pictures still allowed this frame: the card's share of the effects has a ceiling
void put(int tex, Vector3 at, float metres, float opacity, float flat = 1.f) {
    float x, y;
    if (tex < 0 || opacity <= 0.01f || g_left <= 0 || !game::worldToScreen(at, &x, &y)) return;
    const float h = std::min(1.6f, metres * g_view.scale / std::max(0.6f, game::dist(at, g_view.at))), w = h / ui::winAspect();
    if (h <= 0.002f) return;
    --g_left;
    drawImage(tex, x - w * 0.5f, y - h * flat * 0.5f, w, h * flat, std::min(1.f, opacity));
}
void glow(Pic k, Vector3 at, float metres, float opacity) { put(picture(k), at, metres, opacity); }
struct Fx { Pic pic; Vector3 at, speed; float from, to, opacity; double start, life; float fall, spin; };
std::vector<Fx> g_fx;
void fx(Pic pic, Vector3 at, Vector3 speed, float from, float to, float opacity, double life, float fall = 0.f, double wait = 0) {
    if (g_fx.size() < (slow() ? 40u : 90u)) g_fx.push_back({pic, at, speed, from, to, opacity, g_now + wait, life, fall, rnd() * 6.f});
}
void burstFx(Vector3 at, float size, int sparks) {
    fx(Ring, at, game::vec(0, 0, 0), size * 0.3f, size * 2.4f, 0.9f, 0.55);
    fx(Halo, at, game::vec(0, 0, 0), size * 2.0f, size * 0.6f, 1.0f, 0.45);
    if (slow()) sparks /= 2;
    for (int i = 0; i < sparks; ++i) {
        const float a = rnd() * 2 * kPi, v = size * (1.5f + 2.5f * rnd());
        fx(Spark, at, game::vec(std::cos(a) * v, std::sin(a) * v, v * (rnd() * 1.4f - 0.2f)), size * 0.35f, 0.02f, 1.f, 0.35 + 0.4 * rnd(), 2.f * size);
    }
}
// Something real blows up: fire that turns to smoke, stones thrown up and falling back, a wave along the ground.
void fireball(Vector3 at, float size, int stones) {
    fx(Boom, at, game::vec(0, 0, size * 0.25f), size * 1.7f, size * 2.6f, 1.f, 0.9 + 0.12 * size);
    if (!slow()) fx(Boom, add(at, game::vec((rnd() - .5f) * size, (rnd() - .5f) * size, size * 0.2f)), game::vec(0, 0, size * 0.3f), size, size * 1.9f, 0.9f, 0.9 + 0.1 * size, 0, 0.10);
    fx(Wave, at, game::vec(0, 0, 0), size * 0.6f, size * 5.f, 0.8f, 0.6);
    if (slow()) stones /= 2;
    for (int i = 0; i < stones; ++i) {
        const float a = rnd() * 2 * kPi, v = 3.f + size * (0.8f + 1.6f * rnd());
        fx(Rock, at, game::vec(std::cos(a) * v * 0.7f, std::sin(a) * v * 0.7f, v * (0.9f + rnd())), size * (0.10f + 0.16f * rnd()), size * 0.10f, 1.f, 0.9 + 0.7 * rnd(), 9.8f);
    }
}
void light(Vector3 at, float range, float strength) { GRAPHICS::DRAW_LIGHT_WITH_RANGE(at, form().r, form().g, form().b, range, strength); }
void rumble(int ms, int strength, float camera) {
    PAD::SET_CONTROL_SHAKE(0, ms, strength);
    if (camera > 0.f) CAM::SHAKE_GAMEPLAY_CAM(0, camera);
}

// ---- who gets hit ----------------------------------------------------------------------------------------------------
// Never you, Jason or Lucia, your bodyguards, or someone the mission being played needs.
bool fair(const Ped& p) {
    if (!game::exists(p) || p == game::me() || p == game::basePed() || wardrobe::isStoryCharacter(p) || bodyguards::isBodyguard(toHandle(p))) return false;
    return game::spawnedByKerosene(p) || ENTITY::GET_ENTITY_POPULATION_TYPE(p) != 7;
}
struct Victim { Ped ped; double start; bool head; };
std::vector<Victim> g_victims;      // burning, then without a head, then fading away
struct Push { Entity e; Vector3 speed; double until; };
std::vector<Push> g_pushes;         // thrown: the speed is held a moment, or the game brakes it at once
void throwIt(const Entity& e, Vector3 speed) {
    for (Push& p : g_pushes) if (p.e == e) { p.speed = speed; p.until = g_now + 0.25; return; }
    if (g_pushes.size() < 24) g_pushes.push_back({e, speed, g_now + 0.25});
}
void strike(const Ped& p, Vector3 speed) {  // knocked out, so the body flies loose
    PED::SET_PED_CAN_RAGDOLL(p, TRUE);
    PED::APPLY_DAMAGE_TO_PED(p, 1000, 0, game::me(), FALSE, util::joaat("weapon_unarmed"));
    throwIt(p, speed);
}
void burn(const Ped& p, Vector3 speed) {
    for (const Victim& v : g_victims) if (v.ped == p) return;
    if (g_victims.size() >= 16) return strike(p, speed);
    FIRE::START_ENTITY_FIRE(p, 1.f, 0, 0);
    strike(p, speed);
    g_victims.push_back({p, g_now, false});
}
void victimsTick() {
    for (size_t i = 0; i < g_victims.size();) {
        Victim& v = g_victims[i];
        const double t = g_now - v.start;
        bool done = !game::exists(v.ped);
        if (!done) {
            const Vector3 at = game::coords(v.ped);
            if (t > 0.8 && !v.head) {
                v.head = true;
                PED::EXPLODE_PED_HEAD(v.ped, util::joaat("weapon_pistol"));
                burstFx(add(at, game::vec(0, 0, 0.5f)), 0.5f, 4);
            }
            if (t > 1.3) ENTITY::SET_ENTITY_ALPHA(v.ped, std::clamp(int(255.0 * (1.0 - (t - 1.3) / 1.2)), 0, 255), FALSE);
            if (t > 1.3 && rnd() < 0.25f) fx(Halo, add(at, game::vec(rnd() - .5f, rnd() - .5f, 0)), game::vec(0, 0, 1.6f), 0.35f, 0.05f, 0.8f, 0.7);
            if (t > 2.5) {
                FIRE::STOP_ENTITY_FIRE(v.ped, FALSE, FALSE);
                Entity e = v.ped;
                game::deleteEntity(e);
                done = true;
            }
        }
        if (done) g_victims.erase(g_victims.begin() + i);
        else ++i;
    }
    for (size_t i = 0; i < g_pushes.size();) {
        if (g_now > g_pushes[i].until || !game::exists(g_pushes[i].e)) { g_pushes.erase(g_pushes.begin() + i); continue; }
        ENTITY::SET_ENTITY_VELOCITY(g_pushes[i].e, g_pushes[i].speed);
        ++i;
    }
}
// Everyone and every vehicle around a point: burnt or only thrown.
void blast(Vector3 at, float radius, float speed, bool fire) {
    const Vector3 me = game::coords(game::me());
    const float reach = game::dist(me, at) + radius;
    for (const Ped& p : game::nearbyPeds(reach, 48)) {
        const Vector3 c = game::coords(p);
        if (!fair(p) || game::dist(c, at) > radius) continue;
        Vector3 v = toward(at, c);
        v = game::vec(v.x * speed, v.y * speed, speed * 0.45f);
        fire ? burn(p, v) : strike(p, v);
    }
    const Vehicle mine = game::vehicle();
    for (const Vehicle& c : game::nearbyVehicles(reach, 24)) {
        const Vector3 at2 = game::coords(c);
        if (c == mine || yacht::isTile(c) || game::dist(at2, at) > radius) continue;
        const Vector3 v = toward(at, at2);
        throwIt(c, game::vec(v.x * speed * 0.6f, v.y * speed * 0.6f, speed * 0.3f));
    }
}
bool ray(Vector3 from, Vector3 to, Vector3* at) {
    const int h = SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE(from, to, -1, game::me(), 7);
    alignas(16) uint64_t hit[2] = {}, end[2] = {}, normal[2] = {}, ent[2] = {};
    if (vh::invoke<uint32_t>(0xAEF704E212175383ull, h, hit, end, normal, ent, FALSE) != 2 || !(hit[0] & 0xFF)) return false;
    memcpy(at, end, sizeof(Vector3));
    return true;
}
Vector3 aimPoint(float far_) {
    const Vector3 from = CAM::GET_GAMEPLAY_CAM_COORD(), to = add(from, aimDir(), far_);
    Vector3 at;
    return ray(from, to, &at) ? at : to;
}
void explode(Vector3 at, float size) {  // never at your own feet
    static double s_last = -1;
    if (g_now - s_last < 0.10 && g_now >= s_last) return;  // one at a time: a pile of them in one frame is what stalls a card
    s_last = g_now;
    if (game::dist(at, game::coords(game::me())) > 5.f) FIRE::ADD_OWNED_EXPLOSION(game::me(), at, 0, size, TRUE, FALSE, 0.6f);
}
bool g_charging = false;             // the beam gathers in the right hand, then leaves from both
struct Soon { double at; std::function<void()> fn; };
std::vector<Soon> g_soon;            // what a movement does when it gets there
void soon(double wait, std::function<void()> fn) { if (g_soon.size() < 8) g_soon.push_back({g_now + wait, std::move(fn)}); }
void soonTick() {
    for (size_t i = 0; i < g_soon.size();) {
        if (g_now < g_soon[i].at) { ++i; continue; }
        const auto fn = std::move(g_soon[i].fn);
        g_soon.erase(g_soon.begin() + i);
        fn();
    }
}
struct Later { double at; Vector3 pos; float size; };
std::vector<Later> g_later;         // explosions still to come, spread over time
void later(double wait, Vector3 pos, float size) { if (g_later.size() < 16) g_later.push_back({g_now + wait, pos, size}); }
void laterTick() {
    for (size_t i = 0; i < g_later.size();) {
        if (g_now < g_later[i].at) { ++i; continue; }
        explode(g_later[i].pos, g_later[i].size);
        g_later.erase(g_later.begin() + i);
        return;
    }
}
Vector3 hands() { return g_charging ? gestures::hand(1, 0.16f) : gestures::hand(0, 0.20f); }  // where the movement has them
void faceAim() {
    const Vector3 d = aimDir();
    if (!game::vehicle().valid()) ENTITY::SET_ENTITY_HEADING(game::me(), std::atan2(-d.x, d.y));
}

// ---- the powers ------------------------------------------------------------------------------------------------------
enum class Ray { None, Charging, Firing } g_ray = Ray::None;
double g_rayStart = 0, g_rayEnd = 0, g_rayHit = 0, g_rayBoom = 0, g_autoFire = 0;
float g_rayPower = 0;
Vector3 g_rayTo{};
struct Orb { Vector3 from, to; double start, launch, land; float size; bool star, rock; };
std::vector<Orb> g_orbs;
double g_ready[6] = {};             // punch, dart, pulse, blink, black hole, meteors: when each can be used again
double g_formAt = 0;                // the transformation's burst
int g_formNext = 0;

bool canAct() {
    if (!g_on) { util::notify("Turn Aster on first"); return false; }
    const Ped me = game::me();
    return game::exists(me) && !PED::IS_PED_DEAD_OR_DYING(me, TRUE);
}
bool ready(int i, double pause) {
    if (g_now < g_ready[i]) return false;
    g_ready[i] = g_now + pause;
    return true;
}
void beamCharge(bool fromMenu) {
    if (!canAct() || g_ray != Ray::None) return;
    g_ray = Ray::Charging;
    g_rayStart = g_now;
    g_autoFire = fromMenu ? g_now + 1.5 : 0;
    g_charging = true;
    gestures::play("Charge");
    sound(Charge);
}
void beamFire() {
    g_rayPower = std::clamp(float(g_now - g_rayStart) / 2.f, 0.25f, 1.f) * form().power;
    g_ray = Ray::Firing;
    g_charging = false;
    gestures::play("Fire");
    g_rayStart = g_now;
    g_rayEnd = g_now + 1.0 + std::min(1.6f, g_rayPower);
    g_rayHit = g_rayBoom = 0;
    ++g_cut;
    sound(Beam);
    rumble(900, 255, 0.35f * g_rayPower);
    faceAim();
    burstFx(hands(), 1.0f, 6);
}
void beamTick() {
    if (g_ray == Ray::Charging) {
        if (g_autoFire > 0 ? g_now >= g_autoFire : !ui::padComboHeld(kBeam)) beamFire();
        else light(hands(), 7.f, 6.f + 10.f * float(std::min(2.0, g_now - g_rayStart)));
        return;
    }
    if (g_ray != Ray::Firing) return;
    if (g_now >= g_rayEnd) { g_ray = Ray::None; gestures::stop("Fire"); return; }
    const Vector3 from = hands();
    g_rayTo = aimPoint(140.f);
    faceAim();
    const Vector3 d = toward(from, g_rayTo);
    const float length = game::dist(from, g_rayTo);
    light(from, 10.f, 20.f);
    light(g_rayTo, 16.f, 26.f);
    light(lerp(from, g_rayTo, 0.4f), 12.f, 14.f);
    if (g_now >= g_rayHit) {
        g_rayHit = g_now + 0.12;
        const float wide = 1.0f + 0.7f * g_rayPower;
        for (const Ped& p : game::nearbyPeds(length + 3.f, 48)) {
            const Vector3 c = game::coords(p);
            const float along = dot(game::vec(c.x - from.x, c.y - from.y, c.z - from.z), d);
            if (along < 0.5f || along > length + 2.f || game::dist(c, add(from, d, along)) > wide || !fair(p)) continue;
            burn(p, game::vec(d.x * 26.f, d.y * 26.f, 5.f));
        }
    }
    if (g_now >= g_rayBoom) {
        g_rayBoom = g_now + 0.38;
        explode(g_rayTo, 0.7f * g_rayPower);
        burstFx(g_rayTo, 1.4f * g_rayPower, 3);
        fireball(g_rayTo, 1.6f * g_rayPower, 4);
    }
}
void punchLands();
void punch() {  // one fist, then the other
    if (!canAct() || !ready(0, 0.40)) return;
    static bool s_left = false;
    s_left = !s_left;
    gestures::play("Punch", s_left);
    soon(0.12, punchLands);
}
void punchLands() {
    const Ped me = game::me();
    if (!game::exists(me)) return;
    const Vector3 at = game::coords(me), d = ENTITY::GET_ENTITY_FORWARD_VECTOR(me);
    const float speed = 34.f * form().power;
    Entity best;
    float nearest = 5.f;
    bool ped = false;
    auto consider = [&](const Entity& e, bool isPed) {
        const Vector3 c = game::coords(e), w = toward(at, c);
        const float r = game::dist(at, c);
        if (r < nearest && w.x * d.x + w.y * d.y > 0.35f) { nearest = r; best = e; ped = isPed; }
    };
    for (const Ped& p : game::nearbyPeds(4.f, 16)) if (fair(p)) consider(p, true);
    if (!best.valid()) for (const Vehicle& v : game::nearbyVehicles(5.f, 8)) if (!(v == game::vehicle()) && !yacht::isTile(v)) consider(v, false);
    const Vector3 fist = game::offset(me, 0.15f, 0.9f, 0.35f);
    sound(Punch);
    burstFx(fist, 0.8f, 6);
    rumble(220, 230, 0.25f);
    if (!best.valid()) return;
    burstFx(game::coords(best), 1.5f, 10);
    fx(Wave, add(at, game::vec(0, 0, -0.9f)), game::vec(0, 0, 0), 0.5f, 5.f, 0.7f, 0.45);
    const Vector3 v = game::vec(d.x * speed, d.y * speed, speed * 0.38f);
    if (ped) {
        Ped p;
        p.a = best.a;
        p.b = best.b;
        strike(p, v);
    } else throwIt(best, game::vec(v.x * 0.7f, v.y * 0.7f, v.z * 0.7f));
}
void orb(Vector3 from, Vector3 to, double wait, float speed, float size, bool star, bool rock = false) {
    if (g_orbs.size() >= 12) return;
    g_orbs.push_back({from, to, g_now, g_now + wait, g_now + wait + std::max(0.15f, game::dist(from, to) / speed), size, star, rock});
}
void dart() {
    if (!canAct() || !ready(1, 0.25)) return;
    const Ped t = game::recentAimedPed(0.6);
    faceAim();
    static bool s_left = false;
    s_left = !s_left;
    gestures::play("Flick", s_left);
    const Vector3 to = fair(t) ? game::coords(t) : aimPoint(120.f);
    const int side = s_left ? -1 : 1;
    soon(0.09, [to, side] { orb(gestures::hand(side, 0.2f), to, 0, 85.f, 0.55f, false); sound(Dart); });
    rumble(90, 140, 0.f);
}
void star() {
    if (!canAct()) return;
    for (const Orb& o : g_orbs) if (o.star) return;
    orb(add(game::coords(game::me()), game::vec(0, 0, 5.f)), aimPoint(140.f), 1.6, 45.f, 2.6f * std::sqrt(form().power), true);
    gestures::play("Raise");
    soon(1.5, [] { gestures::play("Throw"); });
    sound(Charge);
}
void pulse() {
    if (!canAct() || !ready(2, 1.2)) return;
    gestures::play("Pulse");
    soon(0.22, [] {
    const Vector3 at = game::coords(game::me());
    blast(at, 9.f + 3.f * form().power, 24.f * form().power, false);
    burstFx(at, 3.f + form().power, 12);
    const Vector3 ground = add(at, game::vec(0, 0, -0.9f));
    for (int i = 0; i < 3; ++i) fx(Wave, ground, game::vec(0, 0, 0), 1.f, 16.f + 7.f * form().power, 0.95f - 0.2f * i, 0.55 + 0.1 * i, 0, 0.09 * i);
    for (int i = 0; i < (slow() ? 6 : 14); ++i) {  // the ground breaks around you
        const float a = i * 2.4f, v = 5.f + 5.f * rnd();
        fx(Rock, add(ground, game::vec(std::cos(a) * 1.4f, std::sin(a) * 1.4f, 0)), game::vec(std::cos(a) * v, std::sin(a) * v, 4.f + 4.f * rnd()), 0.22f + 0.3f * rnd(), 0.15f, 1.f, 1.1, 9.8f);
    }
    sound(Pulse);
    rumble(400, 255, 0.45f);
    });
}
void blink() {
    if (!canAct() || !ready(3, 0.5) || game::vehicle().valid()) return;
    const Vector3 from = game::coords(game::me()), d = aimDir();
    Vector3 to = add(from, d, 18.f), hit;
    if (ray(from, to, &hit)) to = add(hit, d, -1.2f);  // stop short of the wall
    float gz = 0.f;
    if (game::groundZ(add(to, game::vec(0, 0, 1.5f)), &gz) && to.z < gz + 1.f) to.z = gz + 1.f;
    burstFx(from, 0.9f, 5);
    for (int i = 1; i < 6; ++i) fx(Halo, lerp(from, to, i / 6.f), game::vec(0, 0, 0), 1.3f, 0.1f, 0.7f, 0.25 + 0.05 * i);  // the way you went
    gestures::play("Blink");
    ENTITY::SET_ENTITY_COORDS_NO_OFFSET(game::me(), to, FALSE, FALSE, FALSE, 0.f);
    burstFx(to, 0.9f, 5);
    sound(Blink);
}
void orbsTick() {
    for (size_t i = 0; i < g_orbs.size();) {
        const Orb o = g_orbs[i];
        if (g_now < o.land) {
            const float t = g_now <= o.launch ? 0.f : float((g_now - o.launch) / (o.land - o.launch));
            light(lerp(o.from, o.to, t), o.star ? 24.f : 7.f, o.star ? 26.f : 12.f);
            ++i;
            continue;
        }
        g_orbs.erase(g_orbs.begin() + i);
        if (o.star) {
            ++g_cut;
            blast(o.to, 13.f * std::sqrt(form().power), 30.f, true);
            explode(o.to, 2.f);
            for (int k = 0; k < 4; ++k) later(0.14 * (k + 1), add(o.to, game::vec(std::cos(k * kPi / 2) * 6.f, std::sin(k * kPi / 2) * 6.f, 0.5f)), 1.2f);
            burstFx(o.to, 7.f, 14);
            fireball(o.to, 6.f, 12);
            sound(Impact);
            rumble(900, 255, 0.8f);
        } else {
            blast(o.to, 2.2f, 20.f * form().power, true);
            explode(o.to, 0.4f * form().power);
            burstFx(o.to, 1.2f, 5);
            fireball(o.to, o.rock ? 3.2f : 1.2f, o.rock ? 7 : 3);
            sound(Punch);
        }
    }
}

// ---- black hole and meteors -------------------------------------------------------------------------------------------
struct Hole { bool on = false; Vector3 at{}; double end = 0, pull = 0; } g_hole;
void hole() {
    if (!canAct() || g_hole.on || !ready(4, 5.0)) return;
    g_hole = {true, add(aimPoint(45.f), game::vec(0, 0, 2.5f)), g_now + 2.8, 0};
    gestures::play("Grip");
    sound(Charge);
    rumble(2500, 120, 0.15f);
}
void holeTick() {
    if (!g_hole.on) return;
    light(g_hole.at, 14.f, 12.f);
    if (g_now >= g_hole.end) {
        g_hole.on = false;
        gestures::play("Crush");
        fireball(g_hole.at, 4.f, 10);
        ++g_cut;
        blast(g_hole.at, 8.f, 28.f * form().power, true);
        explode(g_hole.at, 1.5f);
        burstFx(g_hole.at, 5.f, 14);
        sound(Impact);
        rumble(500, 255, 0.6f);
        return;
    }
    if (g_now < g_hole.pull) return;
    g_hole.pull = g_now + 0.2;
    const float reach = game::dist(game::coords(game::me()), g_hole.at) + 18.f;
    auto draw_ = [](const Entity& e) {
        const Vector3 c = game::coords(e), v = toward(c, g_hole.at);
        const float k = std::min(14.f, game::dist(c, g_hole.at) * 2.5f);
        throwIt(e, game::vec(v.x * k, v.y * k, v.z * k + 1.f));
    };
    for (const Ped& p : game::nearbyPeds(reach, 32)) {
        if (!fair(p) || game::dist(game::coords(p), g_hole.at) > 18.f) continue;
        if (!PED::IS_PED_DEAD_OR_DYING(p, TRUE)) strike(p, game::vec(0, 0, 3.f));
        draw_(p);
    }
    for (const Vehicle& v : game::nearbyVehicles(reach, 12))
        if (!(v == game::vehicle()) && !yacht::isTile(v) && game::dist(game::coords(v), g_hole.at) < 18.f) draw_(v);
}
void rain() {
    if (!canAct() || !ready(5, 4.0)) return;
    const Vector3 at = aimPoint(120.f);
    for (int i = 0; i < 8; ++i) {
        const float a = rnd() * 2 * kPi, r = 14.f * std::sqrt(rnd());
        const Vector3 to = add(at, game::vec(std::cos(a) * r, std::sin(a) * r, 0));
        orb(add(to, game::vec(-18.f + rnd() * 8.f, 10.f, 60.f)), to, 0.80 + 0.28 * i, 70.f, 2.6f, false, true);
    }
    gestures::play("Rain");
    sound(Charge);
}

// ---- colliding worlds: up into the sky, two planets of your choice, one explosion, and gently back down ---------------
enum class Sky { None, Rise, Choose, Collide, After, Down } g_sky = Sky::None;
double g_skyAt = 0;                 // when the phase began
Vector3 g_ground{}, g_middle{}, g_side{};
float g_height = 0;
int g_worldA = 0, g_worldB = 1;
bool g_heldL = false, g_heldR = false;
double g_flash = -10;
constexpr double kRise = 2.4, kChoose = 12.0, kCollide = 2.4, kAfter = 4.2, kDown = 2.6, kPiecesLast = 7.0;
constexpr float kBig = 17.f;         // a planet's radius, metres
struct Piece { int world, k; Vector3 at, speed; float radius, spin, turn; };
std::vector<Piece> g_pieces;         // what is left of them, from g_flash on
void breakWorlds();

void skyPhase(Sky s) { g_sky = s; g_skyAt = g_now; }
void place(float up) { ENTITY::SET_ENTITY_COORDS_NO_OFFSET(game::me(), add(g_ground, game::vec(0, 0, up)), FALSE, FALSE, FALSE, 0.f); }
void protect(bool on);
void skyEnd() {  // always leaves you free, on the ground you left
    if (g_sky == Sky::None) return;
    g_sky = Sky::None;
    gestures::stop();
    if (!game::exists(game::me())) return;
    place(0.05f);
    if (!player::state().freeze) ENTITY::FREEZE_ENTITY_POSITION(game::me(), FALSE);
    if (!g_tough || !g_on) protect(false);
}
void worlds() {
    if (!canAct() || g_sky != Sky::None || g_ray != Ray::None || g_formAt > 0) return;
    if (game::vehicle().valid()) return util::notify("Get out of the vehicle first");
    g_ground = game::coords(game::me());
    Vector3 roof;
    g_height = 34.f;
    if (ray(add(g_ground, game::vec(0, 0, 1.2f)), add(g_ground, game::vec(0, 0, 40.f)), &roof)) g_height = roof.z - g_ground.z - 4.f;
    if (g_height < 12.f) return util::notify("Go outside: Aster needs the open sky");
    const Vector3 d = aimDir();
    const float l = std::max(0.05f, std::sqrt(d.x * d.x + d.y * d.y));
    const Vector3 ahead = game::vec(d.x / l, d.y / l, 0);
    g_side = game::vec(ahead.y, -ahead.x, 0);
    g_middle = add(add(g_ground, ahead, 95.f), game::vec(0, 0, g_height + 16.f));
    ENTITY::SET_ENTITY_HEADING(game::me(), std::atan2(-ahead.x, ahead.y));
    ENTITY::FREEZE_ENTITY_POSITION(game::me(), TRUE);
    protect(true);
    g_heldL = g_heldR = true;
    want(g_worldA, false);
    want(g_worldB, false);
    pic("fault");
    gestures::play("Rise");
    skyPhase(Sky::Rise);
    sound(Burst);
    sound(Charge);
    rumble(2200, 150, 0.2f);
    blast(g_ground, 7.f, 14.f, false);
    burstFx(g_ground, 3.f, 10);
}
Vector3 worldAt(int side) {  // -1 left, +1 right
    float apart = 40.f;
    const float t = float(g_now - g_skyAt);
    if (g_sky == Sky::Collide) { const float u = std::min(1.f, t / float(kCollide)); apart = 40.f - (40.f - kBig * 0.86f) * u * u * u; }
    return add(g_middle, g_side, apart * side);
}
void worldsTick() {
    if (g_sky == Sky::None) return;
    const double t = g_now - g_skyAt;
    const float bob = 0.35f * std::sin(float(std::fmod(g_now, 1000.0)) * 1.8f);
    light(add(g_ground, game::vec(0, 0, g_height)), 16.f, 14.f);
    switch (g_sky) {
    case Sky::Rise: {
        const float u = float(std::min(1.0, t / kRise));
        place(g_height * u * u * (3.f - 2.f * u) + bob * u);
        if (t >= kRise) { skyPhase(Sky::Choose); gestures::play("Palms"); }
        break;
    }
    case Sky::Choose: {
        place(g_height + bob);
        const bool open = ui::isOpen(), l = !open && ui::padHeld(kLB), r = !open && ui::padHeld(kRB);
        if (l && !g_heldL) { g_worldA = (g_worldA + 1) % kWorldCount; want(g_worldA, false); sound(Blink); }
        if (r && !g_heldR) { g_worldB = (g_worldB + 1) % kWorldCount; want(g_worldB, false); sound(Blink); }
        g_heldL = l;
        g_heldR = r;
        if ((t > 0.6 && !open && ui::padHeld(ui::kPadRT)) || t >= kChoose) {
            skyPhase(Sky::Collide);
            want(g_worldA, true);
            want(g_worldB, true);
            gestures::play("Clap");
            ++g_cut;
            sound(Beam);
            rumble(1900, 200, 0.4f);
        }
        break;
    }
    case Sky::Collide:
        place(g_height + bob);
        if (t >= kCollide) {
            skyPhase(Sky::After);
            g_flash = g_now;
            breakWorlds();
            gestures::play("Fling");
            burstFx(g_middle, 34.f, 24);
            fx(Ring, g_middle, game::vec(0, 0, 0), 10.f, 150.f, 1.f, 1.6);
            fx(Dark, g_middle, game::vec(0, 0, 0), 60.f, 6.f, 0.9f, 1.2);
            sound(Collapse);
            rumble(2500, 255, 1.0f);
            MISC::FORCE_LIGHTNING_FLASH();
            blast(add(g_ground, game::vec(0, 0, 0.5f)), 45.f, 30.f, true);
            for (int i = 0; i < 6; ++i) {
                const float a = i * kPi / 3.f;
                Vector3 p = add(g_ground, game::vec(std::cos(a) * 26.f, std::sin(a) * 26.f, 3.f));
                float gz;
                if (game::groundZ(p, &gz)) p.z = gz + 0.5f;
                orb(add(g_middle, game::vec(std::cos(a) * 8.f, std::sin(a) * 8.f, 0)), p, 0.5 + 0.35 * i, 60.f, 3.4f, false, true);  // burning stones of the two worlds
            }
        }
        break;
    case Sky::After:
        place(g_height + bob);
        if (t >= kAfter) skyPhase(Sky::Down);
        break;
    case Sky::Down: {
        const float u = float(std::min(1.0, t / kDown));
        place(g_height * (1.f - u * u * (3.f - 2.f * u)));
        if (t >= kDown) skyEnd();
        break;
    }
    default: break;
    }
}
// Both planets in twelve pieces each: every one leaves from its own place in the ball, outward and away from the shock.
void breakWorlds() {
    g_pieces.clear();
    const Vector3 up = game::vec(0, 0, 1), ahead = game::vec(-g_side.y, g_side.x, 0);
    for (int side : {-1, 1}) {
        const int w = side < 0 ? g_worldA : g_worldB;
        const Vector3 centre = add(g_middle, g_side, kBig * 0.86f * side);
        for (int k = 0; k < kPieces; ++k) {
            const float* c = kPieceAt[w][k];
            const Vector3 out = add(add(game::vec(g_side.x * c[0], g_side.y * c[0], 0), ahead, c[1]), up, c[2]);
            const float v = 9.f + 10.f * rnd();
            Vector3 speed = add(add(game::vec(out.x * v, out.y * v, out.z * v), g_side, side * (4.f + 7.f * rnd())), up, 2.f + 5.f * rnd());
            g_pieces.push_back({w, k, add(centre, out, kBig), speed, c[3] * kBig, rnd() * 6.f, (1.2f + 2.4f * rnd()) * (rnd() < 0.5f ? -1.f : 1.f)});
        }
    }
    for (int i = 0; i < (slow() ? 5 : 11); ++i) {  // the fire between them, not all at once
        const float a = i * 2.4f, d = kBig * 0.7f * std::sqrt(i / 11.f);
        fx(Boom, add(add(g_middle, g_side, std::cos(a) * d * 0.5f), up, std::sin(a) * d), game::vec(0, 0, 1.5f), 14.f, 34.f + 10.f * rnd(), 0.95f, 2.0 + 1.2 * rnd(), 0, 0.10 * i);
    }
    for (int i = 0; i < (slow() ? 8 : 22); ++i) {
        const float a = rnd() * 2 * kPi, v = 16.f + 26.f * rnd();
        fx(Rock, g_middle, add(add(game::vec(0, 0, 0), g_side, std::cos(a) * v), up, std::sin(a) * v), 1.2f + 2.6f * rnd(), 1.f, 1.f, 2.4 + 1.8 * rnd(), 5.f);
    }
}
void planet(int w, Vector3 at, float grow, float turning, float opacity) {
    const float fit = w == 3 ? 3.84f : 2.2f, k = std::fmod(turning, float(kTurnFrames)), m = k - std::floor(k), size = kBig * fit * grow;
    put(pic(util::fmt("world%d_%02d", w, int(k))), at, size, opacity);
    if (m > 0.05f) put(pic(util::fmt("world%d_%02d", w, (int(k) + 1) % kTurnFrames)), at, size, opacity * m);
}
void piecesDraw() {
    const float t = float(g_now - g_flash);
    if (g_pieces.empty()) return;
    if (t < 0.f || t > float(kPiecesLast)) { g_pieces.clear(); return; }
    // Fast at first, then drifting (the shock spends itself), then pulled down. The furthest are drawn first.
    const float gone = 2.2f * (1.f - std::exp(-t / 2.2f)) * 1.35f, drop = 0.9f * t * t, seen = std::min(1.f, (float(kPiecesLast) - t) * 0.8f);
    struct Shown { const Piece* p; Vector3 at; float far_; };
    std::vector<Shown> list;
    for (const Piece& p : g_pieces) {
        Vector3 at = add(p.at, p.speed, gone);
        at.z -= drop;
        list.push_back({&p, at, game::dist(at, g_view.at)});
    }
    std::sort(list.begin(), list.end(), [](const Shown& a, const Shown& b) { return a.far_ > b.far_; });
    for (const Shown& s : list) {
        const Piece& p = *s.p;
        if (!slow() || p.k % 2) put(boomPic(4), add(s.at, p.speed, -0.10f), p.radius * 2.4f, 0.55f * seen * std::max(0.f, 1.f - t / 3.f));  // the fire it trails
        float k = std::fmod(p.spin + p.turn * t, float(kPieceFrames));
        if (k < 0) k += kPieceFrames;
        const float m = k - std::floor(k), size = p.radius * 2.1f / 0.98f;
        put(piecePic(p.world, p.k, k), s.at, size, seen);
        if (m > 0.35f) put(piecePic(p.world, p.k, float((int(k) + 1) % kPieceFrames)), s.at, size, seen * (m - 0.35f) * 1.5f);
    }
}
void worldsDraw(float t) {
    if (g_sky == Sky::None && g_pieces.empty()) return;
    piecesDraw();
    if (g_sky == Sky::Choose || g_sky == Sky::Collide || (g_sky == Sky::Rise && g_now - g_skyAt > 1.0)) {
        const float grow = g_sky == Sky::Rise ? float((g_now - g_skyAt - 1.0) / (kRise - 1.0)) : 1.f;
        const float u = g_sky == Sky::Collide ? std::min(1.f, float((g_now - g_skyAt) / kCollide)) : 0.f;
        for (int side : {-1, 1}) {
            Vector3 at = worldAt(side);
            if (u > 0.7f) at = add(at, game::vec(rnd() - .5f, rnd() - .5f, rnd() - .5f), (u - 0.7f) * 2.5f);  // they shake as they meet
            glow(Halo, at, kBig * 3.1f * grow, 0.40f);
            planet(side < 0 ? g_worldA : g_worldB, at, grow, t * 0.9f * (side < 0 ? 1.f : 0.8f) + 3.f * (side + 1), 1.f);
            if (u > 0.45f) put(pic("fault"), at, kBig * 2.2f, (u - 0.45f) * 1.8f * (0.85f + 0.15f * std::sin(t * 40.f + side)));
        }
        if (g_sky == Sky::Collide) {
            glow(Spark, g_middle, 10.f + 60.f * u * u, u);
            for (int i = 0; i < (slow() ? 6 : 14); ++i) {  // light and stones drawn in between them
                const float k = std::fmod(t * 1.3f + i / 14.f, 1.f), a = i * 2.4f;
                const Vector3 at = add(add(g_middle, g_side, std::cos(a) * 40.f * (1 - k)), game::vec(0, 0, std::sin(a) * 34.f * (1 - k)));
                if (i % 2) glow(Halo, at, 3.f, k);
                else put(rockPic(i + t * 9.f), at, 2.4f, k);
            }
            if (u > 0.8f) for (int i = 0; i < 4; ++i) put(boomPic(1 + i), add(g_middle, game::vec(0, 0, (i - 1.5f) * 5.f)), 16.f * (u - 0.8f) * 5.f, 0.9f);  // where they touch
        }
    }
    const double since = g_now - g_flash;
    if (since >= 0 && since < 0.7) ui::rect(0, 0, 1, 1, 0xFFFFFF00u | uint32_t(190.0 * (1.0 - since / 0.7)));
    if (g_sky == Sky::Choose && !ui::isOpen() && !ui::hidden()) {
        static double s_at = -1;
        static std::string s_line;
        if (g_now - s_at > 0.2 || g_now < s_at) {
            s_at = g_now;
            s_line = util::fmt(i18n::tr("L1: %s     R1: %s     R2: collide them").c_str(), kWorldNames[g_worldA], kWorldNames[g_worldB]);
        }
        const float w = 0.62f / ui::winAspect(), h = 0.040f;
        ui::rect(0.5f - w * 0.5f, 0.85f, w, h, 0x0A0713C8);
        ui::text(s_line, 0.5f, 0.85f + h * 0.54f, 0.018f, 0xFFFFFFFF, 1);
    }
}

// ---- the armour and its forms ----------------------------------------------------------------------------------------
void wear() {
    const std::string j = util::fmt("zenix-aster-%s", form().file), l = j + "-lucia";
    if (game::lead() < 0) return util::notify("Aster's armour is made for Jason and Lucia. The powers work anyway.");
    if (!meshhost::ready({util::toWide(j + ".glb"), util::toWide(j + ".tex"), util::toWide(l + ".glb"), util::toWide(l + ".tex")}) ||
        !meshhost::set({{"enabled", "true"}, {"native_mesh", "true"}, {"remember", "false"},
                        {"rules", "\"jason->glb:" + j + ".glb, lucia->glb:" + l + ".glb\""}}))
        return util::notify("Aster's 3D armour isn't installed. The powers work anyway.");
    util::log("aster: armour %s", j.c_str());
}
void transform(int to) {
    if (!canAct() || g_formAt > 0 || g_sky != Sky::None) return;
    g_formNext = to;
    g_formAt = g_now + 1.4;
    gestures::play("Gather");
    sound(Charge);
    rumble(1300, 160, 0.2f);
}
void formTick() {
    if (g_formAt <= 0) return;
    const Vector3 at = game::coords(game::me());
    light(at, 14.f, 20.f);
    if (rnd() < 0.3f) fx(Spark, add(at, game::vec(rnd() * 2 - 1, rnd() * 2 - 1, -0.8f)), game::vec(0, 0, 4.f), 0.5f, 0.05f, 1.f, 0.5);
    if (g_now < g_formAt) return;
    g_formAt = 0;
    g_form = g_formNext;
    ++g_cut;
    wear();
    gestures::play("Burst");
    blast(at, 7.f, 14.f, false);
    burstFx(at, 4.f, 14);
    for (int i = 0; i < 3; ++i) fx(Wave, add(at, game::vec(0, 0, -0.9f)), game::vec(0, 0, 0), 0.6f, 11.f, 0.9f - 0.2f * i, 0.6, 0, 0.12 * i);
    for (int i = 0; i < (slow() ? 5 : 10); ++i) { const float a = i * 2.4f; fx(Rock, add(at, game::vec(std::cos(a), std::sin(a), -0.8f)), game::vec(std::cos(a) * 4.f, std::sin(a) * 4.f, 5.f + 3.f * rnd()), 0.25f, 0.15f, 1.f, 1.2, 9.8f); }
    sound(Burst);
    rumble(500, 255, 0.6f);
    util::notify(i18n::tr("Aster: %s").c_str(), i18n::tr(form().label).c_str());
}
void protect(bool on) {
    const Ped me = game::me();
    if (game::exists(me) && !player::state().god) ENTITY::SET_ENTITY_INVINCIBLE(me, on ? TRUE : FALSE);
}
void switched() {
    ++g_cut;
    g_ray = Ray::None;
    g_charging = false;
    g_soon.clear();
    g_orbs.clear();
    g_later.clear();
    g_hole.on = false;
    gestures::stop();
    skyEnd();
    g_formAt = 0;
    if (g_on) {
        g_form = 0;
        wear();
        gestures::play("Burst");
        for (int f = 0; f < kBoomFrames; ++f) boomPic(f);
        for (int f = 0; f < kPlasmaFrames; ++f) plasmaPic(float(f));
        for (int f = 0; f < kRockFrames; ++f) rockPic(float(f));
        sound(Burst);
        burstFx(game::coords(game::me()), 3.f, 12);
        util::notify("You are Aster. Close the menu to use the powers on the pad");
    } else {
        protect(false);
        meshhost::set({{"enabled", "false"}});
    }
    util::log("aster: %s", g_on ? "on" : "off");
}
}  // namespace

int buildMenu() {
    const int id = ui::create("Aster", "aster");
    auto pad = [](int combo) { return [combo] { return ui::padComboName(combo); }; };
    ui::get(id)
        .toggle("Become Aster", &g_on, "Zenix's own armoured energy fighter. Jason and Lucia wear the 3D armour, in a few seconds; the powers work for "
                                      "anyone. Off: your clothes come back.", [] { switched(); }).noSave().markNew("1.31.0")
        .action("Transform", "The next form: Calm, Nova, then Eclipse. Each one is stronger and changes the armour and the energy.",
                [] { transform((g_form + 1) % 3); }).val(pad(kNextForm))
        .info("Form", "", [] { return i18n::tr(form().label); })
        .action("Stellar Beam", "Hold to charge, let go to fire. Whoever it touches burns, loses their head and fades away.",
                [] { beamCharge(true); }).val(pad(kBeam))
        .action("Comet Punch", "The person or vehicle in front of you flies far away.", [] { punch(); }).val(pad(kPunch))
        .action("Light Dart", "A quick shot at whoever you aim at.", [] { dart(); }).val(pad(kDart))
        .action("Shockwave", "Everyone and every vehicle around you is thrown back.", [] { pulse(); }).val(pad(kPulse))
        .action("Blink", "You reappear up to 18 m away, where you look.", [] { blink(); }).val(pad(kBlink))
        .action("Falling Star", "A huge ball of light grows above you, then falls where you aim.", [] { star(); }).val(pad(kStar))
        .action("Black Hole", "It pulls in everyone and every vehicle around it, then bursts.", [] { hole(); }).val(pad(kHole)).markNew("1.31.0")
        .action("Meteor Shower", "Eight meteors fall around the place you aim at.", [] { rain(); }).val(pad(kRain)).markNew("1.31.0")
        .action("Colliding Worlds", "You rise into the sky and two planets appear. L1 and R1 change them, R2 makes them collide. Outdoors only.",
                [] { worlds(); }).val(pad(kWorlds)).markNew("1.31.0")
        .toggle("Black Aura", &g_dark, "Your aura is black, with sparks of your form's colour.").markNew("1.31.0")
        .toggle("Aura", &g_aura, "The energy around you. Off is lighter for the game.")
        .toggle("Unbreakable Armour", &g_tough, "Nothing hurts you while you're Aster.", [] { if (g_on && !g_tough) protect(false); })
        .integer("Power Volume", &g_volume, 0, 100, 5, "%d%%", "The sound of the powers.");
    return id;
}

void tick(double now) {
    if (now > g_now && now - g_now < 0.5) g_frame += (float(now - g_now) - g_frame) * 0.05f;
    g_now = now;
    picturesTick();
    victimsTick();  // to the end, even once Aster is off
    if (!g_on) return;
    const Ped me = game::me();
    if (!game::exists(me) || PED::IS_PED_DEAD_OR_DYING(me, TRUE)) {
        ++g_cut;
        g_ray = Ray::None;
        g_charging = false;
        g_soon.clear();
        gestures::stop();
        g_orbs.clear();
        g_later.clear();
        g_hole.on = false;
        g_formAt = 0;
        if (g_sky != Sky::None) {
            g_sky = Sky::None;
            if (game::exists(me)) ENTITY::FREEZE_ENTITY_POSITION(me, FALSE);
        }
        return;
    }
    if (g_tough) protect(true);
    if (!ui::isOpen() && g_sky == Sky::None) {
        if (ui::padComboPressed(kWorlds)) worlds();
        else if (ui::padComboPressed(kHole)) hole();
        else if (ui::padComboPressed(kRain)) rain();
        else if (ui::padComboPressed(kBeam)) beamCharge(false);
        else if (ui::padComboPressed(kStar)) star();
        else if (ui::padComboPressed(kPunch)) punch();
        else if (ui::padComboPressed(kDart)) dart();
        else if (ui::padComboPressed(kPulse)) pulse();
        else if (ui::padComboPressed(kBlink)) blink();
        else if (ui::padComboPressed(kNextForm)) transform((g_form + 1) % 3);
    }
    soonTick();
    beamTick();
    orbsTick();
    laterTick();
    holeTick();
    worldsTick();
    formTick();
}

void draw() {
    if (!g_on && g_fx.empty() && g_pieces.empty()) return;
    look();
    g_left = slow() ? 70 : g_pieces.empty() ? 120 : 170;
    const float t = float(std::fmod(g_now, 1000.0));
    worldsDraw(t);
    if (g_on && game::exists(game::me())) {
        const Vector3 at = game::coords(game::me());
        const bool strong = g_formAt > 0 || g_ray != Ray::None || g_sky != Sky::None;
        if (g_aura || strong) {
            // Flames that leave your body clear (tools/models/aura.py), two frames melted together, and sparks going up.
            const char* kind = g_dark || g_sky != Sky::None ? "aurad" : "aura";
            const float k = std::fmod(t * (strong ? 15.f : 9.f), 8.f), m = k - std::floor(k), tall = strong ? 4.3f : 3.1f;
            const Vector3 mid = add(at, game::vec(0, 0, -0.98f + tall * 0.48f));
            const float see = strong ? 0.95f : 0.62f;
            put(pic(util::fmt("%s_%s_%d", kind, form().file, int(k) & 7)), mid, tall, see);
            put(pic(util::fmt("%s_%s_%d", kind, form().file, (int(k) + 1) & 7)), mid, tall, see * m);
            for (int i = 0; i < (slow() ? 3 : strong ? 12 : 5); ++i) {
                const float phase = std::fmod(t * (strong ? 1.6f : 0.6f) + i * 0.618f, 1.f), a = i * 2.4f + t * 0.9f;
                glow(Spark, add(at, game::vec(std::cos(a) * 0.62f, std::sin(a) * 0.62f, -0.9f + 2.5f * phase)), (strong ? 0.42f : 0.24f) * (1.1f - phase), 0.9f * (1.f - phase));
            }
        }
        if (g_ray == Ray::Charging) {
            const float c = std::min(1.f, float(g_now - g_rayStart) / 2.f), beat = 1.f + 0.12f * std::sin(t * 38.f);
            glow(Halo, hands(), (0.5f + 1.5f * c) * beat, 0.8f);
            put(plasmaPic(t * 14.f), hands(), (0.18f + 0.50f * c) * beat, 1.f);
            glow(Spark, hands(), (0.6f + 1.3f * c) * beat, 0.7f);
            for (int i = 0; i < (slow() ? 4 : 9); ++i) {  // light drawn into the hand
                const float k = 1.f - std::fmod(t * 1.7f + i / 9.f, 1.f), a = i * 2.4f + t * 3.f;
                glow(Spark, add(hands(), game::vec(std::cos(a) * 1.6f * k, std::sin(a) * 1.6f * k, std::sin(a * 1.7f) * 1.2f * k)), 0.30f * k + 0.05f, 1.f - k);
            }
            const float in = 1.f - std::fmod(t * 2.5f, 1.f);
            glow(Ring, hands(), 0.3f + 2.2f * in, 0.6f * (1.f - in));
        } else if (g_ray == Ray::Firing) {
            const Vector3 from = hands();
            const float fade = std::min(1.f, float(g_rayEnd - g_now) * 4.f), wide = (1.0f + 0.55f * g_rayPower) * fade;
            const int n = slow() ? 20 : 34;
            for (int i = 0; i < n; ++i) {  // closer together near you, where they look bigger
                const float u = float(i) / float(n - 1);
                glow(Halo, lerp(from, g_rayTo, u * u), wide * (1.f + 0.16f * std::sin(t * 50.f - i * 1.7f)), 0.85f);
            }
            for (int i = 0; i < 6; ++i) {
                const float u = std::fmod(t * 3.f + i / 6.f, 1.f);
                glow(Ring, lerp(from, g_rayTo, u * u), wide * 1.7f, 0.55f * (1.f - u));
            }
            const Vector3 d = toward(from, g_rayTo), side = game::vec(d.y, -d.x, 0);
            const float length = game::dist(from, g_rayTo);
            for (int i = 0; i < (slow() ? 6 : 16); ++i) {  // two threads of light winding around it
                const float u = std::fmod(t * 1.4f + i / 16.f, 1.f), a = u * 22.f - t * 9.f + (i & 1 ? kPi : 0.f), w = wide * 0.75f;
                glow(Spark, add(add(add(from, d, length * u * u), side, std::cos(a) * w), game::vec(0, 0, std::sin(a) * w)), 0.45f * wide, 1.f - u);
            }
            put(plasmaPic(t * 18.f), from, wide * 0.55f, 1.f);
            glow(Spark, from, wide * 1.5f, 1.f);
            put(plasmaPic(t * 18.f + 3.f), g_rayTo, wide * 1.9f, 0.9f);
            glow(Halo, g_rayTo, wide * 3.6f, 0.9f);
        }
    }
    if (g_hole.on) {
        const float beat = 1.f + 0.08f * std::sin(t * 22.f);
        glow(Halo, g_hole.at, 9.f * beat, 0.7f);
        glow(Dark, g_hole.at, 6.5f, 1.f);
        glow(Dark, g_hole.at, 4.5f * beat, 1.f);
        for (int i = 0; i < 3; ++i) put(picture(Ring), g_hole.at, (5.5f + 2.2f * i) * beat, 0.75f - 0.2f * i, 0.22f + 0.10f * i);  // the disc of light around it
        for (int i = 0; i < (slow() ? 5 : 12); ++i) {  // torn stones going in
            const float u = 1.f - std::fmod(t * 0.6f + i / 12.f, 1.f), a = i * 2.4f + t * 3.5f + (1.f - u) * 5.f;
            put(rockPic(i + t * 11.f), add(g_hole.at, game::vec(std::cos(a) * 10.f * u, std::sin(a) * 10.f * u, 1.2f * std::sin(a) * u)), 0.2f + 0.7f * u, std::min(1.f, 3.f * (1.f - u) + 0.2f));
        }
        for (int i = 0; i < 10; ++i) {
            const float u = 1.f - std::fmod(t * 0.9f + i * 0.1f, 1.f), a = i * 2.4f + t * 5.f;
            glow(Spark, add(g_hole.at, game::vec(std::cos(a) * 9.f * u, std::sin(a) * 9.f * u, 1.5f * std::sin(a * 1.7f) * u)), 1.1f * u + 0.2f, 1.f - 0.5f * u);
        }
    }
    for (const Orb& o : g_orbs) {
        const float grow = o.launch > o.start ? std::min(1.f, float((g_now - o.start) / (o.launch - o.start))) : 1.f;
        const float u = g_now <= o.launch ? 0.f : float((g_now - o.launch) / (o.land - o.launch));
        const Vector3 at = lerp(o.from, o.to, u);
        if (o.rock) {  // a burning stone and its trail of fire
            if (g_now <= o.launch) continue;
            for (int k = 6; k > 0; --k) put(boomPic(2 + k), lerp(o.from, o.to, std::max(0.f, u - 0.022f * k)), o.size * (1.9f - 0.14f * k), 0.85f - 0.12f * k);
            put(rockPic(o.size * 7.f + t * 10.f), at, o.size, 1.f);
            put(boomPic(3), at, o.size * 1.7f, 0.45f);
            continue;
        }
        glow(Halo, at, o.size * grow * 1.6f * (1.f + 0.06f * std::sin(t * 30.f)), 0.8f);
        put(plasmaPic(t * 15.f + o.size), at, o.size * grow, 1.f);
        glow(Spark, at, o.size * grow * 1.7f, 0.7f);
        for (int k = 1; k < 5 && u > 0.f; ++k) glow(Halo, lerp(o.from, o.to, std::max(0.f, u - 0.03f * k)), o.size * (1.f - 0.18f * k), 0.5f - 0.1f * k);
    }
    for (size_t i = 0; i < g_fx.size();) {
        const Fx& f = g_fx[i];
        const float u = float((g_now - f.start) / f.life);
        if (u < 0.f && u > -3.f) { ++i; continue; }  // still to come
        if (u >= 1.f || u < 0.f) { g_fx.erase(g_fx.begin() + i); continue; }
        const float s = u * float(f.life), size = f.from + (f.to - f.from) * (f.pic == Boom || f.pic == Wave || f.pic == Ring ? 1.f - (1.f - u) * (1.f - u) : u);
        Vector3 at = add(f.at, f.speed, s);
        at.z -= 0.5f * f.fall * s * s;
        if (f.pic == Boom) {  // two frames melted together: it burns smoothly at any speed
            const float k = u * (kBoomFrames - 1), m = k - std::floor(k);
            put(boomPic(int(k)), at, size * 1.7f, f.opacity);
            if (m > 0.05f) put(boomPic(int(k) + 1), at, size * 1.7f, f.opacity * m);
        } else if (f.pic == Rock) {
            put(rockPic(f.spin + s * 9.f), at, size * 1.15f, f.opacity * std::min(1.f, (1.f - u) * 4.f));
            if (f.from > 0.3f && !slow()) glow(Halo, at, size * 1.5f, 0.35f * (1.f - u));
        } else if (f.pic == Wave) put(picture(Ring), at, size, f.opacity * (1.f - u), g_view.tilt);
        else glow(f.pic, at, size, f.opacity * (1.f - u));
        ++i;
    }
}
}  // namespace aster
