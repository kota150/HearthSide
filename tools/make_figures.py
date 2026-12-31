"""Draws the little characters: python3 tools/make_figures.py (needs Pillow) -> Art/Figures.tga, FigureData.lua
Everything is drawn in 128 x 128 cells and stacked in game: back, legs, body, head, eyes, hat. All of them face right."""
import os, sys
from PIL import Image, ImageDraw
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
S, C, COLS, ROWS = 4, 128, 8, 8
INK = (38, 26, 30)
cells, names = [], {}
class Cell:
    def __init__(self, name): self.im = Image.new('RGBA', (C * S, C * S)); self.d = ImageDraw.Draw(self.im); names[name] = len(cells); cells.append(self)
    def _p(self, pts): return [(x * S, y * S) for x, y in pts]
    def poly(self, pts, fill, ink=2.6):
        p = self._p(pts)
        if ink: self.d.line(p + p[:2], fill=INK, width=int(ink * 2 * S), joint='curve')
        self.d.polygon(p, fill=fill); return self
    def oval(self, x, y, rx, ry, fill, ink=2.6):
        if ink: self.d.ellipse([(x - rx - ink) * S, (y - ry - ink) * S, (x + rx + ink) * S, (y + ry + ink) * S], fill=INK)
        self.d.ellipse([(x - rx) * S, (y - ry) * S, (x + rx) * S, (y + ry) * S], fill=fill); return self
    def line(self, pts, fill, w, ink=2.6):
        p = self._p(pts)
        for col, ww in ([(INK, w + 2 * ink)] if ink else []) + [(fill, w)]:
            self.d.line(p, fill=col, width=int(ww * S), joint='curve')
            for x, y in (p[0], p[-1]): r = ww * S / 2; self.d.ellipse([x - r, y - r, x + r, y + r], fill=col)
        return self
    def arc(self, x, y, rx, ry, a, b, fill, w): self.d.arc([(x - rx) * S, (y - ry) * S, (x + rx) * S, (y + ry) * S], a, b, fill=fill, width=int(w * S)); return self
def dark(c, k=.78): return tuple(int(v * k) for v in c[:3])
def light(c, k=.3): return tuple(int(v + (255 - v) * k) for v in c[:3])

# Heads: a round skull at 64, 72 with a radius of 33, facing right ---------------------------------------------------------------
WHITE, IVORY, GOLD = (250, 246, 236), (240, 226, 188), (246, 196, 74)
RACES = {  # skin, hair (male), hair (female)
    'Human': ((246, 200, 160), (122, 78, 44), (232, 182, 84)), 'Dwarf': ((238, 178, 140), (196, 92, 40), (176, 84, 44)), 'Gnome': ((250, 206, 176), (238, 120, 164), (238, 120, 164)),
    'NightElf': ((186, 142, 206), (42, 142, 86), (52, 158, 98)), 'Orc': ((124, 168, 84), (44, 36, 40), (74, 44, 36)), 'Troll': ((104, 148, 200), (206, 48, 72), (214, 60, 92)),
    'Tauren': ((150, 104, 70), (78, 50, 36), (196, 158, 116)), 'Scourge': ((190, 198, 170), (58, 78, 72), (44, 96, 90)), 'Skyborne': ((126, 190, 238), (226, 236, 252), (176, 190, 246))}
def ear(c, skin, kind):
    if kind == 'long': c.poly([(40, 72), (8, 44), (34, 60)], skin).poly([(36, 68), (18, 53), (34, 63)], dark(skin, .85), 0)
    elif kind == 'big': c.oval(33, 74, 10, 12, skin).oval(33, 75, 5, 7, dark(skin, .85), 0)
    elif kind == 'point': c.poly([(38, 80), (17, 62), (38, 66)], skin)
    else: c.oval(35, 76, 6, 8, skin)
