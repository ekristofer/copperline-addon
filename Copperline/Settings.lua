-- Copperline: the settings, and their page in the window.
--
-- CopperlineDB.settings = { [key] = value }: only what differs from the standard, so a better standard in a later
-- version reaches everyone who never changed it.

local _, CL = ...
local D, text = CL.Data, CL.Text
local S = {}
CL.Settings = S

local DIM, GOLD, EDGE = CL.DIM, CL.GOLD, CL.EDGE

S.STANDARD = {
    open = "home",                      -- or "last": the page the window opens on
    window = 100, widget = 100, box = 100, -- sizes in %
    back = 88,                          -- the background of the widget and the Tracker's box, in %
    items = 5,                          -- in the widget
    coins = true,                       -- looted coins count in a run
    least = 100,                        -- copper: what is worth less isn't counted
    plan = true,                        -- the list beside the auction house
    remind = true,                      -- a message when a craft with a cooldown is ready
    away = true,                        -- a run pauses while the game has you marked as away
    sales = 10,                         -- a day: things that sell less count at the vendor price
    high = 30, low = 15,                -- % from the 7-day average; tested 22 Dec 2026 on the EU PvP Alliance history
    sold = 50,                          -- a day: what the Scanner looks at
}

function CL.Get(key)
    local v = CL.db.settings[key]
    if v == nil then return S.STANDARD[key] end
    return v
end

function CL.Set(key, value)
    if value == S.STANDARD[key] then value = nil end
    CL.db.settings[key] = value
end

---------------------------------------------------------------------------
-- What is on the page
---------------------------------------------------------------------------

local function percent(v) return v .. "%" end
local SIZES = { 70, 80, 90, 100, 110, 120, 130, 140, 150 }

-- kind: check, choice (values = { value, label, width }) or step (values, show). get and set when it isn't kept in
-- CopperlineDB.settings; then standard is here too.
local LEFT = {
    { head = "General" },
    { key = "open", label = "Opens on", kind = "choice", values = { { "home", "Home", 50 }, { "last", "Last page", 70 } },
        tip = "Home every time you open the window, or the page you left." },
    { key = "window", label = "Window size", kind = "step", values = SIZES, show = percent },
    { key = "minimap", label = "Minimap button", kind = "check", standard = true,
        get = function() return not CL.db.minimap.hide end,
        set = function(on) CL.db.minimap.hide = not on or nil end },
    { head = "On screen" },
    { key = "style", label = "Widget", kind = "choice", values = { { "off", "Off", 34 }, { "charts", "Charts", 50 }, { "strip", "Strip", 44 } },
        standard = "charts", tip = "The first items of your watchlist, always in view. Shift-drag to move it.",
        get = function() return CL.db.widget.style end, set = function(v) CL.db.widget.style = v end },
    { key = "items", label = "Items in the widget", kind = "step", values = { 1, 2, 3, 4, 5, 6, 7, 8 } },
    { key = "widget", label = "Widget size", kind = "step", values = SIZES, show = percent },
    { key = "screen", label = "Tracker box", kind = "check", standard = true, tip = "The small box with the clock and what you made. A run keeps going without it.",
        get = function() return CL.db.tracker.screen end, set = function(on) CL.db.tracker.screen = on end },
    { key = "box", label = "Tracker box size", kind = "step", values = SIZES, show = percent },
    { key = "back", label = "Background of both", kind = "step", values = { 0, 20, 40, 60, 75, 88, 100 }, show = percent,
        tip = "How solid the background of the widget and the Tracker box is." },
    { key = "plan", label = "Plan at the auction house", kind = "check", tip = "A small list of what to do with your bags, while the auction house is open. Shift-drag to move it." },
    { key = "remind", label = "Say when a craft is ready", kind = "check", tip = "A message and a sound when Arcanite, Mooncloth or refined salt can be made again, on any of your characters. At login it also says which materials you still need." },
}

local RIGHT = {
    { head = "Tracker" },
    { key = "coins", label = "Count looted coins", kind = "check", tip = "Coins from quests count as looted too." },
    { key = "away", label = "Pause when you are away", kind = "check",
        tip = "When the game marks you as away. The minutes you stood still before that are taken off too, and it carries on when you are back." },
    { key = "least", label = "Leave out things worth less than", kind = "step", values = { 1, 50, 100, 250, 500, 1000, 2500, 5000, 10000 },
        show = function(v) return CL.Money(v) end, tip = "Each, not all together. With Only my list, everything on it counts." },
    { key = "sales", label = "Auction price if it sells at least", kind = "step", values = { 0, 1, 5, 10, 25, 50, 100 },
        show = function(v) return v == 0 and "anything" or v .. " a day" end,
        tip = "Things that sell less than this count at the vendor price, so one odd listing can't make a run look rich. Green gear always counts at what disenchanting it gives." },
    { head = "High and Low" },
    { key = "high", label = "High: above average by more than", kind = "step", values = { 10, 15, 20, 25, 30, 35, 40, 50, 75, 100 }, show = percent,
        tip = "Against the average of the 7 days before. 30% was tested on real prices: most of what was above it fell back." },
    { key = "low", label = "Low: below average by at least", kind = "step", values = { 5, 10, 15, 20, 25, 30, 40, 50 }, show = percent,
        tip = "Against the average of the 7 days before. A low price can keep falling: look at the chart." },
    { key = "sold", label = "Scanner: only what sells at least", kind = "step", values = { 10, 25, 50, 100, 250, 500 }, show = function(v) return v .. " a day" end },
    { head = "Your data" },
}

