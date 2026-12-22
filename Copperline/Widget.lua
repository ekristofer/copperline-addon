-- Copperline: the small widget on screen, showing the first five items of the watchlist.
-- Two styles: "charts" (a small list with charts) and "strip" (one row). Click an item to open it, Shift-drag to move.

local _, CL = ...
local D, Chart = CL.Data, CL.Chart
local G = { COUNT = 5, CHECK = 30 } -- items shown; seconds between looks for new prices
CL.Widget = G

local WHITE = "Interface\\Buttons\\WHITE8x8"
local LIST_W, ROW_H, STRIP_H = 282, 24, 26

---------------------------------------------------------------------------
-- Moving: Shift-drag anywhere on it. Each style remembers its own place.
---------------------------------------------------------------------------

local function place(f, style)
    local p = CL.db.widget.pos[style]
    f:ClearAllPoints()
    if p then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1], p[2])
    elseif style == "strip" then
        f:SetPoint("TOP", UIParent, "TOP", 0, -30)
    else
        f:SetPoint("LEFT", UIParent, "LEFT", 30, 60)
    end
end

local function movable(owner, f, style)
    owner:RegisterForDrag("LeftButton")
    owner:SetScript("OnDragStart", function()
        if not IsShiftKeyDown() then return end
        GameTooltip:Hide()
        G.moving = true
        f:StartMoving()
    end)
    owner:SetScript("OnDragStop", function()
        if not G.moving then return end
        G.moving = nil
        f:StopMovingOrSizing()
        -- kept by its top left corner, so it grows down and to the right
        CL.db.widget.pos[style] = { f:GetLeft(), f:GetTop() }
        place(f, style)
    end)
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------

