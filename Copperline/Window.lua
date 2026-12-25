-- Copperline: the window. Watchlist with small charts on the left, the selected item on the right.
-- Built the first time it is opened.

local _, CL = ...
local D, Chart = CL.Data, CL.Chart
local W = {}
CL.Window = W

local WIDTH, HEIGHT = 760, 470
local LIST_W, ROW_H, ROWS, HEAD_H = 262, 38, 8, 20
local CHART_W, CHART_H = 392, 210
local TOP = 62
local function pages() return { home = CL.Home, plan = CL.Plan, sales = CL.Sales, scanner = CL.Scanner, tracker = CL.Tracker, almanac = CL.Almanac, settings = CL.Settings } end
local GOLD, EDGE = CL.GOLD, CL.EDGE
local text, setChosen = CL.Text, CL.Choose
local WHITE = "Interface\\Buttons\\WHITE8x8"
local RANGES = { { 7, "7 days" }, { 30, "30 days" }, { 90, "90 days" }, { 0, "All" } } -- 0 = everything

function CL.ItemIcon(id)
    return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
        or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local icon = CL.ItemIcon

local function itemTooltip(owner, id)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. id)
    GameTooltip:Show()
end

function CL.Range()
    local r = CL.db.range
    return r ~= 0 and r or nil
end
local range = CL.Range

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------

local function createFrame()
    local ok, f = pcall(CreateFrame, "Frame", "CopperlineFrame", UIParent, "PortraitFrameTemplate")
    if not ok then
        f = CL.Panel(UIParent, 0.95)
        _G.CopperlineFrame = f
        local x = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        x:SetPoint("TOPRIGHT")
        x:SetScript("OnClick", function() f:Hide() end)
    end
    local holder = f.PortraitContainer
    local portrait = (holder and holder.portrait) or f.portrait
    if portrait and portrait.SetTexture then
        -- a coin, cut round to fit the ring
        portrait:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
        local owner = holder and holder.CreateMaskTexture and holder or f
        if owner.CreateMaskTexture and portrait.AddMaskTexture then
            local mask = owner:CreateMaskTexture()
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(portrait)
            portrait:AddMaskTexture(mask)
        end
    end
    local title = f.TitleContainer and f.TitleContainer.TitleText or f.TitleText
    if not title then
        title = text(f, "GameFontNormal")
        title:SetPoint("TOP", 0, -6)
    end
    title:SetText("Copperline")

    f:SetSize(WIDTH, HEIGHT)
    f:SetFrameStrata("MEDIUM")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local point, _, rel, x, y = f:GetPoint(1)
        CL.db.pos = { point, rel, x * f:GetScale(), y * f:GetScale() } -- as if it were at 100%
    end)
    if f.SetDontSavePosition then f:SetDontSavePosition(true) end
    tinsert(UISpecialFrames, "CopperlineFrame") -- Escape closes it
    f:Hide()
    f:SetScript("OnShow", function() D.RecordAll(); W:Refresh() end)
    -- drop an item anywhere on the window to watch it
    f:SetScript("OnReceiveDrag", function() W:TakeCursorItem() end)
    f:SetScript("OnMouseUp", function() W:TakeCursorItem() end)
    return f
end

-- The dots at the left of a row: drag to move the item, right-click to put it first.
local function createGrip(r)
    local g = CreateFrame("Button", nil, r)
    g:SetSize(18, ROW_H)
    g:SetPoint("LEFT")
    g:RegisterForClicks("RightButtonUp")
    g.dots = {}
    for n = 0, 5 do
        local t = g:CreateTexture(nil, "ARTWORK")
        t:SetSize(2, 2)
        t:SetPoint("CENTER", n % 2 * 4 - 2, 5 - math.floor(n / 2) * 5)
        t:SetColorTexture(0.72, 0.62, 0.45, 0.6)
        g.dots[n + 1] = t
    end
    local function lit(a) for _, t in ipairs(g.dots) do t:SetColorTexture(0.72, 0.62, 0.45, a) end end
    g:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then W:StartDrag(r.id) end end)
    g:SetScript("OnMouseUp", function(_, button) if button == "LeftButton" then W:StopDrag() end end)
    g:SetScript("OnClick", function() if D.Move(r.id, 1) then W:Refresh() end end)
    g:SetScript("OnEnter", function()
        lit(1)
        if W.dragging then return end
        GameTooltip:SetOwner(g, "ANCHOR_RIGHT")
        GameTooltip:SetText("Drag to move")
        GameTooltip:AddLine("Right-click: put it first", 1, 1, 1)
        if CL.db.widget.style ~= "off" then GameTooltip:AddLine(("The first %d are in the widget."):format(CL.Get("items")), 1, 1, 1) end
        GameTooltip:Show()
    end)
    g:SetScript("OnLeave", function() lit(0.6); GameTooltip:Hide() end)
    return g
