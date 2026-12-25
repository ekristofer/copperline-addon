-- A small fake WoW client: frames keep their size, points and text, so tests can read them and
-- preview.py can draw them. Unknown widget methods do nothing.
Mock = { frames = {}, timers = {}, prints = {}, now = 1797919200, hooks = {} }
local W = {}
local function parent(w) return w.parent end
local noop = function() end
local meta = { __index = function(_, k)
    if W[k] then return W[k] end
    if type(k) == "string" and k:match("^%u") and (k:match("^Set") or k:match("^Enable") or k:match("^Register") or k:match("^Start") or k:match("^Stop")) then return noop end
end }
local function new(kind, p, layer)
    local w = setmetatable({ kind = kind, parent = p, points = {}, shown = true, scripts = {}, kids = {}, layer = layer, alpha = 1, w = 0, h = 0 }, meta)
    if p then table.insert(p.kids, w) end
    table.insert(Mock.frames, w)
    return w
end
function W:SetSize(w, h) self.w, self.h = w, h end
function W:SetWidth(w) self.w = w; self.fixedW = true end
function W:SetHeight(h) self.h = h end
function W:GetWidth() return self.w end
function W:SetPoint(p, a, b, c, d)
    local rel, rp, x, y
    if type(a) == "table" then
        rel = a
        if type(b) == "string" then rp, x, y = b, c, d else rp, x, y = p, b, c end
    elseif type(a) == "string" then error("SetPoint: relative frame missing")
    else rel, rp, x, y = self.parent, p, a, b end
    table.insert(self.points, { p, rel, rp, x or 0, y or 0 })
end
function W:GetPoint(i) local p = self.points[i]; return p[1], p[2], p[3], p[4], p[5] end
function W:SetAllPoints(o) self:SetPoint("TOPLEFT", o or self.parent, "TOPLEFT"); self:SetPoint("BOTTOMRIGHT", o or self.parent, "BOTTOMRIGHT") end
function W:ClearAllPoints() self.points = {} end
function W:SetScript(k, f) self.scripts[k] = f end
function W:HookScript(k, f) local o = self.scripts[k]; self.scripts[k] = function(...) if o then o(...) end f(...) end end
function W:Run(k, ...) if self.scripts[k] then self.scripts[k](self, ...) end end
function W:Show() local was = self.shown; self.shown = true; if not was then self:Run("OnShow") end end
function W:Hide() self.shown = false end
function W:SetShown(v) if v then self:Show() else self:Hide() end end
function W:IsShown() return self.shown end
function W:IsVisible() local w = self; while w do if not w.shown then return false end w = w.parent end return true end
function W:IsMouseOver() return false end
function W:SetText(t) self.text = t and tostring(t) or ""; if self.kind == "EditBox" then self:Run("OnTextChanged") end end
function W:GetText() return self.text or "" end
function W:SetFocus() self.focus = true end
function W:HighlightText() self.marked = true end
function W:ClearFocus() self.focus = false end
function W:HasFocus() return self.focus end
function W:SetTextColor(r, g, b) self.color = { r, g, b } end
function W:SetJustifyH(j) self.justify = j end
function W:SetWordWrap(v) self.wrap = v end
function W:SetColorTexture(r, g, b, a) self.color = { r, g, b, a or 1 } end
function W:SetVertexOffset(i, x, y) self.vo = self.vo or {}; self.vo[i] = { x, y } end
function W:SetGradient(_, a, b) self.grad = { a, b } end
function W:SetFont(_, size) self.fontSize = size end
function W:GetHeight() return self.h end
function W:EnableMouse(v) self.mouse = v end
function W:SetTexture(t) self.texture = t end
function W:SetNormalTexture(t) self.texture = t end
function W:SetBackdropColor(r, g, b, a) self.bg = { r, g, b, a or 1 } end
function W:SetBackdropBorderColor(r, g, b, a) self.edge = { r, g, b, a or 1 } end
function W:SetAlpha(a) self.alpha = a end
function W:SetFrameStrata(s) self.strata = s end
function W:SetFrameLevel(n) self.level = n end
function W:GetFrameLevel() return self.level or 1 end
function W:SetScale(s) self.scale = s end
function W:GetScale() return self.scale or 1 end
function W:GetEffectiveScale() local s, w = 1, self; while w do s = s * (w.scale or 1); w = w.parent end return s end
function W:SetThickness(t) self.thick = t end
function W:SetStartPoint(p, rel, x, y) self.from = { p, rel, x, y } end
function W:SetEndPoint(p, rel, x, y) self.to = { p, rel, x, y } end
function W:CreateTexture(_, layer) return new("Texture", self, layer) end
function W:CreateFontString(_, layer, font) local f = new("FontString", self, layer); f.font = font; return f end
function W:CreateLine(_, layer) return new("Line", self, layer) end
function W:StartMoving() end
function W:RegisterEvent(e) self.events = self.events or {}; self.events[e] = true end
function W:RegisterUnitEvent(e) self:RegisterEvent(e) end
function W:GetLeft() return (Mock.Rect(self)) end
function W:GetTop() local _, b, _, h = Mock.Rect(self); return b + h end
function W:GetStringWidth() return self.w > 0 and self.w or #((self.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) * 6 end
function W:GetCenter() local l, b, w, h = Mock.Rect(self); return l + w / 2, b + h / 2 end

