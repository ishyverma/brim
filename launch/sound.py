"""The sound of the launch film, made from nothing: no samples, nobody else's music. "Happy Birthday" belongs to everyone.
   python3 sound.py out.wav"""
import sys
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, fftconvolve, sosfilt

SR, LONG = 48000, 57.0
N = int(SR * LONG)
rng = np.random.default_rng(25)
buses = {k: np.zeros((N + SR * 4, 2)) for k in ("drums", "tune", "bass", "pad", "fx")}
F0 = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def hz(name):  # "Bb4"
    return 440 * 2 ** ((12 * (int(name[-1]) + 1) + F0[name[0]] + (name[1] == "b") * -1 + (name[1] == "#") - 69) / 12)


def time(s): return np.arange(int(SR * s)) / SR
def fade(x, a=0.002, b=0.01):
    n, m = max(1, int(a * SR)), max(1, int(b * SR)); x[:n] *= np.linspace(0, 1, n); x[-m:] *= np.linspace(1, 0, m); return x
def band(x, lo=None, hi=None, order=2):
    if lo and hi: s = butter(order, [lo, hi], "band", fs=SR, output="sos")
    elif lo: s = butter(order, lo, "high", fs=SR, output="sos")
    else: s = butter(order, hi, "low", fs=SR, output="sos")
    return sosfilt(s, x)
def noise(s): return rng.standard_normal(int(SR * s))
def swept(freq): return np.sin(2 * np.pi * np.cumsum(freq) / SR)
def add(bus, at, x, vol=1.0, pan=0.0):
    i = int(at * SR)
    if i < 0 or i >= N: return
    b = buses[bus]; x = x[: len(b) - i]; a = (pan + 1) * np.pi / 4
    b[i:i + len(x), 0] += x * vol * np.cos(a) * 1.414; b[i:i + len(x), 1] += x * vol * np.sin(a) * 1.414


# ---- instruments
def box_note(f, s=1.6, old=0.0):
    t = time(s); w = 1 + old * 0.004 * np.sin(2 * np.pi * 5.1 * t + rng.uniform(0, 6))
    out = sum(a * np.sin(2 * np.pi * np.cumsum(f * r * w) / SR) * np.exp(-t * d) for r, a, d in ((1, 1, 3.2), (2.0, 0.28, 5), (3.01, 0.22, 7), (5.42, 0.16, 13), (8.9, 0.07, 22)))
    return fade(out + band(noise(s), 3000) * np.exp(-t * 180) * 0.12, 0.001, 0.1)
def pluck(f, s=0.5, bright=1.0):  # a marimba with a little synth in it
    t = time(s)
    out = np.sin(2 * np.pi * f * t) * np.exp(-t * 7) + 0.4 * bright * np.sin(2 * np.pi * 3.93 * f * t) * np.exp(-t * 26) + 0.22 * bright * np.sign(np.sin(2 * np.pi * f * t)) * np.exp(-t * 14)
    return fade(band(out, None, min(9000, f * 9)), 0.001, 0.05)
def pizz(f, s=0.35):
    t = time(s); out = sum(np.sin(2 * np.pi * f * k * t) * np.exp(-t * (9 + 5 * k)) / k for k in range(1, 7)); return fade(out + band(noise(s), 400, 2500) * np.exp(-t * 130) * 0.25, 0.001, 0.05)
def bass(f, s):
    t = time(s); saw = sum(np.sin(2 * np.pi * f * k * t) / k * np.exp(-t * k * 1.6) for k in range(1, 9)); return fade(np.tanh((saw * 0.8 + np.sin(2 * np.pi * f * t)) * 1.3) * np.exp(-t * 1.8), 0.004, 0.03)
def pad(fs, s):
    t = time(s); out = np.zeros((len(t), 2))
    for f in fs:
        for c, d in ((0, 0.9965), (1, 1.0035), (0, 1.002), (1, 0.998)):
            out[:, c] += sum(np.sin(2 * np.pi * f * d * k * t + rng.uniform(0, 6)) / k ** 1.5 for k in range(1, 7))
    env = np.minimum(1, t / 0.25) * np.minimum(1, (s - t) / 0.3); return out * env[:, None]
