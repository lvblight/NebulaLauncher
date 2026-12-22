// Original Nebula turbo sound overlay. No vehicle recordings or game audio banks are used.
#include "kerosene.h"
#include "twostroke.h"

#include <mmsystem.h>

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iterator>
#include <vector>

namespace soundmod {
namespace {
constexpr uint32_t kRate = 48000;
constexpr uint32_t kChannels = 2;
constexpr size_t kBlockFrames = 512;  // ~11 ms per block keeps recorded shots close to the game frame that fired them.
constexpr size_t kBlockCount = 4;
constexpr float kReferenceRpm = 6500.0f;
constexpr float kIdleReferenceRpm = 900.0f;

struct Loop {
    std::vector<int16_t> pcm;
    size_t frames = 0;
    double phase = 0.0;
};
struct OneShot {
    std::vector<int16_t> pcm;
    size_t frames = 0;
    size_t cursor = 0;
};
struct GunVoice { size_t sample = 0, cursor = 0; bool active = false; };
struct OutputBlock {
    std::vector<int16_t> pcm;
    WAVEHDR header{};
    bool prepared = false;
};

twostroke::Synth g_two;
bool g_twoOn = false;
int g_twoVolume = 80;
float g_twoRpm = twostroke::kIdle, g_twoGas = 0.0f, g_twoGain = 0.0f;
bool g_enabled = false;
int g_volume = 72;
bool g_weaponEnabled = true;
int g_weaponVolume = 52;
bool g_loaded = false;
bool g_ready = false;
bool g_openFailed = false;
bool g_playing = false;
double g_lastAudibleTime = -1.0;
double g_saveDue = -1.0;
bool g_savedEnabled = false;
int g_savedVolume = 72;
float g_rpm = 900.0f;
float g_throttle = 0.0f;
float g_boost = 0.0f;
int g_gear = 1;
float g_smoothedGain = 0.0f;
float g_targetGain = 0.0f;
float g_previousThrottle = 0.0f;
double g_lastOverrun = -10.0;
Loop g_engineIdle;
Loop g_engine;
Loop g_turbo;
OneShot g_shift;
OneShot g_crackle;
std::array<OneShot, 5> g_weaponSamples;
std::array<GunVoice, 16> g_weaponVoices{};
std::array<double, 9> g_weaponNextShot{};
size_t g_weaponVoiceHead = 0;
double g_lastWeaponShot = -10.0;
bool g_weaponsReady = false;
HWAVEOUT g_device = nullptr;
std::array<OutputBlock, kBlockCount> g_blocks;

uint16_t readU16(const uint8_t* p) {
    return uint16_t(p[0]) | (uint16_t(p[1]) << 8);
}
uint32_t readU32(const uint8_t* p) {
    return uint32_t(p[0]) | (uint32_t(p[1]) << 8) | (uint32_t(p[2]) << 16) | (uint32_t(p[3]) << 24);
}

bool readWave(const std::wstring& path, std::vector<int16_t>& pcm, size_t* frames) {
    std::ifstream input(std::filesystem::path(path), std::ios::binary);
    if (!input) return false;
    uint8_t header[12]{};
    input.read(reinterpret_cast<char*>(header), sizeof(header));
    if (input.gcount() != sizeof(header) || std::memcmp(header, "RIFF", 4) != 0 || std::memcmp(header + 8, "WAVE", 4) != 0)
        return false;

    uint16_t format = 0, channels = 0, bits = 0;
    uint32_t rate = 0;
    std::vector<uint8_t> bytes;
    while (input) {
        uint8_t chunk[8]{};
        input.read(reinterpret_cast<char*>(chunk), sizeof(chunk));
        if (input.gcount() != sizeof(chunk)) break;
        const uint32_t size = readU32(chunk + 4);
        if (size > (16u << 20)) return false;
        if (std::memcmp(chunk, "fmt ", 4) == 0) {
            std::vector<uint8_t> fmt(size);
            input.read(reinterpret_cast<char*>(fmt.data()), size);
            if (input.gcount() != std::streamsize(size) || size < 16) return false;
            format = readU16(fmt.data());
            channels = readU16(fmt.data() + 2);
            rate = readU32(fmt.data() + 4);
            bits = readU16(fmt.data() + 14);
        } else if (std::memcmp(chunk, "data", 4) == 0) {
            bytes.resize(size);
            input.read(reinterpret_cast<char*>(bytes.data()), size);
            if (input.gcount() != std::streamsize(size)) return false;
        } else {
            input.seekg(size, std::ios::cur);
        }
        if (size & 1u) input.seekg(1, std::ios::cur);
        if (!bytes.empty() && format) break;
    }
    if (format != 1 || channels != kChannels || rate != kRate || bits != 16 || bytes.empty() || bytes.size() % 4)
        return false;
    pcm.resize(bytes.size() / sizeof(int16_t));
    std::memcpy(pcm.data(), bytes.data(), bytes.size());
    *frames = pcm.size() / kChannels;
    return *frames > 0;
}

bool readLoop(const wchar_t* name, Loop* out) {
    const std::wstring path = util::dataDir() + L"soundmods\\turbo\\audio\\" + name;
    if (!readWave(path, out->pcm, &out->frames)) {
        util::log("Sound Mod: couldn't read 48 kHz stereo WAV %s", util::toUtf8(path).c_str());
        return false;
    }
    return true;
}
bool readShot(const wchar_t* name, OneShot* out) {
    const std::wstring path = util::dataDir() + L"soundmods\\turbo\\audio\\" + name;
    if (!readWave(path, out->pcm, &out->frames)) {
        util::log("Sound Mod: couldn't read 48 kHz stereo WAV %s", util::toUtf8(path).c_str());
        return false;
    }
    return true;
}
bool readWeaponShot(const wchar_t* name, OneShot* out) {
    const std::wstring path = util::dataDir() + L"soundmods\\weapons\\audio\\" + name;
    if (!readWave(path, out->pcm, &out->frames)) {
        util::log("Weapon Sound Mod: couldn't read 48 kHz stereo WAV %s", util::toUtf8(path).c_str());
        return false;
    }
    return true;
}

float loopAt(const Loop& loop, size_t frame, int channel) {
    if (!loop.frames || loop.pcm.empty()) return 0.0f;
    frame %= loop.frames;
    return float(loop.pcm[frame * kChannels + size_t(channel)]) / 32768.0f;
}
float interpolated(const Loop& loop, int channel) {
    if (!loop.frames) return 0.0f;
    const size_t a = size_t(loop.phase) % loop.frames;
    const size_t b = (a + 1) % loop.frames;
    const float t = float(loop.phase - std::floor(loop.phase));
    return loopAt(loop, a, channel) * (1.0f - t) + loopAt(loop, b, channel) * t;
}
float shotAt(OneShot& shot, int channel) {
    if (shot.cursor >= shot.frames || shot.pcm.empty()) return 0.0f;
    return float(shot.pcm[shot.cursor * kChannels + size_t(channel)]) / 32768.0f;
}

void persist(double now) {
    if (g_savedEnabled == g_enabled && g_savedVolume == g_volume) return;
    if (g_saveDue < 0.0) g_saveDue = now + 0.45;
    if (now < g_saveDue) return;
    const std::wstring root = util::dataDir() + L"soundmods\\";
    const std::wstring folder = root + L"turbo\\";
    CreateDirectoryW(root.c_str(), nullptr);
    CreateDirectoryW(folder.c_str(), nullptr);
    util::Ini ini;
    const std::wstring path = folder + L"sound.ini";
    if (std::filesystem::exists(path)) ini.load(path);
    ini.seti("sound_mod_enabled", g_enabled ? 1 : 0);
    ini.seti("sound_mod_volume", std::clamp(g_volume, 0, 100));
    ini.saveSoon(path, "Nebula sound mod settings");
    g_savedEnabled = g_enabled;
    g_savedVolume = g_volume;
    g_saveDue = -1.0;
}

void closeDevice() {
    if (!g_device) return;
    waveOutReset(g_device);
    for (OutputBlock& block : g_blocks) {
        if (block.prepared) waveOutUnprepareHeader(g_device, &block.header, sizeof(block.header));
        block.prepared = false;
        block.header = {};
        block.pcm.clear();
    }
    waveOutClose(g_device);
    g_device = nullptr;
    g_engine.phase = 0.0;
    g_engineIdle.phase = 0.0;
    g_turbo.phase = 0.0;
    g_shift.cursor = g_shift.frames;
    g_crackle.cursor = g_crackle.frames;
    g_smoothedGain = 0.0f;
}

void render(OutputBlock& block) {
    const float master = float(std::clamp(g_volume, 0, 100)) / 100.0f;
    const float weaponMaster = float(std::clamp(g_weaponVolume, 0, 100)) / 100.0f;
    const float throttle = std::clamp(g_throttle, 0.0f, 1.0f);
    const float rpm = std::clamp(g_rpm, 850.0f, 6800.0f);
    const float idleStep = rpm / kIdleReferenceRpm;
    const float engineStep = rpm / kReferenceRpm;
    const float turboStep = 0.18f + 0.82f * engineStep;
    const float loaded = std::clamp((rpm - 1150.0f) / 3000.0f + throttle * 0.42f, 0.0f, 1.0f);
    const float idleGain = (1.0f - loaded) * (0.32f + throttle * 0.08f);
    const float engineGain = loaded * (0.34f + throttle * 0.22f);
    const float turboGain = g_boost * 0.14f;

    const float twoTarget = g_twoOn ? float(std::clamp(g_twoVolume, 0, 100)) / 100.0f * 0.60f : 0.0f;
    const bool twoAudible = twoTarget > 0.0f || g_twoGain > 0.0005f;

    for (size_t frame = 0; frame < kBlockFrames; ++frame) {
        g_smoothedGain += (g_targetGain - g_smoothedGain) * 0.0025f;
        const float shiftDuck = g_shift.cursor < g_shift.frames
                                    ? 1.0f - 0.20f * std::exp(-float(g_shift.cursor) / float(kRate) * 18.0f)
                                    : 1.0f;
        float left = (interpolated(g_engineIdle, 0) * idleGain + interpolated(g_engine, 0) * engineGain) * shiftDuck;
        float right = (interpolated(g_engineIdle, 1) * idleGain + interpolated(g_engine, 1) * engineGain) * shiftDuck;
        left += interpolated(g_turbo, 0) * turboGain;
        right += interpolated(g_turbo, 1) * turboGain;
        if (g_shift.cursor < g_shift.frames) {
            left += shotAt(g_shift, 0) * 0.30f;
            right += shotAt(g_shift, 1) * 0.30f;
        }
        if (g_crackle.cursor < g_crackle.frames) {
            left += shotAt(g_crackle, 0) * 0.22f;
            right += shotAt(g_crackle, 1) * 0.22f;
        }
        left *= g_smoothedGain * master;
        right *= g_smoothedGain * master;
        if (twoAudible) {
            g_twoGain += (twoTarget - g_twoGain) * 0.0015f;
            const float two = g_two.next(g_twoRpm, g_twoGas) * g_twoGain;
            left += two;
            right += two;
        }
        for (GunVoice& voice : g_weaponVoices) {
            if (!voice.active || voice.sample >= g_weaponSamples.size()) continue;
            const OneShot& sample = g_weaponSamples[voice.sample];
            if (voice.cursor >= sample.frames) { voice.active = false; continue; }
            const float shotGain = weaponMaster * 0.42f;
            left += float(sample.pcm[voice.cursor * kChannels]) / 32768.0f * shotGain;
            right += float(sample.pcm[voice.cursor * kChannels + 1]) / 32768.0f * shotGain;
            if (++voice.cursor >= sample.frames) voice.active = false;
        }
        // A soft limiter prevents a second engine layer from clipping the Windows mixer.
        left = std::tanh(left * 1.65f);
        right = std::tanh(right * 1.65f);
        block.pcm[frame * kChannels] = int16_t(std::clamp(left, -1.0f, 1.0f) * 32767.0f);
        block.pcm[frame * kChannels + 1] = int16_t(std::clamp(right, -1.0f, 1.0f) * 32767.0f);
        g_engineIdle.phase += idleStep;
        g_engine.phase += engineStep;
        g_turbo.phase += turboStep;
        if (g_engineIdle.frames && g_engineIdle.phase >= double(g_engineIdle.frames)) g_engineIdle.phase -= double(g_engineIdle.frames);
        if (g_engine.frames && g_engine.phase >= double(g_engine.frames)) g_engine.phase -= double(g_engine.frames);
        if (g_turbo.frames && g_turbo.phase >= double(g_turbo.frames)) g_turbo.phase -= double(g_turbo.frames);
        if (g_shift.cursor < g_shift.frames) ++g_shift.cursor;
        if (g_crackle.cursor < g_crackle.frames) ++g_crackle.cursor;
    }
}

bool writeBlock(OutputBlock& block) {
    if (waveOutPrepareHeader(g_device, &block.header, sizeof(block.header)) != MMSYSERR_NOERROR) return false;
    block.prepared = true;
    if (waveOutWrite(g_device, &block.header, sizeof(block.header)) != MMSYSERR_NOERROR) {
        waveOutUnprepareHeader(g_device, &block.header, sizeof(block.header));
        block.prepared = false;
        return false;
    }
    return true;
}

bool openDevice() {
    if (g_device) return true;
    if (g_openFailed || (!g_ready && !g_weaponsReady && !g_twoOn)) return false;
    WAVEFORMATEX format{};
    format.wFormatTag = WAVE_FORMAT_PCM;
    format.nChannels = kChannels;
    format.nSamplesPerSec = kRate;
    format.wBitsPerSample = 16;
    format.nBlockAlign = uint16_t(format.nChannels * format.wBitsPerSample / 8);
    format.nAvgBytesPerSec = format.nSamplesPerSec * format.nBlockAlign;
    if (waveOutOpen(&g_device, WAVE_MAPPER, &format, 0, 0, CALLBACK_NULL) != MMSYSERR_NOERROR) {
        g_device = nullptr;
        g_openFailed = true;
        util::log("Sound Mod: Windows couldn't open the default audio output");
        return false;
    }
    for (OutputBlock& block : g_blocks) {
        block.pcm.assign(kBlockFrames * kChannels, 0);
        block.header = {};
        block.header.lpData = reinterpret_cast<LPSTR>(block.pcm.data());
        block.header.dwBufferLength = DWORD(block.pcm.size() * sizeof(int16_t));
        render(block);
        if (!writeBlock(block)) {
            util::log("Sound Mod: couldn't queue an audio block");
            closeDevice();
            g_openFailed = true;
            return false;
        }
    }
    util::log("Nebula turbo sound layer opened at 48 kHz stereo");
    return true;
}

void refillDoneBlocks() {
    if (!g_device) return;
    for (OutputBlock& block : g_blocks) {
        if (!block.prepared || !(block.header.dwFlags & WHDR_DONE)) continue;
        waveOutUnprepareHeader(g_device, &block.header, sizeof(block.header));
        block.prepared = false;
        block.header = {};
        block.header.lpData = reinterpret_cast<LPSTR>(block.pcm.data());
        block.header.dwBufferLength = DWORD(block.pcm.size() * sizeof(int16_t));
        render(block);
        if (!writeBlock(block)) {
            util::log("Sound Mod: audio device stopped accepting blocks");
            closeDevice();
            g_openFailed = true;
            return;
        }
    }
}

float rpmFor(float speedKmh, float throttle, int* gear, bool* shifted) {
    static constexpr float redlineRoadSpeeds[] = {61.0f, 99.0f, 141.0f, 183.0f, 222.0f, 250.0f, 270.0f};
    const int oldGear = *gear;
    while (*gear < 7 && speedKmh > redlineRoadSpeeds[*gear - 1] * 0.97f && throttle > 0.12f) ++*gear;
    while (*gear > 1 && speedKmh < redlineRoadSpeeds[*gear - 2] * 0.70f) --*gear;
    *shifted = oldGear != *gear;
    if (speedKmh < 1.8f) return 870.0f + throttle * 2850.0f;
    const float fraction = std::clamp(speedKmh / redlineRoadSpeeds[*gear - 1], 0.0f, 1.0f);
    float rpm = 870.0f + fraction * 5550.0f;
    if (throttle < 0.06f) rpm = std::max(1050.0f, rpm * 0.74f);
    else if (throttle > 0.72f && fraction < 0.24f) rpm = std::max(rpm, 1950.0f + throttle * 420.0f);
    return std::clamp(rpm, 870.0f, 6600.0f);
}
}  // namespace

void load() {
    if (g_loaded) return;
    g_loaded = true;
    const std::wstring root = util::dataDir() + L"soundmods\\";
    const std::wstring folder = root + L"turbo\\";
    CreateDirectoryW(root.c_str(), nullptr);
    CreateDirectoryW(folder.c_str(), nullptr);
    util::Ini ini;
    const std::wstring path = folder + L"sound.ini";
    if (std::filesystem::exists(path)) ini.load(path);
    g_enabled = ini.geti("sound_mod_enabled", 0) != 0;
    g_volume = std::clamp(ini.geti("sound_mod_volume", 72), 0, 100);
    g_savedEnabled = g_enabled;
    g_savedVolume = g_volume;
    const bool idleOk = readLoop(L"engine_idle_loop.wav", &g_engineIdle);
    const bool engineOk = readLoop(L"engine_loop.wav", &g_engine);
    const bool turboOk = readLoop(L"turbo_loop.wav", &g_turbo);
    const bool shiftOk = readShot(L"dsg_shift.wav", &g_shift);
    const bool crackleOk = readShot(L"overrun_burbles.wav", &g_crackle);
    g_ready = idleOk && engineOk && turboOk && shiftOk && crackleOk;
    g_weaponsReady = readWeaponShot(L"pistol.wav", &g_weaponSamples[0]) &&
                     readWeaponShot(L"rifle.wav", &g_weaponSamples[1]) &&
                     readWeaponShot(L"machinegun.wav", &g_weaponSamples[2]) &&
                     readWeaponShot(L"shotgun.wav", &g_weaponSamples[3]) &&
                     readWeaponShot(L"sniper.wav", &g_weaponSamples[4]);
    if (g_ready) util::log("Sound Mod assets loaded: generic four-cylinder idle/load, soft turbo, shift and overrun layers");
    if (g_weaponsReady) util::log("Weapon Sound Mod assets loaded: five CC0 recorded firearm families");
}

void weaponShot(uint32_t groupHash) {
    if (!g_loaded) load();
    if (!g_weaponEnabled || !g_weaponsReady || g_weaponVolume <= 0) return;
    static const std::array<uint32_t, 9> groups = {util::joaat("GROUP_PISTOL"), util::joaat("GROUP_REVOLVER"), util::joaat("GROUP_SMG"),
                                                   util::joaat("GROUP_RIFLE"), util::joaat("GROUP_REPEATER"), util::joaat("GROUP_MG"),
                                                   util::joaat("GROUP_SHOTGUN"), util::joaat("GROUP_SNIPER"), util::joaat("GROUP_HEAVY")};
    static const size_t sampleForGroup[] = {0, 0, 1, 1, 1, 2, 3, 4, 2};
    const double now = util::now();
    for (size_t group = 0; group < groups.size(); ++group) {
        if (groupHash != groups[group] || now < g_weaponNextShot[group]) continue;
        g_weaponNextShot[group] = now + (group == 2 || group == 3 || group == 4 || group == 5 ? 0.095 : 0.14);
        size_t slot = g_weaponVoiceHead++ % g_weaponVoices.size();
        for (size_t scan = 0; scan < g_weaponVoices.size(); ++scan) {
            const size_t candidate = (slot + scan) % g_weaponVoices.size();
            if (!g_weaponVoices[candidate].active) { slot = candidate; break; }
        }
        g_weaponVoices[slot] = {sampleForGroup[group], 0, true};
        g_lastWeaponShot = now;
        return;
    }
}

void tick(double now) {
    if (!g_loaded) load();
    persist(now);

    bool inDriverSeat = false;
    float speedKmh = 0.0f;
    float throttle = 0.0f;
    if (game::me().valid() && game::driverSeat()) {
        const Vehicle vehicle = game::vehicle();
        if (vehicle.valid()) {
            inDriverSeat = true;
            speedKmh = ENTITY::GET_ENTITY_SPEED(vehicle) * 3.6f;
            throttle = std::clamp(PAD::GET_CONTROL_NORMAL(0, 71), 0.0f, 1.0f);
        }
    }

    const bool carAudible = inDriverSeat && !g_twoOn && g_enabled && g_ready && g_volume > 0;
    const bool gunVoicesActive = std::any_of(g_weaponVoices.begin(), g_weaponVoices.end(), [](const GunVoice& voice) { return voice.active; });
    const bool gunsAudible = g_weaponEnabled && g_weaponsReady && g_weaponVolume > 0 &&
                             (gunVoicesActive || now - g_lastWeaponShot < 0.12);
    const bool audible = carAudible || gunsAudible || (g_twoOn && g_twoVolume > 0);
    g_playing = carAudible;
    g_targetGain = carAudible ? 1.0f : 0.0f;
    if (inDriverSeat) {
        bool shifted = false;
        const float rpm = rpmFor(speedKmh, throttle, &g_gear, &shifted);
        g_rpm += (rpm - g_rpm) * 0.18f;
        g_throttle += (throttle - g_throttle) * 0.32f;
        const float rpmBoost = std::clamp((g_rpm - 1550.0f) / 3900.0f, 0.0f, 1.0f);
        const float requestedBoost = rpmBoost * std::clamp((g_throttle - 0.16f) / 0.84f, 0.0f, 1.0f);
        g_boost += (requestedBoost - g_boost) * 0.10f;
        if (carAudible && shifted) g_shift.cursor = 0;
        if (carAudible && now - g_lastOverrun > 1.2 && g_previousThrottle > 0.58f && throttle < 0.06f && g_rpm > 3200.0f && speedKmh > 24.0f) {
            g_crackle.cursor = 0;
            g_lastOverrun = now;
        }
        g_previousThrottle = throttle;
    } else {
        g_previousThrottle = 0.0f;
        g_gear = 1;
        g_rpm = 900.0f;
        g_throttle = 0.0f;
        g_boost = 0.0f;
        g_targetGain = 0.0f;
    }

    if (audible) {
        g_lastAudibleTime = now;
        openDevice();
    }
    if (g_device) refillDoneBlocks();
    if (g_device && !audible && g_lastAudibleTime >= 0.0 && now - g_lastAudibleTime > 0.75) closeDevice();
}

void twoStroke(bool on, float rpm, float throttle) {
    if (on && !g_twoOn) {
        g_two.reset();
        g_twoGain = 0.0f;
    }
    g_twoOn = on;
    if (on) {
        g_twoRpm = rpm;
        g_twoGas = throttle;
    }
}
int& twoStrokeVolume() { return g_twoVolume; }
void shutdown() { closeDevice(); }
bool& enabled() { return g_enabled; }
int& volume() { return g_volume; }
bool& weaponsEnabled() { return g_weaponEnabled; }
int& weaponsVolume() { return g_weaponVolume; }
bool weaponsReady() { if (!g_loaded) load(); return g_weaponsReady; }
bool ready() { return g_ready; }
std::string status() {
    if (!g_ready) return "Fichiers audio manquants : réinstaller le pack Zenix";
    if (g_openFailed) return "Sortie Windows indisponible : redémarrer Zenix après avoir vérifié le périphérique audio";
    if (!g_enabled) return "Couche audio désactivée dans le menu";
    if (g_playing) return util::fmt("Couche moteur active • %d%% • %d tr/min estimés", g_volume, int(g_rpm));
    return util::fmt("Prête • moteur 4 cylindres synthétique • %d%%", g_volume);
}
}  // namespace soundmod
