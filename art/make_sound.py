"""Maakt alle geluiden en muziek zelf: python3 art/make_sound.py (numpy en ffmpeg nodig).

Muziek: twee lagen van 16 maten die precies tegelijk lopen. `music` klinkt altijd, `party` komt erbij op het feest.
Alles in C, zodat de geluidjes bij de muziek passen."""
import os
import subprocess
import wave

import numpy as np

SR = 44100
BPM = 128                                 # gelijk aan BEAT in game/person.gd
BEAT = SR * 60 / BPM
LONG = int(BEAT * 64)
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "game", "sound")
rng = np.random.default_rng(3)


def hz(n):
    return 440 * 2 ** ((n - 69) / 12)


def secs(t):
    return np.arange(int(t * SR)) / SR


def band(x, lo=0, hi=SR):
    """Zacht filter in het frequentiebeeld; loopt rond, dus de lus blijft naadloos."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (f / hi) ** 4)
    if lo:
        g = g * (1 - 1 / (1 + (f / lo) ** 4))
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def fade(x, a=.002, r=.01):
    n, m = int(a * SR), int(r * SR)
    x = x.copy()
    x[:n] *= np.linspace(0, 1, n)
    x[-m:] *= np.linspace(1, 0, m)
    return x


def marimba(f, t=.7, bright=1.0):
    s = secs(t)
    return fade(np.sin(2 * np.pi * f * s) * np.exp(-s * 6.5) + .35 * bright * np.sin(2 * np.pi * f * 3.93 * s) * np.exp(-s * 18)
                + .12 * bright * np.sin(2 * np.pi * f * 9.2 * s) * np.exp(-s * 45))


def bell(f, t=1.1):
    s = secs(t)
    return fade(sum(a * np.sin(2 * np.pi * f * k * s) * np.exp(-s * d) for k, a, d in ((1, 1, 4), (2, .5, 5), (3.01, .28, 8), (5.4, .12, 14))))


def saw(f, t, voices=5, spread=.006):
    s = secs(t)
    out = np.zeros(len(s))
    top = min(24, int(9000 / f))
    for v in range(voices):
        g = f * (1 + spread * (v - (voices - 1) / 2) / max(1, voices - 1) * 2)
        ph = rng.random() * 6.28
        for k in range(1, top + 1):
            out += np.sin(2 * np.pi * g * k * s + ph * k) / k
    return out / voices


def bass(f, t):
    s = secs(t)
    return fade((np.sin(2 * np.pi * f * s) + .4 * np.sin(4 * np.pi * f * s) + .16 * np.sin(6 * np.pi * f * s)) * np.exp(-s * 2.2), .004, .03)


def kick(hard=1.0):
    s = secs(.32)
    return fade(np.sin(2 * np.pi * (48 * s + 120 / 28 * (1 - np.exp(-s * 28)))) * np.exp(-s * 11) + .25 * hard * rng.standard_normal(len(s)) * np.exp(-s * 350), .001)


def noise(t, decay, lo, hi):
    s = secs(t)
    return fade(band(rng.standard_normal(len(s)), lo, hi) * np.exp(-s * decay), .001)


def clap():
    s = secs(.25)
    env = sum(np.where(s > d, np.exp(-(s - d) * k), 0) for d, k in ((0, 160), (.011, 160), (.022, 24)))
    return fade(band(rng.standard_normal(len(s)), 900, 6500) * env, .001)


class Loop:
    def __init__(self):
        self.a = np.zeros((LONG, 2))

    def put(self, beat, x, vol=1.0, pan=0.0):
        """Staarten lopen door aan het begin van de lus."""
        at = (int(beat * BEAT) + np.arange(len(x))) % LONG
        for c, g in enumerate((np.sqrt((1 - pan) / 2), np.sqrt((1 + pan) / 2))):
            np.add.at(self.a[:, c], at, x * vol * g * 1.41)

    def space(self, much, t=1.1):
        s = secs(t)
        for c in range(2):
            ir = np.zeros(LONG)
            ir[:len(s)] = band(rng.standard_normal(len(s)) * np.exp(-s * 5.5 / t), 300, 5200)
            ir /= np.sqrt((ir ** 2).sum())
            self.a[:, c] += much * np.fft.irfft(np.fft.rfft(self.a[:, c]) * np.fft.rfft(ir), LONG)

    def duck(self, much):
        """Wijkt op elke tel even voor de basdrum."""
        ph = (np.arange(LONG) / BEAT) % 1
        self.a *= (1 - much * np.exp(-ph * 5.5))[:, None]


#         grondtoon en akkoord per maat
CHORDS = [(36, (60, 64, 67)), (43, (59, 62, 67)), (45, (60, 64, 69)), (41, (60, 65, 69))] * 2 \
    + [(41, (60, 65, 69)), (43, (59, 62, 67)), (40, (59, 64, 67)), (45, (60, 64, 69)), (41, (60, 65, 69)), (43, (62, 65, 71)), (36, (60, 64, 67)), (43, (59, 62, 67))]
# Eigen wijsje: (tel binnen 4 maten, noot, lengte in tellen)
TUNE_A = [(0, 79, 1), (1.5, 76, .5), (2, 79, .5), (2.5, 81, 1), (4, 79, .5), (4.5, 74, 1.5), (6.5, 76, .5), (7, 74, .5),
          (8, 72, 1), (9.5, 76, .5), (10, 79, .5), (10.5, 84, 1), (12, 81, .5), (12.5, 79, .5), (13, 77, .5), (13.5, 76, .5), (14, 74, 1.5)]
TUNE_B = [(0, 84, .5), (.5, 81, 1), (2, 77, .5), (2.5, 81, 1), (4, 83, .5), (4.5, 79, 1), (6, 74, .5), (6.5, 79, 1), (8, 83, .5), (8.5, 79, 1), (10, 76, .5),
          (10.5, 79, 1), (12, 81, .5), (12.5, 76, 1), (14, 72, .5), (14.5, 76, 1)]
TUNE_C = [(0, 81, .5), (.5, 84, 1), (2, 81, .5), (2.5, 77, 1), (4, 79, .5), (4.5, 83, 1), (6, 86, 1), (7, 83, .5), (8, 84, 2), (10.5, 79, .5), (11, 76, .5), (12, 74, 1), (13, 71, .5), (14, 74, 1)]


def music():
    calm, back = Loop(), Loop()
    for bar, (root, notes) in enumerate(CHORDS):
        t = bar * 4
        for b, l in ((0, .9), (1.5, .4), (2.5, .5), (3.5, .4)):
            calm.put(t + b, bass(hz(root + (12 if b == 3.5 else 0)), l * BEAT / SR * 1.2), .30)
        steps = [notes[0], notes[2], notes[1] + 12, notes[2], notes[0] + 12, notes[2], notes[1] + 12, notes[2]]
        for i, n in enumerate(steps):
            if (bar % 4 == 3 and i == 7) or i in (3,):
                continue
            calm.put(t + i * .5 + (.03 if i % 2 else 0), marimba(hz(n + 0), .6, .7), .17 + .05 * (i % 4 == 0), -.35 if i % 2 else .35)
        for n in notes:
            s = secs(4.2 * BEAT / SR)
            pad = sum(np.sin(2 * np.pi * hz(n) * d * s) + .2 * np.sin(4 * np.pi * hz(n) * d * s) for d in (.997, 1.003))
            back.put(t, pad * np.minimum(1, s * 5) * np.clip((s[-1] - s) * 5, 0, 1), .022, (n - 64) / 14)
        for b in (0, 2):
            calm.put(t + b, kick(.3), .30)
        for b in (1, 3):
            calm.put(t + b, noise(.09, 60, 1500, 7000), .13, .1)
        for i in range(16):
            calm.put(t + i / 4, noise(.05, 90, 6000, 15000), .05 if i % 4 == 2 else .022, -.2)
    # Af en toe een los klokje, zodat het tijdens het puzzelen niet verveelt.
    for b, n in ((6, 88), (14.5, 91), (22, 86), (30, 84), (38, 88), (45, 91), (54, 93), (61.5, 86)):
        calm.put(b, bell(hz(n)), .05, .5 if b % 4 else -.5)
    calm.a += back.a
    calm.space(.16)
    return calm


def party():
    drums, tones = Loop(), Loop()
    for bar, (root, notes) in enumerate(CHORDS):
        t = bar * 4
        for b in range(4):
            drums.put(t + b, kick(), .62)
            drums.put(t + b + .5, noise(.12, 34, 7000, 16000), .17, .15)
            tones.put(t + b + .5, bass(hz(root), .42 * BEAT / SR), .34)
        for b in (1, 3):
            drums.put(t + b, clap(), .42)
        if bar % 8 == 7:
            for i in range(8):
                drums.put(t + 2 + i / 4, clap(), .10 + .04 * i)
        for b in (0, .75, 1.5, 2.5, 3.25):
            for n in notes:
                s = band(saw(hz(n), .30), 180, 4200)
                tones.put(t + b, fade(s * np.exp(-secs(.30) * 7), .003, .03), .10, (n - 64) / 10)
    for start, tune in ((0, TUNE_A), (16, TUNE_A), (32, TUNE_B), (48, TUNE_C)):
        for b, n, l in tune:
            d = l * BEAT / SR
            s = secs(d + .06)
            x = band(saw(hz(n), d + .06, 3, .004), 200, 5200) * (.35 + .65 * np.exp(-s * 5))
            tones.put(start + b, fade(x, .004, .05), .15)
            tones.put(start + b, bell(hz(n), .5), .05, .3)
    tones.space(.20)
    tones.duck(.55)
    drums.a += tones.a
    return drums


def save_music(name, loop, level):
    x = loop.a / np.sqrt((loop.a ** 2).mean()) * level
    x = np.tanh(x * 1.1) / 1.1               # zachte begrenzing, geen gekraak
    p = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "1.5", p],
                   input=x.astype("<f4").tobytes(), check=True)
    print("%-8s %5.1f s  piek %.2f  %d kB" % (name, len(x) / SR, abs(x).max(), os.path.getsize(p) // 1024))


def mix(t, *parts):
    out = np.zeros(int(t * SR))
    for at, x, vol in parts:
        i = int(at * SR)
        n = min(len(x), len(out) - i)
        out[i:i + n] += x[:n] * vol
    return fade(out, .0005, .02)


def sweep(a, b, t, decay):
    s = secs(t)
    return fade(np.sin(2 * np.pi * np.cumsum(a + (b - a) * (1 - np.exp(-s / t * 4))) / SR) * np.exp(-s * decay), .002)


def effects():
    knock = lambda f: sweep(f * 1.5, f, .12, 34)
    yield "pick", mix(.12, (0, sweep(430, 820, .11, 22), .8), (0, noise(.02, 200, 2000, 9000), .25))
    yield "drop", mix(.16, (0, sweep(260, 120, .15, 26), .9), (0, noise(.03, 160, 700, 4000), .5))
    yield "slide", mix(.04, (0, sweep(1500, 1100, .035, 120), .5), (0, noise(.02, 260, 1500, 7000), .4))
    yield "go", mix(.9, (0, marimba(hz(72)), .6), (.075, marimba(hz(79)), .7), (.15, bell(hz(84), .7), .35))
    yield "steps", mix(.75, *[(.02 + i * .085 + .012 * (i % 2), noise(.05, 90, 250, 1700 + 500 * (i % 3)), .9 - .08 * i) for i in range(8)])
    yield "pop", mix(.1, (0, sweep(380, 900, .09, 30), .8))
    yield "button", mix(.1, (0, sweep(620, 480, .08, 40), .8), (0, noise(.015, 260, 2000, 8000), .3))
    yield "locked", mix(.26, (0, knock(170), .9), (.1, knock(140), .9))
    yield "unlock", mix(.9, (0, noise(.03, 150, 1500, 8000), .7), (.05, bell(hz(76), .8), .5), (.13, bell(hz(83), .7), .5), (.21, bell(hz(88), .6), .45))
    yield "tick", mix(.08, (0, sweep(1300, 980, .06, 60), .8))
    brass = lambda n, t: fade(band(saw(hz(n), t, 3, .004), 150, 3600) * np.minimum(1, secs(t) * 40) * np.exp(-secs(t) * 1.6), .004, .08)
    up = [(0, 67, .14), (.14, 72, .14), (.28, 76, .14), (.42, 79, .9), (.42, 76, .9), (.42, 72, .9)]
    yield "win", mix(1.7, *[(a, brass(n, t + .12), .34) for a, n, t in up], *[(.45 + i * .06, bell(hz(n), .8), .16) for i, n in enumerate((84, 88, 91, 96, 100))],
                     (.42, noise(1.0, 4, 3000, 14000), .14))
    yield "lose", mix(1.3, *[(i * .2, marimba(hz(n), .7, .4), .7) for i, n in enumerate((67, 65, 63, 60))], (.6, sweep(150, 90, .5, 7), .4))


def save_effect(name, x):
    x = x / abs(x).max() * .8
    p = os.path.join(OUT, name + ".wav")
    x = band(np.pad(x, (0, 200)), 0, 13000)[::1]
    with wave.open(p, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    print("%-8s %5.2f s  %d kB" % (name, len(x) / SR, os.path.getsize(p) // 1024))


os.makedirs(OUT, exist_ok=True)
for n, x in effects():
    save_effect(n, x)
save_music("music", music(), .11)
save_music("party", party(), .17)
