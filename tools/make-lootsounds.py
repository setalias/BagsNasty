#!/usr/bin/env python3
"""Makes the loot key's sounds: media/loot-*.ogg, all from plain sine waves.

The -big ones are louder and longer, for rare drops, rares and elites. Needs numpy and ffmpeg.
Run from the repo root: python3 tools/make-lootsounds.py
"""
import subprocess

import numpy as np

RATE = 44100


def tone(freq, seconds, fade, parts):
    """A struck note. parts: (times the frequency, strength, how much faster it fades)."""
    t = np.arange(int(RATE * seconds)) / RATE
    out = sum(a * np.sin(2 * np.pi * freq * m * t) * np.exp(-t * fade * f) for m, a, f in parts)
    return out * np.clip(t / 0.003, 0, 1) * np.clip((seconds - t) / 0.05, 0, 1)


def mix(notes, seconds):
    out = np.zeros(int(RATE * seconds))
    for at, note in notes:
        start = int(at * RATE)
        note = note[: len(out) - start]
        out[start : start + len(note)] += note
    return out


def save(name, wave, peak):
    wave = wave / np.abs(wave).max() * peak
    pcm = (wave * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(RATE), "-ac", "1", "-i", "-",
                    "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "4", f"media/{name}.ogg"], input=pcm, check=True)


BELL = [(1, 1, 1), (2.0, 0.35, 1.6), (3.01, 0.16, 2.4), (5.4, 0.06, 4)]
COIN = [(1, 1, 1), (1.47, 0.7, 1.2), (2.09, 0.5, 1.5), (2.83, 0.35, 2), (4.1, 0.2, 3)]

save("loot-chime", mix([(0, tone(1046.5, 0.7, 6, BELL)), (0.09, 0.8 * tone(1568, 0.6, 6, BELL))], 0.75), 0.30)
save("loot-chime-big", mix([(i * 0.09, tone(f, 1.4, 3.2, BELL)) for i, f in enumerate((784, 1046.5, 1318.5, 1568, 2093))], 1.8), 0.70)
save("loot-coin", mix([(0, tone(3100, 0.25, 22, COIN)), (0.055, 0.7 * tone(3650, 0.25, 20, COIN))], 0.32), 0.28)
rng = np.random.default_rng(7)
save("loot-coin-big", mix([(at, rng.uniform(0.5, 1) * tone(rng.uniform(2600, 4100), 0.4, 14, COIN))
                           for at in np.sort(rng.uniform(0, 0.55, 13))], 1.0), 0.65)


def square(freq, seconds, fade):
    """An 8-bit note."""
    t = np.arange(int(RATE * seconds)) / RATE
    wave = sum(np.sin(2 * np.pi * freq * k * t) / k for k in (1, 3, 5, 7, 9))
    return wave * np.exp(-t * fade) * np.clip(t / 0.002, 0, 1) * np.clip((seconds - t) / 0.03, 0, 1)


save("loot-bling", mix([(0, square(988, 0.07, 0)), (0.07, square(1319, 0.4, 7))], 0.5), 0.20)
save("loot-bling-big", mix([(i * 0.075, square(f, 0.075 if i < 5 else 0.8, 0 if i < 5 else 4))
                            for i, f in enumerate((659, 784, 988, 1319, 1568, 1976))], 1.2), 0.45)
