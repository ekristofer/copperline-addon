-- Copperline: formatting, saved settings, minimap button, /copperline.

local addonName, CL = ...

function CL.Print(msg) print("|cffd98c4aCopperline:|r " .. msg) end

local G, S, C = "|cffffd700g|r", "|cffc7c7cfs|r", "|cffeda55fc|r"
-- The two largest coins are enough to read a price: "24g 22s", "42s 40c".
function CL.Money(copper)
    copper = math.floor(copper + 0.5)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    if g >= 1000 then return CL.Number(g) .. G end
    if g > 0 then return s > 0 and ("%d%s %d%s"):format(g, G, s, S) or g .. G end
    if s > 0 then return c > 0 and ("%d%s %d%s"):format(s, S, c, C) or s .. S end
    return c .. C
end

function CL.Number(n)
    if n < 10 and n ~= math.floor(n) then return ("%.1f"):format(n) end
    local s = tostring(math.floor(n + 0.5))
    while true do
        local k
        s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if k == 0 then return s end
    end
end

-- Days of stock: "0.4d", "12d"; "-" when unknown.
function CL.Days(days)
    if not days then return "-" end
    if days < 0.1 then return "<0.1d" end
    return (days < 10 and "%.1fd" or "%.0fd"):format(days)
end

function CL.Percent(change)
    if change >= 10 then return ">999%" end
    if math.abs(change) < 0.005 then return "0%" end
    return ("%+.0f%%"):format(change * 100)
end

function CL.Hour(h) return ("%02d:00"):format(h % 24) end

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
-- "5 Dec": a day of the price history, which are UTC days as in Goldwright's data
function CL.Date(day)
    local t = date("!*t", day * 86400)
    return t.day .. " " .. MONTHS[t.month]
end

-- "5 Dec": the date of a moment, in the computer's time
function CL.DateOf(at)
    local t = date("*t", at)
    return t.day .. " " .. MONTHS[t.month]
end

-- "18:00" today, else the date
function CL.When(at)
    if CL.DateOf(at) == CL.DateOf(CL.Data.Now()) then return date("%H:%M", at) end
    return CL.DateOf(at)
end

---------------------------------------------------------------------------
-- Minimap button. Click: open or close. Right-click: settings. Drag: move.
---------------------------------------------------------------------------

-- The minimap button and the addon menu: the right button opens the settings.
local function clicked(button)
    if button == "RightButton" then CL.Window:Show("settings") else CL.Window:Toggle() end
end

