-- Copperline: the Home page. Large: what an hour in your best zone is worth, day by day. Below it a map of what stands
-- out, what to sell from your bags, the best time to post, and the start of the watchlist.

local _, CL = ...
local D, Chart = CL.Data, CL.Chart
local H = { FARMS = 3, FINDS = 3, WATCH = 5, HIGHS = 7, LOWS = 5, DAYS = 14, MORE = 40, SHARE = 0.25, MUCH = 3, OLD = 2 * 86400 }
CL.Home = H

local DIM, GOLD = CL.DIM, CL.GOLD
local COPPER, GROUND, TILE = { 0.89, 0.60, 0.36 }, { 0.118, 0.082, 0.051 }, { 0.055, 0.042, 0.03, 0.8 }
local function text(parent, font, justify) return CL.Text(parent, font or "GameFontHighlightSmall", justify) end

local function gold(copper) return copper >= 10000 and math.floor(copper / 10000 + 0.5) .. "g" or CL.Money(copper) end
local function shiny(copper) return copper >= 100000 and CL.Number(copper / 10000) .. "|cffffd700g|r" or CL.Money(copper) end

---------------------------------------------------------------------------
-- The suggestion
---------------------------------------------------------------------------

-- The zones of the Almanac at today's prices, best first, and the ones with too few runs, nearest first.
-- z.score: gold an hour without rare finds, and without what the auction house can't take: of each item only a
-- quarter of a day's sales counts for every hour of farming (w.take). z.slow: the item that is held back most by that.
function H:Rank()
    local ranked, early = {}, {}
    for _, z in ipairs(CL.Almanac:Build("today").zones) do
        if z.early then
            early[#early + 1] = z
        else
            z.score, z.main = 0, {}
            local lost = 0
            for _, w in ipairs(z.items) do
                if w.coins then
                    z.score = z.score + w.rate
                elseif not w.rare then
                    local sold, take = D.SoldPerDay(w.id), 1
                    local _, from = CL.Tracker:Today(w.id)
                    if from == "ah" and sold and w.perHour > self.SHARE * sold then take = self.SHARE * sold / w.perHour end
                    w.take, w.from = take, from
                    z.score = z.score + w.rate * take
                    if w.rate * (1 - take) > lost then z.slow, lost = w, w.rate * (1 - take) end
                    if #z.main < self.FINDS then z.main[#z.main + 1] = w end
                end
            end
            if lost < 0.1 * z.score then z.slow = nil end -- too little to mention
            ranked[#ranked + 1] = z
        end
    end
    table.sort(ranked, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.key < b.key
    end)
    local need = CL.Almanac.MIN_RUNS
    table.sort(early, function(a, b)
        local x, y = need - a.runs, need - b.runs
        if x ~= y then return x < y end
        if a.secs ~= b.secs then return a.secs > b.secs end
        return a.key < b.key
    end)
    return ranked, early
end

-- What to look out for in a zone, or nil: old prices, slow sellers, a lot on sale.
function H:Warning(z)
    local at = D.PricesAt()
    if not at then return "There are no Goldwright prices." end
    if D.Now() - at > self.OLD then return ("Those prices are %d days old: do a scan first."):format(math.floor((D.Now() - at) / D.DAY)) end
    if z.slow then return ("%s sells slowly, so only part of it is counted."):format(D.Name(z.slow.id)) end
    local most, item = 0, nil
    for _, w in ipairs(z.main) do
        local now, sold = D.Latest(w.id), D.SoldPerDay(w.id)
        local days = now and now.units and sold and sold > 0 and now.units / sold or 0
        if days > most then most, item = days, w.id end
    end
    if most >= self.MUCH then
        return ("There is %s of %s on sale already."):format(most < 10 and ("%.0f days' worth"):format(most) or "over a week's worth", D.Name(item))
    end
end

-- Why the best zone is on top.
function H:Why(z, second)
    if not second then return "The only zone with enough runs so far." end
    local top = z.main[1]
    local signal = top and D.Signal(top.id)
    local pct = signal and math.floor(math.abs(signal.dev) * 100 + 0.5)
    if signal and signal.level == "high" then
        return ("Best at today's prices, helped by %s, %d%% above its average."):format(D.Name(top.id), pct)
    elseif signal and signal.level == "low" then
        return ("Best at today's prices, even with %s %d%% below its average."):format(D.Name(top.id), pct)
    end
    local ahead = z.score - second.score
    return ahead >= 10000 and ("Best at today's prices, %s an hour ahead of %s."):format(gold(ahead), second.zone)
        or ("Best at today's prices, just ahead of %s."):format(second.zone)
end

-- What an hour in a zone was worth on each of the last `span` days: what you find there at that day's prices. Ends with today's
-- score. A day counts when most of it, by value, has a price; an item without one that day keeps its last.
function H:History(z, span)
    local today = D.DayOf(D.PricesAt() or D.Now())
    local first, items, fixed, sum, out = today - (span or self.DAYS) + 1, {}, 0, 0, {}
    for _, w in ipairs(z.items) do
        if w.coins then
            fixed = fixed + w.rate
        elseif not w.rare then
            local now, rate = D.Latest(w.id), w.rate * w.take
            if w.from == "ah" and now then
                local days, last = {}, nil
                for _, p in ipairs(D.Series(w.id)) do
                    if p[1] >= first then
                        days[p[1]] = p[2]
                        last = last or p[2]
                    end
                end
                items[#items + 1] = { days = days, last = last or now.price, rate = rate, now = now.price }
                sum = sum + rate
            else
                fixed = fixed + rate
            end
        end
    end
    for day = first, today - 1 do
        local value, known = fixed, 0
        for _, it in ipairs(items) do
            if it.days[day] then it.last, known = it.days[day], known + it.rate end
            value = value + it.rate * it.last / it.now
        end
        if sum > 0 and known >= 0.6 * sum then out[#out + 1] = { day, value } end
    end
    out[#out + 1] = { today, z.score }
    return out
end

---------------------------------------------------------------------------
-- Sell now, and when
---------------------------------------------------------------------------

-- What is in your bags and High now, most valuable first: { { id, n, worth, signal }, ... } and what it brings in.
function H:Selling()
    local out, sum = {}, 0
    for id, n in pairs(CL.Tracker.last or {}) do
        local signal = not CL.Tracker.bound[id] and D.Signal(id)
        if signal and signal.level == "high" then
            local each, from = CL.Tracker:Today(id)
            if from == "ah" then
                out[#out + 1] = { id = id, n = n, worth = each * n, signal = signal }
                sum = sum + each * n
            end
        end
    end
    table.sort(out, function(a, b)
        if a.worth ~= b.worth then return a.worth > b.worth end
        return a.id < b.id
    end)
    return out, sum
end

-- The item the clock is about: the first thing to sell, else the first of the watchlist, that has a quiet time.
function H:Post(selling)
    for _, list in ipairs({ selling, CL.db.watch }) do
        for _, w in ipairs(list) do
            local h = D.Hours(w.id)
            if h and h.quiet then return w.id, h end
        end
    end
end

---------------------------------------------------------------------------
-- The map: boxes as large as what they stand for, as square as they can be
---------------------------------------------------------------------------

-- list: { { size }, ... } largest first. Sets x, y, w, h (y down from the top) on each.
function H:Layout(list, w, h)
    local total, x, y, i = 0, 0, 0, 1
    for _, t in ipairs(list) do total = total + t.size end
    local scale = w * h / total
    while i <= #list do
        local side = math.min(w, h)
        -- the longest ratio in a row of boxes along the shorter side
        local function worst(from, to)
            local sum = 0
            for k = from, to do sum = sum + list[k].size * scale end
            local a, b = list[from].size * scale, list[to].size * scale
            return math.max(side * side * a / (sum * sum), sum * sum / (side * side * b)), sum
        end
        local to = i
        while to < #list and worst(i, to + 1) <= worst(i, to) do to = to + 1 end
        local _, sum = worst(i, to)
        local thick, at = sum / side, 0
        for k = i, to do
            local t = list[k]
            local long = t.size * scale / thick
            if w >= h then t.x, t.y, t.w, t.h = x, y + at, thick, long else t.x, t.y, t.w, t.h = x + at, y, long, thick end
            at = at + long
        end
        if w >= h then x, w = x + thick, w - thick else y, h = y + thick, h - thick end
        i = to + 1
    end
end

-- The most gold on both sides, together at most HIGHS + LOWS.
function H:Movers()
    local scan, list = D.Scan(), {}
    for _, side in ipairs({ { scan.high, scan.low, self.HIGHS, self.LOWS }, { scan.low, scan.high, self.LOWS, self.HIGHS } }) do
        local hits = {}
        for i, hit in ipairs(side[1]) do hits[i] = hit end -- a copy: the Scanner may be sorted another way
        table.sort(hits, function(a, b)
            if a.gold ~= b.gold then return a.gold > b.gold end
            return a.id < b.id
        end)
        for i = 1, math.min(#hits, side[3] + math.max(0, side[4] - #side[2])) do
            -- a root, so one huge gap doesn't leave the others too small to read
            list[#list + 1] = { hit = hits[i], size = math.max(hits[i].gold, 1) ^ 0.7 }
        end
    end
    table.sort(list, function(a, b)
        if a.size ~= b.size then return a.size > b.size end
        return a.hit.id < b.hit.id
    end)
    return list, #scan.high + #scan.low, scan
end

-- Darker near the limit, brighter the further away: orange for high, blue for low.
local function shade(signal)
    local high = signal.level == "high"
    local a, b = high and { 0.29, 0.17, 0.07 } or { 0.13, 0.19, 0.29 }, high and { 0.67, 0.35, 0.09 } or { 0.23, 0.36, 0.63 }
    local t = math.min(math.abs(signal.dev) / (high and 1 or 0.5), 1)
    return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

local W, HERO_H, TAB_H, MID_H, STRIP_H, MARGIN = 750, 150, 32, 126, 50, 8
local MAP_W, MAP_H, SIDE_W = 470, 107, 256

local function area(parent, w, h, click)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    if click then
        CL.Highlight(b)
        b:SetScript("OnClick", function() click(b) end)
    end
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function toZone(z)
    CL.Almanac.by, CL.Almanac.zone = "zones", z.key
    CL.Window:SetPage("almanac")
end

local function createHero(p)
    local f = CreateFrame("Frame", nil, p)
    f:SetPoint("TOPLEFT")
    f:SetSize(W, HERO_H)
    CL.Fill(f, "BACKGROUND", GROUND):SetAllPoints()
    f.others = {}
    for i = 1, H.FARMS - 1 do
        f.others[i] = Chart.New(f, W, HERO_H, { right = 22, thick = 1, dot = 1 })
        f.others[i].frame:SetPoint("TOPLEFT")
        f.others[i].frame:SetAlpha(0.35)
    end
    f.chart = Chart.New(f, W, HERO_H, { hover = true, unit = " an hour", fill = 0.45, fade = GROUND, thick = 2.5, dot = 7, right = 22 })
    f.chart.frame:SetPoint("TOPLEFT")
    f.chart.frame:SetFrameLevel(f:GetFrameLevel() + 2)

    -- the words are on a frame of their own, above the charts
    local t = CreateFrame("Frame", nil, f)
    t:SetAllPoints()
    t:SetFrameLevel(f:GetFrameLevel() + 4)
    f.cap = text(t, "GameFontNormalSmall")
    f.cap:SetPoint("TOPLEFT", 14, -9)
    f.title = area(t, 400, 32, function() if f.zone then toZone(f.zone) elseif f.item then CL.Window:Peek(f.item) end end)
    f.title:SetPoint("TOPLEFT", 10, -23)
    f.icon = CL.Icon(f.title, 30)
    f.icon:SetPoint("LEFT", 4, 0)
    f.name = CL.Big(f.title, 28)
    f.finds = {}
    for i = 1, H.FINDS do
        local b = area(t, 160, 26, function(s) CL.Window:Peek(s.id) end)
        b:SetPoint("TOPLEFT", 12 + (i - 1) * 164, -58)
        b.icon = CL.Icon(b, 24)
        b.icon:SetPoint("LEFT", 2, 0)
        b.label = text(b)
        b.label:SetPoint("LEFT", 32, 0)
        b.label:SetWidth(126)
        b:SetScript("OnEnter", function() CL.ItemTip(b, "ANCHOR_RIGHT", b.id, "Click: open its chart") end)
        f.finds[i] = b
    end
    f.hint = text(t)
    f.hint:SetPoint("TOPLEFT", 14, -60)
    f.hint:SetWidth(470)
    if f.hint.SetWordWrap then f.hint:SetWordWrap(true) end
    f.hint:SetTextColor(0.85, 0.80, 0.69)
    f.big = area(t, 210, 58)
    f.big:SetPoint("TOPRIGHT", -8, -5)
    f.rate = CL.Big(f.big, 36, "RIGHT")
    f.rate:SetPoint("TOPRIGHT", -6, -2)
    f.sub = text(f.big, nil, "RIGHT")
    f.sub:SetPoint("TOPRIGHT", -6, -42)
    f.sub:SetTextColor(0.85, 0.76, 0.64)
    f.big:SetScript("OnEnter", function()
        if not f.zone then return end
        GameTooltip:SetOwner(f.big, "ANCHOR_BOTTOMLEFT")
        GameTooltip:SetText(f.zone.zone)
        for _, line in ipairs({ f.why or "", H:Warning(f.zone) or "" }) do if line ~= "" then GameTooltip:AddLine(line, 1, 1, 1, true) end end
        GameTooltip:AddLine("Without rare finds, and of each item only what the auction house can take.", DIM[1], DIM[2], DIM[3], true)
        GameTooltip:Show()
    end)
    f.from = text(t, "GameFontDisableSmall")
    f.from:SetPoint("BOTTOMLEFT", 14, 5)
    f.note = text(t, nil, "CENTER")
    f.note:SetPoint("BOTTOM", 0, 5)
    f.note:SetWidth(560)
    f.note:SetTextColor(0.85, 0.76, 0.64)
    return f
end

-- The best zones side by side; the chosen one is above. And the button to start.
local function createFarms(p)
    local w = math.floor((W - 104) / H.FARMS)
    local tabs = {}
    for i = 1, H.FARMS do
        local b = area(p, w - 1, TAB_H, function(s)
            if s.z.early then return toZone(s.z) end
            H.pick = s.z.key
            H:FillHero()
            H:MarkFarm()
        end)
        b:SetPoint("TOPLEFT", (i - 1) * w, -HERO_H)
        b.back = CL.Fill(b, "BACKGROUND", TILE)
        b.back:SetAllPoints()
        b.edge = CL.Fill(b, "ARTWORK", COPPER)
        b.edge:SetSize(w - 1, 2)
        b.edge:SetPoint("TOP")
        b.icon = CL.Icon(b, 22)
        b.icon:SetPoint("LEFT", 10, -1)
        b.name = text(b)
        b.name:SetPoint("LEFT", 38, -1)
        b.name:SetWidth(w - 108)
        b.value = text(b, nil, "RIGHT")
        b.value:SetPoint("RIGHT", -8, -1)
        tabs[i] = b
    end
    local go = CreateFrame("Button", nil, p)
    go:SetSize(W - H.FARMS * w, TAB_H)
    go:SetPoint("TOPRIGHT", 0, -HERO_H)
    CL.Fill(go, "BACKGROUND", GOLD):SetAllPoints()
    CL.Highlight(go, 0.25)
    go.fs = text(go, nil, "CENTER")
    go.fs:SetPoint("CENTER")
    go.fs:SetTextColor(0.09, 0.07, 0.05)
    if go.fs.SetShadowOffset then go.fs:SetShadowOffset(0, 0) end
    go:SetScript("OnClick", function()
        if not CL.Tracker:Run() then CL.Tracker:Toggle() end
        CL.Window:SetPage("tracker")
    end)
    return tabs, go
end

local function createMap(p)
    local f = CreateFrame("Frame", nil, p)
    f:SetPoint("TOPLEFT", MARGIN, -(HERO_H + TAB_H + 8))
    f:SetSize(MAP_W, MID_H)
    local head = area(f, MAP_W, 16, function() CL.Window:SetPage("scanner") end)
    head:SetPoint("TOPLEFT")
    local t = text(head, "GameFontNormalSmall")
    t:SetPoint("LEFT", 2, 0)
    t:SetText("What stands out")
    local what = text(head, nil, "CENTER")
    what:SetPoint("CENTER", 10, 0)
    what:SetText("|cffff9e40High|r and |cff80a6f2Low|r against 7 days")
    what:SetTextColor(DIM[1], DIM[2], DIM[3])
    f.all = text(head, "GameFontNormalSmall", "RIGHT")
    f.all:SetPoint("RIGHT", -2, 0)
    head:SetScript("OnEnter", function()
        GameTooltip:SetOwner(head, "ANCHOR_TOPLEFT")
        GameTooltip:SetText("What stands out")
        GameTooltip:AddLine("The further from its average, the brighter. The more gold is traded in that gap, the larger.", 1, 1, 1, true)
        GameTooltip:AddLine("Click: all of them in the Scanner", DIM[1], DIM[2], DIM[3])
        GameTooltip:Show()
    end)
    f.tiles = {}
    for i = 1, H.HIGHS + H.LOWS do
        local b = area(f, 10, 10, function(s) CL.Window:Peek(s.id) end)
        b.back = CL.Fill(b, "BACKGROUND", TILE)
        b.back:SetAllPoints()
        b.icon = CL.Icon(b, 20)
        b.name = text(b)
        if b.name.SetWordWrap then b.name:SetWordWrap(true) end
        b.pct = CL.Big(b, 13)
        b.price = text(b, nil, "RIGHT")
        b:SetScript("OnEnter", function() CL.ItemTip(b, "ANCHOR_RIGHT", b.id, "Click: open its chart") end)
        f.tiles[i] = b
    end
    f.msg = text(f, "GameFontDisable", "CENTER")
    f.msg:SetPoint("CENTER", 0, -8)
    f.msg:SetWidth(MAP_W - 80)
    if f.msg.SetWordWrap then f.msg:SetWordWrap(true) end
    return f
end

local function createSide(p, y, title)
    local b = area(p, SIDE_W, 59, function(s) if s.id then CL.Window:Peek(s.id) end end)
    b:SetPoint("TOPRIGHT", -MARGIN, -(HERO_H + TAB_H + 8 + y))
    CL.Fill(b, "BACKGROUND", TILE):SetAllPoints()
    local t = text(b, "GameFontNormalSmall")
    t:SetPoint("TOPLEFT", 10, -8)
    t:SetText(title)
    b.none = text(b, "GameFontDisableSmall")
    b.none:SetPoint("TOPLEFT", 10, -30)
    return b
end

local function createSell(p)
    local b = createSide(p, 0, "Sell now")
    b.icons = {}
    for i = 1, 3 do
        local t = CL.Icon(b, 24)
        t:SetPoint("BOTTOMLEFT", 10 + (i - 1) * 46, 7)
        t.n = text(b)
        t.n:SetPoint("LEFT", t, "RIGHT", 3, 0)
        b.icons[i] = t
    end
    b.sum = CL.Big(b, 21, "RIGHT")
    b.sum:SetPoint("TOPRIGHT", -10, -9)
    b.sub = text(b, "GameFontDisableSmall", "RIGHT")
    b.sub:SetPoint("BOTTOMRIGHT", -10, 9)
    b.sub:SetText("High, in your bags")
    b:SetScript("OnEnter", function()
        GameTooltip:SetOwner(b, "ANCHOR_LEFT")
        GameTooltip:SetText("Sell now")
        GameTooltip:AddLine("What is in your bags and High, at the latest prices after the auction house cut.", 1, 1, 1, true)
        for i, w in ipairs(b.list or {}) do
            if i <= 8 then
                GameTooltip:AddLine(("%s %s, %s  |cffff9e40%s|r"):format(CL.Number(w.n), D.Name(w.id), CL.Money(w.worth), CL.Percent(w.signal.dev)), 1, 1, 1)
            end
        end
        if #(b.list or {}) > 8 then GameTooltip:AddLine(("and %d more"):format(#b.list - 8), DIM[1], DIM[2], DIM[3]) end
        GameTooltip:Show()
    end)
    return b
end

local CLOCK = 54
local function createClock(p)
    local b = createSide(p, 67, "Best time to post")
    b.icon = CL.Icon(b, 24)
    b.icon:SetPoint("BOTTOMLEFT", 10, 7)
    b.hours = text(b, "GameFontHighlight")
    b.hours:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
    b.hours:SetTextColor(Chart.QUIET[1], Chart.QUIET[2], Chart.QUIET[3])
    b.face = CreateFrame("Frame", nil, b)
    b.face:SetSize(CLOCK, CLOCK)
    b.face:SetPoint("RIGHT", -8, 0)
    b.hands = {}
    for hour = 0, 23 do b.hands[hour] = b.face:CreateLine(nil, "ARTWORK") end
    b:SetScript("OnEnter", function()
        if not b.id then return end
        GameTooltip:SetOwner(b, "ANCHOR_LEFT")
        GameTooltip:SetText(D.Name(b.id))
        GameTooltip:AddLine(("The fewest are listed from %s to %s, so yours is easier to find."):format(CL.Hour(b.quiet), CL.Hour(b.quiet + D.QUIET_HOURS)), 1, 1, 1, true)
        GameTooltip:AddLine("Every line is an hour, with midnight at the top. Longer = more listed. Blue = fewest, gold = now.", DIM[1], DIM[2], DIM[3], true)
        GameTooltip:Show()
    end)
    return b
end

local function createStrip(p)
    local cells, w = {}, math.floor((W - 2 * MARGIN + 6) / H.WATCH) - 6
    for i = 1, H.WATCH do
        local b = area(p, w, STRIP_H, function(s) CL.Window:Peek(s.id) end)
        b:SetPoint("BOTTOMLEFT", MARGIN + (i - 1) * (w + 6), 0)
        CL.Fill(b, "BACKGROUND", TILE):SetAllPoints()
        b.chart = Chart.New(b, w, 24, { fill = 0.2, thick = 1.5 })
        b.chart.frame:SetPoint("BOTTOMLEFT")
        b.icon = CL.Icon(b, 22)
        b.icon:SetPoint("TOPLEFT", 6, -5)
        b.price = text(b)
        b.price:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
        b.change = text(b, nil, "RIGHT")
        b.change:SetPoint("TOPRIGHT", -7, -10)
        b:SetScript("OnEnter", function() CL.ItemTip(b, "ANCHOR_TOP", b.id, "Click: open its chart") end)
        cells[i] = b
    end
    return cells
end

function H:Create(window, top)
    local p = CreateFrame("Frame", nil, window)
    p:SetPoint("TOPLEFT", 5, -top)
    p:SetPoint("BOTTOMRIGHT", -5, 34)
    p:Hide()
    self.page = p
    self.hero = createHero(p)
    self.tabs, self.go = createFarms(p)
    self.map = createMap(p)
    self.sell = createSell(p)
    self.clock = createClock(p)
    self.strip = createStrip(p)
    self.empty = text(p, "GameFontDisable", "CENTER")
    self.empty:SetPoint("BOTTOM", 0, 18)
    self.empty:SetText("The first five items of your watchlist show here. Add them on the Watchlist page.")
end

---------------------------------------------------------------------------
-- Filling
---------------------------------------------------------------------------

local function runs(z)
    local m = math.floor(z.secs / 60)
    return ("%d %s, %s"):format(z.runs, z.runs == 1 and "run" or "runs", m < 60 and m .. " min" or ("%d h %02d min"):format(math.floor(m / 60), m % 60))
end

-- Fits the lines between the words and the bottom of the picture.
local function scale(low, high)
    local room = math.max(high - low, high * 0.1, 1) / 0.38 -- the lines use 38% of the height
    return low - 0.15 * room, low + 0.85 * room
end

-- What is still missing before there is a suggestion.
local function missing(early)
    local z = early[1]
    if not z then return "Farm with the Tracker, and your best zone shows here. It needs 2 runs and 30 minutes in a zone." end
    if z.runs < CL.Almanac.MIN_RUNS then return ("One more run and %s can be ranked. A zone counts after 2 runs and 30 minutes in all."):format(z.zone) end
    return ("%d more minutes and %s can be ranked. A zone counts after 2 runs and 30 minutes in all.")
        :format(math.max(1, math.ceil((CL.Almanac.MIN_SECS - z.secs) / 60)), z.zone)
end

function H:FillHero()
    local f, ranked, early = self.hero, self.ranked, self.early
    local best = ranked[1]
    for _, z in ipairs(ranked) do if z.key == self.pick then best = z end end
    f.zone, f.item, f.why = best, nil, nil
    for _, c in ipairs(f.others) do c.frame:Hide() end
    f.icon:Hide()
    for i, b in ipairs(f.finds) do
        local w = best and best.main[i]
        b:SetShown(w ~= nil)
        if w then
            b.id = w.id
            b.icon:SetTexture(CL.ItemIcon(w.id))
            b.label:SetText(D.Name(w.id) .. "  |cffb5a48a" .. (w.perHour >= 10 and CL.Number(w.perHour) or ("%.1f"):format(w.perHour)) .. "|r")
        end
    end
    f.hint:SetText(best and "" or missing(early))
    if best then
        f.cap:SetText((best == ranked[1] and "Best farm now" or "Also good") .. "  |cffa8967a" .. CL.Almanac.KIND_NAMES[best.kind] .. ", from " .. runs(best) .. "|r")
        f.name:SetText(best.zone)
        f.name:ClearAllPoints()
        f.name:SetPoint("LEFT", 4, 0)
        CL.SetSize(f.rate, 36)
        f.rate:SetText(shiny(best.score))
        f.sub:SetText("an hour, at today's prices")
        if best == ranked[1] then f.why = self:Why(best, ranked[2]) end
        -- every zone on the same scale
        local all, low, high, from = {}, math.huge, 0, nil
        local mine, span = self:History(best), self.DAYS
        if #mine < 4 then mine, span = nil, self.MORE end -- no prices of the last weeks: look further back
        for i = 1, math.min(#ranked, self.FARMS) do
            all[i] = ranked[i] == best and mine or self:History(ranked[i], span)
            for _, p in ipairs(all[i]) do low, high = math.min(low, p[2]), math.max(high, p[2]) end
            from = math.min(from or all[i][1][1], all[i][1][1])
        end
        low, high = scale(low, high)
        local series, n = nil, 0
        for i, s in ipairs(all) do
            if ranked[i] == best then
                series = s
            else
                n = n + 1
                f.others[n].frame:Show()
                f.others[n]:Draw(s, { low = low, high = high, from = from, color = DIM })
            end
        end
        f.chart.opts.unit = " an hour"
        f.chart:Draw(series, { low = low, high = high, from = from, color = COPPER })
        local top = series[1]
        for _, p in ipairs(series) do if p[2] > top[2] then top = p end end
        f.from:SetText(#series > 1 and CL.Date(from) or "")
        f.note:SetText(self:Warning(best) or #series > 1 and ("Highest since then: %s on %s"):format(gold(top[2]), CL.Date(top[1])) or "")
        return
    end
    -- no suggestion yet: the first item you watch, else what stands out most
    local list = self.movers
    local id = CL.db.watch[1] and CL.db.watch[1].id or list[1] and list[1].hit.id
    local now = id and D.Latest(id)
    f.item = now and id
    f.cap:SetText(now and (CL.db.watch[1] and "On your watchlist" or "Stands out today") or "Welcome")
    f.name:SetText(now and D.Name(id) or "Copperline")
    f.name:ClearAllPoints()
    f.name:SetPoint("LEFT", now and 42 or 4, 0)
    f.icon:SetShown(now ~= nil)
    local series = now and D.Series(id, CL.Range()) or {}
    local stats = D.Stats(series)
    if now then
        f.icon:SetTexture(CL.ItemIcon(id))
        CL.SetSize(f.rate, 26)
    end
    f.rate:SetText(now and CL.Money(now.price) or "")
    f.sub:SetText(stats and stats.change and CL.Percent(stats.change) .. " since " .. CL.Date(series[1][1]) or "")
    f.chart.opts.unit = ""
    if stats then
        local low, high = scale(stats.low, stats.high)
        f.chart:Draw(series, { low = low, high = high, color = COPPER })
    else
        f.chart:Draw({})
    end
    f.from:SetText(#series > 1 and CL.Date(series[1][1]) or "")
    f.note:SetText("")
end

-- The best zones, then the ones that need more runs.
function H:FillFarms()
    local list = {}
    for _, z in ipairs(self.ranked) do list[#list + 1] = z end
    for _, z in ipairs(self.early) do list[#list + 1] = z end
    for i, b in ipairs(self.tabs) do
        local z = list[i]
        b.z = z
        b.icon:SetShown(z ~= nil)
        b.name:SetText(z and z.zone .. "  |cffa8967a" .. CL.Almanac.KIND_NAMES[z.kind] .. "|r" or "")
        b.value:SetText(z and (z.early and ("%d %s"):format(z.runs, z.runs == 1 and "run" or "runs") or shiny(z.score)) or "")
        b:EnableMouse(z ~= nil)
        if z then
            local w = (z.main or z.items)[1] or z.items[1]
            b.icon:SetTexture(w and w.id and CL.ItemIcon(w.id) or "Interface\\Icons\\INV_Misc_Coin_01")
            local c = z.early and DIM or { 1, 1, 1 }
            b.value:SetTextColor(c[1], c[2], c[3])
        end
    end
    self.go.fs:SetText(CL.Tracker:Run() and "See the run" or "Start run")
end

function H:MarkFarm()
    for _, b in ipairs(self.tabs) do
        local on = b.z ~= nil and b.z == self.hero.zone
        b.edge:SetShown(on)
        if on then b.back:SetColorTexture(0.20, 0.133, 0.06, 1) else b.back:SetColorTexture(TILE[1], TILE[2], TILE[3], TILE[4]) end
    end
end

function H:FillMap(all, scan)
    local f, list = self.map, self.movers
    self:Layout(list, MAP_W, MAP_H)
    for i, b in ipairs(f.tiles) do
        local t = list[i]
        b:SetShown(t ~= nil)
        if t then
            local hit, w, h = t.hit, t.w - 2, t.h - 2
            b.id = hit.id
            b:SetSize(w, h)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", t.x, -(MID_H - MAP_H) - t.y)
            b.back:SetColorTexture(shade(hit))
            b.icon:SetTexture(CL.ItemIcon(hit.id))
            b.pct:SetText(CL.Percent(hit.dev))
            b.icon:ClearAllPoints()
            b.pct:ClearAllPoints()
            b.name:ClearAllPoints()
            b.price:ClearAllPoints()
            -- as much as there is room for: the icon and how far off always, then the name, then the price
            local wide, tall = w >= 104 and h >= 50, w >= 54 and h >= 88
            b.name:SetShown(wide or tall)
            b.price:SetShown(wide and w >= 122)
            b.name:SetText(D.Name(hit.id))
            if wide then
                b.icon:SetSize(30, 30)
                b.icon:SetPoint("TOPLEFT", 7, -7)
                b.name:SetPoint("LEFT", b.icon, "RIGHT", 7, 0)
                b.name:SetWidth(w - 50)
                CL.SetSize(b.pct, 18)
                b.pct:SetPoint("BOTTOMLEFT", 7, 6)
                b.price:SetPoint("BOTTOMRIGHT", -7, 8)
                b.price:SetText(CL.Money(hit.price))
            elseif tall then
                b.icon:SetSize(30, 30)
                b.icon:SetPoint("TOPLEFT", 6, -7)
                b.name:SetPoint("TOPLEFT", 6, -41)
                b.name:SetWidth(w - 8)
                CL.SetSize(b.pct, 14)
                b.pct:SetPoint("BOTTOMLEFT", 6, 6)
            elseif w >= 84 and w > h then
                b.icon:SetSize(24, 24)
                CL.SetSize(b.pct, 13)
                b.icon:SetPoint("LEFT", math.max(4, (w - 29 - b.pct:GetStringWidth()) / 2), 0)
                b.pct:SetPoint("LEFT", b.icon, "RIGHT", 5, 0)
            else
                local size = math.max(14, math.min(24, w - 12, h - 18))
                b.icon:SetSize(size, size)
                b.icon:SetPoint("CENTER", 0, 7)
                CL.SetSize(b.pct, 10)
                b.pct:SetPoint("TOP", b.icon, "BOTTOM", 0, -2)
            end
        end
    end
    f.all:SetText(all > 0 and ("All %d"):format(all) or "Scanner")
    f.msg:SetText(#list > 0 and "" or not D.Pack() and "No Goldwright data."
        or scan.checked == 0 and "Needs newer prices: update Goldwright's data pack." or "Nothing right now.")
end

function H:FillSell()
    local b, list, sum = self.sell, self:Selling()
    b.list, b.id = list, list[1] and list[1].id
    for i, t in ipairs(b.icons) do
        local w = list[i]
        t:SetShown(w ~= nil)
        t.n:SetText(w and CL.Number(w.n) or "")
        if w then t:SetTexture(CL.ItemIcon(w.id)) end
    end
    b.sum:SetText(#list > 0 and shiny(sum) or "")
    b.sub:SetShown(#list > 0)
    b.none:SetText(#list > 0 and "" or "Nothing in your bags is High.")

    local c, id, h = self.clock, self:Post(list)
    c.id, c.quiet = id, h and h.quiet
    c.icon:SetShown(id ~= nil)
    c.face:SetShown(id ~= nil)
    c.hours:SetText(id and CL.Hour(h.quiet) .. " to " .. CL.Hour(h.quiet + D.QUIET_HOURS) or "")
    c.none:SetText(id and "" or "Watch something that sells a lot.")
    if not id then return end
    c.icon:SetTexture(CL.ItemIcon(id))
    local most, r, inner, now = 1, CLOCK / 2, 9, date("*t", D.Now()).hour
    for hour = 0, 23 do most = math.max(most, h.units[hour] or 0) end
    for hour, l in pairs(c.hands) do
        local a, units = math.rad(90 - (hour + 0.5) * 15), h.units[hour]
        l:SetShown(units ~= nil)
        if units then
            local long = inner + (r - inner) * (units / most) ^ 2 -- squared: the differences are small
            local col = hour == now and GOLD or D.IsQuiet(h, hour) and Chart.QUIET or { 0.54, 0.38, 0.20 }
            l:SetThickness(2.5)
            l:SetColorTexture(col[1], col[2], col[3], 1)
            l:SetStartPoint("BOTTOMLEFT", c.face, r + math.cos(a) * inner, r + math.sin(a) * inner)
            l:SetEndPoint("BOTTOMLEFT", c.face, r + math.cos(a) * long, r + math.sin(a) * long)
        end
    end
end

function H:FillStrip()
    for i, b in ipairs(self.strip) do
        local w = CL.db.watch[i]
        b:SetShown(w ~= nil)
        if w then
            local series, now = D.Series(w.id, CL.Range()), D.Latest(w.id)
            local stats = D.Stats(series)
            b.id = w.id
            b.icon:SetTexture(CL.ItemIcon(w.id))
            b.price:SetText(now and CL.Money(now.price) or "-")
            CL.SetChange(b.change, stats and stats.change)
            b.chart:Draw(series)
        end
    end
    self.empty:SetShown(#CL.db.watch == 0)
end

function H:Refresh()
    self.ranked, self.early = self:Rank()
    local all, scan
    self.movers, all, scan = self:Movers()
    self:FillHero()
    self:FillFarms()
    self:MarkFarm()
    self:FillMap(all, scan)
    self:FillSell()
    self:FillStrip()
end
