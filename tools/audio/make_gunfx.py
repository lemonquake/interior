"""0.88: the gunfire's sounds, made here (numpy / scipy): shots by calibre in layers (crack, body, tail), the same shots
heard from far off, rounds going past, and what a round does to what it hits (dirt, wood, stone, metal, water, glass,
cloth, flesh), four of each. Nothing is downloaded; the near shots carry a little of the project's own gun_shot.ogg
(CC BY-SA 4.0, see game/licenses/NIGHT_SOUNDS.md) in their crack.

    python -I tools/audio/make_gunfx.py
"""
import os
import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, 'game', 'assets', 'audio', 'gunfx')
SR = 44100
rng = np.random.default_rng(8801)


def n(sec): return int(sec * SR)
def t(sec): return np.arange(n(sec)) / SR
def noise(sec): return rng.standard_normal(n(sec))


def filt(x, kind, f, order=2):
    f = np.clip(np.asarray(f, dtype=float) / (SR / 2), 1e-4, .99)
    return sosfilt(butter(order, f, btype=kind, output='sos'), x)


def env(sec, attack, decay, power=1.0):
    tt = t(sec)
    a = np.clip(tt / max(attack, 1e-5), 0, 1)
    return a * np.exp(-np.maximum(tt - attack, 0) / decay) ** power


def pad(x, length):
    return np.pad(x, (0, max(0, length - len(x))))[:length]


def mix(*parts):
    length = max(len(p) for p in parts)
    return sum(pad(p, length) for p in parts)


def at(x, sec): return np.concatenate([np.zeros(n(sec)), x])


def soft(x, drive=1.0): return np.tanh(x * drive) / np.tanh(drive)


def save(name, x, peak=.9, fade=.02):
    x = x - np.mean(x)
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    k = min(n(fade), len(x))
    x[-k:] *= np.linspace(1, 0, k)
    sf.write(os.path.join(OUT, name + '.ogg'), x.astype(np.float32), SR, format='OGG', subtype='VORBIS')


def thump(f0, f1, sec, decay):
    tt = t(sec)
    f = f1 + (f0 - f1) * np.exp(-tt / (decay * .35))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * env(sec, .0012, decay)


def echoes(x, taps):
    """Slap-backs off the tree line: each later, quieter and duller."""
    out = x.copy()
    for d, g, cut in taps:
        out = mix(out, at(filt(x, 'lowpass', cut, 2) * g, d))
    return out


def forest_tail(sec, start, cut0, cut1, decay):
    """A diffuse tail that darkens as it goes: noise in three bands, the high ones gone first."""
    x = noise(sec)
    tt = t(sec)
    lo = filt(x, 'lowpass', cut1, 2) * np.exp(-tt / decay)
    mid = filt(x, 'bandpass', [cut1, (cut0 + cut1) / 2], 1) * np.exp(-tt / (decay * .5))
    hi = filt(x, 'bandpass', [(cut0 + cut1) / 2, cut0], 1) * np.exp(-tt / (decay * .22))
    flutter = 1.0 + .35 * filt(rng.standard_normal(len(tt)), 'lowpass', 9, 1) * 18
    return (lo * 1.2 + mid * .8 + hi * .5) * flutter * np.clip((tt - start) / .03, 0, 1)


def real_shot():
    x, sr = sf.read(os.path.join(ROOT, 'game', 'assets', 'audio', 'sfx', 'gun_shot.ogg'))
    if x.ndim > 1: x = x.mean(axis=1)
    if sr != SR: x = np.interp(np.arange(0, len(x), sr / SR), np.arange(len(x)), x)
    return x / (np.max(np.abs(x)) + 1e-9)


os.makedirs(OUT, exist_ok=True)
REAL = real_shot()


def shot(crack_hz, body_lo, body_hi, body_decay, f0, f1, th_decay, weight, real_pitch, sec=1.1, double=False):
    crack = filt(noise(.05), 'highpass', crack_hz, 2) * env(.05, .0003, .006)
    nwave = np.zeros(n(.02))
    k = n(.0016)
    nwave[:k] = np.linspace(1, -1, k)
    body = filt(noise(.5), 'bandpass', [body_lo, body_hi], 2) * env(.5, .001, body_decay)
    low = thump(f0, f1, .6, th_decay)
    pressure = filt(noise(.6), 'lowpass', 160, 2) * env(.6, .004, th_decay * 1.3)
    real = np.interp(np.arange(0, len(REAL), real_pitch), np.arange(len(REAL)), REAL) * .55
    tail = forest_tail(sec, .03, 2600, 260, .3) * .09
    x = mix(crack * .9, nwave * .8, body * 1.2, low * weight, pressure * weight * 2.0, real, tail)
    mech = filt(noise(.03), 'bandpass', [2200, 6000], 2) * env(.03, .0004, .005)
    x = mix(x, at(mech * .12, .055))
    if double: x = mix(x, at(filt(x, 'lowpass', 900, 2) * .25, .032))
    return soft(x, 1.9)