local function createMinimapButton()
    if CL.button or not Minimap then return end
    local b = CreateFrame("Button", "CopperlineMinimapButton", Minimap)
    CL.button = b
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(19, 19)
    icon:SetPoint("TOPLEFT", 6, -5)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")
    -- a green spot while this character can make something with a cooldown
    b.dot = CL.Fill(b, "OVERLAY", { 0.35, 0.80, 0.42 })
    b.dot:SetSize(7, 7)
    b.dot:SetPoint("TOPRIGHT", -3, -3)
    b.dot:Hide()
    function b:Place()
        local a, radius = math.rad(CL.db.minimap.angle), Minimap:GetWidth() / 2 + 5
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * radius, math.sin(a) * radius)
    end
    b:SetScript("OnClick", function(_, button) clicked(button) end)
    b:SetScript("OnDragStart", function()
        b:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local x, y = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            CL.db.minimap.angle = math.deg(math.atan2(y / scale - my, x / scale - mx))
            b:Place()
        end)
    end)
    b:SetScript("OnDragStop", function() b:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function()
        GameTooltip:SetOwner(b, "ANCHOR_LEFT")
        GameTooltip:SetText("Copperline")
        for _, c in ipairs(CL.Cooldowns:List()) do
            if c.left <= 0 then GameTooltip:AddLine("Ready: " .. CL.Data.Name(c.craft.makes) .. ", " .. c.char, 0.35, 0.80, 0.42) end
        end
        GameTooltip:AddLine("Click: open or close", 1, 1, 1)
        GameTooltip:AddLine("Right-click: settings", 1, 1, 1)
        GameTooltip:AddLine("Drag: move", 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Place()
    b:SetShown(not CL.db.minimap.hide)
end

function Copperline_OnAddonCompartmentClick(_, button) clicked(button) end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------

local PAGES = { home = "home", watchlist = "list", scan = "scanner", scanner = "scanner", tracker = "tracker", almanac = "almanac", sales = "sales", plan = "plan",
    bargains = "plan", cooldowns = "plan",
    settings = "settings", options = "settings" }

SLASH_COPPERLINE1, SLASH_COPPERLINE2 = "/copperline", "/cpl"
SlashCmdList.COPPERLINE = function(msg)
    msg = strtrim(msg or "")
    if msg == "" then
        CL.Window:Toggle()
    elseif PAGES[msg:lower()] then
        CL.Window:Show(PAGES[msg:lower()])
    elseif msg:lower():match("^widget") then
        local style = msg:lower():match("^widget%s+(%a+)$")
        if style == "off" or style == "charts" or style == "strip" then
            CL.Widget:SetStyle(style)
        else
            CL.Print("/cpl widget charts, /cpl widget strip or /cpl widget off")
        end
    elseif msg:lower() == "export" or msg:lower() == "import" then
        CL.Share:Show(msg:lower())
    elseif msg:lower() == "start" or msg:lower() == "pause" then
        local run = CL.Tracker:Run()
        local running = run ~= nil and run.state == "running"
        if running == (msg:lower() == "pause") then CL.Tracker:Toggle() end
    elseif msg:lower() == "stop" then
        CL.Tracker:Stop()
    elseif msg:lower() == "minimap" then
        CL.db.minimap.hide = not CL.db.minimap.hide or nil
        CL.Settings:Apply()
    else
        local id = tonumber(msg:match("item:(%d+)"))
        if not id then
            local hit = CL.Data.Find(msg, 1)[1]
            id = hit and hit.id
        end
        if not id then CL.Print('No item found for "' .. msg .. '".') return end
        CL.Window:Create()
        CL.Window.page = "list"
        CL.Window:Add(id)
        CL.Window:Show()
    end
end

---------------------------------------------------------------------------
-- New prices while you play: a search or a full scan in Goldwright
---------------------------------------------------------------------------

local CHECK = 5 -- seconds between looks; a full scan and a new pack have no event of their own
local searched, stamp = {}, nil

-- Shows what is new everywhere, if there is anything.
function CL.Look()
    local new = false
    for id in pairs(searched) do
        local now = CL.Data.Latest(id)
        if now and CL.Data.Now() - now.at < 60 then
            new = true
            CL.Data.Update(id)
        end
        searched[id] = nil
    end
    local seen = CL.Data.Stamp()
    if not new and seen == stamp then return end
    stamp, CL.Tracker.memo = seen, nil
    CL.Data.RecordAll()
    CL.Tracker:Refresh()
    CL.Plan:Look()
    CL.Window:Refresh()
end

-- The results of a search are in. Goldwright saves them at the same moment, so look a little later, and once for many.
local waiting
local function onSearch(_, _, item)
    local id = type(item) == "table" and item.itemID or item
    if type(id) ~= "number" then return end
    searched[id] = true
    if waiting then return end
    waiting = true
    C_Timer.After(0.5, function()
        waiting = nil
        CL.Look()
    end)
end

local function listen()
    stamp = CL.Data.Stamp()
    C_Timer.NewTicker(CHECK, function()
        CL.Look()
        CL.Cooldowns:Look()
    end)
    local e = CreateFrame("Frame")
    for _, event in ipairs({ "COMMODITY_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_ADDED", "ITEM_SEARCH_RESULTS_UPDATED",
        "ITEM_SEARCH_RESULTS_ADDED" }) do
        pcall(e.RegisterEvent, e, event)
    end
    e:SetScript("OnEvent", onSearch)
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
events:SetScript("OnEvent", function(_, event, name, ok)
    if event == "ADDON_LOADED" and name == addonName then
        CopperlineDB = CopperlineDB or {}
        local db = CopperlineDB
        db.watch, db.prices = db.watch or {}, db.prices or {}
        db.settings = db.settings or {}
        db.sales, db.plan, db.cooldowns = db.sales or {}, db.plan or {}, db.cooldowns or {}
        db.plan.skip = db.plan.skip or {}
        db.sales.closed, db.sales.days = db.sales.closed or {}, db.sales.days or 30
        db.range = db.range or 30
        db.view = db.view or "history"
        db.widget = db.widget or {}
        db.widget.style = db.widget.style or "charts"
        db.widget.pos = db.widget.pos or {}
        db.tracker = db.tracker or { screen = true }
        db.tracker.mode = db.tracker.mode or "all"
        db.tracker.prices = db.tracker.prices or "then"
        for _, key in ipairs({ "items", "ignore", "current", "runs" }) do db.tracker[key] = db.tracker[key] or {} end
        db.minimap = db.minimap or {}
        db.minimap.angle = db.minimap.angle or 160
        CL.db = db
    elseif event == "PLAYER_LOGIN" then
        createMinimapButton()
        -- after Goldwright has loaded its pack: keep the watched items' new days
        C_Timer.After(5, function()
            if #CL.db.watch > 0 then CL.Data.RecordAll() end
            CL.Widget:Start()
            CL.Tracker:Start()
            CL.Plan:Start()
            CL.Cooldowns:Start()
            listen()
        end)
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        -- names, colours and vendor prices of items the game hadn't seen yet, many at once
        if not CL.Arrived(name, ok) or CL.arriving then return end
        CL.arriving = true
        C_Timer.After(0.3, function()
            CL.arriving, CL.Tracker.memo = nil, nil
            CL.Window:Refresh()
        end)
    elseif event == "PLAYER_LOGOUT" then
        if CL.db then CL.Tracker:Logout() end
        if CL.db and #CL.db.watch > 0 then CL.Data.RecordAll() end -- a scan done this session
    end
end)