local function text(parent, font, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetJustifyH(justify or "LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end

local function tooltip(b)
    local w, now = b.item, D.Latest(b.item.id)
    local series = D.Series(w.id, CL.Range())
    local stats = D.Stats(series)
    GameTooltip:SetOwner(b, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:SetText(D.Name(w.id))
    if now then
        GameTooltip:AddLine("Price: " .. CL.Money(now.price), 1, 1, 1)
        if now.min then GameTooltip:AddLine("Cheapest: " .. CL.Money(now.min), 1, 1, 1) end
    end
    if stats and stats.change then
        local c = Chart.ChangeColor(stats.change)
        GameTooltip:AddLine(CL.Percent(stats.change) .. " since " .. CL.Date(series[1][1]), c[1], c[2], c[3])
    end
    local signal = D.Signal(w.id)
    if signal then
        local c = CL.SignalColor(signal)
        GameTooltip:AddLine(CL.SignalText(signal), c[1], c[2], c[3])
    end
    if now then GameTooltip:AddLine("Seen " .. CL.When(now.at), 0.66, 0.59, 0.48) end
    GameTooltip:AddLine("Click: open its chart", 0.66, 0.59, 0.48)
    GameTooltip:AddLine("Shift-drag: move", 0.66, 0.59, 0.48)
    GameTooltip:Show()
end

local function createItem(f, style, i)
    local b = CreateFrame("Button", nil, f)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.07)
    if style == "charts" then
        b:SetSize(LIST_W - 2, ROW_H)
        b:SetPoint("TOPLEFT", 1, -22 - (i - 1) * ROW_H)
        b.icon:SetPoint("LEFT", 8, 0)
        b.name = text(b, "GameFontHighlightSmall")
        b.name:SetPoint("LEFT", 32, 0)
        b.name:SetWidth(108)
        b.chart = Chart.New(b, 40, 14)
        b.chart.frame:SetPoint("LEFT", 146, 0)
        b.signal = text(b, "GameFontHighlightSmall")
        b.signal:SetPoint("LEFT", 194, 0)
        b.price = text(b, "GameFontHighlightSmall", "RIGHT")
        b.price:SetPoint("RIGHT", -8, 0)
    else
        b:SetSize(100, STRIP_H - 2)
        b.icon:SetPoint("LEFT", 9, 0)
        b.price = text(b, "GameFontHighlightSmall")
        b.price:SetPoint("LEFT", 32, 0)
        b.change = text(b, "GameFontHighlightSmall")
        b.change:SetPoint("LEFT", b.price, "RIGHT", 6, 0)
        b.signal = text(b, "GameFontHighlightSmall")
        b.signal:SetPoint("LEFT", b.change, "RIGHT", 6, 0)
        if i > 1 then
            local line = b:CreateTexture(nil, "ARTWORK")
            line:SetColorTexture(0.62, 0.47, 0.24, 0.4)
            line:SetSize(1, STRIP_H - 10)
            line:SetPoint("LEFT")
        end
    end
    movable(b, f, style)
    b:SetScript("OnClick", function() if not IsShiftKeyDown() then CL.Window:Open(b.item.id) end end)
    b:SetScript("OnEnter", function() if not G.moving then tooltip(b) end end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function create(style)
    local f = CreateFrame("Frame", style == "strip" and "CopperlineStrip" or "CopperlineWidget", UIParent, "BackdropTemplate")
    f:Hide()
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(0.065, 0.05, 0.035, 0.88)
    f:SetBackdropBorderColor(0.62, 0.47, 0.24, 1)
    f:SetFrameStrata("LOW")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    if f.SetDontSavePosition then f:SetDontSavePosition(true) end
    f:SetSize(LIST_W, STRIP_H)
    movable(f, f, style)
    if style == "charts" then
        local title = text(f, "GameFontNormalSmall")
        title:SetPoint("TOPLEFT", 9, -6)
        title:SetText("Copperline")
        f.when = text(f, "GameFontDisableSmall", "RIGHT")
        f.when:SetPoint("TOPRIGHT", -9, -6)
    end
    f.items = {}
    for i = 1, G.COUNT do f.items[i] = createItem(f, style, i) end
    place(f, style)
    return f
end

---------------------------------------------------------------------------
-- Filling
---------------------------------------------------------------------------

function G:Refresh()
    local style, watch = CL.db.widget.style, CL.db.watch
    self.frames = self.frames or {}
    for s, f in pairs(self.frames) do if s ~= style then f:Hide() end end
    if style == "off" then return end
    local f = self.frames[style]
    if #watch == 0 then
        if f then f:Hide() end
        return
    end
    if not f then
        f = create(style)
        self.frames[style] = f
    end
    local left, n = 1, math.min(#watch, self.COUNT)
    for i, b in ipairs(f.items) do
        local w = watch[i]
        b:SetShown(w ~= nil)
        if w then
            local series, now = D.Series(w.id, CL.Range()), D.Latest(w.id)
            b.item = w
            b.icon:SetTexture(CL.ItemIcon(w.id))
            b.price:SetText(now and CL.Money(now.price) or "-")
            CL.SetSignal(b.signal, D.Signal(w.id))
            if style == "charts" then
                CL.SetItemName(b.name, w)
                b.chart:Draw(series)
            else
                local stats = D.Stats(series)
                CL.SetChange(b.change, stats and stats.change)
                local signal = b.signal:GetText() or ""
                b:SetWidth(32 + b.price:GetStringWidth() + 6 + b.change:GetStringWidth() + 9
                    + (signal ~= "" and b.signal:GetStringWidth() + 6 or 0))
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", left, -1)
                left = left + b:GetWidth()
            end
        end
    end
    if style == "charts" then
        f:SetHeight(26 + n * ROW_H)
        local at = D.PricesAt()
        f.when:SetText(at and CL.When(at) or "")
    else
        f:SetWidth(left + 1)
    end
    f:Show()
    self.seen = self:Stamp()
end

-- When each shown item's price was seen, as one string: changes when there is something new to show.
function G:Stamp()
    local s = {}
    for i = 1, math.min(#CL.db.watch, self.COUNT) do
        local now = D.Latest(CL.db.watch[i].id)
        s[i] = now and now.at or 0
    end
    return table.concat(s, ",")
end

function G:Check()
    if CL.db.widget.style == "off" or #CL.db.watch == 0 or self:Stamp() == self.seen then return end
    for i = 1, math.min(#CL.db.watch, self.COUNT) do D.Record(CL.db.watch[i].id) end
    self:Refresh()
end

-- "off", "charts" or "strip"
function G:SetStyle(style)
    CL.db.widget.style = style
    self:Refresh()
    if CL.Window.frame then CL.Window:Refresh() end
end

function G:Start()
    self:Refresh()
    C_Timer.NewTicker(self.CHECK, function() G:Check() end) -- a scan or search with the window closed
    -- quality colours arrive a moment later for items the game hasn't seen this session
    local e = CreateFrame("Frame")
    e:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    e:SetScript("OnEvent", function(_, _, id)
        local i = D.Watching(id)
        if i and i <= G.COUNT and CL.db.widget.style == "charts" then G:Refresh() end
    end)
end
