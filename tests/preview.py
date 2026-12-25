"""Draws the window to a PNG from the real frames, as a layout check (fonts, icons and frame art are stand-ins):
python3 tests/preview.py <Goldwright folder> <out.png> [history|hours] [CopperlineFrame|CopperlineWidget|CopperlineStrip|CopperlineTrackerBox|CopperlinePlanBox] [fresh] [scanner|tracker|almanac|almanacitem|home|settings|sales|plan] [old]      Needs: pip install lupa pillow"""
import sys, re
from PIL import Image, ImageDraw, ImageFont
from run_tests import client
Z = 2
L = client(sys.argv[1])
if "fresh" in sys.argv:  # as if the pack were from today
    sys.argv.remove("fresh"); L.execute("Mock.now = GoldwrightData.EU_PvP.snapshotAt + 3600; GoldwrightScans = nil; PEEK = true")
page = "list"
for p in ("scanner", "tracker", "almanac", "almanacitem", "home", "settings", "sales", "plan"):
    if p in sys.argv: page = p; sys.argv.remove(p)
if page.startswith("almanac") or page in ("home", "settings"): L.execute("""
local function run(ago, secs, zone, list, coins) local r = { at = Mock.now - ago * 86400, secs = secs, zone = zone, coins = coins, made = coins, items = {} }
    for _, w in ipairs(list) do table.insert(r.items, { id = w[1], n = w[2], worth = w[2] * w[3], from = "ah" }); r.made = r.made + w[2] * w[3] end
    table.insert(CL.db.tracker.runs, r) end
run(1, 2710, "Winterspring", { { 13468, 3, 68000 }, { 13463, 38, 4100 }, { 13465, 60, 480 }, { 13467, 52, 1500 } }, 0)
run(1, 3300, "Winterspring", { { 13463, 51, 4100 }, { 13465, 71, 480 }, { 13467, 31, 1500 }, { 12363, 1, 67000 } }, 900)
run(2, 1802, "Felwood", { { 13463, 52, 5900 }, { 8846, 21, 4300 }, { 8845, 9, 1200 } }, 0)
run(2, 2400, "Felwood", { { 13463, 60, 5900 }, { 8846, 33, 4300 } }, 0)
run(3, 2900, "Felwood", { { 14047, 90, 475 }, { 12803, 2, 64000 } }, 42000)
run(3, 2100, "Western Plaguelands", { { 14047, 150, 475 } }, 31000)
run(3, 900, "Azshara", { { 13463, 20, 5900 }, { 13465, 30, 480 } }, 0)
Mock.Flush()"""); L.execute("CL.Almanac.by = 'zones'"); ITEM = page == "almanacitem"; page = page if page in ("home", "settings") else "almanac"
else: ITEM = False
if "early" in sys.argv: sys.argv.remove("early"); L.execute("EARLY = true")
if "old" in sys.argv: sys.argv.remove("old"); L.execute("OLD = true")
if page == "tracker": L.execute("""
local K = CL.Tracker
local function saved(ago, secs, zone, list) local r = { at = Mock.now - ago, secs = secs, zone = zone, coins = 8450, made = 8450, items = list }
    for _, w in ipairs(list) do w.worth = w.n * w[1]; w.from = "ah"; r.made = r.made + w.worth end return r end
CL.db.tracker.runs = { saved(9e4, 2710, "Winterspring", { { 68000, id = 13468, n = 4 }, { 4100, id = 13463, n = 38 }, { 480, id = 13465, n = 60 } }), saved(1e5, 1802, "Felwood", { { 5900, id = 13463, n = 52 }, { 4300, id = 8846, n = 11 } }) }
Mock.money = 0; Mock.bag = { { 13463, 18 } }; Mock.Flush(); K:Toggle()
Mock.bag = { { 13463, 41 }, { 13465, 14 }, { 13468, 2 }, { 8839, 6 }, { 8846, 4 }, { 14047, 23 }, { 8170, 9 }, { 12803, 1 } }; Mock.Fire("BAG_UPDATE_DELAYED"); Mock.money = 12345; Mock.Fire("PLAYER_MONEY"); Mock.now = Mock.now + 1934
if EARLY then K:Stop(); Mock.bag = {}; Mock.Flush(); Mock.Fire("BAG_UPDATE_DELAYED"); K:Toggle(); Mock.now = Mock.now + 18; K:Refresh() end
if OLD then SlashCmdList.COPPERLINE("tracker"); K:View(CL.db.tracker.runs[1]); K:SetPrices("today") end
CopperlineTrackerBox = K.box""")
L.execute("""
for _, id in ipairs({12360, 13468, 13465, 14342, 13463, 12363, 14047, 7068}) do CL.Data.Watch(id) end
if PEEK then CL.Data.Watch(CL.Data.Scan().low[1].id); CL.Data.Watch(CL.Data.Scan().high[1].id); CL.Data.Move(CL.Data.Scan().low[1].id, 1); CL.Data.Move(CL.Data.Scan().high[1].id, 3) end
CL.db.range = 0; CL.db.view = '%s'
CL.Widget:SetStyle('%s')
CL.Window:Create(); CL.Window.frame:Show(); CL.Window:Select(13463); CL.Window:SetPage('%s')
function Walk(w, cb) if not w.shown then return end
  if w.kind ~= 'Line' then cb(w, Mock.Rect(w)) else
    local l, b = Mock.Rect(w.from[2]); cb(w, l + w.from[3], b + w.from[4], l + w.to[3], b + w.to[4]) end
  local order, kids = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }, {}
  for i, k in ipairs(w.kids) do kids[i] = { k, order[k.layer] or 10 + (k.level or 0), i } end
  table.sort(kids, function(a, b) if a[2] ~= b[2] then return a[2] < b[2] end return a[3] < b[3] end)
  for _, k in ipairs(kids) do Walk(k[1], cb) end end
""" % (sys.argv[3] if len(sys.argv) > 3 else "history", "strip" if sys.argv[-1] == "CopperlineStrip" else "charts", page))
if page == "plan": L.execute("""local items = {}; for id, e in pairs(GoldwrightData.EU_PvP.items) do if type(id) == "number" and e.A then items[id] = e.A end end
GoldwrightScans = { houses = { ["EU_PvP:A"] = { at = Mock.now - 600, items = items } } }
Mock.vendor = { [15416] = 900, [4306] = 150, [33333333] = 900 } -- vendor prices are made up
local get = C_Item.GetItemInfo; C_Item.GetItemInfo = function(id) if Mock.vendor[id] then return GoldwrightNames and GoldwrightNames.enUS[id] or "Broken Tusk", select(2, get(id)) end end
for name, pays in pairs({ ["Native Vest"] = 7150, ["Speedsteel Rapier"] = 71200, ["Hyperion Pauldrons"] = 36900, ["Swampwalker Boots"] = 112000 }) do Mock.vendor[CL.Data.IdOf(name)] = pays end
CL.db.cooldowns = { Lucy = { transmute = { known = { [17187] = true }, ready = Mock.now - 60 } }, Ito = { transmute = { known = { [17187] = true }, ready = Mock.now + 51000 }, mooncloth = { known = { [18560] = true }, ready = Mock.now + 200000 } } }
Mock.bag = { { 12803, 4 }, { 2452, 38 }, { 13463, 60 }, { 12363, 1 }, { 14047, 33 }, { 13468, 2 }, { 15416, 6 }, { 8846, 21 }, { 13465, 44 }, { 33333333, 3 } }
CL.db.plan.skip = { [6948] = true }; table.insert(Mock.bag, { 6948, 1 })
local hat = CL.Data.IdOf("Wanderer's Hat"); Mock.vendor[hat], Mock.quality = 6000, { [hat] = 2 }; table.insert(Mock.bag, { hat, 1 }); table.remove(Mock.bag, 5); CL.db.plan.enchanter = "Ito"
Goldwright = { DisenchantOutcome = function(id) return id == hat and { { item = 16204, chance = 0.75, min = 2, max = 5 }, { item = 16203, chance = 0.2, min = 2, max = 3 }, { item = 14344, chance = 0.05, min = 1, max = 1 } } or nil end }
Mock.Flush(); Mock.Fire("BAG_UPDATE_DELAYED"); Mock.Fire("AUCTION_HOUSE_SHOW"); for i = 1, 1500 do Mock.Flush() end; CL.Window:Refresh()""")
if page == "sales":  # made up, unless LEDGER= names a file with lines from your own log
    import os, json
    log = json.load(open(os.environ["LEDGER"])) if "LEDGER" in os.environ else ["b^1797500000^4^300000^0^A^^Arcane Crystal^EU_PvP:A", "s^1797600000^30^120000^6000^A^^Dreamfoil^EU_PvP:A", "s^1797700000^1^240000^12000^A^^Arcanite Bar^EU_PvP:A"]
    L.globals().LOG = L.table(*log); L.execute("GoldwrightDB = GoldwrightDB or {}; GoldwrightDB.ledger = { packed = LOG }; CL.Window:Refresh()")
