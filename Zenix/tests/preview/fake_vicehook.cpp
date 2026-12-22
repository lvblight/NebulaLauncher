// A stand-in for ViceHook.dll, for tests/preview: it runs the real Zenix.asi without the game, feeds it keys, and
// records what the overlay is asked to draw. Natives answer 0; no game memory exists (an unknown game version).
#define VICEHOOK_BUILDING
#include "main.h"
#include <cstdio>
#include <string>
#include <vector>

namespace {
struct Script { HMODULE module; void (*main)(); LPVOID fiber; DWORD wakeAt; bool ended; };
std::vector<Script*> g_scripts;
Script* g_now = nullptr;
LPVOID g_host = nullptr;
std::vector<KeyboardHandler> g_keys;
std::vector<std::string> g_draws, g_textures;
uint64_t g_result[16];
void CALLBACK scriptFiber(void* p) {
    auto* s = static_cast<Script*>(p);
    s->main();
    s->ended = true;
    for (;;) SwitchToFiber(g_host);
}
void put(const char* f, ...) {
    char b[2048];
    va_list a;
    va_start(a, f);
    vsnprintf(b, sizeof b, f, a);
    va_end(a);
    g_draws.push_back(b);
}
}  // namespace

void scriptRegister(HMODULE m, void (*main)()) { g_scripts.push_back(new Script{m, main, nullptr, 0, false}); }
void scriptUnregister(HMODULE) {}
void scriptWait(DWORD ms) { g_now->wakeAt = GetTickCount() + ms; SwitchToFiber(g_host); }
// With PREVIEW_SCENE set, the few natives the powers' pictures need answer: someone standing at (0,0,1) looking north, the
// camera behind and to the side of them.
namespace {
uint64_t g_hash = 0, g_args[24];
int g_count = 0;
float g_me[3] = {0, 0, 1.f};
void answer(float x, float y = 0, float z = 0) { const float v[4] = {x, y, z, 0}; memcpy(g_result, v, sizeof v); }
void scene() {
    static const bool on = GetEnvironmentVariableA("PREVIEW_SCENE", nullptr, 0) > 0;
    if (!on) return;
    float a[4];
    switch (g_hash) {
    case 0x6471F11FF69D8A77ull: g_result[0] = 7; g_result[1] = 9; break;                       // PLAYER_PED_ID
    case 0xD1F0E9882BD42914ull: g_result[0] = g_args[0] == 7; break;                          // DOES_ENTITY_EXIST
    case 0x6C660BB25792A0F9ull: answer(g_me[0], g_me[1], g_me[2]); break;                     // GET_ENTITY_COORDS
    case 0x53E25C7ADC65CCAEull: memcpy(g_me, &g_args[2], 12); break;                          // SET_ENTITY_COORDS_NO_OFFSET
    case 0x4F1ED7B7E7660CD7ull: memcpy(a, &g_args[2], 12); answer(g_me[0] + a[0], g_me[1] + a[1], g_me[2] + a[2]); break;
    case 0x13D4BE90ACAD1FDAull: case 0xF467A691A6ACDFDFull: answer(g_me[0] + 0.9f, g_me[1] - 4.2f, g_me[2] + 1.0f); break;  // the camera
    case 0xE1AF7095FB508868ull: answer(55.f); break;
    case 0xA7D6A859FDAD2D4Aull: answer(g_me[2] > 5.f ? 7.f : -6.f, 0, 0); break;
    case 0xA44F6468DBED263Full: answer(0, 1.f, 0); break;
    default: break;
    }
}
}
void nativeInit(uint64_t h) { g_hash = h; g_count = 0; }
void nativePush64(uint64_t v) { if (g_count < 24) g_args[g_count++] = v; }
uint64_t* nativeCall() { memset(g_result, 0, sizeof g_result); scene(); return g_result; }
BOOL nativeExists(uint64_t) { return TRUE; }
void keyboardHandlerRegister(KeyboardHandler h) { g_keys.push_back(h); }
void keyboardHandlerUnregister(KeyboardHandler) {}
void blockGameInput(uint32_t) {}
BOOL getPadState(VhPad* p) { memset(p, 0, sizeof *p); return FALSE; }
void drawRect(float x, float y, float w, float h, uint32_t c) { put("R %f %f %f %f %08x", x, y, w, h, c); }
void drawText(const char* s, float x, float y, float size, uint32_t c, int a) { put("T %f %f %f %08x %d %s", x, y, size, c, a, s); }
int createTexture(const char* p) {
    if (GetFileAttributesA(p) == INVALID_FILE_ATTRIBUTES) return -1;
    g_textures.push_back(p);
    return int(g_textures.size()) - 1;
}
void drawImage(int t, float x, float y, float w, float h, float o) {
    if (t >= 0 && t < int(g_textures.size())) put("I %f %f %f %f %f %s", x, y, w, h, o, g_textures[size_t(t)].c_str());
}
void showNotification(const char* s) { printf("notify: %s\n", s); }
BOOL spawnObject(uint64_t, Vector3, Object*) { return FALSE; }
BOOL spawnVehicle(uint64_t, Vector3, float, Vehicle*) { return FALSE; }
BOOL spawnPed(uint64_t, Vector3, float, Ped*) { return FALSE; }
uint32_t getGameVersion() { return 1; }
uint32_t getHookVersion() { return 0x000304; }
void logLine(const char* s) { printf("log: %s\n", s); }
void* getGameBase() { return GetModuleHandleW(nullptr); }

VH_API int previewFrame() {  // one frame of every script; how many things were drawn
    if (!g_host) g_host = ConvertThreadToFiber(nullptr);
    g_draws.clear();
    for (size_t i = 0; i < g_scripts.size(); ++i) {
        Script* s = g_scripts[i];
        if (s->ended || int(GetTickCount() - s->wakeAt) < 0) continue;
        if (!s->fiber) s->fiber = CreateFiber(4 << 20, scriptFiber, s);
        g_now = s;
        SwitchToFiber(s->fiber);
    }
    return int(g_draws.size());
}
VH_API void previewKey(int vk, BOOL up) { for (auto h : g_keys) h(DWORD(vk), 1, 0, FALSE, FALSE, up, up); }
VH_API BOOL previewSave(const char* path) {
    FILE* f = fopen(path, "wb");
    if (!f) return FALSE;
    for (auto& d : g_draws) fprintf(f, "%s\n", d.c_str());
    fclose(f);
    return TRUE;
}
