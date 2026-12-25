-- Copperline: export and import. Everything worth keeping as one line of letters and digits, to paste on another
-- computer or keep as a backup. Importing only adds: what is here already always wins.
--
-- The code: "CPL1", sections joined by Z, and a checksum. Numbers are base 36 in small letters and names are hex, so
-- the capitals are free to separate things: Z sections, Y records, X fields, W lists, V parts, U pairs. Without any
-- other characters it survives mail, chat apps and line breaks.
-- Sections: watched ids; prices per house; the Tracker's own list; what it leaves out; zone names; runs; cooldowns.

local _, CL = ...
local D, text = CL.Data, CL.Text
local X = { PREFIX = "CPL1" }
CL.Share = X

---------------------------------------------------------------------------
-- Writing
---------------------------------------------------------------------------

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b36(n)
    n = math.floor((n or 0) + 0.5)
    local s = ""
    repeat
        local d = n % 36
        s = DIGITS:sub(d + 1, d + 1) .. s
        n = (n - d) / 36
    until n <= 0
    return s
end

local function hex(s) return (s:gsub(".", function(c) return ("%02x"):format(c:byte()) end)) end

local function checksum(s)
    local h = 7
    for i = 1, #s do h = (h * 31 + s:byte(i)) % 2147483647 end
    return b36(h)
end

