"""Draws the addon's windows from their simulated layout, with the game's own art:  python tests/render.py OUTDIR CACHE [name]
CACHE holds db2/listfile.csv, db2/UiTextureAtlas.csv and db2/UiTextureAtlasMember.csv from wago.tools; art is downloaded into it
as needed. Characters and props are drawn as plain shapes: only the game can draw its models."""
import csv, os, re, struct, subprocess, sys, urllib.request
from functools import lru_cache
from PIL import Image, ImageDraw, ImageFont
from harness import Client
OUT, CACHE = sys.argv[1], sys.argv[2]; ONLY = sys.argv[3] if len(sys.argv) > 3 else ''
BUILD = '1.60.1.71619'
os.makedirs(OUT, exist_ok=True); os.makedirs(CACHE + '/render', exist_ok=True)
FONT = subprocess.run(['fc-match', '-f', '%{file}', 'Noto Sans:medium'], capture_output=True, text=True).stdout
files = {}
for l in open(CACHE + '/db2/listfile.csv', encoding='utf-8'):
    i, p = l.rstrip('\n').split(';', 1)
    if p.endswith('.blp') and p.startswith('interface/'): files[p[:-4]] = int(i)
sheets = {a['ID']: a for a in csv.DictReader(open(CACHE + '/db2/UiTextureAtlas.csv'))}
atlases = {m['CommittedName'].lower(): m for m in csv.DictReader(open(CACHE + '/db2/UiTextureAtlasMember.csv'))}

@lru_cache(None)
def art(i):
    p = CACHE + '/render/%s.blp' % i
    if not os.path.exists(p):
        r = urllib.request.Request('https://wago.tools/api/casc/%s?version=%s' % (i, BUILD), headers={'User-Agent': 'art-preview'})
        open(p, 'wb').write(urllib.request.urlopen(r, timeout=30).read())
    try: return Image.open(p).convert('RGBA')
    except Exception:
        d = open(p, 'rb').read()
        if d[:4] != b'BLP2' or d[8] != 3: return None  # 3 = plain BGRA, which Pillow doesn't read
        w, h, at = struct.unpack_from('<III', d, 12); return Image.frombytes('RGBA', (w, h), d[at:at + w * h * 4], 'raw', 'BGRA')
def atlas(name):
    m = atlases.get(name.lower())
    if not m: return None
    im = art(int(sheets[m['UiTextureAtlasID']]['FileDataID']))
    return im and im.crop([int(m[k]) for k in ('CommittedLeft', 'CommittedTop', 'CommittedRight', 'CommittedBottom')])
OURS = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
@lru_cache(None)
def own(name): return Image.open(os.path.join(OURS, 'Art', name + '.tga')).convert('RGBA')
def picture(t):
    t = str(t)
    if 'AddOns\\HearthSide\\Art\\' in t: return own(t.split('\\')[-1])
    if t.startswith('atlas:'): return atlas(t[6:])
    i = files.get(t.replace('\\', '/').lower()); return art(i) if i else None

def size(font):
    f = font or ''
    return 22 if 'Huge' in f else 16 if 'Large' in f else 10 if 'Small' in f else 13 if 'Black' in f else 12
@lru_cache(None)
def face(n): return ImageFont.truetype(FONT, n)
def measure(text, font): return face(size(font)).getlength(text.replace('##', 'mm'))
def color(font, tint):
    if tint: return tuple(int(255 * tint[i]) for i in (1, 2, 3))
    f = font or ''
    return (128, 128, 128) if 'Disable' in f else (40, 24, 10) if 'Black' in f else (255, 255, 255) if 'Highlight' in f or 'Number' in f else (255, 209, 0)

