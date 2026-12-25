-- Copperline: crafts with a long cooldown, for all your characters: when each is ready, what it pays now, and a
-- reminder. All transmutes share one cooldown, so of those only the best one counts.
--
-- CopperlineDB.cooldowns = { [character] = { [kind] = { known = { [spell] = true }, ready = server time } } }
-- Learned from what you cast, from the game's own cooldown at login, and from the profession window when it is open.

local _, CL = ...
local D = CL.Data
local C = { SOLD = 20, SOON = 86400 } -- what sells less a day isn't picked as the best; when to have the materials
CL.Cooldowns = C

local HOUR = 3600

-- The spells: what one makes, from what, and the hours until the next. only: it comes from nowhere else.
C.CRAFTS = {
    [17187] = { kind = "transmute", makes = 12360, of = { { 12363, 1 }, { 12359, 1 } }, hours = 47, only = true },     -- Arcanite Bar
    [1317279] = { kind = "transmute", makes = 251290, of = { { 248819, 1 }, { 251291, 1 } }, hours = 47, only = true }, -- Legionite Bar
    [17559] = { kind = "transmute", makes = 7078, of = { { 7082, 1 } }, hours = 23 },   -- air to fire
    [17560] = { kind = "transmute", makes = 7076, of = { { 7078, 1 } }, hours = 23 },   -- fire to earth
    [17561] = { kind = "transmute", makes = 7080, of = { { 7076, 1 } }, hours = 23 },   -- earth to water
    [17562] = { kind = "transmute", makes = 7082, of = { { 7080, 1 } }, hours = 23 },   -- water to air
    [17563] = { kind = "transmute", makes = 7080, of = { { 12808, 1 } }, hours = 23 },  -- undeath to water
    [17564] = { kind = "transmute", makes = 12808, of = { { 7080, 1 } }, hours = 23 },  -- water to undeath
    [17565] = { kind = "transmute", makes = 7076, of = { { 12803, 1 } }, hours = 23 },  -- life to earth
    [17566] = { kind = "transmute", makes = 12803, of = { { 7076, 1 } }, hours = 23 },  -- earth to life
    [18560] = { kind = "mooncloth", makes = 14342, of = { { 14256, 2 } }, hours = 95, only = true }, -- Mooncloth
    [19566] = { kind = "salt", makes = 15409, of = { { 8150, 1 } }, hours = 71, only = true },       -- Salt Shaker
}

function CL.Character() return (GetUnitName and GetUnitName("player", true)) or UnitName("player") or "?" end

---------------------------------------------------------------------------
-- What is known
---------------------------------------------------------------------------

local function entry(kind)
    local all, me = CL.db.cooldowns, CL.Character()
    all[me] = all[me] or {}
    all[me][kind] = all[me][kind] or { known = {}, ready = 0 }
    return all[me][kind]
end

function C:Learn(spell) entry(self.CRAFTS[spell].kind).known[spell] = true end

-- A craft was made, or the game says how long it still takes (left, in seconds).
function C:Used(spell, left)
    local craft = self.CRAFTS[spell]
    self:Learn(spell)
    entry(craft.kind).ready = D.Now() + math.floor(left or craft.hours * HOUR)
end

-- Seconds left on a spell as the game tells it, or nil. It answers 0 for some spells it doesn't follow, so only a real
-- cooldown says something.
local function gameSays(spell)
    local get = C_Spell and C_Spell.GetSpellCooldown
    local ok, left = pcall(function()
        local info = get(spell)
        if not info or (issecretvalue and issecretvalue(info.duration)) then return nil end
        local start = info.startTime
        if start > GetTime() + 60 then start = start - 2 ^ 32 / 1000 end -- begun before the computer last started
        return info.duration > 60 and start + info.duration - GetTime() or nil
    end)
    if ok and left and left > 60 and left < 8 * 86400 then return left end
    if C_TradeSkillUI and C_TradeSkillUI.GetRecipeCooldown then
        ok, left = pcall(C_TradeSkillUI.GetRecipeCooldown, spell)
        if ok and type(left) == "number" and left > 60 and left < 8 * 86400 then return left end
    end
end

-- Asks the game which of the crafts this character knows and what is still cooling down.
function C:Ask()
    for spell in pairs(self.CRAFTS) do
        local known = IsPlayerSpell and IsPlayerSpell(spell) or false
        if not known and C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo then
            local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, spell)
            known = ok and type(info) == "table" and info.learned == true
        end
        if known then
            self:Learn(spell)
            local left = gameSays(spell)
            if left then self:Used(spell, left) end
        end
    end
end

---------------------------------------------------------------------------
-- What it pays
---------------------------------------------------------------------------

-- What one craft brings in after the cut and after its materials, and what the materials cost; nil without prices.
function C:Profit(spell)
    local craft, cost = self.CRAFTS[spell], 0
    local out = D.Latest(craft.makes)
    if not out then return nil end
    for _, m in ipairs(craft.of) do
        local now = D.Latest(m[1])
        if not now then return nil end
        cost = cost + now.price * m[2]
    end
    return out.price * (1 - CL.Tracker.CUT) - cost, cost
end