def head(race, sex):
    skin, hm, hf = RACES[race]; hair = hm if sex == 2 else hf; f = sex == 3; c = Cell(race + str(sex)); s = dark(hair, .8)
    if race == 'Tauren':
        c.poly([(42, 48), (22, 44), (14, 22), (30, 34), (48, 38)], IVORY); c.poly([(82, 46), (104, 42), (114, 20), (96, 32), (78, 37)], IVORY); c.poly([(36, 66), (14, 62), (20, 76), (38, 78)], skin)
        if f: c.line([(38, 78), (32, 100), (34, 114)], hair, 9)
        c.oval(64, 72, 33, 32, skin).oval(84, 86, 19, 15, light(skin, .45)); c.oval(80, 84, 2.4, 3, INK, 0).oval(93, 84, 2.4, 3, INK, 0).arc(87, 90, 7, 8, 40, 140, GOLD, 3)
        c.poly([(50, 40), (64, 34), (80, 41), (70, 54), (62, 46), (54, 54)], hair)
        if not f: c.poly([(72, 100), (84, 118), (94, 99)], hair)
        return
    if f and race not in ('Orc', 'Troll'): c.poly([(64, 38), (34, 46), (24, 78), (26, 106), (48, 104), (60, 80)], s)  # long hair behind
    if race == 'Troll': c.poly([(40, 60), (22, 52), (28, 34), (40, 38), (42, 14), (56, 30), (70, 8), (76, 32), (92, 22), (86, 48)], hair)
    if race == 'Gnome' and not f: c.poly([(36, 66), (18, 56), (30, 46), (28, 26), (46, 34), (58, 12), (68, 32), (86, 20), (86, 46)], hair)
    if race == 'Gnome' and f: c.oval(30, 48, 14, 14, hair).oval(90, 42, 14, 14, hair)
    if race == 'Orc': c.line([(44, 48), (26, 46), (22, 72)], hair, 9)
    c.oval(64, 72, 33, 32, skin)
    ear(c, skin, {'NightElf': 'long', 'Skyborne': 'long', 'Troll': 'long', 'Gnome': 'big', 'Orc': 'point'}.get(race, 'round'))
    c.oval(87, 86, 5, 3.5, tuple(int(a * .7 + b * .3) for a, b in zip(skin, (240, 90, 100))), 0)
    fringe = [(31, 68), (34, 48), (50, 38), (70, 37), (88, 46), (96, 62), (82, 56), (72, 50), (60, 58), (50, 56), (42, 70)]
    if race in ('Human', 'NightElf', 'Dwarf', 'Gnome') or race == 'Scourge' and f: c.poly(fringe, hair)
    if race == 'Scourge':
        if not f: c.poly([(32, 66), (36, 46), (54, 38), (60, 48), (46, 54), (42, 70)], hair)
        c.line([(68, 52), (76, 60)], dark(skin, .6), 2, 0).line([(76, 53), (69, 60)], dark(skin, .6), 2, 0); c.poly([(72, 94), (90, 92), (84, 101), (74, 102)], dark(skin, .8), 1.5); [c.line([(x, 93), (x, 98)], WHITE, 2, 0) for x in (77, 82, 87)]
    if race == 'Skyborne':
        c.poly([(31, 70), (30, 48), (16, 34), (46, 40), (44, 18), (62, 36), (74, 22), (76, 40), (94, 50), (96, 62), (78, 54), (62, 56), (46, 62), (42, 72)], hair); c.arc(80, 60, 6, 7, 180, 330, WHITE, 2.4)
        c.line([(74, 64), (62, 55), (48, 50)], hair, 2.4, 0)
    if race == 'NightElf': c.line([(80, 60), (92, 54), (104, 50)], hair, 2.6, 0); f and c.line([(74, 82), (73, 90)], (120, 60, 160), 3, 0)
    if race == 'Troll': c.poly([(84, 78), (104, 80), (100, 90), (84, 88)], skin, 2); c.line([(80, 95), (98, 100), (104, 82 if not f else 90)], IVORY, 6)
    if race == 'Orc':
        c.poly([(46, 42), (58, 34), (76, 36), (70, 44)], hair); c.line([(70, 56), (84, 59)], dark(skin, .6), 3.4, 0)
        for x in (76, 91): c.poly([(x - 3.5, 97), (x, 84 if not f else 88), (x + 3.5, 97)], IVORY, 1.8)
        if f: c.arc(35, 90, 5, 6, 0, 360, GOLD, 2.6)
    if race == 'Dwarf' and not f:
        c.poly([(40, 84), (60, 92), (74, 88), (98, 86), (100, 104), (88, 122), (72, 126), (52, 116), (42, 102)], hair); c.line([(72, 90), (84, 86), (98, 91)], light(hair, .25), 7, 1.6); c.line([(66, 102), (68, 116)], s, 2.4, 0).line([(82, 102), (80, 116)], s, 2.4, 0)
    elif race == 'NightElf' and not f: c.poly([(72, 98), (92, 95), (86, 114), (78, 112)], hair)
    elif race in ('Human', 'Gnome', 'NightElf', 'Skyborne', 'Dwarf'): c.arc(83, 89, 7, 6, 30, 130, INK, 2.6)
    if race == 'Gnome' and not f: c.poly([(74, 88), (86, 83), (99, 89), (88, 93)], hair, 1.8)
    if race == 'Dwarf' and f: c.line([(38, 80), (34, 106)], hair, 9).oval(34, 104, 4, 3, GOLD, 1.5)