LAYERS = ['BACKGROUND', 'BORDER', 'ARTWORK', 'OVERLAY', 'HIGHLIGHT']
QUALITY = {0: (157, 157, 157), 2: (30, 255, 0), 3: (0, 112, 221), 4: (163, 53, 238)}
class Painter:
    def __init__(self, c, w=1600, h=900): self.c, self.img, self.h, self.found = c, Image.new('RGBA', (w, h), (58, 74, 64, 255)), h, []
    def box(self, o):
        r = self.c.lua.globals().RECT(o); return r and (r[1], self.h - r[4], r[3], self.h - r[2])
    def paste(self, im, b, clip=None, alpha=1, add=False):
        x0, y0, x1, y1 = [int(round(v)) for v in b]
        if x1 <= x0 or y1 <= y0: return
        im = im.resize((x1 - x0, y1 - y0), Image.LANCZOS).convert('RGBA')
        if add: m = im.convert('L'); im.putalpha(Image.eval(m, lambda v: min(255, int(v * 1.3))))
        if alpha < 1: im.putalpha(im.getchannel('A').point(lambda v: int(v * alpha)))
        c = clip or (0, 0, self.img.width, self.img.height)
        l, t, r, bt = max(x0, int(c[0])), max(y0, int(c[1])), min(x1, int(c[2])), min(y1, int(c[3]))
        if r > l and bt > t: self.img.alpha_composite(im.crop((l - x0, t - y0, r - x0, bt - y0)), (l, t))
    def text(self, o, clip):
        if not o.text: return
        b = self.box(o)
        if not b: return
        k = self.c.lua.globals().Scale(o); n = max(6, int(round(size(o.font) * k))); f = face(n); lh = self.c.lua.globals().LINE_HEIGHT(o.font) * k
        w = (b[2] - b[0]) / k; lines = list(self.c.lua.globals().LINES(o, w + 1)[0].values())
        layer = Image.new('RGBA', self.img.size); d = ImageDraw.Draw(layer); y = b[1]
        if o.justifyV != 'TOP': y += ((b[3] - b[1]) - lh * len(lines)) / 2
        for l in lines:
            bare = re.sub(r'\|c[0-9a-fA-F]{8}|\|r', '', l); lw = f.getlength(bare)
            if lw > (b[2] - b[0]) + 2 and o.wrap is False:
                while bare and f.getlength(bare + '...') > b[2] - b[0]: bare = bare[:-1]; l = l[:-1] if not l.endswith('|r') else l[:-3] + '|r'
                l = l[:-2] + '...|r' if l.endswith('|r') else l + '...'; lw = b[2] - b[0]; self.found.append('cut: ' + o.text)
            elif lw > (b[2] - b[0]) + 3: self.found.append('too wide: ' + o.text)
            x = {'CENTER': (b[0] + b[2] - lw) / 2, 'RIGHT': b[2] - lw}.get(o.justify, b[0]); base = col = color(o.font, o.tint)
            for part in re.split(r'(\|c[0-9a-fA-F]{8}|\|r)', l):
                if part.startswith('|c'): col = tuple(int(part[i:i + 2], 16) for i in (4, 6, 8))
                elif part == '|r': col = base
                elif part:
                    if 'Black' not in (o.font or ''): d.text((x + 1, y + 1), part, font=f, fill=(0, 0, 0, 255))
                    d.text((x, y), part, font=f, fill=col + (255,)); x += f.getlength(part)
            y += lh
        self.paste(layer, (0, 0) + self.img.size, clip)
    def texture(self, o, clip, alpha):
        b = self.box(o)
        if not b: return
        if o.color4: self.paste(Image.new('RGBA', (4, 4), tuple(int(255 * o.color4[i]) for i in (1, 2, 3, 4))), b, clip, alpha); return
        im = atlas(o.atlas) if o.atlas else picture(o.texture) if o.texture else None
        if im is None:
            if o.atlas or o.texture: self.found.append('no art: %s' % (o.atlas or o.texture))
            return
        if o.coord: l, r, t, bt = (o.coord[i] for i in (1, 2, 3, 4)); im = im.crop((int(min(l, r) * im.width), int(t * im.height), int(max(l, r) * im.width), int(bt * im.height))); im = im.transpose(Image.FLIP_LEFT_RIGHT) if l > r else im
        if o.tint: im = Image.merge('RGBA', [ch.point(lambda v, k=k: int(v * k)) for ch, k in zip(im.split(), [o.tint[1], o.tint[2], o.tint[3], 1])])
        if o.round:
            m = Image.new('L', im.size); ImageDraw.Draw(m).ellipse((0, 0) + im.size, fill=255); im = im.copy(); im.putalpha(m)
        if o.lean and abs(o.lean) > .2:  # the top corners pushed sideways
            pad = int(abs(o.lean)) + 1; w, h = int(b[2] - b[0]), int(b[3] - b[1]); im = im.resize((w, h), Image.LANCZOS); wide = Image.new('RGBA', (w + 2 * pad, h)); wide.paste(im, (pad, 0))
            im = wide.transform(wide.size, Image.AFFINE, (1, o.lean / h, -o.lean, 0, 1, 0), Image.BICUBIC); b = (b[0] - pad, b[1], b[0] - pad + im.width, b[3])
        self.paste(im, b, clip, alpha, add='CheckButtonHilight' in str(o.texture))
    def tile(self, name, b, clip=None, shade=1):
        im = picture(name); w, h = int(b[2] - b[0]), int(b[3] - b[1])
        if im is None or w < 1 or h < 1: return
        s = Image.new('RGBA', (w, h))
        for x in range(0, w, im.width):
            for y in range(0, h, im.height): s.paste(im, (x, y))
        if shade < 1: s = Image.merge('RGBA', [c.point(lambda v: int(v * shade)) for c in s.split()[:3]] + [s.split()[3]])
        self.paste(s, b, clip)
    def rect(self, b, clip, fill=None, line=None, width=1, r=0):
        s = Image.new('RGBA', (max(1, int(b[2] - b[0])), max(1, int(b[3] - b[1])))); ImageDraw.Draw(s).rounded_rectangle((0, 0, s.width - 1, s.height - 1), r, fill=fill, outline=line, width=width); self.paste(s, b, clip)
    def look(self, o, b, clip):
        k = o.look; d = ImageDraw.Draw(self.img)
        if k == 'window': self.tile('Interface/FrameGeneral/UI-Background-Rock', (b[0] + 2, b[1] + 20, b[2] - 2, b[3] - 2), clip); self.rect((b[0], b[1], b[2], b[1] + 21), clip, (52, 44, 38, 255), (120, 100, 70, 255)); self.rect(b, clip, None, (140, 120, 85, 255), 2, 4)
        elif k == 'inset': self.rect(b, clip, (0, 0, 0, 110), (95, 85, 70, 255))
        elif k == 'button': self.rect(b, clip, (60, 60, 60, 255) if o.disabled else (110, 20, 14, 255), (30, 20, 16, 255), 1, 3)
        elif k == 'tab': self.rect((b[0], b[1], b[2], b[3] - 2), clip, (78, 62, 44, 255) if o.selected else (40, 34, 28, 255), (140, 120, 85, 255), 1, 4)
        elif k in ('check', 'radio'):
            self.rect((b[0] + 4, b[1] + 4, b[2] - 4, b[3] - 4) if k == 'check' else b, clip, (20, 18, 16, 255), (130, 115, 90, 255), 1, 0 if k == 'check' else 8)
            if o.checked: m = 9 if k == 'check' else 5; self.rect((b[0] + m, b[1] + m, b[2] - m, b[3] - m), clip, (255, 209, 0, 255), None, 1, 0 if k == 'check' else 4)
        elif k in ('edit', 'dropdown'):
            self.rect(b, clip, (18, 16, 14, 255), (110, 100, 85, 255), 1, 4)
            if o.hint and not o.text or k == 'dropdown': d.text((b[0] + 10, (b[1] + b[3]) / 2 - 7), o.hint or 'All characters', font=face(11), fill=(150, 150, 150, 255))
        elif k == 'close': self.rect((b[0] + 5, b[1] + 3, b[2] - 5, b[3] - 5), clip, (110, 20, 14, 255), (200, 160, 60, 255), 1, 2)
        elif k == 'grip': d.line((b[0] + 4, b[3] - 3, b[2] - 3, b[1] + 4), fill=(150, 130, 100, 255))
        elif k == 'bar':
            inner = (b[0] + 6, b[1] + 8, b[2] - 6, b[3] - 8); self.rect(inner, clip, (12, 12, 14, 255), (110, 100, 85, 255))
            if o.fill: self.rect((inner[0] + 1, inner[1] + 1, inner[0] + 1 + (inner[2] - inner[0] - 2) * o.fill, inner[3] - 1), clip, (38, 92, 170, 255))
        elif k == 'scroll' and o.scrollChild and (o.scrollChild.h or 0) > self.c.lua.globals().Height(o) + 1: self.rect((b[2] + 6, b[1], b[2] + 13, b[1] + 60), None, (120, 105, 80, 255), None, 1, 3)
    def actors(self, scene, b, clip):
        g = self.c.lua.globals(); g.SCENE = scene
        for a in sorted((a for a in (scene.actors.values() if scene.actors else []) if a.shown), key=lambda a: a.x * a.scale):
            who = isinstance(a.model, str); tall, wide = (2.0, .45) if who else ({189705: 2.3, 199999: 3.08, 200007: 2.1, 198604: 1.13, 190885: 1.67, 198012: 1, 198067: 2, 198316: 4.9, 197996: 6.5, 199081: 6.5}.get(a.model, 1.5) * a.scale, .35)
            x, y, z = a.x * a.scale, a.y * a.scale, a.z * a.scale
            pt = lambda *p: [v / 2 for v in g.PROJECT(*p)][:2]; (x0, y0), (x1, y1) = pt(x, y - wide, 0), pt(x, y + wide, tall)
            q = (b[0] + x0, b[1] + y1, b[0] + x1, b[1] + y0)
            if a.model == 189705: self.rect(q, clip, (255, 130, 30, 220), None, 1, 12)
            elif not who: self.rect(q, clip, (105, 80, 55, 235), (60, 45, 30, 255), 1, 2)
            else:
                w, h = q[2] - q[0], q[3] - q[1]; self.rect((q[0] + w * .15, q[1] + h * .2, q[2] - w * .15, q[3]), clip, (92, 98, 128, 255), None, 1, 10); self.rect((q[0] + w * .3, q[1], q[2] - w * .3, q[1] + h * .22), clip, (222, 184, 150, 255), None, 1, 9)
    def draw(self, o, clip=None, alpha=1):
        if not o.shown: return
        alpha *= o.alpha
        if o.kind == 'Texture': self.texture(o, clip, alpha); return
        if o.kind == 'FontString': self.text(o, clip); return
        b = self.box(o)
        if b:
            if o.look: self.look(o, b, clip)
            if o.kind == 'ModelScene': self.actors(o, b, clip)
            if o.kind == 'PlayerModel': self.rect((b[0] + 50, b[1] + 30, b[2] - 50, b[3] - 10), clip, (92, 98, 128, 255), None, 1, 30)
            if o.clips: clip = b if not clip else (max(b[0], clip[0]), max(b[1], clip[1]), min(b[2], clip[2]), min(b[3], clip[3]))
        kids = list(o.kids.values()); region = ('Texture', 'FontString')
        for k in sorted((k for k in kids if k.kind in region), key=lambda k: (LAYERS.index(k.layer), k.kind == 'FontString', k.sub or 0, k.order)): self.draw(k, clip, alpha)
        if o.kind == 'ItemButton' and b and o.item and o.quality in QUALITY: self.rect(b, clip, None, QUALITY[o.quality] + (255,), 2)
        for k in sorted((k for k in kids if k.kind not in region), key=lambda k: (k.level, k.order)): self.draw(k, clip, alpha)
