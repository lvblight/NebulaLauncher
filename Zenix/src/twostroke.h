#pragma once
// A single-cylinder two-stroke, made from nothing (Zenix 1.26.0): no recording and no game audio. Plain C++ with no
// Windows or game types, so tools\twostroke_test.cpp can run and render it off the game.
//
//   Sound:  one bang per turn of the crank (a four-stroke has one in two: that is the whole difference in pitch), through
//           an expansion chamber (three resonances that ring), a reed intake and a little piston ring. At small throttle
//           some bangs are missed or weak, which is the "ring-ding". Off the throttle it only pops.
//   Power:  little below the pipe, then all of it at once (pipe()).
#include <algorithm>
#include <cmath>
#include <cstdint>

namespace twostroke {
constexpr float kIdle = 1500.f, kRedline = 10200.f;
constexpr int kGears = 5;
constexpr float kTop[kGears] = {44.f, 68.f, 93.f, 119.f, 146.f};  // km/h at the redline in each gear

// 0 below the power band, 1 in it, falling a little past its peak.
inline float pipe(float rpm) {
    const float in = std::clamp((rpm - 5600.f) / 1300.f, 0.f, 1.f), out = std::clamp((rpm - 9500.f) / 900.f, 0.f, 1.f);
    return in * in * (3.f - 2.f * in) * (1.f - 0.25f * out);
}
// The engine power multiplier for the game: soft low down, `kick` on the pipe.
inline float power(float rpm, float throttle, float kick) {
    return 0.85f + (kick - 0.85f) * pipe(rpm) * std::clamp(throttle * 1.4f, 0.f, 1.f);
}

// Engine speed from road speed: gears, a clutch that slips when you pull away, revs that rise in the air.
struct Engine {
    float rpm = kIdle, throttle = 0.f;
    int gear = 1;
    double shiftUntil = -1.0;

    void reset() { *this = Engine{}; }
    void step(float kmh, float gas, bool airborne, double now, float dt) {
        dt = std::clamp(dt, 0.f, 0.1f);
        gas = std::clamp(gas, 0.f, 1.f);
        kmh = std::max(0.f, kmh);
        if (now >= shiftUntil) {
            if (gear < kGears && gas > 0.1f && kmh > kTop[gear - 1] * 0.95f) { ++gear; shiftUntil = now + 0.11; }
            else while (gear > 1 && kmh < kTop[gear - 2] * (gas > 0.8f ? 0.72f : 0.5f)) --gear;
        }
        const bool shifting = now < shiftUntil;
        float want = kRedline * kmh / kTop[gear - 1];
        if (gear == 1 && kmh < 30.f) want = std::max(want, kIdle + gas * (6300.f + kmh * 40.f));  // clutch
        if (airborne) want = std::max(want, kIdle + gas * (kRedline - kIdle));                    // wheels free
        if (gas < 0.05f && kmh < 6.f) want = kIdle;
        if (shifting) want *= 0.8f;
        want = std::clamp(want, kIdle, kRedline);
        rpm += (want - rpm) * (1.f - std::exp(-dt * (want > rpm ? 13.f : 8.f)));
        throttle += ((shifting ? 0.f : gas) - throttle) * (1.f - std::exp(-dt * 22.f));
    }
};

class Synth {
public:
    // One mono sample in about -1..1 at 48 kHz.
    float next(float rpm, float throttle) {
        rpm_ += (rpm - rpm_) * 0.0006f;  // a block's new speed glides in
        gas_ += (throttle - gas_) * 0.0015f;
        phase_ += rpm_ / 60.f / kRate;
        if (phase_ >= 1.f) { phase_ -= 1.f; fire(); }
        const float white = noise();
        // The bang: a sharp rise, a short decay, with its own hiss.
        burst_ *= burstFall_;
        const float bang = burst_ * (0.72f + 0.55f * white);
        // The expansion chamber: rings lower at idle, brighter on the pipe.
        const float on = pipe(rpm_) * gas_;
        if (--retune_ <= 0) {
            retune_ = 64;
            const float s = 1.f + 0.16f * on;
            chamber_[0].tune(310.f * s, 4.f);
            chamber_[1].tune(940.f * s, 5.f);
            chamber_[2].tune(2350.f * s, 4.f);
        }
        const float body = chamber_[0].run(bang) * (1.0f - 0.35f * on) + chamber_[1].run(bang) * (1.3f + 1.2f * on) + chamber_[2].run(bang) * (1.1f + 2.2f * on);
        // Intake: air through the reeds, once a turn. Ring: the piston's faint metal.
        intake_ += (white - intake_) * 0.22f;
        const float reeds = intake_ * std::max(0.f, std::sin(6.2831853f * phase_)) * (0.05f + 0.16f * gas_);
        const float metal = ring_.run(white * burst_) * 0.10f;
        const float x = body + bang * 0.22f + reeds + metal;
        dc_ += (x - dc_) * 0.004f;
        return std::tanh((x - dc_) * (1.0f + 0.9f * gas_));
    }
    void reset() { *this = Synth{}; }

private:
    static constexpr float kRate = 48000.f;
    struct Band {  // resonant band-pass (RBJ)
        float b0 = 0, a1 = 0, a2 = 0, x1 = 0, x2 = 0, y1 = 0, y2 = 0;
        void tune(float hz, float q) {
            const float w = 6.2831853f * hz / kRate, al = std::sin(w) / (2.f * q), a0 = 1.f + al;
            b0 = al / a0 * 3.2f; a1 = -2.f * std::cos(w) / a0; a2 = (1.f - al) / a0;
        }
        float run(float x) {
            const float y = b0 * (x - x2) - a1 * y1 - a2 * y2;
            x2 = x1; x1 = x; y2 = y1; y1 = std::fabs(y) < 1e-15f ? 0.f : y;
            return y;
        }
    };
    float noise() {
        seed_ ^= seed_ << 13; seed_ ^= seed_ >> 17; seed_ ^= seed_ << 5;
        return float(int32_t(seed_)) / 2147483648.f;
    }
    void fire() {
        const float load = std::clamp(gas_, 0.f, 1.f), r = 0.5f + 0.5f * noise();
        float hit = 0.80f + 0.30f * load + 0.35f * pipe(rpm_) * load;
        const float missed = (1.f - load) * (rpm_ > 2600.f ? 0.42f : 0.24f);  // four-stroking: unburnt turns
        if (r < missed) hit *= 0.18f;
        else hit *= 0.86f + 0.28f * (0.5f + 0.5f * noise());
        if (load < 0.05f && rpm_ > 3500.f) hit *= r > 0.86f ? 1.5f : 0.45f;     // pops off the throttle
        burst_ = std::min(1.6f, burst_ + hit);
        burstFall_ = std::exp(-1.f / (kRate * (0.0007f + 0.0009f * (1.f - load))));
        if (!tuned_) { ring_.tune(4300.f, 9.f); tuned_ = true; }
    }
    float rpm_ = kIdle, gas_ = 0.f, phase_ = 0.f, burst_ = 0.f, burstFall_ = 0.98f, intake_ = 0.f, dc_ = 0.f;
    int retune_ = 0;
    bool tuned_ = false;
    uint32_t seed_ = 0x2B57A1C3u;
    Band chamber_[3], ring_;
};
}  // namespace twostroke
