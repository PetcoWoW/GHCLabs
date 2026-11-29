-- GHCLabs: what drops and who gets it, read from the game while you raid (group loot, main spec over off spec:
-- Need is main spec, Greed is off spec). Every copy sees every roll in its own group, so nothing has to be sent.
-- Two ways in, as WhoRolled does: the game's loot history (C_LootHistory) when it has it, else the loot lines in
-- chat, matched with the game's own wording. Plus every boss kill: who was there (attendance).
--
-- The roll reading is adapted from WhoRolled by Eric Dalongeville (https://github.com/edalongeville/wow_whorolled),
-- MIT License, Copyright (c) 2026 Eric Dalongeville: see licenses/WhoRolled-MIT.txt.
local ADDON, FT = ...

local Loot = {}
FT.Loot = Loot

local MAX_DROPS, MAX_KILLS = 1000, 400
local index, active = {}, {}
local lastBoss, lastBossAt

local function ItemID(link) return link and tonumber(tostring(link):match("item:(%d+)")) end
Loot.ItemID = ItemID

local function Secret(v) return issecretvalue and issecretvalue(v) end

-- where we are: zone name, "raid"/"party"/..., the raid size
local function Where()
    if not GetInstanceInfo then return nil end
    local name, kind, _, _, maxPlayers = GetInstanceInfo()
    if Secret(name) then name = nil end
    return name, kind, maxPlayers
end

local function ClassOf(name)
    if not name then return nil end
    local short = FT.Roster.Short(name)
    if UnitName("player") == short then return (select(2, UnitClass("player"))) end
    local prefix = (IsInRaid and IsInRaid()) and "raid" or "party"
    for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do
        local unit = prefix .. i
        if UnitName(unit) == short then return (select(2, UnitClass(unit))) end
    end
    local r = FT.db and FT.db.roster[short]
    return r and r.class
end

---------------------------------------------------------------------------
-- Choices: the game's roll states -> ours (MS = Need, OS = Greed)
---------------------------------------------------------------------------
local stateMap
local function BuildStateMap()
    local E = Enum and Enum.EncounterLootDropRollState
    if E and E.NeedMainSpec ~= nil and E.Pass ~= nil and E.NeedMainSpec ~= E.Pass then
        stateMap = {}
        if E.NeedMainSpec then stateMap[E.NeedMainSpec] = "MS" end
        if E.NeedOffSpec then stateMap[E.NeedOffSpec] = "MS" end
        if E.Transmog then stateMap[E.Transmog] = "XMOG" end
        if E.Greed then stateMap[E.Greed] = "OS" end
        if E.NoRoll then stateMap[E.NoRoll] = "WAIT" end
        if E.Pass then stateMap[E.Pass] = "PASS" end
    else
        stateMap = { [0] = "MS", [1] = "MS", [2] = "XMOG", [3] = "OS", [4] = "WAIT", [5] = "PASS" }
    end
end

---------------------------------------------------------------------------
-- The drops: GHCLabsDB.drops, oldest first
--   { key, link, itemID, time, boss, zone, kind, size, winner, allPassed, rolls = { { name, class, state, roll, winner } } }
---------------------------------------------------------------------------
local function NewDrop(key, link)
    local zone, kind, size = Where()
    local boss
    if lastBoss and lastBossAt and time() - lastBossAt < 600 then boss = lastBoss end
    local d = { key = key, link = link, itemID = ItemID(link), time = time(), rolls = {}, zone = zone, kind = kind, size = size, boss = boss }
    local h = FT.db.drops
    h[#h + 1] = d
    while #h > MAX_DROPS do
        local old = table.remove(h, 1)
        index[old.key] = nil
    end
    index[key] = d
    -- tie it to the oldest open roll for the same item
    local best
    for rollID, a in pairs(active) do
        if not a.dropKey and a.itemID == d.itemID and (not best or a.start < active[best].start) then best = rollID end
    end
    if best then active[best].dropKey = d.key; d.rollID = best end
    return d
end

local function UnlinkedDrop(itemID)
    local h = FT.db.drops
    for i = #h, math.max(1, #h - 30), -1 do
        local d = h[i]
        if d.itemID == itemID and not d.rollID and not d.winner and not d.allPassed and time() - d.time < 300 then return d end
    end
end

local function SetRoll(d, name, class, state, roll, winner)
    if not name or Secret(name) then return end
    name = FT.Roster.Short(name)
    local r
    for _, x in ipairs(d.rolls) do if x.name == name then r = x; break end end
    if not r then r = { name = name }; d.rolls[#d.rolls + 1] = r end
    r.class = class or r.class or ClassOf(name)
    if state then r.state = state end
    if roll then r.roll = roll end
    if winner then r.winner = true end
end

local function Changed(d) FT.Fire("FT_LOOT_CHANGED", d) end

-- way 1: the game's loot history
local function ReadDrop(encounterID, lootListID)
    if not (C_LootHistory and C_LootHistory.GetSortedInfoForDrop) then return end
    local ok, info = pcall(C_LootHistory.GetSortedInfoForDrop, encounterID, lootListID)
    if not ok or not info or not info.itemHyperlink or Secret(info.itemHyperlink) then return end
    local key = "api:" .. tostring(encounterID) .. ":" .. tostring(lootListID)
    local d = index[key] or NewDrop(key, info.itemHyperlink)
    if C_LootHistory.GetInfoForEncounter then
        local ok2, enc = pcall(C_LootHistory.GetInfoForEncounter, encounterID)
        if ok2 and enc and enc.encounterName and not Secret(enc.encounterName) then d.boss = enc.encounterName end
    end
    for _, ri in ipairs(info.rollInfos or {}) do
        SetRoll(d, ri.playerName, ri.playerClass, stateMap[ri.state] or "WAIT", ri.roll, ri.isWinner)
    end
    if info.winner and info.winner.playerName and not Secret(info.winner.playerName) then d.winner = FT.Roster.Short(info.winner.playerName) end
    if info.allPassed then d.allPassed = true end
    Changed(d)
end

local function ReadEncounter(encounterID)
    if not (C_LootHistory and C_LootHistory.GetSortedDropsForEncounter) then return end
    local ok, drops = pcall(C_LootHistory.GetSortedDropsForEncounter, encounterID)
    if not ok then return end
    for _, drop in ipairs(drops or {}) do
        if drop.lootListID then ReadDrop(encounterID, drop.lootListID) end
    end
end

local function UseAPI() return (C_LootHistory and C_LootHistory.GetSortedInfoForDrop) and true or false end

-- way 2: the loot lines in chat, with the game's own wording ("%s has selected Need for: %s")
local function Compile(fmt)
    local order, n = {}, 0
    local p = fmt:gsub("%%(%d*)%$?([sd])", function(idx, kind)
        n = n + 1
        order[n] = tonumber(idx) or n
        return kind == "d" and "\001D" or "\001S"
    end)
    p = p:gsub("([%(%)%.%+%-%*%?%[%]%^%$%%])", "%%%1")
    p = p:gsub("\001D", "(%%d+)"):gsub("\001S", "(.+)")
    return { pat = "^" .. p .. "$", order = order }
end
Loot.Compile = Compile

local CHAT = {
    { g = "LOOT_ROLL_YOU_WON", win = true, i = 1, me = true },
    { g = "LOOT_ROLL_NEED_SELF", state = "MS", i = 1, me = true },
    { g = "LOOT_ROLL_GREED_SELF", state = "OS", i = 1, me = true },
    { g = "LOOT_ROLL_TRANSMOG_SELF", state = "XMOG", i = 1, me = true },
    { g = "LOOT_ROLL_PASSED_SELF_AUTO", state = "PASS", i = 1, me = true },
    { g = "LOOT_ROLL_PASSED_SELF", state = "PASS", i = 1, me = true },
    { g = "LOOT_ROLL_PASSED_AUTO", state = "PASS", p = 1, i = 2 },
    { g = "LOOT_ROLL_PASSED_AUTO_FEMALE", state = "PASS", p = 1, i = 2 },
    { g = "LOOT_ROLL_ROLLED_NEED", state = "MS", r = 1, i = 2, p = 3 },
    { g = "LOOT_ROLL_ROLLED_GREED", state = "OS", r = 1, i = 2, p = 3 },
    { g = "LOOT_ROLL_ROLLED_TRANSMOG", state = "XMOG", r = 1, i = 2, p = 3 },
    { g = "LOOT_ROLL_ALL_PASSED", allPassed = true, i = 1 },
    { g = "LOOT_ROLL_NEED", state = "MS", p = 1, i = 2 },
    { g = "LOOT_ROLL_GREED", state = "OS", p = 1, i = 2 },
    { g = "LOOT_ROLL_TRANSMOG", state = "XMOG", p = 1, i = 2 },
    { g = "LOOT_ROLL_PASSED", state = "PASS", p = 1, i = 2 },
    { g = "LOOT_ROLL_WON", win = true, p = 1, i = 2 },
}
local patterns = {}
local function BuildPatterns()
    patterns = {}
    for _, def in ipairs(CHAT) do
        local fmt = _G[def.g]
        if type(fmt) == "string" then
            def.c = Compile(fmt)
            patterns[#patterns + 1] = def
        end
    end
end

local function DropForChat(itemID, link)
    local best
    for rollID, a in pairs(active) do
        if a.itemID == itemID then
            local d = a.dropKey and index[a.dropKey]
            if not (d and (d.winner or d.allPassed)) and (not best or a.start < active[best].start) then best = rollID end
        end
    end
    if best then
        local a = active[best]
        return (a.dropKey and index[a.dropKey]) or NewDrop("chat:" .. best .. ":" .. time(), link)
    end
    return UnlinkedDrop(itemID) or NewDrop("chat:" .. itemID .. ":" .. time() .. ":" .. math.random(100000), link)
end

local function OnChat(msg)
    if type(msg) ~= "string" or Secret(msg) then return end
    for _, def in ipairs(patterns) do
        local caps = { msg:match(def.c.pat) }
        if #caps > 0 then
            local a = {}
            for k, argIndex in ipairs(def.c.order) do a[argIndex] = caps[k] end
            local link = a[def.i]
            local itemID = ItemID(link)
            if not itemID then return end
            local player = def.me and UnitName("player") or (def.p and a[def.p])
            local d = DropForChat(itemID, link)
            if def.allPassed then
                d.allPassed = true
            else
                SetRoll(d, player, nil, def.state, def.r and tonumber(a[def.r]), def.win)
                if def.win then d.winner = FT.Roster.Short(player) end
            end
            Changed(d)
            return
        end
    end
end
Loot.OnChat = OnChat

---------------------------------------------------------------------------
-- Boss kills: who was there (GHCLabsDB.kills)
---------------------------------------------------------------------------
local function GroupNames()
    local names = {}
    if IsInRaid and IsInRaid() and GetRaidRosterInfo then
        for i = 1, GetNumGroupMembers() do
            local name = GetRaidRosterInfo(i)
            if name and not Secret(name) then names[#names + 1] = FT.Roster.Short(name) end
        end
    else
        names[1] = UnitName("player")
        for i = 1, 4 do
            local n = UnitName("party" .. i)
            if n and not Secret(n) then names[#names + 1] = n end
        end
    end
    return names
end

FT.On("ENCOUNTER_END", function(encounterID, name, _, groupSize, success)
    if success ~= 1 and success ~= true then return end
    if Secret(name) then name = nil end
    lastBoss, lastBossAt = name, time()
    local zone, kind, size = Where()
    if kind ~= "raid" then return end
    local k = FT.db.kills
    k[#k + 1] = { time = time(), boss = name, zone = zone, size = groupSize or size, names = GroupNames() }
    while #k > MAX_KILLS do table.remove(k, 1) end
    FT.Fire("FT_LOOT_CHANGED")
end)

---------------------------------------------------------------------------
-- The game's events
---------------------------------------------------------------------------
FT.On("PLAYER_LOGIN", function()
    BuildStateMap()
    BuildPatterns()
end)

FT.On("START_LOOT_ROLL", function(rollID)
    local ok, link = pcall(GetLootRollItemLink, rollID)
    if not ok or Secret(link) then link = nil end
    local a = { link = link, itemID = ItemID(link), start = GetTime() }
    active[rollID] = a
    local d = a.itemID and UnlinkedDrop(a.itemID)
    if d then a.dropKey = d.key; d.rollID = rollID end
end)

FT.On("CANCEL_LOOT_ROLL", function(rollID)
    local a = active[rollID]
    if not a then return end
    a.ended = true
    C_Timer.After(60, function() if active[rollID] == a then active[rollID] = nil end end)
end)

FT.On("LOOT_HISTORY_UPDATE_DROP", function(...) if UseAPI() then ReadDrop(...) end end)
FT.On("LOOT_HISTORY_UPDATE_ENCOUNTER", function(...) if UseAPI() then ReadEncounter(...) end end)
FT.On("CHAT_MSG_LOOT", function(msg) if not UseAPI() then OnChat(msg) end end)

---------------------------------------------------------------------------
-- For the pages
---------------------------------------------------------------------------
function Loot.Drops() return FT.db and FT.db.drops or {} end
function Loot.Kills() return FT.db and FT.db.kills or {} end
function Loot.Has() return #Loot.Drops() > 0 end

-- raid nights: kills grouped by day; per raider, the nights they were at
function Loot.Attendance()
    local nights, byName = {}, {}
    for _, k in ipairs(Loot.Kills()) do
        local day = date("%Y-%m-%d", k.time)
        nights[day] = true
        for _, n in ipairs(k.names or {}) do
            byName[n] = byName[n] or { nights = {}, last = 0 }
            byName[n].nights[day] = true
            if k.time > byName[n].last then byName[n].last = k.time end
        end
    end
    local total = 0
    for _ in pairs(nights) do total = total + 1 end
    local out = {}
    for name, v in pairs(byName) do
        local n = 0
        for _ in pairs(v.nights) do n = n + 1 end
        out[#out + 1] = { name = name, nights = n, total = total, last = v.last }
    end
    table.sort(out, function(a, b)
        if a.nights ~= b.nights then return a.nights > b.nights end
        return a.name < b.name
    end)
    return out, total
end

-- items won per raider
function Loot.Won(name)
    local n = 0
    for _, d in ipairs(Loot.Drops()) do if d.winner == name then n = n + 1 end end
    return n
end
