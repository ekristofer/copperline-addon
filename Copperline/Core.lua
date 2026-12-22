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
    return ("%+.0f%%"):format(change * 100)
end

function CL.Hour(h) return ("%02d:00"):format(h % 24) end

-- "18:00" today, else "5 Dec", in the computer's time
function CL.When(at)
    if date("%x", at) == date("%x", CL.Data.Now()) then return date("%H:%M", at) end
    return CL.Date(CL.Data.DayOf(at))
end

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
function CL.Date(day)
    local t = date("!*t", day * 86400)
    return t.day .. " " .. MONTHS[t.month]
end

---------------------------------------------------------------------------
-- Minimap button. Click: open or close. Drag: move.
---------------------------------------------------------------------------

local function createMinimapButton()
    if CL.button or not Minimap then return end
    local b = CreateFrame("Button", "CopperlineMinimapButton", Minimap)
    CL.button = b
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(Minimap:GetFrameLevel() + 8)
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
    local function place()
        local a, radius = math.rad(CL.db.minimap.angle), Minimap:GetWidth() / 2 + 5
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * radius, math.sin(a) * radius)
    end
    b:SetScript("OnClick", function() CL.Window:Toggle() end)
    b:SetScript("OnDragStart", function()
        b:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local x, y = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            CL.db.minimap.angle = math.deg(math.atan2(y / scale - my, x / scale - mx))
            place()
        end)
    end)
    b:SetScript("OnDragStop", function() b:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function()
        GameTooltip:SetOwner(b, "ANCHOR_LEFT")
        GameTooltip:SetText("Copperline")
        GameTooltip:AddLine("Click: open or close", 1, 1, 1)
        GameTooltip:AddLine("Drag: move", 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    place()
    b:SetShown(not CL.db.minimap.hide)
end

function Copperline_OnAddonCompartmentClick() CL.Window:Toggle() end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------

SLASH_COPPERLINE1, SLASH_COPPERLINE2 = "/copperline", "/cpl"
SlashCmdList.COPPERLINE = function(msg)
    msg = strtrim(msg or "")
    if msg == "" then
        CL.Window:Toggle()
    elseif msg:lower():match("^widget") then
        local style = msg:lower():match("^widget%s+(%a+)$")
        if style == "off" or style == "charts" or style == "strip" then
            CL.Widget:SetStyle(style)
        else
            CL.Print("/cpl widget charts, /cpl widget strip or /cpl widget off")
        end
    elseif msg:lower() == "scan" or msg:lower() == "scanner" then
        CL.Window:Create()
        CL.Window:SetPage("scanner")
        CL.Window.frame:Show()
    elseif msg:lower() == "minimap" then
        CL.db.minimap.hide = not CL.db.minimap.hide
        CL.button:SetShown(not CL.db.minimap.hide)
    else
        local id = tonumber(msg:match("item:(%d+)"))
        if not id then
            local hit = CL.Data.Find(msg, 1)[1]
            id = hit and hit.id
        end
        if not id then CL.Print('No item found for "' .. msg .. '".') return end
        CL.Window:Create()
        CL.Window:Add(id)
        CL.Window.frame:Show()
    end
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == addonName then
        CopperlineDB = CopperlineDB or {}
        local db = CopperlineDB
        db.watch, db.prices = db.watch or {}, db.prices or {}
        db.range = db.range or 30
        db.view = db.view or "history"
        db.widget = db.widget or {}
        db.widget.style = db.widget.style or "charts"
        db.widget.pos = db.widget.pos or {}
        db.minimap = db.minimap or {}
        db.minimap.angle = db.minimap.angle or 160
        CL.db = db
    elseif event == "PLAYER_LOGIN" then
        createMinimapButton()
        -- after Goldwright has loaded its pack: keep the watched items' new days
        C_Timer.After(5, function()
            if #CL.db.watch > 0 then CL.Data.RecordAll() end
            CL.Widget:Start()
        end)
    elseif event == "PLAYER_LOGOUT" then
        if CL.db and #CL.db.watch > 0 then CL.Data.RecordAll() end -- a scan done this session
    end
end)
