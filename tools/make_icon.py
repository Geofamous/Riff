from PIL import Image, ImageDraw, ImageFilter
import math, sys
S = 2048  # draw big, downscale for smooth edges
out = sys.argv[1]

# Purple diagonal gradient background
bg = Image.new("RGB", (S, S))
top, bot = (155, 81, 255), (76, 18, 168)
px = bg.load()
for y in range(S):
    for x in range(S):
        t = (x * 0.35 + y * 0.65) / S
        px[x, y] = tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3))

# Soft glow behind the guitar
glow = Image.new("L", (S, S), 0)
ImageDraw.Draw(glow).ellipse((S*0.18, S*0.18, S*0.82, S*0.82), fill=90)
glow = glow.filter(ImageFilter.GaussianBlur(S*0.08))
bg = Image.composite(Image.new("RGB", (S, S), (200, 150, 255)), bg, glow)

# Guitar drawn upright on its own layer, then rotated
G = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(G)
cx = S / 2
white = (255, 255, 255, 255)
purple_dark = (60, 14, 130, 255)
accent = (255, 214, 102, 255)

# Neck + headstock
neck_w = S * 0.055
d.rounded_rectangle((cx - neck_w/2, S*0.10, cx + neck_w/2, S*0.62), radius=neck_w*0.3, fill=white)
head_w, head_h = S*0.095, S*0.13
d.rounded_rectangle((cx - head_w/2, S*0.02, cx + head_w/2, S*0.02 + head_h), radius=S*0.025, fill=white)
for i in range(3):
    y = S*0.045 + i * S*0.035
    for side in (-1, 1):
        x = cx + side * (head_w/2 + S*0.018)
        r = S*0.016
        d.ellipse((x - r, y - r, x + r, y + r), fill=white)
# Frets
for i in range(1, 9):
    y = S*0.16 + i * S*0.045
    d.line((cx - neck_w/2, y, cx + neck_w/2, y), fill=purple_dark, width=int(S*0.006))

# Body: two overlapping circles
upper_r, lower_r = S*0.16, S*0.205
upper_c, lower_c = S*0.60, S*0.78
d.ellipse((cx - upper_r, upper_c - upper_r, cx + upper_r, upper_c + upper_r), fill=white)
d.ellipse((cx - lower_r, lower_c - lower_r, cx + lower_r, lower_c + lower_r), fill=white)
# waist smoothing
d.rectangle((cx - upper_r*0.85, upper_c, cx + upper_r*0.85, lower_c - lower_r*0.6), fill=white)

# Sound hole with ring
hole_c, hole_r = S*0.64, S*0.07
ring = S*0.012
d.ellipse((cx - hole_r - ring*2, hole_c - hole_r - ring*2, cx + hole_r + ring*2, hole_c + hole_r + ring*2), fill=accent)
d.ellipse((cx - hole_r - ring*0.6, hole_c - hole_r - ring*0.6, cx + hole_r + ring*0.6, hole_c + hole_r + ring*0.6), fill=white)
d.ellipse((cx - hole_r, hole_c - hole_r, cx + hole_r, hole_c + hole_r), fill=purple_dark)

# Bridge
bw, bh = S*0.16, S*0.035
by = S*0.83
d.rounded_rectangle((cx - bw/2, by - bh/2, cx + bw/2, by + bh/2), radius=bh*0.4, fill=purple_dark)

# Strings
for i in range(6):
    x = cx - neck_w*0.36 + i * (neck_w*0.72/5)
    d.line((x, S*0.09, x, by), fill=(200, 180, 235, 255), width=max(2, int(S*0.003)))

# Shadow + rotate + scale into place
G = G.rotate(-38, resample=Image.BICUBIC, center=(cx, S*0.5))
G = G.resize((int(S*0.86), int(S*0.86)), Image.LANCZOS)
layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
off = ((S - G.width)//2 + int(S*0.015), (S - G.height)//2 + int(S*0.02))
layer.paste(G, off, G)
shadow_alpha = layer.split()[3].filter(ImageFilter.GaussianBlur(S*0.02)).point(lambda a: int(a*0.45))
shadow = Image.new("RGBA", (S, S), (25, 0, 60, 255)); shadow.putalpha(shadow_alpha)
base = bg.convert("RGBA")
base.alpha_composite(shadow, (int(S*0.012), int(S*0.03)))
base.alpha_composite(layer)
base.convert("RGB").resize((1024, 1024), Image.LANCZOS).save(out)
print("saved", out)