for r in RACES:
    for x in (2, 3): head(r, x)

# Eyes ------------------------------------------------------------------------------------------------------------------------------
c = Cell('eyesOpen'); [c.oval(x, 74, 4.6, 6.6, INK, 0).oval(x + 1.6, 71, 1.9, 2.4, WHITE, 0) for x in (74, 92)]
c = Cell('eyesGlow'); [c.oval(x, 74, 4.4, 5.4, WHITE, 2.2) for x in (74, 92)]
c = Cell('eyesShut'); [c.arc(x, 72, 6, 5, 20, 160, INK, 3) for x in (74, 92)]
c = Cell('eyesHappy'); [c.arc(x, 77, 6, 7, 200, 340, INK, 3.2) for x in (74, 92)]
c = Cell('leg'); c.line([(64, 56), (64, 76)], WHITE, 9).oval(68, 80, 11, 6.5, WHITE)

# Outfits: back (behind everything), body, hat. In a body cell the shoulders are at y 50 and the hips at y 88 ----------------------
STEEL, WOOD, LEATHER = (176, 184, 198), (132, 86, 48), (112, 72, 46)
def body(c, main, trim, robe=False, belt=GOLD):
    if robe: c.poly([(50, 46), (78, 46), (92, 100), (36, 100)], main).line([(38, 98), (90, 98)], trim, 5, 0)
    else: c.poly([(48, 46), (80, 46), (84, 90), (44, 90)], main)
    c.poly([(66, 46), (78, 46), (82, 80 if not robe else 98), (70, 80 if not robe else 98)], light(main, .22), 0); c.line([(46 if not robe else 45, 76), (82 if not robe else 84, 76)], belt, 5, 0)
def arms(c, sleeve, glove, front=((78, 56), (92, 72)), back=((50, 56), (38, 72))):
    for a, b in (back, front): c.line([a, b], sleeve, 9); c.oval(b[0], b[1], 5.5, 5.5, glove, 2)
def outfit(cls, back, front, hat):
    for part, fn in (('back', back), ('body', front), ('hat', hat)): fn(Cell(cls + part))
