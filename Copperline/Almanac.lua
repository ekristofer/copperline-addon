-- Copperline: the Almanac. What each zone gives an hour, from the saved runs of the Tracker: by zone and by item.
-- Nothing is stored here: it is added up from the runs when the page is shown.

local _, CL = ...
local D = CL.Data
local A = { MIN_RUNS = 2, MIN_SECS = 1800, SHORT = 60, STEADY = 5, ROWS = 12, LINES = 9 }
CL.Almanac = A

local GREEN, DIM, GOLD = CL.GREEN, CL.DIM, CL.GOLD
local button, choose = CL.Button, CL.Choose
local function text(parent, font, justify) return CL.Text(parent, font or "GameFontHighlightSmall", justify) end

---------------------------------------------------------------------------
-- What kind of farming: herbs, mining, skinning, mobs, fishing or mixed
---------------------------------------------------------------------------

A.KINDS = { "herbs", "mining", "skinning", "mobs", "fishing", "mixed" }
A.KIND_NAMES = { herbs = "Herbs", mining = "Mining", skinning = "Skinning", mobs = "Mobs", fishing = "Fishing", mixed = "Mixed" }

local KNOWN = {}
for kind, ids in pairs({
    herbs = { 765, 785, 2447, 2449, 2450, 2452, 2453, 3355, 3356, 3357, 3358, 3369, 3818, 3819, 3820, 3821, 4625, 8831, 8836,
        8838, 8839, 8845, 8846, 13463, 13464, 13465, 13466, 13467, 13468, 248821, 248822, 248823, 249399, 249424 },
    mining = { 2770, 2771, 2772, 2775, 2776, 3858, 7911, 10620, 11370, 2835, 2836, 2838, 7912, 12365, 248815 },
    skinning = { 2934, 2318, 2319, 4234, 4304, 8170, 783, 4232, 4235, 8169, 8171, 15412, 15414, 15415, 15416, 15417, 15419, 8154,
        8165, 5784, 5785, 4461, 7286, 7287, 8167, 6470, 6471, 7392, 248824, 248825, 249427, 249428, 249429 },
}) do
    for _, id in ipairs(ids) do KNOWN[id] = kind end
end

-- The trade goods types of the game, for items not listed above. Gems and essences come from anywhere: nil.
local SUBCLASS = { [6] = "skinning", [7] = "mining", [9] = "herbs" }
local function kindOf(id)
    if KNOWN[id] then return KNOWN[id] end
    local get = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not get then return "mobs" end
    local _, _, _, _, _, class, sub = get(id)
    if class == 3 or (class == 7 and (sub == 10 or sub == 4)) then return nil end
    return class == 7 and SUBCLASS[sub] or "mobs"
end

-- items: { { id, n, worth }, ... }. The kind that is most of the value; "mixed" when none is 60% of it.
function A:Guess(items, coins)
    local sum, by = 0, {}
    local function add(kind, x)
        if kind then sum, by[kind] = sum + x, (by[kind] or 0) + x end
    end
    for _, w in ipairs(items) do add(kindOf(w.id), w.worth or w.n * 100) end
    add("mobs", coins or 0)
    for kind, x in pairs(by) do
        if x >= 0.6 * sum and x > 0 then return kind end
    end
    return "mixed"
end

---------------------------------------------------------------------------
-- Adding up the runs
---------------------------------------------------------------------------

