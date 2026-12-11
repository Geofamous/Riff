"""Draws Riff's app icon: a hand-inked electric guitar on purple.

Usage: python make_icon.py out.png
Deterministic (fixed seed), Pillow only, so CI reproduces the exact same icon.
"""
import math
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = sys.argv[1] if len(sys.argv) > 1 else "icon.png"
S = 2048                      # supersampled canvas; saved at 1024
rng = random.Random(7)

INK = (30, 14, 52)
PURPLE = (112, 66, 214)
PURPLE_LIGHT = (146, 104, 236)
BODY = (255, 84, 96)
BODY_SHADE = (214, 52, 78)
GUARD = (255, 244, 222)
MAPLE = (243, 196, 120)
ROSEWOOD = (120, 62, 40)
CHROME = (226, 226, 236)
YELLOW = (255, 214, 74)


# ---------- helpers ----------

def wobble_fn(amp, freq):
    """Smooth 1-D noise built from a few random sines."""
    waves = [(rng.uniform(0.6, 1.4) * freq * k, rng.uniform(0, 6.283), amp / k) for k in (1, 2, 3)]
    return lambda t: sum(a * math.sin(f * t + p) for f, p, a in waves)


def catmull(points, steps=14, closed=True):
    pts = points + points[:3] if closed else [points[0]] + points + [points[-1]]
    out = []
    for i in range(len(pts) - 3):
        p0, p1, p2, p3 = pts[i:i + 4]
        for s in range(steps):
            t = s / steps
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[j]) + (-p0[j] + p2[j]) * t
                                    + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in (0, 1)))
    return out


def jitter(points, amp=6.0, freq=0.05):
    wx, wy = wobble_fn(amp, freq), wobble_fn(amp, freq)
    return [(x + wx(i), y + wy(i)) for i, (x, y) in enumerate(points)]


ANGLE = math.radians(-40)
SCALE = 1.2
MID_Y = -420          # middle of the guitar (headstock top -1240, body bottom 400)
CX, CY = S * 0.48, S * 0.475


def T(p):
    """Guitar space -> canvas (rotate, scale, place)."""
    x, y = p
    y = y - MID_Y
    xr = x * math.cos(ANGLE) - y * math.sin(ANGLE)
    yr = x * math.sin(ANGLE) + y * math.cos(ANGLE)
    return (CX + xr * SCALE, CY + yr * SCALE)


def TT(points):
    return [T(p) for p in points]


def fill(draw, points, color, offset=(0, 0)):
    draw.polygon([(x + offset[0], y + offset[1]) for x, y in points], fill=color)


def brush(draw, points, width, color, closed=True, taper=False):
    """Ink line with pressure variation: overlapping dabs along the path."""
    pts = points + [points[0]] if closed else points
    press = wobble_fn(0.22, 0.09)
    n = len(pts)
    for i in range(n - 1):
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        seg = math.hypot(x1 - x0, y1 - y0)
        k = max(1, int(seg / 3))
        for s in range(k):
            t = s / k
            x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
            w = width * (1 + press(i + t))
            if taper:
                u = (i + t) / (n - 1)
                w *= min(1.0, 0.35 + 2.2 * min(u, 1 - u))
            r = w / 2
            draw.ellipse((x - r, y - r, x + r, y + r), fill=color)


def rrect(cx, cy, w, h, r, steps=6):
    """Rounded rectangle outline points (guitar space)."""
    pts = []
    for (ox, oy, a0) in ((w / 2 - r, -h / 2 + r, -90), (w / 2 - r, h / 2 - r, 0),
                         (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180)):
        for s in range(steps + 1):
            a = math.radians(a0 + 90 * s / steps)
            pts.append((cx + ox + r * math.cos(a), cy + oy + r * math.sin(a)))
    return pts


def circle(cx, cy, r, steps=28):
    return [(cx + r * math.cos(2 * math.pi * s / steps), cy + r * math.sin(2 * math.pi * s / steps)) for s in range(steps)]


# ---------- background ----------

img = Image.new("RGB", (S, S), PURPLE)
d = ImageDraw.Draw(img)

# soft lighter blob, painted loosely
blob = Image.new("L", (S, S), 0)
ImageDraw.Draw(blob).ellipse((S * 0.12, S * 0.08, S * 0.95, S * 0.9), fill=255)
blob = blob.filter(ImageFilter.GaussianBlur(S * 0.12))
img = Image.composite(Image.new("RGB", (S, S), PURPLE_LIGHT), img, blob)
d = ImageDraw.Draw(img)

# hand-drawn lightning bolts and sparkles behind the guitar
def bolt(x, y, s, rot):
    base = [(0, -1), (0.45, -0.1), (0.1, -0.05), (0.35, 1), (-0.4, 0.05), (-0.05, 0.02)]
    c, si = math.cos(rot), math.sin(rot)
    pts = [(x + s * (px * c - py * si), y + s * (px * si + py * c)) for px, py in base]
    pts = jitter(pts, amp=4, freq=0.9)
    fill(d, pts, YELLOW)
    brush(d, pts, 13, INK)

def sparkle(x, y, s):
    for a in (0, math.pi / 2):
        p = [(x - s * math.cos(a), y - s * math.sin(a)), (x + s * math.cos(a), y + s * math.sin(a))]
        brush(d, jitter(p, 2, 1), 16, GUARD, closed=False, taper=True)

bolt(S * 0.8, S * 0.2, 190, 0.3)
bolt(S * 0.17, S * 0.8, 150, -0.35)
sparkle(S * 0.6, S * 0.1, 44)
sparkle(S * 0.92, S * 0.45, 30)
sparkle(S * 0.08, S * 0.55, 36)
sparkle(S * 0.4, S * 0.92, 28)

