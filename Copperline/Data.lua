-- Copperline: prices. Reads Goldwright's tables (never changes them) and keeps its own daily
-- history of the watched items, because each Goldwright data pack only covers 30 days.
--
-- CopperlineDB.watch  = { { id = 13463, name = "Dreamfoil" }, ... }      in list order
-- CopperlineDB.prices = { ["EU_PvP:A"] = { [itemID] = { [day] = copper } } }   day = server time / 86400

local _, CL = ...
local D = {}
CL.Data = D

local DAY = 86400
D.DAY = DAY
D.SCHEMA = 1 -- the Goldwright pack format this version reads

local loadAddOn = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn

function D.Now() return (GetServerTime and GetServerTime()) or time() end
function D.DayOf(t) return math.floor(t / DAY) end

---------------------------------------------------------------------------
-- Which auction house
---------------------------------------------------------------------------

local RULESETS = { [""] = "Normal", P = "PvP", R = "Roleplay", RP = "RoleplayPvP" }

local function ruleset(region)
    local forced = GoldwrightDB and GoldwrightDB.rulesetOverride
    if type(forced) == "string" then return (forced:gsub("%s+", "")) end
    local rules = Enum and Enum.GameRule
    if not (rules and rules.PvPRuleset and C_GameRules and C_GameRules.IsGameRuleActive) then
        -- hidden by the game: what you answered when Goldwright asked
        local answers, name = GoldwrightDB and GoldwrightDB.charRulesets, UnitName("player")
        local chosen = answers and name and answers[region .. "/" .. name]
        return type(chosen) == "string" and chosen:gsub("%s+", "") or "Normal"
    end
    local function active(rule)
        if rule == nil then return false end
        local ok, on = pcall(C_GameRules.IsGameRuleActive, rule)
        return ok and on == true
    end
    return RULESETS[(active(rules.RPRuleset) and "R" or "") .. (active(rules.PvPRuleset) and "P" or "")]
end

-- pack key ("EU_PvP"), side ("A" or "H") and both together, as Goldwright names its houses.
function D.House()
    if not D.house then
        local region = (GetCurrentRegionName and GetCurrentRegionName()) or "EU"
        local pack = region .. "_" .. ruleset(region)
        local side = UnitFactionGroup("player") == "Horde" and "H" or "A"
        D.house = { pack = pack, side = side, key = pack .. ":" .. side }
    end
    return D.house
end

-- The Goldwright pack for this house, loaded if Goldwright hasn't done it yet. nil, reason without one.
function D.Pack()
    local key = D.House().pack
    if not (GoldwrightData and GoldwrightData[key]) and not D.tried then
        D.tried = true
        if loadAddOn then pcall(loadAddOn, "GoldwrightData_" .. key) end
    end
    local pack = GoldwrightData and GoldwrightData[key]
    if not pack then return nil, "missing" end
    if pack.schema ~= D.SCHEMA then return nil, "schema" end
    return pack
end

---------------------------------------------------------------------------
-- Unpacking
---------------------------------------------------------------------------