def kick(): t = time(0.34); return fade(np.tanh(swept(46 + 130 * np.exp(-t * 38)) * np.exp(-t * 9.5) * 1.9) + band(noise(0.34), 2500) * np.exp(-t * 300) * 0.25)
def clap(): t = time(0.24); e = sum(np.where(t >= d, np.exp(-(t - d) * k), 0) for d, k in ((0, 220), (0.011, 220), (0.022, 24))); return fade(band(noise(0.24), 900, 6500) * e * 0.8)
def hat(s=0.05): t = time(max(s * 2, 0.06)); return fade(band(noise(max(s * 2, 0.06)), 8000) * np.exp(-t / s * 2.2))
def snare(): t = time(0.2); return fade(band(noise(0.2), 1200, 9000) * np.exp(-t * 22) * 0.7 + swept(180 + 90 * np.exp(-t * 60)) * np.exp(-t * 26) * 0.7)
def sung(f, s=0.16, vowel=(700, 1150), slide=0.0):  # the small voice of Brim
    t = time(s); g = swept(f * (1 + slide * t / s) * (1 + 0.012 * np.sin(2 * np.pi * 7 * t))); src = np.sign(g) * 0.4 + g
    out = band(src, vowel[0] * 0.75, vowel[0] * 1.3) * 1.2 + band(src, vowel[1] * 0.85, vowel[1] * 1.2) + 0.3 * g
    out = fade(out * np.sin(np.pi * np.clip(t / s, 0, 1)) ** 0.6, 0.008, 0.03); return out / np.abs(out).max() * 0.8
# ---- noises
def pop(f=520): t = time(0.09); return fade(swept(f * (0.7 + 1.1 * np.minimum(1, t / 0.045))) * np.exp(-t * 38), 0.002)
def whoosh(s=0.45, lo=300, hi=5200):
    x, t, out = noise(s), np.linspace(0, 1, int(SR * s)), np.zeros(int(SR * s)); steps = 12
    for k in range(steps):
        c = lo * (hi / lo) ** (np.sin(np.pi * (k + 0.5) / steps)); w = np.clip(1 - np.abs(t * steps - k - 0.5), 0, 1); out += band(x, c * 0.7, min(c * 1.5, 20000)) * w
    return fade(out * np.sin(np.pi * t) ** 1.4, 0.01, 0.05)
def tick(f=2400): t = time(0.03); return fade(np.sin(2 * np.pi * f * t) * np.exp(-t * 220) + band(noise(0.03), 4000) * np.exp(-t * 400) * 0.4)
def boom(): t = time(1.0); return fade(np.tanh(swept(34 + 95 * np.exp(-t * 14)) * np.exp(-t * 4.2) * 2) + band(noise(1.0), None, 900) * np.exp(-t * 16) * 0.8)
def glassy(f): t = time(0.5); return fade(sum(np.sin(2 * np.pi * f * r * t) * np.exp(-t * d) for r, d in ((1, 14), (1.51, 18), (2.37, 24), (3.8, 34))) * 0.5)
def knock(f): t = time(0.1); return fade(np.sin(2 * np.pi * f * t) * np.exp(-t * 50) + band(noise(0.1), 500, 4000) * np.exp(-t * 90) * 0.5)
def bloop(a=300, b=620): t = time(0.16); return fade(swept(a + (b - a) * (t / 0.16) ** 0.6) * np.sin(np.pi * t / 0.16) ** 0.8)
def squeak(a, b, s=0.12): t = time(s); return fade(swept(a + (b - a) * t / s) * np.sin(np.pi * t / s))

