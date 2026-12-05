"""Interior 0.95: the sounds of the Flyer, the Shade and the Hurler (Survive the Night, stalkers.gd).

    python -I tools/stalker_sounds.py

Made from recordings the game already has (the barn owl's screech, the infected's screams, growls and groans, the
heavy breaths) and from noise shaped here. Writes game/assets/audio/stalkers/. Every file is a slot: drop a better
.ogg over one (same name) and the game plays it.

- flyer_screech_1..3: the owl's screech under an infected scream a fifth up, a throat that rattles (ring modulated).
- flyer_voice_1..4: what it says to itself while it circles: a groan run backwards, chopped into chatter, a whisper
  laid over it.
- flyer_flap_1..3: one beat of a leather wing (a thump of air, the skin snapping taut).
- flyer_dive: the air tearing past it as it drops.
- shade_shriek_1..2: lit: a scream dropped and torn with hiss.
- shade_breath: the wet rattle it breathes in the dark (a loop).
- lamp_die: a floodlight's tube sputtering out.
- hurler_heave_1..2: the grunt as it lifts; hurler_throw: the swing.

0.96, the Boss Flyer (`python -I tools/stalker_sounds.py boss` writes only these):
- boss_screech_1..2: the Super Swoop's warning: the owl's screech and an infected scream dropped low and drawn out,
  rising, a slow throat rattle under it.
- boss_rush: the air tearing past it as it skims its line (a deep roar under the dive's rising band).
- boss_gust: the wind of its wings down the line: leaves and grit thrown along the ground.
"""
import os
import sys
import numpy as np
import soundfile as sf
from scipy import signal

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GAME = os.path.join(ROOT, "game", "assets", "audio")
OUT = os.path.join(GAME, "stalkers")
SR = 44100
rng = np.random.default_rng(951)


def load(rel):
    y, sr = sf.read(os.path.join(GAME, rel), always_2d=True)
    y = y.mean(axis=1)
    if sr != SR:
        y = signal.resample_poly(y, SR, sr)
    return y.astype(np.float64)


def pitch(y, k):
    """Up by `k` (shorter), as a tape played faster."""
    n = int(len(y) / k)
    return np.interp(np.linspace(0, len(y) - 1, n), np.arange(len(y)), y)


def band(y, lo, hi, order=2):
    b, a = signal.butter(order, [lo / (SR / 2), hi / (SR / 2)], "band")
    return signal.lfilter(b, a, y)


def low(y, f, order=2):
    return signal.lfilter(*signal.butter(order, f / (SR / 2)), y)


def high(y, f, order=2):
    return signal.lfilter(*signal.butter(order, f / (SR / 2), "high"), y)


def fade(y, a=.01, r=.08):
    n = len(y)
    e = np.ones(n)
    na, nr = int(a * SR), int(r * SR)
    if na: e[:na] = np.linspace(0, 1, na)
    if nr: e[-nr:] = np.minimum(e[-nr:], np.linspace(1, 0, nr))
    return y * e


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts: out[:len(p)] += p
    return out


ONLY = sys.argv[1:]


def save(name, y, peak=.9):
    if ONLY and not any(name.startswith(o) for o in ONLY):
        return
    y = y - np.mean(y)
    m = np.max(np.abs(y))
    if m > 0: y = y / m * peak
    os.makedirs(OUT, exist_ok=True)
    sf.write(os.path.join(OUT, name + ".ogg"), y.astype(np.float32), SR, format="OGG", subtype="VORBIS")
    print("wrote", name, round(len(y) / SR, 2), "s")


def trim(y, thr=.02):
    a = np.abs(y) / (np.max(np.abs(y)) + 1e-9)
    idx = np.where(a > thr)[0]
    return y[idx[0]:idx[-1] + 1] if len(idx) else y