-- { zones = most gold an hour first: { { zone, kind, secs, runs, last, made, steady, rate, steadyRate, early, items } },
--   items = { { id, best = zone entry, perHour, rate, places = { { zone entry, perHour, rate } } } } }
-- steady: without items found fewer than 5 times in all, which say little about the next run.
-- prices: "then" or "today", else as the switch says.
function A:Build(prices)
    local T, zones, byKey = CL.Tracker, {}, {}
    for _, run in ipairs(CL.db.tracker.runs) do
        local list, made = T:Saved(run, prices)
        local each, worthThen = {}, {}
        for _, w in ipairs(list) do each[w.id] = w.worth and w.worth / w.n or 0 end
        for _, w in ipairs(run.items or {}) do worthThen[w.id] = w.worth / w.n end
        local legs = run.legs
        if not legs then -- saved before zones were kept apart: all of it in the main zone
            local got = {}
            for _, w in ipairs(list) do got[w.id] = w.n end
            legs = { [run.zone] = { secs = run.secs, coins = run.coins, got = got } }
        end
        for zone, leg in pairs(legs) do
            if leg.secs >= self.SHORT and zone ~= "" then
                local then_ = {}
                for id, n in pairs(leg.got) do then_[#then_ + 1] = { id = id, n = n, worth = worthThen[id] and worthThen[id] * n } end
                local kind = run.kind or self:Guess(then_, leg.coins)
                local key = zone .. "|" .. kind
                local z = byKey[key]
                if not z then
                    z = { key = key, zone = zone, kind = kind, secs = 0, runs = 0, last = 0, coins = 0, made = 0, got = {}, worth = {} }
                    byKey[key] = z
                    zones[#zones + 1] = z
                end
                z.secs, z.runs, z.last = z.secs + leg.secs, z.runs + 1, math.max(z.last, run.at)
                z.coins, z.made = z.coins + (leg.coins or 0), z.made + (leg.coins or 0)
                -- the first beta kept what a run made, but not what each item was worth
                if list[1] and not list[1].worth then z.made = z.made + made - (leg.coins or 0) end
                for id, n in pairs(leg.got) do
                    z.got[id] = (z.got[id] or 0) + n
                    z.worth[id] = (z.worth[id] or 0) + n * (each[id] or 0)
                    z.made = z.made + n * (each[id] or 0)
                end
            end
        end
    end

    local items, byId = {}, {}
    for _, z in ipairs(zones) do
        local hours = z.secs / 3600
        z.steady, z.items = z.made, {}
        for id, n in pairs(z.got) do
            local w = { id = id, n = n, perHour = n / hours, rate = z.worth[id] / hours, rare = n < self.STEADY, zone = z }
            if w.rare then z.steady = z.steady - z.worth[id] end
            z.items[#z.items + 1] = w
            local it = byId[id]
            if not it then
                it = { id = id, places = {} }
                byId[id] = it
                items[#items + 1] = it
            end
            it.places[#it.places + 1] = w
        end
        if z.coins > 0 then z.items[#z.items + 1] = { coins = true, rate = z.coins / hours } end
        table.sort(z.items, function(a, b)
            if a.rate ~= b.rate then return a.rate > b.rate end
            return (a.id or 0) < (b.id or 0)
        end)
        z.rate, z.steadyRate = z.made / hours, z.steady / hours
        z.early = z.runs < self.MIN_RUNS or z.secs < self.MIN_SECS
    end
    table.sort(zones, function(a, b)
        if a.early ~= b.early then return b.early end
        if a.rate ~= b.rate then return a.rate > b.rate end
        return a.key < b.key
    end)
    for _, it in ipairs(items) do
        table.sort(it.places, function(a, b)
            if a.zone.early ~= b.zone.early then return b.zone.early end
            if a.perHour ~= b.perHour then return a.perHour > b.perHour end
            return a.zone.key < b.zone.key
        end)
        it.name = D.Name(it.id)
    end
    table.sort(items, function(a, b) return a.name < b.name end)
    return { zones = zones, items = items }
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

local LIST_W, SIDE_W, ROW_H = 290, 434, 25

local function panel(parent, w, x)
    local f = CL.Panel(parent)
    f:SetPoint("TOPLEFT", x, 0)
    f:SetPoint("BOTTOMLEFT", x, 0)
    f:SetWidth(w)
    f:EnableMouseWheel(true)
    f.offset = 0
    f:SetScript("OnMouseWheel", function(_, delta) f.offset = f.offset - delta; A:Fill() end)
    return f
end

local function row(parent, i, top, w, cols, click)
    local r = CreateFrame("Button", nil, parent)
    r:SetSize(w - 2, ROW_H)
    r:SetPoint("TOPLEFT", 1, -top - (i - 1) * ROW_H)
    r.sel = r:CreateTexture(nil, "BACKGROUND")
    r.sel:SetAllPoints()
    r.sel:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.13)
    r.sel:Hide()
    CL.Highlight(r)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(19, 19)
    r.icon:SetPoint("LEFT", 8, 0)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.name = text(r)
    for key, x in pairs(cols) do
        r[key] = text(r, nil, "RIGHT")
        r[key]:SetPoint("RIGHT", x, 0)
    end
    r:SetScript("OnClick", function() click(r) end)
    return r
end

-- The name, with room for an icon in front of it or not.
local function setName(r, icon, name, width, color)
    r.icon:SetShown(icon ~= nil)
    if icon then r.icon:SetTexture(icon) end
    r.name:ClearAllPoints()
    r.name:SetPoint("LEFT", icon and 34 or 10, 0)
    r.name:SetWidth(width - (icon and 24 or 0))
    r.name:SetText(name)
    local c = color or { 1, 1, 1 }
    r.name:SetTextColor(c[1], c[2], c[3])
end

local function money(copper) return copper and copper >= 1 and CL.Money(copper) or "-" end
local function hours(secs)
    if secs < 3600 then return ("%d min"):format(math.floor(secs / 60)) end
    return ("%d h %02d min"):format(math.floor(secs / 3600), math.floor(secs / 60) % 60)
end
-- "41", "3.2" or "0.2": how many an hour
local function amount(n) return n >= 10 and CL.Number(n) or ("%.1f"):format(n) end

function A:Create(window, top)
    local p = CreateFrame("Frame", nil, window)
    p:SetPoint("TOPLEFT", 12, -top)
    p:SetPoint("BOTTOMRIGHT", -12, 34)
    p:Hide()
    self.page, self.by = p, "zones"

    local l = panel(p, LIST_W, 0)
    l.tabs = {}
    for i, v in ipairs({ { "zones", "By zone", 72 }, { "items", "By item", 72 } }) do
        local b = button(l, v[3], v[2], function() A:Show(v[1]) end)
        b:SetPoint("TOPLEFT", 8 + (i - 1) * 76, -7)
        b.by = v[1]
        l.tabs[i] = b
    end
    l.head = text(l, "GameFontDisableSmall", "RIGHT")
    l.head:SetPoint("TOPRIGHT", -11, -13)
    l.rows = {}
    for i = 1, self.ROWS do
        l.rows[i] = row(l, i, 34, LIST_W, { value = -10, tag = -84 }, function(r)
            if A.by == "zones" then A.zone = r.entry.key else A.item = r.entry.id end
            A.side.offset = 0
            A:Fill()
        end)
    end
    l.msg = text(l, "GameFontDisable", "CENTER")
    l.msg:SetPoint("CENTER")
    l.msg:SetWidth(LIST_W - 50)
    if l.msg.SetWordWrap then l.msg:SetWordWrap(true) end
    l.msg:SetText("Every run you stop and save in the Tracker is added up here.")
    self.list = l

    local s = panel(p, SIDE_W, LIST_W + 12)
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetSize(30, 30)
    s.icon:SetPoint("TOPLEFT", 10, -10)
    s.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    s.title = text(s, "GameFontNormalLarge")
    s.title:SetWidth(210)
    s.sub = text(s, "GameFontDisableSmall")
    s.sub:SetWidth(SIDE_W - 60)
    s.prices = {}
    for i, v in ipairs({ { "today", "Today", 50 }, { "then", "That day", 62 } }) do
        local b = button(s, v[3], v[2], function() CL.Tracker:SetPrices(v[1]) end)
        b:SetPoint("TOPRIGHT", i == 1 and -8 or -61, -8)
        b.prices = v[1]
        s.prices[i] = b
    end
    s.label = text(s, "GameFontDisableSmall", "RIGHT")
    s.label:SetPoint("TOPRIGHT", -130, -12)
    s.label:SetText("Prices")
    s.big = text(s, "GameFontHighlightLarge")
    s.big:SetPoint("TOPLEFT", 10, -50)
    s.big:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
    s.note = text(s, "GameFontHighlightSmall", "RIGHT")
    s.note:SetPoint("TOPRIGHT", -10, -54)
    s.chart = button(s, 92, "Open its chart", function() if A.item then CL.Window:Peek(A.item) end end)
    s.chart:SetPoint("TOPRIGHT", -8, -49)
    choose(s.chart, true)
    s.heads = {}
    for i, x in ipairs({ -192, -98, -10 }) do
        s.heads[i] = text(s, "GameFontDisableSmall", "RIGHT")
        s.heads[i]:SetPoint("TOPRIGHT", x - 1, -80)
    end
    s.rows = {}
    for i = 1, self.LINES do
        s.rows[i] = row(s, i, 96, SIDE_W, { one = -192, two = -98, three = -10 }, function(r)
            local w = r.entry
            if w.coins then return end
            if A.by == "zones" then A.by, A.item = "items", w.id else A.by, A.zone = "zones", w.zone.key end
            A.side.offset = 0
            A:Fill()
        end)
        s.rows[i]:SetScript("OnEnter", function(r)
            if r.entry.coins then return end
            GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
            GameTooltip:SetText(A.by == "zones" and D.Name(r.entry.id) or r.entry.zone.zone)
            GameTooltip:AddLine(CL.Number(r.entry.n) .. " in " .. hours(r.entry.zone.secs), 1, 1, 1)
            if r.entry.rare then GameTooltip:AddLine("Found only a few times: too few to count on.", GOLD[1], GOLD[2], GOLD[3], true) end
            if A.by == "items" and r.entry.zone.early then
                GameTooltip:AddLine("Too early to say: needs 2 runs and 30 minutes.", GOLD[1], GOLD[2], GOLD[3], true)
            end
            GameTooltip:AddLine(A.by == "zones" and "Click: where else you find it" or "Click: all of this zone", DIM[1], DIM[2], DIM[3])
            GameTooltip:Show()
        end)
        s.rows[i]:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    self.side = s
end

function A:Show(by)
    self.by = by
    self.list.offset, self.side.offset = 0, 0
    self:Fill()
end

-- An item picked in the search box, dragged in or linked.
function A:Find(id)
    for _, it in ipairs(self:Build().items) do
        if it.id == id then
            self.by, self.item, self.side.offset = "items", id, 0
            return true
        end
    end
    CL.Print("You haven't found " .. D.Name(id) .. " on a saved run yet.")
end

function A:Refresh()
    self.data = self:Build()
    self:Fill()
end

local function pick(list, key, value)
    for _, e in ipairs(list) do if e[key] == value then return e end end
    return list[1]
end

function A:Fill()
    local data, l, s, zones = self.data, self.list, self.side, self.by == "zones"
    local entries = zones and data.zones or data.items
    local chosen = zones and pick(entries, "key", self.zone) or not zones and pick(entries, "id", self.item) or nil
    if chosen and zones then self.zone = chosen.key elseif chosen then self.item = chosen.id end
    for _, b in ipairs(l.tabs) do choose(b, b.by == self.by) end
    l.head:SetText(#entries == 0 and "" or zones and "Gold an hour" or "Best an hour")
    l.offset = math.max(0, math.min(l.offset, #entries - self.ROWS))
    for i, r in ipairs(l.rows) do
        local e = entries[i + l.offset]
        r:SetShown(e ~= nil)
        if e then
            r.entry = e
            r.sel:SetShown(e == chosen)
            if zones then
                setName(r, nil, e.zone, 146, e.early and DIM or nil)
                r.tag:SetText(self.KIND_NAMES[e.kind])
                r.value:SetText(money(e.rate))
            else
                setName(r, CL.ItemIcon(e.id), e.name, 190)
                r.tag:SetText("")
                r.value:SetText(amount(e.places[1].perHour))
            end
            r.tag:SetTextColor(DIM[1], DIM[2], DIM[3])
            local c = zones and (e.early and DIM or GREEN) or { 1, 1, 1 }
            r.value:SetTextColor(c[1], c[2], c[3])
        end
    end
    l.msg:SetShown(#entries == 0)
    s:SetShown(chosen ~= nil)
    if not chosen then return end

    for _, b in ipairs(s.prices) do choose(b, b.prices == CL.db.tracker.prices) end
    s.icon:SetShown(not zones)
    s.title:ClearAllPoints()
    s.title:SetPoint("TOPLEFT", zones and 10 or 48, -10)
    s.sub:ClearAllPoints()
    s.sub:SetPoint("TOPLEFT", zones and 10 or 48, -31)
    s.chart:SetShown(not zones)
    local lines
    if zones then
        lines = chosen.items
        s.title:SetText(chosen.zone)
        s.sub:SetText(("%s, %d %s, %s, last %s"):format(self.KIND_NAMES[chosen.kind], chosen.runs, chosen.runs == 1 and "run" or "runs",
            hours(chosen.secs), CL.DateOf(chosen.last)))
        s.big:SetText(money(chosen.rate) .. "|cffa8967a an hour|r")
        if chosen.early then
            s.note:SetText("Too early to say: needs 2 runs and 30 minutes")
            s.note:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        else
            s.note:SetText(chosen.steadyRate < 0.95 * chosen.rate and money(chosen.steadyRate) .. " without rare finds" or "")
            s.note:SetTextColor(DIM[1], DIM[2], DIM[3])
        end
    else
        lines = chosen.places
        local signal, now = D.Signal(chosen.id), D.Latest(chosen.id)
        s.icon:SetTexture(CL.ItemIcon(chosen.id))
        s.title:SetText(chosen.name)
        s.sub:SetText(signal and CL.SignalText(signal) or "")
        s.big:SetText(now and CL.Money(now.price) .. "|cffa8967a each today|r" or "")
        s.note:SetText("")
    end
    s.heads[1]:SetText("Found an hour")
    s.heads[2]:SetText(zones and "Each" or "Gold an hour")
    s.heads[3]:SetText(zones and "Gold an hour" or "Time there")
    s.offset = math.max(0, math.min(s.offset, #lines - self.LINES))
    for i, r in ipairs(s.rows) do
        local w = lines[i + s.offset]
        r:SetShown(w ~= nil)
        if w then
            r.entry = w
            if w.coins then
                setName(r, "Interface\\Icons\\INV_Misc_Coin_01", "Looted coins", 180)
                r.one:SetText("")
                r.two:SetText("")
                r.three:SetText(money(w.rate))
            elseif zones then
                setName(r, CL.ItemIcon(w.id), "", 180)
                CL.SetItemName(r.name, { id = w.id, name = D.Name(w.id) })
                r.one:SetText(amount(w.perHour))
                r.two:SetText(money(w.rate / w.perHour))
                r.three:SetText(money(w.rate))
            else
                setName(r, nil, w.zone.zone .. "  |cffa8967a" .. self.KIND_NAMES[w.zone.kind] .. "|r", 190, w.zone.early and DIM or nil)
                r.one:SetText(amount(w.perHour))
                r.two:SetText(money(w.rate))
                r.three:SetText(hours(w.zone.secs))
            end
            local c = w.rare and GOLD or { 1, 1, 1 }
            r.one:SetTextColor(c[1], c[2], c[3])
        end
    end
end