# ================================================================ the birthday, 0 to 10
tune = [("C5", .75), ("C5", .25), ("D5", 1), ("C5", 1), ("F5", 1), ("E5", 2), ("C5", .75), ("C5", .25), ("D5", 1), ("C5", 1), ("G5", 1), ("F5", 1.4)]
at, beat = 0.18, 0.355
for n, (note, long) in enumerate(tune):
    tired = max(0, n - 7) / 4  # the spring runs down
    add("tune", at, box_note(hz(note) * (1 - 0.012 * tired), 1.8, 0.5 + tired), 0.2, -0.12)
    if note in ("D5", "F5", "G5") or (long >= 1 and n in (3, 5)): add("tune", at, box_note(hz({"D5": "F4", "F5": "A4", "G5": "Bb4", "C5": "A4", "E5": "G4"}[note]) * (1 - 0.012 * tired), 1.6, 0.6), 0.09, 0.2)
    at += long * beat * (1 + 0.42 * tired)
t = time(5.2); add("fx", 0, fade(band(noise(5.2), 1500, 5000) * (0.006 + 0.03 * (rng.random(len(t)) > 0.9997)), 0.3, 0.1), 1)
add("fx", 0.95, sung(330, 0.14, slide=0.3), 0.2); add("fx", 2.42, squeak(420, 900, 0.16), 0.13); add("fx", 2.6, sung(392, 0.2, (500, 1500), 0.25), 0.24)
for b in (3.3, 5.75, 6.02, 7.24, 9.62): add("fx", b + 0.02, tick(1900), 0.1); add("fx", b + 0.11, tick(2500), 0.08)
t = time(0.5); add("fx", 4.44, fade(band(noise(0.5), 900, 3800) * (t / 0.5) ** 1.6, 0.05, 0.02), 0.13)
t = time(0.55); add("fx", 5.0, fade(band(noise(0.55), 500, 5200) * np.exp(-t * 5) * np.minimum(1, t / 0.02), 0.01, 0.1), 0.42); add("fx", 5.02, squeak(300, 190, 0.3), 0.08)
add("fx", 6.44, tick(1500), 0.5); add("fx", 6.46, knock(240), 0.3)
for k, (n, v) in enumerate((("F3", 1), ("A3", .7), ("C4", .8), ("F4", 1), ("D3", .9), ("F3", .7))): add("tune", 6.5 + k * 0.25, pizz(hz(n)), 0.32 * v, -0.2 + 0.08 * k)
add("tune", 6.5, box_note(hz("F5"), 0.9), 0.14); add("tune", 6.86, box_note(hz("C5"), 0.9), 0.14)
add("fx", 7.38, squeak(260, 980, 0.52), 0.12); add("fx", 7.6, sung(240, 0.3, (420, 1000), 0.7), 0.26)
add("fx", 7.95, sung(520, 0.22, (800, 1300), -0.25), 0.4); add("fx", 7.95, boom(), 0.55); add("fx", 7.96, whoosh(0.5), 0.4)
for k in range(16): add("fx", 7.97 + k * 0.024 + rng.uniform(0, 0.02), glassy(rng.uniform(1400, 3600)), 0.075, rng.uniform(-0.7, 0.7))
t = time(0.95); add("fx", 8.16, fade(swept(1500 * np.exp(-t * 1.45)) * np.sin(np.pi * np.minimum(1, t / 0.95)) ** 0.5), 0.085)
add("fx", 9.12, boom(), 0.32)
for k in range(26): d = rng.exponential(0.09); add("fx", 9.12 + d, (glassy if k % 2 else knock)(rng.uniform(300, 2600)), 0.11 * np.exp(-d * 5), rng.uniform(-0.8, 0.8))
add("fx", 9.42, squeak(190, 760, 0.24), 0.26); add("fx", 9.64, sung(494, 0.16, (500, 1700), 0.35), 0.28)
t = time(0.56); add("fx", 9.44, fade(band(noise(0.56), 700, 9000) * (t / 0.56) ** 2.4, 0.02, 0.004), 0.36); add("fx", 9.44, fade(swept(160 * 2 ** (t / 0.56 * 2.6)) * (t / 0.56) ** 2, 0.02, 0.004), 0.16)

