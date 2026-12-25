// Zenix - spoken lines (1.30.0): the police radio and the officer's own voice, with the voices Windows has installed
// (SAPI, offline: nothing is sent anywhere and no sound file is shipped). One thread of its own speaks the lines one
// after the other, so the game never waits. The radio is made here: a narrow band, a little grit, a click at each end.
#include "kerosene.h"

#include <mmsystem.h>
#include <sapi.h>

#include <atomic>
#include <cmath>
#include <deque>
#include <mutex>

namespace voice {
namespace {
constexpr int kRate = 22050;
constexpr size_t kMaxWaiting = 6;
struct Line { std::wstring text; Who who; int volume; LANGID lang; };
std::mutex g_mutex;
std::deque<Line> g_lines;
bool g_running = false;       // under g_mutex: the thread takes lines
std::atomic<int> g_generation{0};  // hush(): lines of an older one stop
const GUID kWaveFormat = {0xC31ADBAE, 0x527F, 0x4ff5, {0xA2, 0x30, 0xF6, 0x2B, 0xB6, 0x1F, 0xF7, 0x0C}};  // SPDFID_WaveFormatEx

template <class T> void drop(T*& p) { if (p) p->Release(); p = nullptr; }

// An installed voice of the language, of the wanted gender when there is one. The newer set first: it has men's voices.
ISpObjectToken* findVoice(LANGID lang, bool man) {
    const wchar_t* const sets[] = {L"HKEY_LOCAL_MACHINE\\SOFTWARE\\Microsoft\\Speech_OneCore\\Voices", SPCAT_VOICES};
    for (int gender = 0; gender < 2; ++gender)
        for (const wchar_t* set : sets) {
            ISpObjectTokenCategory* cat = nullptr;
            IEnumSpObjectTokens* list = nullptr;
            ISpObjectToken* token = nullptr;
            if (SUCCEEDED(CoCreateInstance(__uuidof(SpObjectTokenCategory), nullptr, CLSCTX_ALL, __uuidof(ISpObjectTokenCategory),
                                           reinterpret_cast<void**>(&cat))) && SUCCEEDED(cat->SetId(set, FALSE))) {
                wchar_t want[64];
                swprintf_s(want, gender ? L"Language=%X" : L"Language=%X;Gender=%s", lang, man ? L"Male" : L"Female");
                if (SUCCEEDED(cat->EnumTokens(want, nullptr, &list)) && list) list->Next(1, &token, nullptr);
            }
            drop(list);
            drop(cat);
            if (token) return token;
        }
    return nullptr;
}

std::vector<int16_t> speak(const Line& line) {
    std::vector<int16_t> pcm;
    ISpObjectToken* token = findVoice(line.lang, line.who == Who::Officer || line.who == Who::Suspect);
    if (!token) { util::log("voice: no Windows voice for language %X", unsigned(line.lang)); return pcm; }
    ISpVoice* sp = nullptr;
    ISpStream* out = nullptr;
    IStream* mem = nullptr;
    WAVEFORMATEX f{};
    f.wFormatTag = WAVE_FORMAT_PCM;
    f.nChannels = 1;
    f.nSamplesPerSec = kRate;
    f.wBitsPerSample = 16;
    f.nBlockAlign = 2;
    f.nAvgBytesPerSec = kRate * 2;
    HRESULT hr = CoCreateInstance(__uuidof(SpVoice), nullptr, CLSCTX_ALL, __uuidof(ISpVoice), reinterpret_cast<void**>(&sp));
    if (SUCCEEDED(hr)) hr = CoCreateInstance(__uuidof(SpStream), nullptr, CLSCTX_ALL, __uuidof(ISpStream), reinterpret_cast<void**>(&out));
    if (SUCCEEDED(hr)) hr = CreateStreamOnHGlobal(nullptr, TRUE, &mem);
    if (SUCCEEDED(hr)) hr = out->SetBaseStream(mem, kWaveFormat, &f);
    if (SUCCEEDED(hr)) hr = sp->SetVoice(token);
    if (SUCCEEDED(hr)) hr = sp->SetOutput(out, FALSE);
    if (SUCCEEDED(hr)) hr = sp->SetRate(line.who == Who::Officer || line.who == Who::Victim || line.who == Who::Suspect ? 3 : line.who == Who::Assistant ? 1 : 2);
    if (SUCCEEDED(hr)) hr = sp->Speak(line.text.c_str(), SPF_IS_NOT_XML, nullptr);
    if (SUCCEEDED(hr)) {
        STATSTG st{};
        HGLOBAL h = nullptr;
        if (SUCCEEDED(mem->Stat(&st, STATFLAG_NONAME)) && SUCCEEDED(GetHGlobalFromStream(mem, &h)))
            if (const void* p = GlobalLock(h)) {
                pcm.resize(size_t(st.cbSize.QuadPart) / 2);
                memcpy(pcm.data(), p, pcm.size() * 2);
                GlobalUnlock(h);
            }
    } else util::log("voice: Windows couldn't speak (0x%08lX)", (unsigned long)hr);
    if (sp) sp->SetOutput(nullptr, FALSE);
    drop(out);
    drop(mem);
    drop(sp);
    drop(token);
    return pcm;
}

// How a line reaches the ear: through the radio, or shouted.
std::vector<int16_t> shape(const std::vector<int16_t>& in, Who who, int volume) {
    const bool radio = who == Who::Dispatch;
    const size_t edge = radio ? size_t(kRate * 9 / 100) : 0;
    std::vector<int16_t> out(in.size() + 2 * edge);
    const float hp = std::exp(-6.2832f * 420.f / kRate), lp = 1.f - std::exp(-6.2832f * 2700.f / kRate);
    float low = 0, last = 0, high = 0, a = 0, b = 0;
    uint32_t seed = 0x1234567u;
    for (size_t i = 0; i < out.size(); ++i) {
        float s = i >= edge && i - edge < in.size() ? in[i - edge] / 32768.f : 0.f;
        if (radio) {
            seed = seed * 1664525u + 1013904223u;
            const float noise = float(int32_t(seed)) / 2147483648.f;
            const bool click = i < edge || i >= in.size() + edge;
            s += noise * (click ? 0.16f : 0.010f);
            high = hp * (high + s - last);
            last = s;
            a += lp * (high - a);
            b += lp * (a - b);
            s = std::tanh(b * 4.5f) * 0.62f;
        } else if (who != Who::Assistant) {  // the assistant speaks plainly
            low += 0.05f * (s - low);
            s = std::tanh((s - 0.5f * low) * 2.6f) * 0.85f;
        }
        out[i] = int16_t(s * 32000.f * float(volume) / 100.f);
    }
    return out;
}

void play(const std::vector<int16_t>& pcm, int generation) {
    WAVEFORMATEX f{};
    f.wFormatTag = WAVE_FORMAT_PCM;
    f.nChannels = 1;
    f.nSamplesPerSec = kRate;
    f.wBitsPerSample = 16;
    f.nBlockAlign = 2;
    f.nAvgBytesPerSec = kRate * 2;
    HWAVEOUT dev = nullptr;
    if (pcm.empty() || waveOutOpen(&dev, WAVE_MAPPER, &f, 0, 0, CALLBACK_NULL) != MMSYSERR_NOERROR) return;
    WAVEHDR h{};
    h.lpData = reinterpret_cast<LPSTR>(const_cast<int16_t*>(pcm.data()));
    h.dwBufferLength = DWORD(pcm.size() * 2);
    if (waveOutPrepareHeader(dev, &h, sizeof(h)) == MMSYSERR_NOERROR) {
        if (waveOutWrite(dev, &h, sizeof(h)) == MMSYSERR_NOERROR) {
            const ULONGLONG end = GetTickCount64() + pcm.size() * 1000 / kRate + 2000;
            while (!(h.dwFlags & WHDR_DONE) && GetTickCount64() < end && g_generation.load() == generation) Sleep(15);
        }
        waveOutReset(dev);
        waveOutUnprepareHeader(dev, &h, sizeof(h));
    }
    waveOutClose(dev);
}

// Speaks what waits, then ends after a quiet while; the next line starts it again.
void work() {
    const bool com = SUCCEEDED(CoInitializeEx(nullptr, COINIT_MULTITHREADED));
    for (int quiet = 0;;) {
        Line line;
        bool got = false;
        {
            std::lock_guard<std::mutex> lock(g_mutex);
            if (!g_lines.empty()) {
                line = std::move(g_lines.front());
                g_lines.pop_front();
                got = true;
            } else if (++quiet > 100) {
                g_running = false;
                break;
            }
        }
        if (!got) { Sleep(50); continue; }
        quiet = 0;
        const int generation = g_generation.load();
        if (com) play(shape(speak(line), line.who, line.volume), generation);
    }
    if (com) CoUninitialize();
}
DWORD WINAPI threadMain(void* self) {
    work();
    FreeLibraryAndExitThread(static_cast<HMODULE>(self), 0);  // the reference say() took
}
}  // namespace

void say(Who who, const std::string& text, int volume) {
    if (text.empty() || volume <= 0) return;
    const std::string& code = i18n::language();
    wchar_t name[32];
    swprintf_s(name, L"%hs", code.c_str());
    Line line{util::toWide(text), who, std::min(volume, 100), LANGIDFROMLCID(LocaleNameToLCID(name, 0))};
    if (!line.lang) line.lang = 0x409;
    std::lock_guard<std::mutex> lock(g_mutex);
    // The officer talks now: what the radio still had to say waits behind.
    if (who == Who::Officer || who == Who::Assistant) g_lines.push_front(std::move(line));
    else if (g_lines.size() < kMaxWaiting) g_lines.push_back(std::move(line));
    if (g_running) return;
    HMODULE self = nullptr;
    if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, reinterpret_cast<LPCWSTR>(&threadMain), &self)) return;
    HANDLE t = CreateThread(nullptr, 0, threadMain, self, 0, nullptr);
    if (!t) { FreeLibrary(self); return; }
    SetThreadPriority(t, THREAD_PRIORITY_BELOW_NORMAL);
    CloseHandle(t);
    g_running = true;
}

void hush() {
    std::lock_guard<std::mutex> lock(g_mutex);
    g_lines.clear();
    ++g_generation;
}
}  // namespace voice
