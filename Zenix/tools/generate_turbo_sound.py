"""Generate Nebula's original synthetic turbo sound pack using only Python's standard library."""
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


def engine_sample(phase: float, rpm: float, throttle: float) -> tuple[float, float]:
    # Four evenly firing cylinders (two exhaust pulses per crank revolution) with a broad,
    # slightly gritty inline-four exhaust body. This is synthesis, not a copied recording.
    base = 0.0
    for harmonic in range(1, 19):
        weight = 1.0 / (harmonic ** 0.88)
        base += math.sin(phase * harmonic + 0.13 * harmonic) * weight
    base *= 0.16
    sub = 0.065 * math.sin(phase * 0.5 + 0.2) + 0.025 * math.sin(phase * 0.25)
    rasp = 0.045 * math.sin(phase * 7.0 + 1.7) * (0.25 + throttle * 0.75)
    rpm_hz = rpm / 60.0
    exhaust = 0.035 * math.sin(math.tau * (92.0 + rpm_hz * 0.32) * (phase / math.tau))
    value = math.tanh((base + sub + rasp + exhaust) * 2.6)
    pan = 0.035 * math.sin(phase * 0.5)
    return value * (1.0 - pan), value * (1.0 + pan)


def build_audio() -> None:
    cycle_count = 200
    engine_frames = round(RATE * cycle_count / (2.0 * REFERENCE_RPM / 60.0))
    engine: list[tuple[float, float]] = []
    turbo: list[tuple[float, float]] = []
    for i in range(engine_frames):
        phase = math.tau * cycle_count * i / engine_frames
        engine.append(engine_sample(phase, REFERENCE_RPM, 0.76))
        # A high, narrow compressor whistle over a soft intake whoosh, at the same reference RPM.
        t = i / RATE
        whine = 0.12 * math.sin(math.tau * REFERENCE_RPM * t)
        second = 0.035 * math.sin(math.tau * REFERENCE_RPM * 1.51 * t + 0.4)
        intake = 0.018 * (math.sin(math.tau * 117.0 * t) + math.sin(math.tau * 169.0 * t + 0.8))
        turbo.append((whine + second + intake, whine + second + intake))

    shift: list[tuple[float, float]] = []
    for i in range(round(RATE * 0.20)):
        t = i / RATE
        env = math.exp(-t * 21.0)
        pulse = (0.30 * math.sin(math.tau * 72.0 * t) + 0.11 * math.sin(math.tau * 1450.0 * t)) * env
        shift.append((pulse * 0.8, pulse))

    crackle: list[tuple[float, float]] = []
    rng = random.Random(1707)
    for i in range(round(RATE * 0.38)):
        t = i / RATE
        burst = 0.0
        for centre in (0.025, 0.104, 0.207, 0.294):
            age = t - centre
            if 0 <= age < 0.038:
                burst += math.exp(-age * 92.0) * (0.7 * math.sin(math.tau * 115.0 * age) +
                                                   0.26 * math.sin(math.tau * 1350.0 * age))
        fizz = (rng.random() * 2.0 - 1.0) * 0.022 * math.exp(-t * 2.2)
        value = (burst * 0.42 + fizz) * math.exp(-t * 0.7)
        crackle.append((value, value * 0.86))

    write_wave(AUDIO / "engine_loop.wav", engine)
    write_wave(AUDIO / "turbo_loop.wav", turbo)
    write_wave(AUDIO / "dsg_shift.wav", shift)
    write_wave(AUDIO / "overrun_burbles.wav", crackle)

    # A self-contained, 11-second listening preview: idle, loaded pulls, DSG shifts and lift-off.
    preview: list[tuple[float, float]] = []
    phase = 0.0
    turbo_phase = 0.0
    for frame in range(RATE * 11):
        t = frame / RATE
        if t < 1.6:
            rpm, throttle = 900.0, 0.05
        elif t < 4.1:
            q = (t - 1.6) / 2.5
            rpm, throttle = 900.0 + q * 5500.0, 0.82
        elif t < 4.42:
            q = (t - 4.1) / 0.32
            rpm, throttle = 6400.0 - q * 1900.0, 0.0
        elif t < 7.0:
            q = (t - 4.42) / 2.58
            rpm, throttle = 4500.0 + q * 1900.0, 0.90
        elif t < 7.34:
            q = (t - 7.0) / 0.34
            rpm, throttle = 6350.0 - q * 2050.0, 0.0
        elif t < 8.6:
            q = (t - 7.34) / 1.26
            rpm, throttle = 4300.0 + q * 1500.0, 0.72
        elif t < 9.0:
            q = (t - 8.6) / 0.4
            rpm, throttle = 5800.0 - q * 1400.0, 0.0
        else:
            q = (t - 9.0) / 2.0
            rpm, throttle = max(950.0, 4400.0 - q * 3450.0), 0.0
        firing_hz = 2.0 * rpm / 60.0
        phase += math.tau * firing_hz / RATE
        turbo_phase += math.tau * (500.0 + rpm * 0.92) / RATE
        eng_l, eng_r = engine_sample(phase, rpm, throttle)
        boost = max(0.0, min(1.0, (rpm - 1500.0) / 3800.0)) * throttle
        whine = math.sin(turbo_phase) * 0.11 * boost
        hiss = math.sin(turbo_phase * 1.51 + 0.5) * 0.035 * boost
        level = 0.23 + throttle * 0.34
        preview.append(((eng_l * level + whine + hiss) * 0.68,
                        (eng_r * level + whine + hiss) * 0.68))
    # Mix each transient once at its event time instead of redrawing the entire tail per sample.
    for start_seconds, transient, gain in ((4.10, shift, 0.58), (7.00, shift, 0.58), (8.60, crackle, 0.48)):
        start = round(start_seconds * RATE)
        for offset, (left, right) in enumerate(transient):
            at = start + offset
            if at >= len(preview):
                break
            old_left, old_right = preview[at]
            preview[at] = (old_left + left * gain, old_right + right * gain)
    write_wave(AUDIO / "turbo_preview_drive.wav", preview)


if __name__ == "__main__":
    build_audio()
    print(f"Generated {len(list(AUDIO.glob('*.wav')))} WAV files under {AUDIO}")
