"""Draws docs/logo/hearthside-logo-400.png: python3 tools/make_logo.py (needs Pillow)"""
import math, os, random
from PIL import Image, ImageDraw, ImageFilter
N = 1600; random.seed(7)
im = Image.new('RGBA', (N, N)); d = ImageDraw.Draw(im)
for y in range(N): t = y / N; d.line((0, y, N, y), fill=(int(22 + 46 * t), int(20 + 22 * t), int(48 + 8 * t), 255))
for _ in range(60): x, y, r = random.randrange(N), random.randrange(760), random.choice((3, 4, 6)); d.ellipse((x - r, y - r, x + r, y + r), fill=(255, 236, 200, 210))
def hills(base, amp, col): d.polygon([(0, N)] + [(x, base + amp * math.sin(x / 210 + base)) for x in range(0, N + 1, 20)] + [(N, N)], fill=col)
hills(980, 45, (34, 28, 44, 255)); hills(1180, 30, (46, 32, 34, 255))
glow = Image.new('RGBA', im.size); g = ImageDraw.Draw(glow)
for r, a in ((700, 60), (520, 80), (340, 110)): g.ellipse((800 - r, 960 - r, 800 + r, 960 + r), fill=(255, 140, 40, a))
im.alpha_composite(glow.filter(ImageFilter.GaussianBlur(110))); d = ImageDraw.Draw(im)
def person(x, foot, h, col, lit):  # a hooded traveller, lit from the fire's side
    w = h * .30
    for dx, c in ((0, col), (lit * w * .16, tuple(min(255, v + 34) for v in col))):
        k = 1 if dx == 0 else .72
        d.polygon([(x + dx - w * k, foot), (x + dx - w * .42 * k, foot - h * .68), (x + dx + w * .42 * k, foot - h * .68), (x + dx + w * k, foot)], fill=c + (255,))
        r = h * .17 * k; d.ellipse((x + dx - r, foot - h * .98 + (1 - k) * r, x + dx + r, foot - h * .98 + 2 * r), fill=c + (255,))
    r = h * .095; fx = x + lit * w * .30; d.ellipse((fx - r, foot - h * .90, fx + r, foot - h * .90 + 2.1 * r), fill=(240, 184, 130, 255))
person(330, 1235, 540, (58, 92, 140), 1); person(1270, 1235, 540, (138, 60, 52), -1); person(545, 1200, 370, (74, 112, 70), 1); person(1055, 1200, 370, (112, 78, 134), -1)
def log(x0, y0, x1, y1): d.line((x0, y0, x1, y1), fill=(122, 76, 44, 255), width=78); [d.ellipse((x - 39, y - 39, x + 39, y + 39), fill=(170, 116, 70, 255)) for x, y in ((x0, y0), (x1, y1))]
def flame(w, h, col, base=1290):
    pts = []
    for i in range(61): t = i / 60; pts.append((800 - w * math.sin(math.pi * t ** .62) * (1 - .15 * math.sin(6 * t)) + 26 * math.sin(4 * t) * t, base - h * t))
    for i in range(60, -1, -1): t = i / 60; pts.append((800 + w * math.sin(math.pi * t ** .62) * (1 + .12 * math.sin(7 * t)) + 26 * math.sin(4 * t) * t, base - h * t))
    d.polygon(pts, fill=col)
flame(215, 690, (226, 74, 24, 255)); flame(158, 520, (250, 142, 34, 255)); flame(98, 340, (255, 212, 92, 255)); flame(48, 180, (255, 246, 206, 255))
log(600, 1350, 1000, 1262); log(1000, 1350, 600, 1262)
for _ in range(18): x, y, r = 800 + random.randrange(-210, 210), random.randrange(330, 760), random.choice((5, 8, 10)); d.ellipse((x - r, y - r, x + r, y + r), fill=(255, 176, 70, 230))
mask = Image.new('L', im.size); ImageDraw.Draw(mask).rounded_rectangle((0, 0, N - 1, N - 1), 190, fill=255)
d.rounded_rectangle((18, 18, N - 19, N - 19), 175, outline=(214, 164, 84, 255), width=36); im.putalpha(mask)
im.resize((400, 400), Image.LANCZOS).save(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../docs/logo/hearthside-logo-400.png'))