-- Of the crafts that share a cooldown, the one that pays most an hour and sells; the first known one without prices.
function C:Best(known)
    local best, most
    for spell in pairs(known) do
        local craft, profit = self.CRAFTS[spell], nil
        if craft then profit = self:Profit(spell) end
        local value = profit and profit / craft.hours or -1e12
        if profit and (D.SoldPerDay(craft.makes) or 0) < self.SOLD then value = value - 1e9 end
        if craft and (not most or value > most or (value == most and spell < best)) then best, most = spell, value end
    end
    return best
end

-- Every cooldown of every character: { char, mine, kind, spell, craft, left, profit }, what is ready first.
function C:List()
    local out, me, now = {}, CL.Character(), D.Now()
    for char, kinds in pairs(CL.db.cooldowns) do
        for kind, e in pairs(kinds) do
            local spell = self:Best(e.known)
            if spell then
                out[#out + 1] = { char = char, mine = char == me, kind = kind, spell = spell, craft = self.CRAFTS[spell],
                    left = math.max(0, e.ready - now), unseen = e.ready == 0, profit = self:Profit(spell) }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.left ~= b.left then return a.left < b.left end
        if a.mine ~= b.mine then return a.mine end
        if a.char ~= b.char then return a.char < b.char end
        return a.kind < b.kind
    end)
    return out
end

function C:Forget(char, kind)
    if CL.db.cooldowns[char] then CL.db.cooldowns[char][kind] = nil end
end

local function have(id)
    local get = (C_Item and C_Item.GetItemCount) or GetItemCount
    return get and get(id, true) or 0
end

-- The materials this character still needs for one craft: { { id, n }, ... }
function C:Missing(spell)
    local out = {}
    for _, m in ipairs(self.CRAFTS[spell].of) do
        local n = m[2] - have(m[1])
        if n > 0 then out[#out + 1] = { id = m[1], n = n } end
    end
    return out
end

-- "14 h 20 min", "35 min", "3 days"
function C:Text(left)
    if left <= 0 then return "ready" end
    local m = math.ceil(left / 60)
    if m < 60 then return m .. " min" end
    if m >= 72 * 60 then return ("%.0f days"):format(m / 1440) end
    return m % 60 == 0 and (m / 60) .. " h" or ("%d h %02d min"):format(math.floor(m / 60), m % 60)
end

---------------------------------------------------------------------------
-- Reminders
---------------------------------------------------------------------------

-- "You still need 1 Arcane Crystal (7g 14s)."
function C:Need(spell)
    local parts = {}
    for _, m in ipairs(self:Missing(spell)) do
        local now = D.Latest(m.id)
        parts[#parts + 1] = m.n .. " " .. D.Name(m.id) .. (now and " (" .. CL.Money(now.price * m.n) .. ")" or "")
    end
    return #parts > 0 and "You still need " .. table.concat(parts, " and ") .. "." or nil
end

-- At login: one line with all that is ready, and what to have for the next one.
function C:Greet()
    self.told = {}
    local ready, soon = {}, nil
    for _, c in ipairs(self:List()) do
        if c.left <= 0 then
            ready[#ready + 1] = D.Name(c.craft.makes) .. (c.mine and "" or " on " .. c.char)
            self.told[c.char .. c.kind] = true
        end
        if c.mine and c.left <= self.SOON and not soon then soon = c end
    end
    if not CL.Get("remind") then return end
    if #ready > 0 then CL.Print("Ready to make: " .. table.concat(ready, ", ") .. ".") end
    local need = soon and self:Need(soon.spell)
    if need then CL.Print((soon.left > 0 and D.Name(soon.craft.makes) .. " is ready in " .. self:Text(soon.left) .. ". " or "") .. need) end
end

-- While you play: says it once when something becomes ready.
function C:Look()
    if not self.told then return end
    local any = false
    for _, c in ipairs(self:List()) do
        local key = c.char .. c.kind
        if c.left > 0 then
            self.told[key] = nil
        else
            any = any or c.mine
            if not self.told[key] then
                self.told[key] = true
                if CL.Get("remind") then
                    CL.Print(D.Name(c.craft.makes) .. " is ready to make" .. (c.mine and "" or " on " .. c.char) .. ". " .. (c.mine and self:Need(c.spell) or ""))
                    if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.UI_BNET_TOAST or 18019) end
                end
            end
        end
    end
    if CL.button and CL.button.dot then CL.button.dot:SetShown(any and CL.Get("remind")) end
end

function C:Start()
    local e = CreateFrame("Frame")
    for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE" }) do pcall(e.RegisterEvent, e, event) end
    if e.RegisterUnitEvent then
        pcall(e.RegisterUnitEvent, e, "UNIT_SPELLCAST_SUCCEEDED", "player")
    else
        pcall(e.RegisterEvent, e, "UNIT_SPELLCAST_SUCCEEDED")
    end
    local function show()
        C:Look()
        CL.Window:Refresh()
    end
    e:SetScript("OnEvent", function(_, event, unit, _, spell)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            if unit ~= "player" or (issecretvalue and issecretvalue(spell)) or not C.CRAFTS[spell] then return end
            C:Used(spell)
            show()
            -- the game knows the exact time a moment later
            C_Timer.After(2, function()
                local left = gameSays(spell)
                if left then C:Used(spell, left); show() end
            end)
        elseif not C.asking then
            C.asking = true -- the window sends many of these while it fills
            C_Timer.After(1, function()
                C.asking = nil
                C:Ask()
                show()
            end)
        end
    end)
    self:Ask()
    self:Greet()
    self:Look()
end
