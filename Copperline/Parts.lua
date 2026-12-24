-- Copperline: the pieces every page is built from.

local _, CL = ...

local WHITE = "Interface\\Buttons\\WHITE8x8"
CL.GREEN, CL.DIM, CL.GOLD, CL.EDGE = { 0.35, 0.80, 0.42 }, { 0.66, 0.59, 0.48 }, { 1, 0.82, 0 }, { 0.62, 0.47, 0.24 }
local DIM, EDGE = CL.DIM, CL.EDGE

function CL.Text(parent, font, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    fs:SetJustifyH(justify or "LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end

-- The game's own font at any size.
function CL.SetSize(fs, size)
    local file = GameFontHighlight and GameFontHighlight:GetFont()
    if file and fs.size ~= size then fs:SetFont(file, size, "") end
    fs.size = size
end

function CL.Big(parent, size, justify)
    local fs = CL.Text(parent, nil, justify)
    CL.SetSize(fs, size)
    return fs
end

function CL.Icon(parent, size)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(size, size)
    t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    return t
end

-- A plain colored texture. color: { r, g, b, alpha }
function CL.Fill(parent, layer, color)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    return t
end

-- A dark box with a thin copper edge. alpha: of the inside, edge: of the edge.
function CL.Panel(parent, alpha, edge, kind, name)
    local f = CreateFrame(kind or "Frame", name, parent, "BackdropTemplate")
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(0.06, 0.045, 0.03, alpha or 0.6)
    f:SetBackdropBorderColor(EDGE[1], EDGE[2], EDGE[3], edge or 0.5)
    return f
end

function CL.Highlight(b, alpha)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, alpha or 0.06)
end

-- strong: filled, for the main thing to do.
function CL.Button(parent, w, label, click, strong)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    b:SetBackdropColor(EDGE[1], EDGE[2], EDGE[3], strong and 0.35 or 0)
    b:SetBackdropBorderColor(EDGE[1], EDGE[2], EDGE[3], strong and 1 or 0.5)
    b:SetSize(w, 20)
    b.fs = CL.Text(b, "GameFontNormalSmall", "CENTER")
    b.fs:SetPoint("CENTER")
    b.fs:SetText(label)
    CL.Highlight(b, 0.07)
    b:SetScript("OnClick", click)
    return b
end

-- Marks which of a set of buttons is chosen.
function CL.Choose(b, on)
    b:SetBackdropColor(EDGE[1], EDGE[2], EDGE[3], on and 0.35 or 0)
    b:SetBackdropBorderColor(EDGE[1], EDGE[2], EDGE[3], on and 1 or 0.4)
    if on then b.fs:SetTextColor(1, 0.82, 0) else b.fs:SetTextColor(DIM[1], DIM[2], DIM[3]) end
end

-- The small red x of a row. what: a function giving the thing it would delete; then it takes a second click on the
-- same thing (scrolling can put another one under the mouse).
function CL.CloseButton(parent, title, note, click, what)
    local x = CreateFrame("Button", nil, parent)
    x:SetSize(14, 14)
    x:SetNormalTexture("Interface\\Buttons\\UI-StopButton")
    x:SetAlpha(0.35)
    local function tip(line, more)
        GameTooltip:SetOwner(x, "ANCHOR_RIGHT")
        GameTooltip:SetText(line)
        if more then GameTooltip:AddLine(more, 1, 1, 1, true) end
        GameTooltip:Show()
    end
    x:SetScript("OnClick", function()
        if what and x.armed ~= what() then
            x.armed = what()
            tip("Click again to delete")
            return
        end
        x.armed = nil
        GameTooltip:Hide()
        click()
    end)
    x:SetScript("OnEnter", function() x:SetAlpha(1); tip(title, note) end)
    x:SetScript("OnLeave", function() x.armed = nil; x:SetAlpha(0.35); GameTooltip:Hide() end)
    return x
end

-- Name, prices, change over the chosen period and High or Low, as a tooltip. The rest are hints at the end.
function CL.ItemTip(owner, anchor, id, ...)
    local D, now = CL.Data, CL.Data.Latest(id)
    local series = D.Series(id, CL.Range())
    local stats, signal = D.Stats(series), D.Signal(id)
    GameTooltip:SetOwner(owner, anchor)
    GameTooltip:SetText(D.Name(id))
    if now then
        GameTooltip:AddLine("Price: " .. CL.Money(now.price), 1, 1, 1)
        if now.min then GameTooltip:AddLine("Cheapest: " .. CL.Money(now.min), 1, 1, 1) end
        if now.units then GameTooltip:AddLine("Listed: " .. CL.Number(now.units), 1, 1, 1) end
    end
    if stats and stats.change then
        local c = CL.Chart.ChangeColor(stats.change)
        GameTooltip:AddLine(CL.Percent(stats.change) .. " since " .. CL.Date(series[1][1]), c[1], c[2], c[3])
    end
    if signal then
        local c = CL.SignalColor(signal)
        GameTooltip:AddLine(CL.SignalText(signal), c[1], c[2], c[3])
    end
    if now then GameTooltip:AddLine("Seen " .. CL.When(now.at), DIM[1], DIM[2], DIM[3]) end
    for _, hint in ipairs({ ... }) do GameTooltip:AddLine(hint, DIM[1], DIM[2], DIM[3]) end
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- What the game knows about an item
---------------------------------------------------------------------------

-- Name, quality and vendor price. The game answers nothing for an item it hasn't seen this session, asks the server
-- and sends GET_ITEM_INFO_RECEIVED a moment later.
local waiting = {}
function CL.ItemInfo(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return nil end
    local name, _, quality, _, _, _, _, _, _, _, vendor = get(id)
    waiting[id] = not name or nil
    return name, quality, vendor
end

-- Whether an answer from the server is news for us: something we asked for, and that exists.
function CL.Arrived(id, ok)
    local ours = waiting[id]
    waiting[id] = nil
    return ours ~= nil and ok ~= false
end
