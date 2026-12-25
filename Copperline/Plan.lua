-- Copperline: the Plan page, and its small list at the auction house. What to do with each thing in your bags, what is
-- on cooldown, and bargains: auctions you can sell on for more.

local _, CL = ...
local D, text = CL.Data, CL.Text
local P = { ROWS = 10, FINDS = 10, CELLS = 5, BOX = 9, RESALE = 1000, CHUNK = 25, TRY = 2 }
CL.Plan = P

local GREEN, DIM, GOLD, WHITE = CL.GREEN, CL.DIM, CL.GOLD, { 1, 1, 1 }
local COPPER, BLUE, ORANGE = { 0.89, 0.60, 0.36 }, CL.Chart.QUIET, CL.Chart.ORANGE

---------------------------------------------------------------------------
-- What to do with your bags
---------------------------------------------------------------------------

-- In the order they are shown.
local ACTIONS = {
    buy = { 1, "Buy", GREEN }, high = { 2, "Sell now", ORANGE }, list = { 3, "List", WHITE }, try = { 4, "Try", DIM },
    keep = { 5, "Keep", COPPER },
    disenchant = { 6, "Disenchant", { 0.76, 0.60, 0.95 } }, vendor = { 7, "Vendor", DIM },
}

-- The materials to keep for a craft that pays: { [id] = { n, craft } }, once for every character that can make it.
local function reserved()
    local out = {}
    for _, c in ipairs(CL.Cooldowns:List()) do
        if c.profit and c.profit > 0 then
            for _, m in ipairs(c.craft.of) do
                out[m[1]] = out[m[1]] or { n = 0, craft = c.craft }
                out[m[1]].n = out[m[1]].n + m[2]
            end
        end
    end
    return out
end