# ================================================================ the song, 10 to 46.5
CHORDS = [("F2", ["F3", "A3", "C4", "E4"]), ("D2", ["F3", "A3", "C4", "D4"]), ("Bb1", ["F3", "A3", "Bb3", "D4"]), ("C2", ["G3", "Bb3", "C4", "E4"])]
HOOK = [(0, "C5"), (.375, "C5"), (.5, "D5"), (1, "C5"), (1.5, "F5"), (2.25, "E5"), (2.75, "C5"), (3, "A4"), (3.5, "C5")]          # the birthday song, in its Sunday clothes
HOOK2 = [(0, "C5"), (.375, "C5"), (.5, "D5"), (1, "C5"), (1.5, "G5"), (2.25, "F5"), (2.75, "D5"), (3, "C5"), (3.5, "E5")]
B = 0.5
add("drums", 10, boom(), 0.7); t = time(2.2); add("fx", 10, fade(band(noise(2.2), 5000) * np.exp(-t * 2.4), 0.001, 0.2), 0.16)
for bar in range(16):
    s, (root, notes) = 10 + bar * 2, CHORDS[bar % 4]
    quiet = 20.5 <= s + 0.6 and s < 23; tiny = 34 <= s < 38
    p = pad([hz(n) for n in notes], 2.1); i = int(s * SR); buses["pad"][i:i + len(p)] += p * (0.034 if quiet else 0.02)
    for k in range(16):
        q = s + k * B / 4
        soft = 20.5 <= q < 23.4
        if not soft:
            if k % 4 == 0: add("drums", q, kick(), 0.62)
            if k % 8 == 4: add("drums", q, clap(), 0.4, 0.05)
            if k % 4 == 2: add("drums", q + 0.004, hat(0.09), 0.17, 0.25)
            elif bar % 2 or q > 18: add("drums", q + (0.012 if k % 2 else 0), hat(0.03), 0.075, -0.25)
        elif k % 8 == 4: add("drums", q, tick(900), 0.12)
        play = {0: 1, 3: .8, 6: .9, 8: .7, 10: .8, 11: .6, 14: .9}.get(k)
        if play and not soft: f = hz(root) * (2 if k in (6, 11, 14) else 1); add("bass", q, bass(f, 0.2 if k != 0 else 0.3), 0.3 * play)
        elif soft and k in (0, 8): add("bass", q, bass(hz(root), 0.9), 0.16)
    for b, n in (HOOK if bar % 2 == 0 else HOOK2):
        q = s + b * B; soft = 20.5 <= q < 23.4
        if n and root in ("Bb1",): n = {"E5": "D5"}.get(n, n)
        if soft: add("tune", q, box_note(hz(n), 1.3), 0.1, 0.15)
        else:
            add("tune", q, pluck(hz(n)), 0.23, -0.1)
            if s >= 26: add("tune", q, pluck(hz(n) * 2, 0.3), 0.07, 0.35)
    if not quiet:
        for b, n in ((1.75, notes[2]), (3.75, notes[3])): add("tune", s + b * B, sung(hz(n) * 2, 0.12), 0.15, 0.3)
        for b in (0.5, 1.5, 2.5, 3.5):
            if s >= 14:
                for n in notes[1:]: add("tune", s + b * B, pluck(hz(n), 0.18, 0.4), 0.055, 0.4)
