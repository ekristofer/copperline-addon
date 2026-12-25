-- Copperline: the Sales page. What you sold and bought at the auction house, from the record Goldwright keeps of your
-- auction mail, and what you bought but haven't sold yet.
--
-- GoldwrightDB.ledger holds events = { { t, kind, item, qty, money, cut, hk }, ... } while Goldwright uses it, else
-- packed = { "kind^time^quantity^money^cut^house^character^item^house key", ... }. Only read here.
-- CopperlineDB.sales = { closed = { [item name] = time } }: what was bought before that isn't yours anymore.

local _, CL = ...
local D, text = CL.Data, CL.Text
local S = { ROWS = 9, DAYS = 90 }
CL.Sales = S

local GREEN, DIM, GOLD, EDGE = CL.GREEN, CL.DIM, CL.GOLD, CL.EDGE
local COPPER, BLUE, ORANGE = { 0.89, 0.60, 0.36 }, CL.Chart.QUIET, CL.Chart.ORANGE

---------------------------------------------------------------------------
-- The record
---------------------------------------------------------------------------

local KINDS = { s = "sold", b = "bought", e = "expired", c = "cancelled" }

local function ledger() return type(GoldwrightDB) == "table" and type(GoldwrightDB.ledger) == "table" and GoldwrightDB.ledger or nil end

-- How many events there are, to see that something was added.
function S:Count()
    local d = ledger()
    return d and #(d.events or d.packed or {}) or 0
end

local function read(line)
    local code, t, qty, money, cut, _, _, item, hk = line:match("^(%a)%^(%d+)%^(%d+)%^(%d+)%^(%d+)%^([AHN]?)%^([^%^]*)%^([^%^]+)%^?([^%^]*)$")
    local kind = code and KINDS[code:lower()]
    return kind and { t = tonumber(t), kind = kind, item = item, qty = tonumber(qty), money = tonumber(money), cut = tonumber(cut), hk = hk ~= "" and hk or nil }
end

-- Mail that comes back names the stack: "Giant Egg (8)".
local function plain(item) return D.IdOf(item) and item or (item:gsub(" %(%d+%)$", "")) end

