"""Makes every sound in assets/audio/ from scratch: no recordings, samples or AI audio.

    pip install numpy        (ffmpeg must also be on the path, for the crowd's .ogg files)
    python tools/audio/make_sounds.py [name ...]     e.g. kick crowd_goal; no name = all

Output is the same on every run. Sounds that repeat a lot come in numbered takes, which
SoundTakes picks from at random. Levels: every effect is matched to the same short-term loudness
here, so how loud each one is in the game is decided only by the tables in match_audio.gd,
crowd_audio.gd and ui_audio.gd. `python tools/audio/measure.py` checks the results.
"""
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

OUT = Path(__file__).resolve().parents[2] / "assets" / "audio"
SR = 44100
CROWD_SR = 32000

EFFECT_LOUDNESS = -14.0   # dBFS, loudest 50 ms
CROWD_LOUDNESS = -18.0    # dBFS, loudest 400 ms
PEAK = -1.0               # dBFS, never exceeded


# ── Building blocks ──────────────────────────────────────────────────────────────

def db(value):
    return 10.0 ** (value / 20.0)


def times(seconds, sr=SR):
    return np.arange(int(seconds * sr)) / sr


def band(signal, low, high, sr=SR, slope=2.0):
    """Keep `low`..`high` Hz, with soft edges."""
    freq = np.fft.rfftfreq(signal.shape[-1], 1.0 / sr)
    gain = 1.0 / np.sqrt(1.0 + (freq / high) ** (2 * slope))
    if low > 0.0:
        gain *= 1.0 / np.sqrt(1.0 + (low / np.maximum(freq, 1e-3)) ** (2 * slope))
    return np.fft.irfft(np.fft.rfft(signal) * gain, signal.shape[-1])


def noise(rng, seconds, low, high, sr=SR):
    out = band(rng.standard_normal(int(seconds * sr)), low, high, sr)
    return out / (np.sqrt(np.mean(out ** 2)) + 1e-12)


def hit(t, attack, decay):
    """A strike: `attack` seconds up, then dying away with time constant `decay`."""
    return np.clip(t / attack, 0.0, 1.0) * np.exp(-np.maximum(t - attack, 0.0) / decay)


def thump(t, start, end, fall, decay):
    """A body struck: a low tone that drops from `start` to `end` Hz."""
    freq = end + (start - end) * np.exp(-t / fall)
    return np.sin(2 * np.pi * np.cumsum(freq) / SR) * hit(t, 0.002, decay)


def ring(t, partials):
    """Struck metal or wood. `partials` is (Hz, level, decay)."""
    return sum(level * np.sin(2 * np.pi * f * t + i) * np.exp(-t / decay)
               for i, (f, level, decay) in enumerate(partials))


def later(signal, seconds, total):
    out = np.zeros(int(total * SR))
    at = int(seconds * SR)
    end = min(len(out), at + len(signal))
    out[at:end] = signal[:end - at]
    return out


# ── Ball and players ─────────────────────────────────────────────────────────────

def kick(rng):
    t = times(0.24)
    k = rng.uniform(0.93, 1.07)
    return (0.9 * thump(t, 260 * k, 88 * k, 0.022, 0.05)
            + 0.50 * noise(rng, 0.24, 450, 2600) * hit(t, 0.001, 0.016)
            + 0.10 * noise(rng, 0.24, 2500, 7000) * hit(t, 0.0005, 0.005))


def hand_pass(rng):
    t = times(0.16)
    k = rng.uniform(0.92, 1.08)
    return (0.55 * thump(t, 330 * k, 170 * k, 0.012, 0.028)
            + 0.34 * noise(rng, 0.16, 700 * k, 3200) * hit(t, 0.001, 0.014))


def solo(rng):
    t = times(0.16)
    k = rng.uniform(0.94, 1.06)
    return (0.8 * thump(t, 240 * k, 120 * k, 0.014, 0.034)
            + 0.24 * noise(rng, 0.16, 500, 2200) * hit(t, 0.001, 0.010))


def bounce(rng):
    t = times(0.24)
    k = rng.uniform(0.94, 1.06)
    hollow = np.sin(2 * np.pi * 262 * k * t) * hit(t, 0.002, 0.045)   # the air in the ball
    return (0.9 * thump(t, 170 * k, 84 * k, 0.02, 0.05) + 0.28 * hollow
            + 0.24 * noise(rng, 0.24, 300, 1800) * hit(t, 0.002, 0.018))