def staff(c, x=96, top=20, wood=WOOD): c.line([(x, top), (x - 3, 104)], wood, 5)
def cape(col): return lambda c: c.poly([(46, 48), (80, 48), (72, 100), (26, 102)], col)
def warrior(c): body(c, (150, 64, 50), GOLD, belt=LEATHER); c.oval(48, 52, 10, 8, STEEL).oval(82, 52, 10, 8, STEEL); arms(c, STEEL, LEATHER); c.oval(36, 76, 16, 17, (150, 64, 50)).oval(36, 76, 6, 6, STEEL, 1.6)
def warriorback(c): c.poly([(92, 74), (108, 22), (114, 14), (117, 25), (100, 78)], STEEL); c.line([(86, 70), (106, 78)], GOLD, 5)
def warriorhat(c): c.poly([(31, 66), (34, 44), (52, 32), (76, 32), (94, 46), (97, 62), (80, 57), (70, 62), (48, 60)], STEEL); c.poly([(50, 34), (44, 14), (62, 20), (84, 12), (78, 34)], (190, 52, 44)); c.line([(34, 62), (68, 60), (95, 58)], GOLD, 4, 0)
def mage(c): body(c, (62, 92, 190), GOLD, True); arms(c, (62, 92, 190), (240, 224, 200))
def mageback(c): staff(c, 98, 36); c.oval(98, 26, 9, 9, (120, 222, 255)).oval(101, 23, 3, 3, WHITE, 0)
def magehat(c): c.poly([(42, 48), (52, 26), (40, 4), (66, 14), (84, 48)], (62, 92, 190)); c.oval(63, 50, 42, 7.5, (50, 76, 168)); c.line([(44, 43), (82, 43)], GOLD, 5, 0); c.poly([(62, 22), (65, 28), (71, 29), (66, 33), (68, 39), (62, 35), (56, 39), (58, 33), (53, 29), (59, 28)], GOLD, 0)
def rogue(c): body(c, (62, 58, 72), (150, 40, 50), belt=(150, 40, 50)); arms(c, (48, 44, 58), (96, 66, 46)); c.poly([(92, 70), (112, 52), (109, 64), (97, 76)], STEEL); c.poly([(37, 70), (22, 50), (24, 63), (33, 76)], STEEL)
def roguehat(c):
    c.poly([(66, 28), (44, 34), (27, 56), (26, 88), (36, 100), (44, 84), (42, 62), (56, 52), (80, 50), (97, 62), (92, 42)], (62, 58, 72)); c.poly([(48, 82), (72, 86), (99, 82), (92, 100), (72, 107), (52, 99)], (150, 40, 50))
def druid(c): body(c, (92, 124, 62), (222, 150, 58), True, (222, 150, 58)); arms(c, (92, 124, 62), LEATHER); [c.poly([(x, 46), (x + 6, 58), (x + 12, 46)], (222, 150, 58), 1.6) for x in (48, 58, 68)]
def druidback(c): c.line([(94, 104), (98, 44), (90, 26), (100, 18), (108, 28), (102, 34)], WOOD, 5.5); c.oval(88, 40, 6, 4, (120, 190, 80), 1.8)
def druidhat(c):
    for pts in ([(48, 44), (38, 26), (24, 20)], [(39, 28), (40, 10)], [(78, 42), (88, 24), (104, 18)], [(88, 25), (86, 8)]): c.line(pts, (170, 122, 76), 5.5)
    for x, y in ((40, 48), (52, 42), (64, 40), (76, 42), (88, 48)): c.oval(x, y, 7.5, 4.8, (120, 190, 80), 1.8)
def hunter(c): body(c, (70, 128, 80), LEATHER, belt=LEATHER); c.line([(48, 50), (80, 84)], LEATHER, 5, 0); arms(c, (70, 128, 80), LEATHER)
def hunterback(c):
    c.poly([(26, 46), (42, 40), (52, 82), (38, 86)], LEATHER); [c.line([(x, 44), (x - 6, 26)], IVORY, 2.6, 1.6).oval(x - 6, 25, 3.4, 4.6, (220, 70, 60), 1.4) for x in (30, 38)]
    c.arc(84, 68, 27, 38, -80, 80, INK, 9.5); c.arc(84, 68, 25.6, 36.6, -78, 78, WOOD, 5.5); c.line([(89, 32), (89, 104)], WHITE, 1.6, 0)