local function get(o)
    if o.get then return o.get() end
    return CL.Get(o.key)
end

local function standard(o)
    if o.get then return o.standard end
    return S.STANDARD[o.key]
end

local function shown(o, value)
    if o.kind == "check" then return value and "on" or "off" end
    if o.kind == "choice" then
        for _, v in ipairs(o.values) do if v[1] == value then return v[2] end end
    end
    return o.show and o.show(value) or tostring(value)
end

-- Changes one setting and shows it everywhere at once.
function S:Set(o, value, owner)
    if o.set then o.set(value) else CL.Set(o.key, value) end
    self:Apply(o.key == "window" and owner)
end

-- owner: the button that was clicked, which then stays under the mouse while the window changes size.
function S:Apply(owner)
    CL.Tracker.memo = nil
    CL.Window:Restyle(owner)
    CL.Widget:Restyle()
    CL.Tracker:Restyle()
    CL.Plan:Restyle()
    CL.Plan:RefreshBox()
    CL.Cooldowns:Look()
    if CL.button then CL.button:SetShown(not CL.db.minimap.hide) end
    CL.Tracker:Refresh()
    CL.Window:Refresh()
end

function S:Reset()
    for _, list in ipairs({ LEFT, RIGHT }) do
        for _, o in ipairs(list) do if o.set then o.set(o.standard) end end
    end
    CL.db.settings = {}
    self:Apply()
end

function S:ResetPlaces()
    CL.db.pos, CL.db.widget.pos, CL.db.tracker.pos, CL.db.plan.pos = nil, {}, nil, nil
    CL.db.minimap.angle = 160
    if CL.button then CL.button:Place() end
    self:Apply()
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

local SIDE_W, ROW_H = 362, 24