def catch(rng):
    """Two hands, a moment apart, then the chest."""
    total = 0.22
    t = times(total)
    slap = lambda level: level * noise(rng, total, 600, 2800) * hit(t, 0.001, 0.013)
    gap = rng.uniform(0.012, 0.022)
    return (slap(0.32) + later(slap(0.26), gap, total)
            + later(0.6 * thump(t, 190, 105, 0.02, 0.04), gap + 0.012, total))


def pickup(rng):
    t = times(0.16)
    return (0.22 * noise(rng, 0.16, 400, 2000) * hit(t, 0.012, 0.03)
            + 0.45 * thump(t, 180, 115, 0.02, 0.03))


def tackle(rng):
    """Bodies meeting hard: a deep thud with a crack on the front of it, a second, softer one as the
    weight follows, a slap at the ball and a scuff of the shirt."""
    total = 0.42
    t = times(total)
    k = rng.uniform(0.9, 1.1)
    scuff = noise(rng, total, 900, 3600) * hit(t, 0.03, 0.05)
    return (1.0 * thump(t, 165 * k, 50 * k, 0.03, 0.085)
            + 0.38 * noise(rng, total, 180, 1100) * hit(t, 0.001, 0.022)
            + later(0.42 * thump(t, 120 * k, 46 * k, 0.03, 0.07), rng.uniform(0.045, 0.065), total)
            + later(0.22 * noise(rng, total, 700, 3000) * hit(t, 0.001, 0.012), 0.022, total)
            + 0.09 * scuff)


def shoulder(rng):
    """Two shoulders: a short, dull thud through cloth."""
    total = 0.26
    t = times(total)
    k = rng.uniform(0.9, 1.1)
    return (0.95 * thump(t, 130 * k, 58 * k, 0.025, 0.055)
            + 0.30 * noise(rng, total, 150, 800) * hit(t, 0.003, 0.03)
            + 0.05 * noise(rng, total, 900, 2800) * hit(t, 0.02, 0.04))


def fall(rng):
    """A player hitting the turf."""
    total = 0.42
    t = times(total)
    one = 0.9 * thump(t, 110, 52, 0.03, 0.075) + 0.4 * noise(rng, total, 180, 1200) * hit(t, 0.004, 0.05)
    return one + later(0.45 * one, rng.uniform(0.08, 0.11), total)


def block(rng):
    t = times(0.26)
    return (0.9 * thump(t, 260, 95, 0.015, 0.05)
            + 0.42 * noise(rng, 0.26, 400, 2400) * hit(t, 0.001, 0.022))


def save(rng):
    """Leather into gloves: a big, close slap."""
    t = times(0.28)
    return (0.8 * thump(t, 230, 88, 0.02, 0.06)
            + 0.5 * noise(rng, 0.28, 500, 3400) * hit(t, 0.001, 0.02)
            + 0.08 * noise(rng, 0.28, 300, 1500) * hit(t, 0.01, 0.07))


def post(rng):
    """The ball off a hollow metal upright."""
    t = times(0.9)
    k = rng.uniform(0.97, 1.03)
    tone = ring(t, [(318 * k, 1.0, 0.16), (846 * k, 0.6, 0.20), (1612 * k, 0.38, 0.14),
                    (2570 * k, 0.2, 0.08), (3710 * k, 0.1, 0.05)]) * np.clip(t / 0.001, 0, 1)
    return (0.5 * tone + 0.6 * thump(t, 220, 100, 0.015, 0.04)
            + 0.16 * noise(rng, 0.9, 800, 3500) * hit(t, 0.001, 0.008))


def net(rng):
    """The swish of the net taking the ball, then settling."""
    total = 0.6
    t = times(total)
    rattle = 0.65 + 0.35 * np.interp(t, np.linspace(0, total, 60), rng.uniform(-1, 1, 60))
    return (0.5 * noise(rng, total, 1300, 5200) * hit(t, 0.03, 0.10) * rattle
            + 0.35 * thump(t, 130, 70, 0.03, 0.05))


# ── Whistle ──────────────────────────────────────────────────────────────────────

