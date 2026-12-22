-- Runs against a real data pack and saved scan when run_tests.py finds them, so the checks compare with
-- values unpacked independently in Python (PY).
local D, W, C = CL.Data, CL.Window, CL.Chart
local LOTUS, DREAM, ARC = 13468, 13463, 12360
local function eq(a, b, m) if a ~= b then error((m or "") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end
local T = {}
function T.house() eq(D.House().key, "EU_PvP:A") end
function T.unpack_keeps_empty_fields()
    local v, n = D.Unpack("a,,1b,"); eq(v[1], 10); eq(v[2], nil); eq(v[3], 47); eq(n, 4)
end
function T.money()
    local function plain(c) return (CL.Money(c):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    eq(plain(242200), "24g 22s"); eq(plain(4240), "42s 40c"); eq(plain(500), "5s"); eq(plain(7), "7c"); eq(plain(10000), "1g"); eq(plain(12345678), "1,234g")
end
function T.latest_is_newest_source()
    eq(D.Latest(LOTUS).price, PY.lotus_search); eq(D.Latest(ARC).price, PY.arc_scan)
end
function T.record_and_series()
    eq(D.Watch(LOTUS), true); eq(select(2, D.Watch(LOTUS)), "already")
    local s = D.Series(LOTUS)
    eq(#s, PY.lotus_days + 1, "pack days + today"); eq(s[1][2], PY.lotus_first); eq(s[#s][2], PY.lotus_search)
    eq(CL.Date(s[1][1]), "9 Nov"); eq(CL.Date(s[#s][1]), "22 Dec")
    for i = 2, #s do assert(s[i][1] > s[i - 1][1]) end
    assert(#D.Series(LOTUS, 30) < #s)
end
function T.history_survives_a_new_pack()
    D.Watch(DREAM)
    local before = #D.Series(DREAM)
    local pack = GoldwrightData.EU_PvP
    local from, hist = pack.histFrom, pack.hist
    pack.histFrom, pack.hist = from + 25 * 86400, { [DREAM] = { A = ("5k,"):rep(29) .. "5k" } }
    D.Record(DREAM)
    pack.histFrom, pack.hist = from, hist
    local s = D.Series(DREAM)
    assert(#s > before); eq(CL.Date(s[1][1]), "9 Nov")
end
function T.unknown_item() eq(select(2, D.Watch(999999999)), "unknown") end
function T.find()
    eq(D.Find("dreamf")[1].id, DREAM); eq(#D.Find("a"), 0); assert(#D.Find("potion", 8) == 8)
end
function T.window_flow()
    SlashCmdList.COPPERLINE("")
    assert(W.frame:IsShown()); assert(W.empty:IsShown())
    W.search:SetText("arcanite bar"); assert(W.drop:IsShown())
    W.search:Run("OnEnterPressed")
    eq(CL.db.watch[1].id, ARC); eq(W.selected, ARC); assert(not W.drop:IsShown()); assert(not W.empty:IsShown())
    Mock.cursor = DREAM; W.frame:Run("OnReceiveDrag"); eq(W.selected, DREAM)
    W.search:SetFocus(); ChatFrameUtil.InsertLink("|cffffffff|Hitem:13468:0|h[Black Lotus]|h|r"); eq(W.selected, LOTUS)
    W.rows[1]:Run("OnClick"); eq(W.selected, ARC)
    for _, b in ipairs(W.detail.ranges) do b:Run("OnClick") end
    eq(CL.db.range, 0); eq(#W.detail.chart.points, #D.Series(ARC))
    W.detail.chart:HoverAt(0); eq(GameTooltip.lines[1], "9 Nov")
    W.rows[1].x:Run("OnClick"); eq(#CL.db.watch, 2); eq(CL.db.prices["EU_PvP:A"][ARC], nil); eq(W.selected, DREAM)
end
function T.scrolling()
    W:Create(); local n = 0
    for _, h in ipairs(D.Find("potion", 14)) do W:Add(h.id); n = n + 1 end
    eq(n, 14); eq(W.offset, 6); W.frame:Show()
    for _ = 1, 20 do W.rows[1].parent:Run("OnMouseWheel", 1) end; eq(W.offset, 0)
    for _ = 1, 20 do W.rows[1].parent:Run("OnMouseWheel", -1) end; eq(W.offset, 6)
end
function T.without_goldwright()
    GoldwrightData, GoldwrightScans, GoldwrightNames, Mock.OnLoad = nil, nil, nil, nil
    CL.db.watch = { { id = ARC, name = "Arcanite Bar" } }
    W:Toggle(); D.RecordAll(); W:Refresh(); eq(#D.Find("arcanite"), 0)
    CL.db.watch = {}; W:Refresh(); assert(W.empty:GetText():find("EU PvP"))
end
function T.login_logout_record() CL.db.watch = { { id = ARC, name = "x" } }; Mock.Flush(); assert(#D.Series(ARC) > 20); Mock.Fire("PLAYER_LOGOUT") end
function T.sold_uses_confirmed_sales() eq(D.SoldPerDay(DREAM), PY.dream_sold); eq(D.Normal(DREAM), PY.dream_7) end
function T.hours_are_local()
    local h = D.Hours(DREAM)
    eq(D.UtcOffset(), 1); eq(h.price[7], PY.price_7); eq(h.units[0], PY.units_0); eq(h.quiet, PY.quiet)
    assert(D.IsQuiet(h, (h.quiet + 3) % 24)); assert(not D.IsQuiet(h, (h.quiet + 4) % 24))
end
function T.offset_at_new_year() Mock.now = 1798759800; eq(D.UtcOffset(), 1) end -- 31 Dec 23:30 UTC
function T.hours_view()
    W:Toggle(); W:Add(DREAM)
    local d = W.detail
    d.views[1]:Run("OnClick"); eq(CL.db.view, "hours")
    assert(d.hours.frame:IsShown() and not d.chart.frame:IsShown() and not d.ranges[1]:IsShown())
    eq(#d.hours.points, 24); d.hours:HoverAt(0); eq(GameTooltip.lines[1], "00:00 - 01:00")
    eq(d.stats[5].cap:GetText(), "Horde"); eq(d.stats[6].cap:GetText(), "Blackwater")
    d.views[2]:Run("OnClick"); assert(d.chart.frame:IsShown() and d.ranges[1]:IsShown()); eq(d.stats[1].cap:GetText(), "Low")
end
function T.hours_missing()
    W:Toggle(); CL.db.view = "hours"; W:Add(DREAM)
    GoldwrightData.EU_PvP.hours = {}
    W:Refresh(); assert(W.detail.hours.msg:GetText():find("No hourly data")); eq(W.detail.stats[1]:GetText(), "-")
end
local function fill(n) for _, h in ipairs(D.Find("potion", n)) do D.Watch(h.id) end end
local function ids() local o = {}; for i, w in ipairs(CL.db.watch) do o[i] = w.id end return o end
function T.move()
    fill(4); local a = ids()
    assert(D.Move(a[4], 1)); eq(table.concat(ids(), ","), table.concat({ a[4], a[1], a[2], a[3] }, ","))
    assert(not D.Move(a[4], 0)); assert(D.Move(a[4], 99)); eq(table.concat(ids(), ","), table.concat(a, ","))
end
local function drag(id, row, y) -- press a row's grip and move the mouse over another row
    for _, r in ipairs(W.rows) do if r:IsShown() and r.id == id then r.grip:Run("OnMouseDown", "LeftButton") end end
    Mock.down = true
    Mock.y = W.list:GetTop() - (y or W.rows[row].top + 10)
    W.list:Run("OnUpdate")
end
function T.drag_in_list()
    fill(7); W:Toggle(); local a = ids()
    assert(W.heads[1]:IsShown() and W.heads[2]:IsShown())
    drag(a[7], 2); eq(ids()[2], a[7]); eq(W.dragging, a[7]); W.list:Run("OnUpdate"); eq(ids()[2], a[7])
    Mock.down = false; W.list:Run("OnUpdate"); eq(W.dragging, nil); eq(W.list.scripts.OnUpdate, nil)
    eq(CL.Widget.frames.charts.items[2].item.id, a[7])
    W.rows[5].grip:Run("OnClick"); eq(ids()[1], a[4])
    CL.Widget:SetStyle("off"); assert(not W.heads[1]:IsShown() and not W.heads[2]:IsShown())
end
function T.drag_scrolls()
    fill(14); W:Toggle(); local a = ids()
    drag(a[1], 1, 5000); for _ = 1, 20 do W.list:Run("OnUpdate") end
    eq(ids()[14], a[1]); eq(W.offset, 6)
    Mock.y = W.list:GetTop() + 50; for _ = 1, 20 do W.list:Run("OnUpdate") end
    eq(table.concat(ids(), ","), table.concat(a, ",")); eq(W.offset, 0)
end
function T.widget_styles()
    local G = CL.Widget
    Mock.Flush(); eq(next(G.frames), nil, "nothing to show yet")
    fill(6); G:Refresh()
    local c = G.frames.charts
    assert(c:IsShown()); assert(c.items[5]:IsShown())
    SlashCmdList.COPPERLINE("widget strip"); local s = G.frames.strip
    assert(s:IsShown() and not c:IsShown())
    local w = 2; for _, b in ipairs(s.items) do w = w + b:GetWidth() end; eq(s:GetWidth(), w)
    s.items[2]:Run("OnEnter"); eq(GameTooltip.lines[1], D.Name(CL.db.watch[2].id))
    s.items[2]:Run("OnClick"); assert(W.frame:IsShown()); eq(W.selected, CL.db.watch[2].id)
    for _, b in ipairs(W.styles) do if b.style == "off" then b:Run("OnClick") end end
    assert(not s:IsShown() and not c:IsShown()); eq(CL.db.widget.style, "off")
    CL.db.watch = {}; G:SetStyle("charts"); assert(not c:IsShown())
end
function T.widget_moves_with_shift_only()
    fill(2); CL.Widget:Refresh(); local f = CL.Widget.frames.charts; local b = f.items[1]
    b:Run("OnDragStart"); b:Run("OnDragStop"); eq(CL.db.widget.pos.charts, nil)
    Mock.shift = true; b:Run("OnDragStart"); b:Run("OnDragStop")
    eq(CL.db.widget.pos.charts[1], 30); eq(f:GetPoint(1), "TOPLEFT"); eq(CL.db.widget.pos.strip, nil)
    b:Run("OnClick"); eq(W.frame, nil, "no click while Shift is down")
end
function T.widget_sees_new_prices()
    D.Watch(LOTUS); Mock.Flush()
    local b = CL.Widget.frames.charts.items[1]; local old = b.price:GetText()
    Mock.tick(); eq(b.price:GetText(), old)
    GoldwrightScans.searches["EU_PvP:A"][LOTUS] = "tqfz00,2kla,2kla,a"
    Mock.tick(); eq(b.price:GetText(), CL.Money(tonumber("2kla", 36)))
end
-- The pack is from 5 Dec: without the later scan and with the clock on that day, it is a fresh pack.
local function fresh() Mock.now = GoldwrightData.EU_PvP.snapshotAt + 3600; GoldwrightScans = nil end
function T.signal()
    eq(D.Signal(DREAM), nil, "17 days without prices: no signal")
    fresh()
    for _, x in ipairs({ { DREAM, PY.sig_dream }, { LOTUS, PY.sig_lotus } }) do
        local s = D.Signal(x[1]); assert(math.abs(s.dev - x[2]) < 1e-9, s.dev .. " " .. x[2])
        D.Watch(x[1]); assert(math.abs(D.Signal(x[1]).dev - x[2]) < 1e-9)
    end
    local s = D.Signal(DREAM); assert(math.abs(s.stock - s.units / s.sold) < 1e-9)
end
function T.signal_levels()
    fresh(); local p = GoldwrightData.EU_PvP
    local h = ("2s,"):rep(29) .. "2s" -- 100 copper every day
    for price, level in pairs({ ["3m"] = "normal", ["3n"] = "high", ["2e"] = "normal", ["2d"] = "low" }) do
        p.hist[DREAM] = { A = h }; p.items[DREAM] = { A = price .. "," .. price .. ",a,,,,,a,a" }
        eq(D.Signal(DREAM).level, level, price)
    end
end
function T.scan()
    fresh(); local s = D.Scan()
    eq(s.checked, PY.scan_checked); eq(#s.high, PY.scan_high); eq(#s.low, PY.scan_low)
    for i = 2, #s.high do assert(s.high[i].gold <= s.high[i - 1].gold) end
    for i = 2, #s.low do assert(s.low[i].gold <= s.low[i - 1].gold) end
    eq(D.Scan(), s, "kept"); GoldwrightScans = { lastDataAt = 5 }; assert(D.Scan() ~= s)
end
function T.scanner_page()
    fresh(); D.Watch(ARC); SlashCmdList.COPPERLINE("scan")
    local S = CL.Scanner
    assert(S.page:IsShown() and not W.list:IsShown() and not W.detail:IsShown())
    local r = S.high.rows[1]; local id = r.id
    r:Run("OnEnter"); r:Run("OnClick")
    assert(W.list:IsShown() and not S.page:IsShown()); eq(W.selected, id); eq(W.detail.name:GetText(), D.Name(id))
    assert(#W.detail.chart.points > 5); assert(W.addPeek:IsShown()); eq(#CL.db.watch, 1); eq(CL.db.prices["EU_PvP:A"][id], nil)
    W.addPeek:Run("OnClick"); eq(#CL.db.watch, 2); assert(not W.addPeek:IsShown()); eq(W.selected, id)
    W:SetPage("scanner"); assert(not S.high.rows[1].add:IsShown() and S.low.rows[1].add:IsShown())
    S.low.rows[1].add:Run("OnClick"); eq(#CL.db.watch, 3); assert(S.page:IsShown())
    for _ = 1, 99 do S.high:Run("OnMouseWheel", -1) end; eq(S.high.offset, math.max(0, #S.high.hits - S.ROWS))
    CL.Widget.frames.charts.items[1]:Run("OnClick"); assert(W.list:IsShown())
end
function T.scanner_with_old_pack()
    W:Toggle(); W:SetPage("scanner"); assert(CL.Scanner.low.msg:GetText():find("17 days old")); eq(#CL.Scanner.high.hits, 0)
end
function T.scanner_without_goldwright()
    GoldwrightData, GoldwrightScans = nil, nil; W:Toggle(); W:SetPage("scanner"); eq(CL.Scanner.low.msg:GetText(), "No Goldwright data.")
end
function T.scanner_sorting()
    fresh(); SlashCmdList.COPPERLINE("scan"); local f = CL.Scanner.low
    for key, first in pairs({ dev = function(a, b) return a.dev <= b.dev end, sold = function(a, b) return a.sold >= b.sold end,
        stock = function(a, b) return a.stock <= b.stock end, price = function(a, b) return a.price >= b.price end }) do
        f.heads[key]:Run("OnClick")
        for i = 2, #f.hits do assert(first(f.hits[i - 1], f.hits[i]), key .. i) end
        eq(f.rows[1].id, f.hits[1].id)
    end
end
return T