-- The next or previous value of a list, from one that may not be in it.
local function step(values, now, by)
    local at = 1
    for i, v in ipairs(values) do if math.abs(v - now) < math.abs(values[at] - now) then at = i end end
    return values[math.max(1, math.min(at + by, #values))]
end

local function createRow(side, o, y)
    local r = CreateFrame("Frame", nil, side)
    r:SetSize(SIDE_W - 2, ROW_H)
    r:SetPoint("TOPLEFT", 1, -y)
    r:EnableMouse(true)
    r.o = o
    r.label = text(r, "GameFontHighlightSmall")
    r.label:SetPoint("LEFT", 12, 0)
    r.label:SetText(o.label)
    local function enter()
        GameTooltip:SetOwner(r, "ANCHOR_TOPLEFT")
        GameTooltip:SetText(o.label)
        if o.tip then GameTooltip:AddLine(o.tip, 1, 1, 1, true) end
        GameTooltip:AddLine("Standard: " .. shown(o, standard(o)), DIM[1], DIM[2], DIM[3])
        GameTooltip:Show()
    end
    local function leave() GameTooltip:Hide() end
    r:SetScript("OnEnter", enter)
    r:SetScript("OnLeave", leave)
    if o.kind == "check" then
        r.check = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
        r.check:SetSize(22, 22)
        r.check:SetPoint("RIGHT", -8, 0)
        r.check:SetScript("OnClick", function() S:Set(o, r.check:GetChecked() and true or false) end)
    elseif o.kind == "choice" then
        r.buttons = {}
        local x = -10
        for i = #o.values, 1, -1 do
            local v = o.values[i]
            local b = CL.Button(r, v[3], v[2], function() S:Set(o, v[1]) end)
            b:SetPoint("RIGHT", x, 0)
            x = x - v[3] - 3
            b.value = v[1]
            r.buttons[i] = b
        end
    else
        r.more = CL.Button(r, 20, "+", function() S:Set(o, step(o.values, get(o), 1), r.more) end)
        r.more:SetPoint("RIGHT", -10, 0)
        r.value = text(r, "GameFontHighlightSmall", "CENTER")
        r.value:SetPoint("RIGHT", -33, 0)
        r.value:SetWidth(68)
        r.less = CL.Button(r, 20, "-", function() S:Set(o, step(o.values, get(o), -1), r.less) end)
        r.less:SetPoint("RIGHT", -104, 0)
    end
    return r
end

local function createSide(parent, x, list, rows)
    local f = CL.Panel(parent)
    f:SetPoint("TOPLEFT", x, 0)
    f:SetPoint("BOTTOMLEFT", x, 0)
    f:SetWidth(SIDE_W)
    local y = 4
    for i, o in ipairs(list) do
        if o.head then
            if i > 1 then
                y = y + 5
                local line = f:CreateTexture(nil, "ARTWORK")
                line:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 0.35)
                line:SetSize(SIDE_W - 2, 1)
                line:SetPoint("TOPLEFT", 1, -y)
            end
            local h = text(f, "GameFontNormal")
            h:SetPoint("TOPLEFT", 9, -y - 8)
            h:SetText(o.head)
            y = y + 27
        else
            rows[#rows + 1] = createRow(f, o, y)
            y = y + ROW_H
        end
    end
    f.y = y -- where the rows end
    return f
end

-- A button that deletes something or resets everything: the first click only asks.
local function askTwice(parent, w, click)
    local b
    b = CL.Button(parent, w, "", function()
        if not b.armed then
            b.armed = true
            b.fs:SetText("Click again: " .. b.label:sub(1, 1):lower() .. b.label:sub(2))
            b.fs:SetTextColor(CL.Chart.ORANGE[1], CL.Chart.ORANGE[2], CL.Chart.ORANGE[3])
            return
        end
        b.armed = nil
        click()
        S:Refresh()
    end)
    function b:Label(label)
        b.label = label
        if b.armed then return end
        b.fs:SetText(label)
        b.fs:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    end
    b:SetScript("OnLeave", function() b.armed = nil; b:Label(b.label) end)
    return b
end

function S:Create(window, top)
    local p = CreateFrame("Frame", nil, window)
    p:SetPoint("TOPLEFT", 12, -top)
    p:SetPoint("BOTTOMRIGHT", -12, 34)
    p:Hide()
    self.page, self.rows = p, {}
    local l = createSide(p, 0, LEFT, self.rows)
    local r = createSide(p, SIDE_W + 12, RIGHT, self.rows)
    self.places = CL.Button(l, 116, "Reset positions", function() S:ResetPlaces() end)
    self.places:SetPoint("BOTTOMLEFT", 10, 9)
    self.standard = askTwice(l, 220, function() S:Reset() end)
    self.standard:SetPoint("BOTTOMLEFT", 131, 9)
    self.standard:Label("Back to the standard settings")

    self.prices = text(r, "GameFontHighlightSmall")
    self.prices:SetPoint("TOPLEFT", 12, -r.y)
    self.runs = text(r, "GameFontHighlightSmall")
    self.runs:SetPoint("TOPLEFT", 12, -r.y - 16)
    local note = text(r, "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", 12, -r.y - 32)
    note:SetText("Only on this computer. Export it to bring it along or as a backup.")
    for i, v in ipairs({ { "export", "Export" }, { "import", "Import" } }) do
        CL.Button(r, 72, v[2], function() CL.Share:Show(v[1]) end, true):SetPoint("BOTTOMLEFT", 10 + (i - 1) * 76, 33)
    end
    self.clear = askTwice(r, 290, function() D.ClearUnwatched() end)
    self.clear:SetPoint("BOTTOMLEFT", 10, 9)
    self.wipe = askTwice(r, 160, function()
        CL.db.tracker.runs = {}
        CL.Tracker.viewing = nil
        CL.Tracker:Refresh()
    end)
    self.wipe:SetPoint("BOTTOMLEFT", 192, 33)
end

local function plural(n, one, many) return ("%s %s"):format(CL.Number(n), n == 1 and one or many) end

function S:Refresh()
    for _, r in ipairs(self.rows) do
        local o, value = r.o, get(r.o)
        if r.check then r.check:SetChecked(value) end
        for _, b in ipairs(r.buttons or {}) do CL.Choose(b, b.value == value) end
        if r.value then
            r.value:SetText(shown(o, value))
            r.less:SetAlpha(value > o.values[1] and 1 or 0.35)
            r.more:SetAlpha(value < o.values[#o.values] and 1 or 0.35)
        end
    end
    local first, stale = D.Kept()
    local watch, runs, secs = #CL.db.watch, CL.db.tracker.runs, 0
    for _, run in ipairs(runs) do secs = secs + run.secs end
    self.prices:SetText("Watchlist: " .. plural(watch, "item", "items") .. (first and ", prices since " .. CL.Date(first) or ""))
    self.runs:SetText("Tracker: " .. plural(#runs, "run", "runs") .. (#runs > 0 and ", " .. CL.Clock(secs) .. " in all" or ""))
    self.clear:Label("Delete the prices of " .. plural(stale, "item", "items") .. " you no longer watch")
    self.clear:SetShown(stale > 0)
    self.wipe:Label("Delete all " .. plural(#runs, "run", "runs"))
    self.wipe:SetShown(#runs > 0)
end