def shot(c, names, file):
    if ONLY and ONLY not in file: return
    p = Painter(c); boxes = []
    for n in names:
        if '.' not in n and c.get(n) is None: continue
        o = c.get(n); p.draw(o); boxes.append(p.box(o))
    p.img.crop((int(min(b[0] for b in boxes)) - 12, int(min(b[1] for b in boxes)) - 12, int(max(b[2] for b in boxes)) + 12, int(max(b[3] for b in boxes)) + 42)).convert('RGB').save(os.path.join(OUT, file + '.png'))
    print(file, *sorted(set(p.found)), sep='\n   ')

ITEMS = '''for i=1,9 do BAGS[0][6+i]={id=({2092,935,1482,765,2450,1206,2598,2840,2592})[i],n=({1,1,1,14,6,2,1,8,17})[i]} end'''
def alt(g, name, cls, race, sex, level, extra=''):
    return '''NS.db.characters[%r]={name=%r,class=%r,race=%r,sex=%d,level=%d,faction="Alliance",ruleset="Normal",gold=%d,itemLevel=%d,seen=NS.Now()-86400*%d,
    rested={percent=%d,inInn=true,seen=NS.Now()},bags={items={[2589]=7,[2770]=31,[1206]=2},seen=NS.Now()},freeSlots=20}; do local c=NS.db.characters[%r]; %s end;''' % (g, name, cls, race, sex, level, 7919 * level * (3 + len(name)), level, len(name) % 5 + 1, level, g, extra)