end

local function createRow(list)
    local r = CreateFrame("Button", nil, list)
    r:SetSize(LIST_W - 2, ROW_H)
    r.sel = r:CreateTexture(nil, "BACKGROUND")
    r.sel:SetAllPoints()
    r.sel:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.13)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.05)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(26, 26)
    r.icon:SetPoint("LEFT", 20, 0)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.name = text(r, "GameFontHighlight")
    r.name:SetPoint("TOPLEFT", 52, -5)
    r.name:SetWidth(130)
    r.price = text(r, "GameFontHighlightSmall")
    r.price:SetPoint("BOTTOMLEFT", 52, 5)
    r.change = text(r, "GameFontHighlightSmall", "RIGHT")
    r.change:SetPoint("BOTTOMRIGHT", -84, 5)
    r.spark = Chart.New(r, 62, 15)
    r.spark.frame:SetPoint("TOPRIGHT", -14, -5)
    r.signal = text(r, "GameFontHighlightSmall", "RIGHT")
    r.signal:SetPoint("BOTTOMRIGHT", -14, 5)
    r.grip = createGrip(r)
    r.x = CreateFrame("Button", nil, r)
    r.x:SetSize(16, 16)
    r.x:SetPoint("TOPRIGHT", -1, -1)
    r.x:SetNormalTexture("Interface\\Buttons\\UI-StopButton")
    r.x:SetAlpha(0)
    r.x:SetScript("OnClick", function() W:Remove(r.id) end)
    r.x:SetScript("OnEnter", function(s)
        s:SetAlpha(1)
        GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
        GameTooltip:SetText("Stop watching")
        GameTooltip:AddLine("Its price history is kept.", 1, 1, 1)
        GameTooltip:Show()
    end)
    r.x:SetScript("OnLeave", function(s) s:SetAlpha(0); GameTooltip:Hide() end)
    r:SetScript("OnClick", function() W:Select(r.id) end)
    r:SetScript("OnEnter", function() r.x:SetAlpha(0.6); itemTooltip(r, r.id) end)
    r:SetScript("OnLeave", function() if not r.x:IsMouseOver() then r.x:SetAlpha(0) end; GameTooltip:Hide() end)
    r:SetScript("OnReceiveDrag", function() W:TakeCursorItem() end)
    return r
end