-- { { id, n, action, price = what to ask for one, worth = what all of it brings in, signal, sold, quiet, craft, left } },
-- and what listing brings in. Things for a vendor come together in one row with their list in `all`.
function P:Bags()
    self.skipped = 0
    local T, out, sum, keep, vendor = CL.Tracker, {}, 0, reserved(), { action = "vendor", worth = 0, n = 0, all = {} }
    for id, count in pairs(T.last or {}) do
        if CL.db.plan.skip[id] then
            self.skipped = self.skipped + 1
        elseif not T.bound[id] then
            local n = count
            if keep[id] then
                local k = math.min(n, keep[id].n)
                out[#out + 1] = { id = id, n = k, action = "keep", craft = keep[id].craft, worth = 0 }
                n = n - k
            end
            local each, from = T:Each(id, "always")
            local now, sold = D.Latest(id), D.SoldPerDay(id) or 0
            local proven = sold >= CL.Get("sales") and D.Proven(id)
            -- gear is worth a try only when it brings in much more than its materials
            local parts, gives = T:Disenchant(id)
            local apart = parts and CL.db.plan.enchanter and not proven and parts > (select(3, CL.ItemInfo(id)) or 0)
                and (from ~= "ah" or (now.min or now.price) * (1 - T.CUT) < parts * self.TRY)
            if n > 0 and apart then
                out[#out + 1] = { id = id, n = n, action = "disenchant", worth = parts * n, parts = parts, gives = gives }
            elseif n > 0 and from == "ah" then
                local signal, hours = D.Signal(id), D.Hours(id)
                local level = signal and signal.level
                local action = not proven and "try" or level == "high" and "high" or "list"
                local w = { id = id, n = n, action = action, price = now.min or now.price, signal = signal, sold = sold, quiet = hours and hours.quiet, parts = parts, gives = gives }
                w.worth = w.price * (1 - T.CUT) * n
                if action ~= "try" then sum = sum + w.worth end
                out[#out + 1] = w
            elseif n > 0 and each > 0 then
                vendor.n, vendor.worth = vendor.n + n, vendor.worth + each * n
                vendor.all[#vendor.all + 1] = { id = id, n = n, action = "vendor", worth = each * n }
            end
        end
    end
    -- what the next craft of this character still needs
    for _, c in ipairs(CL.Cooldowns:List()) do
        if c.mine and c.left <= CL.Cooldowns.SOON and c.profit and c.profit > 0 then
            for _, m in ipairs(CL.Cooldowns:Missing(c.spell)) do if not CL.db.plan.skip[m.id] then
                local now = D.Latest(m.id)
                out[#out + 1] = { id = m.id, n = m.n, action = "buy", price = now and (now.min or now.price), worth = 0, craft = c.craft, left = c.left, profit = c.profit }
            end end
        end
    end
    if vendor.n > 0 then
        table.sort(vendor.all, function(a, b) return a.worth > b.worth end)
        out[#out + 1] = vendor
    end
    table.sort(out, function(a, b)
        local x, y = ACTIONS[a.action][1], ACTIONS[b.action][1]
        if x ~= y then return x < y end
        if a.worth ~= b.worth then return a.worth > b.worth end
        return (a.id or 0) < (b.id or 0)
    end)
    return out, sum
end

---------------------------------------------------------------------------
-- Bargains in your last scan
---------------------------------------------------------------------------

-- What a vendor pays, asked for a few items at a time: a scan has thousands. Kept while you play.
local vendorPays = {}

local function scanned()
    local houses = GoldwrightScans and GoldwrightScans.houses
    local house = houses and houses[D.House().key]
    return house and house.items and house or nil
end

-- The newest listing of an item, { price, cheapest, units, bait price, bait units }: a search after the scan wins.
local function listing(house, id)
    local searches = GoldwrightScans.searches and GoldwrightScans.searches[D.House().key]
    local s = searches and searches[id]
    if s then
        local v = D.Unpack(s)
        if (v[1] or 0) > house.at then return { v[2], v[3], v[4], v[5], v[6] } end
    end
    return house.items[id] and D.Unpack(house.items[id])
end

-- Asks for the vendor prices of everything in the scan, once per scan.
function P:Appraise()
    local house = scanned()
    if not house or self.appraised == house.at or self.queue then return end
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local queue, at, again = {}, 1, false
    for id in pairs(house.items) do
        if type(id) == "number" and not vendorPays[id] then queue[#queue + 1] = id end
    end
    self.queue, self.done = queue, 0
    local function step()
        for _ = 1, P.CHUNK do
            local id = queue[at]
            if not id then break end
            local pays = select(11, get(id))
            if pays then vendorPays[id] = pays elseif not again then queue.late = queue.late or {}; table.insert(queue.late, id) end
            at = at + 1
        end
        P.done = #queue > 0 and at / #queue or 1
        if at <= #queue then return C_Timer.After(0.1, step) end
        if queue.late and not again then -- the game had to look these up first
            queue, at, again = queue.late, 1, true
            return C_Timer.After(2, step)
        end
        P.queue, P.appraised, P.finds = nil, house.at, nil
        CL.Window:Refresh()
        P:RefreshBox()
    end
    step()
end

-- { { id, price, n, gain, vendor = true or nil } }, the most first. n: how many, nil when only the first is sure.
-- A vendor always pays; the rest is a few listed far under the others, of things that surely sell.
function P:Finds()
    local house = scanned()
    if not house then return {} end
    local stamp = house.at .. ":" .. tostring(self.appraised) .. ":" .. (self.news or 0)
    if self.finds and self.findsAt == stamp then return self.finds end
    local out, cut, least = {}, CL.Tracker.CUT, CL.Get("sales")
    for id in pairs(house.items) do
        local v = type(id) == "number" and listing(house, id)
        if v then
            local bait = (v[4] or 0) > 0 and (v[5] or 0) > 0
            local price, n, pays = bait and v[4] or v[2] or v[1], bait and v[5] or nil, vendorPays[id] or 0
            if price and price > 0 and pays > price then
                out[#out + 1] = { id = id, price = price, n = n, gain = (pays - price) * (n or 1), pays = pays, vendor = true }
            elseif bait and v[2] and D.Proven(id) and (D.SoldPerDay(id) or 0) >= least then
                local gain = (v[2] * (1 - cut) - price) * n
                if gain >= self.RESALE then out[#out + 1] = { id = id, price = price, n = n, gain = gain, pays = v[2] } end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.gain ~= b.gain then return a.gain > b.gain end
        return a.id < b.id
    end)
    self.finds, self.findsAt = out, stamp
    return out
end

---------------------------------------------------------------------------
-- Tooltips and clicks
---------------------------------------------------------------------------

local function line(s, c, wrap)
    c = c or WHITE
    GameTooltip:AddLine(s, c[1], c[2], c[3], wrap)
end

local function bagTip(owner, w, anchor)
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    local label = ACTIONS[w.action]
    if w.all then
        GameTooltip:SetText("Sell to a vendor")
        line("The auction house would pay less.", nil, true)
        for i, v in ipairs(w.all) do if i <= 10 then line(("%s %s, %s"):format(CL.Number(v.n), D.Name(v.id), CL.Money(v.worth)), DIM) end end
        if #w.all > 10 then line(("and %d more"):format(#w.all - 10), DIM) end
        line("Click: one by one, to leave some out", DIM)
        return GameTooltip:Show()
    end
    GameTooltip:SetText(D.Name(w.id))
    if w.action == "keep" then
        line(("Keep %d for %s: that pays more."):format(w.n, D.Name(w.craft.makes)), label[3], true)
    elseif w.action == "disenchant" then
        local now, who = D.Latest(w.id), CL.db.plan.enchanter
        line(("Disenchant it%s: that brings in about %s, on average and after the cut."):format(who ~= CL.Character() and " on " .. who or "", CL.Money(w.parts)), label[3], true)
        for _, g in ipairs(w.gives) do
            line(("%d%%: %s %s"):format(g.chance * 100 + 0.5, g.min == g.max and g.min or g.min .. " to " .. g.max, D.Name(g.item)), DIM)
        end
        if now then line(("Listed at %s now, but no regular sales seen."):format(CL.Money(now.min or now.price)), nil, true) end
    elseif w.action == "vendor" then
        line("Sell to a vendor: the auction house would pay less.", nil, true)
    elseif w.action == "buy" then
        line(("Buy %d for %s, %s."):format(w.n, D.Name(w.craft.makes), w.left > 0 and "ready in " .. CL.Cooldowns:Text(w.left) or "ready now"), label[3], true)
        line(("It makes %s after its materials."):format(CL.Money(w.profit)))
    else
        line(w.action == "high" and "Sell now: the price is high, and high prices often fall back."
            or w.signal and w.signal.level == "low" and "The price is low, but waiting has paid off no more often than not."
            or w.action == "try" and "No regular sales seen: list one and see if it goes." or "Sells at a normal price.", label[3], true)
        if w.signal then line(CL.SignalText(w.signal), CL.SignalColor(w.signal)) end
        line(("Ask %s each, the cheapest now: %s for all, after the cut"):format(CL.Money(w.price), CL.Money(w.worth)), nil, true)
        if w.parts then line(("Disenchanted it gives about %s"):format(CL.Money(w.parts))) end
        if w.action ~= "try" then line(("Sells about %s a day"):format(CL.Number(w.sold))) end
        if w.quiet then line(("Fewest listed from %s to %s"):format(CL.Hour(w.quiet), CL.Hour(w.quiet + D.QUIET_HOURS)), BLUE) end
        local now = D.Latest(w.id)
        if now then line("Seen " .. CL.When(now.at), DIM) end
    end
    line("Click: its chart. Shift-click: search for it at the auction house. Right-click: leave it out, now and later", DIM, true)
    GameTooltip:Show()
end

-- Shift-click puts the name in the auction house's search box, as anywhere in the game.
local function clicked(id)
    if not id then return end
    if IsShiftKeyDown() then
        local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        local link = get and select(2, get(id))
        if link and ChatFrameUtil and ChatFrameUtil.InsertLink then ChatFrameUtil.InsertLink(link) end
        return
    end
    CL.Window:Create()
    CL.Window:Peek(id)
    CL.Window:Show()
end

-- A row about your bags, on the page or in the box.
local function bagClicked(w, button)
    if w.all then
        P.apart = true
        return CL.Window:Show("plan")
    end
    if button ~= "RightButton" then return clicked(w.id) end
    CL.db.plan.skip[w.id] = true
    GameTooltip:Hide()
    P:Refresh()
    P:RefreshBox()
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

local TOP_H, LEFT_W, RIGHT_W, ROW_H = 48, 420, 304, 24

local function row(p, w, i, top)
    local r = CreateFrame("Button", nil, p)
    r:SetSize(w - 2, ROW_H)
    r:SetPoint("TOPLEFT", 1, -top - (i - 1) * ROW_H)
    CL.Highlight(r)
    r.icon = CL.Icon(r, 20)
    r.name = text(r, "GameFontHighlightSmall")
    r:SetScript("OnClick", function() clicked(r.entry.id) end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

local function cell(r, key, x)
    r[key] = text(r, "GameFontHighlightSmall", "RIGHT")
    r[key]:SetPoint("RIGHT", x, 0)
end

local function heading(p, label, x)
    local h = text(p, "GameFontDisableSmall", "RIGHT")
    h:SetPoint("TOPRIGHT", x, -29)
    h:SetText(label)
end

local function message(p, w)
    local m = text(p, "GameFontDisable", "CENTER")
    m:SetPoint("CENTER")
    m:SetWidth(w)
    if m.SetWordWrap then m:SetWordWrap(true) end
    return m
end

local function createCell(p, i)
    local w = 142
    local b = CreateFrame("Button", nil, p)
    b:SetSize(w, TOP_H - 8)
    b:SetPoint("TOPLEFT", 4 + (i - 1) * (w + 4), -4)
    CL.Highlight(b)
    b.icon = CL.Icon(b, 28)
    b.icon:SetPoint("LEFT", 6, 0)
    b.when = text(b, "GameFontHighlight")
    b.when:SetPoint("TOPLEFT", 42, -4)
    b.who = text(b, "GameFontDisableSmall")
    b.who:SetPoint("TOPLEFT", 42, -22)
    b.who:SetWidth(w - 46)
    b.x = CL.CloseButton(b, "Forget this one", "It comes back when that character makes it again.", function()
        CL.Cooldowns:Forget(b.entry.char, b.entry.kind)
        CL.Window:Refresh()
    end, function() return b.entry.char .. b.entry.kind end)
    b.x:SetPoint("TOPRIGHT", -2, -2)
    b:SetScript("OnClick", function() clicked(b.entry.craft.makes) end)
    b:SetScript("OnEnter", function()
        local c = b.entry
        GameTooltip:SetOwner(b, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:SetText(D.Name(c.craft.makes))
        line(c.left > 0 and ("%s: ready in %s"):format(c.char, CL.Cooldowns:Text(c.left)) or c.char .. ": ready to make", c.left > 0 and WHITE or GREEN)
        if c.profit then line(("Makes %s after the cut and its materials"):format(c.profit < 0 and "-" .. CL.Money(-c.profit) or CL.Money(c.profit)), c.profit < 0 and CL.Chart.RED or WHITE, true) end
        for _, m in ipairs(c.craft.of) do
            local now = D.Latest(m[1])
            line(("%d %s%s"):format(m[2], D.Name(m[1]), now and ", " .. CL.Money(now.price * m[2]) or ""), DIM)
        end
        if c.unseen then line("The game hasn't shown a cooldown for this yet.", DIM, true) end
        local need = c.mine and CL.Cooldowns:Need(c.spell)
        if need then line(need, GOLD, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

function P:Create(window, top)
    local p = CreateFrame("Frame", nil, window)
    p:SetPoint("TOPLEFT", 12, -top)
    p:SetPoint("BOTTOMRIGHT", -12, 34)
    p:Hide()
    self.page = p

    local t = CL.Panel(p)
    t:SetPoint("TOPLEFT")
    t:SetPoint("TOPRIGHT")
    t:SetHeight(TOP_H)
    t.cells = {}
    for i = 1, self.CELLS do t.cells[i] = createCell(t, i) end
    t.msg = message(t, 660)
    t.msg:SetText("Arcanite, Mooncloth and refined salt show here with their cooldowns. Open your profession window once on each character.")
    self.top = t

    local l = CL.Panel(p)
    l:SetPoint("TOPLEFT", 0, -TOP_H - 10)
    l:SetPoint("BOTTOMLEFT")
    l:SetWidth(LEFT_W)
    local title = text(l, "GameFontNormal")
    title:SetPoint("TOPLEFT", 9, -9)
    title:SetText("What to do with your bags")
    l.sum = text(l, "GameFontHighlight", "RIGHT")
    l.sum:SetPoint("TOPRIGHT", -12, -9)
    heading(l, "Price, each", -101)
    heading(l, "Brings in", -13)
    l.rows, l.offset = {}, 0
    for i = 1, self.ROWS do
        local r = row(l, LEFT_W, i, 44)
        r.tag = text(r, "GameFontHighlightSmall")
        r.tag:SetPoint("LEFT", 10, 0)
        r.icon:SetPoint("LEFT", 78, 0)
        r.name:SetPoint("LEFT", 104, 0)
        r.name:SetWidth(150)
        cell(r, "price", -100)
        cell(r, "worth", -12)
        r:SetScript("OnEnter", function() bagTip(r, r.entry) end)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnClick", function(_, button) bagClicked(r.entry, button) end)
        l.rows[i] = r
    end
    l:EnableMouseWheel(true)
    l:SetScript("OnMouseWheel", function(_, delta) l.offset = l.offset - delta * 2; P:FillBags() end)
    l.msg = message(l, LEFT_W - 80)
    l.back = CreateFrame("Button", nil, l)
    l.back:SetSize(LEFT_W - 20, 20)
    l.back:SetPoint("BOTTOMLEFT", 9, 5)
    l.back.label = text(l.back, "GameFontDisableSmall")
    l.back.label:SetPoint("LEFT", 2, 0)
    CL.Highlight(l.back)
    l.back:SetScript("OnClick", function()
        CL.db.plan.skip = {}
        P:Refresh()
        P:RefreshBox()
    end)
    self.left = l

    local r = CL.Panel(p)
    r:SetPoint("TOPRIGHT", 0, -TOP_H - 10)
    r:SetPoint("BOTTOMRIGHT")
    r:SetWidth(RIGHT_W)
    local t2 = text(r, "GameFontNormal")
    t2:SetPoint("TOPLEFT", 9, -9)
    t2:SetText("Bargains")
    r.when = text(r, "GameFontDisableSmall", "RIGHT")
    r.when:SetPoint("TOPRIGHT", -12, -11)
    heading(r, "Buy at", -83)
    heading(r, "Gain", -13)
    r.rows, r.offset = {}, 0
    for i = 1, self.FINDS do
        local w = row(r, RIGHT_W, i, 44)
        w.icon:SetPoint("LEFT", 8, 0)
        w.name:SetPoint("LEFT", 34, 0)
        w.name:SetWidth(126)
        cell(w, "price", -82)
        cell(w, "gain", -12)
        w:SetScript("OnEnter", function()
            local f = w.entry
            GameTooltip:SetOwner(w, "ANCHOR_LEFT")
            GameTooltip:SetText(D.Name(f.id))
            line(("Listed at %s%s"):format(CL.Money(f.price), f.n and f.n > 1 and " (" .. CL.Number(f.n) .. " of them)" or ""))
            line(f.vendor and ("A vendor pays %s"):format(CL.Money(f.pays)) or ("The next one costs %s"):format(CL.Money(f.pays)), f.vendor and GREEN or WHITE)
            if not f.vendor then line(("Sells about %s a day. The gain is after the cut."):format(CL.Number(D.SoldPerDay(f.id) or 0)), DIM, true) end
            line("From your last scan: someone may have bought it.", DIM, true)
            line("Click: its chart. Shift-click: search for it at the auction house", DIM, true)
            GameTooltip:Show()
        end)
        r.rows[i] = w
    end
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", function(_, delta) r.offset = r.offset - delta * 2; P:FillFinds() end)
    r.msg = message(r, RIGHT_W - 50)
    self.right = r
end

---------------------------------------------------------------------------
-- Filling
---------------------------------------------------------------------------

function P:FillTop()
    local list = CL.Cooldowns:List()
    for i, b in ipairs(self.top.cells) do
        local c = list[i]
        b:SetShown(c ~= nil)
        if c then
            b.entry = c
            b.icon:SetTexture(CL.ItemIcon(c.craft.makes))
            b.icon:SetAlpha(c.left > 0 and 0.5 or 1)
            b.when:SetText(c.left > 0 and CL.Cooldowns:Text(c.left) or "Ready")
            local col = c.left > 0 and WHITE or GREEN
            b.when:SetTextColor(col[1], col[2], col[3])
            b.who:SetText(c.char)
        end
    end
    self.top.msg:SetShown(#list == 0)
end

local function fill(r, w)
    r.entry = w
    local action = ACTIONS[w.action]
    r.tag:SetText(action[2])
    r.tag:SetTextColor(action[3][1], action[3][2], action[3][3])
    r.icon:SetTexture(w.id and CL.ItemIcon(w.id) or "Interface\\Icons\\INV_Misc_Bag_07")
    if w.all then
        r.name:SetText(#w.all == 1 and "1 kind of thing" or ("%d kinds of things"):format(#w.all))
        r.name:SetTextColor(DIM[1], DIM[2], DIM[3])
    else
        CL.SetItemName(r.name, { id = w.id, name = D.Name(w.id) })
        if w.n > 1 then r.name:SetText(CL.Number(w.n) .. " " .. r.name:GetText()) end
    end
    r.price:SetText(w.price and CL.Money(w.price) or "")
end

function P:FillBags()
    local l, list = self.left, self.bags
    l.offset = math.max(0, math.min(l.offset, #list - self.ROWS))
    for i, r in ipairs(l.rows) do
        local w = list[i + l.offset]
        r:SetShown(w ~= nil)
        if w then
            fill(r, w)
            r.worth:SetText(w.worth > 0 and CL.Money(w.worth) or w.action == "buy" and "+" .. CL.Money(w.profit) or "")
        end
    end
    l.back:SetShown(self.skipped > 0)
    l.back.label:SetText(("%d left out. Click to take %s back."):format(self.skipped, self.skipped == 1 and "it" or "them"))
    l.sum:SetText(self.sum > 0 and CL.Money(self.sum) or "")
    l.msg:SetText(#list > 0 and "" or "Nothing to sell in your bags.")
end

function P:FillFinds()
    local r, house, list = self.right, scanned(), self:Finds()
    r.offset = math.max(0, math.min(r.offset, #list - self.FINDS))
    for i, w in ipairs(r.rows) do
        local f = list[i + r.offset]
        w:SetShown(f ~= nil)
        if f then
            w.entry = f
            w.icon:SetTexture(CL.ItemIcon(f.id))
            CL.SetItemName(w.name, { id = f.id, name = D.Name(f.id) })
            if f.n and f.n > 1 then w.name:SetText(CL.Number(f.n) .. " " .. w.name:GetText()) end
            w.price:SetText(CL.Money(f.price))
            w.gain:SetText("+" .. CL.Money(f.gain))
            local c = f.vendor and GREEN or WHITE
            w.gain:SetTextColor(c[1], c[2], c[3])
        end
    end
    r.when:SetText(not house and "" or self.queue and ("asking vendors: %d%%"):format(math.floor(self.done * 100)) or "scan of " .. CL.When(house.at))
    r.msg:SetText(#list > 0 and "" or not house and "Do a full scan in Goldwright at the auction house. What a vendor pays more for shows here."
        or self.queue and "" or "Nothing in this scan. Bargains go fast: look again after your next one.")
end

function P:Refresh()
    if not (self.page and self.page:IsVisible()) then return end
    self:Appraise()
    self.bags, self.sum = self:Bags()
    local last = self.bags[#self.bags]
    if self.apart and last and last.all then -- the vendor's things one by one
        self.bags[#self.bags] = nil
        for _, w in ipairs(last.all) do self.bags[#self.bags + 1] = w end
    end
    self:FillTop()
    self:FillBags()
    self:FillFinds()
end

---------------------------------------------------------------------------
-- The list at the auction house
---------------------------------------------------------------------------

local BOX_W, BOX_ROW = 268, 23

function P:CreateBox()
    local f = CL.Panel(UIParent, 0.88, 1, "Frame", "CopperlinePlanBox")
    f:Hide()
    f:SetWidth(BOX_W)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    if f.SetDontSavePosition then f:SetDontSavePosition(true) end
    self.box = f
    local moving
    local function movable(owner)
        owner:RegisterForDrag("LeftButton")
        owner:SetScript("OnDragStart", function() if IsShiftKeyDown() then moving = true; GameTooltip:Hide(); f:StartMoving() end end)
        owner:SetScript("OnDragStop", function()
            if not moving then return end
            moving = nil
            f:StopMovingOrSizing()
            CL.db.plan.pos = { f:GetLeft() * f:GetScale(), f:GetTop() * f:GetScale() }
            P:Restyle()
        end)
    end
    movable(f)
    local title = text(f, "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", 9, -7)
    title:SetText("What to do with your bags")
    local x = CL.CloseButton(f, "Hide", "Turn it on again in Settings.", function() CL.Set("plan", false); P:RefreshBox() end)
    x:SetPoint("TOPRIGHT", -5, -5)
    f.rows = {}
    for i = 1, self.BOX do
        local r = CreateFrame("Button", nil, f)
        r:SetSize(BOX_W - 2, BOX_ROW)
        r:SetPoint("TOPLEFT", 1, -24 - (i - 1) * BOX_ROW)
        CL.Highlight(r)
        r.icon = CL.Icon(r, 19)
        r.icon:SetPoint("LEFT", 8, 0)
        r.name = text(r, "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 32, 0)
        r.name:SetWidth(120)
        r.tag = text(r, "GameFontHighlightSmall")
        r.tag:SetPoint("LEFT", 158, 0)
        r.price = text(r, "GameFontHighlightSmall", "RIGHT")
        r.price:SetPoint("RIGHT", -9, 0)
        movable(r)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnClick", function(_, button) bagClicked(r.entry, button) end)
        r:SetScript("OnEnter", function() bagTip(r, r.entry, "ANCHOR_LEFT") end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.rows[i] = r
    end
    f.foot = CreateFrame("Button", nil, f)
    f.foot:SetSize(BOX_W - 18, 30)
    f.foot:SetPoint("BOTTOMLEFT", 9, 5)
    f.foot.one = text(f.foot, "GameFontHighlightSmall")
    f.foot.one:SetPoint("TOPLEFT", 0, -2)
    f.foot.two = text(f.foot, "GameFontDisableSmall")
    f.foot.two:SetPoint("TOPLEFT", 0, -16)
    f.foot:SetScript("OnClick", function() CL.Window:Show("plan") end)
    self:Restyle()
end

function P:Restyle()
    local f, p, scale = self.box, CL.db.plan.pos, CL.Get("box") / 100
    if not f then return end
    f:SetScale(scale)
    f:SetBackdropColor(0.06, 0.045, 0.03, math.max(0.6, CL.Get("back") / 100))
    f:ClearAllPoints()
    if p then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1] / scale, p[2] / scale) else f:SetPoint("RIGHT", UIParent, "RIGHT", -30, 40) end
end

-- Shown while the auction house is open, with something to do.
function P:RefreshBox()
    if not (self.open and CL.Get("plan")) then
        if self.box then self.box:Hide() end
        return
    end
    local list, sum = self:Bags()
    local finds, gain = self:Finds(), 0
    for _, w in ipairs(finds) do gain = gain + w.gain end
    if #list == 0 and #finds == 0 then
        if self.box then self.box:Hide() end
        return
    end
    if not self.box then self:CreateBox() end
    local f = self.box
    for i, r in ipairs(f.rows) do
        local w = list[i]
        r:SetShown(w ~= nil)
        if w then
            fill(r, w)
            if w.action == "vendor" or w.action == "disenchant" then r.price:SetText(CL.Money(w.worth)) end
        end
    end
    local at = D.PricesAt()
    f.foot.one:SetText((sum > 0 and "Listing brings in " .. CL.Money(sum) or "") .. (#list > #f.rows and ("  |cffa8967a+%d more|r"):format(#list - #f.rows) or ""))
    f.foot.two:SetText(#finds > 0 and ("|cff59cc6b%s, +%s|r"):format(#finds == 1 and "1 bargain" or #finds .. " bargains", CL.Money(gain))
        or at and D.Now() - at > 7200 and "Prices from " .. CL.When(at) .. ": do a scan first" or at and "Prices from " .. CL.When(at) or "")
    f:SetHeight(24 + math.min(#list, #f.rows) * BOX_ROW + 40)
    f:Show()
end

-- A new price or a scan.
function P:Look()
    self.news = (self.news or 0) + 1
    if self.open then self:Appraise() end
    self:RefreshBox()
end

-- Which character can disenchant.
local function enchanter()
    if IsPlayerSpell and IsPlayerSpell(13262) then CL.db.plan.enchanter = CL.Character() end
end

function P:Start()
    enchanter()
    local e = CreateFrame("Frame")
    for _, event in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }) do pcall(e.RegisterEvent, e, event) end
    e:SetScript("OnEvent", function(_, event)
        P.open = event == "AUCTION_HOUSE_SHOW"
        if P.open then
            enchanter()
            P:Appraise()
        end
        P:RefreshBox()
    end)
end