PROF = lambda a, r, b, s: 'c.professions={[%d]={name=%r,rank=%d,max=225,primary=true},[%d]={name=%r,rank=%d,max=150,primary=true}};' % (a[0], a[1], r, b[0], b[1], s)
BANK = 'c.bank={items={[2592]=40,[2840]=12,[765]=20},seen=NS.Now()-86400*3};'
ALTS = [alt('A1', 'Bramble Copperkettle', 'ROGUE', 'Gnome', 2, 41, PROF((186, 'Mining'), 210, (202, 'Engineering'), 145) + BANK), alt('A2', 'Thoradin Stonehelm', 'PALADIN', 'Dwarf', 2, 38, PROF((164, 'Blacksmithing'), 200, (186, 'Mining'), 150) + 'c.freeSlots=2;' + BANK),
        alt('A3', 'Lunara Moonwhisper', 'DRUID', 'NightElf', 3, 27, PROF((171, 'Alchemy'), 140, (182, 'Herbalism'), 120) + 'c.rested.percent=100;'), alt('A4', 'Anna Fairweather', 'PRIEST', 'Human', 3, 19, 'c.mailbox={letters={NS.Now()+86400*2+50}};'),
        alt('A5', 'Skye Windrider', 'HUNTER', 'Skyborne', 3, 12, 'c.mailbox={letters={NS.Now()+86400*22}};'), alt('A6', 'Pip Fizzlebang', 'WARLOCK', 'Gnome', 3, 8), alt('A7', 'Grokh Ironjaw', 'WARRIOR', 'Orc', 2, 33, 'c.faction="Horde";' + BANK)]
