"""Draws the window to a PNG from the real frames, as a layout check (fonts, icons and frame art are stand-ins):
python3 tests/preview.py <Goldwright folder> <out.png> [history|hours] [CopperlineFrame|CopperlineWidget|CopperlineStrip] [fresh] [scanner]      Needs: pip install lupa pillow"""
import sys, re
from PIL import Image, ImageDraw, ImageFont
from run_tests import client
Z = 2
L = client(sys.argv[1])
if "fresh" in sys.argv:  # as if the pack were from today
    sys.argv.remove("fresh"); L.execute("Mock.now = GoldwrightData.EU_PvP.snapshotAt + 3600; GoldwrightScans = nil; PEEK = true")
page = "scanner" if "scanner" in sys.argv else "list"
if page == "scanner": sys.argv.remove("scanner")
L.execute("""
for _, id in ipairs({12360, 13468, 13465, 14342, 13463, 12363, 14047, 7068}) do CL.Data.Watch(id) end
if PEEK then CL.Data.Watch(CL.Data.Scan().low[1].id); CL.Data.Watch(CL.Data.Scan().high[1].id); CL.Data.Move(CL.Data.Scan().low[1].id, 1); CL.Data.Move(CL.Data.Scan().high[1].id, 3) end
CL.db.range = 0; CL.db.view = '%s'
CL.Widget:SetStyle('%s')
CL.Window:Toggle(); CL.Window:Select(13463); CL.Window:SetPage('%s')
function Walk(w, cb) if not w.shown then return end
  if w.kind ~= 'Line' then cb(w, Mock.Rect(w)) else
    local l, b = Mock.Rect(w.from[2]); cb(w, l + w.from[3], b + w.from[4], l + w.to[3], b + w.to[4]) end
  for _, k in ipairs(w.kids) do Walk(k, cb) end end
""" % (sys.argv[3] if len(sys.argv) > 3 else "history", "strip" if sys.argv[-1] == "CopperlineStrip" else "charts", page))
g = L.globals(); fr = g[sys.argv[4] if len(sys.argv) > 4 else 'CopperlineFrame']
X, Y, WW, HH = g.Mock.Rect(fr)
im = Image.new("RGBA", (int(WW*Z), int(HH*Z)), (28, 24, 20, 255))
size = lambda f: 15 if "Large" in f else 10 if "Small" in f else 12
font = lambda s: ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed.ttf", int(s*Z))
def box(l, b, w, h): return [(l-X)*Z, (HH-(b+h-Y))*Z, (l+w-X)*Z, (HH-(b-Y))*Z]
def rect(r, col, outline=None):
    o = Image.new("RGBA", im.size, (0,0,0,0)); ImageDraw.Draw(o).rectangle(r, fill=col, outline=outline, width=Z); im.alpha_composite(o)
C = lambda t, a=1: tuple(int(t[i]*255) for i in (1,2,3)) + (int((t[4] if t[4] is not None else 1)*a*255),)
def runs(t, base):
    out, col = [], base
    for part in re.split(r"(\|c[0-9a-f]{8}|\|r)", t):
        if part.startswith("|c"): col = tuple(int(part[i:i+2], 16) for i in (4,6,8)) + (255,)
        elif part == "|r": col = base
        elif part: out.append((part, col))
    return out
# text gets its size from the font, so set it before anything is anchored to it
def measure(w):
    if w.kind == "FontString":
        f = font(size(w.font or "")); w.h = size(w.font or "") + 2
        if not w.fixedW: w.w = f.getlength("".join(p for p, _ in runs(w.text or "", 0))) / Z
    for k in w.kids.values(): measure(k)
measure(fr)
def draw(w, a, b, c, d):
    dr = ImageDraw.Draw(im)
    if w.kind == "Line":
        col = tuple(int(w.color[i]*255*(w.color[4] if i < 4 else 1) + (0 if i == 4 else (1-w.color[4])*20)) for i in (1,2,3)) + (255,)
        dr.line([(a-X)*Z, (HH-(b-Y))*Z, (c-X)*Z, (HH-(d-Y))*Z], fill=col, width=max(1, round(w.thick*Z))); return
    r = box(a, b, c, d)
    if w.kind == "Texture":
        if w.layer == "HIGHLIGHT": return
        if w.color: rect(r, C(w.color, w.alpha))
        elif w.texture and c > 5: rect(r, (90, 78, 60, 255), (150, 120, 70, 255))
    elif w.kind == "FontString":
        base = C(w.color) if w.color else (128,128,128,255) if "Disable" in (w.font or "") else (255,209,0,255) if "Normal" in (w.font or "") else (255,255,255,255)
        f = font(size(w.font or "")); rs = runs(w.text or "", base); tw = sum(f.getlength(p) for p, _ in rs)
        x = r[0] if w.justify in (None, "LEFT") else r[2]-tw if w.justify == "RIGHT" else (r[0]+r[2]-tw)/2
        for p, col in rs: dr.text((x, r[1]), p, font=f, fill=col); x += f.getlength(p)
        if w.fixedW and tw > c*Z + 1: print("text wider than its space:", w.text)
        elif r[0] < 0 or r[2] > im.size[0]: print("text outside the window:", w.text)
    elif w.bg: rect(r, C(w.bg), C(w.edge) if w.edge else None)
L.globals().Walk(fr, draw)
im.convert("RGB").save(sys.argv[2])