# ---------- guitar geometry (upright, body centre at 0,0) ----------

body_ctrl = [(0, 400), (180, 382), (300, 300), (342, 175), (318, 60), (268, -12), (292, -100),
             (322, -215), (300, -320), (246, -352), (200, -318), (160, -232), (106, -178),
             (50, -190), (-50, -190), (-108, -196), (-160, -250), (-210, -350), (-266, -364),
             (-306, -292), (-306, -168), (-276, -44), (-320, 64), (-342, 180), (-306, 304),
             (-186, 384)]
body_ctrl = [(x * 1.08, y) for x, y in body_ctrl]   # a little chunkier
body = TT(jitter(catmull(body_ctrl), amp=5))

guard_ctrl = [(40, 330), (170, 300), (230, 220), (220, 120), (140, 60), (110, -40), (70, -150),
              (-60, -150), (-150, -170), (-205, -100), (-170, 0), (-230, 110), (-250, 230),
              (-150, 320)]
guard = TT(jitter(catmull(guard_ctrl), amp=4))

neck = TT(jitter([(-50, -170), (-44, -960), (44, -960), (50, -170)], amp=3, freq=0.8))
fretboard = TT(jitter([(-42, -170), (-38, -955), (38, -955), (42, -170)], amp=2, freq=0.8))

head_ctrl = [(-40, -950), (-78, -1010), (-92, -1120), (-70, -1210), (0, -1240), (70, -1210),
             (92, -1120), (78, -1010), (40, -950)]
head = TT(jitter(catmull(head_ctrl, closed=True), amp=4))

# ---------- paint guitar ----------

SHIFT = (16, 20)   # misregistered print: fills sit slightly off the ink

# drop shadow
shadow = Image.new("L", (S, S), 0)
sd = ImageDraw.Draw(shadow)
for shape in (body, neck, head):
    sd.polygon([(x + 30, y + 42) for x, y in shape], fill=110)
shadow = shadow.filter(ImageFilter.GaussianBlur(26))
img = Image.composite(Image.new("RGB", (S, S), (52, 22, 112)), img, shadow)
d = ImageDraw.Draw(img)

fill(d, head, MAPLE, SHIFT)
fill(d, neck, MAPLE, SHIFT)
fill(d, fretboard, ROSEWOOD, SHIFT)
fill(d, body, BODY, SHIFT)

# painted shading stroke along one edge of the body
shade = TT(jitter(catmull([(250, 40), (300, 160), (280, 280), (170, 360), (40, 380)], closed=False), amp=4))
brush(d, [(x + SHIFT[0], y + SHIFT[1]) for x, y in shade], 46, BODY_SHADE, closed=False, taper=True)

fill(d, guard, GUARD, SHIFT)

# frets and inlay dots
for i in range(1, 15):
    y = -170 - (785 * (1 - 0.94 ** i) / (1 - 0.94 ** 15))
    brush(d, TT(jitter([(-40, y), (40, y)], amp=1.5, freq=2)), 7, CHROME, closed=False)
for i in (3, 5, 7, 9):
    y = -170 - (785 * (1 - 0.94 ** (i + 0.5)) / (1 - 0.94 ** 15))
    cx, cy = T((0, y))
    d.ellipse((cx - 9, cy - 9, cx + 9, cy + 9), fill=GUARD)

# pickups, bridge, knobs, switch
for py in (-70, 70):
    pu = TT(jitter(rrect(-10, py, 200, 52, 22), amp=2.5))
    fill(d, pu, INK)
    for k in range(6):
        cx, cy = T((-80 + k * 28, py))
        d.ellipse((cx - 7, cy - 7, cx + 7, cy + 7), fill=CHROME)
bridge = TT(jitter(rrect(-10, 205, 210, 40, 12), amp=2))
fill(d, bridge, CHROME)
brush(d, bridge, 10, INK)
for kx, ky in ((150, 200), (190, 268), (128, 290)):
    kn = TT(jitter(circle(kx, ky, 26), amp=2))
    fill(d, kn, CHROME)
    brush(d, kn, 9, INK)
brush(d, TT([(-170, 40), (-205, 10)]), 16, INK, closed=False)

# tuners: 3 + 3 on a rounded headstock
for side in (-1, 1):
    for k in range(3):
        y = -1020 - k * 70
        peg = TT(jitter(circle(side * 112, y, 20, 18), amp=2))
        fill(d, peg, CHROME)
        brush(d, peg, 9, INK)
        brush(d, TT([(side * 62, y), (side * 94, y)]), 10, INK, closed=False)

# ink outlines
brush(d, head, 15, INK)
brush(d, neck, 14, INK)
brush(d, guard, 11, INK)
brush(d, body, 17, INK)

# strings: thin, slightly uneven
for k in range(6):
    x0 = -30 + k * 12
    x1 = -45 + k * 18
    line = TT([(x0, -990), (x0 * 0.98, -600), (x1 * 0.9, -170), (x1, 205)])
    brush(d, line, 4.2, (248, 248, 252), closed=False)

# a quick "highlight" swoosh on the body, like a marker stroke
hl = TT(jitter(catmull([(-250, 120), (-270, 220), (-220, 310)], closed=False), amp=3))
brush(d, hl, 18, (255, 170, 176), closed=False, taper=True)

# ---------- paper grain + downsample ----------

grain = Image.effect_noise((S, S), 28).convert("RGB")
img = ImageChops.overlay(img, Image.blend(Image.new("RGB", (S, S), (128, 128, 128)), grain, 0.35))
img = img.resize((1024, 1024), Image.LANCZOS)
img.save(OUT)
print("saved", OUT)