local function createSearch(self, f)
    local e = CreateFrame("EditBox", nil, f, "BackdropTemplate")
    e:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    e:SetBackdropColor(0.03, 0.02, 0.015, 1)
    e:SetBackdropBorderColor(EDGE[1], EDGE[2], EDGE[3], 0.6)
    e:SetSize(158, 24)
    e:SetPoint("TOPLEFT", 64, -30)
    e:SetFontObject(ChatFontNormal)
    e:SetTextInsets(8, 8, 0, 0)
    e:SetAutoFocus(false)
    e.hint = text(e, "GameFontDisable")
    e.hint:SetPoint("LEFT", 8, 0)
    e.hint:SetText("Add an item...")
    self.search = e

    local drop = CL.Panel(f, 1)
    drop:SetPoint("TOPLEFT", e, "BOTTOMLEFT", 0, -2)
    drop:SetFrameStrata("DIALOG")
    drop:SetWidth(270)
    drop:Hide()
    drop.rows = {}
    for i = 1, 8 do
        local r = CreateFrame("Button", nil, drop)
        r:SetSize(268, 24)
        r:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 24)
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.13)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", 5, 0)
        r.name = text(r)
        r.name:SetPoint("LEFT", 29, 0)
        r.name:SetWidth(155)
        r.price = text(r, "GameFontDisableSmall", "RIGHT")
        r.price:SetPoint("RIGHT", -7, 0)
        r:SetScript("OnClick", function() W:Add(r.id) end)
        drop.rows[i] = r
    end
    self.drop = drop

    e:SetScript("OnTextChanged", function() W:Search(e:GetText()) end)
    e:SetScript("OnEscapePressed", function() e:SetText(""); e:ClearFocus() end)
    e:SetScript("OnEnterPressed", function()
        if drop:IsShown() and drop.rows[1].id then W:Add(drop.rows[1].id) end
    end)
    e:SetScript("OnReceiveDrag", function() W:TakeCursorItem() end)
    e:SetScript("OnMouseUp", function() W:TakeCursorItem() end)

    -- Shift-clicked items are added while the box has the cursor.
    local function onLink(link)
        local id = type(link) == "string" and e:IsVisible() and e:HasFocus() and link:match("item:(%d+)")
        if id then W:Add(tonumber(id)) end
    end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        hooksecurefunc(ChatFrameUtil, "InsertLink", onLink)
    elseif ChatEdit_InsertLink then
        hooksecurefunc("ChatEdit_InsertLink", onLink)
    end
end