# Where it stops for breath, and comes back.
for q in np.arange(23.0, 23.5, 0.125): add("drums", q, snare(), 0.14 + (q - 23) * 0.4)
for q in np.arange(33.5, 34, 0.125): add("drums", q, snare(), 0.16 + (q - 33.5) * 0.4)
for k in range(8): add("drums", 34 + k * 0.5, clap(), 0.3); add("fx", 34 + k * 0.5, bloop(300 + k * 45, 600 + k * 90), 0.2, (-1) ** k * 0.3)
for k in range(4): add("fx", 40 + k * 0.5, glassy(1000 * 2 ** ([0, 4, 7, 12][k] / 12)), 0.16)
buses["tune"][int(42.36 * SR):int(42.5 * SR)] *= np.linspace(1, 0, int(42.5 * SR) - int(42.36 * SR))[:, None]
for k in ("tune", "bass", "pad", "drums"): buses[k][int(42.5 * SR):] = 0
# Four words, four stamps.
for k, (q, root) in enumerate(((42.5, "F2"), (43.5, "D2"), (44.5, "Bb1"), (45.5, "C2"))):
    add("drums", q, boom(), 0.62); add("drums", q, clap(), 0.5); add("bass", q, bass(hz(root), 0.55), 0.36)
    for n in CHORDS[k][1]: add("tune", q, pluck(hz(n) * 2, 0.7), 0.11); add("tune", q, pluck(hz(n), 0.7), 0.1)
    for j, d in enumerate((0.5, 0.625, 0.75, 0.875)):
        if k < 3: add("drums", q + d, hat(0.04), 0.12); add("bass", q + d, bass(hz(root) * (2 if j % 2 else 1), 0.1), 0.18)
    if k: add("fx", q - 0.02, sung([349, 392, 440, 523][k], 0.14, slide=0.2), 0.26)
add("fx", 42.55, squeak(300, 800, 0.16), 0.14); add("fx", 45.95, sung(523, 0.22, (600, 1500), 0.12), 0.24)

# ================================================================ the old one comes back, 46.9 to 52.6
sneak = ["F3", "C3", "F3", "G3", "Ab3", "F3", "Ab3", "C4", "Bb3", "F3", "Bb3", "C4", "Db4", "C4", "Ab3", "G3"]
for k, n in enumerate(sneak): add("tune", 47 + k * 0.25, pizz(hz(n)), 0.28, -0.3 + (k % 4) * 0.2); (k % 2 == 1) and add("drums", 47 + k * 0.25, tick(3200), 0.05, 0.3)
t = time(0.7); add("fx", 46.95, fade(band(noise(0.7), 300, 1400) * np.sin(np.pi * t / 0.7), 0.05, 0.1), 0.16, 0.5)
for k in range(7): add("fx", 47.42 + k * 0.04, knock(700 + 60 * k), 0.12, 0.3 + k * 0.07); add("fx", 49.35 + k * 0.045, knock(800 + 70 * k), 0.12, 0.2 + k * 0.07)
add("fx", 47.3, sung(330, 0.2, (450, 1200), 0.4), 0.2); add("fx", 48.68, tick(2100), 0.12); add("fx", 49.08, bloop(320, 720), 0.24)
add("fx", 50.78, tick(1900), 0.1); add("fx", 51.0, tick(2300), 0.1)
for k, n in enumerate(("Ab3", "G3", "F3")): add("tune", 51.12 + k * 0.17, pizz(hz(n), 0.5), 0.4)
t = time(0.85); add("fx", 51.3, fade(band(noise(0.85), 250, 1100) * np.sin(np.pi * t / 0.85), 0.05, 0.1), 0.17, 0.55); add("fx", 51.35, squeak(520, 300, 0.4), 0.06, 0.4)

# ================================================================ and the last line of the song, 52.75 to the end
last = [("Bb5", .75), ("Bb5", .25), ("A5", 1), ("F5", 1), ("G5", 1), ("F5", 2.6)]; at = 52.75
for n, (note, long) in enumerate(last):
    add("tune", at, box_note(hz(note), 2.4), 0.2); add("tune", at, pluck(hz(note) / 2, 0.6), 0.14)
    if n >= 2:
        root, notes = [("F2", ["A3", "C4", "F4"]), ("D2", ["A3", "D4", "F4"]), ("C2", ["Bb3", "C4", "E4"]), ("F2", ["A3", "C4", "F4", "A4"])][n - 2]
        add("bass", at, bass(hz(root), 0.5 if n < 5 else 1.6), 0.28); add("drums", at, kick(), 0.45)
        for m in notes: add("tune", at, pluck(hz(m), 0.9 if n < 5 else 1.8), 0.1, 0.2)
    at += long * 0.5
