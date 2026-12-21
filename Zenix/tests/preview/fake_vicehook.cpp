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
void nativeInit(uint64_t) {}
void nativePush64(uint64_t) {}
uint64_t* nativeCall() { memset(g_result, 0, sizeof g_result); return g_result; }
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