owl = trim(load("night/owl_barn_screech.ogg"))
screams = [trim(load("zombies/scream_%d.ogg" % i)) for i in (1, 2, 3)]
groans = [trim(load("zombies/groan_%d.ogg" % i)) for i in (1, 2, 3, 4)]
growls = [trim(load("zombies/growl_%d.ogg" % i)) for i in (1, 2, 3)]
breaths = [trim(load("sfx/breath_heavy_%d.wav" % i)) for i in (1, 3, 5, 7)]

# ---- the Flyer
for i in range(3):
    o = owl[int(rng.uniform(0, .25) * len(owl)):]
    o = o[:int(min(len(o), SR * rng.uniform(1.0, 1.5)))]
    s = pitch(screams[i], 1.45 + .1 * i)[:len(o) + SR // 3]
    t = np.arange(len(s)) / SR
    throat = s * (.55 + .45 * np.sin(2 * np.pi * (31 + 7 * i) * t))
    y = mix(fade(o, .005, .25) * .9, fade(high(throat, 700), .02, .3) * .8, fade(low(pitch(screams[(i + 1) % 3], .72), 900), .05, .3)[:len(o)] * .35)
    save("flyer_screech_%d" % (i + 1), fade(y, .004, .2))

for i in range(4):
    g = groans[i][::-1]
    g = pitch(g, 1.2 + .08 * i)
    # Chopped into chatter: grains of 35-90 ms, some dropped, some repeated.
    out = []
    pos = 0
    while pos < len(g) and len(out) < 40:
        n = int(SR * rng.uniform(.035, .09))
        grain = g[pos:pos + n]
        if len(grain) < 64: break
        grain = fade(grain, .004, .01)
        out.append(grain)
        if rng.random() < .3: out.append(grain * .7)
        if rng.random() < .35: out.append(np.zeros(int(SR * rng.uniform(.02, .08))))
        pos += int(n * rng.uniform(.8, 1.6))
    chatter = np.concatenate(out)
    w = band(breaths[i % 4], 1800, 6500)
    w = np.tile(w, int(np.ceil(len(chatter) / len(w))))[:len(chatter)]
    y = mix(band(chatter, 250, 5200) * .9, w * .45 * np.abs(chatter).mean() / (np.abs(w).mean() + 1e-9))
    save("flyer_voice_%d" % (i + 1), fade(y, .02, .15), .7)

for i in range(3):
    n = int(SR * .42)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    air = band(noise, 120 + 30 * i, 900) * np.exp(-t / (.09 + .02 * i)) * np.minimum(t / .012, 1)
    thump = np.sin(2 * np.pi * (58 + 9 * i) * t) * np.exp(-t / .07) * np.minimum(t / .006, 1)
    snap = high(rng.standard_normal(n), 2500) * np.exp(-np.maximum(t - .035, 0) / .012) * (t > .035)
    y = air * 1.0 + thump * .55 + snap * .18
    save("flyer_flap_%d" % (i + 1), fade(y, .002, .1), .85)

n = int(SR * 1.5)
t = np.arange(n) / SR
noise = rng.standard_normal(n)
y = np.zeros(n)
# A band of air sweeping up as it gathers speed (a few overlapping filters along the sweep).
for k in range(12):
    a, b = int(k * n / 12), int((k + 1) * n / 12)
    f = 300 + (1900 - 300) * (k / 11) ** 1.4
    seg = band(noise[max(0, a - 2000):b], f * .7, f * 1.4)[-(b - a):]
    y[a:b] = seg
y *= np.minimum(t / .9, 1) ** 1.6 * np.minimum((1.5 - t) / .15, 1)
save("flyer_dive", y, .8)

# ---- the Shade
for i in range(2):
    s = pitch(screams[(i + 1) % 3], .78)
    t = np.arange(len(s)) / SR
    tear = s * (.6 + .4 * np.sign(np.sin(2 * np.pi * 23 * t)))
    hiss = high(rng.standard_normal(len(s)), 3000) * np.abs(signal.hilbert(s)) * 1.2
    save("shade_shriek_%d" % (i + 1), fade(mix(low(tear, 4000), hiss * .5), .01, .3))

b = np.concatenate([pitch(breaths[k], .72) for k in range(4)])
t = np.arange(len(b)) / SR
rattle = b * (.7 + .3 * np.sin(2 * np.pi * 17 * t))
save("shade_breath", fade(low(rattle, 2200), .2, .2), .6)

n = int(SR * .9)
t = np.arange(n) / SR
hum = np.sign(np.sin(2 * np.pi * 100 * t)) * .3 + np.sin(2 * np.pi * 200 * t) * .4 + np.sin(2 * np.pi * 300 * t) * .2
gate = np.zeros(n)
pos = 0
while pos < n:
    on = int(SR * rng.uniform(.01, .07))
    off = int(SR * rng.uniform(.01, .09) * (1 + 3 * pos / n))
    gate[pos:pos + on] = 1
    pos += on + off
crack = high(rng.standard_normal(n), 4000) * gate * .25
save("lamp_die", fade(low(hum * gate, 3000) + crack, .002, .1), .6)

# ---- the Hurler
for i in range(2):
    g = pitch(growls[i], .74)
    save("hurler_heave_%d" % (i + 1), fade(low(g, 2500), .01, .2))
n = int(SR * .55)
t = np.arange(n) / SR
w = band(rng.standard_normal(n), 220, 1400) * np.sin(np.pi * np.minimum(t / .55, 1)) ** 2
save("hurler_throw", mix(w, fade(low(pitch(growls[2], .7), 1800), .01, .2)[:n] * .6), .8)

# ---- 0.96: the Boss Flyer
for i in range(2):
    o = pitch(owl[int(.05 * len(owl)):], .62 - .04 * i)
    o = o[:int(min(len(o), SR * 2.3))]
    s = pitch(screams[(i + 2) % 3], .66 + .05 * i)
    s = np.tile(s, int(np.ceil(len(o) / len(s))))[:len(o)]
    t = np.arange(len(o)) / SR
    # Drawn out and rising: a slow swell, a throat rattling at 19-23 Hz, a low growl under it.
    swell = np.minimum(t / .5, 1) ** 1.3 * np.minimum((t[-1] - t) / .35 + .02, 1)
    throat = s * (.5 + .5 * np.sin(2 * np.pi * (19 + 4 * i) * t + 2 * np.pi * 3 * t ** 2 / 2.3))
    g = pitch(growls[i], .55)
    g = np.tile(g, int(np.ceil(len(o) / len(g))))[:len(o)]
    y = mix(fade(o, .01, .3) * .85, high(throat, 380) * .75, low(g, 700) * .55) * swell
    save("boss_screech_%d" % (i + 1), fade(y, .01, .3))

n = int(SR * 1.7)
t = np.arange(n) / SR
noise = rng.standard_normal(n)
y = np.zeros(n)
for k in range(14):
    a, b = int(k * n / 14), int((k + 1) * n / 14)
    f = 160 + (1300 - 160) * (k / 13) ** 1.3
    seg = band(noise[max(0, a - 2000):b], f * .7, f * 1.5)[-(b - a):]
    y[a:b] = seg
roar = low(rng.standard_normal(n), 160, 3) * 2.2
env = np.minimum(t / .35, 1) ** 1.4 * np.minimum((1.7 - t) / .35, 1)
save("boss_rush", (y + roar) * env, .85)

n = int(SR * 2.4)
t = np.arange(n) / SR
noise = rng.standard_normal(n)
gust = band(noise, 250, 2600) * (np.minimum(t / .6, 1) * np.minimum((2.4 - t) / .9, 1)) ** 1.5
# Leaves: short crackles in bursts that thicken as it builds.
lv = np.zeros(n)
for k in range(int(220)):
    at = int(SR * min(2.35, abs(rng.normal(1.2, .55))))
    m = int(SR * rng.uniform(.004, .012))
    lv[at:at + m] += high(rng.standard_normal(m), 3000) * rng.uniform(.3, 1.0)
save("boss_gust", fade(gust + lv * .5, .05, .4), .7)