def blast(rng, seconds):
    """A pea whistle: two close tones, chopped by the pea, with breath around them."""
    t = times(seconds)
    pea = 0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(38 + 3 * np.sin(2 * np.pi * 3 * t)) / SR)
    rise = 1.0 - 0.06 * np.exp(-t / 0.02)
    wobble = 1.0 + 0.012 * (pea - 0.5)
    phase = 2 * np.pi * np.cumsum(rise * wobble) / SR
    tone = np.sin(2340 * phase) + 0.7 * np.sin(2475 * phase) + 0.12 * np.sin(4680 * phase)
    air = noise(rng, seconds, 1800, 4200)
    env = np.clip(t / 0.012, 0, 1) * np.clip((seconds - t) / 0.04, 0, 1)
    return (tone * (0.45 + 0.55 * pea) + 0.16 * air) * env


def whistle(rng, lengths, gap=0.13):
    parts = []
    for seconds in lengths:
        parts += [blast(rng, seconds), np.zeros(int(gap * SR))]
    dry = np.concatenate(parts + [np.zeros(int(0.25 * SR))])
    return dry + 0.10 * echo(dry, rng, 0.12, SR)


# ── Menus ────────────────────────────────────────────────────────────────────────

def note(freq, seconds, decay):
    t = times(seconds)
    return (np.sin(2 * np.pi * freq * t) + 0.18 * np.sin(4 * np.pi * freq * t)) * hit(t, 0.003, decay)


def ui_move(rng):
    return note(620, 0.07, 0.014)


def ui_accept(rng):
    return note(587, 0.2, 0.035) + later(note(880, 0.14, 0.04), 0.055, 0.2)


def ui_back(rng):
    return note(587, 0.2, 0.03) + later(note(392, 0.14, 0.04), 0.055, 0.2)


# ── Crowd ────────────────────────────────────────────────────────────────────────
# Real voices, in the sense that each is a buzzing source with its own pitch, shaped by the
# resonances of a mouth, then stood in a big open ground.

VOWELS = {
    "a": ((750, 1.0, 130), (1250, 0.6, 150), (2600, 0.25, 220)),
    "e": ((520, 1.0, 110), (1850, 0.5, 170), (2600, 0.3, 220)),
    "o": ((480, 1.0, 110), (880, 0.6, 130), (2500, 0.10, 220)),
    "u": ((340, 1.0, 90), (760, 0.35, 120), (2300, 0.05, 220)),
}


def mouth(signal, vowel):
    freq = np.fft.rfftfreq(len(signal), 1.0 / CROWD_SR)
    gain = sum(level / (1.0 + ((freq - f) / width) ** 2) for f, level, width in VOWELS[vowel])
    return np.fft.irfft(np.fft.rfft(signal) * gain, len(signal))


