// Runs the two-stroke off the game: checks, and a 24 s ride written as a WAV. twostroke_test.exe out.wav
#include <cstdio>
#include <cstring>
#include <vector>
#include "../src/twostroke.h"
using namespace twostroke;
static int g_bad = 0;
#define CHECK(c) do { const bool ok = (c); std::printf("%s %s\n", ok ? "ok " : "BAD", #c); g_bad += !ok; } while (0)
static float strength(const std::vector<float>& x, float hz) {
    double re = 0, im = 0;
    for (size_t i = 0; i < x.size(); ++i) { const double a = 6.283185307 * hz * double(i) / 48000; re += x[i] * std::cos(a); im += x[i] * std::sin(a); }
    return float(std::sqrt(re * re + im * im) / double(x.size()));
}
int main(int argc, char** argv) {
    CHECK(pipe(4000) == 0.f); CHECK(pipe(8000) > 0.99f);
    CHECK(power(3000, 1, 1.8f) < 0.9f); CHECK(power(8000, 1, 1.8f) > 1.75f); CHECK(power(8000, 0, 1.8f) < 0.9f);
    // At a steady 6000 rpm the bangs come 100 times a second; a four-stroke would make 50.
    { Synth s; std::vector<float> x; for (int i = 0; i < 48000 * 3; ++i) { const float v = s.next(6000, 1); if (i >= 48000) x.push_back(v); }
      float harm = 0, half = 0; for (int k = 1; k <= 8; ++k) { harm += strength(x, 100.f * k); half += strength(x, 100.f * k - 50.f); }
      std::printf("    100 Hz comb %.4f, 50 Hz offsets %.4f\n", harm, half); CHECK(harm > 4 * half); }
    // A ride: idle, blips, five gears, off the gas, a jump.
    Engine e; Synth s; std::vector<int16_t> pcm; float v = 0, peak = 0, step = 0, last = 0; int top = 1; bool finite = true; double sum = 0;
    for (int f = 0; f < 24 * 60; ++f) {
        const double t = f / 60.0; float gas = 0; bool air = false;
        if (t < 2) gas = 0; else if (t < 5) gas = std::fmod(t, 0.75) < 0.3 ? 1.f : 0.f;
        else if (t < 15) gas = 1; else if (t < 17.5) gas = 0; else if (t < 20) gas = 0.45f; else if (t < 21) { gas = 1; air = true; }
        if (t >= 5) v = std::max(0.f, v + (gas > 0 ? gas * power(e.rpm, gas, 1.8f) * (15.f - v * 0.085f) : -14.f) / 60.f);
        e.step(v, gas, air, t, 1 / 60.f); top = std::max(top, e.gear); finite = finite && e.rpm >= kIdle && e.rpm <= kRedline;
        for (int i = 0; i < 800; ++i) { const float y = s.next(e.rpm, e.throttle); finite = finite && std::isfinite(y); peak = std::max(peak, std::fabs(y)); step = std::max(step, std::fabs(y - last)); last = y; sum += y * y; pcm.push_back(int16_t(y * 28000)); }
        if (f % 60 == 0) std::printf("    %4.0f s  %5.0f km/h  gear %d  %5.0f rpm\n", t, v, e.gear, e.rpm);
    }
    std::printf("    peak %.2f, mean %.3f, greatest step %.2f, top gear %d\n", peak, std::sqrt(sum / pcm.size()), step, top);
    CHECK(finite); CHECK(peak <= 1.f); CHECK(peak > 0.4f); CHECK(top >= 4);
    { Engine q; for (int i = 0; i < 300; ++i) q.step(0, 0, false, i / 60.0, 1 / 60.f); CHECK(std::fabs(q.rpm - kIdle) < 1); }
    { Engine q; int changes = 0, g = 1; for (int i = 0; i < 1200; ++i) { q.step(66.f + (i % 3), 0.5f, false, i / 60.0, 1 / 60.f); changes += q.gear != g; g = q.gear; } CHECK(changes <= 2); }  // no hunting
    if (argc > 1) if (FILE* f = std::fopen(argv[1], "wb")) {
        const uint32_t n = uint32_t(pcm.size() * 2), r = 48000, br = 96000, six = 16, all = 36 + n; const uint16_t one = 1, two = 2, bits = 16;
        std::fwrite("RIFF", 1, 4, f); std::fwrite(&all, 4, 1, f); std::fwrite("WAVEfmt ", 1, 8, f); std::fwrite(&six, 4, 1, f); std::fwrite(&one, 2, 1, f); std::fwrite(&one, 2, 1, f);
        std::fwrite(&r, 4, 1, f); std::fwrite(&br, 4, 1, f); std::fwrite(&two, 2, 1, f); std::fwrite(&bits, 2, 1, f); std::fwrite("data", 1, 4, f); std::fwrite(&n, 4, 1, f);
        std::fwrite(pcm.data(), 2, pcm.size(), f); std::fclose(f);
    }
    std::printf("%s\n", g_bad ? "FAILED" : "all ok"); return g_bad;
}