add("drums", 55.25, clap(), 0.25)
for b in (54.3, 55.6, 55.86): add("fx", b + 0.02, tick(2000), 0.09)
add("fx", 56.24, squeak(760, 260, 0.2), 0.2); add("fx", 56.46, pop(420), 0.4)

# ---- the words, and the pictures that follow each other
for at, n, step in ((0.0, 4, .12), (3.6, 3, .07), (6.5, 2, .3), (10, 2, .14), (12.6, 6, .07), (14.7, 6, .07), (18.1, 2, .07), (20.8, 2, .07), (23.7, 4, .07), (28.1, 4, .07), (30.42, 3, .07), (31.6, 4, .07), (38.5, 5, .07), (40, 4, .07), (47, 3, .07), (49, 5, .07), (51.1, 2, .12), (52.9, 1, 0), (53.4, 1, 0)):
    for k in range(n): add("fx", max(0, at) + k * step + 0.03, pop(460 * 2 ** ([0, 2, 4, 7, 9, 12][k % 6] / 12)), 0.12, -0.2 + 0.1 * k)
for at in (12.5, 14.5, 18, 20.5, 23.5, 28, 31.5): add("fx", at - 0.06, whoosh(0.46), 0.26)
for at in (14.95, 18.5, 21, 28.5, 32): add("fx", at, bloop(), 0.17)
for k in range(4): add("fx", 10.5 + k * 0.25, bloop(360 * 2 ** (k * 2 / 12), 720 * 2 ** (k * 2 / 12)), 0.18, -0.4 + 0.2 * k)
for q, f in ((10.95, 392), (18.8, 440), (21.6, 262), (24.65, 494)): add("fx", q, sung(f, 0.18, (560, 1500), 0.3), 0.24)
for q in np.arange(28.8, 29.35, 0.055): add("fx", q, tick(rng.uniform(1700, 2300)), 0.08)
for q in np.arange(30.5, 31.1, 0.055): add("fx", q, tick(rng.uniform(1700, 2300)), 0.08)

# ================================================================ together
def hall(x, s, wet):
    n = int(SR * s); t = np.arange(n) / SR; out = np.empty_like(x)
    for c in (0, 1): i = band(rng.standard_normal(n), 250, 7000) * np.exp(-t * 6.9 / s); i[: int(0.012 * SR)] = 0; i /= np.sqrt((i ** 2).sum()); out[:, c] = fftconvolve(x[:, c], i)[: len(x)]
    return x + out * wet
duck = np.ones(len(buses["pad"]))
for q in np.arange(10, 42.5, 0.5):
    if 20.4 <= q < 23.5: continue
    i = int(q * SR); m = int(0.26 * SR); duck[i:i + m] = np.minimum(duck[i:i + m], 0.35 + 0.65 * (np.arange(m) / m) ** 1.3)
buses["pad"] = np.stack([band(buses["pad"][:, c], 180, 3200) for c in (0, 1)], 1) * duck[:, None]; buses["bass"] *= (0.4 + 0.6 * duck)[:, None]
mixed = buses["drums"] * 0.92 + buses["bass"] * 0.95 + hall(buses["pad"], 2.2, 0.5) + hall(buses["tune"], 1.5, 0.2) + hall(buses["fx"], 1.0, 0.14)
mixed = np.stack([band(mixed[:, c], 28) for c in (0, 1)], 1)[:N]
print("peak before", round(float(np.abs(mixed).max()), 2))
mixed = np.tanh(mixed * 0.8) * 0.97
mixed[-int(0.25 * SR):] *= np.linspace(1, 0, int(0.25 * SR))[:, None]
wavfile.write(sys.argv[1], SR, (np.clip(mixed, -1, 1) * 32767).astype("int16"))