-- "a,,1b" (base 36) -> { 10, nil, 47 }, 3
local function unpack36(s)
    local out, n, from = {}, 0, 1
    while true do
        local comma = s:find(",", from, true)
        local field = s:sub(from, comma and comma - 1 or #s)
        n = n + 1
        if field ~= "" then out[n] = tonumber(field, 36) end
        if not comma then return out, n end
        from = comma + 1
    end
end
D.Unpack = unpack36

local function side(t, id)
    local entry = t and t[id]
    return entry and entry[D.House().side]
end

-- The newest price known: { at, price, min, units }, from the pack, your last full scan or a single search.
function D.Latest(id)
    local best
    local function offer(at, price, min, units)
        if at and price and price > 0 and (not best or at > best.at) then
            best = { at = at, price = price, min = min, units = units }
        end
    end
    local pack = D.Pack()
    local s = pack and side(pack.items, id)
    if s then
        local v = unpack36(s)
        offer(pack.snapshotAt, v[1], v[2], v[3])
    end
    local scans, key = GoldwrightScans, D.House().key
    local house = scans and scans.houses and scans.houses[key]
    s = house and house.items and house.items[id]
    if s then
        local v = unpack36(s)
        offer(house.at, v[1], v[2], v[3])
    end
    s = scans and scans.searches and scans.searches[key] and scans.searches[key][id]
    if s then
        local v = unpack36(s)
        offer(v[1], v[2], v[3], v[4])
    end
    return best
end

-- When the newest full set of prices is from: your last scan or the pack.
function D.PricesAt()
    local pack, scans = D.Pack(), GoldwrightScans
    local house = scans and scans.houses and scans.houses[D.House().key]
    local a, b = pack and pack.snapshotAt, house and house.at
    return a and b and math.max(a, b) or a or b
end

-- Units sold per day, or nil: confirmed sales when there are any, else the estimate (listings that went early).
function D.SoldPerDay(id)
    local pack = D.Pack()
    local s = pack and side(pack.items, id)
    if not s then return nil end
    local v = unpack36(s)
    local sold = (v[9] or 0) > 0 and v[9] or v[8]
    return sold and sold / 10
end

-- Whether some of those sales are certain. The rest are guesses that also count auctions cancelled early: all of them for gear.
function D.Proven(id)
    local pack = D.Pack()
    local s = pack and side(pack.items, id)
    return s ~= nil and (unpack36(s)[9] or 0) > 0
end

-- The normal price: the average of the last 7 days (30 when there is no 7), or nil.
function D.Normal(id)
    local pack = D.Pack()
    local s = pack and side(pack.items, id)
    if not s then return nil end
    local v = unpack36(s)
    return v[6] or v[7]
end

-- The cheapest listing in another house ("A", "H" or "N") when the pack was made, or nil.
function D.PriceIn(id, house)
    local pack = D.Pack()
    local entry = pack and pack.items[id]
    local v = entry and entry[house] and unpack36(entry[house])
    return v and (v[2] or v[1])
end

---------------------------------------------------------------------------
-- Hour of the day (averages of the last 14 days)
---------------------------------------------------------------------------

D.QUIET_HOURS = 4

-- Hours this computer's clock is ahead of UTC.
function D.UtcOffset()
    local now = D.Now()
    local l, u = date("*t", now), date("!*t", now)
    local days = l.yday - u.yday
    if days > 1 then days = -1 elseif days < -1 then days = 1 end -- around New Year
    return math.floor(days * 24 + l.hour - u.hour + (l.min - u.min) / 60 + 0.5)
end

-- { price = { [0..23] }, units = { [0..23] } } by local hour, plus quiet = the first of the 4 hours in a row
-- with the fewest units listed (nil when supply is about the same all day). nil without hourly data.
function D.Hours(id)
    local pack = D.Pack()
    local s = pack and side(pack.hours, id)
    if not s then return nil end
    local slash = s:find("/", 1, true)
    local price, units = unpack36(slash and s:sub(1, slash - 1) or s), unpack36(slash and s:sub(slash + 1) or "")
    local offset, h = D.UtcOffset(), { price = {}, units = {} }
    local sum, n = 0, 0
    for utc = 0, 23 do
        local hour = (utc + offset) % 24
        h.price[hour], h.units[hour] = price[utc + 1], units[utc + 1]
        if units[utc + 1] then sum, n = sum + units[utc + 1], n + 1 end
    end
    if n == 0 then return h end
    local least
    for start = 0, 23 do
        local total, known = 0, 0
        for k = 0, D.QUIET_HOURS - 1 do
            local u = h.units[(start + k) % 24]
            if u then total, known = total + u, known + 1 end
        end
        if known >= D.QUIET_HOURS - 1 and (not least or total / known < least) then
            least, h.quiet = total / known, start
        end
    end
    if least and least > 0.9 * sum / n then h.quiet = nil end
    return h
end

function D.IsQuiet(h, hour)
    return h.quiet ~= nil and (hour - h.quiet) % 24 < D.QUIET_HOURS
end

-- Whether Goldwright knows anything about the item in this house.
function D.Known(id)
    local pack = D.Pack()
    return D.Latest(id) ~= nil or (pack ~= nil and side(pack.hist, id) ~= nil)
end

---------------------------------------------------------------------------
-- Our own history
---------------------------------------------------------------------------

local function store(id, create)
    local all, key = CL.db.prices, D.House().key
    if not all[key] then
        if not create then return nil end
        all[key] = {}
    end
    if not all[key][id] and create then all[key][id] = {} end
    return all[key][id]
end

-- Adds the pack's daily prices, and today's price from a scan, to a table of days.
-- The pack's daily average replaces a scan's single moment when it covers the day, unless the scan is newer than the pack.
local function addDays(days, id)
    local pack = D.Pack()
    local s = pack and side(pack.hist, id)
    local covered = {}
    if s then
        local list, n = unpack36(s)
        local first = D.DayOf(pack.histFrom)
        for i = 1, n do
            if list[i] then
                days[first + i - 1] = list[i]
                covered[first + i - 1] = true
            end
        end
    end
    local now = D.Latest(id)
    if now and (not covered[D.DayOf(now.at)] or now.at > pack.snapshotAt) then days[D.DayOf(now.at)] = now.price end
    return days
end

function D.Record(id) addDays(store(id, true), id) end

function D.RecordAll()
    for _, w in ipairs(CL.db.watch) do D.Record(w.id) end
end

-- The first day of the watched items' own history, how many items have one without being watched, and how many prices
-- are kept in all.
-- It is kept when an item leaves the watchlist, so it is still there if you add it again.
function D.Kept()
    local first, stale, all = nil, {}, 0
    for _, items in pairs(CL.db.prices) do
        for id, days in pairs(items) do
            local watched = D.Watching(id)
            if not watched then stale[id] = true end
            for day in pairs(days) do
                all = all + 1
                if watched then first = math.min(first or day, day) end
            end
        end
    end
    local n = 0
    for _ in pairs(stale) do n = n + 1 end
    return first, n, all
end

function D.ClearUnwatched()
    for _, items in pairs(CL.db.prices) do
        for id in pairs(items) do if not D.Watching(id) then items[id] = nil end end
    end
end

-- The last `range` days (nil = everything) as { { day, price }, ... }, oldest first.
-- An item that isn't watched has what the pack holds, and what was kept from when it was.
function D.Series(id, range)
    local days = store(id)
    if not days or not D.Watching(id) then
        local all = {}
        for day, price in pairs(days or {}) do all[day] = price end
        days = addDays(all, id)
    end
    local out = {}
    local from = range and D.DayOf(D.Now()) - range or 0
    for day, price in pairs(days) do
        if day >= from then out[#out + 1] = { day, price } end
    end
    table.sort(out, function(a, b) return a[1] < b[1] end)
    return out
end

-- { first, last, low, high, avg, change } of a series, or nil when it is empty. change: 0.1 = 10% up.
function D.Stats(series)
    local n = #series
    if n == 0 then return nil end
    local low, high, sum = math.huge, 0, 0
    for _, p in ipairs(series) do
        low, high, sum = math.min(low, p[2]), math.max(high, p[2]), sum + p[2]
    end
    local first, last = series[1][2], series[n][2]
    return { first = first, last = last, low = low, high = high, avg = sum / n,
        change = n > 1 and (last / first - 1) or nil }
end

---------------------------------------------------------------------------
-- High or low: today's price against the average of the 7 days before it
---------------------------------------------------------------------------

D.MIN_DAYS = 5                  -- of the 7 days, how many must be known
D.MAX_AGE = 2 * DAY             -- older prices say nothing about now
D.MIN_PRICE = 100               -- the Scanner: in copper; how much must sell is a setting

-- { price, avg, dev, level, units, sold, stock } or nil without enough recent days.
-- dev: -0.2 = 20% below; level: "high", "low" or "normal"; stock: units listed / sold per day.
function D.Signal(id)
    local now = D.Latest(id)
    if not now or D.Now() - now.at > D.MAX_AGE then return nil end
    local today, sum, n = D.DayOf(now.at), 0, 0
    local own, pack = store(id), D.Pack()
    local s = pack and side(pack.hist, id)
    local list, first = s and unpack36(s), s and D.DayOf(pack.histFrom)
    for day = today - 7, today - 1 do
        local price = list and list[day - first + 1] or own and own[day]
        if price then sum, n = sum + price, n + 1 end
    end
    if n < D.MIN_DAYS then return nil end
    local avg, sold = sum / n, D.SoldPerDay(id)
    local dev = now.price / avg - 1
    return { id = id, price = now.price, avg = avg, dev = dev, units = now.units, sold = sold,
        level = dev > CL.Get("high") / 100 + 1e-9 and "high" or dev <= -CL.Get("low") / 100 and "low" or "normal",
        stock = now.units and sold and sold > 0 and now.units / sold or nil }
end

local function most(a, b) return a.gold > b.gold end

-- Puts an item in the lists of a scan if it belongs there.
local function sortIn(out, id)
    local signal = D.Signal(id)
    if not signal or signal.avg < D.MIN_PRICE then return end
    -- roughly the gold a day in the gap to normal; capped, so a few absurd listings don't lead
    signal.gold = math.min(signal.price, signal.avg) * math.min(math.abs(signal.dev), 1) * signal.sold
    out.checked, out.seen[id] = out.checked + 1, true
    if out[signal.level] then table.insert(out[signal.level], signal) end
end

local function confirmed(pack, id)
    local s = type(id) == "number" and side(pack.items, id)
    return s and (unpack36(s)[9] or 0) / 10 or 0
end

-- Every fast-selling item that is high or low: { high = {...}, low = {...}, checked }, most gold first.
-- Kept until there is a new pack or scan, or the settings change.
function D.Scan()
    local pack = D.Pack()
    local out = { high = {}, low = {}, checked = 0, seen = {} } -- seen: the ids that were checked
    if not pack then return out end
    local stamp = pack.version .. ":" .. (GoldwrightScans and GoldwrightScans.lastDataAt or 0) .. ":" .. (D.PricesAt() or 0)
        .. ":" .. math.floor(D.Now() / 3600) .. ":" .. table.concat({ CL.Get("high"), CL.Get("low"), CL.Get("sold") }, ":")
    if D.scan and D.scan.stamp == stamp then return D.scan end
    out.stamp = stamp
    local least = CL.Get("sold")
    for id in pairs(pack.hist) do
        -- confirmed sales first: it leaves few items to work out
        if confirmed(pack, id) >= least then sortIn(out, id) end
    end
    table.sort(out.high, most)
    table.sort(out.low, most)
    D.scan = out
    return out
end

-- One item has a new price: sorts only that one again.
function D.Update(id)
    local out, pack = D.scan, D.Pack()
    if not (out and pack and pack.hist[id]) then return end
    for _, list in ipairs({ out.high, out.low }) do
        for i = #list, 1, -1 do
            if list[i].id == id then table.remove(list, i) end
        end
    end
    if out.seen[id] then out.checked, out.seen[id] = out.checked - 1, nil end
    if confirmed(pack, id) < CL.Get("sold") then return end
    sortIn(out, id)
    table.sort(out.high, most)
    table.sort(out.low, most)
end

-- When everything we show was last seen, as one string: changes when there is something new.
function D.Stamp()
    local pack = D.Pack()
    local s = { pack and pack.version or "", (D.PricesAt() or 0) .. "," .. CL.Sales:Count() }
    for i, w in ipairs(CL.db.watch) do
        local now = D.Latest(w.id)
        s[i + 2] = now and now.at or 0
    end
    return table.concat(s, ",")
end

---------------------------------------------------------------------------
-- Names
---------------------------------------------------------------------------

local function names()
    local locale = (GetLocale and GetLocale()) or "enUS"
    for _, l in ipairs({ locale, "enUS" }) do
        if not (GoldwrightNames and GoldwrightNames[l]) and not (D.namesTried and D.namesTried[l]) then
            D.namesTried = D.namesTried or {}
            D.namesTried[l] = true
            if loadAddOn then pcall(loadAddOn, "GoldwrightData_Names_" .. l) end
        end
        if GoldwrightNames and GoldwrightNames[l] then return GoldwrightNames[l] end
    end
end

function D.Name(id)
    local name = CL.ItemInfo(id)
    if name then return name end
    local n = names()
    return (n and n[id]) or ("Item " .. id)
end

-- The id of an item by its exact name, or nil: of items that share a name, the one that sells most.
function D.IdOf(name)
    if not D.ids then
        D.ids = {}
        for id, n in pairs(names() or {}) do
            local other = D.ids[n]
            if not other or (D.SoldPerDay(id) or 0) > (D.SoldPerDay(other) or 0) or ((D.SoldPerDay(id) or 0) == (D.SoldPerDay(other) or 0) and id < other) then D.ids[n] = id end
        end
    end
    return D.ids[name]
end

-- Up to `max` items whose name contains the text: names that start with it first, then the most sold.
function D.Find(text, max)
    text = strtrim(text or ""):lower()
    if #text < 2 then return {} end
    local found = {}
    for id, name in pairs(names() or {}) do
        local at = name:lower():find(text, 1, true)
        if at and D.Known(id) then
            found[#found + 1] = { id = id, name = name, first = at == 1, sold = D.SoldPerDay(id) or 0 }
        end
    end
    table.sort(found, function(a, b)
        if a.first ~= b.first then return a.first end
        if a.sold ~= b.sold then return a.sold > b.sold end
        return a.name < b.name
    end)
    for i = #found, (max or 8) + 1, -1 do found[i] = nil end
    return found
end

---------------------------------------------------------------------------
-- Watchlist
---------------------------------------------------------------------------

function D.Watching(id)
    for i, w in ipairs(CL.db.watch) do
        if w.id == id then return i end
    end
end

-- Moves an item to another place in the list. The first ones are in the widget.
function D.Move(id, to)
    local watch, from = CL.db.watch, D.Watching(id)
    to = math.max(1, math.min(to, #watch))
    if not from or from == to then return false end
    table.insert(watch, to, table.remove(watch, from))
    return true
end

-- true when added; false, reason ("already" or "unknown") when not.
function D.Watch(id, name)
    if D.Watching(id) then return false, "already" end
    if not D.Known(id) then return false, "unknown" end
    table.insert(CL.db.watch, { id = id, name = name or D.Name(id) })
    D.Record(id)
    return true
end

function D.Unwatch(id)
    local i = D.Watching(id)
    if not i then return end
    table.remove(CL.db.watch, i)
end
