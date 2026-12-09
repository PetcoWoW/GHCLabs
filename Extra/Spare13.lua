-- GHCLabs: (Update 13) the raid item log. Every item that drops in a raid, kept in the addon's own saved data
-- (GHCLabsDB.itemBook) to build our own loot tables from later: what it is (name, quality, slot, item level, stats)
-- and where it came from (raid, boss, how many kills it dropped on). Nothing is trimmed and nothing is sent.
--   Heard from: the game's roll window (the drops GHCLabs already records), the "X receives loot" chat lines, and
--   any corpse you loot yourself. Each boss kill counts an item as many times as the source that saw it most did, so
--   the same drop seen three ways counts once.
--   Raids only (no practice, no test mode). /ghc items: everything, ready to copy.
local ADDON, FT = ...
local L = FT.L

local Book = {}
FT.ItemBook = Book
local KILL_GAP = 600      -- loot this long after a boss kill is still that boss's
local MAX_KILLS = 2000

local function Secret(v) return issecretvalue and issecretvalue(v) end
local function DB()
    if not FT.db then return nil end
    local b = FT.db.itemBook
    if type(b) ~= "table" then b = { v = 1, items = {}, kills = {} }; FT.db.itemBook = b end
    b.items, b.kills = b.items or {}, b.kills or {}
    return b
end
Book.DB = DB

local function Where()
    local name, kind, _, _, size = GetInstanceInfo()
    if Secret(name) then name = nil end
    return name, kind, size
end
local function Recording()
    if FT.Test and FT.Test.on then return false end
    local _, kind = Where()
    return kind == "raid"
end
Book.Recording = Recording

local function IdOf(link)
    if type(link) ~= "string" or Secret(link) then return nil end
    return tonumber(link:match("|Hitem:(%d+)")) or tonumber(link:match("^item:(%d+)"))
end