if page == "settings": L.execute("CL.Data.Unwatch(14342); CL.Data.Unwatch(7068); CL.Window:Refresh()")
if page == "home": L.execute("""Mock.bag = { { 12803, 4 }, { 2452, 38 }, { 13463, 20 } }; Mock.Fire('BAG_UPDATE_DELAYED'); CL.Window:Refresh()""")
if ITEM: L.execute("CL.Almanac.item = 13463; CL.Almanac:Show('items')")
g = L.globals(); fr = g[sys.argv[4] if len(sys.argv) > 4 else 'CopperlineFrame']
X, Y, WW, HH = g.Mock.Rect(fr)
im = Image.new("RGBA", (int(WW*Z), int(HH*Z)), (28, 24, 20, 255))
size = lambda w, f=None: w.fontSize or fsize(w.font or "")
fsize = lambda f: 15 if "Large" in f else 10 if "Small" in f else 12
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
        f = font(size(w)); w.h = size(w) + 2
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
        if w.grad:  # bottom color, top color
            lo, hi = w.grad[1], w.grad[2]; o = Image.new("RGBA", (1, max(1, int(r[3]-r[1]))))
            for y in range(o.size[1]):
                k = 1 - y / o.size[1]; o.putpixel((0, y), tuple(int((lo[i]+(hi[i]-lo[i])*k)*255) for i in (1,2,3,4)))
            full = Image.new("RGBA", im.size, (0,0,0,0)); full.paste(o.resize((int(r[2]-r[0]), o.size[1])), (int(r[0]), int(r[1]))); im.alpha_composite(full)
        elif w.vo and w.color:  # corners moved: upper left, upper right
            u = [(w.vo[i][1], w.vo[i][2]) if w.vo[i] else (0, 0) for i in (1, 3)]; o = Image.new("RGBA", im.size, (0,0,0,0))
            ImageDraw.Draw(o).polygon([(r[0], r[3]), (r[0]+u[0][0]*Z, r[1]-u[0][1]*Z), (r[2]-1+u[1][0]*Z, r[1]-u[1][1]*Z), (r[2]-1, r[3])], fill=C(w.color, w.alpha)); im.alpha_composite(o)
        elif w.color: rect(r, C(w.color, w.alpha))
        elif w.texture and c > 5: rect(r, (90, 78, 60, 255), (150, 120, 70, 255))
    elif w.kind == "FontString":
        base = C(w.color) if w.color else (128,128,128,255) if "Disable" in (w.font or "") else (255,209,0,255) if "Normal" in (w.font or "") else (255,255,255,255)
        f = font(size(w)); rs = runs(w.text or "", base); tw = sum(f.getlength(p) for p, _ in rs)
        x = r[0] if w.justify in (None, "LEFT") else r[2]-tw if w.justify == "RIGHT" else (r[0]+r[2]-tw)/2
        if w.wrap and w.fixedW and tw > c*Z:  # word wrap, as the game does it
            line, y = "", r[1]
            for word in (w.text or "").split():
                if line and f.getlength(line + " " + word) > c*Z: dr.text((r[0], y), line, font=f, fill=base); y += f.size * 1.15; line = word
                else: line = (line + " " + word).strip()
            dr.text((r[0], y), line, font=f, fill=base); return
        for p, col in rs: dr.text((x, r[1]), p, font=f, fill=col); x += f.getlength(p)
        if w.fixedW and tw > c*Z + 1: print("text wider than its space:", w.text)
        elif r[0] < 0 or r[2] > im.size[0]: print("text outside the window:", w.text)
    elif w.kind == "CheckButton":
        rect([r[0]+8, r[1]+8, r[2]-8, r[3]-8], (20, 16, 12, 255), (150, 120, 70, 255))
        if w.checked: dr.line([(r[0]+12, r[1]+22), (r[0]+19, r[1]+30), (r[0]+33, r[1]+12)], fill=(255, 209, 0, 255), width=5)
    elif w.bg: rect(r, C(w.bg), C(w.edge) if w.edge else None)
L.globals().Walk(fr, draw)
im.convert("RGB").save(sys.argv[2])