local function ids(list, get)
    local out = {}
    for k, v in pairs(list) do out[#out + 1] = b36(get(k, v)) end
    return table.concat(out, "Y")
end

-- { [day] = price } -> id, first day, then a price for every day (empty when unknown)
local function writeDays(id, days)
    local first, last
    for day in pairs(days) do first, last = math.min(first or day, day), math.max(last or day, day) end
    if not first then return nil end
    local out = { b36(id), b36(first) }
    for day = first, last do out[#out + 1] = days[day] and b36(days[day]) or "" end
    return table.concat(out, "W")
end

local COOLDOWNS = { "transmute", "mooncloth", "salt" }

function X:Write()
    D.RecordAll()
    local db, t = CL.db, CL.db.tracker
    local houses = {}
    for key, items in pairs(db.prices) do
        local out = { hex(key) }
        for id, days in pairs(items) do out[#out + 1] = writeDays(id, days) end
        if #out > 1 then houses[#houses + 1] = table.concat(out, "X") end
    end

    local zones, index = {}, {}
    local function zone(name)
        if not index[name] then
            zones[#zones + 1] = hex(name)
            index[name] = #zones
        end
        return b36(index[name])
    end
    local kinds = {}
    for i, kind in ipairs(CL.Almanac.KINDS) do kinds[kind] = b36(i) end
    local runs = {}
    for _, run in ipairs(t.runs) do
        local items, got, legs, n = {}, {}, {}, 0
        for _, w in ipairs(run.items or {}) do
            items[#items + 1] = b36(w.id) .. "V" .. b36(w.n) .. "V" .. b36(w.worth) .. (w.from == "vendor" and "V1" or w.from == "disenchant" and "V2" or "")
        end
        for id, count in pairs(run.got or {}) do got[#got + 1] = b36(id) .. "V" .. b36(count) end
        for _ in pairs(run.legs or {}) do n = n + 1 end
        for name, leg in pairs(run.legs or {}) do
            local found = {}
            for id, count in pairs(leg.got) do found[#found + 1] = b36(id) .. "U" .. b36(count) end
            -- a run in one zone found everything there: nothing to repeat
            legs[#legs + 1] = zone(name) .. "V" .. b36(leg.secs) .. "V" .. b36(leg.coins)
                .. "V" .. (n == 1 and "" or #found == 0 and "0" or table.concat(found, "U"))
        end
        runs[#runs + 1] = table.concat({ b36(run.at), run.from and b36(run.from) or "", b36(run.secs), b36(run.made), run.coins and b36(run.coins) or "",
            zone(run.zone), kinds[run.kind] or "", table.concat(items, "W"), table.concat(legs, "W"), table.concat(got, "W") }, "X")
    end

    local cool = {}
    for char, list in pairs(db.cooldowns) do
        for i, kind in ipairs(COOLDOWNS) do
            local e = list[kind]
            if e then cool[#cool + 1] = table.concat({ hex(char), b36(i), b36(e.ready), (ids(e.known, function(spell) return spell end):gsub("Y", "W")) }, "X") end
        end
    end

    local body = table.concat({
        ids(db.watch, function(_, w) return w.id end), table.concat(houses, "Y"),
        ids(t.items, function(_, w) return w.id end), ids(t.ignore, function(id) return id end),
        table.concat(zones, "Y"), table.concat(runs, "Y"), table.concat(cool, "Y"),
    }, "Z")
    return self.PREFIX .. body .. "Z" .. checksum(body)
end

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

local function split(s, sep)
    local out, from = {}, 1
    if s == "" then return out end
    while true do
        local at = s:find(sep, from, true)
        out[#out + 1] = s:sub(from, at and at - 1 or #s)
        if not at then return out end
        from = at + 1
    end
end

-- nil unless it is a number of ours
local function num(s) return s and s:match("^[0-9a-z]+$") and #s <= 11 and tonumber(s, 36) or nil end
local function unhex(s)
    if not s or s == "" or #s % 2 == 1 or s:find("[^0-9a-f]") then return nil end
    return (s:gsub("..", function(b) return string.char(tonumber(b, 16)) end))
end

local function readIds(s)
    local out = {}
    for _, v in ipairs(split(s, "Y")) do
        local id = num(v)
        if id and id > 0 then out[#out + 1] = id end
    end
    return out
end

local function readRun(s, zones)
    local f = split(s, "X")
    local run = { at = num(f[1]), from = num(f[2]), secs = num(f[3]), made = num(f[4]), coins = num(f[5]), zone = zones[num(f[6]) or 0],
        kind = CL.Almanac.KINDS[num(f[7]) or 0] }
    if not (run.at and run.secs and run.made and run.zone) then return nil end
    local all = {}
    for _, v in ipairs(split(f[8] or "", "W")) do
        local p = split(v, "V")
        local id, n, worth = num(p[1]), num(p[2]), num(p[3])
        if not (id and n and n > 0 and worth) then return nil end
        run.items = run.items or {}
        run.items[#run.items + 1] = { id = id, n = n, worth = worth, from = p[4] == "2" and "disenchant" or p[4] and "vendor" or "ah" }
        all[id] = n
    end
    for _, v in ipairs(split(f[9] or "", "W")) do
        local p, got = split(v, "V"), {}
        local zone, secs = zones[num(p[1]) or 0], num(p[2])
        if not (zone and secs) then return nil end
        if not p[4] or p[4] == "" then
            got = all
        elseif p[4] ~= "0" then
            local pairs_ = split(p[4], "U")
            for i = 1, #pairs_ - 1, 2 do got[num(pairs_[i]) or 0] = num(pairs_[i + 1]) end
            got[0] = nil
        end
        run.legs = run.legs or {}
        run.legs[zone] = { secs = secs, coins = num(p[3]) or 0, got = got }
    end
    for _, v in ipairs(split(f[10] or "", "W")) do
        local p = split(v, "V")
        local id, n = num(p[1]), num(p[2])
        if not (id and n) then return nil end
        run.got = run.got or {}
        run.got[id] = n
    end
    if not run.items and not run.got then run.items = {} end -- only coins, or nothing
    return run
end

-- What a code holds, or nil and why not: "other" (not a code of ours), "newer" or "part" (something is missing).
function X:Read(code)
    code = (code or ""):gsub("%s+", "")
    local version = code:match("^CPL(%d)")
    if not version then return nil, "other" end
    if version ~= self.PREFIX:sub(-1) then return nil, "newer" end
    local body, sum = code:match("^CPL1(.*)Z([0-9a-z]+)$")
    if not body or checksum(body) ~= sum then return nil, "part" end
    local s = split(body, "Z")
    for i = 1, 7 do s[i] = s[i] or "" end
    local data = { watch = readIds(s[1]), prices = {}, items = readIds(s[3]), ignore = readIds(s[4]), runs = {}, cooldowns = {} }
    for _, h in ipairs(split(s[2], "Y")) do
        local f = split(h, "X")
        local key = unhex(f[1])
        for i = 2, key and #f or 0 do
            local p = split(f[i], "W")
            local id, first = num(p[1]), num(p[2])
            for k = 3, id and first and #p or 0 do
                local price = num(p[k])
                if price and price > 0 then
                    data.prices[key] = data.prices[key] or {}
                    data.prices[key][id] = data.prices[key][id] or {}
                    data.prices[key][id][first + k - 3] = price
                end
            end
        end
    end
    local zones = {}
    for i, z in ipairs(split(s[5], "Y")) do zones[i] = unhex(z) or "?" end
    for _, r in ipairs(split(s[6], "Y")) do data.runs[#data.runs + 1] = readRun(r, zones) end
    for _, r in ipairs(split(s[7], "Y")) do
        local f, known = split(r, "X"), {}
        local char, kind, ready = unhex(f[1]), COOLDOWNS[num(f[2]) or 0], num(f[3])
        for _, v in ipairs(split(f[4] or "", "W")) do
            local craft = CL.Cooldowns.CRAFTS[num(v) or 0]
            if craft and craft.kind == kind then known[num(v)] = true end
        end
        if char and kind and ready and next(known) then data.cooldowns[#data.cooldowns + 1] = { char = char, kind = kind, ready = ready, known = known } end
    end
    return data
end

---------------------------------------------------------------------------
-- Adding
---------------------------------------------------------------------------

-- Adds what is missing here. dry: only counts. Returns { watch, days, runs }: how many are new.
function X:Merge(data, dry)
    local db, t, new = CL.db, CL.db.tracker, { watch = 0, days = 0, runs = 0 }
    for _, id in ipairs(data.watch) do
        if not D.Watching(id) then
            new.watch = new.watch + 1
            if not dry then table.insert(db.watch, { id = id, name = D.Name(id) }) end
        end
    end
    for key, items in pairs(data.prices) do
        for id, days in pairs(items) do
            local own = db.prices[key] and db.prices[key][id]
            for day, price in pairs(days) do
                if not (own and own[day]) then
                    new.days = new.days + 1
                    if not dry then
                        db.prices[key] = db.prices[key] or {}
                        db.prices[key][id] = db.prices[key][id] or {}
                        own = db.prices[key][id]
                        own[day] = price
                    end
                end
            end
        end
    end
    if not dry then
        for _, id in ipairs(data.items) do CL.Tracker:Add(id) end
        for _, id in ipairs(data.ignore) do if not CL.Tracker:Tracking(id) then t.ignore[id] = true end end
        for _, c in ipairs(data.cooldowns or {}) do
            local all = db.cooldowns
            all[c.char] = all[c.char] or {}
            local own = all[c.char][c.kind] or { known = {}, ready = 0 }
            all[c.char][c.kind] = own
            own.ready = math.max(own.ready, c.ready)
            for spell in pairs(c.known) do own.known[spell] = true end
        end
    end
    -- the same run: stopped at the same second and as long
    local have = {}
    for _, run in ipairs(t.runs) do have[run.at .. ":" .. math.floor(run.secs + 0.5)] = true end
    for _, run in ipairs(data.runs) do
        local key = run.at .. ":" .. run.secs
        if not have[key] then
            have[key] = true
            new.runs = new.runs + 1
            if not dry then table.insert(t.runs, run) end
        end
    end
    if not dry and new.runs > 0 then
        table.sort(t.runs, function(a, b) return a.at > b.at end)
        for i = #t.runs, CL.Tracker.MAX_RUNS + 1, -1 do t.runs[i] = nil end
    end
    return new
end

---------------------------------------------------------------------------
-- The page, over the settings
---------------------------------------------------------------------------

local WHY = {
    other = "That isn't a Copperline code. It starts with CPL1.",
    newer = "This code is from a newer Copperline. Update it on this computer first.",
    part = "Part of the code is missing. Copy all of it and paste it here once more.",
}

local function count(n, one, many) return CL.Number(n) .. " " .. (n == 1 and one or many) end
local function sum(new)
    return ("%s, %s and %s"):format(count(new.watch, "watched item", "watched items"), count(new.days, "price", "prices"), count(new.runs, "run", "runs"))
end

local function key(letter) return (IsMacClient and IsMacClient() and "Cmd-" or "Ctrl-") .. letter end

function X:Create(parent)
    local f = CL.Panel(parent, 1, 1)
    f:Hide()
    f:SetPoint("TOPLEFT")
    f:SetPoint("BOTTOMRIGHT")
    f:SetFrameLevel(parent:GetFrameLevel() + 30)
    f:EnableMouse(true)
    f:SetScript("OnHide", function() f:Hide() end) -- also when the window closes: it starts afresh
    self.frame = f
    f.title = text(f, "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 14, -14)
    f.note = text(f)
    f.note:SetPoint("TOPLEFT", 14, -40)
    f.note:SetWidth(700)
    if f.note.SetWordWrap then f.note:SetWordWrap(true) end

    local holder = CL.Panel(f, 1)
    holder:SetPoint("TOPLEFT", 14, -80)
    holder:SetPoint("BOTTOMRIGHT", -14, 72)
    local scroll = CreateFrame("ScrollFrame", nil, holder)
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -8, 8)
    local e = CreateFrame("EditBox", nil, scroll)
    e:SetMultiLine(true)
    e:SetFontObject(ChatFontNormal)
    e:SetWidth(690)
    e:SetAutoFocus(false)
    scroll:SetScrollChild(e)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function() e:SetFocus() end)
    e:SetScript("OnEscapePressed", function() f:Hide() end)
    self.edit = e

    -- Drawing a long pasted text takes the game very long, so the box takes little and the rest is caught letter by letter.
    -- Should this client only pass on what fits, the code is incomplete, and the next try goes without the limit.
    local letters = {}
    local function pasted()
        e:SetScript("OnUpdate", nil)
        local all, inBox = table.concat(letters), e:GetText()
        letters = {}
        X:Pasted(#all > #inBox and all or inBox)
    end
    e:SetScript("OnChar", function(_, c)
        if X.mode ~= "import" then return end
        letters[#letters + 1] = c
        e:SetScript("OnUpdate", pasted)
    end)
    e:SetScript("OnTextChanged", function(_, user)
        if user and X.mode == "export" then -- keep it whole and selected
            e:SetText(X.code)
            e:HighlightText()
        end
    end)

    f.result = text(f)
    f.result:SetPoint("BOTTOMLEFT", 14, 44)
    f.result:SetWidth(700)
    f.go = CL.Button(f, 120, "Add it", function() X:Import() end, true)
    f.go:SetPoint("BOTTOMLEFT", 14, 14)
    f.back = CL.Button(f, 70, "Back", function() f:Hide() end)
    f.back:SetPoint("BOTTOMRIGHT", -14, 14)
end

-- mode: "export" or "import"
function X:Show(mode)
    CL.Window:Show("settings")
    if not self.frame then self:Create(CL.Settings.page) end
    local f, e = self.frame, self.edit
    self.mode, self.data = mode, nil
    f.go:Hide()
    f.result:SetText("")
    f:Show()
    if mode == "export" then
        self.code = self:Write()
        f.title:SetText("Export")
        f.note:SetText(("Press %s, then paste it under Import on your other computer. Or keep it in a note as a backup."):format(key("C")))
        f.result:SetText(("%s, and the Tracker's lists. Settings aren't in it."):format(
            sum({ watch = #CL.db.watch, days = select(3, D.Kept()), runs = #CL.db.tracker.runs })))
        f.result:SetTextColor(CL.DIM[1], CL.DIM[2], CL.DIM[3])
        e:SetMaxBytes(0)
        e:SetText(self.code)
        e:SetFocus()
        e:HighlightText()
    else
        f.title:SetText("Import")
        f.note:SetText(("Paste a code from Export here with %s. It only adds what is missing: nothing you have on this computer is changed."):format(key("V")))
        e:SetMaxBytes(self.whole and 0 or 2500)
        e:SetText("")
        e:SetFocus()
    end
end

function X:Pasted(code)
    local f, data, why = self.frame, self:Read(code)
    self.data = data
    local color, new = CL.Chart.ORANGE, data and self:Merge(data, true)
    if not data then
        if why == "part" then
            self.whole = true
            self.edit:SetMaxBytes(0)
        end
        self.edit:SetText("")
        f.result:SetText(WHY[why])
    elseif new.watch + new.days + new.runs == 0 then
        f.result:SetText("Nothing new in it: everything is here already.")
        color = CL.DIM
    else
        f.result:SetText("New for this computer: " .. sum(new) .. ".")
        color = CL.GREEN
    end
    f.result:SetTextColor(color[1], color[2], color[3])
    f.go:SetShown(data ~= nil and new.watch + new.days + new.runs > 0)
end

function X:Import()
    if not self.data then return end
    local new = self:Merge(self.data)
    self.data = nil
    self.frame:Hide()
    CL.Print("Added " .. sum(new) .. ".")
    CL.Settings:Apply()
end