def hunterhat(c): c.poly([(30, 54), (46, 34), (72, 28), (88, 44), (116, 54), (84, 58)], (58, 112, 68)); c.line([(36, 53), (90, 51)], LEATHER, 5, 0); c.poly([(50, 42), (30, 20), (22, 6), (44, 16), (58, 38)], (224, 70, 60))
def shaman(c): body(c, (46, 92, 156), (120, 222, 255), belt=LEATHER); c.oval(49, 52, 10, 7, (150, 122, 92)).oval(81, 52, 10, 7, (150, 122, 92)); arms(c, (46, 92, 156), LEATHER); [c.oval(x, 60 + abs(x - 65) * -.25, 3, 3, IVORY, 1.2) for x in (55, 62, 69, 76)]
def shamanback(c): c.line([(92, 84), (102, 40)], WOOD, 5.5); c.poly([(88, 40), (92, 20), (118, 26), (114, 46)], STEEL); c.poly([(108, 2), (98, 15), (105, 15), (100, 26), (114, 12), (107, 12)], (120, 222, 255), 1.6)
def shamanhat(c): c.line([(33, 58), (62, 51), (96, 56)], (170, 60, 50), 8); [c.poly([(x, 50), (x - 12, 18 + k), (x - 4, 12 + k), (x + 7, 48)], col) for x, k, col in ((44, 8, WHITE), (58, 0, (120, 200, 240)), (73, 4, WHITE))]
def priest(c): body(c, (244, 240, 230), GOLD, True); c.line([(64, 48), (66, 98)], GOLD, 5, 0); arms(c, (244, 240, 230), (250, 222, 190))
def priestback(c): staff(c, 98, 34, GOLD); c.arc(98, 24, 10, 10, 0, 360, INK, 8); c.arc(98, 24, 8.4, 8.4, 0, 360, GOLD, 4.4); c.oval(98, 24, 2.6, 2.6, WHITE, 0)
def priesthat(c): c.arc(64, 23, 27, 9, 0, 360, INK, 8.5); c.arc(64, 23, 25.4, 7.4, 0, 360, (255, 226, 120), 4.6)
def warlock(c): body(c, (92, 54, 128), (120, 220, 80), True, (120, 220, 80)); arms(c, (92, 54, 128), (60, 40, 70)); c.poly([(84, 68), (88, 48), (94, 56), (98, 42), (104, 56), (102, 70), (93, 76)], (120, 220, 80), 2); c.oval(94, 66, 4, 5, (226, 255, 170), 0)
def warlockback(c): c.poly([(48, 56), (28, 26), (56, 42), (64, 44), (76, 42), (100, 28), (82, 56)], (60, 36, 88))
def warlockhat(c): c.poly([(66, 30), (44, 36), (27, 58), (26, 84), (40, 88), (42, 64), (58, 53), (80, 51), (97, 62), (92, 42)], (92, 54, 128)); c.poly([(46, 38), (28, 28), (26, 6), (40, 22), (58, 32)], IVORY); c.poly([(76, 33), (90, 22), (92, 2), (103, 22), (90, 42)], IVORY)
def paladin(c): body(c, (232, 214, 170), GOLD); c.oval(48, 52, 11, 9, GOLD).oval(82, 52, 11, 9, GOLD); arms(c, STEEL, GOLD); c.poly([(62, 56), (68, 56), (68, 60), (72, 60), (72, 65), (68, 65), (68, 72), (62, 72), (62, 65), (58, 65), (58, 60), (62, 60)], (200, 60, 70), 0)
def paladinback(c): cape((216, 96, 146))(c); c.line([(92, 92), (102, 36)], LEATHER, 5.5); c.poly([(84, 34), (88, 12), (122, 18), (118, 40)], GOLD); c.oval(103, 26, 5, 5, (120, 200, 255), 1.6)
def paladinhat(c): c.poly([(32, 60), (34, 42), (46, 50), (54, 32), (64, 46), (76, 32), (82, 48), (95, 42), (97, 58), (64, 54)], GOLD); c.oval(66, 51, 4.4, 4.4, (120, 200, 255), 1.6)
CLASSES = {'WARRIOR': (warriorback, warrior, warriorhat, (108, 104, 116)), 'MAGE': (mageback, mage, magehat, (50, 60, 120)), 'ROGUE': (lambda c: cape((44, 40, 54))(c), rogue, roguehat, (48, 42, 52)), 'DRUID': (druidback, druid, druidhat, (118, 78, 50)),
    'HUNTER': (hunterback, hunter, hunterhat, (112, 74, 48)), 'SHAMAN': (shamanback, shaman, shamanhat, (122, 88, 60)), 'PRIEST': (priestback, priest, priesthat, (206, 178, 120)), 'WARLOCK': (warlockback, warlock, warlockhat, (58, 40, 72)), 'PALADIN': (paladinback, paladin, paladinhat, (206, 168, 84))}
