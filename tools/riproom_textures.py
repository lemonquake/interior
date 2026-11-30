"""0.73: the Rip Room's own surfaces (work/Reference/Rip Room): the red carpet of the indoor houses and the ballroom, the
damask wallpaper of the galleries, the houses' lap siding, the yellow chevron wallpaper of the yellow floors, the drop
ceiling's fissured tiles, the pastel floor's coloured tiles and the small glazed tiles of the pool rooms.
All tile seamlessly and (but for `pastel`) are near white so one texture serves every tint (`r:carpet|#7a1a1e`).

    python -I tools/riproom_textures.py   -> game/assets/riproom/{carpet,damask,siding,chevron,ceiling,pastel,tile}.png
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "game", "assets", "riproom")
N = 512
rng = np.random.default_rng(7301)


def blur_wrap(a, r):
    out = a.copy()
    for _ in range(r):
        out = (out + np.roll(out, 1, 0) + np.roll(out, -1, 0) + np.roll(out, 1, 1) + np.roll(out, -1, 1)) / 5.0
    return out


def norm(a):
    return (a - a.min()) / (a.max() - a.min() + 1e-6)


def save(name, rgb):
    os.makedirs(OUT, exist_ok=True)
    img = Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8), "RGB")
    img.save(os.path.join(OUT, name + ".png"))
    print(name)


def carpet():
    # Cut pile: fine fibre noise, a soft cloud, and the lanes a vacuum leaves (refs: the red ballroom).
    fibre = rng.random((N, N)).astype(np.float32)
    fibre = 0.6 * fibre + 0.4 * blur_wrap(fibre, 1)
    cloud = norm(blur_wrap(rng.random((N, N)).astype(np.float32), 24))
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    lanes = 0.5 + 0.5 * np.sin(xx / N * 2 * np.pi * 5 + 0.6 * np.sin(yy / N * 2 * np.pi))
    v = 0.78 + 0.12 * (fibre - 0.5) + 0.06 * (cloud - 0.5) + 0.05 * (lanes - 0.5)
    return np.repeat(v[..., None], 3, 2)


def damask():
    # A damask repeat: a medallion of curling leaves on a dot ground, two motifs offset a half step.
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32) / N
    def motif(cx, cy):
        dx = (xx - cx + 0.5) % 1.0 - 0.5
        dy = (yy - cy + 0.5) % 1.0 - 0.5
        dx = np.abs(dx) * 1.0
        r = np.sqrt(dx * dx * 2.2 + dy * dy)
        a = np.arctan2(dy, dx)
        petals = 0.5 + 0.5 * np.cos(a * 6 + r * 30)
        body = np.clip(1.0 - r / 0.22, 0, 1)
        swirl = np.clip(1.0 - np.abs(r - 0.15 - 0.03 * np.sin(a * 5)) / 0.012, 0, 1)
        stem = np.clip(1.0 - np.abs(dx - 0.02 * np.sin(dy * 40)) / 0.01, 0, 1) * (np.abs(dy) < 0.24)
        return np.clip(body * petals * 0.9 + swirl + stem * 0.8, 0, 1)
    m = np.maximum(motif(0.25, 0.25), motif(0.75, 0.75))
    dots = ((np.sin(xx * 2 * np.pi * 16) * np.sin(yy * 2 * np.pi * 16)) > 0.93).astype(np.float32) * 0.5
    grain = blur_wrap(rng.random((N, N)).astype(np.float32), 2)
    v = 0.74 + 0.18 * np.maximum(m, dots) + 0.03 * (grain - 0.5)
    return np.repeat(v[..., None], 3, 2)


def siding():
    # Lap siding: 8 boards a tile, each shading darker down to the shadow line under the next board's lip.
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    board = N / 8.0
    f = (yy % board) / board
    shade = 0.84 + 0.12 * f
    shade = np.where(f > 0.93, 0.5, shade)
    grain = norm(blur_wrap(rng.random((N, N)).astype(np.float32), 1))
    streak = norm(blur_wrap(rng.random((N, N // 16)).astype(np.float32), 1))
    streak = np.repeat(streak, 16, 1)
    v = shade + 0.03 * (grain - 0.5) + 0.03 * (streak - 0.5)
    return np.repeat(v[..., None], 3, 2)


def chevron():
    # The yellow rooms' wallpaper: columns of stacked chevrons, a thin line pattern on a flat ground (refs).
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32) / N
    cols = 8
    cx = (xx * cols) % 1.0
    cy = (yy * cols * 1.5) % 1.0
    zig = np.abs(cx - 0.5)
    line = np.abs(((cy + zig * 0.8) % 0.5) - 0.25)
    pattern = np.clip(1.0 - line / 0.035, 0, 1)
    edge = np.clip(1.0 - np.abs(cx - 0.02) / 0.02, 0, 1)
    grain = blur_wrap(rng.random((N, N)).astype(np.float32), 2)
    v = 0.82 - 0.12 * np.maximum(pattern, edge * 0.6) + 0.03 * (grain - 0.5)
    return np.repeat(v[..., None], 3, 2)


def ceiling():
    # 2 x 2 fissured acoustic tiles in a thin dark grid.
    fiss = rng.random((N, N)).astype(np.float32)
    fiss = (blur_wrap(fiss, 1) > 0.62).astype(np.float32) * 0.18
    cloud = norm(blur_wrap(rng.random((N, N)).astype(np.float32), 16))
    v = 0.86 - fiss + 0.05 * (cloud - 0.5)
    half = N // 2
    for k in (0, half):
        v[max(k - 3, 0):k + 3, :] = 0.42
        v[:, max(k - 3, 0):k + 3] = 0.42
    v[N - 3:, :] = 0.42
    v[:, N - 3:] = 0.42
    return np.repeat(v[..., None], 3, 2)


PASTELS = [(0.95, 0.88, 0.36), (0.36, 0.56, 0.88), (0.31, 0.75, 0.48), (0.94, 0.62, 0.70), (0.73, 0.64, 0.88),
           (0.66, 0.88, 0.78), (0.94, 0.55, 0.47), (0.66, 0.79, 0.94), (0.86, 0.86, 0.90)]


def pastel():
    # 4 x 4 glazed squares in random pastels (the mall's floor), thin pale grout.
    v = np.ones((N, N, 3), np.float32) * 0.92
    cell = N // 4
    for j in range(4):
        for i in range(4):
            c = np.array(PASTELS[rng.integers(0, len(PASTELS))], np.float32)
            glaze = 0.96 + 0.06 * norm(blur_wrap(rng.random((cell, cell)).astype(np.float32), 6))[..., None]
            v[j * cell + 3:(j + 1) * cell - 3, i * cell + 3:(i + 1) * cell - 3] = (c * glaze)[3:cell - 3, 3:cell - 3]
    return v


def tile():
    # 8 x 8 small glazed tiles, grout a shade darker.
    v = np.ones((N, N), np.float32) * 0.94
    cell = N // 8
    glaze = norm(blur_wrap(rng.random((N, N)).astype(np.float32), 4))
    v += 0.04 * (glaze - 0.5)
    for k in range(0, N, cell):
        v[k:k + 2, :] = 0.66
        v[:, k:k + 2] = 0.66
    return np.repeat(v[..., None], 3, 2)


if __name__ == "__main__":
    save("carpet", carpet())
    save("damask", damask())
    save("siding", siding())
    save("chevron", chevron())
    save("ceiling", ceiling())
    save("pastel", pastel())
    save("tile", tile())
