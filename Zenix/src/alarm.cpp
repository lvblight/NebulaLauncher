// Zenix - the alarm bell of a robbery (1.32.0): made here, no sound file. One thread plays it while it's wanted; its
// loudness follows how far you are.
#include "kerosene.h"

#include <mmsystem.h>

#include <atomic>
#include <cmath>

namespace alarm {
namespace {
constexpr int kRate = 22050, kBlock = kRate / 10;  // blocks of 0.1 s
std::atomic<int> g_volume{0};     // 0 .. 100
std::atomic<bool> g_running{false}, g_quit{false};
std::atomic<ULONGLONG> g_until{0};  // the game's frames renew it: a paused or stuck game goes quiet

// A struck bell, eleven times a second: a few partials that ring over each other.
void fill(int16_t* out, uint64_t& t, float& gain) {
    static const float kPartial[] = {1180.f, 1770.f, 2543.f, 3390.f}, kLevel[] = {0.50f, 0.30f, 0.22f, 0.12f};
    const float want = GetTickCount64() < g_until.load() ? float(g_volume.load()) / 100.f : 0.f;
    for (int i = 0; i < kBlock; ++i, ++t) {
        gain += (want - gain) * 0.0006f;
        const float s = float(t % uint64_t(kRate * 60)) / kRate, strike = std::fmod(s * 11.f, 1.f);
        float v = 0;
        for (int k = 0; k < 4; ++k) v += kLevel[k] * std::sin(6.2831853f * kPartial[k] * s);
        out[i] = int16_t(std::tanh(v * std::exp(-2.6f * strike) * 1.3f) * gain * 20000.f);
    }
}
DWORD WINAPI run(void* self) {
    WAVEFORMATEX f{};
    f.wFormatTag = WAVE_FORMAT_PCM;
    f.nChannels = 1;
    f.nSamplesPerSec = kRate;
    f.wBitsPerSample = 16;
    f.nBlockAlign = 2;
    f.nAvgBytesPerSec = kRate * 2;
    HWAVEOUT dev = nullptr;
    if (waveOutOpen(&dev, WAVE_MAPPER, &f, 0, 0, CALLBACK_NULL) == MMSYSERR_NOERROR) {
        static int16_t pcm[4][kBlock];
        WAVEHDR h[4] = {};
        uint64_t t = 0;
        float gain = 0;
        for (int i = 0; i < 4; ++i) {
            h[i].lpData = reinterpret_cast<LPSTR>(pcm[i]);
            h[i].dwBufferLength = sizeof pcm[i];
            waveOutPrepareHeader(dev, &h[i], sizeof(WAVEHDR));
            h[i].dwFlags |= WHDR_DONE;
        }
        for (int quiet = 0; !g_quit.load() && quiet < 30;) {
            for (int i = 0; i < 4; ++i) {
                if (!(h[i].dwFlags & WHDR_DONE)) continue;
                fill(pcm[i], t, gain);
                h[i].dwFlags &= ~DWORD(WHDR_DONE);
                waveOutWrite(dev, &h[i], sizeof(WAVEHDR));
                quiet = gain < 0.004f && (GetTickCount64() >= g_until.load() || !g_volume.load()) ? quiet + 1 : 0;
            }
            Sleep(20);
        }
        waveOutReset(dev);
        for (WAVEHDR& x : h) waveOutUnprepareHeader(dev, &x, sizeof(WAVEHDR));
        waveOutClose(dev);
    }
    g_running = false;
    FreeLibraryAndExitThread(static_cast<HMODULE>(self), 0);
}
}  // namespace

void ring(int volume) {  // each tick while it should ring
    g_volume = volume < 0 ? 0 : volume > 100 ? 100 : volume;
    g_until = GetTickCount64() + 1500;
    if (volume <= 0 || g_running.load()) return;
    HMODULE self = nullptr;
    if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, reinterpret_cast<LPCWSTR>(&run), &self)) return;
    g_quit = false;
    g_running = true;
    if (HANDLE th = CreateThread(nullptr, 0, run, self, 0, nullptr)) CloseHandle(th);
    else { g_running = false; FreeLibrary(self); }
}
void stop() { g_volume = 0; g_until = 0; }
}  // namespace alarm