SCALE = '''function Scale(o) return o.GetEffectiveScale and o:GetEffectiveScale() or 1 end; function Height(o) return o:GetHeight() end; function PROJECT(x,y,z) return SCENE:Project3DPointTo2D(x,y,z) end;
function slotFor(g) for _,f in ipairs(frames) do if f.actor and f.guid==g and f:IsVisible() then return f end end end'''
def client(extra=''):
    c = Client(ITEMS + extra, measure=measure); c(SCALE); [c(a) for a in ALTS]; c('NS.Gathering.CheckUnlocks(); NS.Changed(); run(1)'); return c
W, GA = 'HearthSideWindow', 'HearthSideGathering'
c = client()
c('slash(""); run(1)'); shot(c, [W], 'alts')
for i in range(24 if 'move' in ONLY else 0): c('run(.1)'); shot(c, [W], 'move%02d' % i)
c('''NS.db.characters.A3.professions[171].recipes={[501]="x"}; NS.db.characters.A3.cooldowns={[501]={name="Transmute: Arcanite",skill=171,ready=NS.Now()-50}}; NS.db.characters.A7.lockouts={{name="Molten Core",size="40 Player",raid=true,reset=NS.Now()+86400*3,bosses=10,killed=4}}
NS.db.characters.A1.todo={"Buy arrows for the hunt"}; NS.UI.Open("today"); run(1)'''); shot(c, [W], 'today'); c('NS.UI.Open("progress","A7"); run(1)'); shot(c, [W], 'progress')
c('NS.UI.Open("inventory"); run(1)'); shot(c, [W], 'inventory')
c('NS.Rules.SetKind(5,"A3"); NS.Rules.SetKind(7,"A2"); NS.Rules.SetItem(765,"A3"); NS.Rules.SetItem(1206,"A1"); NS.Rules.SetKeep("A4",858,20); NS.Rules.SetKeep("A2",2592,40); NS.UI.Open("rules"); run(1)'); shot(c, [W], 'rules')
c('NS.UI.Open("sweep"); run(1)'); shot(c, [W], 'sweep')
c('NS.db.characters.A6.hidden=true; NS.UI.Open("settings"); run(1)'); shot(c, [W], 'settings'); c('NS.db.characters.A6.hidden=nil')
c('NS.db.characters.A1.gear={}; for i=1,18 do if i~=7 and i~=2 then NS.db.characters.A1.gear[i]=({"item:935","item:1482","item:2092"})[i%3+1] end end; NS.db.characters.A1.todo={"Buy arrows for the hunt","Pick up the Mithril quest"}; NS.UI.OpenCharacter("A1"); run(1)'); shot(c, [W], 'gear')
c('NS.UI.Open("bags","A1"); run(1)'); shot(c, [W], 'bags')
c('''local r={}; for id in pairs(RECIPES) do if id>600 then r[id]=true; NS.Crafts.Learn(id,197) end end; NS.me.professions[197].scanned=1; NS.me.professions[197].recipes={}
for id in pairs(r) do NS.me.professions[197].recipes[id]=RECIPES[id].name end; NS.Crafts.Add(NS.guid,2389,30); NS.Crafts.Add(NS.guid,7418,3); NS.Crafts.Add(NS.guid,3915,4); NS.db.characters.A1.bags.items[2320]=30; NS.db.settings.farmList=true; NS.UI.Open("crafts",NS.guid); run(1)'''); shot(c, [W], 'crafts')
c('NS.UI.Open("tocraft"); run(1)'); shot(c, [W, 'HearthSideFarmList'], 'tocraft'); c('NS.UI.Open("makers"); run(1)'); shot(c, [W], 'makers')
c('for i=1,40 do NS.db.gold[math.floor(NS.Now()/86400)-i]=30000000-i*400000+(i%5)*900000 end; NS.UI.Open("gold"); run(1)'); shot(c, [W], 'gold'); c('NS.db.settings.farmList=false; NS.Changed(); run(1)')
c('NS.db.settings.style="models"; NS.Changed(); NS.UI.Open("alts"); run(1)'); shot(c, [W], 'models'); c('NS.db.settings.style="figures"; NS.Changed()')
c('NS.UI.win:Hide(); slash("camp"); run(5)'); shot(c, [GA], 'gathering')
c('openMailbox(); run(3); NS.Mail.SetTarget("A2"); for i,s in ipairs(NS.Mail.Stacks()) do if i<4 then NS.Mail.Select(s,i==1 and 3 or nil) end end; NS.Crafts.Add("A2",3915,1); NS.Changed(); run(1)'); shot(c, ['MailFrame', GA], 'mailbox')
c('closeMailbox(); NS.db.settings.spot="inn"; slash("camp"); slash("camp"); NS.Changed(); run(5)'); shot(c, [GA], 'inn')
c('NS.db.settings.spot="campfire"; NS.Changed(); run(5)'); shot(c, [GA], 'campfire')
c('NS.db.settings.style="list"; openMailbox()'); shot(c, ['MailFrame', GA], 'list')
c('closeMailbox(); NS.db.settings.style="figures"'); c('NS.me.todo={"Train at level 42","Sell the ore"}; NS.UI.ShowNotices()'); shot(c, ['HearthSideNotes'], 'notes')
if ONLY in ('', 'spots'):
    for s in ('harbor', 'festival'):
        c('NS.Gathering.Close(); NS.db.unlocked.%s=true; NS.db.settings.spot="%s"; NS.UI.Open("alts"); NS.Changed(); run(3)' % (s, s)); shot(c, [W], 'spots-' + s)
if ONLY in ('', 'painted'):  # everyone who has a painted sheet, moving about
    WHO = (('MAGE', 'Orc', 2), ('WARRIOR', 'Tauren', 3), ('DRUID', 'NightElf', 3), ('HUNTER', 'Troll', 3), ('SHAMAN', 'Tauren', 2), ('ROGUE', 'Scourge', 2), ('WARLOCK', 'Orc', 3), ('PRIEST', 'Scourge', 3), ('PALADIN', 'Troll', 2))
    ALTS = [alt('G%d' % i, '%s %s' % (r, k.title()), k, r, x, 50 - i, 'c.rested.percent=%d;' % (100 if k == 'DRUID' else 5) + ('c.mailbox={letters={NS.Now()+86400*2}};' if i % 2 else '')) for i, (k, r, x) in enumerate(WHO)]
    c = client(); c('slash(""); run(.5)')
    c('NS.UI.Open("gear","G1"); run(1)'); shot(c, [W], 'painted-gear'); c('NS.UI.Open("alts"); run(.5)')
    for i in range(4): shot(c, [W], 'painted%d' % i); c('run(1.3)' if i != 2 else 'NS.Gathering.host.next:Click(); run(1)')