SHOTS = {
    'shot_pistol': dict(crack_hz=2600, body_lo=300, body_hi=2400, body_decay=.035, f0=190, f1=85, th_decay=.05, weight=.55, real_pitch=1.0),
    'shot_smg': dict(crack_hz=2900, body_lo=360, body_hi=2900, body_decay=.028, f0=175, f1=95, th_decay=.04, weight=.45, real_pitch=1.12),
    'shot_rifle': dict(crack_hz=2000, body_lo=220, body_hi=2700, body_decay=.05, f0=165, f1=62, th_decay=.075, weight=.8, real_pitch=.86),
    'shot_heavy': dict(crack_hz=1700, body_lo=150, body_hi=2200, body_decay=.075, f0=140, f1=48, th_decay=.115, weight=1.1, real_pitch=.74, double=True),
    'shot_fifty': dict(crack_hz=1400, body_lo=100, body_hi=1800, body_decay=.12, f0=115, f1=36, th_decay=.19, weight=1.5, real_pitch=.58, sec=1.6, double=True),
    'shot_shotgun': dict(crack_hz=1500, body_lo=140, body_hi=1700, body_decay=.095, f0=130, f1=44, th_decay=.14, weight=1.25, real_pitch=.66, double=True),
    'shot_quiet': dict(crack_hz=4200, body_lo=700, body_hi=3200, body_decay=.02, f0=120, f1=80, th_decay=.02, weight=.12, real_pitch=1.5, sec=.5),
}
for name, spec in SHOTS.items():
    for v in (1, 2):
        spec2 = dict(spec)
        spec2['real_pitch'] *= 1.0 + (v - 1.5) * .05
        save('%s_%d' % (name, v), shot(**spec2))

# The same shots far off: no crack left, the body duller, the valley answering.
for name, cut, dec, f in [('far_light', 1300, .42, 95), ('far_rifle', 1000, .6, 70), ('far_heavy', 720, .95, 48)]:
    for v in (1, 2):
        b = filt(noise(.35), 'bandpass', [80, cut], 2) * env(.35, .004, .05)
        x = mix(b * 1.6, thump(f * 1.5, f, .5, .1) * .8)
        x = echoes(x, [(.11 + rng.uniform(0, .05), .5, cut * .8), (.26 + rng.uniform(0, .08), .36, cut * .6),
                       (.47 + rng.uniform(0, .1), .24, cut * .45), (.78 + rng.uniform(0, .12), .15, cut * .35)])
        x = mix(x, forest_tail(2.6, .02, cut, 140, dec) * .22)
        save('%s_%d' % (name, v), soft(x, 1.3), .85, .4)
# The long roll after a shot in the open (near shots add it under themselves).
for v in (1, 2):
    x = echoes(forest_tail(2.8, .06, 1500, 150, .7), [(.18, .5, 900), (.41, .4, 600), (.72, .28, 420)])
    save('roll_%d' % v, x, .7, .6)

# Going past: the crack of a fast one, the hiss of a slow one.
for v in (1, 2, 3):
    k = n(.0011)
    nw = np.concatenate([np.linspace(1, -1, k), np.zeros(n(.05))])
    hiss = filt(noise(.16), 'highpass', 1800, 2) * env(.16, .0008, .02)
    x = mix(nw, hiss * .55, at(filt(nw, 'lowpass', 1600) * .35, .009 + .003 * v))
    x = mix(x, forest_tail(.5, .01, 3000, 500, .1) * .1)
    save('crack_%d' % v, soft(x, 1.4), .85)
    tt = t(.34)
    sweep = np.sin(2 * np.pi * np.cumsum(2600 - 1900 * np.clip(tt / .34, 0, 1) + 200 * v) / SR)
    whiz = filt(noise(.34), 'bandpass', [900 + 150 * v, 4200], 2) * np.exp(-((tt - .1) / .05) ** 2)
    save('whiz_%d' % v, whiz + sweep * .08 * np.exp(-((tt - .1) / .06) ** 2), .7)


def grains(sec, count, lo, hi, decay, spread):
    x = np.zeros(n(sec))
    for _ in range(count):
        s = rng.exponential(spread)
        if s > sec - .03: continue
        g = filt(noise(.03), 'bandpass', [lo, hi], 1) * env(.03, .0004, decay * rng.uniform(.5, 1.5))
        i = n(s)
        g = g[:len(x) - i]
        x[i:i + len(g)] += g * rng.uniform(.15, 1.0) * np.exp(-s / (spread * 2.4))
    return x


def modes(freqs, decays, gains, sec):
    tt = t(sec)
    return sum(g * np.sin(2 * np.pi * f * tt + rng.uniform(0, 6.28)) * np.exp(-tt / d) for f, d, g in zip(freqs, decays, gains))