for k, (b, m, h, _) in CLASSES.items(): outfit(k, b, m, h)

assert len(cells) <= COLS * ROWS, len(cells)
sheet = Image.new('RGBA', (COLS * C, ROWS * C))
for i, c in enumerate(cells): sheet.paste(c.im.resize((C, C), Image.LANCZOS), (i % COLS * C, i // COLS * C))
sheet.save(os.path.join(ROOT, 'Art/Figures.tga'))
tall = {'Human': 1, 'Dwarf': .84, 'Gnome': .74, 'NightElf': 1.1, 'Orc': 1.05, 'Troll': 1.1, 'Tauren': 1.18, 'Scourge': .97, 'Skyborne': 1.08}
glow = {'NightElf': (1, .93, .55), 'Scourge': (1, .86, .3), 'Skyborne': (1, .82, .35)}
f3 = lambda c: '{ %s }' % ', '.join('%.2f' % (v / 255 if max(c) > 1 else v) for v in c)
with open(os.path.join(ROOT, 'FigureData.lua'), 'w') as o:
    o.write('-- Generated by tools/make_figures.py. Do not edit by hand. Where each part is in Art/Figures.tga (cells of 128, 8 to a row).\nlocal _, NS = ...\nNS.FigureParts = {\n')
    for n, i in names.items(): o.write('  %s = %d,\n' % (n, i))
    o.write('}\nNS.FigureSize = { %s }\nNS.FigureGlow = { %s }\nNS.FigureBoots = { %s }\n' % (', '.join('%s = %s' % kv for kv in tall.items()), ', '.join('%s = %s' % (k, f3(v)) for k, v in glow.items()), ', '.join('%s = %s' % (k, f3(v[3])) for k, v in CLASSES.items())))
if len(sys.argv) > 1:  # a contact sheet of everyone, to look at
    out = Image.new('RGBA', (9 * 150, 18 * 150 // 2 + 10), (70, 62, 56, 255)); cell = lambda n: sheet.crop((names[n] % COLS * C, names[n] // COLS * C, names[n] % COLS * C + C, names[n] // COLS * C + C))
    for ri, r in enumerate(RACES):
        for ci, k in enumerate(CLASSES):
            sex = 2 + (ri + ci) % 2; g = Image.new('RGBA', (170, 210)); b = CLASSES[k][3]; leg = Image.merge('RGBA', [ch.point(lambda v, m=m: v * m // 255) for ch, m in zip(cell('leg').split(), b + (255,))])
            for im, x, y in ((cell(k + 'back'), 20, 66), (leg, 11, 108), (leg, 29, 108), (cell(k + 'body'), 20, 66), (cell(r + str(sex)), 20, 14), (cell('eyesGlow' if r in glow else 'eyesOpen'), 20, 14), (cell(k + 'hat'), 20, 14)): g.alpha_composite(im, (x, y))
            z = .72 * tall[r] / 1.18; g = g.resize((int(170 * z), int(210 * z)), Image.LANCZOS); out.alpha_composite(g, (ci * 150 + 75 - g.width // 2, ri * 150 + 146 - g.height))
    out.convert('RGB').save(sys.argv[1])
