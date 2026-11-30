"""0.69: the hospital's own sounds, made here (they are machines' tones, synthesised in life too):
a patient monitor's pulse tone (a loop at 70 a minute), its flatline, the public address's three-tone chime as a
ceiling speaker plays it, and a speaker's crackle. Mono 16-bit WAV, 22 050 Hz, into game/assets/audio/hospital.

    python -I tools/hospital_sounds.py
"""
import os, wave
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'game', 'assets', 'audio', 'hospital')
RATE = 22050
rng = np.random.default_rng(6911)


def save(name, x, peak=.8):
    x = np.asarray(x, dtype=np.float64)
    m = np.max(np.abs(x)) or 1.0
    x = np.clip(x / m * peak, -1, 1)
    with wave.open(os.path.join(OUT, name), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((x * 32767).astype('<i2').tobytes())
    print(name, '%.2f s' % (len(x) / RATE))


def t(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def env(n, attack, release):
    e = np.ones(n)
    a = max(1, int(attack * RATE))
    r = max(1, int(release * RATE))
    e[:a] = np.linspace(0, 1, a)
    e[-r:] = np.minimum(e[-r:], np.linspace(1, 0, r))
    return e


def speaker(x, low=380.0, high=3400.0):
    """A small ceiling speaker: band-limited (one-pole each way), a little driven."""
    y = np.copy(x)
    a = np.exp(-2 * np.pi * high / RATE)
    for i in range(1, len(y)):
        y[i] = (1 - a) * y[i] + a * y[i - 1]
    b = np.exp(-2 * np.pi * low / RATE)
    hp = np.zeros_like(y)
    for i in range(1, len(y)):
        hp[i] = b * (hp[i - 1] + y[i] - y[i - 1])
    return np.tanh(hp * 2.2)


def room(x, seconds=1.2, wet=.28):
    """A hard hall's tail: a few decaying echoes, then smeared."""
    n = len(x) + int(seconds * RATE)
    y = np.zeros(n)
    y[:len(x)] += x
    for d, g in [(.043, .55), (.071, .45), (.113, .38), (.167, .3), (.241, .22), (.337, .15), (.47, .1)]:
        k = int(d * RATE)
        y[k:k + len(x)] += x * g * wet * 2.5
    return y


def main():
    os.makedirs(OUT, exist_ok=True)
    # The monitor's pulse tone: one beep (~960 Hz, 110 ms) a beat, 70 a minute; the file is one beat (it loops).
    beat = 60.0 / 70.0
    x = np.zeros(int(beat * RATE))
    tt = t(.11)
    tone = np.sin(2 * np.pi * 960 * tt) + .18 * np.sin(2 * np.pi * 1920 * tt)
    x[:len(tt)] = tone * env(len(tt), .004, .012)
    save('monitor_beep.wav', x, .55)
    # The flatline: the same tone held, three and a half seconds, cut off at the end.
    tt = t(3.6)
    x = (np.sin(2 * np.pi * 960 * tt) + .18 * np.sin(2 * np.pi * 1920 * tt)) * env(len(tt), .004, .05)
    save('monitor_flat.wav', x, .5)
    # The public address's chime: three falling bell tones (E5, C5, G4) through a ceiling speaker, in a hard hall.
    parts = []
    for f in [659.25, 523.25, 392.0]:
        tt = t(.85)
        bell = (np.sin(2 * np.pi * f * tt) + .35 * np.sin(2 * np.pi * f * 2.0 * tt) + .12 * np.sin(2 * np.pi * f * 3.01 * tt)) * np.exp(-tt * 3.2)
        parts.append(bell * env(len(tt), .006, .05))
    x = np.concatenate(parts)
    x = speaker(x + rng.normal(0, .004, len(x)) + .01 * np.sin(2 * np.pi * 60 * np.arange(len(x)) / RATE))
    save('pa_chime.wav', room(x, 1.4), .7)
    # A ceiling speaker keyed with nothing to say: hiss, crackle, a hum, cut.
    tt = t(1.6)
    hiss = rng.normal(0, .25, len(tt))
    crack = np.zeros(len(tt))
    for k in rng.integers(0, len(tt) - 200, 46):
        crack[k:k + 60] += rng.uniform(-1, 1) * np.exp(-np.arange(60) / 9.0)
    hum = .3 * np.sin(2 * np.pi * 60 * tt) + .15 * np.sin(2 * np.pi * 120 * tt)
    gate = np.clip(np.sin(np.pi * tt / tt[-1]) * 3.0, 0, 1)
    x = speaker((hiss + crack * 1.4 + hum) * gate)
    save('pa_static.wav', x * env(len(x), .02, .08), .5)


if __name__ == '__main__':
    main()
