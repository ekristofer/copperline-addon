-- Copperline: the Tracker. Counts what comes into your bags during a run, and shows what it is worth and how
-- much that is an hour. A page in the window and a small box on screen.
--
-- CopperlineDB.tracker = {
--   mode = "all" (everything that sells) or "list" (only items), items = { { id, name }, ... },
--   prices = "then" or "today": how saved runs are shown, ignore = { [id] = true } left out of "all", screen = show the box, pos = { x, y },
--   current = { [character] = run }, runs = { newest first: { from, at, secs, made, zone, coins, items = { { id, n, worth }, ... },
--   legs = { [zone] = { secs, coins, got } }, kind = set by hand, else the Almanac's guess } } }
-- run = { state = "running" or "paused", secs = counted so far, since = running from, coins = looted copper,
--   got = { [id] = n }: everything, whatever the mode, so the mode and what is left out can change during a run,
--   zones = { [zone] = copper }, legs = { [zone] = { secs, coins, got } }: the same, zone by zone,
--   mark = the seconds already given to a zone, began = server time,
--   out = when you logged out: until the Tracker is up again the clock stands still,
--   away = true while it is paused because the game marked you as away }

local _, CL = ...
local D = CL.Data
local T = { CUT = 0.05, MAX_RUNS = 300, AWAY = 300, IDLE = 300, ROWS = 11, RUN_ROWS = 7, CELLS = 5 }
CL.Tracker = T

local GREEN, DIM, GOLD, EDGE = CL.GREEN, CL.DIM, CL.GOLD, CL.EDGE
local text, panel, choose = CL.Text, CL.Panel, CL.Choose

---------------------------------------------------------------------------
-- The bags
---------------------------------------------------------------------------

-- { [itemID] = count }, { [itemID] = true for soulbound }; nil while the bags can't be read (loading screens).
function T:Bags()
    local count, bound, slots = {}, {}, 0
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        local n = C_Container.GetContainerNumSlots(bag) or 0
        slots = slots + n
        for slot = 1, n do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                count[info.itemID] = (count[info.itemID] or 0) + (info.stackCount or 1)
                if info.isBound then bound[info.itemID] = true end
            end
        end
    end
    if slots > 0 then return count, bound end
end

-- Things taken from the mail, a vendor, the auction house, the bank or a trade weren't found on the run, and what
-- you craft is made of things that were counted already.
local WINDOWS = { "MailFrame", "MerchantFrame", "AuctionHouseFrame", "AuctionFrame", "BankFrame", "GuildBankFrame", "TradeFrame",
    "ProfessionsFrame", "TradeSkillFrame", "CraftFrame" }
function T:Busy()
    for _, name in ipairs(WINDOWS) do
        local f = _G[name]
        if type(f) == "table" and f.IsShown and f:IsShown() then self.busyAt = GetTime() return true end
    end
    return self.busyAt ~= nil and GetTime() - self.busyAt < 2 -- the last items can arrive just after it closes
end

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------

function T:Tracking(id)
    for i, w in ipairs(CL.db.tracker.items) do
        if w.id == id then return i end
    end
end

function T:Add(id, name)
    if self:Tracking(id) then return end
    table.insert(CL.db.tracker.items, { id = id, name = name or D.Name(id) })
end

function T:Remove(id)
    local i = self:Tracking(id)
    if i then table.remove(CL.db.tracker.items, i) end
    self:Refresh()
end

-- What disenchanting one of an item brings in, on average and after the cut, and what it gives: { { item, chance,
-- min, max }, ... }. Goldwright knows that; nil when the item can't be disenchanted or Goldwright doesn't say.
local gives = {}
function T:Disenchant(id)
    if gives[id] == nil then
        local quality = select(2, CL.ItemInfo(id))
        if not quality then return nil end -- the game is still looking it up
        local ok, answer = pcall(function() return Goldwright.DisenchantOutcome(id) end)
        gives[id] = quality >= 2 and ok and type(answer) == "table" and answer or false
    end
    local sum = 0
    for _, g in ipairs(gives[id] or {}) do
        local now = D.Latest(g.item)
        if now then sum = sum + g.chance * (g.min + g.max) / 2 * now.price end
    end
    if sum > 0 then return sum * (1 - self.CUT), gives[id] end
end

-- What one of an item brings in, and how: "ah" (after the cut), "disenchant" or "vendor". 0 when it can't be sold.
-- The auction price only counts for things that sell regularly, or that you chose yourself: a rare green
-- listed at 50 gold isn't 50 gold made. How regularly is a setting. Green gear counts at what disenchanting it
-- gives: nobody knows how often it really sells.
-- auction: the auction price counts whatever the sales, as it did when the run was saved. "always": for green gear too.
function T:Each(id, auction)
    local now, _, quality, vendor = D.Latest(id), CL.ItemInfo(id)
    vendor = vendor or 0
    local chosen = CL.db.tracker.mode == "list" and self:Tracking(id)
    local mine = auction or chosen
    if quality == 2 and auction ~= "always" and not chosen then
        local value = self:Disenchant(id)
        if value then return math.max(value, vendor), value >= vendor and "disenchant" or "vendor" end
    end
    if now and (mine or (D.SoldPerDay(id) or 0) >= CL.Get("sales")) then
        local net = now.price * (1 - self.CUT)
        if net >= vendor then return net, "ah" end
    end
    return vendor, "vendor"
end

function T:Counts(id, each)
    local t = CL.db.tracker
    if t.mode == "list" then return self:Tracking(id) ~= nil end
    return not t.ignore[id] and each >= CL.Get("least")
end

-- What a table of counts holds that counts now: { { id, n, each, worth, from }, ... } most valuable first, and the sum.
function T:Value(count, bound)
    local out, sum = {}, 0
    for id, n in pairs(count) do
        local each, from = self:Each(id)
        if n > 0 and self:Counts(id, each) and not (bound and bound[id]) then
            out[#out + 1] = { id = id, n = n, each = each, worth = each * n, from = from }
            sum = sum + each * n
        end
    end
    table.sort(out, function(a, b)
        if a.worth ~= b.worth then return a.worth > b.worth end
        return a.id < b.id
    end)
    return out, sum
end

-- Leaves an item out of "everything", in this run and later ones, or takes it back.
function T:Ignore(id, on)
    CL.db.tracker.ignore[id] = on and true or nil
    self:Refresh()
end

function T:SetMode(mode)
    CL.db.tracker.mode = mode
    self:Refresh()
end

---------------------------------------------------------------------------
-- The run
---------------------------------------------------------------------------

local character = function() return CL.Character() end -- defined later

function T:Run() return CL.db.tracker.current[character()] end

function T:Elapsed(run)
    return run.secs + (run.state == "running" and not run.out and math.max(0, D.Now() - run.since) or 0)
end

-- Looted coins are always written down, so the setting can change during a run.
function T:Coins(run) return CL.Get("coins") and run.coins or 0 end

-- The items of a run (as Value gives them) and what it made in all, looted coins included.
function T:Result(run)
    local list, sum = self:Value(run.got)
    return list, sum + self:Coins(run)
end

-- The one find that is more than half of everything made, if there is one: it says little about the zone.
function T:Lucky(list, made)
    local n, best = 0, nil
    for _, w in ipairs(list) do
        local each = w.worth / w.n
        n = n + w.n
        if each > made / 2 then best = w end
    end
    return n >= 5 and best or nil
end

-- Each() for saved runs, remembered for a few seconds: many runs hold the same items.
function T:Today(id, auction)
    local now, key = D.Now(), auction and id or -id
    if not self.memo or now - self.memoAt >= 5 or now < self.memoAt then self.memo, self.memoAt = {}, now end
    local m = self.memo[key]
    if not m then
        m = { self:Each(id, auction) }
        self.memo[key] = m
    end
    return m[1], m[2]
end

-- The kind of farming of a saved run: yours, else a guess from what it brought.
function T:Kind(run) return run.kind or CL.Almanac:Guess(run.items or self:Saved(run), run.coins) end

function T:NextKind(run)
    local kinds, now = CL.Almanac.KINDS, self:Kind(run)
    for i, kind in ipairs(kinds) do
        if kind == now then run.kind = kinds[i % #kinds + 1] break end
    end
    self:Refresh()
end

-- A saved run at that day's prices or today's, as the switch says: its items { id, n, worth, from }, most
-- valuable first, and what it made. Runs from the first beta kept only the counts, so their items have no
-- worth of that day. prices: "then" or "today", whatever the switch says.
function T:Saved(run, prices)
    local today, list, sum = (prices or CL.db.tracker.prices) == "today", {}, run.coins or 0
    if run.items and not today then return run.items, run.made end
    for id, n in pairs(run.got or {}) do list[#list + 1] = { id = id, n = n } end
    for _, w in ipairs(run.items or {}) do list[#list + 1] = { id = w.id, n = w.n, from = w.from } end
    if today then
        for _, w in ipairs(list) do
            local each, from = self:Today(w.id, w.from == "ah")
            w.worth, w.from = each * w.n, from
            sum = sum + w.worth
        end
    end
    table.sort(list, function(a, b)
        local x, y = a.worth or a.n, b.worth or b.n
        if x ~= y then return x > y end
        return a.id < b.id
    end)
    return list, today and sum or run.made
end

function T:SetPrices(prices)
    CL.db.tracker.prices, self.memo = prices, nil
    self:Changed()
end

-- The latest earlier run in a zone that was long enough to say something.
function T:LastIn(zone)
    for _, run in ipairs(CL.db.tracker.runs) do
        if run.zone == zone and run.secs >= 300 then return run end
    end
end

-- Copper an hour; nil in the first minute, when it says nothing yet.
function T:PerHour(made, secs)
    return secs >= 60 and made / secs * 3600 or nil
end

-- What stands there instead of the gold an hour of a run, and why: a countdown in the first minute, or nothing found.
local function noRate(run, made, secs)
    if not run then return "-", "Press Start to see what an hour is worth." end
    if secs < 60 then
        return ("in %d s"):format(math.ceil(60 - secs)), "Gold an hour shows after the first minute."
    end
    if made < 1 then return "nothing yet", "Gold an hour shows when you have found something that sells." end
end

-- What the last run in a zone made an hour, as text, or nil.
function T:Before(zone)
    local last = self:LastIn(zone)
    return last and CL.Money(self:PerHour(select(2, self:Saved(last)), last.secs))
end

local function here() return (GetRealZoneText and GetRealZoneText()) or "" end

-- The zone where most of it was found, else where you are.
function T:Zone(run)
    local best, most
    for zone, value in pairs(run.zones) do
        if not most or value > most then best, most = zone, value end
    end
    return best or here()
end

-- The part of a run in one zone. A run from before zones were kept apart starts with all it had in its main zone.
function T:Leg(run, zone)
    if not run.legs then
        run.legs, run.mark = {}, run.secs
        if run.secs > 0 or next(run.got) then
            local got = {}
            for id, n in pairs(run.got) do got[id] = n end
            run.legs[self:Zone(run)] = { secs = run.secs, coins = run.coins or 0, got = got }
        end
    end
    run.legs[zone] = run.legs[zone] or { secs = 0, coins = 0, got = {} }
    return run.legs[zone]
end

-- Gives the time since the last look to the zone you are in, and returns that part of the run.
function T:Mark(run)
    local zone = here()
    if zone == "" then zone = run.lastZone or "" end -- loading screens
    run.lastZone = zone
    local leg, secs = self:Leg(run, zone), self:Elapsed(run)
    leg.secs = leg.secs + math.max(0, secs - (run.mark or 0))
    run.mark = secs
    return leg
end

-- Compares the bags with the last look and adds what is new to the run.
function T:Check()
    local count, bound = self:Bags()
    if not count then return end
    local last, run = self.last, self:Run()
    self.last, self.bound = count, bound
    if last and run and run.state == "running" and not self:Busy() then
        local zone, leg = here(), self:Mark(run)
        for id, n in pairs(count) do
            local new = n - (last[id] or 0)
            if new > 0 and not bound[id] then
                self.found = D.Now()
                run.got[id] = (run.got[id] or 0) + new
                leg.got[id] = (leg.got[id] or 0) + new
                local each = self:Each(id)
                if self:Counts(id, each) then run.zones[zone] = (run.zones[zone] or 0) + each * new end
            end
        end
    end
    self:Refresh()
    if CL.Home.page and CL.Home.page:IsVisible() then CL.Home:FillSell() end
    CL.Plan:RefreshBox()
    if CL.Plan.page and CL.Plan.page:IsVisible() then CL.Plan:Refresh() end
end

-- Coins: every rise in your money during a run, with the same exceptions as items.
function T:CheckMoney()
    local money = GetMoney()
    local last, run = self.money, self:Run()
    self.money = money
    if last and money > last and run and run.state == "running" and not self:Busy() then
        self.found = D.Now()
        run.coins = (run.coins or 0) + money - last
        local leg = self:Mark(run)
        leg.coins = leg.coins + money - last
        local zone = here()
        run.zones[zone] = (run.zones[zone] or 0) + money - last
        self:Refresh()
    end
end

-- After a start, a stop or other prices: the other pages show runs too.
function T:Changed()
    self:Refresh()
    if CL.Window.page ~= "tracker" then CL.Window:Refresh() end
end

-- Start, pause or carry on.
function T:Toggle()
    local run = self:Run()
    if not run then
        run = { secs = 0, got = {}, zones = {}, legs = {}, mark = 0, began = D.Now() }
        CL.db.tracker.current[character()] = run
    end
    if run.state == "running" then
        self:Mark(run)
        run.secs, run.state, run.since, run.out = self:Elapsed(run), "paused", nil, nil
    else
        self.last, self.bound = self:Bags() -- what you have now isn't part of it
        self.money = GetMoney()
        self.viewing = nil
        run.state, run.since, run.out = "running", D.Now(), nil
    end
    run.away = nil
    self:Clock()
    self:Changed()
end

-- How long you had been standing still without finding anything, at most the 5 minutes the game takes to mark you as away.
function T:Idle(run)
    if self.moving then return 0 end
    local last = math.max(run.since or 0, self.stopped or 0, self.found or 0)
    return math.max(0, math.min(D.Now() - last, self.IDLE))
end

-- Away: pauses the run as of when you stopped. Back: carries on, unless you did something with it meanwhile.
function T:Away(away)
    local run = self:Run()
    if not run then return end
    if away and run.state == "running" and CL.Get("away") then
        local leg, idle = self:Mark(run), self:Idle(run)
        self:Toggle()
        leg.secs, run.secs = math.max(0, leg.secs - idle), math.max(0, run.secs - idle)
        run.mark, run.away = run.secs, true
        self:Refresh()
    elseif not away and run.away then
        self:Toggle()
    end
end

-- Ends the run and keeps it under Earlier runs, unless nothing happened.
function T:Stop()
    local run = self:Run()
    if not run then return end
    self:Mark(run)
    local secs = self:Elapsed(run)
    local list, made = self:Result(run)
    if made > 0 or secs >= 60 then
        -- kept as it was worth now, so later prices don't change it
        local items = {}
        local counts, legs = {}, {}
        for i, w in ipairs(list) do
            items[i] = { id = w.id, n = w.n, worth = w.worth, from = w.from }
            counts[w.id] = true
        end
        for zone, leg in pairs(run.legs) do
            local got = {}
            for id, n in pairs(leg.got) do if counts[id] then got[id] = n end end
            legs[zone] = { secs = leg.secs, coins = self:Coins(leg), got = got }
        end
        local runs = CL.db.tracker.runs
        table.insert(runs, 1, { at = D.Now(), secs = secs, made = made, zone = self:Zone(run), coins = self:Coins(run), items = items,
            legs = legs, from = run.began })
        for i = #runs, self.MAX_RUNS + 1, -1 do runs[i] = nil end
    end
    CL.db.tracker.current[character()] = nil
    self:Clock()
    self:Changed()
end

-- Ticks once a second, only during a run.
function T:Clock()
    local run = self:Run()
    local on = run ~= nil and run.state == "running"
    if on and not self.ticker then
        self.ticker = C_Timer.NewTicker(1, function()
            T.hold = T:Busy()
            T:Mark(T:Run())
            if D.Now() % 10 == 0 then T:RefreshPage() end
            T:Tick()
        end)
    elseif not on and self.ticker then
        self.ticker:Cancel()
        self.ticker = nil
    end
end

function T:Start()
    local run = self:Run()
    if run and run.out then
        -- a reload carries on; after a longer break it waits for you
        if run.state == "running" then
            if D.Now() - run.out > self.AWAY then run.state, run.since = "paused", nil else run.since = D.Now() end
        end
        run.out = nil
    end
    if run then run.away = nil end
    if not self.last then self.last, self.bound = self:Bags() end -- unless a run was started already
    self.money = self.money or GetMoney()
    local e = CreateFrame("Frame")
    e:RegisterEvent("BAG_UPDATE_DELAYED")
    e:RegisterEvent("PLAYER_MONEY")
    for _, event in ipairs({ "PLAYER_FLAGS_CHANGED", "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING" }) do pcall(e.RegisterEvent, e, event) end
    e:SetScript("OnEvent", function(_, event, unit)
        if event == "PLAYER_MONEY" then
            T:CheckMoney()
        elseif event == "PLAYER_STARTED_MOVING" then
            T.moving = true
        elseif event == "PLAYER_STOPPED_MOVING" then
            T.moving, T.stopped = nil, D.Now()
        elseif event == "PLAYER_FLAGS_CHANGED" then
            if unit == "player" then T:Away(UnitIsAFK("player") and true or false) end
        else
            T:Check()
        end
    end)
    self:Clock()
    self:Changed()
end

function T:Logout()
    local run = self:Run()
    if run and run.state == "running" and not run.out then
        self:Mark(run)
        run.secs, run.since, run.out = self:Elapsed(run), D.Now(), D.Now()
    end
end

---------------------------------------------------------------------------
-- Widgets
---------------------------------------------------------------------------

-- "12:34" or "1:02:03"
function CL.Clock(secs)
    secs = math.floor(secs)
    local h, m, s = math.floor(secs / 3600), math.floor(secs / 60) % 60, secs % 60
    if h > 0 then return ("%d:%02d:%02d"):format(h, m, s) end
    return ("%d:%02d"):format(m, s)
end

local function money(copper) return copper and copper >= 1 and CL.Money(copper) or "-" end

local function stateOf(run)
    if not run then return "ready", DIM, "Start" end
    if run.state == "running" then return "running", GREEN, "Pause" end
    return run.away and "paused, you are away" or "paused", GOLD, "Resume"
end

---------------------------------------------------------------------------
-- The box on screen
---------------------------------------------------------------------------

local BOX_W, CELL_W = 236, 44

function T:CreateBox()
    local f = panel(UIParent, 0.88, 1)
    f:Hide()
    f:SetSize(BOX_W, 100)
    f:SetFrameStrata("LOW")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    if f.SetDontSavePosition then f:SetDontSavePosition(true) end
    self.box = f
    local moving
    local function movable(owner)
        owner:RegisterForDrag("LeftButton")
        owner:SetScript("OnDragStart", function()
            if IsShiftKeyDown() then moving = true; GameTooltip:Hide(); f:StartMoving() end
        end)
        owner:SetScript("OnDragStop", function()
            if not moving then return end
            moving = nil
            f:StopMovingOrSizing()
            CL.db.tracker.pos = { f:GetLeft() * f:GetScale(), f:GetTop() * f:GetScale() } -- screen units
            T:Restyle()
        end)
    end
    movable(f)
    self:Restyle()

    f.zone = text(f, "GameFontNormalSmall")
    f.zone:SetPoint("TOPLEFT", 9, -7)
    f.state = text(f, "GameFontHighlightSmall", "RIGHT")
    f.state:SetPoint("TOPRIGHT", -24, -7)
    local x = CL.CloseButton(f, "Hide", "Turn it on again on the Tracker page or in Settings. A run keeps going.", function() T:SetScreen(false) end)
    x:SetPoint("TOPRIGHT", -5, -5)
    f.clock = text(f, "GameFontHighlightLarge")
    f.clock:SetPoint("TOPLEFT", 9, -24)
    f.rate = text(f, "GameFontHighlight", "RIGHT")
    f.rate:SetPoint("TOPRIGHT", -9, -26)
    f.rate:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
    f.cells = {}
    for i = 1, T.CELLS do
        local c = CreateFrame("Button", nil, f)
        c:SetSize(CELL_W, 20)
        c:SetPoint("TOPLEFT", 9 + (i - 1) * CELL_W, -46)
        c.icon = c:CreateTexture(nil, "ARTWORK")
        c.icon:SetSize(17, 17)
        c.icon:SetPoint("LEFT")
        c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        c.n = text(c, "GameFontHighlightSmall")
        c.n:SetPoint("LEFT", 20, 0)
        movable(c)
        c:SetScript("OnClick", function() if not IsShiftKeyDown() then T:Open() end end)
        c:SetScript("OnEnter", function() T:ItemTooltip(c, c.item, T:Run()) end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.cells[i] = c
    end
    f.more = text(f, "GameFontDisableSmall")
    f.more:SetPoint("TOPLEFT", 9, -69)
    f.made = text(f, "GameFontHighlight")
    f.made:SetPoint("BOTTOMLEFT", 9, 11)
    f.stop = CL.Button(f, 44, "Stop", function() T:Stop() end)
    f.stop:SetPoint("BOTTOMRIGHT", -8, 7)
    f.go = CL.Button(f, 58, "Start", function() T:Toggle() end, true)
    f.go:SetPoint("BOTTOMRIGHT", -56, 7)
end

-- Size, background and place of the box, from the settings.
function T:Restyle()
    local f, p, scale = self.box, CL.db.tracker.pos, CL.Get("box") / 100
    if not f then return end
    f:SetScale(scale)
    f:SetBackdropColor(0.06, 0.045, 0.03, CL.Get("back") / 100)
    f:ClearAllPoints()
    if p then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1] / scale, p[2] / scale) else f:SetPoint("TOP", UIParent, "TOP", 0, -90) end
end

function T:SetScreen(on)
    CL.db.tracker.screen = on
    self:Refresh()
end

-- Opens the window on the Tracker page.
function T:Open()
    CL.Window:Show("tracker")
end

-- w: an item from Value; run: the run it is in, for the gold an hour; old: a saved run.
function T:ItemTooltip(owner, w, run, old)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(D.Name(w.id))
    GameTooltip:AddLine(CL.Number(w.n) .. (w.worth and " for " .. money(w.worth) or ""), 1, 1, 1)
    local secs = run and (old and run.secs or self:Elapsed(run)) or 0
    local rate = w.worth and self:PerHour(w.worth, secs)
    if rate then GameTooltip:AddLine(money(rate) .. " an hour", GREEN[1], GREEN[2], GREEN[3]) end
    if w.worth and w.n > 0 then
        GameTooltip:AddLine("Each: " .. money(w.worth / w.n)
            .. (w.from == "vendor" and " (vendor price)" or w.from == "disenchant" and " (disenchanted, on average and after the cut)"
                or " (auction house, after the cut)"), DIM[1], DIM[2], DIM[3], true)
    end
    if w.from == "vendor" and not old and D.Latest(w.id) then
        GameTooltip:AddLine(select(2, CL.ItemInfo(w.id)) == 2 and self:Disenchant(w.id) and "A vendor pays more than disenchanting it gives."
            or (D.SoldPerDay(w.id) or 0) < CL.Get("sales") and "It rarely sells at the auction house, so that price isn't used."
            or "A vendor pays more than the auction house.", DIM[1], DIM[2], DIM[3], true)
    end
    GameTooltip:Show()
end

function T:RefreshBox()
    local run, t = self:Run(), CL.db.tracker
    -- before the first run it stays out of the way
    if not (t.screen and (run ~= nil or #t.runs > 0 or #t.items > 0)) then
        if self.box then self.box:Hide() end
        return
    end
    if not self.box then self:CreateBox() end
    local f = self.box
    local list = run and self:Result(run) or {}
    for i, c in ipairs(f.cells) do
        local w = list[i]
        c:SetShown(w ~= nil)
        c.item = w
        if w then
            c.icon:SetTexture(CL.ItemIcon(w.id))
            c.n:SetText(CL.Number(w.n))
        end
    end
    local rest, more = 0, {}
    for i = #f.cells + 1, #list do rest = rest + list[i].worth end
    if rest > 0 then more[1] = ("+%d more, %s"):format(#list - #f.cells, CL.Money(rest)) end
    if run and self:Coins(run) > 0 then more[#more + 1] = "coins " .. CL.Money(run.coins) end
    f.early = run ~= nil and self:Elapsed(run) < 60
    local before = f.early and self:Before(self:Zone(run))
    if before then more = { "last time here " .. before .. " /h" } end
    f.more:SetText(table.concat(more, "   "))
    f:SetHeight(76 + (#list > 0 and 21 or 0) + (#more > 0 and 16 or 0))
    f.more:ClearAllPoints()
    f.more:SetPoint("TOPLEFT", 9, #list > 0 and -69 or -48)
    f:Show()
end

---------------------------------------------------------------------------
-- The page in the window
---------------------------------------------------------------------------

local SIDE_W, ROW_H = 362, 25

local COIN = "Interface\\Icons\\INV_Misc_Coin_01"

local function createItemRow(side, i)
    local r = CreateFrame("Button", nil, side)
    r:SetSize(SIDE_W - 2, ROW_H)
    r:SetPoint("TOPLEFT", 1, -48 - (i - 1) * ROW_H)
    CL.Highlight(r)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 8, 0)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.name = text(r)
    r.name:SetPoint("LEFT", 34, 0)
    r.name:SetWidth(134)
    for key, x in pairs({ got = -154, worth = -90, rate = -24 }) do
        r[key] = text(r, "GameFontHighlightSmall", "RIGHT")
        r[key]:SetPoint("RIGHT", x, 0)
    end
    r.x = CL.CloseButton(r, "Leave it out", nil, function()
        if CL.db.tracker.mode == "list" then T:Remove(r.item.id) else T:Ignore(r.item.id, true) end
    end)
    r.x:SetPoint("RIGHT", -4, 0)
    r.back = CL.Button(r, 62, "Take back", function() T:Ignore(r.item.id, false) end)
    r.back:SetPoint("RIGHT", -8, 0)
    r:SetScript("OnClick", function()
        if CL.Window:TakeCursorItem() or not r.item.id then return end
        CL.Window:Peek(r.item.id)
    end)
    r:SetScript("OnReceiveDrag", function() CL.Window:TakeCursorItem() end)
    r:SetScript("OnEnter", function()
        if r.item.id and r.item.n then T:ItemTooltip(r, r.item, T.viewing or T:Run(), T.viewing) end
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

local function createRunRow(side, i)
    local r = CreateFrame("Button", nil, side)
    r:SetSize(SIDE_W - 2, 22)
    r:SetPoint("TOPLEFT", 1, -44 - (i - 1) * 22)
    r.sel = r:CreateTexture(nil, "BACKGROUND")
    r.sel:SetAllPoints()
    r.sel:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.13)
    CL.Highlight(r)
    r.day = text(r, "GameFontHighlightSmall")
    r.day:SetPoint("LEFT", 9, 0)
    r.day:SetTextColor(DIM[1], DIM[2], DIM[3])
    r.zone = text(r, "GameFontHighlightSmall")
    r.zone:SetPoint("LEFT", 58, 0)
    r.zone:SetWidth(106)
    for key, x in pairs({ time = -148, made = -86, rate = -24 }) do
        r[key] = text(r, "GameFontHighlightSmall", "RIGHT")
        r[key]:SetPoint("RIGHT", x, 0)
    end
    r.x = CL.CloseButton(r, "Delete this run", nil, function()
        if T.viewing == r.run then T.viewing = nil end
        for i, run in ipairs(CL.db.tracker.runs) do
            if run == r.run then table.remove(CL.db.tracker.runs, i) break end
        end
        T:Refresh()
    end, function() return r.run end)
    r.x:SetPoint("RIGHT", -4, 0)
    r:SetScript("OnClick", function() T:View(T.viewing ~= r.run and r.run or nil) end)
    r:SetScript("OnEnter", function()
        GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
        GameTooltip:SetText(r.run.zone .. ", " .. CL.DateOf(r.run.at))
        GameTooltip:AddLine("Click: see what you got", DIM[1], DIM[2], DIM[3])
        if r.lucky then
            GameTooltip:AddLine("More than half came from one " .. D.Name(r.lucky.id) .. ".", GOLD[1], GOLD[2], GOLD[3], true)
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

local function check(parent, label, click)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(22, 22)
    c.label = text(c, "GameFontHighlightSmall")
    c.label:SetPoint("LEFT", c, "RIGHT", 2, 0)
    c.label:SetText(label)
    c:SetScript("OnClick", function() click(c:GetChecked() and true or false) end)
    return c
end

local function heading(parent, label, x, y)
    local h = text(parent, "GameFontDisableSmall", "RIGHT")
    h:SetPoint("TOPRIGHT", x, y)
    h:SetText(label)
end

function T:Create(window, top)
    local p = CreateFrame("Frame", nil, window)
    p:SetPoint("TOPLEFT", 12, -top)
    p:SetPoint("BOTTOMRIGHT", -12, 34)
    p:Hide()
    self.page = p

    -- items
    local l = panel(p)
    l:SetPoint("TOPLEFT")
    l:SetPoint("BOTTOMLEFT")
    l:SetWidth(SIDE_W)
    l.title = text(l, "GameFontNormal")
    l.title:SetPoint("TOPLEFT", 9, -10)
    l.modes = {}
    for i, m in ipairs({ { "list", "Only my list", 84 }, { "all", "Everything", 76 } }) do
        local b = CL.Button(l, m[3], m[2], function() T.leftOut = nil; T:SetMode(m[1]) end)
        b:SetPoint("TOPRIGHT", i == 1 and -8 or -95, -7)
        b.mode = m[1]
        l.modes[i] = b
    end
    heading(l, "Picked up", -155, -33)
    heading(l, "Value", -91, -33)
    heading(l, "An hour", -25, -33)
    l.rows, l.offset = {}, 0
    for i = 1, self.ROWS do l.rows[i] = createItemRow(l, i) end
    l:EnableMouseWheel(true)
    l:SetScript("OnMouseWheel", function(_, delta) l.offset = l.offset - delta; T:RefreshPage() end)
    l.msg = text(l, "GameFontDisable", "CENTER")
    l.msg:SetPoint("CENTER", 0, 30)
    l.msg:SetWidth(SIDE_W - 60)
    if l.msg.SetWordWrap then l.msg:SetWordWrap(true) end
    l.copy = CL.Button(l, 160, "Add my watchlist", function()
        for _, w in ipairs(CL.db.watch) do T:Add(w.id, w.name) end
        T:Refresh()
    end, true)
    l.copy:SetPoint("CENTER", 0, -10)
    l.cap = text(l, "GameFontDisableSmall")
    l.cap:SetPoint("BOTTOMLEFT", 9, 9)
    l.total = text(l, "GameFontHighlight", "RIGHT")
    l.total:SetPoint("BOTTOMRIGHT", -24, 8)
    l.out = CL.Button(l, 110, "", function() T.leftOut = not T.leftOut; l.offset = 0; T:RefreshPage() end)
    l.out:SetPoint("BOTTOMRIGHT", -8, 28)
    self.left = l

    -- this run
    local r = panel(p)
    r:SetPoint("TOPLEFT", SIDE_W + 12, 0)
    r:SetSize(SIDE_W, 146)
    r.title = text(r, "GameFontNormal")
    r.title:SetPoint("TOPLEFT", 9, -8)
    r.title:SetWidth(210)
    r.state = text(r, "GameFontHighlightSmall", "RIGHT")
    r.state:SetPoint("TOPRIGHT", -9, -10)
    for i, v in ipairs({ { "clock", "Time" }, { "made", "Made" }, { "rate", "An hour" } }) do
        local c = text(r, "GameFontDisableSmall")
        c:SetPoint("TOPLEFT", 9 + (i - 1) * 118, -30)
        c:SetText(v[2])
        r[v[1]] = text(r, "GameFontHighlightLarge")
        r[v[1]]:SetPoint("TOPLEFT", 9 + (i - 1) * 118, -44)
    end
    r.rate:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
    r.go = CL.Button(r, 84, "Start", function() T:Toggle() end, true)
    r.go:SetPoint("TOPLEFT", 9, -72)
    r.stop = CL.Button(r, 104, "Stop and save", function() T:Stop() end)
    r.stop:SetPoint("TOPLEFT", 98, -72)
    r.screen = check(r, "Show on screen", function(on) T:SetScreen(on) end)
    r.screen:SetPoint("TOPLEFT", 5, -97)
    r.close = CL.Button(r, 110, "Back to this run", function() T:View(nil) end, true)
    r.close:SetPoint("TOPLEFT", 9, -72)
    r.kind = CL.Button(r, 92, "", function() T:NextKind(T.viewing) end)
    r.kind:SetPoint("TOPLEFT", 124, -72)
    r.kind:SetScript("OnEnter", function()
        GameTooltip:SetOwner(r.kind, "ANCHOR_RIGHT")
        GameTooltip:SetText("What you were farming")
        GameTooltip:AddLine("Guessed from what you got. The Almanac keeps each kind apart. Click to change it.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    r.kind:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.lucky = text(r, "GameFontHighlightSmall")
    r.lucky:SetPoint("TOPLEFT", 9, -102)
    r.lucky:SetWidth(SIDE_W - 20)
    r.lucky:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    r.note = text(r, "GameFontDisableSmall")
    r.note:SetPoint("BOTTOMLEFT", 9, 9)
    r.note:SetWidth(SIDE_W - 20)
    self.right = r

    -- earlier runs
    local e = panel(p)
    e:SetPoint("TOPLEFT", SIDE_W + 12, -156)
    e:SetPoint("BOTTOMLEFT", SIDE_W + 12, 0)
    e:SetWidth(SIDE_W)
    local t3 = text(e, "GameFontNormal")
    t3:SetPoint("TOPLEFT", 9, -8)
    t3:SetText("Earlier runs")
    heading(e, "Time", -149, -28)
    heading(e, "Made", -87, -28)
    -- click An hour for the best runs first, again for the newest
    e.sort = CreateFrame("Button", nil, e)
    e.sort:SetSize(56, 16)
    e.sort:SetPoint("TOPRIGHT", -25, -25)
    e.sort.fs = text(e.sort, "GameFontDisableSmall", "RIGHT")
    e.sort.fs:SetPoint("RIGHT")
    e.sort.fs:SetText("An hour")
    e.sort:SetScript("OnClick", function() T.best = not T.best; e.offset = 0; T:RefreshPage() end)
    e.sort:SetScript("OnEnter", function()
        GameTooltip:SetOwner(e.sort, "ANCHOR_TOP")
        GameTooltip:SetText(T.best and "Click: newest first" or "Click: best first")
        GameTooltip:Show()
    end)
    e.sort:SetScript("OnLeave", function() GameTooltip:Hide() end)
    e.prices = {}
    for i, v in ipairs({ { "today", "Today", 50 }, { "then", "That day", 62 } }) do
        local b = CL.Button(e, v[3], v[2], function() T:SetPrices(v[1]) end)
        b:SetPoint("TOPRIGHT", i == 1 and -8 or -61, -5)
        b.prices = v[1]
        e.prices[i] = b
    end
    local label = text(e, "GameFontDisableSmall", "RIGHT")
    label:SetPoint("TOPRIGHT", -130, -9)
    label:SetText("Prices")
    e.rows, e.offset = {}, 0
    for i = 1, self.RUN_ROWS do e.rows[i] = createRunRow(e, i) end
    e:EnableMouseWheel(true)
    e:SetScript("OnMouseWheel", function(_, delta) e.offset = e.offset - delta; T:RefreshPage() end)
    e.msg = text(e, "GameFontDisable", "CENTER")
    e.msg:SetPoint("CENTER")
    e.msg:SetText("Runs you stop are saved here.")
    self.earlier = e
end

-- Opens a saved run on the page; nil goes back to the current one. The run on screen isn't touched.
function T:View(run)
    self.viewing, self.leftOut = run, nil
    self.left.offset = 0
    self:Refresh()
end

-- The rows on the left: a saved run, what is left out, or the current run.
function T:Rows()
    local t, rows, coins = CL.db.tracker, {}, nil
    if self.viewing then
        for i, w in ipairs((self:Saved(self.viewing))) do rows[i] = w end
        coins = self.viewing.coins
    elseif self.leftOut then
        for id in pairs(t.ignore) do rows[#rows + 1] = { id = id } end
        table.sort(rows, function(a, b) return D.Name(a.id) < D.Name(b.id) end)
        return rows
    else
        local run, seen = self:Run(), {}
        if run then
            rows = self:Result(run)
            coins = self:Coins(run)
        end
        if t.mode == "list" then -- the rest of the list, with nothing yet
            for _, w in ipairs(rows) do seen[w.id] = true end
            for _, w in ipairs(t.items) do
                if not seen[w.id] then rows[#rows + 1] = { id = w.id, name = w.name } end
            end
        end
    end
    if (coins or 0) > 0 then
        local at = #rows + 1
        for i, w in ipairs(rows) do
            if (w.worth or 0) < coins then at = i break end
        end
        table.insert(rows, at, { coins = true, worth = coins })
    end
    return rows
end

function T:RefreshPage()
    if not (self.page and self.page:IsVisible()) then return end
    local l, t, run, old = self.left, CL.db.tracker, self:Run(), self.viewing
    if self.leftOut and (t.mode ~= "all" or not next(t.ignore)) then self.leftOut = nil end
    local rows, secs = self:Rows(), old and old.secs or run and self:Elapsed(run) or 0
    l.title:SetText(old and "What you got" or self.leftOut and "Left out" or "This run")
    l.offset = math.max(0, math.min(l.offset, #rows - self.ROWS))
    for i, r in ipairs(l.rows) do
        local w = rows[i + l.offset]
        r:SetShown(w ~= nil)
        r.item = w
        if w then
            if w.coins then
                r.icon:SetTexture(COIN)
                r.name:SetText("Looted coins")
                r.name:SetTextColor(1, 1, 1)
            else
                r.icon:SetTexture(CL.ItemIcon(w.id))
                CL.SetItemName(r.name, { id = w.id, name = w.name or D.Name(w.id) })
            end
            local out = self.leftOut and not old
            r.got:SetText(out and "" or w.n and CL.Number(w.n) or w.coins and "" or "-")
            r.worth:SetText(out and "" or money(w.worth))
            r.rate:SetText(out and "" or money(w.worth and self:PerHour(w.worth, secs)))
            r.x:SetShown(not old and not out and not w.coins)
            r.back:SetShown(out and true or false)
        end
    end

    for _, b in ipairs(l.modes) do
        b:SetShown(not old)
        choose(b, b.mode == t.mode)
    end
    local left = 0
    for _ in pairs(t.ignore) do left = left + 1 end
    l.out:SetShown(not old and t.mode == "all" and left > 0)
    l.out.fs:SetText(self.leftOut and "Back" or ("Left out: %d"):format(left))
    l.msg:SetText(#rows > 0 and "" or old and "Nothing was picked up."
        or t.mode == "list" and "Add the things you gather: type a name in the box above, or drag an item here."
        or run and "Nothing yet. What you pick up shows here." or "Press Start. Everything you pick up that sells is counted.")
    l.copy:SetShown(#rows == 0 and not old and t.mode == "list" and #CL.db.watch > 0)

    -- under the list: what is in the bags now
    l.cap:SetShown(not old)
    l.total:SetShown(not old)
    if not old then
        local _, sum = self:Value(self.last or {}, self.bound)
        l.cap:SetText(t.mode == "list" and "Your list, in your bags now" or "Everything in your bags now")
        l.total:SetText(money(sum))
    end

    local r = self.right
    r.screen:SetChecked(t.screen)
    r.screen:SetShown(not old)
    r.go:SetShown(not old)
    r.close:SetShown(old ~= nil)
    r.kind:SetShown(old ~= nil)
    if old then r.kind.fs:SetText(CL.Almanac.KIND_NAMES[self:Kind(old)]) end
    r.close.fs:SetText(run and "Back to this run" or "Close")

    local e, runs = self.earlier, {}
    local function price(r)
        if r.made then return end
        local items, made = self:Saved(r.run)
        r.made, r.rate = made, self:PerHour(made, r.run.secs)
        r.lucky = items[1] and items[1].worth and self:Lucky(items, made) or nil
    end
    for i, saved in ipairs(t.runs) do runs[i] = { run = saved, at = i } end
    if self.best then
        for _, r in ipairs(runs) do price(r) end
        table.sort(runs, function(a, b)
            if (a.rate or 0) ~= (b.rate or 0) then return (a.rate or 0) > (b.rate or 0) end
            return a.at < b.at
        end)
    end
    for _, b in ipairs(e.prices) do choose(b, b.prices == t.prices) end
    local sc = self.best and GOLD or DIM
    e.sort.fs:SetTextColor(sc[1], sc[2], sc[3])
    e.offset = math.max(0, math.min(e.offset, #runs - self.RUN_ROWS))
    for i, row in ipairs(e.rows) do
        local saved = runs[i + e.offset]
        row:SetShown(saved ~= nil)
        if saved then
            price(saved)
            row.run, row.lucky = saved.run, saved.lucky
            row.sel:SetShown(saved.run == old)
            row.day:SetText(CL.DateOf(saved.run.at))
            row.zone:SetText(saved.run.zone)
            row.time:SetText(CL.Clock(saved.run.secs))
            row.made:SetText(money(saved.made))
            row.rate:SetText(money(saved.rate))
            local c = row.lucky and GOLD or GREEN
            row.rate:SetTextColor(c[1], c[2], c[3])
        end
    end
    e.msg:SetShown(#runs == 0)
end

-- The clock and the money, on the page and in the box: all that changes every second.
function T:Tick()
    local onBox, onPage = self.box and self.box:IsShown(), self.page and self.page:IsVisible()
    if not (onBox or onPage) then return end
    local run = self:Run()
    local state, color, label = stateOf(run)
    if self.hold and state == "running" then state, color = "not counting", GOLD end -- the mail, a vendor, crafting...
    local secs, list, made = 0, {}, 0
    if run then
        secs = self:Elapsed(run)
        list, made = self:Result(run)
    end
    local zone, rate = run and self:Zone(run) or here(), money(self:PerHour(made, secs))
    local before = secs < 60 and self:Before(zone)
    local wait, why = noRate(run, made, secs)
    if onBox then
        local f = self.box
        if f.early and secs >= 60 then self:RefreshBox() end
        f.clock:SetText(CL.Clock(secs))
        f.go.fs:SetText(label)
        f.stop:SetShown(run ~= nil)
        f.zone:SetText(zone)
        f.zone:SetWidth(state == "not counting" and 122 or 140)
        f.state:SetText(run and run.away and "away" or state)
        f.state:SetTextColor(color[1], color[2], color[3])
        f.rate:SetText(not wait and rate .. "|cffa8967a /h|r" or run and "|cffa8967a" .. (secs < 60 and "/h " or "") .. wait .. "|r"
            or before and "|cffa8967alast time |r" .. before .. "|cffa8967a /h|r" or "")
        f.made:SetText(made >= 1 and money(made) or "")
    end
    if not onPage then return end
    local r, old = self.right, self.viewing
    r.stop:SetShown(run ~= nil and not old)
    if old then
        r.title:SetText(old.zone ~= "" and old.zone or "Earlier run")
        r.state:SetText(CL.DateOf(old.at) .. ", " .. date("%H:%M", old.at))
        r.state:SetTextColor(DIM[1], DIM[2], DIM[3])
        r.clock:SetText(CL.Clock(old.secs))
        list, made = self:Saved(old)
        r.made:SetText(money(made))
        r.rate:SetText(money(self:PerHour(made, old.secs)))
        r.rate:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
        r.note:SetText(CL.db.tracker.prices == "today" and "At today's prices, after the auction house cut."
            or old.items and "At that day's prices, after the auction house cut."
            or "From the first beta, which didn't save the value of each item.")
    else
        r.title:SetText("This run")
        r.clock:SetText(CL.Clock(secs))
        r.go.fs:SetText(label)
        r.state:SetText((run and zone ~= "" and zone .. ", " or "") .. state)
        r.state:SetTextColor(color[1], color[2], color[3])
        r.made:SetText(money(made))
        r.rate:SetText(wait or rate)
        local c = wait and DIM or GREEN
        r.rate:SetTextColor(c[1], c[2], c[3])
        r.note:SetText(before and ("Last time in %s: %s an hour."):format(zone, before)
            or run and why or "At the latest prices, after the 5% auction house cut.")
    end
    local lucky = list[1] and list[1].worth and self:Lucky(list, made)
    -- the zones when there were several, else a lucky find (the list marks it too)
    local zones = {}
    for name, leg in pairs(old and old.legs or {}) do
        if leg.secs >= 60 then zones[#zones + 1] = { name = name, secs = leg.secs } end
    end
    table.sort(zones, function(a, b) return a.secs > b.secs end)
    for i, z in ipairs(zones) do zones[i] = z.name .. " " .. CL.Clock(z.secs) end
    r.lucky:SetText(#zones > 1 and table.concat(zones, ", ")
        or old and lucky and ("More than half came from one %s."):format(D.Name(lucky.id)) or "")
    local lc = #zones > 1 and DIM or GOLD
    r.lucky:SetTextColor(lc[1], lc[2], lc[3])
    if not old and lucky then r.note:SetText(("More than half came from one %s."):format(D.Name(lucky.id))) end
end

function T:Refresh()
    self:RefreshBox()
    self:RefreshPage()
    self:Tick()
end
