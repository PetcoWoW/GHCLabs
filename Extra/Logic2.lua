-- GHCLabs: the raid prep list. What you should bring to the next raid: your spec's consumables (Data/Extra1.lua,
-- from Wolf's pre-raid study) and, when the officers set one for that raid, a resistance to reach and its
-- protection potions. It ticks itself off from your bags and your character's resistances; nobody types anything.
-- Your copy quietly sends how ready you are to the guild (never during a fight), and officers' copies keep it, so
-- officers see the whole raid's prep before invites.
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data
local Team = FT.Team
local P = FT.PREP

local Prep = {}
FT.Prep = Prep

local function Shared() return FT.db and FT.db.shared end
local function Me() return FT.Me() end

---------------------------------------------------------------------------
-- What officers set per raid: a resistance (school and the number to reach)
---------------------------------------------------------------------------
-- none set by default: officers add one when a raid asks for it
local DEFAULT = {}

function Prep.Settings(key)
    local s = Shared() and Shared().prep[key or ""]
    if s then return s end
    return DEFAULT[key or ""] or {}
end

local function SendSettings(key, channel, target)
    local s = Shared().prep[key]
    if not s then return end
    Comm.Send(table.concat({ "P", tostring(s.ts), key, s.school or "", tostring(s.target or "") }, "\t"), channel, target)
end

-- school nil = none; target nil = just bring the potions
function Prep.SetResist(key, school, target)
    if not (key and FT.Officers.IsMe()) then return false end
    local cur = Shared().prep[key]
    local ts = math.max(FT.Time(), (cur and cur.ts or 0) + 1)
    Shared().prep[key] = { ts = ts, by = Me(), school = school, target = tonumber(target) }
    if ts > (Shared().stamp or 0) then Shared().stamp = ts end
    SendSettings(key, "GUILD")
    FT.Fire("FT_SHARED_CHANGED", "prep", key)
    return true
end

Comm.On("P", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts, key = tonumber(f[2]), f[3]
    if not (ts and key and key ~= "") then return end
    local cur = Shared().prep[key]
    if cur and cur.ts >= ts then return end
    Shared().prep[key] = { ts = ts, by = FT.Roster.Short(sender), school = f[4] ~= "" and f[4] or nil, target = tonumber(f[5]) }
    if ts > (Shared().stamp or 0) then Shared().stamp = ts end
    FT.Fire("FT_SHARED_CHANGED", "prep", key)
end)

function Team.CatchUpMore(name, theirStamp)
    for key, s in pairs(Shared().prep) do if s.ts > theirStamp then SendSettings(key, "WHISPER", name) end end
end

---------------------------------------------------------------------------
-- The next raid, and your list for it
---------------------------------------------------------------------------
function Prep.NextKey()
    local t, raid = FT.Share.NextRaid()
    return Team.RaidKey(raid) or (t and "bd") or nil, t, raid
end

-- (Update 19) the raid night itself: "bd@2026-12-16" (the raid and its UTC start day). Your bag check is kept per
-- night, so being stocked for Tuesday's raid doesn't count for Thursday's (Jay, Dec 15: "it just locks it in for both
-- raids... someone can just cheese the system"). The officers' board only shows a check made for the coming night.
function Prep.NightKey()
    local key, t = Prep.NextKey()
    if not (key and t) then return key end
    return key .. "@" .. date("!%Y-%m-%d", t)
end

