#!/usr/bin/env python3
"""Original wallpaper in the spirit of the NieR: Automata menus (no game assets): paper, grid, staff lines, border."""
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H, S = 1920, 1080, 1                       # both monitors are 1080p; for 4K use 3840, 2160, 2
paper, line, ink = (205, 200, 176), (180, 175, 154), (78, 75, 66)
img = Image.new("RGB", (W, H), paper)

# staff lines: thin parallel strokes and arcs, drawn at 2x and reduced for smooth edges
big = Image.new("L", (W * 4, H * 4), 0); d = ImageDraw.Draw(big); u = S * 4
def ln(x1, y1, x2, y2, w=1.2): d.line([x1 * u, y1 * u, x2 * u, y2 * u], fill=255, width=int(w * u))
for off in (0, 14, 190, 204, 218): ln(120 + off * 1.0, 60, 1130 + off, 1020)
for off in (0, 13, 26, 39, 52): ln(980 + off, 60, 1900 + off, 935)
for off in (0, 14): ln(-40, 640 + off, 560, 575 + off)
for r in (520, 532, 760): d.ellipse([(180 - r) * u, (140 - r) * u, (180 + r) * u, (140 + r) * u], outline=255, width=int(1.2 * u))
for r in (430, 442, 454): d.ellipse([(1660 - r) * u, (900 - r) * u, (1660 + r) * u, (900 + r) * u], outline=255, width=int(1.2 * u))
mask = big.resize((W, H), Image.LANCZOS).point(lambda v: int(v * .62))
img.paste(Image.new("RGB", (W, H), line), (0, 0), mask)

# border: rule, dashes and three-dot clusters, mirrored at the bottom
big = Image.new("L", (W * 4, H * 4), 0); d = ImageDraw.Draw(big)
def border(y, s):
    d.rectangle([0, y * u, 1920 * u, (y + 1.5) * u], fill=255)
    for i, x in enumerate(range(24, 1920, 36)):
        yy = y + 5 if s > 0 else y - 4
        d.rectangle([(x - 7) * u, (yy - 1.5) * u, (x + 7) * u, (yy + 1.5) * u], fill=255)
        for dx, dy in ((-5, 10), (5, 10), (0, 17)):
            cx, cy, r = x + 18 + dx, y + dy * s, 1.9
            d.ellipse([(cx - r) * u, (cy - r) * u, (cx + r) * u, (cy + r) * u], fill=255)
PLAIN = "--plain" in sys.argv                  # the menu's ground: no border, it draws its own
if not PLAIN: border(58, 1); border(986, -1)
img.paste(Image.new("RGB", (W, H), ink), (0, 0), big.resize((W, H), Image.LANCZOS))

# fine monitor grid, then limb darkening as on a convex screen
a = np.asarray(img).astype(np.float32)
a[::4 * S, :, :] *= .982; a[:, ::4 * S, :] *= .982
y, x = np.mgrid[0:H, 0:W].astype(np.float32)
r = np.sqrt(((x / W - .5) * 2) ** 2 * .9 + ((y / H - .5) * 2) ** 2 * .9)
a *= (1 - .26 * np.clip(r - .55, 0, None) ** 1.7)[..., None]
a += np.random.default_rng(2).normal(0, .8, (H, W, 1))         # hides banding in the vignette
Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(Path(__file__).resolve().parent / ("../menu/ground.png" if PLAIN else "nier-paper-wallpaper.png"), optimize=True)
