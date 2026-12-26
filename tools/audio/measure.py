"""Checks the sounds in assets/audio/ by measurement, and exits with an error if one is off.

    python tools/audio/measure.py [recording.wav]

Prints length, peak, loudness (loudest 50 ms, and the same weighted for how the ear hears
pitch) and the pitch where the energy is centred. Fails on clipping, a constant offset, a
click at the end, silence at the start of an effect, or a jump where a loop repeats. Give it
a recording of a match (see "Sound" in CLAUDE.md) to see how loud a match is, second by second.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np

AUDIO = Path(__file__).resolve().parents[2] / "assets" / "audio"
SR = 44100
LOOPS = ("crowd_murmur", "crowd_buzz")


def read(path):
    """Any audio file as an array of (channels, samples)."""
    channels = int(subprocess.run(["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries",
                                   "stream=channels", "-of", "csv=p=0", path],
                                  check=True, capture_output=True, text=True).stdout)
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ar", str(SR), "-"],
                         check=True, capture_output=True).stdout
    return np.frombuffer(raw, "<f4").reshape(-1, channels).T.astype(float)


def to_db(value):
    return 20.0 * np.log10(max(value, 1e-9))


def a_weighted(signal):
    f2 = np.fft.rfftfreq(signal.shape[1], 1.0 / SR) ** 2
    gain = (1.2589 * 12194.0 ** 2 * f2 ** 2
            / ((f2 + 20.6 ** 2) * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194.0 ** 2)))
    return np.fft.irfft(np.fft.rfft(signal) * gain, signal.shape[1])


def loudness(signal, window):
    """RMS of each `window` seconds, over both channels."""
    n = int(window * SR)
    power = np.concatenate([[0.0], np.cumsum(np.mean(signal ** 2, axis=0))])
    return np.sqrt(np.maximum(power[n:] - power[:-n], 0.0) / n)


def faults(name, sound):
    """What is wrong with a sound, if anything."""
    found = []
    level = np.abs(sound).max(axis=0)
    if level.max() > 0.99:
        found.append("clips")
    if abs(sound.mean()) > 0.01:
        found.append("constant offset")
    if name in LOOPS:
        step = np.abs(np.diff(sound, axis=1)).max()
        if np.abs(sound[:, 0] - sound[:, -1]).max() > step:
            found.append("jumps where it repeats")
        whole = np.sqrt(np.mean(sound ** 2))
        for edge in (sound[:, :SR // 2], sound[:, -SR // 2:]):
            if abs(to_db(np.sqrt(np.mean(edge ** 2))) - to_db(whole)) > 3.0:
                found.append("changes level where it repeats")
    else:
        if level[-40:].max() > 0.02:
            found.append("ends on a click")
        if not name.startswith("crowd") and np.argmax(level > 0.1) > 0.02 * SR:
            found.append("starts late")
    return found


def describe(path):
    sound = read(path)
    power = np.abs(np.fft.rfft(sound.mean(axis=0))) ** 2
    centre = np.sum(power * np.fft.rfftfreq(sound.shape[1], 1.0 / SR)) / np.sum(power)
    found = faults(path.stem, sound)
    print(f"{path.stem:18}{sound.shape[1] / SR:7.2f} s{to_db(np.abs(sound).max()):8.1f}"
          f"{to_db(loudness(sound, 0.05).max()):8.1f}{to_db(loudness(a_weighted(sound), 0.05).max()):8.1f}"
          f"{centre:8.0f} Hz  {', '.join(found)}")
    return bool(found)


def timeline(path):
    sound = read(path)
    print("second   loudest 50 ms   average   peak")
    for second in range(sound.shape[1] // SR):
        part = sound[:, second * SR:(second + 1) * SR]
        print(f"{second:6}{to_db(loudness(part, 0.05).max()):13.1f}"
              f"{to_db(np.sqrt(np.mean(part ** 2))):12.1f}{to_db(np.abs(part).max()):8.1f}")


if __name__ == "__main__":
    if len(sys.argv) > 1:
        timeline(sys.argv[1])
    else:
        print(f"{'sound':18}{'length':>9}{'peak':>8}{'loud':>8}{'heard':>8}{'centre':>11}")
        files = sorted(AUDIO.glob("*.wav")) + sorted(AUDIO.glob("*.ogg"))
        sys.exit(any([describe(path) for path in files]))