for v in (1, 2, 3, 4):
    p = 1.0 + (v - 2.5) * .06
    # Dirt: a dull punch, the burst of earth, clods coming down.
    x = mix(thump(150 * p, 60, .2, .04) * 1.1, filt(noise(.2), 'bandpass', [180, 1500 * p], 2) * env(.2, .001, .03) * 1.6,
            at(grains(.8, 60, 500, 3200, .004, .13) * .8, .03))
    save('hit_dirt_%d' % v, soft(x, 1.8), .9)
    # Wood: a knock with the plank's own notes, splinters.
    x = mix(modes([210 * p, 480 * p, 910 * p, 1650 * p], [.05, .032, .02, .012], [1, .8, .5, .35], .25),
            filt(noise(.06), 'highpass', 900, 2) * env(.06, .0004, .008) * 1.3, at(grains(.45, 34, 1600, 7000, .0016, .07), .012))
    save('hit_wood_%d' % v, soft(x, 1.8), .9)
    # Stone: a hard crack, chips, grit.
    x = mix(filt(noise(.08), 'highpass', 1500, 2) * env(.08, .0002, .007) * 1.6, thump(240 * p, 120, .1, .02) * .7,
            modes([1850 * p, 2900 * p, 4300 * p], [.012, .009, .006], [.5, .4, .3], .1), at(grains(.7, 55, 2200, 9000, .0014, .1) * .9, .015))
    save('hit_stone_%d' % v, soft(x, 1.8), .9)
    # Metal: a struck plate.
    x = mix(filt(noise(.04), 'highpass', 2500, 2) * env(.04, .0002, .004) * 1.2,
            modes([620 * p, 1370 * p, 2310 * p, 3640 * p, 5230 * p], [.32, .24, .16, .1, .06], [.6, .8, .7, .5, .35], .9), thump(180, 90, .12, .025) * .5)
    save('hit_metal_%d' % v, soft(x, 1.6), .85)
    # Cloth and sandbags.
    x = mix(thump(120 * p, 70, .15, .03), filt(noise(.15), 'bandpass', [250, 2200], 2) * env(.15, .001, .02), at(grains(.5, 40, 900, 4200, .003, .1) * .5, .02))
    save('hit_cloth_%d' % v, soft(x, 1.5), .8)
    # Flesh: a wet slap.
    wet = filt(noise(.16), 'bandpass', [350, 2600], 2) * env(.16, .001, .022)
    x = mix(thump(170 * p, 75, .14, .03), wet * 1.3, at(grains(.25, 16, 700, 3000, .005, .05) * .7, .012))
    save('hit_flesh_%d' % v, soft(x, 1.7), .85)
    # Water.
    x = mix(filt(noise(.5), 'bandpass', [400, 3800], 1) * env(.5, .004, .06), thump(500 * p, 120, .25, .05) * .5, at(grains(.8, 40, 900, 5200, .006, .16) * .9, .06))
    save('hit_water_%d' % v, x, .8)
    # Glass.
    x = mix(filt(noise(.05), 'highpass', 3000, 2) * env(.05, .0003, .006), at(grains(.9, 70, 3500, 12000, .003, .13), .005),
            modes([3100 * p, 4700 * p, 6900 * p], [.07, .05, .03], [.5, .5, .4], .4))
    save('hit_glass_%d' % v, soft(x, 1.4), .85)
    # A ricochet: off at an angle, falling as it goes.
    tt = t(.75)
    f = (3400 - 900 * v * .25) * np.exp(-tt * (1.6 + .25 * v)) + 520
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * env(.75, .006, .16) * (1 + .3 * np.sin(2 * np.pi * 38 * tt))
    x = mix(x * .7, filt(noise(.04), 'highpass', 2500) * env(.04, .0003, .005), filt(noise(.75), 'bandpass', [1200, 5200], 1) * env(.75, .01, .12) * .35)
    save('ricochet_%d' % v, x, .7, .1)
# Under an impact by a heavy round: the little blast of it.
for v in (1, 2):
    x = mix(thump(95 + v * 10, 38, .5, .09) * 1.2, filt(noise(.3), 'lowpass', 900, 2) * env(.3, .001, .04))
    save('blast_%d' % v, soft(x, 1.6), .9)


# The HUD's few sounds: a kill's low knock, a card taken, a rank, a round won and lost, a tick.
def chord(fs, sec, dec):
    return sum(modes([f, f * 2.003, f * 3.01], [dec, dec * .6, dec * .35], [1, .35, .15], sec) for f in fs) * np.clip(t(sec) / .006, 0, 1)


save('ui_knock', soft(mix(thump(140, 60, .3, .06), filt(noise(.02), 'bandpass', [900, 2500]) * env(.02, .0005, .004) * .5), 1.5), .8)
save('ui_card', chord([392, 587], .7, .22), .5)
save('ui_rank', mix(chord([262, 392], 1.2, .35), at(chord([523, 784], 1.2, .4), .14)), .6)
save('ui_win', mix(chord([196, 294], 1.8, .6), at(chord([294, 440], 1.6, .6), .18), at(chord([392, 587], 1.6, .7), .38)), .65)
save('ui_loss', mix(chord([196, 233], 1.8, .6), at(chord([147, 175], 1.8, .7), .3)), .6)
save('ui_tick', filt(noise(.03), 'bandpass', [1500, 4000], 2) * env(.03, .0004, .004), .5)
files = os.listdir(OUT)
print('made', len(files), 'files,', sum(os.path.getsize(os.path.join(OUT, f)) for f in files) // 1024, 'KB')