def buzz(rng, pitch):
    """A voice's source for a pitch contour (Hz per sample), rough like a shout."""
    jitter = np.interp(np.arange(len(pitch)), np.linspace(0, len(pitch), max(4, len(pitch) // 900)),
                       rng.normal(0, 0.018, max(4, len(pitch) // 900)))
    phase = np.cumsum(pitch * (1.0 + jitter)) / CROWD_SR + rng.random()
    saw = 2.0 * (phase % 1.0) - 1.0
    return saw + 0.25 * rng.standard_normal(len(pitch))


def base_pitch(rng):
    return rng.uniform(105, 170) if rng.random() < 0.6 else rng.uniform(190, 290)


def echo(signal, rng, decay, sr):
    """The ground around the sound: a tail of noise that dies away and darkens."""
    n = int(decay * 4 * sr)
    tail = band(rng.standard_normal(n), 150, 2600, sr) * np.exp(-np.arange(n) / sr / decay)
    tail /= np.sqrt(np.sum(tail ** 2))
    size = len(signal) + n
    return np.fft.irfft(np.fft.rfft(signal, size) * np.fft.rfft(tail, size), size)[:len(signal)]


def place(stereo, voice, start, pan, level):
    at = int(start * CROWD_SR)
    end = min(stereo.shape[1], at + len(voice))
    if end > at:
        angle = (pan + 1) * np.pi / 4
        stereo[0, at:end] += level * np.cos(angle) * voice[:end - at]
        stereo[1, at:end] += level * np.sin(angle) * voice[:end - at]


def ground(stereo, rng, wet, top):
    """Put a crowd at a distance: mostly echo, with the highs gone."""
    out = np.stack([side + wet * echo(side, rng, 0.35, CROWD_SR) for side in stereo])
    return band(out, 130, top, CROWD_SR, 1.5)


def shout(rng, vowel, seconds, contour, lift):
    """One person's shout. `contour` is (time 0..1, pitch multiple) points."""
    n = int(seconds * CROWD_SR)
    x = np.linspace(0, 1, n)
    pitch = base_pitch(rng) * lift * np.interp(x, *zip(*contour))
    env = np.interp(x, [0, rng.uniform(0.05, 0.15), rng.uniform(0.45, 0.7), 1], [0, 1, 0.75, 0]) ** 1.3
    voice = mouth(buzz(rng, pitch), vowel) * env
    return voice / (np.sqrt(np.mean(voice ** 2)) + 1e-9)


def claps(rng, stereo, start, end, rate, level):
    """`rate` claps a second between `start` and `end`, thinning out towards the end."""
    count = int(rate * (end - start))
    for _ in range(count):
        when = start + (end - start) * rng.beta(1.3, 2.0)
        t = times(0.05, CROWD_SR)
        centre = rng.uniform(900, 2200)
        one = noise(rng, 0.05, centre * 0.7, centre * 1.5, CROWD_SR) * hit(t, 0.001, rng.uniform(0.005, 0.011))
        place(stereo, one, when, rng.uniform(-1, 1), level * rng.uniform(0.4, 1.0))


def swell(n, points):
    x = np.arange(n) / CROWD_SR
    return np.interp(x, *zip(*points))


def crowd_burst(rng, seconds, voices, vowels, contour, lift, spread, length, roar, clap_rate=0):
    """A crowd reacting: many shouts starting over `spread` seconds, over a wash of noise."""
    n = int(seconds * CROWD_SR)
    stereo = np.zeros((2, n))
    for _ in range(voices):
        start = min(rng.gamma(2.0, spread / 3.0), seconds * 0.45)
        long = min(rng.uniform(*length), seconds - start)
        voice = shout(rng, rng.choice(vowels), long, contour, lift * rng.uniform(0.92, 1.12))
        place(stereo, voice, start, rng.uniform(-1, 1), rng.uniform(0.3, 1.0))
    wash_level = roar * np.sqrt(voices) * 0.5
    shape = swell(n, [(0, 0), (0.12 + spread, 1), (seconds * 0.45, 0.6), (seconds, 0)])
    for side in stereo:
        side += wash_level * shape * noise(rng, n / CROWD_SR, 350, 2400, CROWD_SR)[:n]
    if clap_rate:
        claps(rng, stereo, 0.4, seconds - 0.1, clap_rate, 0.9 * np.sqrt(voices) * 0.5)
    out = ground(stereo, rng, 0.9, 5200)
    return out * swell(n, [(0, 0), (0.03, 1), (seconds * 0.6, 1), (seconds, 0)])


def crowd_point(rng):
    return crowd_burst(rng, 2.8, 70, ["a", "e"], [(0, 0.85), (0.2, 1.15), (1, 0.85)],
                       1.7, 0.28, (0.6, 1.7), 0.5, clap_rate=90)


def crowd_goal(rng):
    return crowd_burst(rng, 5.5, 150, ["a", "a", "e", "o"], [(0, 0.8), (0.15, 1.2), (0.6, 1.1), (1, 0.8)],
                       2.0, 0.30, (1.2, 3.6), 0.8, clap_rate=70)


def crowd_roar(rng):
    """A save, or a score that turns a match: everybody at once, and gone sooner than for a goal."""
    return crowd_burst(rng, 3.4, 120, ["a", "a", "e"], [(0, 0.85), (0.1, 1.25), (0.5, 1.1), (1, 0.8)],
                       1.95, 0.14, (0.8, 2.2), 0.7, clap_rate=80)


def crowd_cheer(rng):
    """A ball won back: a short shout from some of them, and a few claps."""
    return crowd_burst(rng, 1.7, 45, ["a", "e"], [(0, 0.9), (0.2, 1.15), (1, 0.8)],
                       1.6, 0.2, (0.4, 0.9), 0.35, clap_rate=60)


def crowd_clap(rng):
    """Clapping in time to lift a team, a little faster as it goes on, with a shout on every fourth."""
    seconds = 6.5
    stereo = np.zeros((2, int(seconds * CROWD_SR)))
    hands = [(rng.uniform(-1, 1), rng.uniform(900, 2200), rng.normal(0, 0.022)) for _ in range(110)]
    at, gap, beat = 0.15, 0.56, 0
    while at < seconds - 0.7:
        joined = 0.35 + 0.65 * min(1.0, beat / 4)
        for pan, centre, late in hands:
            if rng.random() > joined:
                continue
            t = times(0.05, CROWD_SR)
            one = noise(rng, 0.05, centre * 0.7, centre * 1.5, CROWD_SR) * hit(t, 0.001, rng.uniform(0.005, 0.011))
            place(stereo, one, max(0.0, at + late + rng.normal(0, 0.012)), pan, rng.uniform(0.5, 1.0))
        if beat % 4 == 3:
            for _ in range(30):
                place(stereo, shout(rng, "a", rng.uniform(0.25, 0.4), [(0, 1.0), (0.3, 1.1), (1, 0.8)], 1.6),
                      at + rng.uniform(0, 0.06), rng.uniform(-1, 1), 0.35)
        at, gap, beat = at + gap, max(0.40, gap * 0.975), beat + 1
    return ground(stereo, rng, 0.45, 6000) * swell(stereo.shape[1], [(0, 1), (5.4, 1), (seconds, 0)])


def crowd_ooh(rng):
    """A near thing: up, then down."""
    return crowd_burst(rng, 2.0, 70, ["o", "u"], [(0, 0.95), (0.25, 1.2), (1, 0.72)],
                       1.35, 0.16, (0.8, 1.5), 0.35)


def crowd_groan(rng):
    """A decision or a miss they don't like: low and falling."""
    return crowd_burst(rng, 1.9, 60, ["o", "a"], [(0, 1.0), (0.2, 1.05), (1, 0.68)],
                       1.1, 0.24, (0.7, 1.4), 0.3)


def crowd_applause(rng):
    stereo = np.zeros((2, int(6.0 * CROWD_SR)))
    claps(rng, stereo, 0.0, 5.6, 330, 1.0)
    for _ in range(28):
        place(stereo, shout(rng, rng.choice(["a", "e"]), rng.uniform(0.5, 1.2),
                            [(0, 0.9), (0.3, 1.15), (1, 0.85)], 1.7),
              rng.uniform(0, 4.0), rng.uniform(-1, 1), 0.10)
    return ground(stereo, rng, 0.5, 6000) * swell(stereo.shape[1], [(0, 0), (0.5, 1), (3.0, 0.9), (6.0, 0)])


def looped(stereo, fade):
    """Fold the last `fade` seconds over the first, so the end runs into the start."""
    n = int(fade * CROWD_SR)
    ramp = np.linspace(0, np.pi / 2, n)
    out = stereo[:, :-n].copy()
    out[:, :n] = out[:, :n] * np.sin(ramp) + stereo[:, -n:] * np.cos(ramp)
    return out


def crowd_murmur(rng):
    """The ground at rest: a few hundred people talking, no one voice clear."""
    seconds, fade = 22.0, 2.0
    n = int((seconds + fade) * CROWD_SR)
    stereo = np.zeros((2, n))
    x = np.arange(n) / CROWD_SR
    for _ in range(56):
        knots = np.arange(0, seconds + fade + 0.3, rng.uniform(0.17, 0.26))
        pitch = base_pitch(rng) * np.interp(x, knots, rng.uniform(0.85, 1.25, len(knots)))
        talk = rng.uniform(0, 1, len(knots)) ** 1.5
        talk *= np.repeat(rng.random(len(knots) // 8 + 1) < 0.7, 8)[:len(knots)]   # pauses
        source = buzz(rng, pitch)
        voice = sum(mouth(source, v) * np.interp(x, knots, talk * rng.uniform(0.1, 1, len(knots)))
                    for v in ("a", "e", "o"))
        place(stereo, voice / np.sqrt(np.mean(voice ** 2)), 0, rng.uniform(-1, 1), rng.uniform(0.4, 1.0))
    for side in stereo:
        side += 1.4 * noise(rng, n / CROWD_SR, 250, 1400, CROWD_SR)[:n]
    return looped(ground(stereo, rng, 1.1, 2800), fade)


def crowd_buzz(rng):
    """The ground on its feet: played over the murmur as an attack nears goal."""
    seconds, fade = 14.0, 1.5
    n = int((seconds + fade) * CROWD_SR)
    stereo = np.zeros((2, n))
    for _ in range(420):
        voice = shout(rng, rng.choice(["a", "e", "o"]), rng.uniform(0.4, 1.3),
                      [(0, 0.9), (0.3, 1.15), (1, 0.85)], rng.uniform(1.3, 1.9))
        place(stereo, voice, rng.uniform(0, seconds + fade - 0.2), rng.uniform(-1, 1), rng.uniform(0.2, 1.0))
    for side in stereo:
        side += 2.0 * noise(rng, n / CROWD_SR, 350, 2000, CROWD_SR)[:n]
    return looped(ground(stereo, rng, 1.1, 3800), fade)


def parade(rng):
    """The drums of a marching band in the open: 125 beats a minute, eight bars round and round."""
    beat, beats, tail = 60 / 125, 16, 1.0
    total = beat * beats + tail
    dry = np.zeros(int(total * SR))

    def snare(at, level):
        t = times(0.16)
        skin = 0.5 * np.sin(2 * np.pi * 196 * t) * hit(t, 0.001, 0.03)
        wires = noise(rng, 0.16, 1800, 8000) * hit(t, 0.001, 0.045)
        dry[:] += later(level * (skin + 0.6 * wires), max(0.0, at + rng.normal(0, 0.003)), total)

    for b in range(beats):
        at = b * beat
        if b % 2 == 0 or b % 8 == 7:
            dry += later((1.5 if b % 4 == 0 else 1.1) * thump(times(0.5), 95, 58, 0.03, 0.14), at, total)
        last = b % 8
        if last in (3, 6, 7):   # a roll into the next beat
            for i in range(8):
                snare(at + i * beat / 8, (0.8 if i == 0 else 0.25 + 0.03 * i))
        else:
            for part, level in ((0, 0.8), (0.5, 0.4), (0.75, 0.5)):
                snare(at + part * beat, level)
    dry += 0.35 * echo(dry, rng, 0.5, SR)[:len(dry)]
    n = int(beat * beats * SR)
    out = dry[:n].copy()
    out[:len(dry) - n] += dry[n:]   # what rings on is heard as it starts again
    x = np.arange(int(beat * beats * CROWD_SR)) / CROWD_SR
    out = np.interp(x, np.arange(n) / SR, band(out, 40, 9000))
    return np.array([out, out])


# ── Weather ──────────────────────────────────────────────────────────────────────

def weather_rain(rng):
    """Steady rain on grass and jackets: a soft hiss, with drops near the listener."""
    seconds, fade = 12.0, 1.0
    n = int((seconds + fade) * CROWD_SR)
    stereo = np.array([0.8 * noise(rng, n / CROWD_SR, 900, 7000, CROWD_SR)[:n]
                       + 0.5 * noise(rng, n / CROWD_SR, 250, 1100, CROWD_SR)[:n] for _ in range(2)])
    for _ in range(1500):
        t = times(0.03, CROWD_SR)
        drop = np.sin(2 * np.pi * rng.uniform(900, 3400) * t) * np.exp(-t / rng.uniform(0.002, 0.007))
        at, pan = rng.integers(0, n - len(t)), rng.uniform(0, 1)
        level = rng.uniform(0.5, 2.6)
        stereo[0, at:at + len(t)] += level * (1 - pan) * drop
        stereo[1, at:at + len(t)] += level * pan * drop
    return looped(stereo, fade)


def weather_wind(rng):
    """Gusts across an open field."""
    seconds, fade = 16.0, 2.0
    n = int((seconds + fade) * CROWD_SR)
    t = np.arange(n) / CROWD_SR
    stereo = np.zeros((2, n))
    for low, high, level in [(80, 260, 1.0), (260, 600, 0.55), (600, 1300, 0.22)]:
        for side in stereo:
            gust = sum(np.sin(2 * np.pi * rng.uniform(0.05, 0.3) * t + rng.uniform(0, 6.3)) for _ in range(4)) / 4
            side += level * (0.35 + 0.65 * np.clip(0.5 + gust, 0, 1) ** 1.6) * noise(rng, n / CROWD_SR, low, high, CROWD_SR)[:n]
    return looped(stereo, fade)


# ── Files ────────────────────────────────────────────────────────────────────────

# name: (maker, takes)
EFFECTS = {
    "kick": (kick, 4), "hand_pass": (hand_pass, 4), "solo": (solo, 4), "bounce": (bounce, 4),
    "catch": (catch, 4), "pickup": (pickup, 3), "tackle": (tackle, 4), "shoulder": (shoulder, 4), "fall": (fall, 2),
    "block": (block, 2), "save": (save, 2), "post": (post, 2), "net": (net, 2),
    "whistle_short": (lambda rng: whistle(rng, [0.22]), 2),
    "whistle_foul": (lambda rng: whistle(rng, [0.55]), 2),
    "whistle_half": (lambda rng: whistle(rng, [0.35, 0.85]), 1),
    "whistle_full": (lambda rng: whistle(rng, [0.35, 0.35, 1.1]), 1),
    "ui_move": (ui_move, 1), "ui_accept": (ui_accept, 1), "ui_back": (ui_back, 1),
}
CROWD = {
    "crowd_murmur": (crowd_murmur, 1), "crowd_buzz": (crowd_buzz, 1),
    "crowd_point": (crowd_point, 3), "crowd_goal": (crowd_goal, 2), "crowd_ooh": (crowd_ooh, 3),
    "crowd_roar": (crowd_roar, 3), "crowd_cheer": (crowd_cheer, 3), "crowd_clap": (crowd_clap, 2),
    "crowd_groan": (crowd_groan, 2), "crowd_applause": (crowd_applause, 1),
    "parade": (parade, 1), "weather_rain": (weather_rain, 1), "weather_wind": (weather_wind, 1),
}


def loudest(signal, window, sr):
    """RMS of the loudest `window` seconds, over all channels."""
    power = np.mean(np.atleast_2d(signal) ** 2, axis=0)
    n = min(int(window * sr), len(power))
    total = np.concatenate([[0.0], np.cumsum(power)])
    return np.sqrt(np.max(total[n:] - total[:-n]) / n)


def level(signal, target, window, sr):
    """Bring a sound to `target` loudness, rounding off peaks that would pass PEAK."""
    out = signal
    for _ in range(4):
        out = out * db(target) / loudest(out, window, sr)
        out = np.tanh(out / db(PEAK)) * db(PEAK)
    return out


def write_wav(path, signal, sr):
    data = (np.atleast_2d(signal).T * 32767).round().astype("<i2")
    with wave.open(str(path), "wb") as f:
        f.setnchannels(data.shape[1])
        f.setsampwidth(2)
        f.setframerate(sr)
        f.writeframes(data.tobytes())


def main(names):
    unknown = set(names) - set(EFFECTS) - set(CROWD)
    if unknown:
        sys.exit("Unknown sound: " + ", ".join(sorted(unknown)))
    OUT.mkdir(parents=True, exist_ok=True)
    for table in (EFFECTS, CROWD):
        for name, (maker, takes) in table.items():
            if names and name not in names:
                continue
            for take in range(takes):
                rng = np.random.default_rng([take, *name.encode()])
                path = OUT / (f"{name}_{take + 1}" if takes > 1 else name)
                if table is EFFECTS:
                    sound = level(maker(rng), EFFECT_LOUDNESS, 0.05, SR)
                    sound[-200:] *= np.linspace(1, 0, 200)   # never end on a click
                    write_wav(path.with_suffix(".wav"), sound, SR)
                else:
                    sound = level(maker(rng), CROWD_LOUDNESS, 0.4, CROWD_SR)
                    temp = path.with_suffix(".tmp.wav")
                    write_wav(temp, sound, CROWD_SR)
                    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", temp, "-map_metadata", "-1",
                                    "-fflags", "+bitexact", "-flags:a", "+bitexact",
                                    "-c:a", "libvorbis", "-q:a", "3", path.with_suffix(".ogg")], check=True)
                    temp.unlink()
                print(path.name)


if __name__ == "__main__":
    main(sys.argv[1:])
