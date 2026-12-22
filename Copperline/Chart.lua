-- Copperline: one small line chart, used for the big chart and the sparklines.
-- Drawn once per change; the mouse is only followed while it is over a big chart.

local _, CL = ...
local Chart = {}
Chart.__index = Chart
CL.Chart = Chart

local GREEN, RED, GREY = { 0.35, 0.80, 0.42 }, { 0.90, 0.36, 0.30 }, { 0.66, 0.59, 0.48 }
Chart.GREEN, Chart.RED, Chart.GREY = GREEN, RED, GREY

function Chart.ChangeColor(change)
    if not change or math.abs(change) < 0.0005 then return GREY end
    return change > 0 and GREEN or RED
end

-- opts: axes = true for labels, grid lines and hover.
function Chart.New(parent, w, h, opts)
    local c = setmetatable({ w = w, h = h, axes = opts and opts.axes, lines = {}, dots = {}, points = {} }, Chart)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    c.frame = f
    if c.axes then
        c.grid, c.ylab, c.xlab = {}, {}, {}
        for i = 1, 4 do
            local g = f:CreateTexture(nil, "BACKGROUND")
            g:SetColorTexture(1, 1, 1, 0.08)
            g:SetSize(w, 1)
            c.grid[i] = g
            local y = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            y:SetJustifyH("RIGHT")
            c.ylab[i] = y
        end
        for i = 1, 3 do c.xlab[i] = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall") end
        c.xlab[1]:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -6)
        c.xlab[2]:SetPoint("TOP", f, "BOTTOM", 0, -6)
        c.xlab[3]:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -6)
        c.msg = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        c.msg:SetPoint("CENTER")
        c:EnableHover()
    end
    return c
end

function Chart:Line(i)
    local l = self.lines[i]
    if not l then
        l = self.frame:CreateLine(nil, "ARTWORK")
        self.lines[i] = l
    end
    l:Show()
    return l
end

function Chart:Dot(i)
    local d = self.dots[i]
    if not d then
        d = self.frame:CreateTexture(nil, "OVERLAY")
        self.dots[i] = d
    end
    d:Show()
    return d
end

-- series: { { day, price }, ... } oldest first. The whole width is the first day to the last.
function Chart:Draw(series)
    self:Leave()
    for _, l in ipairs(self.lines) do l:Hide() end
    for _, d in ipairs(self.dots) do d:Hide() end
    self.points = {}
    local n = #series
    if self.axes then
        for i = 1, 4 do self.grid[i]:SetShown(n > 0); self.ylab[i]:SetShown(n > 0) end
        for i = 1, 3 do self.xlab[i]:SetShown(n > 1 or (n == 1 and i == 2)) end
        self.msg:SetText(n == 0 and "No prices in this period" or "")
    end
    if n == 0 then return end

    local low, high = math.huge, 0
    for _, p in ipairs(series) do low, high = math.min(low, p[2]), math.max(high, p[2]) end
    local pad = math.max((high - low) * 0.08, high * 0.01, 1)
    low, high = math.max(0, low - pad), high + pad
    local d0, d1 = series[1][1], series[n][1]

    for i, p in ipairs(series) do
        local x = d1 > d0 and (p[1] - d0) / (d1 - d0) * self.w or self.w / 2
        self.points[i] = { x = x, y = (p[2] - low) / (high - low) * self.h, day = p[1], price = p[2] }
    end

    local col = Chart.ChangeColor(n > 1 and series[n][2] / series[1][2] - 1 or nil)
    for i = 2, n do
        local a, b = self.points[i - 1], self.points[i]
        local l = self:Line(i - 1)
        local gap = b.day - a.day > 1 -- days without data in between: a faint, thinner line
        l:SetThickness((gap and 1) or (self.axes and 2) or 1.25)
        l:SetColorTexture(col[1], col[2], col[3], gap and 0.4 or 1)
        l:SetStartPoint("BOTTOMLEFT", self.frame, a.x, a.y)
        l:SetEndPoint("BOTTOMLEFT", self.frame, b.x, b.y)
    end
    -- dots only where a point would otherwise not show: the newest, and lonely ones
    local k = 0
    for i, p in ipairs(self.points) do
        local before, after = self.points[i - 1], self.points[i + 1]
        local alone = not (before and p.day - before.day == 1) and not (after and after.day - p.day == 1)
        if (self.axes and alone) or i == n then
            k = k + 1
            local d, size = self:Dot(k), self.axes and 5 or 3
            d:SetSize(size, size)
            d:SetColorTexture(col[1], col[2], col[3], 1)
            d:ClearAllPoints()
            d:SetPoint("CENTER", self.frame, "BOTTOMLEFT", p.x, p.y)
        end
    end

    if self.axes then
        for i = 1, 4 do
            local f = (i - 1) / 3
            self.grid[i]:ClearAllPoints()
            self.grid[i]:SetPoint("BOTTOMLEFT", 0, f * self.h)
            self.ylab[i]:ClearAllPoints()
            self.ylab[i]:SetPoint("RIGHT", self.frame, "BOTTOMLEFT", -8, f * self.h)
            self.ylab[i]:SetText(CL.Money(low + (high - low) * f))
        end
        self.xlab[1]:SetText(CL.Date(d0))
        self.xlab[2]:SetText(n > 1 and d1 - d0 < 2 and "" or CL.Date(math.floor((d0 + d1) / 2)))
        self.xlab[3]:SetText(CL.Date(d1))
    end