UIParent = new("Frame"); UIParent.w, UIParent.h = 1600, 900
Minimap = new("Frame", UIParent); Minimap:SetSize(140, 140); Minimap:SetPoint("TOPRIGHT")
function CreateFrame(kind, name, p, template)
    local f = new(kind, p or UIParent)
    if name then _G[name] = f end
    if template == "PortraitFrameTemplate" then
        f.template = template
        f.TitleContainer = new("Frame", f); f.TitleContainer:SetSize(400, 20); f.TitleContainer:SetPoint("TOP")
        f.TitleContainer.TitleText = f.TitleContainer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f.TitleContainer.TitleText:SetPoint("CENTER")
        f.PortraitContainer = { portrait = new("Texture", nil) }
    end
    return f
end
GameTooltip = CreateFrame("Frame"); GameTooltip.lines = {}
function GameTooltip:SetText(t) self.lines = { t } end
function GameTooltip:AddLine(t) table.insert(self.lines, t) end
function GameTooltip:SetHyperlink(l) self.link = l end
GameFontHighlight = { GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end }
function CreateColor(r, g, b, a) return { r, g, b, a } end
UISpecialFrames, SlashCmdList, ITEM_QUALITY_COLORS = {}, {}, nil
tinsert, strtrim = table.insert, function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
time, date = os.time, os.date
function GetServerTime() return Mock.now end
function GetCurrentRegionName() return "EU" end
function UnitFactionGroup() return Mock.faction or "Alliance" end
function GetLocale() return "enUS" end
function GetCursorPosition() return Mock.x or 0, Mock.y or 0 end
function IsShiftKeyDown() return Mock.shift or false end
function IsMouseButtonDown() return Mock.down or false end
function GetTime() Mock.clock = (Mock.clock or 0) + 0.2; return Mock.clock end
function GetCursorInfo() if Mock.cursor then return "item", Mock.cursor end end
function ClearCursor() Mock.cursor = nil end
function SetPortraitToTexture() end
function print(m) table.insert(Mock.prints, m) end
Enum = { GameRule = { PvPRuleset = 1, RPRuleset = 2 } }
C_GameRules = { IsGameRuleActive = function(r) return r == 1 end }
C_Timer = { After = function(_, f) table.insert(Mock.timers, f) end, NewTicker = function(s, f)
    if s ~= 1 then Mock.tick = f return {} end
    Mock.second = f; return { Cancel = function() Mock.second = nil end } end }
-- bags: Mock.bag = { { id, count, bound }, ... } in the backpack
Mock.bag, Mock.zone = {}, "Felwood"
C_Container = {
    GetContainerNumSlots = function(b) return b == 0 and not Mock.loading and 40 or 0 end,
    GetContainerItemInfo = function(b, s) local i = b == 0 and Mock.bag[s]; return i and { itemID = i[1], stackCount = i[2], isBound = i[3] or false } or nil end }
function GetRealZoneText() return Mock.zone end
function GetMoney() return Mock.money or 0 end
-- vendor prices: Mock.vendor[id]
Mock.vendor = {}
function IsPlayerSpell(id) return Mock.spells ~= nil and Mock.spells[id] or false end
C_Spell = { GetSpellCooldown = function(id) local c = Mock.cool and Mock.cool[id]; return { startTime = c and GetTime() or 0, duration = c or 0 } end }
function UnitIsAFK() return Mock.afk or false end
function UnitName() return Mock.player or "Lucy" end
function W:SetChecked(v) self.checked = v end
function W:GetChecked() return self.checked end
C_Item = { GetItemInfo = function(id) if Mock.vendor[id] then return "Item " .. id, nil, Mock.quality and Mock.quality[id] or 1, 1, 1, "", "", 1, "", 1, Mock.vendor[id] end end, GetItemIconByID = function(id) return id end, GetItemCount = function(id) local n = 0; for _, b in ipairs(Mock.bag) do if b[1] == id then n = n + b[2] end end return n end }
C_AddOns = { LoadAddOn = function(n) Mock.loaded = Mock.loaded or {}; Mock.loaded[n] = (Mock.loaded[n] or 0) + 1; if Mock.OnLoad then Mock.OnLoad(n) end return true end }
ChatFrameUtil = { InsertLink = function() end }
function hooksecurefunc(t, k, f) local o = t[k]; t[k] = function(...) o(...); f(...) end end
function Mock.Flush() local t = Mock.timers; Mock.timers = {}; for _, f in ipairs(t) do f() end end
function Mock.Fire(e, ...) for _, f in ipairs(Mock.frames) do if f.events and f.events[e] and f.scripts.OnEvent then f.scripts.OnEvent(f, e, ...) end end end

-- Screen position, for preview.py: left, bottom, width, height (origin bottom left).
local FX = { LEFT = 0, RIGHT = 1 }
local function anchor(p) 
    return p:find("LEFT") and 0 or p:find("RIGHT") and 1 or 0.5, p:find("BOTTOM") and 0 or p:find("TOP") and 1 or 0.5
end
function Mock.Rect(w)
    if w == UIParent then return 0, 0, w.w, w.h end
    local xs, ys = {}, {}
    for _, p in ipairs(w.points) do
        local l, b, rw, rh = Mock.Rect(p[2])
        local ax, ay = anchor(p[3]); local mx, my = anchor(p[1])
        table.insert(xs, { mx, l + ax * rw + p[4] }); table.insert(ys, { my, b + ay * rh + p[5] })
    end
    local function solve(c, size)
        if #c == 0 then return 0, size end
        for i = 2, #c do if c[i][1] ~= c[1][1] then
            local s = (c[i][2] - c[1][2]) / (c[i][1] - c[1][1]); return c[1][2] - c[1][1] * s, s end end
        return c[1][2] - c[1][1] * size, size
    end
    local l, ww = solve(xs, w.w); local b, hh = solve(ys, w.h)
    return l, b, ww, hh
end