-- Widget: Off, Charts or Strip, under the watchlist.
local function createWidgetChoice(self, list)
    local f = CreateFrame("Frame", nil, list)
    f:SetSize(LIST_W - 2, 26)
    f:SetPoint("BOTTOM", 0, 2)
    self.choice = f
    self.styles = {}
    local x = -6
    for _, s in ipairs({ { "strip", "Strip", 44 }, { "charts", "Charts", 50 }, { "off", "Off", 34 } }) do
        local b = CL.Button(f, s[3], s[2], function() CL.Widget:SetStyle(s[1]) end)
        b:SetPoint("RIGHT", x, 0)
        x = x - s[3] - 3
        b.style = s[1]
        self.styles[#self.styles + 1] = b
    end
    local label = text(f, "GameFontDisableSmall")
    label:SetPoint("LEFT", 9, 0)
    label:SetText("Widget on screen")
end

-- The pages, beside the search box, and the settings at the far right.
local function createPages(self, f)
    self.pages = {}
    local x = 230
    for _, p in ipairs({ { "home", "Home", 50 }, { "plan", "Plan", 44 }, { "list", "Watchlist", 72 }, { "scanner", "Scanner", 62 }, { "tracker", "Tracker", 60 },
        { "almanac", "Almanac", 64 }, { "sales", "Sales", 48 } }) do
        local b = CL.Button(f, p[3], p[2], function() W:SetPage(p[1]) end)
        b:SetPoint("TOPLEFT", x, -32)
        x = x + p[3] + 3
        b.page = p[1]
        self.pages[#self.pages + 1] = b
    end
    local b = CL.Button(f, 62, "Settings", function() W:SetPage("settings") end)
    b:SetPoint("TOPRIGHT", -12, -32)
    b.page = "settings"
    self.pages[#self.pages + 1] = b
end

local function createDetail(self, f)
    local d = CL.Panel(f)
    d:SetPoint("TOPLEFT", LIST_W + 20, -TOP)
    d:SetPoint("BOTTOMRIGHT", -12, 34)
    self.detail = d
    d.icon = d:CreateTexture(nil, "ARTWORK")
    d.icon:SetSize(34, 34)
    d.icon:SetPoint("TOPLEFT", 12, -12)
    d.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    d.name = text(d, "GameFontNormalLarge")
    d.name:SetPoint("TOPLEFT", 56, -11)
    d.name:SetWidth(220)
    d.price = text(d, "GameFontHighlight")
    d.price:SetPoint("TOPLEFT", 56, -31)
    d.change = text(d, "GameFontHighlight")
    d.change:SetPoint("LEFT", d.price, "RIGHT", 10, 0)

    d.signal = text(d, "GameFontHighlightSmall")
    d.signal:SetPoint("TOPLEFT", 56, -48)
    d.signal:SetWidth(226)

    -- which chart: price history or best time to post
    d.views = {}
    local x = -10
    for _, v in ipairs({ { "hours", "Best time to post", 104 }, { "history", "Price history", 80 } }) do
        local b = CL.Button(d, v[3], v[2], function() CL.db.view = v[1]; W:Refresh() end)
        b:SetPoint("TOPRIGHT", x, -9)
        x = x - v[3] - 4
        b.view = v[1]
        d.views[#d.views + 1] = b
    end
    d.note = text(d, "GameFontDisableSmall", "RIGHT")
    d.note:SetPoint("TOPRIGHT", -12, -36)
    d.note:SetText("14-day average, your time")

    d.ranges = {}
    x = -10
    for i = #RANGES, 1, -1 do
        local days, label = RANGES[i][1], RANGES[i][2]
        local b = CreateFrame("Button", nil, d)
        b:SetSize(i == #RANGES and 26 or 46, 20)
        b:SetPoint("TOPRIGHT", x, -32)
        x = x - b:GetWidth() - 2
        b.fs = text(b, "GameFontNormalSmall", "CENTER")
        b.fs:SetPoint("CENTER")
        b.fs:SetText(label)
        b.line = b:CreateTexture(nil, "ARTWORK")
        b.line:SetSize(b:GetWidth() - 8, 1)
        b.line:SetPoint("BOTTOM")
        b.line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        b.days = days
        b:SetScript("OnClick", function() CL.db.range = days; W:Refresh() end)
        d.ranges[i] = b
    end

    d.chart = Chart.New(d, CHART_W, CHART_H, { axes = true })
    d.chart.frame:SetPoint("TOPLEFT", 64, -68)
    d.hours = Chart.New(d, CHART_W, CHART_H - 6, { axes = true })
    d.hours.frame:SetPoint("TOPLEFT", 64, -76)

    d.stats = {}
    for i = 1, 6 do
        local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
        local cap = text(d, "GameFontDisableSmall")
        cap:SetPoint("BOTTOMLEFT", 20 + col * 154, 53 - row * 32)
        local val = text(d, "GameFontHighlight")
        val:SetPoint("TOPLEFT", cap, "BOTTOMLEFT", 0, -2)
        val.cap = cap
        d.stats[i] = val
    end

    self.empty = text(f, "GameFontDisable", "CENTER")
    self.empty:SetPoint("CENTER", d, "CENTER")
    self.empty:SetWidth(360)
    if self.empty.SetWordWrap then self.empty:SetWordWrap(true) end
end

function W:Create()
    if self.frame then return end
    local f = createFrame()
    self.frame = f
    createSearch(self, f)
    createPages(self, f)
    self.page = self.page or CL.Get("open") == "last" and CL.db.page or "home"

    local list = CL.Panel(f)
    list:SetPoint("TOPLEFT", 12, -TOP)
    list:SetPoint("BOTTOMLEFT", 12, 34)
    list:SetWidth(LIST_W)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) W.offset = (W.offset or 0) - delta; W:Refresh() end)
    list:SetScript("OnHide", function() W:StopDrag() end)
    self.list, self.rows, self.offset = list, {}, 0
    for i = 1, ROWS do self.rows[i] = createRow(list) end
    self.heads = {}
    for i, label in ipairs({ "In the widget", "Only in this list" }) do
        local h = CreateFrame("Frame", nil, list)
        h:SetSize(LIST_W - 2, HEAD_H)
        local fs = text(h, i == 1 and "GameFontNormalSmall" or "GameFontDisableSmall")
        fs:SetPoint("LEFT", 9, 0)
        fs:SetText(label)
        if i == 2 then
            local line = h:CreateTexture(nil, "ARTWORK")
            line:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 0.8)
            line:SetSize(LIST_W - 2, 1)
            line:SetPoint("TOP")
        end
        self.heads[i] = h
    end

    createDetail(self, f)
    -- shown while looking at an item from the Scanner that isn't in the list
    local add = CL.Button(list, LIST_W - 14, "", function() W:Add(W.peek) end, true)
    add:SetHeight(22)
    add:SetPoint("BOTTOM", 0, 5)
    add.fs:SetWidth(LIST_W - 24)
    self.addPeek = add
    createWidgetChoice(self, list)
    for _, page in pairs(pages()) do page:Create(f, TOP) end -- Home is wider than the others
    self.foot = text(f, "GameFontDisableSmall")
    self.foot:SetPoint("BOTTOMLEFT", 16, 13)
    self.foot:SetWidth(WIDTH - 32)
    self:Restyle()
end

-- Size and place, from the settings. owner: something in the window that must stay where it is on screen.
function W:Restyle(owner)
    local f = self.frame
    if not f then return end
    local old, new = f:GetScale(), CL.Get("window") / 100
    if owner and old ~= new and f:GetLeft() then
        local x, y = owner:GetCenter()
        CL.db.pos = { "TOPLEFT", "BOTTOMLEFT", f:GetLeft() * old + (x - f:GetLeft()) * (old - new), f:GetTop() * old + (y - f:GetTop()) * (old - new) }
    end
    f:SetScale(new)
    f:ClearAllPoints()
    local p = CL.db.pos
    if p then f:SetPoint(p[1], UIParent, p[2], p[3] / new, p[4] / new) else f:SetPoint("CENTER") end
end

---------------------------------------------------------------------------
-- Filling
---------------------------------------------------------------------------

function CL.SetItemName(fs, w)
    local name, quality = CL.ItemInfo(w.id)
    fs:SetText(name or w.name)
    local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if c then fs:SetTextColor(c.r, c.g, c.b) else fs:SetTextColor(1, 1, 1) end
end

function CL.SetChange(fs, change, suffix)
    local c = Chart.ChangeColor(change)
    fs:SetText(change and (CL.Percent(change) .. (suffix or "")) or "")
    fs:SetTextColor(c[1], c[2], c[3])
end

local LEVELS = { high = "High", low = "Low" }
function CL.SignalColor(signal)
    return signal.level == "high" and Chart.ORANGE or signal.level == "low" and Chart.QUIET or Chart.GREY
end

-- "High" or "Low" (with the percentage when long); nothing when the price is normal or unknown.
function CL.SetSignal(fs, signal, long)
    local level = signal and LEVELS[signal.level]
    fs:SetText(level and (long and level .. " " .. CL.Percent(signal.dev) or level) or "")
    if level then
        local c = CL.SignalColor(signal)
        fs:SetTextColor(c[1], c[2], c[3])
    end
end

function CL.SignalText(signal)
    local pct = math.floor(math.abs(signal.dev) * 100 + 0.5)
    return (LEVELS[signal.level] or "Normal") .. (pct == 0 and ": at its 7-day average"
        or (": %d%% %s 7-day average"):format(pct, signal.dev > 0 and "above" or "below"))
end

local setName, setChange = CL.SetItemName, CL.SetChange

function W:Refresh()
    CL.Widget:Refresh()
    if not (self.frame and self.frame:IsShown()) then return end -- filled when it opens
    if self.page ~= "settings" then CL.db.page = self.page end
    for _, b in ipairs(self.styles) do setChosen(b, b.style == CL.db.widget.style) end
    local watch = CL.db.watch
    for _, b in ipairs(self.pages) do setChosen(b, b.page == self.page) end
    self.list:SetShown(self.page == "list")
    for name, page in pairs(pages()) do page.page:SetShown(self.page == name) end
    self.search.hint:SetText(self.page == "tracker" and "Add to my list..." or (self.page == "almanac" or self.page == "home" or self.page == "sales" or self.page == "plan") and "Find an item..." or "Add an item...")
    if self.page ~= "list" then
        self.detail:Hide()
        self.empty:Hide()
        pages()[self.page]:Refresh()
        self:RefreshFoot()
        return
    end
    if self.peek and D.Watching(self.peek) then self.peek = nil end
    if self.peek then
        self.selected = self.peek
        self.addPeek.fs:SetText("+ Add " .. D.Name(self.peek))
    elseif not (self.selected and D.Watching(self.selected)) then
        self.selected = watch[1] and watch[1].id
    end
    self.addPeek:SetShown(self.peek ~= nil)
    self.choice:SetShown(self.peek == nil)
    self.offset = math.max(0, math.min(self.offset, #watch - ROWS))
    -- headings around the widget's items, while there is a widget
    local y, headed = 1, CL.db.widget.style ~= "off"
    for _, h in ipairs(self.heads) do h:Hide() end
    for i, r in ipairs(self.rows) do
        local place = i + self.offset
        local w = watch[place]
        r:SetShown(w ~= nil)
        if w then
            local head = headed and self.heads[place == 1 and 1 or place == CL.Get("items") + 1 and 2 or 0]
            if head then
                head:ClearAllPoints()
                head:SetPoint("TOPLEFT", 1, -y)
                head:Show()
                y = y + HEAD_H
            end
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 1, -y)
            r.top = y
            y = y + ROW_H
            local series = D.Series(w.id, range())
            local stats, now = D.Stats(series), D.Latest(w.id)
            r.id = w.id
            r.sel:SetShown(w.id == self.selected or w.id == self.dragging)
            if w.id == self.dragging then
                r.sel:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.28)
            else
                r.sel:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.13)
            end
            r.icon:SetTexture(icon(w.id))
            setName(r.name, w)
            r.price:SetText(now and CL.Money(now.price) or "-")
            setChange(r.change, stats and stats.change)
            CL.SetSignal(r.signal, D.Signal(w.id), true)
            r.spark:Draw(series)
        end
    end
    self:RefreshDetail()
    self:RefreshFoot()
end

function W:RefreshDetail()
    local d, id = self.detail, self.selected
    local w = id and (CL.db.watch[D.Watching(id) or 0] or { id = id, name = D.Name(id) })
    d:SetShown(w ~= nil)
    self.empty:SetShown(w == nil)
    if not w then
        local pack, why = D.Pack()
        self.empty:SetText(pack and "Your watchlist is empty.\n\nType an item's name in the box above, or drag an item onto this window."
            or why == "schema" and "Goldwright's data has a new format. Copperline needs an update to read it."
            or ("No price data for %s.\n\nInstall Goldwright and its data pack, and check that both are ticked in the AddOns list.")
                :format((D.House().pack:gsub("_", " "))))
        return
    end
    local now, hourly = D.Latest(id), CL.db.view == "hours"
    d.icon:SetTexture(icon(id))
    setName(d.name, w)
    d.price:SetText(now and CL.Money(now.price) or "-")
    for _, b in ipairs(d.views) do
        setChosen(b, b.view == CL.db.view)
    end
    for _, b in ipairs(d.ranges) do
        local on = b.days == CL.db.range
        b:SetShown(not hourly)
        b.line:SetShown(on)
        if on then b.fs:SetTextColor(1, 0.82, 0) else b.fs:SetTextColor(0.66, 0.59, 0.48) end
    end
    local signal = not hourly and D.Signal(id)
    d.signal:SetText(signal and CL.SignalText(signal) or "")
    if signal then
        local sc = CL.SignalColor(signal)
        d.signal:SetTextColor(sc[1], sc[2], sc[3])
    end
    d.note:SetShown(hourly)
    d.chart.frame:SetShown(not hourly)
    d.hours.frame:SetShown(hourly)
    if hourly then self:FillHours(id, now) else self:FillHistory(id, now) end
end

-- values: { label, text, color? } per box, six of them
local function setStats(d, values)
    for i, v in ipairs(values) do
        local fs, c = d.stats[i], v[3]
        fs.cap:SetText(v[1])
        fs:SetText(v[2] or "-")
        if c then fs:SetTextColor(c[1], c[2], c[3]) else fs:SetTextColor(1, 1, 1) end
    end
end

function W:FillHistory(id, now)
    local d, series = self.detail, D.Series(id, range())
    local stats, sold = D.Stats(series), D.SoldPerDay(id)
    local stock = now and now.units and sold and sold > 0 and now.units / sold
    setChange(d.change, stats and stats.change, stats and #series > 1 and (" since " .. CL.Date(series[1][1])))
    d.chart:Draw(series)
    setStats(d, {
        { "Low", stats and CL.Money(stats.low) },
        { "Average", stats and CL.Money(stats.avg) },
        { "High", stats and CL.Money(stats.high) },
        { "Cheapest now", now and now.min and CL.Money(now.min) },
        { "Listed", now and now.units and (CL.Number(now.units) .. (stock and "  (" .. CL.Days(stock) .. " of sales)" or "")) },
        { "Sold per day", sold and ("about " .. CL.Number(sold)) },
    })
end

local HOUSES = { A = "Alliance", H = "Horde", N = "Blackwater" }

function W:FillHours(id, now)
    local d, h, normal = self.detail, D.Hours(id), D.Normal(id)
    -- today's cheapest against the normal price
    local pct = now and normal and math.floor(math.abs((now.min or now.price) / normal - 1) * 100 + 0.5)
    local below = pct and (now.min or now.price) < normal
    d.change:SetText(not pct and "" or pct < 3 and "about normal" or (pct .. (below and "% below normal" or "% above normal")))
    local c = pct and pct >= 3 and (below and Chart.QUIET or Chart.ORANGE) or Chart.GREY
    d.change:SetTextColor(c[1], c[2], c[3])

    d.hours:DrawHours(h, date("*t", D.Now()).hour)
    local hi, lo
    for hour = 0, 23 do
        local p = h and h.price[hour]
        if p and (not hi or p > h.price[hi]) then hi = hour end
        if p and (not lo or p < h.price[lo]) then lo = hour end
    end
    local function at(hour) return hour and (CL.Hour(hour) .. "  " .. CL.Money(h.price[hour])) end
    local others = {}
    for _, s in ipairs({ "A", "H", "N" }) do
        if s ~= D.House().side then
            local p = D.PriceIn(id, s)
            others[#others + 1] = { HOUSES[s], p and CL.Money(p) or "none listed" }
        end
    end
    setStats(d, {
        { "Fewest listed", h and (h.quiet and (CL.Hour(h.quiet) .. " - " .. CL.Hour(h.quiet + D.QUIET_HOURS))
            or "same all day"), h and h.quiet and Chart.QUIET },
        { "Highest price", at(hi) },
        { "Lowest price", at(lo) },
        { "Normal, last 7 days", normal and CL.Money(normal) },
        others[1], others[2],
    })
end

-- How fresh the prices are; a note when the data pack is getting old.
function W:RefreshFoot()
    local h, pack = D.House(), D.Pack()
    if not pack then self.foot:SetText("") return end
    local scan = GoldwrightScans and GoldwrightScans.houses and GoldwrightScans.houses[h.key]
    local age = math.floor((D.Now() - pack.snapshotAt) / D.DAY)
    local s = ("%s %s   Goldwright data: %s"):format(h.pack:gsub("_", " "), h.side == "H" and "Horde" or "Alliance",
        CL.DateOf(pack.snapshotAt))
    if scan and scan.at then s = s .. "   Your last scan: " .. CL.DateOf(scan.at) end
    if age > 2 then s = s .. ("   |cffffb040Data pack is %d days old: update it for the missing days|r"):format(age) end
    self.foot:SetText(s)
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

function W:Search(query)
    self.search.hint:SetShown(query == "")
    local found = D.Find(query, 8)
    for i, r in ipairs(self.drop.rows) do
        local hit = found[i]
        r:SetShown(hit ~= nil)
        r.id = hit and hit.id
        if hit then
            local now = D.Latest(hit.id)
            r.icon:SetTexture(icon(hit.id))
            r.name:SetText(hit.name)
            local have = self.page == "tracker" and CL.Tracker:Tracking(hit.id) and "tracking"
                or self.page ~= "tracker" and self.page ~= "almanac" and D.Watching(hit.id) and "watching"
            r.price:SetText(have or now and CL.Money(now.price) or "-")
        end
    end
    self.drop:SetHeight(#found * 24 + 2)
    self.drop:SetShown(#found > 0)
end

-- Selects an item and scrolls the list to it.
function W:Reveal(id)
    self.selected, self.peek, self.page = id, nil, "list"
    local i = D.Watching(id)
    if i <= self.offset then self.offset = i - 1 elseif i > self.offset + ROWS then self.offset = i - ROWS end
end

function W:SetPage(page)
    self.page = page
    if page ~= "list" then self.peek = nil end
    if self.search:GetText() ~= "" then self:Search(self.search:GetText()) end -- it means something else there
    self:Refresh()
end

-- Opens the window, on a page if one is given.
function W:Show(page)
    self:Create()
    if page then self:SetPage(page) end
    if not self.frame:IsShown() then self.frame:Show() end
end

-- Shows an item from the Scanner or the Tracker on the Watchlist page, without adding it.
function W:Peek(id)
    if D.Watching(id) then self:Reveal(id) else self.peek, self.page = id, "list" end
    self:Refresh()
end

-- Opens the window on a watched item (a click in the widget).
function W:Open(id)
    self:Create()
    if D.Watching(id) then self:Reveal(id) end
    if self.frame:IsShown() then self:Refresh() else self:Show() end
end

-- Dragging a row: it takes the place under the mouse at once; near the ends a long list scrolls.
function W:StartDrag(id)
    self.dragging, self.scrollAt = id, 0
    GameTooltip:Hide()
    self:Refresh()
    self.list:SetScript("OnUpdate", function() W:DragTo() end)
end

function W:DragTo()
    if not IsMouseButtonDown("LeftButton") then return self:StopDrag() end
    local _, y = GetCursorPosition()
    y = self.list:GetTop() - y / self.list:GetEffectiveScale()
    local watch, to = CL.db.watch, nil
    local last = math.min(ROWS, #watch - self.offset)
    if y < self.rows[1].top then
        to = self.offset
    elseif y > self.rows[last].top + ROW_H then
        to = self.offset + last + 1
    else
        for i = 1, last do
            local top = self.rows[i].top
            if y >= top and y < top + ROW_H then to = self.offset + i end
        end
    end
    if not to then return end -- on a heading
    if to <= self.offset or to > self.offset + last then
        -- past an end: one step at a time
        if GetTime() < self.scrollAt then return end
        self.scrollAt = GetTime() + 0.15
        to = math.max(1, math.min(to, #watch))
        if to <= self.offset then self.offset = to - 1 elseif to > self.offset + ROWS then self.offset = to - ROWS end
    end
    if D.Move(self.dragging, to) then self:Refresh() end
end

function W:StopDrag()
    if not self.dragging then return end
    self.dragging = nil
    self.list:SetScript("OnUpdate", nil)
    self:Refresh()
end

-- On the Tracker page the search box, dragged items and links go to the Tracker.
function W:Add(id)
    if self.page == "home" or self.page == "sales" or self.page == "plan" then -- just looking
        self.search:SetText("")
        self.search:ClearFocus()
        self:Search("")
        if D.Known(id) then self:Peek(id) else CL.Print("Goldwright has no prices for " .. D.Name(id) .. ".") end
        return
    end
    if self.page == "almanac" then
        CL.Almanac:Find(id)
        self.search:SetText("")
        self.search:ClearFocus()
        self:Search("")
        self:Refresh()
        return
    end
    if self.page == "tracker" then
        if D.Latest(id) then
            CL.Tracker:Add(id)
            CL.db.tracker.ignore[id] = nil
            if CL.db.tracker.mode == "all" then
                CL.Print(D.Name(id) .. " is on your list. Everything is counted now; choose Only my list to count just that.")
            end
        else CL.Print("Goldwright has no prices for " .. D.Name(id) .. ".") end
        self.search:SetText("")
        self.search:ClearFocus()
        self:Search("")
        self:Refresh()
        return
    end
    local ok, why = D.Watch(id)
    if ok or why == "already" then
        self:Reveal(id)
    else
        CL.Print("Goldwright has no prices for " .. D.Name(id) .. ".")
    end
    self.search:SetText("")
    self.search:ClearFocus()
    self:Search("")
    self:Refresh()
end

function W:Remove(id)
    D.Unwatch(id)
    GameTooltip:Hide()
    self:Refresh()
end

function W:Select(id)
    if self:TakeCursorItem() then return end
    self.selected, self.peek = id, nil
    self:Refresh()
end

function W:TakeCursorItem()
    local kind, id = GetCursorInfo()
    if kind ~= "item" or not id then return false end
    ClearCursor()
    self:Add(id)
    return true
end

function W:Toggle()
    self:Create()
    if self.frame:IsShown() then self.frame:Hide() return end
    if CL.Get("open") == "home" then
        self.page, self.peek = "home", nil
    elseif self.page == "settings" then
        self.page = CL.db.page or "home"
    end
    self:Show()
end
