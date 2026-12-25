-- Runs against a real data pack and saved scan when run_tests.py finds them, so the checks compare with
-- values unpacked independently in Python (PY).
local D, W, C = CL.Data, CL.Window, CL.Chart
W.page = "list" -- most tests start there; the Home tests put it back
CL.Set("open", "last")
local LOTUS, DREAM, ARC = 13468, 13463, 12360
local function eq(a, b, m) if a ~= b then error((m or "") .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end
local T = {}
function CL36(n) local s = ""; repeat local d = n % 36; s = ("0123456789abcdefghijklmnopqrstuvwxyz"):sub(d + 1, d + 1) .. s; n = (n - d) / 36 until n == 0; return s end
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
    W.rows[1].x:Run("OnClick"); eq(#CL.db.watch, 2); assert(CL.db.prices["EU_PvP:A"][ARC], "the history is kept"); eq(W.selected, DREAM)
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
---------------------------------------------------------------------------
-- Tracker
---------------------------------------------------------------------------
local K = CL.Tracker
local function bag(...) Mock.bag = { ... }; Mock.Fire("BAG_UPDATE_DELAYED") end
local function worth(id, n) return D.Latest(id).price * n * 0.95 end
local function begin(...) K:Add(DREAM); K:Add(LOTUS); Mock.bag = { ... }; Mock.Flush() end
local function near(a, b, m) assert(math.abs(a - b) < 0.01, (m or "") .. " " .. tostring(a) .. " " .. tostring(b)) end
local function made(run) return (select(2, K:Result(run))) end
local function use(mode) CL.db.tracker.mode = mode end
function T.track_run()
    use("list"); begin({ DREAM, 20 }); K:Toggle(); local run = K:Run()
    bag({ DREAM, 20 }, { DREAM, 3 }); eq(run.got[DREAM], 3, "only what is new")
    bag({ DREAM, 20 }, { DREAM, 5 }, { LOTUS, 1 }, { ARC, 9 })
    Mock.now = Mock.now + 1800; Mock.second()
    near(made(run), worth(DREAM, 5) + worth(LOTUS, 1), "not Arcanite: it isn't on the list"); eq(K:Elapsed(run), 1800)
    near(K:PerHour(made(run), 1800), 2 * made(run))
    eq(K.box.clock:GetText(), "30:00"); eq(K.box.cells[1].n:GetText(), "1", "most valuable first"); eq(K.box.cells[2].n:GetText(), "5")
    use("all"); near(made(run), worth(DREAM, 5) + worth(LOTUS, 1) + worth(ARC, 9), "switching counts what was found before")
    local m = made(run); K:Stop(); eq(K:Run(), nil); eq(Mock.second, nil, "clock stopped")
    local old = CL.db.tracker.runs[1]; eq(old.secs, 1800); near(old.made, m); eq(old.zone, "Felwood"); eq(#old.items, 3); eq(old.items[1].id, ARC)
end
function T.track_everything()
    Mock.bag = {}; Mock.Flush(); K:Toggle(); local run = K:Run()
    local RARE, JUNK, TRASH = 11111111, 22222222, 33333333 -- sells 2 a day; vendor only; worth too little
    GoldwrightData.EU_PvP.items[RARE] = { A = "bprk,bprk,1,,,,,k,k" }; Mock.vendor[RARE] = 5000; Mock.vendor[JUNK] = 700; Mock.vendor[TRASH] = 20
    bag({ DREAM, 2 }, { RARE, 1 }, { JUNK, 3 }, { TRASH, 5 }, { ARC, 1, true })
    local list, sum = K:Result(run)
    near(sum, worth(DREAM, 2) + 5000 + 2100, "rare at the vendor price, no trash, nothing soulbound"); eq(#list, 3)
    CL.db.tracker.mode = "list"; K:Add(RARE); near(made(run), tonumber("bprk", 36) * 0.95, "chosen yourself: the auction price")
end
function T.track_leave_out()
    SlashCmdList.COPPERLINE("tracker"); Mock.bag = {}; Mock.Flush(); K:Toggle(); bag({ DREAM, 2 }, { ARC, 1 })
    eq(K.left.rows[1].item.id, ARC); K.left.rows[1].x:Run("OnClick"); near(made(K:Run()), worth(DREAM, 2)); assert(not K.left.rows[2]:IsShown())
    bag({ DREAM, 2 }, { ARC, 3 }); near(made(K:Run()), worth(DREAM, 2)); assert(K.left.out:IsShown())
    K.left.out:Run("OnClick"); eq(K.left.title:GetText(), "Left out"); assert(K.left.rows[1].back:IsShown() and not K.left.rows[1].x:IsShown())
    K.left.rows[1].back:Run("OnClick"); near(made(K:Run()), worth(DREAM, 2) + worth(ARC, 3)); eq(K.left.title:GetText(), "This run"); assert(not K.left.out:IsShown())
end
function T.track_many_items()
    Mock.bag = {}; Mock.Flush(); K:Toggle(); local b, n = {}, 0
    for _, h in ipairs(D.Find("potion", 60)) do if D.SoldPerDay(h.id) and D.SoldPerDay(h.id) >= 10 and D.Latest(h.id).price > 200 and n < 14 then n = n + 1; b[n] = { h.id, n } end end
    Mock.bag = b; Mock.Fire("BAG_UPDATE_DELAYED"); eq(n, 14); local list = K:Result(K:Run()); eq(#list, 14)
    for i = 2, 14 do assert(list[i].worth <= list[i - 1].worth) end
    assert(K.box.cells[5]:IsShown()); assert(K.box.more:GetText():find("^%+9 more, ")); K.box.cells[2]:Run("OnEnter"); eq(GameTooltip.lines[1], D.Name(list[2].id))
    K.box.cells[2]:Run("OnClick"); assert(K.page:IsShown()); for _ = 1, 20 do K.left:Run("OnMouseWheel", -1) end; eq(K.left.offset, 3)
end
function T.track_coins()
    Mock.money = 1000; Mock.bag = {}; Mock.Flush(); Mock.money = 1500; Mock.Fire("PLAYER_MONEY"); K:Toggle()
    Mock.money = 4500; Mock.Fire("PLAYER_MONEY"); Mock.money = 200; Mock.Fire("PLAYER_MONEY"); Mock.money = 300; Mock.Fire("PLAYER_MONEY")
    eq(made(K:Run()), 3100, "spending isn't taken off")
    MerchantFrame = CreateFrame("Frame"); Mock.money = 9999; Mock.Fire("PLAYER_MONEY"); eq(made(K:Run()), 3100, "sold to a vendor"); MerchantFrame = nil
    SlashCmdList.COPPERLINE("tracker"); assert(K.left.rows[1].item.coins); eq(K.left.rows[1].name:GetText(), "Looted coins"); K.left.rows[1]:Run("OnEnter"); K.left.rows[1]:Run("OnClick"); eq(W.page, "tracker")
end
function T.track_open_old_run()
    Mock.bag = {}; Mock.Flush(); K:Toggle(); bag({ DREAM, 10 }, { LOTUS, 1 }); Mock.now = Mock.now + 600; local m = made(K:Run()); K:Stop()
    local then_ = worth(DREAM, 10)
    GoldwrightScans.searches["EU_PvP:A"][DREAM] = "tr0000,7ps,7ps,a" -- 9,999 copper: the price goes up
    Mock.now = tonumber("tr0000", 36) + 60
    K:Toggle(); bag({ DREAM, 12 }, { LOTUS, 1 })
    SlashCmdList.COPPERLINE("tracker"); near(made(K:Run()), 2 * 10000 * 0.95)
    K.earlier.rows[1]:Run("OnClick")
    eq(K.left.title:GetText(), "What you got"); eq(K.right.title:GetText(), "Felwood"); eq(K.right.made:GetText(), CL.Money(m), "as it was then")
    local row = K.left.rows[1].item.id == DREAM and K.left.rows[1] or K.left.rows[2]
    eq(row.worth:GetText(), CL.Money(then_)); eq(row.got:GetText(), "10"); assert(not row.x:IsShown()); row:Run("OnEnter")
    assert(not K.left.total:IsShown()); assert(K.earlier.rows[1].sel:IsShown() and not K.right.go:IsShown() and not K.right.stop:IsShown())
    local today = 10 * 10000 * 0.95 + worth(LOTUS, 1)
    K.earlier.prices[1]:Run("OnClick"); eq(CL.db.tracker.prices, "today")
    eq(K.right.made:GetText(), CL.Money(today), "today's prices"); eq(K.earlier.rows[1].made:GetText(), CL.Money(today)); eq(K.earlier.rows[1].rate:GetText(), CL.Money(today * 6))
    eq(K.left.rows[1].item.id, DREAM, "sorted again"); eq(K.left.rows[1].worth:GetText(), CL.Money(95000)); assert(K.right.note:GetText():find("today"))
    K.earlier.prices[2]:Run("OnClick"); eq(K.right.made:GetText(), CL.Money(m)); eq(K.earlier.rows[1].made:GetText(), CL.Money(m)); near(CL.db.tracker.runs[1].made, m, "the saved run isn't changed")
    eq(K.box.made:GetText(), CL.Money(19000), "the box keeps the current run")
    K.right.close:Run("OnClick"); eq(K.viewing, nil); assert(K.right.go:IsShown()); eq(K.left.title:GetText(), "This run")
    K.earlier.rows[1]:Run("OnClick"); K.earlier.rows[1].x:Run("OnClick"); eq(#CL.db.tracker.runs, 1, "asks first"); K.earlier.rows[1].x:Run("OnClick"); eq(K.viewing, nil); eq(#CL.db.tracker.runs, 0)
end
function T.track_first_beta_runs_open()
    CL.db.tracker.runs = { { at = Mock.now, secs = 700, made = 5000, zone = "Azshara", got = { [DREAM] = 3 } } }
    Mock.Flush(); SlashCmdList.COPPERLINE("tracker"); K.earlier.rows[1]:Run("OnEnter"); K.earlier.rows[1]:Run("OnClick")
    eq(K.left.rows[1].got:GetText(), "3"); eq(K.left.rows[1].worth:GetText(), "-"); K.left.rows[1]:Run("OnEnter"); assert(K.right.note:GetText():find("first beta"))
    K:SetPrices("today"); eq(K.left.rows[1].worth:GetText(), CL.Money(worth(DREAM, 3))); eq(K.right.made:GetText(), CL.Money(worth(DREAM, 3)))
end
function T.track_best_first()
    local function r(zone, made, n) return { at = 1, secs = 3600, made = made, zone = zone, items = { { id = DREAM, n = n, worth = made, from = "ah" } } } end
    CL.db.tracker.runs = { r("A", 5000, 9), r("B", 9000, 1), r("C", 7000, 5) }
    Mock.Flush(); SlashCmdList.COPPERLINE("tracker")
    local function zones() local o = ""; for i = 1, 3 do o = o .. K.earlier.rows[i].zone:GetText() end return o end
    eq(zones(), "ABC"); K.earlier.sort:Run("OnClick"); eq(zones(), "BCA"); K:SetPrices("today"); eq(zones(), "ACB", "the best farm today")
    for _ = 1, 2 do K.earlier.rows[1].x:Run("OnClick") end; eq(#CL.db.tracker.runs, 2); eq(zones():sub(1, 1), "C"); K.earlier.sort:Run("OnClick"); eq(K.earlier.rows[1].zone:GetText(), "B")
end
function T.track_today_keeps_auction_price_of_rare_items()
    GoldwrightData.EU_PvP.items[11111111] = { A = "bprk,bprk,1,,,,,k,k" }
    CL.db.tracker.runs = { { at = 1, secs = 600, made = 5, zone = "A", items = { { id = 11111111, n = 1, worth = 5, from = "ah" } } } }
    Mock.Flush(); K:SetPrices("today"); near(select(2, K:Saved(CL.db.tracker.runs[1])), tonumber("bprk", 36) * 0.95)
end
function T.track_lucky_drop()
    Mock.bag = {}; Mock.Flush(); K:Toggle(); bag({ ARC, 1 }, { DREAM, 4 }); local l, m = K:Result(K:Run()); eq(K:Lucky(l, m).id, ARC)
    bag({ ARC, 1 }, { DREAM, 400 }); l, m = K:Result(K:Run()); eq(K:Lucky(l, m), nil, "many herbs aren't luck")
end
function T.track_last_time_here()
    CL.db.tracker.runs = { { at = 1, secs = 100, made = 9e9, zone = "Felwood", items = {} }, { at = 1, secs = 1800, made = 380000, zone = "Felwood", items = {} } }
    Mock.bag = {}; Mock.Flush(); K:Refresh(); assert(K.box.rate:GetText():find("last time"), "before you start"); K:Toggle(); assert(K.box.more:GetText():find("^last time here ")); assert(K.box.more:GetText():find("76")); assert(K.box.rate:GetText():find("in 60 s"))
    Mock.now = Mock.now + 90; bag({ DREAM, 1 }); assert(not K.box.rate:GetText():find("last time")); assert(not K.box.more:GetText():find("last time"))
end
function T.track_pause()
    begin(); K:Toggle(); bag({ DREAM, 2 }); Mock.now = Mock.now + 100; K:Toggle(); eq(K:Run().state, "paused"); eq(Mock.second, nil)
    Mock.now = Mock.now + 500; bag({ DREAM, 10 }); eq(K:Run().got[DREAM], 2); eq(K:Elapsed(K:Run()), 100)
    K:Toggle(); bag({ DREAM, 11 }); Mock.now = Mock.now + 50; eq(K:Run().got[DREAM], 3); eq(K:Elapsed(K:Run()), 150)
end
function T.track_ignores_other_sources()
    begin(); K:Toggle()
    MailFrame = CreateFrame("Frame"); bag({ DREAM, 50 }); eq(K:Run().got[DREAM], nil, "from the mail")
    MailFrame:Hide(); bag({ DREAM, 60 }); eq(K:Run().got[DREAM], nil, "just after closing")
    Mock.clock = Mock.clock + 10; bag({ DREAM, 61 }); eq(K:Run().got[DREAM], 1)
    bag({ DREAM, 5 }); eq(K:Run().got[DREAM], 1, "sent away: still made"); MailFrame = nil
end
function T.track_loading_screen()
    begin({ DREAM, 20 }); K:Toggle(); Mock.loading = true; bag({ DREAM, 20 }); Mock.loading = false; bag({ DREAM, 21 })
    eq(K:Run().got[DREAM], 1)
end
function T.track_relog()
    begin(); K:Toggle(); bag({ DREAM, 2 }); Mock.now = Mock.now + 100; Mock.Fire("PLAYER_LOGOUT")
    local run = K:Run(); eq(run.secs, 100); Mock.now = Mock.now + 20; K:Start(); eq(run.state, "running"); eq(K:Elapsed(run), 100)
    Mock.now = Mock.now + 10; Mock.Fire("PLAYER_LOGOUT"); Mock.now = Mock.now + 40000; K:Start()
    eq(run.state, "paused"); eq(K:Elapsed(run), 110)
    Mock.player = "Ito"; eq(K:Run(), nil, "each character has its own")
end
function T.track_list_page()
    D.Watch(ARC); D.Watch(DREAM); Mock.bag = { { DREAM, 4 } }; Mock.Flush(); eq(K.box, nil, "not used yet: no box")
    SlashCmdList.COPPERLINE("tracker"); assert(K.page:IsShown() and not W.list:IsShown()); assert(not K.left.copy:IsShown())
    K.left.modes[1]:Run("OnClick"); eq(CL.db.tracker.mode, "list"); assert(K.left.copy:IsShown())
    K.left.copy:Run("OnClick"); eq(#CL.db.tracker.items, 2); assert(K.box:IsShown() and not K.left.copy:IsShown())
    W.search:SetText("black lotus"); W.search:Run("OnEnterPressed"); assert(K:Tracking(LOTUS)); eq(D.Watching(LOTUS), nil); eq(W.page, "tracker")
    Mock.cursor = 14342; K.left.rows[1]:Run("OnReceiveDrag"); assert(K:Tracking(14342))
    eq(K.left.total:GetText(), CL.Money(worth(DREAM, 4)))
    K.right.go:Run("OnClick"); eq(K.right.go.fs:GetText(), "Pause"); bag({ DREAM, 9 })
    eq(K.left.rows[1].item.id, DREAM); eq(K.left.rows[1].got:GetText(), "5"); eq(K.left.rows[2].got:GetText(), "-")
    K.left.rows[4].x:Run("OnClick"); eq(#CL.db.tracker.items, 3)
    Mock.now = Mock.now + 65; K.right.stop:Run("OnClick"); eq(#CL.db.tracker.runs, 1)
    K.right.screen:SetChecked(false); K.right.screen:Run("OnClick"); assert(not K.box:IsShown())
    local id = K.left.rows[1].item.id; K.left.rows[1]:Run("OnClick"); eq(W.page, "list"); eq(W.selected, id)
end
function T.track_short_empty_run_not_saved() begin(); K:Toggle(); K:Stop(); eq(#CL.db.tracker.runs, 0) end
function T.track_commands()
    begin(); local say = SlashCmdList.COPPERLINE
    say("pause"); eq(K:Run(), nil); say("start"); eq(K:Run().state, "running"); say("start"); eq(K:Run().state, "running")
    say("pause"); say("pause"); eq(K:Run().state, "paused"); say("stop"); eq(K:Run(), nil)
end
function T.countdown_to_gold_an_hour()
    fresh(); W:Show("tracker"); eq(K.right.rate:GetText(), "-"); Mock.bag = {}; Mock.Flush(); K:Toggle(); local function box() return (K.box.rate:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    eq(K.right.rate:GetText(), "in 60 s"); eq(box(), "/h in 60 s"); assert(K.right.note:GetText():find("after the first minute")); Mock.now = Mock.now + 18; K:Tick(); eq(K.right.rate:GetText(), "in 42 s"); eq(box(), "/h in 42 s")
    K:Toggle(); Mock.now = Mock.now + 500; K:Tick(); eq(K.right.rate:GetText(), "in 42 s", "stands still while paused"); K:Toggle(); Mock.now = Mock.now + 41; K:Tick(); eq(box(), "/h in 1 s"); Mock.now = Mock.now + 1; K:Tick(); eq(box(), "nothing yet"); eq(K.right.rate:GetText(), "nothing yet"); assert(K.right.note:GetText():find("found something"))
    bag({ DREAM, 2 }); local rate = CL.Money(K:PerHour(made(K:Run()), 60)); eq(box(), rate:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. " /h"); eq(K.right.rate:GetText(), rate); assert(K.right.note:GetText():find("latest prices")); K:Stop(); eq(K.right.rate:GetText(), "-")
end
function T.clock() eq(CL.Clock(59), "0:59"); eq(CL.Clock(3723.9), "1:02:03") end
---------------------------------------------------------------------------
-- Zones apart, and the Almanac
---------------------------------------------------------------------------
local M = CL.Almanac
local function walk(secs) for _ = 1, secs / 10 do Mock.now = Mock.now + 10; if Mock.second then Mock.second() end end end
function T.legs()
    Mock.bag = {}; Mock.Flush(); K:Toggle(); walk(600); bag({ DREAM, 10 })
    Mock.zone = "Winterspring"; walk(300); bag({ DREAM, 10 }, { LOTUS, 1 }, { 33333333, 4 }); Mock.money = 50; Mock.Fire("PLAYER_MONEY")
    Mock.zone = ""; walk(20); Mock.zone = "Felwood"; walk(60); K:Toggle(); Mock.now = Mock.now + 5000; K:Toggle(); walk(40); K:Stop()
    local r = CL.db.tracker.runs[1]; eq(r.secs, 1020); eq(r.legs.Felwood.secs, 700, "pauses don't count"); eq(r.legs.Winterspring.secs, 320, "the loading screen too")
    eq(r.legs.Felwood.got[DREAM], 10); eq(r.legs.Winterspring.got[LOTUS], 1); eq(r.legs.Winterspring.coins, 50); eq(r.legs.Winterspring.got[33333333], nil, "worthless")
    assert(r.from and r.from < r.at)
    SlashCmdList.COPPERLINE("tracker"); K:View(r); eq(K.right.lucky:GetText(), "Felwood 11:40, Winterspring 5:20")
end
function T.legs_of_a_run_from_before()
    CL.db.tracker.current.Lucy = { state = "running", secs = 500, out = Mock.now, since = 1, got = { [DREAM] = 4 }, zones = { Azshara = 5 }, coins = 7 }
    Mock.bag = {}; Mock.Flush(); walk(100); K:Stop(); local l = CL.db.tracker.runs[1].legs
    eq(l.Azshara.secs, 500); eq(l.Azshara.got[DREAM], 4); eq(l.Azshara.coins, 7); eq(l.Felwood.secs, 100)
end
function T.legs_survive_reload()
    Mock.bag = {}; Mock.Flush(); K:Toggle(); walk(100); Mock.Fire("PLAYER_LOGOUT"); Mock.now = Mock.now + 30; K:Start(); walk(50); K:Stop()
    eq(CL.db.tracker.runs[1].secs, 150); eq(CL.db.tracker.runs[1].legs.Felwood.secs, 150)
end
local function saved(zone, secs, got, o)
    local r = { at = 86400 * 20000, secs = secs, zone = zone, made = 0, coins = o and o.coins, items = {}, kind = o and o.kind, legs = { [zone] = { secs = secs, coins = o and o.coins or 0, got = got } } }
    r.made = r.coins or 0
    for id, n in pairs(got) do r.items[#r.items + 1] = { id = id, n = n, worth = n * 1000, from = "ah" }; r.made = r.made + n * 1000 end
    return r
end
function T.almanac_adds_up()
    CL.db.tracker.runs = { saved("Felwood", 1800, { [DREAM] = 30 }), saved("Felwood", 5400, { [DREAM] = 50, [LOTUS] = 2 }, { coins = 400 }), saved("Azshara", 1200, { [DREAM] = 40 }), saved("Felwood", 30, { [DREAM] = 99 }) }
    local d = M:Build(); eq(#d.zones, 2); local f, a = d.zones[1], d.zones[2]
    eq(f.zone, "Felwood"); eq(f.runs, 2, "a visit under a minute doesn't count"); eq(f.secs, 7200); eq(f.kind, "herbs"); eq(f.early, false); near(f.rate, 82400 / 2); near(f.steadyRate, 80400 / 2)
    eq(f.items[1].id, DREAM); near(f.items[1].perHour, 40); eq(f.items[2].rare, true); eq(f.items[3].coins, true)
    eq(a.zone, "Azshara", "better, but too early: last"); eq(a.early, true); near(a.rate, 120000)
    eq(#d.items, 2); local it = d.items[1].id == DREAM and d.items[1] or d.items[2]; eq(it.places[1].zone.zone, "Felwood"); near(it.places[2].perHour, 120)
    K:SetPrices("today"); f = M:Build().zones[1]; near(f.rate, (worth(DREAM, 80) + worth(LOTUS, 2) + 400) / 2)
end
function T.almanac_kinds()
    eq(M:Guess({ { id = DREAM, n = 9, worth = 900 }, { id = 14047, n = 1, worth = 100 } }), "herbs")
    eq(M:Guess({ { id = 10620, n = 1, worth = 10 } }), "mining"); eq(M:Guess({ { id = 8170, n = 1, worth = 10 } }, 2), "skinning")
    eq(M:Guess({ { id = 14047, n = 1, worth = 100 } }, 500), "mobs"); eq(M:Guess({ { id = DREAM, n = 1, worth = 50 } }, 50), "mixed"); eq(M:Guess({}), "mixed")
    CL.db.tracker.runs = { saved("Felwood", 1800, { [DREAM] = 30 }), saved("Felwood", 1800, { [14047] = 30 }) }
    eq(#M:Build().zones, 2, "herbs and mobs apart")
    Mock.Flush(); SlashCmdList.COPPERLINE("tracker"); K:View(CL.db.tracker.runs[1]); eq(K.right.kind.fs:GetText(), "Herbs")
    K.right.kind:Run("OnClick"); eq(CL.db.tracker.runs[1].kind, "mining"); eq(K.right.kind.fs:GetText(), "Mining")
    for _ = 1, 5 do K.right.kind:Run("OnClick") end; eq(CL.db.tracker.runs[1].kind, "herbs", "round again")
end
function T.almanac_old_runs()
    CL.db.tracker.runs = { { at = 1, secs = 900, made = 5, zone = "Azshara", got = { [DREAM] = 3 } }, { at = 1, secs = 900, made = 3000, zone = "Azshara", items = { { id = DREAM, n = 3, worth = 3000, from = "ah" } } } }
    local z = M:Build().zones; eq(#z, 1); near(z[1].items[1].perHour, 12)
end
function T.almanac_page()
    SlashCmdList.COPPERLINE("almanac"); assert(M.page:IsShown() and not K.page:IsShown() and not W.list:IsShown()); assert(M.list.msg:IsShown() and not M.side:IsShown())
    CL.db.tracker.runs = { saved("Felwood", 1800, { [DREAM] = 30 }), saved("Felwood", 5400, { [DREAM] = 50, [LOTUS] = 2 }, { coins = 400 }), saved("Azshara", 1200, { [DREAM] = 40 }) }
    W:Refresh(); assert(not M.list.msg:IsShown()); eq(M.side.title:GetText(), "Felwood"); eq(M.side.rows[1].one:GetText(), "40"); eq(M.side.rows[2].one:GetText(), "1.0")
    assert(M.side.note:GetText():find("without rare finds") == nil, "2% apart: nothing to say")
    M.side.rows[2]:Run("OnEnter"); M.side.rows[3]:Run("OnEnter"); M.side.rows[3]:Run("OnClick"); eq(M.by, "zones")
    M.list.rows[2]:Run("OnClick"); eq(M.side.title:GetText(), "Azshara"); assert(M.side.note:GetText():find("Too early"))
    M.side.rows[1]:Run("OnClick"); eq(M.by, "items"); eq(M.side.title:GetText(), "Dreamfoil"); eq(M.side.rows[2].one:GetText(), "120"); M.side.rows[2]:Run("OnEnter")
    M.side.rows[1]:Run("OnClick"); eq(M.by, "zones"); eq(M.side.title:GetText(), "Felwood")
    M.side.prices[1]:Run("OnClick"); eq(CL.db.tracker.prices, "today"); eq(M.side.rows[1].two:GetText(), CL.Money(worth(DREAM, 1)))
    W.search:SetText("black lotus"); W.search:Run("OnEnterPressed"); eq(W.page, "almanac"); eq(M.side.title:GetText(), "Black Lotus")
    W.search:SetText("arcanite bar"); W.search:Run("OnEnterPressed"); eq(M.side.title:GetText(), "Black Lotus"); assert(Mock.prints[#Mock.prints]:find("haven't found"))
    M.side.chart:Run("OnClick"); eq(W.page, "list"); eq(W.selected, LOTUS)
end
---------------------------------------------------------------------------
-- Home
---------------------------------------------------------------------------
local O = CL.Home
local function home() CL.Set("open", "home"); SlashCmdList.COPPERLINE("") end
local function gold(c) return math.floor(c / 10000 + 0.5) .. "|cffffd700g|r" end
function T.home_opens_first()
    home(); eq(W.page, "home"); assert(O.page:IsShown() and not W.list:IsShown() and not W.detail:IsShown() and not W.empty:IsShown())
    eq(O.hero.name:GetText(), "Copperline"); assert(O.hero.hint:GetText():find("^Farm with the Tracker")); assert(O.map.msg:GetText():find("newer prices")); assert(O.empty:IsShown()); assert(not O.tabs[1].edge:IsShown())
    O.hero.big:Run("OnEnter"); O.sell:Run("OnEnter"); O.clock:Run("OnEnter"); O.sell:Run("OnClick"); eq(W.page, "home")
    W.frame:Hide(); D.Watch(DREAM); CL.Widget:Refresh(); CL.Widget.frames.charts.items[1]:Run("OnClick"); eq(W.page, "list", "the widget still opens the chart")
end
function T.home_before_a_suggestion()
    fresh(); home(); eq(O.hero.cap:GetText(), "Stands out today"); eq(O.hero.item, O.movers[1].hit.id); D.Watch(ARC)
    CL.db.tracker.runs = { saved("Felwood", 1900, { [DREAM] = 30 }), saved("Azshara", 300, { [DREAM] = 5 }), saved("Azshara", 300, { [DREAM] = 5 }) }; W:Refresh()
    eq(O.hero.name:GetText(), "Arcanite Bar"); assert(O.hero.icon:IsShown()); assert(O.hero.hint:GetText():find("^20 more minutes and Azshara can be ranked")); eq(O.tabs[1].value:GetText(), "2 runs"); eq(O.tabs[2].z.zone, "Felwood"); assert(#O.hero.chart.points > 5)
    table.remove(CL.db.tracker.runs); W:Refresh(); assert(O.hero.hint:GetText():find("^One more run and Felwood can be ranked"))
    O.hero.title:Run("OnClick"); eq(W.page, "list"); eq(W.selected, ARC); W:SetPage("home"); O.tabs[1]:Run("OnClick"); eq(W.page, "almanac"); eq(M.side.title:GetText(), "Felwood")
end
local function farms() CL.db.tracker.runs = { saved("Felwood", 1800, { [DREAM] = 30 }), saved("Felwood", 1800, { [DREAM] = 34, [LOTUS] = 1 }), saved("Winterspring", 3600, { [DREAM] = 70 }), saved("Winterspring", 3600, { [DREAM] = 50 }), saved("Azshara", 900, { [DREAM] = 90 }) } end
function T.home_suggests()
    fresh(); farms(); home(); local r, e = O:Rank(); eq(#r, 2); eq(#e, 1); eq(r[1].zone, "Felwood"); near(r[1].score, worth(DREAM, 64), "the one Lotus isn't counted on"); eq(CL.db.tracker.prices, "then")
    local f = O.hero; eq(f.name:GetText(), "Felwood"); eq(f.rate:GetText(), gold(worth(DREAM, 64))); assert(f.cap:GetText():find("^Best farm now")); assert(f.cap:GetText():find("Herbs, from 2 runs, 1 h 00 min")); assert(not f.icon:IsShown())
    assert(f.finds[1]:IsShown() and not f.finds[2]:IsShown()); eq(O.tabs[2].z.zone, "Winterspring"); eq(O.tabs[3].value:GetText(), "1 run"); assert(O.tabs[1].edge:IsShown() and not O.tabs[2].edge:IsShown())
    f.big:Run("OnEnter"); assert(GameTooltip.lines[2]:find("^Best at today's prices")); assert(f.note:GetText():find("^Highest since then: ")); eq(f.from:GetText(), "22 Nov")
    O.tabs[2]:Run("OnClick"); eq(f.name:GetText(), "Winterspring"); assert(f.cap:GetText():find("^Also good")); eq(f.rate:GetText(), gold(worth(DREAM, 60))); assert(O.tabs[2].edge:IsShown() and not O.tabs[1].edge:IsShown()); W:Refresh(); eq(f.name:GetText(), "Winterspring", "your choice stays")
    f.title:Run("OnClick"); eq(W.page, "almanac"); eq(M.side.title:GetText(), "Winterspring"); W:SetPage("home"); f.finds[1]:Run("OnEnter"); f.finds[1]:Run("OnClick"); eq(W.page, "list"); eq(W.selected, DREAM)
end
function T.home_history_of_a_zone()
    fresh(); farms(); local z = O:Rank()[1]; local s = O:History(z); eq(#s, 14); near(s[14][2], z.score); eq(CL.Date(s[1][1]), "22 Nov")
    local price = {}; for _, p in ipairs(D.Series(DREAM)) do price[p[1]] = p[2] end
    for i = 1, 13 do near(s[i][2], 64 * 0.95 * price[s[i][1]], "day " .. i) end
    home(); eq(#O.hero.chart.points, 14); assert(O.hero.others[1].frame:IsShown() and not O.hero.others[2].frame:IsShown()); near(O.hero.others[1].points[1].x, O.hero.chart.points[1].x)
    O.hero.chart:HoverAt(0); eq(GameTooltip.lines[1], "22 Nov"); assert(GameTooltip.lines[2]:find(" an hour$")); local y = O.hero.chart.points[14].y; assert(y > 10 and y < 90)
end
function T.home_history_with_an_old_pack() -- prices until 5 Dec and a scan on 22 Dec
    farms(); home(); local p = O.hero.chart.points; assert(#p > 5, #p); eq(CL.Date(p[#p].day), "22 Dec"); eq(CL.Date(p[#p - 1].day), "5 Dec")
end
function T.home_supply_and_price_reasons()
    fresh(); local p = GoldwrightData.EU_PvP
    local function item(id, price, units, sold) p.items[id] = { A = CL36(price) .. "," .. CL36(price) .. "," .. CL36(units) .. ",,,,," .. CL36(sold * 10) .. "," .. CL36(sold * 10) }; K.memo = nil end
    local flat = ("2s,"):rep(29) .. "2s"; p.hist[DREAM], p.hist[ARC] = { A = flat }, { A = flat } -- 100 copper every day
    CL.db.tracker.runs = { saved("A", 3600, { [DREAM] = 100 }), saved("A", 3600, { [DREAM] = 100 }), saved("B", 3600, { [ARC] = 60 }), saved("B", 3600, { [ARC] = 60 }) }
    item(DREAM, 200, 5, 100); item(ARC, 200, 5, 1000); local r = O:Rank()
    eq(r[1].zone, "B", "A finds 100 an hour of something that sells 100 a day"); near(r[2].score, 25 * 190); eq(r[2].slow.id, DREAM); near(O:History(r[2])[1][2], 25 * 95, "the same share in the history")
    assert(O:Why(r[1], r[2]):find("helped by .*, 100%% above")); eq(O:Warning(r[1]), nil); assert(O:Warning(r[2]):find("sells slowly"))
    item(DREAM, 80, 50000, 10000); r = O:Rank(); local a = r[1].zone == "A" and r[1] or r[2]
    assert(O:Why(a, r[1]):find("even with .* 20%% below")); assert(O:Warning(a):find("5 days' worth")); assert(O:Why(a):find("^The only zone"))
    Mock.now = Mock.now + 5 * 86400; assert(O:Warning(a):find("5 days old"))
end
function T.home_map()
    fresh(); home(); local scan, list = D.Scan(), O.movers; eq(#list, 12); local high, sum, all = 0, 0, 0
    for i, t in ipairs(list) do
        if t.hit.level == "high" then high = high + 1 end; sum = sum + t.w * t.h; all = all + t.size
        assert(t.x >= -0.01 and t.y >= -0.01 and t.x + t.w <= 470.01 and t.y + t.h <= 107.01, i); assert(i == 1 or t.size <= list[i - 1].size)
        for k = 1, i - 1 do local o = list[k]; assert(t.x >= o.x + o.w - 0.01 or o.x >= t.x + t.w - 0.01 or t.y >= o.y + o.h - 0.01 or o.y >= t.y + t.h - 0.01, i .. " covers " .. k) end
    end
    eq(high, 7); near(sum, 470 * 107); for _, t in ipairs(list) do near(t.w * t.h / (470 * 107), t.size / all, "as large as it should be") end
    local b = O.map.tiles[1]; eq(b.id, list[1].hit.id); eq(b.pct:GetText(), CL.Percent(list[1].hit.dev)); assert(O.map.all:GetText():find(tostring(#scan.high + #scan.low))); b:Run("OnEnter"); eq(GameTooltip.lines[1], D.Name(b.id))
    CL.Scanner.high.hits = scan.high; local first = list[1].hit.id; W:SetPage("scanner"); CL.Scanner.high.heads.stock:Run("OnClick"); W:SetPage("home"); eq(O.movers[1].hit.id, first, "not the Scanner's order")
    b:Run("OnClick"); eq(W.page, "list"); assert(W.addPeek:IsShown()); eq(#CL.db.watch, 0)
    CL.Set("low", 50); CL.Set("high", 100); W:SetPage("home"); assert(#O.movers <= 12); CL.db.settings = {}
end
function T.home_sell_now()
    fresh(); local ESS, SWIFT = 12803, 2452; Mock.bag = { { ESS, 3 }, { DREAM, 20 }, { ESS, 1 }, { SWIFT, 38 }, { 12809, 2, true } }; Mock.Flush(); home()
    local list, sum = O:Selling(); eq(#list, 2, "Dreamfoil is normal, the stone is soulbound"); eq(list[1].id, ESS); eq(list[1].n, 4); near(sum, worth(ESS, 4) + worth(SWIFT, 38)); eq(O.sell.sum:GetText(), gold(sum)); assert(O.sell.icons[2]:IsShown() and not O.sell.icons[3]:IsShown())
    O.sell:Run("OnEnter"); eq(#GameTooltip.lines, 4); assert(GameTooltip.lines[3]:find("^4 Living Essence")); local id, h = O:Post(list); eq(O.clock.id, id); eq(O.clock.hours:GetText(), CL.Hour(h.quiet) .. " to " .. CL.Hour(h.quiet + 4)); O.clock:Run("OnEnter")
    O.sell:Run("OnClick"); eq(W.selected, ESS); W:SetPage("home"); Mock.bag = {}; Mock.Fire("BAG_UPDATE_DELAYED"); assert(not O.sell.icons[1]:IsShown(), "at once"); D.Watch(DREAM); W:Refresh(); assert(O.sell.none:GetText():find("^Nothing in your bags")); eq(O.clock.id, DREAM, "then the watchlist"); eq(O.clock.hours:GetText(), CL.Hour(PY.quiet) .. " to " .. CL.Hour(PY.quiet + 4))
end
function T.home_strip()
    fresh(); fill(7); home(); for i = 1, 5 do eq(O.strip[i].id, CL.db.watch[i].id) end; assert(not O.empty:IsShown()); O.strip[3]:Run("OnEnter"); O.strip[3]:Run("OnClick"); eq(W.selected, CL.db.watch[3].id)
    CL.db.watch = { CL.db.watch[1] }; W:SetPage("home"); assert(O.strip[1]:IsShown() and not O.strip[2]:IsShown())
end
function T.home_start_run()
    Mock.bag = {}; Mock.Flush(); home(); eq(O.go.fs:GetText(), "Start run"); O.go:Run("OnClick"); eq(W.page, "tracker"); eq(K:Run().state, "running")
    W:SetPage("home"); eq(O.go.fs:GetText(), "See the run"); O.go:Run("OnClick"); eq(K:Run().state, "running", "not paused")
end
function T.home_search_only_looks()
    home(); W.search:SetText("arcanite bar"); W.search:Run("OnEnterPressed"); eq(W.page, "list"); eq(W.selected, ARC); eq(#CL.db.watch, 0)
    W:SetPage("home"); SlashCmdList.COPPERLINE("black lotus"); eq(CL.db.watch[1].id, LOTUS)
end
function T.home_without_goldwright() GoldwrightData, GoldwrightScans, GoldwrightNames, Mock.OnLoad = nil, nil, nil, nil; farms(); home(); eq(O.map.msg:GetText(), "No Goldwright data."); eq(O.sell.none:GetText(), "Nothing in your bags is High.") end
---------------------------------------------------------------------------
-- Bugs found in the review of 24 Dec 2026
---------------------------------------------------------------------------
function T.fix_run_started_right_after_login()
    Mock.bag = { { DREAM, 1 } }; SlashCmdList.COPPERLINE("start"); Mock.now = Mock.now + 3; Mock.Flush(); eq(K:Run().state, "running"); eq(K:Elapsed(K:Run()), 3)
    bag({ DREAM, 4 }); eq(K:Run().got[DREAM], 3)
end
function T.fix_offline_time_never_counts()
    CL.db.tracker.current.Lucy = { state = "running", secs = 60, since = Mock.now - 9000, out = Mock.now - 100, got = {}, zones = {}, legs = {}, mark = 60 }
    eq(K:Elapsed(K:Run()), 60, "before the Tracker is up"); Mock.Fire("PLAYER_LOGOUT"); eq(K:Run().secs, 60); Mock.Flush(); eq(K:Run().state, "running"); eq(K:Elapsed(K:Run()), 60)
end
function T.fix_dates_after_midnight()
    Mock.now = 1798155000 -- 25 Dec 00:30 in Stockholm, still the 24th in UTC
    eq(CL.When(Mock.now), "00:30"); eq(CL.When(Mock.now - 3600), "24 Dec"); eq(CL.DateOf(Mock.now), "25 Dec")
end
function T.fix_almanac_chart_of_the_first_item()
    CL.db.tracker.runs = { saved("Felwood", 1800, { [DREAM] = 30 }) }; SlashCmdList.COPPERLINE("almanac"); M:Show("items"); M.side.chart:Run("OnClick"); eq(W.page, "list"); eq(W.selected, DREAM)
end
function T.fix_almanac_first_beta_runs_have_their_gold()
    CL.db.tracker.runs = { { at = 1, secs = 1800, made = 5000, zone = "Azshara", got = { [DREAM] = 3 } }, { at = 1, secs = 1800, made = 5000, zone = "Azshara", got = { [DREAM] = 3 } } }
    near(M:Build("then").zones[1].rate, 10000)
end
function T.fix_history_is_kept()
    D.Watch(DREAM); CL.db.prices["EU_PvP:A"][DREAM][20000] = 5; D.Unwatch(DREAM); eq(D.Series(DREAM)[1][2], 5); eq(select(2, D.Kept()), 1)
    CL.db.prices["EU_PvP:A"][DREAM][20430] = nil; assert(#D.Series(DREAM) > 20, "with the pack's new days"); D.Watch(DREAM); eq(D.Series(DREAM)[1][2], 5); eq(select(2, D.Kept()), 0)
end
function T.fix_other_pages_follow_the_run()
    Mock.bag = {}; Mock.Flush(); home(); K:Toggle(); eq(O.go.fs:GetText(), "See the run"); Mock.now = Mock.now + 90; K:Stop(); eq(O.go.fs:GetText(), "Start run")
    W:SetPage("almanac"); assert(M.side:IsShown()); eq(M.side.title:GetText(), "Felwood")
end
function T.fix_crafting_is_not_found()
    begin({ DREAM, 10 }); K:Toggle(); ProfessionsFrame = CreateFrame("Frame"); bag({ DREAM, 8 }, { ARC, 1 }); eq(K:Run().got[ARC], nil)
    Mock.second(); eq(K.box.state:GetText(), "not counting"); ProfessionsFrame:Hide(); Mock.clock = Mock.clock + 10; Mock.second(); eq(K.box.state:GetText(), "running"); ProfessionsFrame = nil
end
function T.fix_no_refresh_for_unknown_items()
    Mock.Flush(); W:Toggle(); D.Watch(DREAM); W:Refresh(); local n, old = 0, W.Refresh; W.Refresh = function(...) n = n + 1; return old(...) end
    for _ = 1, 4 do Mock.Fire("GET_ITEM_INFO_RECEIVED", DREAM, false); Mock.Flush() end; eq(n, 0, "it doesn't exist")
    Mock.Fire("GET_ITEM_INFO_RECEIVED", 99, true); Mock.Flush(); eq(n, 0, "another addon asked"); W:Refresh(); n = 0
    Mock.Fire("GET_ITEM_INFO_RECEIVED", DREAM, true); Mock.Flush(); eq(n, 1)
end
function T.fix_ruleset_hidden_by_the_game()
    C_GameRules = nil; D.house = nil; GoldwrightDB = { charRulesets = { ["EU/Lucy"] = "Roleplay PvP" } }; eq(D.House().pack, "EU_RoleplayPvP"); GoldwrightDB = nil; D.house = nil; eq(D.House().pack, "EU_Normal")
end
function T.fix_vendor_price_reason()
    Mock.vendor[DREAM] = 9e6; Mock.bag = {}; Mock.Flush(); K:Toggle(); bag({ DREAM, 1 }); K.box.cells[1]:Run("OnEnter"); eq(GameTooltip.lines[#GameTooltip.lines], "A vendor pays more than the auction house.")
end
function T.fix_page_before_the_tracker_is_up() W:Show("tracker"); for _, r in ipairs(K.left.rows) do if r:IsShown() then r:Run("OnEnter"); r:Run("OnClick") end end; eq(W.page, "tracker") end
function T.fix_delete_asks_about_the_same_run()
    CL.db.tracker.runs = {}; for i = 1, 9 do CL.db.tracker.runs[i] = saved("Z" .. i, 600, { [DREAM] = i }) end
    Mock.Flush(); W:Show("tracker"); local r = K.earlier.rows[1]; r.x:Run("OnClick"); K.earlier:Run("OnMouseWheel", -1); r.x:Run("OnClick"); eq(#CL.db.tracker.runs, 9, "another run is under the mouse now")
    r.x:Run("OnLeave"); r.x:Run("OnClick"); eq(#CL.db.tracker.runs, 9); r.x:Run("OnClick"); eq(#CL.db.tracker.runs, 8); eq(CL.db.tracker.runs[2].zone, "Z3")
end
---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
local E = CL.Settings
local function row(key) for _, r in ipairs(E.rows) do if r.o.key == key then return r end end end
function T.settings_every_control()
    fill(6); Mock.Flush(); W:Show("settings"); assert(E.page:IsShown() and not W.list:IsShown() and not W.detail:IsShown())
    eq(CL.db.page, nil, "not a page to come back to")
    for _, r in ipairs(E.rows) do
        r:Run("OnEnter"); assert(GameTooltip.lines[#GameTooltip.lines]:find("^Standard: "))
        for _, b in ipairs(r.buttons or {}) do b:Run("OnClick") end
        if r.check then for _ = 1, 2 do r.check:SetChecked(not r.check:GetChecked()); r.check:Run("OnClick") end end
        if r.value then
            for _ = 1, 12 do r.less:Run("OnClick") end; eq(CL.Get(r.o.key), r.o.values[1]); for _ = 1, 12 do r.more:Run("OnClick") end; eq(CL.Get(r.o.key), r.o.values[#r.o.values]) end
    end
    CL.db.settings.open = nil; E.standard:Run("OnClick"); assert(next(CL.db.settings), "asks first"); assert(E.standard.fs:GetText():find("^Click again")); E.standard:Run("OnClick")
    eq(next(CL.db.settings), nil); eq(CL.db.widget.style, "charts"); eq(CL.db.tracker.screen, true); eq(CL.db.minimap.hide, nil); eq(row("high").value:GetText(), "30%")
end
function T.settings_only_changes_are_saved() CL.Set("high", 40); eq(CL.db.settings.high, 40); CL.Set("high", 30); eq(CL.db.settings.high, nil); CL.Set("coins", false); eq(CL.Get("coins"), false) end
function T.settings_opens_on()
    W.page = nil; W:Show("scanner"); W.frame:Hide(); CL.Set("open", "home"); W:Toggle(); eq(W.page, "home"); W:SetPage("almanac"); W:SetPage("settings"); W.frame:Hide(); CL.Set("open", "last"); W:Toggle(); eq(W.page, "almanac")
end
function T.settings_last_page_after_login() CL.db.page = "tracker"; W.page = nil; W:Toggle(); eq(W.page, "tracker") end
function T.settings_levels()
    fresh(); local dev = D.Signal(DREAM).dev; local a = #D.Scan().low
    CL.Set("low", 5); assert(#D.Scan().low > a); CL.Set("sold", 500); assert(D.Scan().checked < PY.scan_checked); CL.Set("sold", 50); CL.Set("low", 15); eq(#D.Scan().low, a)
    CL.Set("low", 50); eq(D.Signal(DREAM).level, "normal"); if dev < 0 then CL.Set("low", 1); eq(D.Signal(DREAM).level, "low") end
    CL.Set("low", 25); W:Show("scanner"); assert(CL.Scanner.low.note:GetText():find("At least 25%%")); CL.Set("high", 75); W:Refresh(); assert(CL.Scanner.high.note:GetText():find("Over 75%%"))
end
function T.settings_tracker()
    Mock.money = 0; Mock.bag = {}; Mock.Flush(); K:Toggle(); bag({ DREAM, 2 }, { LOTUS, 1 }); Mock.money = 700; Mock.Fire("PLAYER_MONEY"); near(made(K:Run()), worth(DREAM, 2) + worth(LOTUS, 1) + 700)
    CL.Set("coins", false); near(made(K:Run()), worth(DREAM, 2) + worth(LOTUS, 1)); CL.Set("least", 10000); near(made(K:Run()), worth(LOTUS, 1))
    Mock.now = Mock.now + 100; K:Stop(); eq(CL.db.tracker.runs[1].coins, 0); eq(CL.db.tracker.runs[1].legs.Felwood.coins, 0); near(CL.db.tracker.runs[1].made, worth(LOTUS, 1))
    GoldwrightData.EU_PvP.items[11111111] = { A = "bprk,bprk,1,,,,,k,k" }; eq((K:Each(11111111)), 0); CL.Set("sales", 1); near((K:Each(11111111)), tonumber("bprk", 36) * 0.95)
end
function T.settings_widget_items()
    fill(8); local G = CL.Widget; G:Refresh(); local c = G.frames.charts; local h = c.h; W:Show("list")
    CL.Set("items", 3); E:Apply(); assert(c.items[3]:IsShown() and not c.items[4]:IsShown()); eq(c.h, h - 48); eq(W.heads[2]:IsShown(), true); W.rows[1].grip:Run("OnEnter"); eq(GameTooltip.lines[3], "The first 3 are in the widget.")
    CL.Set("items", 8); E:Apply(); assert(c.items[8]:IsShown()); eq(c.items[8].item.id, CL.db.watch[8].id)
end
function T.settings_sizes_keep_places()
    fill(2); local G = CL.Widget; G:Refresh(); local f = G.frames.charts; Mock.shift = true; f:Run("OnDragStart"); f:Run("OnDragStop"); Mock.shift = false
    local x, y = f:GetLeft(), f:GetTop(); CL.Set("widget", 150); E:Apply(); eq(f:GetScale(), 1.5); near(f:GetLeft() * 1.5, x); near(f:GetTop() * 1.5, y)
    Mock.shift = true; f:Run("OnDragStart"); f:Run("OnDragStop"); near(CL.db.widget.pos.charts[1], x, "dragged at 150%"); CL.Set("widget", 100); E:Apply(); near(f:GetLeft(), x)
    -- the button you click stays under the mouse
    W:Show("settings"); W.frame:ClearAllPoints(); W.frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 300, 700)
    local b = row("window").more; local bx, by = b:GetCenter(); b:Run("OnClick"); eq(W.frame:GetScale(), 1.1); local nx, ny = b:GetCenter(); near(nx * 1.1, bx); near(ny * 1.1, by)
    b:Run("OnClick"); nx, ny = b:GetCenter(); near(nx * 1.2, bx); near(ny * 1.2, by)
    E.places:Run("OnClick"); eq(CL.db.pos, nil); eq(CL.db.widget.pos.charts, nil); eq(W.frame:GetPoint(1), "CENTER"); eq(f:GetPoint(1), "LEFT")
end
function T.settings_data()
    D.Watch(DREAM); D.Watch(LOTUS); D.Unwatch(LOTUS); CL.db.tracker.runs = { saved("Felwood", 3700, { [DREAM] = 30 }) }; Mock.Flush(); W:Show("settings")
    eq(E.prices:GetText(), "Watchlist: 1 item, prices since 9 Nov"); eq(E.runs:GetText(), "Tracker: 1 run, 1:01:40 in all")
    E.clear:Run("OnClick"); eq(select(2, D.Kept()), 1); E.clear:Run("OnClick"); eq(select(2, D.Kept()), 0); assert(not E.clear:IsShown()); assert(#D.Series(DREAM) > 5)
    E.wipe:Run("OnClick"); E.wipe:Run("OnLeave"); E.wipe:Run("OnClick"); eq(#CL.db.tracker.runs, 1, "left in between: asks again"); E.wipe:Run("OnClick"); eq(#CL.db.tracker.runs, 0); assert(not E.wipe:IsShown())
end
function T.settings_ways_in()
    CopperlineMinimapButton:Run("OnClick", "RightButton"); eq(W.page, "settings"); W.frame:Hide(); CopperlineMinimapButton:Run("OnClick", "LeftButton"); assert(W.page ~= "settings"); W.frame:Hide()
    Copperline_OnAddonCompartmentClick("Copperline", "RightButton"); eq(W.page, "settings"); W:SetPage("home"); SlashCmdList.COPPERLINE("Options"); eq(W.page, "settings")
    SlashCmdList.COPPERLINE("minimap"); assert(not CopperlineMinimapButton:IsShown() and not row("minimap").check:GetChecked()); W.search:SetText("black lotus"); W.search:Run("OnEnterPressed"); eq(W.page, "list"); eq(W.selected, LOTUS)
end
---------------------------------------------------------------------------
-- Export and import
---------------------------------------------------------------------------
local X = CL.Share
local function runsOf(n) -- all the shapes a saved run can have
    local a = saved("Felwood", 1800, { [DREAM] = 30, [LOTUS] = 2 }, { coins = 412, kind = "mining" }); a.at, a.from = 1797000000, 1796990000; a.items[1].worth = 1234.56
    local b = saved("Azshara", 700, { [ARC] = 1 }); b.at = 1797100000; b.items[1].from = "vendor"; b.legs["Der Verwüster's | Hügel"] = { secs = 100, coins = 5, got = {} }; b.legs["X"] = { secs = 90, coins = 0, got = { [DREAM] = 4, [ARC] = 1 } }
    return { b, a, { at = 1796000000, secs = 700, made = 5000, zone = "Azshara", got = { [DREAM] = 3 } }, { at = 1795000000, secs = 61, made = 77, coins = 77, zone = "Felwood", items = {}, legs = { Felwood = { secs = 61, coins = 77, got = {} } } } }
end
local function empty() CL.db.watch, CL.db.prices, CL.db.tracker.runs, CL.db.tracker.items, CL.db.tracker.ignore = {}, {}, {}, {}, {} end
local function same(a, b, at)
    if type(a) ~= "table" then return (type(a) == "number" and math.abs(a - b) <= 0.5) or eq(a, b, at) end
    for k, v in pairs(a) do assert(b[k] ~= nil, (at or "") .. "." .. tostring(k) .. " is missing"); same(v, b[k], (at or "") .. "." .. tostring(k)) end
    for k in pairs(b) do assert(a[k] ~= nil, (at or "") .. "." .. tostring(k) .. " is extra") end
end
function T.share_everything_arrives()
    D.Watch(DREAM); D.Watch(ARC); D.Watch(LOTUS); D.Unwatch(ARC); CL.db.prices["EU_PvP:A"][DREAM][20000] = 5; CL.db.prices["EU_PvP:H"] = { [ARC] = { [20500] = 999999999 } }
    K:Add(LOTUS); CL.db.tracker.ignore[ARC] = true; CL.db.tracker.runs = runsOf()
    local watch, prices, runs = CL.db.watch, CL.db.prices, CL.db.tracker.runs; local code = X:Write(); assert(not code:find("[^%w]"), "only letters and digits")
    empty(); local data = X:Read("  " .. code:gsub("(" .. ("."):rep(70) .. ")", "%1\n") .. "\n"); local n = X:Merge(data, true); eq(#CL.db.watch, 0, "only counting"); eq(n.watch, 2); eq(n.runs, 4)
    same(n, X:Merge(data)); same(watch, CL.db.watch); same(prices, CL.db.prices); same(runs, CL.db.tracker.runs, "runs"); eq(CL.db.tracker.ignore[ARC], true); eq(CL.db.tracker.items[1].id, LOTUS)
    n = X:Merge(X:Read(code)); eq(n.watch + n.days + n.runs, 0, "twice adds nothing"); eq(#CL.db.tracker.runs, 4)
end
function T.share_only_adds()
    D.Watch(DREAM); D.Watch(LOTUS); CL.db.tracker.runs = runsOf(); local code = X:Write()
    empty(); D.Watch(ARC); D.Watch(LOTUS); local last = D.Series(LOTUS)[1][1]; CL.db.prices["EU_PvP:A"][LOTUS][last] = 42; CL.db.tracker.runs = { runsOf()[2], saved("Felwood", 900, { [DREAM] = 1 }) }; CL.db.tracker.runs[1].kind = "herbs"; CL.db.tracker.runs[2].at = 1797050000
    local n = X:Merge(X:Read(code)); eq(n.watch, 1); eq(n.runs, 3); eq(CL.db.watch[1].id, ARC); eq(CL.db.watch[3].id, DREAM); eq(CL.db.prices["EU_PvP:A"][LOTUS][last], 42, "yours wins"); eq(#CL.db.tracker.runs, 5)
    for i = 2, 5 do assert(CL.db.tracker.runs[i].at < CL.db.tracker.runs[i - 1].at, "newest first") end; eq(CL.db.tracker.runs[3].kind, "herbs", "yours wins")
    K.MAX_RUNS = 3; X:Merge({ watch = {}, prices = {}, items = {}, ignore = {}, runs = { { at = 5, secs = 5, made = 5, zone = "A", items = {} } } }); eq(#CL.db.tracker.runs, 3); K.MAX_RUNS = 300
end
function T.share_bad_codes()
    D.Watch(DREAM); local code = X:Write()
    for text, why in pairs({ ["hello"] = "other", [""] = "other", ["CPL2abcZ1"] = "newer", ["CPL1"] = "part", [code:sub(1, -20)] = "part", [code:sub(1, 40) .. code:sub(42)] = "part" }) do eq(select(2, X:Read(text)), why, text:sub(1, 20)) end
    local function seal(body) local h = 7; for i = 1, #body do h = (h * 31 + body:byte(i)) % 2147483647 end; return "CPL1" .. body .. "Z" .. CL36(h) end
    for _, body in ipairs({ "", "ZZZZZ", "abcY!!ZggXaWbWZZZZXXXX", "ZZZZ41Y4ZaXbXcXdXeX1X1XaVbZ", "0Zz6XWWWZ0Z0ZzzZ1X1X1X1X1X9" }) do local data = X:Read(seal(body)); assert(data, body); X:Merge(data); W:Show("almanac"); W:Show("tracker") end
end
function T.share_page()
    D.Watch(DREAM); CL.db.tracker.runs = runsOf(); Mock.Flush(); W:Show("settings"); SlashCmdList.COPPERLINE("export"); local f, e = X.frame, X.edit
    assert(f:IsShown() and e.focus and e.marked); local code = e:GetText(); eq(code, X:Write()); eq(f.result:GetText():match("^1 watched item, %d+ prices and 4 runs, and") ~= nil, true, f.result:GetText()); assert(not f.go:IsShown())
    e.text = "x"; e:Run("OnTextChanged", true); eq(e:GetText(), code, "typing doesn't change it"); f.back.scripts.OnClick(); assert(not f:IsShown())
    empty(); SlashCmdList.COPPERLINE("import"); eq(e:GetText(), "")
    local function paste(s, fits) for c in s:gmatch(".") do e:Run("OnChar", c) end; e.text = s:sub(1, fits or #s); e:Run("OnUpdate"); eq(e.scripts.OnUpdate, nil) end
    paste("nonsense"); assert(f.result:GetText():find("isn't a Copperline code")); assert(not f.go:IsShown())
    paste(code:sub(1, 99)); assert(f.result:GetText():find("Part of the code")); paste(code, 60); assert(f.result:GetText():find("^New for this computer: 1 watched item, %d+ prices and 4 runs%.")); eq(#CL.db.watch, 0, "not yet")
    f.go:Run("OnClick"); assert(not f:IsShown()); eq(#CL.db.watch, 1); eq(#CL.db.tracker.runs, 4); assert(Mock.prints[#Mock.prints]:find("Added 1 watched item")); eq(E.runs:GetText(), "Tracker: 4 runs, 54:21 in all")
    X:Show("import"); paste(code); assert(f.result:GetText():find("Nothing new")); assert(not f.go:IsShown())
end
---------------------------------------------------------------------------
-- Pause when away
---------------------------------------------------------------------------
local function away(on) Mock.afk = on; Mock.Fire("PLAYER_FLAGS_CHANGED", "player") end
function T.away_pauses_and_carries_on()
    begin(); K:Toggle(); Mock.Fire("PLAYER_STARTED_MOVING"); walk(600); bag({ DREAM, 2 }); Mock.Fire("PLAYER_STOPPED_MOVING"); walk(300); away(true)
    local run = K:Run(); eq(run.state, "paused"); eq(run.secs, 600, "the 5 minutes before don't count"); eq(run.legs.Felwood.secs, 600); eq(K.box.state:GetText(), "away"); eq(K.box.go.fs:GetText(), "Resume")
    Mock.now = Mock.now + 5000; away(false); eq(run.state, "running"); eq(run.away, nil); walk(100); eq(K:Elapsed(run), 700); eq(run.legs.Felwood.secs, 700); eq(K.box.state:GetText(), "running")
end
function T.away_takes_off_only_the_time_standing_still()
    begin(); K:Toggle(); walk(100); Mock.Fire("PLAYER_STARTED_MOVING"); walk(100); Mock.Fire("PLAYER_STOPPED_MOVING"); walk(20); bag({ DREAM, 1 }); walk(30); away(true); eq(K:Run().secs, 220, "you found something 30 seconds ago")
end
function T.away_leaves_your_own_choices_alone()
    begin(); K:Toggle(); walk(60); K:Toggle(); away(true); away(false); eq(K:Run().state, "paused", "you paused it yourself")
    K:Toggle(); away(true); K:Toggle(); eq(K:Run().state, "running"); away(false); eq(K:Run().state, "running"); Mock.Fire("PLAYER_FLAGS_CHANGED", "party1"); CL.Set("away", false); away(true); eq(K:Run().state, "running", "turned off")
    CL.Set("away", true); away(true); K:Stop(); away(false); eq(K:Run(), nil)
end
function T.away_when_logged_out() begin(); K:Toggle(); walk(100); away(true); Mock.Fire("PLAYER_LOGOUT"); Mock.now = Mock.now + 60; Mock.afk = false; K:Start(); eq(K:Run().state, "paused"); eq(K:Run().away, nil); away(false); eq(K:Run().state, "paused") end
---------------------------------------------------------------------------
-- New prices from Goldwright show at once
---------------------------------------------------------------------------
local function search(id, price, min, units) -- as Goldwright saves a search, then the game's event
    GoldwrightScans = GoldwrightScans or {}; GoldwrightScans.searches = GoldwrightScans.searches or {}; local all = GoldwrightScans.searches; all["EU_PvP:A"] = all["EU_PvP:A"] or {}
    all["EU_PvP:A"][id] = CL36(Mock.now) .. "," .. CL36(price) .. "," .. CL36(min) .. "," .. CL36(units)
    Mock.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", id); Mock.Flush()
end
function T.live_search_shows_everywhere()
    fresh(); D.Watch(DREAM); Mock.Flush(); W:Show("list"); local n = #D.Series(DREAM); Mock.now = Mock.now + 3600; search(DREAM, 9000, 8800, 500)
    local row, money = W.rows[1], CL.Money(9000); eq(row.price:GetText(), money, "the open window"); eq(CL.Widget.frames.charts.items[1].price:GetText(), money); eq(W.detail.price:GetText(), money); eq(W.detail.stats[4]:GetText(), CL.Money(8800), "cheapest now")
    local s = D.Series(DREAM); eq(#s, n, "the same day"); eq(s[n][2], 9000, "the end of the chart too, though the pack has a price for today"); eq(row.change:GetText(), CL.Percent(9000 / s[1][2] - 1)); eq(D.Signal(DREAM).level, "high")
    Mock.now = Mock.now + 60; search(DREAM, 1000, 1000, 500); eq(row.price:GetText(), CL.Money(1000)); eq(D.Series(DREAM)[n][2], 1000)
    local pack = GoldwrightData.EU_PvP; pack.snapshotAt = Mock.now + 100; D.Record(DREAM); assert(D.Series(DREAM)[n][2] ~= 1000, "a newer pack has the whole day")
end
function T.live_search_sorts_the_item_again()
    fresh(); Mock.Flush(); home(); local scan = D.Scan(); local checked, highs = scan.checked, #scan.high; local id = scan.high[1].id; local avg = scan.high[1].avg
    search(id, math.floor(avg), 5, 5); eq(D.Scan(), scan, "not everything again"); eq(#scan.high, highs - 1); eq(scan.checked, checked); assert(O.movers[1].hit.id ~= id or O.movers[1].hit.price == math.floor(avg))
    search(id, math.floor(avg * 0.5), 5, 5); eq(scan.checked, checked); local found; for _, hit in ipairs(scan.low) do if hit.id == id then found = hit end end; assert(found); for i = 2, #scan.low do assert(scan.low[i].gold <= scan.low[i - 1].gold) end
end
function T.live_full_scan_and_quiet_times()
    fresh(); D.Watch(DREAM); Mock.Flush(); W:Show("list"); local n, old = 0, W.Refresh; W.Refresh = function(...) n = n + 1; return old(...) end
    Mock.tick(); Mock.tick(); eq(n, 0, "nothing new, nothing done"); Mock.Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 99999 }); Mock.Flush(); eq(n, 0, "an item nobody knows")
    GoldwrightScans = { lastDataAt = Mock.now, houses = { ["EU_PvP:A"] = { at = Mock.now, items = { [DREAM] = CL36(7000) .. "," .. CL36(6900) .. ",9" } } } }; Mock.tick(); eq(n, 1); eq(W.rows[1].price:GetText(), CL.Money(7000)); Mock.tick(); eq(n, 1)
end
function T.live_run_uses_the_new_price()
    fresh(); Mock.bag = {}; Mock.Flush(); K:Toggle(); bag({ DREAM, 10 }); Mock.now = Mock.now + 5; search(DREAM, 9000, 9000, 5); eq(K.box.made:GetText(), CL.Money(85500))
end
---------------------------------------------------------------------------
-- Sales
---------------------------------------------------------------------------
local V = CL.Sales
local function log(...) -- { days ago, kind, item, qty, money, house key }
    local out = {}; for i, e in ipairs({ ... }) do
        local t, cut = Mock.now - e[1] * 86400, e[2]:lower() == "s" and math.floor(e[5] * 0.05) or 0; out[i] = table.concat({ e[2], t, e[4], e[5], cut, "A", "Lucy", e[3], e[6] or "EU_PvP:A" }, "^") end
    GoldwrightDB = { ledger = { packed = out } }; V.events = nil
end
local CRYSTAL, BAR = "Arcane Crystal", "Arcanite Bar"
function T.sales_adds_up()
    log({ 40, "s", "Dreamfoil", 5, 90000 }, { 3, "s", "Dreamfoil", 10, 40000 }, { 2, "s", "Dreamfoil", 10, 60000 }, { 2, "b", "Black Lotus", 2, 100000 }, { 1, "e", "Dreamfoil (3)", 3, 0 }, { 1, "S", BAR, 1, 200000 }, { 1, "s", "Dreamfoil", 1, 9e6, "EU_PvP:H" })
    local s = V:Sum(30); near(s.earned, 285000); eq(s.spent, 100000); eq(s.sales, 3); eq(#s.items, 3); local d = s.items[1]; eq(d.item, "Dreamfoil"); eq(d.id, DREAM); eq(d.sold, 20); eq(d.unsold, 3, "the stack size isn't part of the name"); near(d.earned, 95000)
    near(V:Sum(90).earned, 285000 + 85500); eq(V:Sum(1).sales, 1); local n = 0; for _, day in pairs(s.byDay) do n = n + day.earned - day.spent end; near(n, 185000)
end
function T.sales_reads_goldwrights_open_record()
    log({ 3, "s", "Dreamfoil", 10, 40000 }); near(V:Sum(30).earned, 38000); local l = GoldwrightDB.ledger; l.events, l.packed = { { t = Mock.now - 9, kind = "sold", item = "Dreamfoil", qty = 1, money = 1000, cut = 50, hk = "EU_PvP:A" }, { t = Mock.now, kind = "bought", item = "x", qty = 1, money = 5 } }, nil
    near(V:Sum(30).earned, 950); eq(V:Sum(30).spent, 5); table.insert(l.events, { t = Mock.now, kind = "sold", item = "Dreamfoil", qty = 1, money = 1000, cut = 50 }); near(V:Sum(30).earned, 1900, "a new one")
    GoldwrightDB = { ledger = { packed = { "nonsense", "s^1^2", 5, "z^1^1^1^1^A^^x^" } } }; eq(#V:Events(), 0); GoldwrightDB = nil; eq(#V:Events(), 0); eq(V:Count(), 0)
end
function T.sales_against_the_market()
    fresh(); local p = {}; for _, x in ipairs(D.Series(DREAM)) do p[x[1]] = x[2] end; local t = D.DayOf(Mock.now - 5 * 86400); local fair = (p[t] + p[t - 1]) / 2
    log({ 5, "s", "Dreamfoil", 10, math.floor(fair * 10 * 0.8) }, { 5, "s", "Something Unknown", 1, 500 }); local s = V:Sum(30); assert(math.abs(s.against + 0.2) < 0.001, s.against); eq(s.items[2].against, nil)
end
function T.sales_holdings()
    log({ 9, "b", "Dreamfoil", 10, 10000 }, { 8, "b", "Dreamfoil", 10, 20000 }, { 7, "s", "Dreamfoil", 15, 60000 }, { 6, "b", CRYSTAL, 1, 70000 }, { 30, "s", CRYSTAL, 4, 9000 })
    local held, flips = V:Holdings(); eq(#held, 2); eq(held[1].item, CRYSTAL); eq(held[1].n, 1, "a sale before you bought it was something you found"); local d = held[2]; eq(d.n, 5); eq(d.paid, 10000); near(d.even, 2000 / 0.95); near(d.profit, D.Latest(DREAM).price * 0.95 * 5 - 10000)
    eq(#flips, 1); eq(flips[1].n, 15); near(flips[1].profit, 57000 - 10000 - 10000, "the first ones first"); near(V:Sum(30).items[1].profit + V:Sum(30).items[2].profit, 37000)
    V:Close("Dreamfoil"); eq(#V:Holdings(), 1); Mock.now = Mock.now + 86400; log({ 0, "b", "Dreamfoil", 1, 500 }, { 9, "b", "Dreamfoil", 9, 9 }); eq(#V:Holdings(), 1); eq(V:Holdings()[1].n, 1, "back when you buy more")
end
function T.sales_materials_of_transmutes()
    log({ 9, "b", CRYSTAL, 2, 200000 }, { 9, "b", "Thorium Bar", 5, 5000 }, { 8, "b", "Felcloth", 5, 50000 }, { 5, "s", BAR, 1, 240000 }, { 4, "s", "Mooncloth", 1, 400000 }, { 3, "s", "Dreamfoil", 1, 100 })
    local held, flips = V:Holdings(); local n = {}; for _, w in ipairs(held) do n[w.item] = w.n end; eq(n[CRYSTAL], 1); eq(n["Thorium Bar"], 4); eq(n.Felcloth, 3); eq(#flips, 2); near(flips[1].profit, 228000 - 101000); near(flips[2].profit, 380000 - 20000)
    log({ 5, "s", BAR, 2, 480000 }); eq(#select(2, V:Holdings()), 0, "nothing bought: all of it is earned")
    log({ 9, "b", BAR, 1, 100000 }, { 9, "b", CRYSTAL, 1, 70000 }, { 5, "s", BAR, 1, 240000 }); eq(#V:Holdings(), 1, "it was the bar you bought"); eq(V:Holdings()[1].item, CRYSTAL)
end
function T.sales_page()
    GoldwrightDB = nil; SlashCmdList.COPPERLINE("sales"); eq(W.page, "sales"); assert(V.page:IsShown() and not W.list:IsShown()); assert(V.left.msg:GetText():find("open your mailbox")); assert(V.right.msg:IsShown())
    log({ 3, "s", "Dreamfoil", 10, 40000 }, { 2, "s", BAR, 1, 250000 }, { 2, "b", "Black Lotus", 2, 100000 }, { 2, "b", "Black Diamond of the Boar", 1, 90000 }, { 1, "e", "Dreamfoil", 3, 0 }); W:Refresh()
    local l, r = V.left, V.right; eq(l.rows[1].entry.item, BAR); eq(V.top.earned:GetText(), CL.Money(38000 + 237500)); eq(V.top.made:GetText(), CL.Money(275500 - 190000)); assert(not l.rows[3]:IsShown()); eq(r.rows[1].entry.item, "Black Lotus"); eq(r.rows[2].now:GetText(), "-")
    for _, row in ipairs({ l.rows[1], l.rows[2], r.rows[1], r.rows[2] }) do row:Run("OnEnter") end; l.heads.sold:Run("OnClick"); eq(l.rows[1].entry.item, "Dreamfoil"); l.heads.against:Run("OnEnter"); l.heads.against:Run("OnClick"); l.heads.each:Run("OnClick"); eq(l.rows[1].entry.item, BAR)
    eq(#V.top.bars, 30); V.top.bars[30]:Run("OnEnter"); V.top.periods[1]:Run("OnClick"); eq(CL.db.sales.days, 7); assert(V.top.bars[7]:IsShown() and not V.top.bars[8]:IsShown()); V.top.periods[3]:Run("OnClick"); eq(#V.top.bars, 90)
    r.rows[2]:Run("OnClick"); eq(W.page, "sales", "nothing to show for it"); r.rows[2].x:Run("OnClick"); assert(r.rows[2]:IsShown()); r.rows[2].x:Run("OnClick"); assert(not r.rows[2]:IsShown()); r.rows[1]:Run("OnClick"); eq(W.page, "list"); eq(W.selected, LOTUS)
    W:SetPage("sales"); W.search:SetText("dreamfoil"); W.search:Run("OnEnterPressed"); eq(W.page, "list"); eq(#CL.db.watch, 0, "just looking")
    log({ 2, "b", "Black Lotus", 1, 900000 }); W:SetPage("sales"); assert(V.top.made:GetText():find("^%-")); Mock.Flush(); local n = V:Count(); table.insert(GoldwrightDB.ledger.packed, GoldwrightDB.ledger.packed[1]); Mock.tick(); eq(r.rows[1].entry.n, 2, "new mail shows by itself")
end
---------------------------------------------------------------------------
-- Cooldowns
---------------------------------------------------------------------------
local Q, P = CL.Cooldowns, CL.Plan
local CRYS, THOR, FELC, MOON, EARTH, LIFE = 12363, 12359, 14256, 14342, 7076, 12803
local BARS, CLOTH, ETOL = 17187, 18560, 17566
local function said(what) local n = 0; for _, m in ipairs(Mock.prints) do if m:find(what, 1, true) then n = n + 1 end end; return n end
local function clean() Mock.Flush(); CL.db.cooldowns, Mock.prints, Mock.spells, Mock.cool, Mock.sounds, Mock.bag = {}, {}, nil, nil, 0, {}; Q.told = {}; PlaySound = function() Mock.sounds = Mock.sounds + 1 end; Mock.Fire("BAG_UPDATE_DELAYED") end
local function cast(spell, unit) Mock.Fire("UNIT_SPELLCAST_SUCCEEDED", unit or "player", "x", spell); Mock.Flush() end
function T.cooldown_from_a_cast()
    clean(); cast(BARS, "party1"); cast(12345); eq(#Q:List(), 0); cast(BARS); local c = Q:List()[1]; eq(#Q:List(), 1); eq(c.char, "Lucy"); eq(c.left, 47 * 3600); eq(c.craft.makes, ARC); assert(c.mine)
    Mock.now = Mock.now + 46 * 3600; eq(Q:Text(Q:List()[1].left), "1 h"); Mock.tick(); eq(said("ready to make"), 0); Mock.now = Mock.now + 3600; Mock.tick(); Mock.tick(); eq(said("Arcanite Bar is ready to make"), 1, "once"); eq(said("You still need"), 1); eq(Mock.sounds, 1); assert(CL.button.dot:IsShown())
    cast(BARS); assert(not CL.button.dot:IsShown()); eq(Q:List()[1].left, 47 * 3600); Mock.now = Mock.now + 48 * 3600; Mock.tick(); eq(said("Arcanite Bar is ready to make"), 2)
end
function T.cooldown_game_knows_better()
    clean(); Mock.cool = { [BARS] = 80000 }; cast(BARS); near(Q:List()[1].left / 80000, 1); Mock.spells = { [CLOTH] = true, [BARS] = true }; Mock.cool = { [CLOTH] = 5, [BARS] = 7200 }; Q:Ask()
    local l = Q:List(); eq(#l, 2); eq(l[1].kind, "mooncloth"); eq(l[1].left, 0, "a short one is only the pause after any spell"); assert(l[1].unseen); eq(l[2].left <= 7200 and l[2].left > 7190, true)
    local old = C_Spell.GetSpellCooldown; C_Spell.GetSpellCooldown = function() return { startTime = GetTime() - 1000 + 2 ^ 32 / 1000, duration = 50000 } end; Q:Ask(); assert(math.abs(Q:List()[1].left - 49000) < 5, "begun before the computer started")
    C_Spell.GetSpellCooldown = function() error("secret") end; Q:Ask(); C_Spell.GetSpellCooldown = function() return nil end; Q:Ask(); C_Spell.GetSpellCooldown = old
end
function T.cooldown_from_the_profession_window()
    clean(); C_TradeSkillUI = { GetRecipeInfo = function(id) return { learned = id == ETOL } end, GetRecipeCooldown = function(id) return id == ETOL and 3600 or nil end }
    for _ = 1, 5 do Mock.Fire("TRADE_SKILL_LIST_UPDATE") end; eq(#Q:List(), 0); Mock.Flush(); eq(#Q:List(), 1); eq(Q:List()[1].left, 3600); eq(Q:List()[1].spell, ETOL)
    C_TradeSkillUI = { GetRecipeInfo = function() error("no") end }; Q:Ask(); C_TradeSkillUI = nil; Q:Ask(); eq(#Q:List(), 1)
end
function T.cooldown_one_for_all_transmutes()
    fresh(); clean(); Q:Learn(BARS); Q:Learn(ETOL); Q:Learn(17562); eq(#Q:List(), 1); local pays, best, most = {}, nil, -1e9
    for _, s in ipairs({ BARS, ETOL, 17562 }) do local v = Q:Profit(s) / Q.CRAFTS[s].hours; if v > most then best, most = s, v end end; eq(Q:List()[1].spell, best); cast(ETOL); eq(Q:List()[1].left, 23 * 3600)
    near(Q:Profit(BARS), D.Latest(ARC).price * 0.95 - D.Latest(CRYS).price - D.Latest(THOR).price); near(Q:Profit(CLOTH), D.Latest(MOON).price * 0.95 - 2 * D.Latest(FELC).price); for id in pairs(Q.CRAFTS) do Q:Learn(id) end; eq(#Q:List(), 3)
end
function T.cooldown_other_characters()
    fresh(); clean(); Q:Learn(BARS); Mock.player = "Ito"; Q:Learn(CLOTH); Q:Used(CLOTH, 5000); Q:Greet(); eq(said("Ready to make: Arcanite Bar on Lucy."), 1); eq(said("Mooncloth is ready in 1 h 24 min. You still need 2 Felcloth ("), 1); eq(said("Arcane Crystal"), 0, "only for who you play")
    Mock.tick(); assert(not CL.button.dot:IsShown(), "nothing to do for this one"); Mock.bag = { { FELC, 2 } }; eq(Q:Need(CLOTH), nil); Mock.now = Mock.now + 5000; Mock.tick(); eq(said("Mooncloth is ready to make."), 1); assert(CL.button.dot:IsShown())
    Mock.prints = {}; Mock.sounds = 0; CL.Set("remind", false); Q:Greet(); Q.told = {}; Mock.tick(); eq(#Mock.prints, 0); eq(Mock.sounds, 0); assert(not CL.button.dot:IsShown()); CL.Set("remind", true); Mock.player = nil
end
function T.cooldown_words() eq(Q:Text(0), "ready"); eq(Q:Text(1), "1 min"); eq(Q:Text(3600), "1 h"); eq(Q:Text(3601), "1 h 01 min"); eq(Q:Text(71.5 * 3600), "71 h 30 min"); eq(Q:Text(95 * 3600), "4 days") end
function T.cooldown_export()
    clean(); cast(BARS); Q:Learn(ETOL); Mock.player = "Älva"; Q:Used(CLOTH, 900); Mock.player = nil; local all, code = CL.db.cooldowns, X:Write(); assert(not code:find("[^%w]")); CL.db.cooldowns = {}; X:Merge(X:Read(code), true); eq(next(CL.db.cooldowns), nil); X:Merge(X:Read(code)); same(all, CL.db.cooldowns)
    CL.db.cooldowns.Lucy.transmute.ready = CL.db.cooldowns.Lucy.transmute.ready + 50; local r = CL.db.cooldowns.Lucy.transmute.ready; X:Merge(X:Read(code)); eq(CL.db.cooldowns.Lucy.transmute.ready, r, "the later one")
end
---------------------------------------------------------------------------
-- Plan
---------------------------------------------------------------------------
local function planned(id) for _, w in ipairs((P:Bags())) do if w.id == id then return w end end end
local function level(id, what) local old = D.Signal; D.Signal = function(i) if i == id then return { level = what, dev = what == "high" and 0.5 or -0.4, avg = 1, price = 1 } end return old(i) end; return function() D.Signal = old end end
local function plain(s) return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
function T.plan_what_to_do()
    fresh(); clean(); local HERB, BAD = 8846, 33333333; Mock.vendor = { [BAD] = 700, [33333334] = 1 }; bag({ DREAM, 20 }, { DREAM, 5 }, { HERB, 4 }, { BAD, 3 }, { LOTUS, 1, true }, { 33333334, 2 })
    local back = level(HERB, nil); local list, sum = P:Bags(); local w = planned(DREAM); eq(w.action, "list"); eq(w.n, 25); eq(w.price, D.Latest(DREAM).min or D.Latest(DREAM).price); near(w.worth, w.price * 0.95 * 25); eq(planned(LOTUS), nil, "bound"); eq(list[#list].action, "vendor"); eq(list[#list].worth >= 2100, true)
    near(sum, planned(DREAM).worth + planned(HERB).worth); back(); back = level(DREAM, "high"); eq(planned(DREAM).action, "high"); eq(P:Bags()[1].id, DREAM); back(); back = level(DREAM, "low"); eq(planned(DREAM).action, "list", "waiting does not pay"); near(select(2, P:Bags()), sum); W:Show("plan"); for _, r in ipairs(P.left.rows) do if r:IsShown() then r:Run("OnEnter") end end; back()
end
function T.plan_unproven_sales()
    fresh(); clean(); local gear; for id, e in pairs(GoldwrightData.EU_PvP.items) do if type(id) == "number" and e.A and not D.Proven(id) and (D.SoldPerDay(id) or 0) > 30 and D.Latest(id) then gear = id break end end
    assert(gear and D.Proven(DREAM) and not D.Proven(5e8)); bag({ gear, 1 }, { DREAM, 1 }); eq(planned(gear).action, "try"); near(select(2, P:Bags()), planned(DREAM).worth)
end
function T.plan_keeps_materials()
    fresh(); clean(); assert(Q:Profit(BARS) > 0); bag({ CRYS, 3 }); eq(planned(CRYS).action ~= "keep", true, "nobody makes it"); Q:Learn(BARS); Mock.player = "Ito"; Q:Learn(BARS); Mock.player = nil
    local keep, sell; for _, w in ipairs((P:Bags())) do if w.id == CRYS then if w.action == "keep" then keep = w else sell = w end end end; eq(keep.n, 2, "one for each"); eq(sell.n, 1); local buy = P:Bags()[1]; eq(buy.action, "buy"); eq(buy.id, THOR); eq(buy.n, 1); near(buy.profit, Q:Profit(BARS))
    Q:Used(BARS); eq(P:Bags()[1].action ~= "buy", true, "two days left"); Q:Used(BARS, 3600); eq(P:Bags()[1].action, "buy"); local old = Q.Profit; Q.Profit = function() return -5, 1 end; for _, w in ipairs((P:Bags())) do assert(w.action ~= "buy" and w.action ~= "keep", "not when it loses money") end; Q.Profit = old
end
local function scan(items, at) GoldwrightScans = { houses = { ["EU_PvP:A"] = { at = at or Mock.now, items = items } } } end
local function line36(...) local t = {}; for i = 1, select("#", ...) do local v = select(i, ...); t[i] = v and CL36(v) or "" end; return table.concat(t, ",") end
local function wait_for() for _ = 1, 60 do Mock.Flush() end end
function T.plan_bargains()
    fresh(); clean(); P.appraised, P.finds, P.queue = nil, nil, nil; Mock.vendor = { [101] = 5000, [102] = 5000, [103] = 5000, [DREAM] = 100 }
    scan({ [101] = line36(4000, 4000, 3), [102] = line36(9000, 9000, 9, 2000, 4), [103] = line36(5000, 5000, 1), ["104:7"] = line36(1, 1, 1), [DREAM] = line36(9000, 9000, 500, 3000, 10), [LOTUS] = line36(200000, 200000, 5, 199000, 1), [105] = line36(5, 5, 5) })
    P:Appraise(); wait_for(); local f = P:Finds(); eq(#f, 3); eq(f[1].id, DREAM); near(f[1].gain, (9000 * 0.95 - 3000) * 10); eq(f[1].vendor, nil); eq(f[2].id, 102); eq(f[2].gain, 12000); assert(f[2].vendor); eq(f[3].id, 101); eq(f[3].gain, 1000); eq(f[3].n, nil, "only the first is sure")
    eq(P:Finds(), f, "not worked out again"); Mock.now = Mock.now + 60; GoldwrightScans.searches = { ["EU_PvP:A"] = { [102] = CL36(Mock.now) .. "," .. line36(9000, 9000, 9) } }; P:Look(); eq(#P:Finds(), 2, "gone when you searched"); GoldwrightScans = nil; eq(#P:Finds(), 0)
end
function T.plan_asks_vendors_gently()
    fresh(); clean(); P.appraised, P.finds, P.queue = nil, nil, nil; local items, asked, old = {}, 0, C_Item.GetItemInfo; for i = 1, 130 do items[600000 + i] = line36(10, 10, 1) end; scan(items); C_Item.GetItemInfo = function(...) asked = asked + 1; return old(...) end
    P:Appraise(); eq(asked, 25, "a few at a time"); P:Appraise(); eq(asked, 25); wait_for(); eq(asked, 260, "once more for what the game didn't know"); eq(P.queue, nil); P:Appraise(); wait_for(); eq(asked, 260, "once for a scan"); C_Item.GetItemInfo = old
end
function T.plan_page()
    fresh(); clean(); SlashCmdList.COPPERLINE("plan"); eq(W.page, "plan"); assert(P.page:IsShown() and P.top.msg:IsShown()); assert(P.left.msg:GetText():find("Nothing to sell")); assert(P.right.msg:GetText():find("full scan"))
    P.appraised, P.queue = nil, nil; Mock.vendor = { [101] = 5000, [33333333] = 5 }; scan({ [101] = line36(4000, 4000, 3) }); Q:Learn(BARS); Q:Used(CLOTH); local many = { { DREAM, 5 }, { CRYS, 1 }, { 33333333, 1 }, { 8846, 2 }, { 13465, 2 }, { 13464, 2 }, { 8838, 2 }, { 3820, 2 }, { 2447, 2 }, { 765, 2 }, { 785, 2 }, { 2450, 2 } }
    Mock.bag = many; Mock.Fire("BAG_UPDATE_DELAYED"); W:Refresh(); wait_for(); eq(P.top.cells[1].when:GetText(), "Ready"); eq(P.top.cells[2].when:GetText(), "4 days"); assert(not P.top.cells[3]:IsShown()); eq(P.left.rows[1].tag:GetText(), "Buy"); eq(P.right.rows[1].entry.id, 101); eq(plain(P.right.rows[1].gain:GetText()), "+10s")
    assert(#P.bags > P.ROWS); P.left:Run("OnMouseWheel", -1); eq(P.left.offset, math.min(2, #P.bags - P.ROWS)); P.left:Run("OnMouseWheel", -9); eq(P.left.rows[P.ROWS].entry.action, "vendor"); for _, r in ipairs(P.left.rows) do r:Run("OnEnter"); r:Run("OnLeave") end; P.left:Run("OnMouseWheel", 9); for _, r in ipairs(P.left.rows) do r:Run("OnEnter") end
    P.right:Run("OnMouseWheel", -1); eq(P.right.offset, 0); P.right.rows[1]:Run("OnEnter"); for i = 1, 2 do P.top.cells[i]:Run("OnEnter"); P.top.cells[i]:Run("OnLeave") end; CL.button:Run("OnEnter")
    local x = P.top.cells[2].x; x:Run("OnClick"); eq(#Q:List(), 2); x:Run("OnClick"); eq(#Q:List(), 1); W.search:SetText("dreamfoil"); W.search:Run("OnEnterPressed"); eq(W.page, "list"); eq(#CL.db.watch, 0, "just looking"); W:SetPage("plan"); P.top.cells[1]:Run("OnClick"); eq(W.selected, ARC)
end
function T.plan_leave_things_out()
    fresh(); clean(); CL.db.plan.skip = {}; Mock.vendor = { [33333333] = 500, [33333334] = 900 }; W:Show("plan"); bag({ DREAM, 5 }, { LOTUS, 1 }, { 33333333, 1 }, { 33333334, 1 }); local l = P.left; assert(not l.back:IsShown()); eq(#P.bags, 3); local sum = P.sum
    local lotus; for _, r in ipairs(l.rows) do if r:IsShown() and r.entry.id == LOTUS then lotus = r end end; lotus:Run("OnClick", "RightButton"); eq(planned(LOTUS), nil); eq(#P.bags, 2); assert(P.sum < sum and l.back:IsShown()); assert(l.back.label:GetText():find("^1 left out"))
    eq(l.rows[2].entry.action, "vendor"); l.rows[2]:Run("OnEnter"); l.rows[2]:Run("OnClick", "LeftButton"); eq(#P.bags, 3); eq(l.rows[2].entry.id, 33333334); eq(l.rows[2].tag:GetText(), "Vendor"); l.rows[2]:Run("OnEnter"); l.rows[3]:Run("OnClick", "RightButton"); eq(#P.bags, 2); eq(P.skipped, 2)
    l.back:Run("OnClick"); eq(P.skipped, 0); eq(#P.bags, 4); near(P.sum, sum); P.apart = nil; Mock.Fire("AUCTION_HOUSE_SHOW"); P.box.rows[1]:Run("OnClick", "RightButton"); eq(P.skipped, 1); CL.db.plan.skip = {}; Mock.Fire("AUCTION_HOUSE_CLOSED")
    clean(); Q:Learn(BARS); eq(P:Bags()[1].action, "buy"); CL.db.plan.skip = { [CRYS] = true, [THOR] = true }; eq(#P:Bags(), 0, "you have another way to get them"); CL.db.plan.skip = {}
end
local DUST, SHARD = 16204, 14344
local function gear(list) -- { [id] = { quality, vendor price } }: gear that gives 3 dust, or a shard one time in four
    Mock.vendor, Mock.quality = {}, {}; for id, g in pairs(list) do Mock.quality[id], Mock.vendor[id] = g[1], g[2] end
    Goldwright = { DisenchantOutcome = function(id) return list[id] and not list[id].never and { { item = DUST, chance = 0.75, min = 2, max = 4 }, { item = SHARD, chance = 0.25, min = 1, max = 1 } } or nil end }
    return (0.75 * 3 * D.Latest(DUST).price + 0.25 * D.Latest(SHARD).price) * 0.95
end
local function greens(n) -- gear that seems to sell, but without proof
    local out = {}; for id, e in pairs(GoldwrightData.EU_PvP.items) do if type(id) == "number" and e.A and not D.Proven(id) and (D.SoldPerDay(id) or 0) > 30 and D.Latest(id) then out[#out + 1] = id end end
    table.sort(out, function(a, b) local x, y = D.Latest(a).min or D.Latest(a).price, D.Latest(b).min or D.Latest(b).price; if x ~= y then return x < y end return a < b end); return out
end
function T.disenchant_green_gear_in_a_run()
    fresh(); clean(); local all = greens(); local G1, G2, B, N = all[#all], all[#all - 1], all[#all - 2], all[#all - 3]; local worth = gear({ [G1] = { 2, 100 }, [G2] = { 2, 9e6 }, [B] = { 3, 100 }, [N] = { 2, 100, never = true } })
    near(select(1, K:Each(G1)), worth); eq(select(2, K:Each(G1)), "disenchant"); eq(K:Each(G2), 9e6); eq(select(2, K:Each(G2)), "vendor"); near(K:Each(B), D.Latest(B).price * 0.95, "blue: as before"); eq(select(2, K:Each(N)), "ah", "can't be disenchanted"); eq(select(2, K:Each(DREAM)), "ah")
    Mock.vendor[DREAM] = 1; Mock.quality[DREAM] = 2; eq(select(2, K:Each(DREAM)), "ah", "green, but not gear"); eq(select(2, K:Each(G1, true)), "disenchant", "old runs too"); near(K:Each(G1, "always"), D.Latest(G1).price * 0.95)
    use("list"); K:Add(G1); eq(select(2, K:Each(G1)), "ah", "you chose it"); K:Remove(G1); use("all"); CL.db.tracker.runs = {}; K:Toggle(); bag({ G1, 2 }); near(made(K:Run()), worth * 2); K:ItemTooltip(UIParent, K:Result(K:Run())[1], K:Run()); Mock.now = Mock.now + 300; K:Stop()
    local run = CL.db.tracker.runs[1]; eq(run.items[1].from, "disenchant"); local list = K:Saved(run, "today"); near(list[1].worth, worth * 2); local code = X:Write(); CL.db.tracker.runs = {}; X:Merge(X:Read(code)); eq(CL.db.tracker.runs[1].items[1].from, "disenchant"); W:Show("tracker"); W:Show("almanac"); W:Show("home")
    Goldwright = nil; Mock.quality[all[1]] = 2; Mock.vendor[all[1]] = 1; eq(K:Disenchant(all[1]), nil, "without Goldwright"); eq(K:Disenchant(987654), nil, "the game doesn't know it yet"); Mock.quality = nil
end
function T.disenchant_in_the_plan()
    fresh(); clean(); CL.db.plan.skip, CL.db.plan.enchanter = {}, nil; local all = greens(); local CHEAP, DEAR, UNSEEN = all[2], all[#all - 4], 44444444; local worth = gear({ [CHEAP] = { 2, 10 }, [DEAR] = { 3, 10 }, [UNSEEN] = { 3, 10 } }); assert((D.Latest(DEAR).min or D.Latest(DEAR).price) > worth * 3)
    bag({ CHEAP, 2 }, { DEAR, 1 }, { UNSEEN, 1 }); assert(planned(CHEAP) == nil or planned(CHEAP).action == "try", "nobody can"); Mock.spells = { [13262] = true }; Mock.Fire("AUCTION_HOUSE_SHOW"); eq(CL.db.plan.enchanter, "Lucy"); eq(planned(CHEAP).action, "disenchant"); near(planned(CHEAP).worth, worth * 2); eq(planned(DEAR).action, "try"); near(planned(DEAR).parts, worth); eq(planned(UNSEEN).action, "disenchant", "not to a vendor")
    eq(select(2, P:Bags()), 0, "not something to list"); Mock.player = "Ito"; W:Show("plan"); for _, r in ipairs(P.left.rows) do if r:IsShown() then r:Run("OnEnter") end end; for _, r in ipairs(P.box.rows) do if r:IsShown() then r:Run("OnEnter") end end; Mock.player = nil
    Mock.vendor[CHEAP] = 9e6; Mock.Fire("BAG_UPDATE_DELAYED"); eq(planned(CHEAP), nil, "a vendor pays more"); Mock.Fire("AUCTION_HOUSE_CLOSED"); Mock.quality, Mock.spells, Goldwright, CL.db.plan.enchanter = nil, nil, nil, nil
end
function T.plan_box_at_the_auction_house()
    fresh(); clean(); Mock.Flush(); Mock.bag = { { DREAM, 5 } }; Mock.Fire("BAG_UPDATE_DELAYED"); assert(not (P.box and P.box:IsShown())); Mock.Fire("AUCTION_HOUSE_SHOW"); local b = P.box; assert(b:IsShown() and b.rows[1]:IsShown() and not b.rows[2]:IsShown()); eq(b.rows[1].entry.id, DREAM); assert(b.foot.one:GetText():find("brings in"))
    bag({ DREAM, 5 }, { LOTUS, 1 }); assert(b.rows[2]:IsShown(), "follows your bags"); b.rows[1]:Run("OnEnter"); Mock.shift = true; b.rows[1]:Run("OnDragStart"); b.rows[1]:Run("OnDragStop"); assert(CL.db.plan.pos); local link; ChatFrameUtil = { InsertLink = function(l) link = l end }; C_Item.GetItemInfo, Mock.keep = function() return "x", "[link]" end, C_Item.GetItemInfo; b.rows[1]:Run("OnClick"); C_Item.GetItemInfo, Mock.keep = Mock.keep, nil; eq(link, "[link]"); Mock.shift = false
    b.rows[1]:Run("OnClick"); eq(W.page, "list"); b.foot:Run("OnClick"); eq(W.page, "plan"); bag(); assert(not b:IsShown(), "nothing to do"); bag({ DREAM, 1 }); assert(b:IsShown()); CL.Set("plan", false); P:Look(); assert(not b:IsShown()); CL.Set("plan", true); P:Look(); assert(b:IsShown()); Mock.Fire("AUCTION_HOUSE_CLOSED"); assert(not b:IsShown()); bag({ DREAM, 2 }); assert(not b:IsShown())
    Mock.now = Mock.now + 3 * 3600; Mock.Fire("AUCTION_HOUSE_SHOW"); assert(b.foot.two:GetText():find("do a scan first")); Mock.Fire("AUCTION_HOUSE_CLOSED")
end
return T