-- Every event of your house, oldest first.
function S:Events()
    local d = ledger()
    local from = d and (d.events or d.packed)
    if not from then return {} end
    local house = D.House().key
    local stamp = tostring(from) .. #from .. house
    if self.events and self.stamp == stamp then return self.events end
    local out = {}
    for _, e in ipairs(from) do
        if type(e) == "string" then e = read(e) end
        if type(e) == "table" and e.t and e.item and (e.qty or 0) > 0 and (not e.hk or e.hk == house) then
            local item = plain(e.item)
            out[#out + 1] = item == e.item and e or { t = e.t, kind = e.kind, item = item, qty = e.qty, money = e.money, cut = e.cut }
        end
    end
    table.sort(out, function(a, b) return a.t < b.t end)
    self.events, self.stamp = out, stamp
    return out
end

-- The day of a moment on your own calendar.
local function dayOf(t) return math.floor((t + D.UtcOffset() * 3600) / D.DAY) end

-- What a price was on the market around a sale: the average of that day and the day before, as you listed it earlier.
local function market(prices, id, t)
    if not id then return nil end
    if not prices[id] then
        prices[id] = {}
        for _, p in ipairs(D.Series(id)) do prices[id][p[1]] = p[2] end
    end
    local day = D.DayOf(t)
    local a, b = prices[id][day - 1], prices[id][day]
    return a and b and (a + b) / 2 or a or b
end

-- The last `days` days: { earned, spent, sales, against, items = { { item, id, sold, earned, spent, bought, unsold, against,
-- profit } }, byDay = { [day] = { earned, spent } }, first, last }. Money after the cut. against: what you got against the
-- market price, -0.1 = 10% under it. profit: of what was bought and sold again, or made from what was bought.
function S:Sum(days)
    local now, prices = D.Now(), {}
    local from, last = now - days * D.DAY, dayOf(now)
    local out = { earned = 0, spent = 0, sales = 0, items = {}, byDay = {}, first = last - days + 1, last = last }
    local byName, got, worth = {}, 0, 0
    local function entry(e)
        local w = byName[e.item]
        if not w then
            w = { item = e.item, id = D.IdOf(e.item), sold = 0, earned = 0, spent = 0, bought = 0, unsold = 0, got = 0, worth = 0, profit = 0, flipped = 0 }
            byName[e.item] = w
            out.items[#out.items + 1] = w
        end
        return w
    end
    for _, e in ipairs(self:Events()) do
        if e.t >= from then
            local w, day = entry(e), dayOf(e.t)
            local d = out.byDay[day] or { earned = 0, spent = 0 }
            out.byDay[day] = d
            if e.kind == "sold" then
                local net = e.money - (e.cut or 0)
                w.sold, w.earned = w.sold + e.qty, w.earned + net
                out.earned, out.sales, d.earned = out.earned + net, out.sales + 1, d.earned + net
                local price = market(prices, w.id, e.t)
                if price then
                    w.got, w.worth = w.got + e.money, w.worth + price * e.qty
                    got, worth = got + e.money, worth + price * e.qty
                end
            elseif e.kind == "bought" then
                w.bought, w.spent = w.bought + e.qty, w.spent + e.money
                out.spent, d.spent = out.spent + e.money, d.spent + e.money
            elseif e.kind == "expired" then
                w.unsold = w.unsold + e.qty
            end
        end
    end
    for _, sale in ipairs(select(2, self:Holdings())) do
        if sale.t >= from and byName[sale.item] then
            local w = byName[sale.item]
            w.profit, w.flipped = w.profit + sale.profit, w.flipped + sale.n
        end
    end
    for _, w in ipairs(out.items) do w.against = w.worth > 0 and w.got / w.worth - 1 or nil end
    out.against = worth > 0 and got / worth - 1 or nil
    return out
end

-- Things that only come from a craft with a cooldown: selling one you didn't buy uses up the materials you bought.
local MADE_OF = {}
for _, craft in pairs(CL.Cooldowns.CRAFTS) do if craft.only then MADE_OF[craft.makes] = craft.of end end

-- Takes up to n of what was bought first out of a queue. Returns how many and what they cost.
local function take(q, n)
    local got, cost = 0, 0
    while q and q[1] and got < n do
        local k = math.min(n - got, q[1].n)
        got, cost, q[1].n = got + k, cost + k * q[1].each, q[1].n - k
        if q[1].n <= 0 then table.remove(q, 1) end
    end
    return got, cost
end

-- What was bought and not sold again, the most money first: { { item, id, n, paid, each, even, now, profit } }, and every
-- sale of something bought before, or made from it: { t, item, n, profit }. What was bought first is sold first.
function S:Holdings()
    local queues, order, flips, cut = {}, {}, {}, CL.Tracker.CUT
    local closed = CL.db.sales.closed
    for _, e in ipairs(self:Events()) do
        local q = queues[e.item]
        if e.kind == "bought" and e.t > (closed[e.item] or 0) then
            if not q then
                q = {}
                queues[e.item] = q
                order[#order + 1] = e.item
            end
            q[#q + 1] = { n = e.qty, each = e.money / e.qty }
        elseif e.kind == "sold" then
            local n, cost = take(q, e.qty)
            local made, used = e.qty - n, 0
            for _, m in ipairs(made > 0 and MADE_OF[D.IdOf(e.item) or 0] or {}) do
                local _, paid = take(queues[D.Name(m[1])], made * m[2])
                used = used + paid
            end
            if used > 0 then n, cost = e.qty, cost + used end
            if n > 0 then
                flips[#flips + 1] = { t = e.t, item = e.item, n = n, profit = n * (e.money - (e.cut or 0)) / e.qty - cost }
            end
        end
    end
    local out = {}
    for _, item in ipairs(order) do
        local n, paid = 0, 0
        for _, b in ipairs(queues[item]) do n, paid = n + b.n, paid + b.n * b.each end
        if n > 0 then
            local id = D.IdOf(item)
            local now = id and D.Latest(id)
            out[#out + 1] = { item = item, id = id, n = n, paid = paid, each = paid / n, even = paid / n / (1 - cut), now = now and now.price,
                profit = now and now.price * (1 - cut) * n - paid or nil }
        end
    end
    table.sort(out, function(a, b)
        if a.paid ~= b.paid then return a.paid > b.paid end
        return a.item < b.item
    end)
    return out, flips
end

-- Takes something bought off the list: used, given away or kept.
function S:Close(item)
    CL.db.sales.closed[item] = D.Now()
    self:Refresh()
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

local TOP_H, LEFT_W, RIGHT_W, ROW_H, CHART_W, CHART_H = 94, 400, 326, 24, 360, 58
local PERIODS = { { 7, "7 days" }, { 30, "30 days" }, { 90, "90 days" } }
local COLS = { sold = -248, each = -162, against = -104, earned = -12 }

local function signed(copper) return (copper < 0 and "-" or "+") .. CL.Money(math.abs(copper)) end
local function money(copper) return copper < 0 and "-" .. CL.Money(-copper) or CL.Money(copper) end

local function figure(p, x, y, label, size)
    local cap = text(p, "GameFontDisableSmall")
    cap:SetPoint("TOPLEFT", x, y)
    cap:SetText(label)
    local v = size and CL.Big(p, size) or text(p)
    v:SetPoint("TOPLEFT", x, y - 14)
    return v
end

local function createRow(p, w, i, top)
    local r = CreateFrame("Button", nil, p)
    r:SetSize(w - 2, ROW_H)
    r:SetPoint("TOPLEFT", 1, -top - (i - 1) * ROW_H)
    CL.Highlight(r)
    r.icon = CL.Icon(r, 20)
    r.icon:SetPoint("LEFT", 8, 0)
    r.name = text(r, "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", 34, 0)
    r:SetScript("OnClick", function() if r.entry.id then CL.Window:Peek(r.entry.id) end end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

local function value(r, key, x)
    r[key] = text(r, "GameFontHighlightSmall", "RIGHT")
    r[key]:SetPoint("RIGHT", x, 0)
end

local function fillRow(r, w, name)
    r.entry = w
    r.icon:SetTexture(w.id and CL.ItemIcon(w.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
    if w.id and not name then CL.SetItemName(r.name, { id = w.id, name = w.item }) else
        r.name:SetText(name or w.item)
        r.name:SetTextColor(1, 1, 1)
    end
end

local function soldTip(r)
    local w = r.entry
    GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
    GameTooltip:SetText(w.item)
    if w.sold > 0 then GameTooltip:AddLine(("Sold %s for %s after the cut"):format(CL.Number(w.sold), CL.Money(w.earned)), 1, 1, 1) end
    if w.against then
        local pct = math.floor(math.abs(w.against) * 100 + 0.5)
        GameTooltip:AddLine(pct == 0 and "You got the market price of the day" or ("You got %d%% %s than the market price of the day"):format(pct, w.against < 0 and "less" or "more"), 1, 1, 1, true)
    end
    if w.bought > 0 then GameTooltip:AddLine(("Bought %s for %s"):format(CL.Number(w.bought), CL.Money(w.spent)), 1, 1, 1) end
    if w.flipped > 0 then
        local c = w.profit < 0 and CL.Chart.RED or GREEN
        GameTooltip:AddLine(("%s after what you paid for it or its materials"):format(signed(w.profit)), c[1], c[2], c[3], true)
    end
    if w.unsold > 0 then GameTooltip:AddLine(("%s came back unsold"):format(CL.Number(w.unsold)), GOLD[1], GOLD[2], GOLD[3]) end
    if w.id then GameTooltip:AddLine("Click: open its chart", DIM[1], DIM[2], DIM[3]) end
    GameTooltip:Show()
end

local function holdTip(r)
    local w = r.entry
    GameTooltip:SetOwner(r, "ANCHOR_LEFT")
    GameTooltip:SetText(w.item)
    GameTooltip:AddLine(("%s bought for %s, %s each"):format(CL.Number(w.n), CL.Money(w.paid), CL.Money(w.each)), 1, 1, 1)
    GameTooltip:AddLine(("Break-even: %s each, with the 5%% cut"):format(CL.Money(w.even)), 1, 1, 1)
    if w.now then
        local c = w.profit < 0 and CL.Chart.RED or GREEN
        GameTooltip:AddLine(("Price now: %s"):format(CL.Money(w.now)), 1, 1, 1)
        GameTooltip:AddLine(("%s if you sold all of it now"):format(signed(w.profit)), c[1], c[2], c[3])
    end
    local signal = w.id and D.Signal(w.id)
    if signal then
        local c = CL.SignalColor(signal)
        GameTooltip:AddLine(CL.SignalText(signal), c[1], c[2], c[3])
    end
    if w.id then GameTooltip:AddLine("Click: open its chart", DIM[1], DIM[2], DIM[3]) end
    GameTooltip:Show()
end

local function heading(p, label, x)
    local h = text(p, "GameFontDisableSmall", "RIGHT")
    h:SetPoint("TOPRIGHT", x, -31)
    h:SetText(label)
end

local function createTop(p)
    local f = CL.Panel(p)
    f:SetPoint("TOPLEFT")
    f:SetPoint("TOPRIGHT")
    f:SetHeight(TOP_H)
    f.made = figure(f, 12, -9, "Made", 24)
    f.perDay = text(f, "GameFontHighlightSmall")
    f.perDay:SetPoint("TOPLEFT", 12, -51)
    f.perDay:SetTextColor(DIM[1], DIM[2], DIM[3])
    f.earned = figure(f, 150, -9, "Earned")
    f.spent = figure(f, 252, -9, "Spent")
    f.sales = figure(f, 150, -47, "Auctions sold")
    f.against = figure(f, 252, -47, "Against the market")
    f.periods = {}
    for i, v in ipairs(PERIODS) do
        local b = CL.Button(f, 44, v[2], function() CL.db.sales.days = v[1]; S:Refresh() end)
        b:SetHeight(17)
        b:SetPoint("BOTTOMLEFT", 10 + (i - 1) * 46, 7)
        b.days = v[1]
        f.periods[i] = b
    end
    -- earned up, spent down, a bar for each day
    local c = CreateFrame("Frame", nil, f)
    c:SetSize(CHART_W, CHART_H)
    c:SetPoint("TOPRIGHT", -12, -10)
    f.chart, f.bars = c, {}
    f.axis = CL.Fill(c, "ARTWORK", { 1, 1, 1, 0.18 })
    f.axis:SetSize(CHART_W, 1)
    f.from = text(f, "GameFontDisableSmall")
    f.from:SetPoint("TOPLEFT", c, "BOTTOMLEFT", 0, -4)
    f.to = text(f, "GameFontDisableSmall", "RIGHT")
    f.to:SetPoint("TOPRIGHT", c, "BOTTOMRIGHT", 0, -4)
    f.to:SetText("today")
    local legend = text(f, "GameFontDisableSmall", "CENTER")
    legend:SetPoint("TOP", c, "BOTTOM", 0, -4)
    legend:SetText("|cffe39a5bearned|r  |cff80a6f2spent|r")
    return f
end

function S:Create(window, top)
    local p = CreateFrame("Frame", nil, window)
    p:SetPoint("TOPLEFT", 12, -top)
    p:SetPoint("BOTTOMRIGHT", -12, 34)
    p:Hide()
    self.page, self.sort = p, "earned"
    self.top = createTop(p)

    local l = CL.Panel(p)
    l:SetPoint("TOPLEFT", 0, -TOP_H - 10)
    l:SetPoint("BOTTOMLEFT")
    l:SetWidth(LEFT_W)
    l.title = text(l, "GameFontNormal")
    l.title:SetPoint("TOPLEFT", 9, -9)
    l.title:SetText("What you sold")
    -- headings: click to sort by that column
    l.heads = {}
    for key, label in pairs({ sold = "Sold", each = "Each", against = "Market", earned = "Earned" }) do
        local h = CreateFrame("Button", nil, l)
        h:SetSize(50, 16)
        h:SetPoint("TOPRIGHT", COLS[key] - 1, -29)
        h.fs = text(h, "GameFontDisableSmall", "RIGHT")
        h.fs:SetPoint("RIGHT")
        h.fs:SetText(label)
        h:SetScript("OnClick", function() S.sort, l.offset = key, 0; S:FillSold() end)
        h:SetScript("OnEnter", function()
            GameTooltip:SetOwner(h, "ANCHOR_TOP")
            GameTooltip:SetText("Sort: " .. label)
            if key == "against" then
                GameTooltip:AddLine("What you got against the price of the day. Far below 0% means you listed too low, or before a price rise.", 1, 1, 1, true)
            end
            GameTooltip:Show()
        end)
        h:SetScript("OnLeave", function() GameTooltip:Hide() end)
        l.heads[key] = h
    end
    l.rows, l.offset = {}, 0
    for i = 1, self.ROWS do
        local r = createRow(l, LEFT_W, i, 46)
        r.name:SetWidth(112)
        for key, x in pairs(COLS) do value(r, key, x) end
        r:SetScript("OnEnter", function() soldTip(r) end)
        l.rows[i] = r
    end
    l:EnableMouseWheel(true)
    l:SetScript("OnMouseWheel", function(_, delta) l.offset = l.offset - delta * 2; S:FillSold() end)
    l.msg = text(l, "GameFontDisable", "CENTER")
    l.msg:SetPoint("CENTER")
    l.msg:SetWidth(LEFT_W - 70)
    if l.msg.SetWordWrap then l.msg:SetWordWrap(true) end
    self.left = l

    local r = CL.Panel(p)
    r:SetPoint("TOPRIGHT", 0, -TOP_H - 10)
    r:SetPoint("BOTTOMRIGHT")
    r:SetWidth(RIGHT_W)
    local t = text(r, "GameFontNormal")
    t:SetPoint("TOPLEFT", 9, -9)
    t:SetText("Bought, not sold yet")
    r.sum = text(r, "GameFontHighlightSmall", "RIGHT")
    r.sum:SetPoint("TOPRIGHT", -24, -11)
    heading(r, "Paid each", -175)
    heading(r, "Now", -109)
    heading(r, "Profit", -25)
    r.rows, r.offset = {}, 0
    for i = 1, self.ROWS do
        local row = createRow(r, RIGHT_W, i, 46)
        row.name:SetWidth(80)
        value(row, "paid", -174)
        value(row, "now", -108)
        value(row, "profit", -24)
        row.x = CL.CloseButton(row, "Take it off the list", "For what you used or keep. It comes back when you buy more.", function() S:Close(row.entry.item) end, function() return row.entry.item end)
        row.x:SetPoint("RIGHT", -4, 0)
        row:SetScript("OnEnter", function() holdTip(row) end)
        r.rows[i] = row
    end
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", function(_, delta) r.offset = r.offset - delta * 2; S:FillHeld() end)
    r.msg = text(r, "GameFontDisable", "CENTER")
    r.msg:SetPoint("CENTER")
    r.msg:SetWidth(RIGHT_W - 60)
    r.msg:SetText("What you buy shows here with its break-even price, until you sell it.")
    if r.msg.SetWordWrap then r.msg:SetWordWrap(true) end
    self.right = r
end

---------------------------------------------------------------------------
-- Filling
---------------------------------------------------------------------------

local function createBar(f, i)
    local b = CreateFrame("Button", nil, f.chart)
    b.up, b.down = CL.Fill(b, "ARTWORK", COPPER), CL.Fill(b, "ARTWORK", BLUE)
    CL.Highlight(b, 0.12)
    b:SetScript("OnEnter", function()
        GameTooltip:SetOwner(b, "ANCHOR_TOP")
        GameTooltip:SetText(CL.Date(b.day))
        GameTooltip:AddLine("Earned: " .. CL.Money(b.earned), COPPER[1], COPPER[2], COPPER[3])
        if b.spent > 0 then GameTooltip:AddLine("Spent: " .. CL.Money(b.spent), BLUE[1], BLUE[2], BLUE[3]) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.bars[i] = b
    return b
end

function S:FillTop()
    local f, sum, days = self.top, self.sum, CL.db.sales.days
    for _, b in ipairs(f.periods) do CL.Choose(b, b.days == days) end
    local made = sum.earned - sum.spent
    f.made:SetText(money(made))
    local c = made < 0 and CL.Chart.RED or { 1, 1, 1 }
    f.made:SetTextColor(c[1], c[2], c[3])
    f.perDay:SetText(money(made / days) .. " a day")
    f.earned:SetText(CL.Money(sum.earned))
    f.spent:SetText(CL.Money(sum.spent))
    f.sales:SetText(CL.Number(sum.sales))
    f.against:SetText(sum.against and CL.Percent(sum.against) or "-")
    c = sum.against and sum.against < -0.1 and ORANGE or { 1, 1, 1 }
    f.against:SetTextColor(c[1], c[2], c[3])

    local up, down = 0, 0
    for _, d in pairs(sum.byDay) do up, down = math.max(up, d.earned), math.max(down, d.spent) end
    local scale = (up + down) > 0 and CHART_H / (up + down) or 0
    local zero, w = down * scale, CHART_W / days
    f.axis:ClearAllPoints()
    f.axis:SetPoint("BOTTOMLEFT", 0, zero)
    for i = 1, math.max(days, #f.bars) do
        local b = f.bars[i] or createBar(f, i)
        b:SetShown(i <= days)
        if i <= days then
            local d = sum.byDay[sum.first + i - 1] or { earned = 0, spent = 0 }
            b.day, b.earned, b.spent = sum.first + i - 1, d.earned, d.spent
            b:SetSize(w, CHART_H)
            b:ClearAllPoints()
            b:SetPoint("BOTTOMLEFT", (i - 1) * w, 0)
            local gap = w > 6 and 2 or 1
            for bar, amount in pairs({ up = d.earned, down = d.spent }) do
                b[bar]:SetShown(amount > 0)
                b[bar]:SetSize(w - gap, math.max(1, amount * scale))
                b[bar]:ClearAllPoints()
                b[bar]:SetPoint(bar == "up" and "BOTTOMLEFT" or "TOPLEFT", b, "BOTTOMLEFT", 0, zero)
            end
        end
    end
    f.from:SetText(CL.Date(sum.first))
end

function S:FillSold()
    local l, list, sort = self.left, {}, self.sort
    for _, w in ipairs(self.sum.items) do
        if w.sold > 0 or w.unsold > 0 then list[#list + 1] = w end
    end
    -- the most first, but the worst against the market
    local function key(w)
        if sort == "against" then return -(w.against or 9e9) end
        if sort == "each" then return w.sold > 0 and w.earned / w.sold or 0 end
        return w[sort]
    end
    table.sort(list, function(a, b)
        local x, y = key(a), key(b)
        if x ~= y then return x > y end
        return a.item < b.item
    end)
    for k, h in pairs(l.heads) do
        local c = k == sort and GOLD or DIM
        h.fs:SetTextColor(c[1], c[2], c[3])
    end
    l.offset = math.max(0, math.min(l.offset, #list - self.ROWS))
    for i, r in ipairs(l.rows) do
        local w = list[i + l.offset]
        r:SetShown(w ~= nil)
        if w then
            fillRow(r, w)
            r.sold:SetText(CL.Number(w.sold))
            r.each:SetText(w.sold > 0 and CL.Money(w.earned / w.sold) or "-")
            r.against:SetText(w.against and CL.Percent(w.against) or "-")
            local c = w.against and (w.against < -0.1 and ORANGE or w.against > 0.1 and GREEN) or { 1, 1, 1 }
            r.against:SetTextColor(c[1], c[2], c[3])
            r.earned:SetText(CL.Money(w.earned))
        end
    end
    l.msg:SetText(#list > 0 and "" or self:Count() > 0 and "Nothing sold in this period."
        or "Goldwright writes down your auctions when you open your mailbox. Nothing is there yet.")
end

function S:FillHeld()
    local r, list = self.right, self.held
    r.offset = math.max(0, math.min(r.offset, #list - self.ROWS))
    local sum, known = 0, false
    for _, w in ipairs(list) do
        if w.profit then sum, known = sum + w.profit, true end
    end
    for i, row in ipairs(r.rows) do
        local w = list[i + r.offset]
        row:SetShown(w ~= nil)
        if w then
            fillRow(row, w, w.n > 1 and CL.Number(w.n) .. " " .. w.item or nil)
            row.paid:SetText(CL.Money(w.each))
            row.now:SetText(w.now and CL.Money(w.now) or "-")
            row.profit:SetText(w.profit and signed(w.profit) or "-")
            local c = not w.profit and DIM or w.profit < 0 and CL.Chart.RED or GREEN
            row.profit:SetTextColor(c[1], c[2], c[3])
        end
    end
    r.sum:SetText(known and signed(sum) or "")
    local c = sum < 0 and CL.Chart.RED or GREEN
    r.sum:SetTextColor(c[1], c[2], c[3])
    r.msg:SetShown(#list == 0)
end

function S:Refresh()
    if not (self.page and self.page:IsVisible()) then return end
    self.sum = self:Sum(CL.db.sales.days)
    self.held = self:Holdings()
    self:FillTop()
    self:FillSold()
    self:FillHeld()
end