local function Count(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not f then return 0 end
    local ok, n = pcall(f, id)
    return ok and tonumber(n) or 0
end

local function Resist(school)
    if not UnitResistance then return 0 end
    local ok, _, total = pcall(UnitResistance, "player", P.schoolIndex[school] or 2)
    return ok and tonumber(total) or 0
end
Prep.Resist = Resist

-- { items = { { id, need, have, kind } }, resist = { school, target, have } or nil, done, total }
function Prep.Mine(key)
    key = key or Prep.NextKey()
    local out = { key = key, items = {} }
    -- (Update 19) your stone: the one for the weapon in your main hand
    local sub
    if GetInventoryItemID and GetItemInfoInstant then
        local okw, wid = pcall(GetInventoryItemID, "player", 16)
        if okw and wid then sub = select(7, GetItemInfoInstant(wid)) end
    end
    for _, c in ipairs(P.ForSpec(Team.MySpec() or "")) do
        local id = c.kind == "imbue" and P.StoneFor and P.StoneFor(c.id, sub) or c.id
        out.items[#out.items + 1] = { id = id, need = c.need, have = Count(id), kind = c.kind }
    end
    local st = Prep.Settings(key)
    if st.school and P.protection[st.school] then
        local id = P.protection[st.school]
        table.insert(out.items, 1, { id = id, need = 2, have = Count(id), kind = "protection", school = st.school })
        if st.target then out.resist = { school = st.school, target = st.target, have = Resist(st.school) } end
    end
    local done, total = 0, #out.items
    for _, it in ipairs(out.items) do if it.have >= it.need then done = done + 1 end end
    if out.resist then
        total = total + 1
        if out.resist.have >= out.resist.target then done = done + 1 end
    end
    out.done, out.total = done, total
    return out
end

---------------------------------------------------------------------------
-- Telling the officers: "R ts key done total resist missing" to the guild, when it changes
---------------------------------------------------------------------------
local lastSig, lastSent = nil, 0
local function Status()
    local key = Prep.NextKey()
    if not key then return nil end
    local m = Prep.Mine(key)
    local missing = {}
    for _, it in ipairs(m.items) do if it.have < it.need then missing[#missing + 1] = it.id .. ":" .. (it.need - it.have) end end
    return table.concat({ Prep.NightKey() or key, m.done, m.total, m.resist and m.resist.have or "", table.concat(missing, ",") }, "\t")
end

local function SendStatus(force)
    if not FT.db then return end
    local sig = Status()
    if not sig then return end
    if sig == lastSig and not force then return end
    if not force and GetTime() - lastSent < 30 then
        C_Timer.After(31 - (GetTime() - lastSent), function() SendStatus() end)
        return
    end
    lastSig, lastSent = sig, GetTime()
    Comm.Send("R\t" .. FT.Time() .. "\t" .. sig, "GUILD")
    -- your own, for your officer screen
    if FT.Officers.IsMe() then Prep.Note(Me(), FT.Time(), { strsplit("\t", sig) }) end
end
Prep.SendStatus = SendStatus

function Prep.Note(name, ts, f)
    local missing = {}
    for id, n in (f[5] or ""):gmatch("(%d+):(%d+)") do missing[#missing + 1] = { tonumber(id), tonumber(n) } end
    FT.db.ready[name] = { ts = ts, key = f[1], done = tonumber(f[2]) or 0, total = tonumber(f[3]) or 0, resist = tonumber(f[4]), missing = missing }
    FT.Fire("FT_READY_CHANGED", name)
end

-- only officers' copies keep everyone's prep
Comm.On("R", function(f, sender)
    if not FT.Officers.IsMe() then return end
    local ts = tonumber(f[2])
    if not ts then return end
    local name = FT.Roster.Short(sender)
    local cur = FT.db.ready[name]
    if cur and cur.ts >= ts then return end
    Prep.Note(name, ts, { f[3], f[4], f[5], f[6], f[7] })
end)

local soon
local function Soon()
    if soon then return end
    soon = true
    C_Timer.After(8, function() soon = false; SendStatus() end)
end
FT.On("PLAYER_LOGIN", function() C_Timer.After(20, function() SendStatus(true) end) end)
-- (Update 19) the coming night changes after a raid ends: each loading screen sends the new night's check (only when
-- it differs; a timer here clogged the guild channel)
for _, ev in ipairs({ "BAG_UPDATE_DELAYED", "UNIT_RESISTANCES", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_ENTERING_WORLD" }) do FT.On(ev, Soon) end
FT.On("FT_SHARED_CHANGED", function(kind) if kind == "prep" or kind == "schedule" then Soon() end end)

-- the raid's prep for officers: everyone on a list (or with GHCLabs), how ready they are, what's missing
function Prep.Board()
    local out, seen = {}, {}
    local key = Prep.NextKey()
    local night = Prep.NightKey()
    local function Add(name)
        if seen[name] then return end
        seen[name] = true
        local r = FT.db.ready[name]
        -- (Update 19) only a check for this coming night counts (an older copy sends just the raid: it shows once
        -- they update)
        if r and (FT.Time() - r.ts > 7 * 86400 or (night and r.key ~= night)) then r = nil end
        out[#out + 1] = { name = name, r = r }
    end
    for _, role in ipairs(Team.ROLES) do for _, n in ipairs(D.live and Team.LiveList(role) or {}) do Add(n) end end
    for name in pairs(FT.db.roster) do Add(name) end
    table.sort(out, function(a, b)
        local ra = a.r and (a.r.total > 0 and a.r.done / a.r.total) or -1
        local rb = b.r and (b.r.total > 0 and b.r.done / b.r.total) or -1
        if ra ~= rb then return ra < rb end
        return a.name < b.name
    end)
    return out, key
end
