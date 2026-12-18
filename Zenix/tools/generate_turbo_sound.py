"""Generate Nebula's original synthetic EA888-inspired sound pack."""
from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "data" / "soundmods" / "turbo"
AUDIO = OUT / "audio"
RATE = 48_000
REFERENCE_RPM = 6_500.0
IDLE_RPM = 900.0
TAU = math.tau


def write_wave(path: Path, samples: list[tuple[float, float]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = bytearray()
    for left, right in samples:
        pcm.extend(struct.pack("<hh", max(-32767, min(32767, int(left * 32767))),
                               max(-32767, min(32767, int(right * 32767)))))
    with wave.open(str(path), "wb") as out:
        out.setnchannels(2)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(pcm)


def engine_sample(phase: float, throttle: float, filtered_noise: float) -> tuple[float, float]:
    # One period is one firing event of a four-cylinder, four-stroke engine.
    # The short, uneven exhaust pulse and its harmonics give the sound a gritty
    # body instead of the old smooth saw-wave buzz.
    part = (phase / TAU) % 1.0
    pulse = (1.0 - math.exp(-part * 125.0)) * math.exp(-part * 7.0)
    load = max(0.0, min(1.0, throttle))
    body = (0.32 * math.sin(phase + 0.12) +
            0.22 * math.sin(phase * 2.0 + 0.37) +
            0.12 * math.sin(phase * 3.0 + 0.61) +
            0.075 * math.sin(phase * 4.0 + 0.16) +
            0.048 * math.sin(phase * 6.0 + 0.89) +
            0.029 * math.sin(phase * 9.0 + 0.42))
    low_order = 0.11 * math.sin(phase * 0.5 + 0.25)
    exhaust = pulse * (0.14 + 0.12 * load) * (
        0.58 * math.sin(phase * 2.0 + 0.22) +
        0.27 * math.sin(phase * 5.0 + 0.78) +
        0.15 * math.sin(phase * 11.0 + 0.47) +
        filtered_noise * (0.12 + load * 0.18)
    )
    rasp = 0.045 * load * math.sin(phase * 13.0 + 1.1)
    value = math.tanh((body * (0.32 + load * 0.19) + low_order * 0.16 + exhaust + rasp) * 2.15)
    pan = 0.025 * math.sin(phase * 0.5)
    return value * (1.0 - pan), value * (1.0 + pan)


def build_engine_loop(rpm: float, throttle: float, pulse_count: int, seed: int) -> list[tuple[float, float]]:
    firing_hz = 2.0 * rpm / 60.0
    frames = round(RATE * pulse_count / firing_hz)
    rng = random.Random(seed)
    noise_lp = 0.0
    samples: list[tuple[float, float]] = []
    for i in range(frames):
        phase = TAU * pulse_count * i / frames
        raw_noise = rng.random() * 2.0 - 1.0
        noise_lp += (raw_noise - noise_lp) * 0.12
        samples.append(engine_sample(phase, throttle, raw_noise - noise_lp))
    return samples


def build_turbo_loop() -> list[tuple[float, float]]:
    # A softer resonant compressor whistle plus intake hiss. The old pack used
    # a pure 6.5 kHz sine, which was piercing and sounded like an alarm.
    frames = RATE // 2
    rng = random.Random(2037)
    noise_lp = 0.0
    samples: list[tuple[float, float]] = []
    for i in range(frames):
        t = i / RATE
        raw = rng.random() * 2.0 - 1.0
        noise_lp += (raw - noise_lp) * 0.055
        whine = (0.044 * math.sin(TAU * 1_850.0 * t + 0.11 * math.sin(TAU * 2.0 * t)) +
                 0.018 * math.sin(TAU * 2_720.0 * t + 0.07 * math.sin(TAU * 2.0 * t + 0.4)) +
                 0.009 * math.sin(TAU * 3_540.0 * t))
        hiss = (raw - noise_lp) * 0.019 + noise_lp * 0.009
        value = whine + hiss
        samples.append((value * 0.98, value * 1.02))
    return samples


def build_shift() -> list[tuple[float, float]]:
    # A muted DSG hand-over accent, not a sharp click or gunshot.
    rng = random.Random(7)
    samples: list[tuple[float, float]] = []
    for i in range(round(RATE * 0.18)):
        t = i / RATE
        env = math.exp(-t * 18.0)
        click_env = math.exp(-t * 48.0)
        noise = (rng.random() * 2.0 - 1.0) * 0.014 * click_env
        low = 0.12 * math.sin(TAU * (68.0 * t - 20.0 * t * t)) * env
        mid = 0.035 * math.sin(TAU * 210.0 * t + 0.5) * env
        value = low + mid + noise
        samples.append((value * 0.96, value))
    return samples


def build_overrun() -> list[tuple[float, float]]:
    # Two small exhaust burbles on lift-off; no constant crackle track.
    rng = random.Random(1707)
    samples: list[tuple[float, float]] = []
    for i in range(round(RATE * 0.34)):
        t = i / RATE
        burst = 0.0
        for centre, gain in ((0.035, 0.11), (0.205, 0.075)):
            age = t - centre
            if 0.0 <= age < 0.042:
                env = math.exp(-age * 76.0)
                burst += gain * env * (0.62 * math.sin(TAU * 76.0 * age) +
                                       0.23 * math.sin(TAU * 380.0 * age) +
                                       0.15 * (rng.random() * 2.0 - 1.0))
        samples.append((burst, burst * 0.9))
    return samples


def loop_at(samples: list[tuple[float, float]], phase: float, channel: int) -> float:
    frames = len(samples)
    pos = phase % frames
    a = int(pos)
    b = (a + 1) % frames
    f = pos - a
    return samples[a][channel] * (1.0 - f) + samples[b][channel] * f


def build_preview(idle: list[tuple[float, float]], engine: list[tuple[float, float]],
                  turbo: list[tuple[float, float]], shift: list[tuple[float, float]],
                  overrun: list[tuple[float, float]]) -> list[tuple[float, float]]:
    preview: list[tuple[float, float]] = []
    idle_phase = engine_phase = turbo_phase = 0.0
    shift_at = len(shift)
    overrun_at = len(overrun)
    for frame in range(RATE * 11):
        t = frame / RATE
        if t < 1.5:
            rpm, throttle = IDLE_RPM, 0.04
        elif t < 4.0:
            q = (t - 1.5) / 2.5
            rpm, throttle = IDLE_RPM + q * 5_550.0, 0.86
        elif t < 4.30:
            q = (t - 4.0) / 0.30
            rpm, throttle = 6_450.0 - q * 2_150.0, 0.0
        elif t < 6.85:
            q = (t - 4.30) / 2.55
            rpm, throttle = 4_300.0 + q * 2_150.0, 0.90
        elif t < 7.15:
            q = (t - 6.85) / 0.30
            rpm, throttle = 6_450.0 - q * 2_100.0, 0.0
        elif t < 8.55:
            q = (t - 7.15) / 1.40
            rpm, throttle = 4_350.0 + q * 1_450.0, 0.72
        elif t < 8.95:
            q = (t - 8.55) / 0.40
            rpm, throttle = 5_800.0 - q * 1_900.0, 0.0
        else:
            q = (t - 8.95) / 2.05
            rpm, throttle = max(IDLE_RPM, 3_900.0 - q * 2_950.0), 0.0

        loaded = max(0.0, min(1.0, (rpm - 1_150.0) / 3_000.0 + throttle * 0.42))
        idle_gain = (1.0 - loaded) * (0.32 + throttle * 0.08)
        engine_gain = loaded * (0.34 + throttle * 0.22)
        boost = max(0.0, min(1.0, (rpm - 1_550.0) / 3_900.0)) * max(0.0, min(1.0, (throttle - 0.16) / 0.84))
        fade_in = min(1.0, t * 3.0)
        left = (loop_at(idle, idle_phase, 0) * idle_gain + loop_at(engine, engine_phase, 0) * engine_gain)
        right = (loop_at(idle, idle_phase, 1) * idle_gain + loop_at(engine, engine_phase, 1) * engine_gain)
        left += loop_at(turbo, turbo_phase, 0) * boost * 0.14
        right += loop_at(turbo, turbo_phase, 1) * boost * 0.14
        if abs(t - 4.0) < 0.5 / RATE or abs(t - 6.85) < 0.5 / RATE:
            shift_at = 0
        if abs(t - 8.55) < 0.5 / RATE:
            overrun_at = 0
        if shift_at < len(shift):
            left += shift[shift_at][0] * 0.30
            right += shift[shift_at][1] * 0.30
            shift_at += 1
        if overrun_at < len(overrun):
            left += overrun[overrun_at][0] * 0.22
            right += overrun[overrun_at][1] * 0.22
            overrun_at += 1
        preview.append((left * fade_in * 0.72, right * fade_in * 0.72))
        idle_phase += rpm / IDLE_RPM
        engine_phase += rpm / REFERENCE_RPM
        turbo_phase += 0.18 + 0.82 * rpm / REFERENCE_RPM
    return preview


def build_audio() -> None:
    idle = build_engine_loop(IDLE_RPM, 0.12, 128, 951)
    engine = build_engine_loop(REFERENCE_RPM, 0.92, 128, 6507)
    turbo = build_turbo_loop()
    shift = build_shift()
    overrun = build_overrun()
    write_wave(AUDIO / "engine_idle_loop.wav", idle)
    write_wave(AUDIO / "engine_loop.wav", engine)
    write_wave(AUDIO / "turbo_loop.wav", turbo)
    write_wave(AUDIO / "dsg_shift.wav", shift)
    write_wave(AUDIO / "overrun_burbles.wav", overrun)
    write_wave(AUDIO / "turbo_preview_drive.wav", build_preview(idle, engine, turbo, shift, overrun))


if __name__ == "__main__":
    build_audio()
    print(f"Generated {len(list(AUDIO.glob('*.wav')))} WAV files under {AUDIO}")