end

---------------------------------------------------------------------------
-- Best time to post: bars = units listed, line = price, per local hour
---------------------------------------------------------------------------

local BAR, QUIET = { 0.30, 0.36, 0.52 }, { 0.50, 0.65, 0.95 }
Chart.QUIET, Chart.ORANGE = QUIET, { 1, 0.62, 0.25 }

function Chart:Bar(i)
    self.bars = self.bars or {}
    local b = self.bars[i]
    if not b then
        b = self.frame:CreateTexture(nil, "BORDER")
        self.bars[i] = b
    end
    b:Show()
    return b
end

-- h: from Data.Hours (or nil), nowHour: the current local hour.
function Chart:DrawHours(h, nowHour)
    self:Leave()
    for _, pool in ipairs({ self.lines, self.dots, self.bars or {} }) do
        for _, x in ipairs(pool) do x:Hide() end
    end
    self.points = {}
    local maxUnits, low, high = 0, math.huge, 0
    for hour = 0, 23 do
        local u, p = h and h.units[hour], h and h.price[hour]
        if u then maxUnits = math.max(maxUnits, u) end
        if p then low, high = math.min(low, p), math.max(high, p) end
    end
    local any, priced = maxUnits > 0 or high > 0, high > 0
    for i = 1, 4 do self.grid[i]:SetShown(any); self.ylab[i]:SetShown(priced) end
    for i = 1, 3 do self.xlab[i]:SetShown(any) end
    if not self.top then
        self.top = self.frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        self.top:SetPoint("BOTTOMLEFT", self.frame, "TOPLEFT", 0, 4)
        self.now = self.frame:CreateTexture(nil, "ARTWORK")
        self.now:SetColorTexture(1, 1, 1, 0.45)
        self.now:SetSize(1, self.h)
        self.nowText = self.frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        self.nowText:SetText("now")
    end
    self.top:SetShown(any)
    self.now:SetShown(any)
    self.nowText:SetShown(any)
    self.msg:SetText(any and "" or "No hourly data for this item.\nGoldwright only has it for the most traded items.")
    if not any then return end

    local pad = math.max((high - low) * 0.12, high * 0.01, 1)
    low, high = math.max(0, low - pad), high + pad
    local step, last, line = self.w / 24, nil, 0
    for hour = 0, 23 do
        local u, p = h.units[hour], h.price[hour]
        local x, quiet = (hour + 0.5) * step, CL.Data.IsQuiet(h, hour)
        if u and u > 0 then
            local b, col = self:Bar(hour + 1), quiet and QUIET or BAR
            b:SetColorTexture(col[1], col[2], col[3], quiet and 0.85 or 0.75)
            b:SetSize(step - 1.5, math.max(1, u / maxUnits * self.h * 0.94))
            b:ClearAllPoints()
            b:SetPoint("BOTTOM", self.frame, "BOTTOMLEFT", x, 0)
        end
        if u or p then
            local point = { x = x, y = p and (p - low) / (high - low) * self.h, hour = hour, price = p, units = u, quiet = quiet }
            self.points[#self.points + 1] = point
            if p and last and last.hour == hour - 1 then
                line = line + 1
                local l = self:Line(line)
                l:SetThickness(2)
                l:SetColorTexture(1, 0.82, 0, 1)
                l:SetStartPoint("BOTTOMLEFT", self.frame, last.x, last.y)
                l:SetEndPoint("BOTTOMLEFT", self.frame, x, point.y)
            end
            if p then last = point end
        end
    end

    for i = 1, 4 do
        local f = (i - 1) / 3
        self.grid[i]:ClearAllPoints()
        self.grid[i]:SetPoint("BOTTOMLEFT", 0, f * self.h)
        self.ylab[i]:ClearAllPoints()
        self.ylab[i]:SetPoint("RIGHT", self.frame, "BOTTOMLEFT", -8, f * self.h)
        if priced then self.ylab[i]:SetText(CL.Money(low + (high - low) * f)) end
        if i <= 3 then
            self.xlab[i]:ClearAllPoints()
            self.xlab[i]:SetPoint("TOP", self.frame, "BOTTOMLEFT", i * 6 * step, -6)
            self.xlab[i]:SetText(CL.Hour(i * 6))
        end
    end
    self.top:SetText(("Line: price.  Bars: units listed, up to %s"):format(CL.Number(maxUnits)))
    local x = (nowHour + 0.5) * step
    self.now:ClearAllPoints()
    self.now:SetPoint("BOTTOM", self.frame, "BOTTOMLEFT", x, 0)
    self.nowText:ClearAllPoints()
    self.nowText:SetPoint("TOP", self.frame, "BOTTOMLEFT", x, -6)
    for i = 1, 3 do -- no room for both labels
        if math.abs(i * 6 * step - x) < 34 then self.xlab[i]:Hide() end
    end
end

---------------------------------------------------------------------------
-- Hover: a line and a dot on the nearest day or hour, values in the tooltip
---------------------------------------------------------------------------

function Chart:EnableHover()
    local f = self.frame
    local cross = f:CreateTexture(nil, "ARTWORK")
    cross:SetColorTexture(1, 1, 1, 0.25)
    cross:SetSize(1, self.h)
    cross:Hide()
    local mark = f:CreateTexture(nil, "OVERLAY", nil, 2)
    mark:SetColorTexture(1, 0.82, 0, 1)
    mark:SetSize(7, 7)
    mark:Hide()
    self.cross, self.mark = cross, mark
    f:EnableMouse(true)
    f:SetScript("OnEnter", function()
        f:SetScript("OnUpdate", function()
            local x = GetCursorPosition() / f:GetEffectiveScale() - (f:GetLeft() or 0)
            self:HoverAt(x)
        end)
    end)
    f:SetScript("OnLeave", function() self:Leave() end)
end

function Chart:HoverAt(x)
    local best, dist
    for i, p in ipairs(self.points) do
        local d = math.abs(p.x - x)
        if not dist or d < dist then best, dist = i, d end
    end
    if not best or best == self.at then return end
    self.at = best
    local p, prev = self.points[best], self.points[best - 1]
    self.cross:ClearAllPoints()
    self.cross:SetPoint("BOTTOM", self.frame, "BOTTOMLEFT", p.x, 0)
    self.cross:Show()
    self.mark:ClearAllPoints()
    self.mark:SetPoint("CENTER", self.frame, "BOTTOMLEFT", p.x, p.y or 0)
    self.mark:SetShown(p.y ~= nil)
    GameTooltip:SetOwner(self.frame, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("BOTTOMLEFT", self.frame, "BOTTOMLEFT", p.x + 10, (p.y or 0) + 10)
    if p.hour then
        GameTooltip:SetText(CL.Hour(p.hour) .. " - " .. CL.Hour(p.hour + 1))
        GameTooltip:AddLine("Price: " .. (p.price and CL.Money(p.price) or "-"), 1, 1, 1)
        GameTooltip:AddLine("Listed: " .. (p.units and CL.Number(p.units) or "-"), 1, 1, 1)
        if p.quiet then GameTooltip:AddLine("Fewest listed", QUIET[1], QUIET[2], QUIET[3]) end
        GameTooltip:Show()
        return
    end
    GameTooltip:SetText(CL.Date(p.day))
    GameTooltip:AddLine(CL.Money(p.price), 1, 1, 1)
    if prev then
        local change = p.price / prev.price - 1
        local col = Chart.ChangeColor(change)
        GameTooltip:AddLine(CL.Percent(change) .. " since " .. CL.Date(prev.day), col[1], col[2], col[3])
    end
    GameTooltip:Show()
end

function Chart:Leave()
    if not self.cross then return end
    self.frame:SetScript("OnUpdate", nil)
    if self.at then GameTooltip:Hide() end
    self.at = nil
    self.cross:Hide()
    self.mark:Hide()
end
