-- Copperline: the Scanner page. Fast-selling items far from their own 7-day average, across the whole house:
-- high ones on the left, low ones on the right. Worked out when the page is opened and prices have changed.

local _, CL = ...
local D = CL.Data
local S = { ROWS = 11 }
CL.Scanner = S

local ROW_H, SIDE_W = 27, 362
local WHITE = "Interface\\Buttons\\WHITE8x8"
local COLS = { price = -160, dev = -112, sold = -62, stock = -26 } -- right edges, from the right

local function text(parent, font, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetJustifyH(justify or "LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end

local function createRow(side, i)
    local r = CreateFrame("Button", nil, side)
    r:SetSize(SIDE_W - 2, ROW_H)
    r:SetPoint("TOPLEFT", 1, -62 - (i - 1) * ROW_H)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 8, 0)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.name = text(r, "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", 34, 0)
    r.name:SetWidth(116)
    for key, x in pairs(COLS) do
        r[key] = text(r, "GameFontHighlightSmall", "RIGHT")
        r[key]:SetPoint("RIGHT", x, 0)
    end
    r.add = CreateFrame("Button", nil, r)
    r.add:SetSize(20, 20)
    r.add:SetPoint("RIGHT", -2, 0)
    local plus = text(r.add, "GameFontNormal", "CENTER")
    plus:SetPoint("CENTER")
    plus:SetText("+")
    r.add:SetScript("OnClick", function() D.Watch(r.id); CL.Window:Refresh() end)
    r.add:SetScript("OnEnter", function()
        GameTooltip:SetOwner(r.add, "ANCHOR_RIGHT")
        GameTooltip:SetText("Add to your watchlist")
        GameTooltip:Show()
    end)
    r.add:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function() CL.Window:Peek(r.id) end)
    r:SetScript("OnEnter", function()
        local hit = r.hit
        GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
        GameTooltip:SetText(D.Name(r.id))
        GameTooltip:AddLine("Price: " .. CL.Money(hit.price), 1, 1, 1)
        GameTooltip:AddLine("7-day average: " .. CL.Money(hit.avg), 1, 1, 1)
        GameTooltip:AddLine("Listed: " .. (hit.units and CL.Number(hit.units) or "-"), 1, 1, 1)
        GameTooltip:AddLine("Click: open its chart", 0.66, 0.59, 0.48)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

local function createSide(parent, x, title, sub, color)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    f:SetBackdropColor(0.06, 0.045, 0.03, 0.6)
    f:SetBackdropBorderColor(0.62, 0.47, 0.24, 0.5)
    f:SetPoint("TOPLEFT", x, 0)
    f:SetPoint("BOTTOMLEFT", x, 0)
    f:SetWidth(SIDE_W)
    f.title = text(f, "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 9, -8)
    f.title:SetText(title)
    f.title:SetTextColor(color[1], color[2], color[3])
    f.count = text(f, "GameFontDisableSmall", "RIGHT")
    f.count:SetPoint("TOPRIGHT", -9, -10)
    local note = text(f, "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", 9, -26)
    note:SetText(sub)
    -- headings: click to sort by that column
    f.heads, f.sort = {}, "gold"
    for key, label in pairs({ gold = "Most gold", price = "Price", dev = "vs avg", sold = "Sold/day", stock = "Stock" }) do
        local h = CreateFrame("Button", nil, f)
        h:SetSize(key == "gold" and 70 or 46, 16)
        h.fs = text(h, "GameFontDisableSmall", key == "gold" and "LEFT" or "RIGHT")
        if key == "gold" then
            h:SetPoint("TOPLEFT", 9, -44)
            h.fs:SetPoint("LEFT")
        else
            h:SetPoint("TOPRIGHT", COLS[key] - 1, -44)
            h.fs:SetPoint("RIGHT")
        end
        h.fs:SetText(label)
        h:SetScript("OnClick", function() f.sort, f.offset = key, 0; S:Fill(f) end)
        h:SetScript("OnEnter", function()
            GameTooltip:SetOwner(h, "ANCHOR_TOP")
            GameTooltip:SetText("Sort: " .. label)
            GameTooltip:AddLine(key == "gold" and "The gap to the normal price, times units sold per day."
                or key == "stock" and "Units listed / sold per day: how long the listings last." or "Click to sort by this.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        h:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.heads[key] = h
    end
    f.msg = text(f, "GameFontDisable", "CENTER")
    f.msg:SetPoint("CENTER")
    f.msg:SetWidth(SIDE_W - 60)
    if f.msg.SetWordWrap then f.msg:SetWordWrap(true) end
    f.color, f.offset, f.rows = color, 0, {}
    for i = 1, S.ROWS do f.rows[i] = createRow(f, i) end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta) f.offset = f.offset - delta * 3; S:Fill(f) end)
    return f
end

function S:Create(window, top)
    local p = CreateFrame("Frame", nil, window)
    p:SetPoint("TOPLEFT", 12, -top)
    p:SetPoint("BOTTOMRIGHT", -12, 34)
    p:Hide()
    self.page = p
    self.high = createSide(p, 0, "High now", "Over 30% above their 7-day average. These often fall back.", CL.Chart.ORANGE)
    self.low = createSide(p, SIDE_W + 12, "Low now", "At least 15% below their 7-day average. Check the chart first.", CL.Chart.QUIET)
end

-- Sorting: the most first, but the least stock first; "vs avg" by distance.
local function before(key)
    return function(a, b)
        local x, y = a[key] or 0, b[key] or 0
        if key == "stock" then x, y = -(a.stock or 1e9), -(b.stock or 1e9) end
        if key == "dev" then x, y = math.abs(x), math.abs(y) end
        if x ~= y then return x > y end
        return a.id < b.id
    end
end

function S:Fill(f)
    local hits = f.hits
    table.sort(hits, before(f.sort))
    for key, h in pairs(f.heads) do
        if key == f.sort then h.fs:SetTextColor(1, 0.82, 0) else h.fs:SetTextColor(0.66, 0.59, 0.48) end
    end
    f.offset = math.max(0, math.min(f.offset, #hits - self.ROWS))
    f.count:SetText(#hits > 0 and (#hits .. " items") or "")
    for i, r in ipairs(f.rows) do
        local hit = hits[i + f.offset]
        r:SetShown(hit ~= nil)
        if hit then
            r.hit, r.id = hit, hit.id
            r.icon:SetTexture(CL.ItemIcon(hit.id))
            CL.SetItemName(r.name, { id = hit.id, name = D.Name(hit.id) })
            r.price:SetText(CL.Money(hit.price))
            r.dev:SetText(CL.Percent(hit.dev))
            r.dev:SetTextColor(f.color[1], f.color[2], f.color[3])
            r.sold:SetText(CL.Number(hit.sold))
            r.stock:SetText(CL.Days(hit.stock))
            r.add:SetShown(not D.Watching(hit.id))
        end
    end
end

function S:Refresh()
    local scan = D.Scan()
    local pack = D.Pack()
    local why = not pack and "No Goldwright data."
        or scan.checked == 0 and ("The Scanner needs prices from the last 7 days. Your data pack is %d days old: update it through CurseForge or Wago.")
            :format(math.floor((D.Now() - pack.snapshotAt) / D.DAY))
        or "Nothing right now."
    for _, f in ipairs({ self.high, self.low }) do
        f.hits = f == self.high and scan.high or scan.low
        f.msg:SetText(#f.hits == 0 and why or "")
        self:Fill(f)
    end
end