---------------------------------------------------------------------------
-- What an item is: filled from the game once it knows the item (asked for when it doesn't yet)
---------------------------------------------------------------------------
local waiting = {}
local function Fill(id)
    local b = DB()
    local it = b and b.items[id]
    if not it or it.done then return end
    local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, name, link, q, ilvl, _, _, _, _, equip, _, _, classID, subID = pcall(fn, id)
    if not ok or not name then
        waiting[id] = true
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        return
    end
    it.name, it.q, it.ilvl, it.slot, it.class, it.sub = name, q, ilvl, (equip ~= "" and equip or nil), classID, subID
    it.link = it.link or link
    local sf = (C_Item and C_Item.GetItemStats) or GetItemStats
    if sf and (it.link or link) then
        local sok, stats = pcall(sf, it.link or link)
        if sok and type(stats) == "table" then
            local t = {}
            for k, v in pairs(stats) do if type(v) == "number" then t[k] = v end end
            if next(t) then it.stats = t end
        end
    end
    it.done = true
    waiting[id] = nil
end
Book.Fill = Fill
FT.On("GET_ITEM_INFO_RECEIVED", function(id) if id and waiting[id] then Fill(id) end end)

---------------------------------------------------------------------------
-- The kills: { raid, zone, boss, t, items = { [id] = count }, got = { [id] = { names } } }
---------------------------------------------------------------------------
local cur          -- the kill (or trash run) loot is going to now
local seen = {}    -- per source, per kill: { [source] = { [id] = count } }
local corpses = {} -- corpses looted this session (each counts once)

local function RaidKey(zone)
    return (FT.Team and FT.Team.RaidKey and FT.Team.RaidKey(zone)) or zone or "?"
end
local function NewKill(boss)
    local b = DB()
    if not b then return nil end
    local zone, _, size = Where()
    cur = { raid = RaidKey(zone), zone = zone, size = size, boss = boss or "Trash", t = FT.Time(), items = {}, got = {} }
    b.kills[#b.kills + 1] = cur
    while #b.kills > MAX_KILLS do table.remove(b.kills, 1) end
    seen = {}
    return cur
end
-- the kill loot belongs to now: the last boss, for a while after it died; else this raid's trash
local function Current()
    local zone = Where()
    local key = RaidKey(zone)
    if cur and cur.raid == key and (cur.boss == "Trash" or FT.Time() - (cur.t or 0) < KILL_GAP) then return cur end
    return NewKill("Trash")
end

-- one sighting of an item from a source; who: the raider who got it (the chat lines say)
function Book.Saw(id, link, source, who)
    if not (id and Recording()) then return end
    local b = DB()
    if not b then return end
    local k = Current()
    if not k then return end
    local it = b.items[id]
    if not it then it = { first = FT.Time() }; b.items[id] = it end
    it.last = FT.Time()
    if link and not it.link then it.link = link end
    seen[source] = seen[source] or {}
    seen[source][id] = (seen[source][id] or 0) + 1
    if seen[source][id] > (k.items[id] or 0) then k.items[id] = seen[source][id] end
    if who then
        k.got[id] = k.got[id] or {}
        table.insert(k.got[id], who)
    end
    if not it.done then Fill(id) end
end

-- a boss died: loot from now on is its
FT.On("ENCOUNTER_END", function(_, name, _, _, success)
    if (success ~= 1 and success ~= true) or not Recording() then return end
    if Secret(name) then name = nil end
    NewKill(name or "Boss")
end)

-- the roll window's drops (Live/Loot.lua writes them to GHCLabsDB.drops): each new raid drop, once
local done = {}
FT.On("FT_LOOT_CHANGED", function()
    if not (FT.db and Recording()) then return end
    local h = FT.db.drops or {}
    for i = math.max(1, #h - 40), #h do
        local d = h[i]
        if d and d.key and not done[d.key] then
            done[d.key] = true
            if d.kind == "raid" and not d.practice and d.itemID and FT.Time() - (d.time or 0) < KILL_GAP then
                Book.Saw(d.itemID, d.link, "roll", d.winner)
            end
        end
    end
end)
FT.On("PLAYER_LOGIN", function()
    -- what's already recorded isn't counted again
    for _, d in ipairs(FT.db and FT.db.drops or {}) do if d.key then done[d.key] = true end end
end)

-- "Kragg receives loot: [Item]." and "You receive loot: [Item]x2."
local pats
local function Pattern(s)
    if type(s) ~= "string" then return nil end
    -- the game's "%s receives loot: %s." as a pattern: its magic characters escaped, then %s and %d as captures
    s = s:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    s = s:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    return "^" .. s .. "$"
end
local function Pats()
    if pats then return pats end
    pats = {}
    for _, g in ipairs({ { "LOOT_ITEM_MULTIPLE", true }, { "LOOT_ITEM", true }, { "LOOT_ITEM_SELF_MULTIPLE", false }, { "LOOT_ITEM_SELF", false } }) do
        local p = Pattern(_G[g[1]])
        if p then pats[#pats + 1] = { p, g[2] } end
    end
    return pats
end
function Book.OnLootLine(msg)
    if type(msg) ~= "string" or Secret(msg) or not Recording() then return end
    local id = IdOf(msg)
    if not id then return end
    for _, p in ipairs(Pats()) do
        local a, b = msg:match(p[1])
        if a then
            local who = p[2] and a or FT.Me()
            if who and FT.Roster and FT.Roster.Short then who = FT.Roster.Short(who) end
            Book.Saw(id, msg:match("(|c%x+|Hitem:.-|h%[.-%]|h|r)"), "chat", who)
            return
        end
    end
end
FT.On("CHAT_MSG_LOOT", function(msg) Book.OnLootLine(msg) end)

-- a corpse you loot: everything on it (once a corpse)
FT.On("LOOT_OPENED", function()
    if not Recording() or not GetNumLootItems then return end
    for i = 1, GetNumLootItems() do
        local link = GetLootSlotLink and GetLootSlotLink(i)
        local id = IdOf(link)
        local guid = GetLootSourceInfo and GetLootSourceInfo(i)
        if id and not Secret(guid) then
            local key = tostring(guid or "?") .. ":" .. i
            if not corpses[key] then
                corpses[key] = true
                Book.Saw(id, link, "corpse:" .. tostring(guid or "?"))
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Reading it back
---------------------------------------------------------------------------
-- { items = n, kills = n (bosses), bosses = { "raid|boss" } }
function Book.Count()
    local b = DB()
    if not b then return 0, 0 end
    local n, k = 0, 0
    for _, it in pairs(b.items) do if not (it.q and it.q < 2) then n = n + 1 end end
    for _, x in ipairs(b.kills) do if x.boss ~= "Trash" then k = k + 1 end end
    return n, k
end

-- per raid, per boss: kills and each item's drops
function Book.Tables()
    local b = DB()
    local out = {}
    for _, x in ipairs(b and b.kills or {}) do
        local r = out[x.raid or "?"] or {}
        out[x.raid or "?"] = r
        local bt = r[x.boss or "?"] or { kills = 0, items = {} }
        r[x.boss or "?"] = bt
        if x.boss ~= "Trash" then bt.kills = bt.kills + 1 end
        for id, c in pairs(x.items or {}) do bt.items[id] = (bt.items[id] or 0) + c end
    end
    return out
end

local function Q(s) return '"' .. tostring(s):gsub("\\", "\\\\"):gsub('"', '\\"') .. '"' end
-- everything as text to copy: the items (what they are) and the loot tables (where they drop)
function Book.Export()
    local b = DB()
    if not b then return "" end
    local lines = { "-- GHCLabs raid item log, " .. date("%Y-%m-%d %H:%M") .. " (" .. (FT.Me() or "?") .. ")", "items = {" }
    local ids = {}
    for id, it in pairs(b.items) do if not (it.q and it.q < 2) then ids[#ids + 1] = id end end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local it = b.items[id]
        local st = {}
        for k, v in pairs(it.stats or {}) do st[#st + 1] = k .. "=" .. v end
        table.sort(st)
        lines[#lines + 1] = string.format("  [%d] = { name = %s, q = %s, slot = %s, ilvl = %s, stats = { %s } },", id, Q(it.name or "?"),
            tostring(it.q or "nil"), it.slot and Q(it.slot) or "nil", tostring(it.ilvl or "nil"), table.concat(st, ", "))
    end
    lines[#lines + 1] = "}"
    lines[#lines + 1] = "drops = {"
    local T = Book.Tables()
    local raids = {}
    for r in pairs(T) do raids[#raids + 1] = r end
    table.sort(raids)
    for _, r in ipairs(raids) do
        lines[#lines + 1] = "  [" .. Q(r) .. "] = {"
        local bosses = {}
        for bn in pairs(T[r]) do bosses[#bosses + 1] = bn end
        table.sort(bosses)
        for _, bn in ipairs(bosses) do
            local bt = T[r][bn]
            local it = {}
            for id, c in pairs(bt.items) do it[#it + 1] = string.format("[%d] = %d", id, c) end
            table.sort(it)
            lines[#lines + 1] = string.format("    [%s] = { kills = %d, items = { %s } },", Q(bn), bt.kills, table.concat(it, ", "))
        end
        lines[#lines + 1] = "  },"
    end
    lines[#lines + 1] = "}"
    return table.concat(lines, "\n")
end

function Book.Show()
    local n, k = Book.Count()
    if n == 0 then FT.Print(L["The raid item log is empty: items show up here once they drop in a raid."]) return end
    -- anything not filled in yet (the game hadn't loaded it): ask again now
    for id, it in pairs(DB().items) do if not it.done then Fill(id) end end
    FT.Lab.ShowCopy(string.format(L["Raid item log: %d items, %d boss kills"], n, k), Book.Export(),
        L["Copy it (Ctrl+A, Ctrl+C) and send it over: it becomes the addon's own loot tables."])
end

-- /ghc items
local slash = SlashCmdList and SlashCmdList["GHCLABS"]
if slash then
    SlashCmdList["GHCLABS"] = function(msg)
        local m = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        if m == "items" then return Book.Show() end
        return slash(msg)
    end
end
