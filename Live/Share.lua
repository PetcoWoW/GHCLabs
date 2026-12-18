-- GHCLabs: what officers set and everyone sees - the raid times and BiS picks that differ
-- from wowtbc.gg. An officer's change goes to the guild at once. Anyone logging in later says in their hello how
-- fresh their copy is, and an officer who is online whispers them what's newer. Every copy only takes a change
-- from a sender the game's guild roster shows as an officer (Live/Officers.lua).
local ADDON, FT = ...
local Comm, L = FT.Comm, FT.L

local Share = {}
FT.Share = Share

local function DB() return FT.db and FT.db.shared end

-- the newest change this copy holds (sent in the hello)
function Share.Stamp()
    local s = DB()
    return s and s.stamp or 0
end

local function Bump(ts)
    local s = DB()
    if ts > (s.stamp or 0) then s.stamp = ts end
end

---------------------------------------------------------------------------
-- The raid times: minutes into the week in UTC (so everyone sees them in their own time), the raid and its size
---------------------------------------------------------------------------
local WEEK = 7 * 24 * 60

-- your offset from UTC in minutes (Pacific: -480 in winter)
local function Offset()
    local now = FT.Time()
    local loc, utc = date("*t", now), date("!*t", now)
    loc.isdst = false
    return math.floor((time(loc) - time(utc)) / 60 + 0.5)
end
Share.Offset = Offset

-- local weekday (1 = Sunday ... 7 = Saturday), hour, minute -> UTC minute of the week
function Share.ToUTC(wday, hour, minute)
    return ((wday - 1) * 1440 + hour * 60 + minute - Offset()) % WEEK
end

-- UTC minute of the week -> local weekday, hour, minute
function Share.ToLocal(m)
    local lm = (m + Offset()) % WEEK
    return math.floor(lm / 1440) + 1, math.floor((lm % 1440) / 60), lm % 60
end

function Share.Schedule() local s = DB() return s and s.schedule end

-- (Update 19) each raid day carries its own raid (Jay, Dec 15: "Tuesday is Barrow, the other day Hyjal"), and the
-- raid's length in hours (4 by default): the prep list asks for enough for the whole night, and a raid stays
-- "tonight" until it's over.
Share.SIZES = { ["Barrow Deeps"] = 10, ["Hyjal Summit"] = 20 }
function Share.RaidHours()
    local sc = Share.Schedule()
    return (sc and tonumber(sc.hours)) or 4
end

-- the next raid: its start time (epoch), the raid's name and size; nil when no times are set
function Share.NextRaid()
    local sc = Share.Schedule()
    if not (sc and sc.slots and #sc.slots > 0) then return nil end
    local now = FT.Time()
    local t = date("!*t", now)
    local nowM = ((t.wday - 1) * 1440 + t.hour * 60 + t.min)
    -- a raid that started within its length (plus an hour) is still "tonight"
    local window = Share.RaidHours() * 60 + 60
    local best, slot
    for _, m in ipairs(sc.slots) do
        local ahead = (m - nowM) % WEEK
        if (nowM - m) % WEEK < window then ahead = -((nowM - m) % WEEK) end
        if not best or ahead < best then best, slot = ahead, m end
    end
    local raid = (sc.raids and sc.raids[slot]) or sc.raid
    return now + best * 60 - t.sec, raid, Share.SIZES[raid or ""] or sc.size
end

local function SendSchedule(channel, target)
    local sc = Share.Schedule()
    if not sc then return end
    local slots, raids = {}, {}
    for i, m in ipairs(sc.slots or {}) do
        slots[i] = tostring(m)
        if sc.raids and sc.raids[m] then raids[#raids + 1] = m .. "=" .. sc.raids[m] end
    end
    Comm.Send(table.concat({ "S", tostring(sc.ts), table.concat(slots, ","), sc.raid or "", tostring(sc.size or ""),
        table.concat(raids, ";"), tostring(sc.hours or "") }, "\t"), channel, target)
end

-- an officer sets the times (local weekdays, one local time, the raid). (Update 19) dayRaids: { [wday] = raid name }
-- for days with their own raid; hours: the raid's length
function Share.SetSchedule(wdays, hour, minute, raid, size, dayRaids, hours)
    if not FT.Officers.IsMe() then return false end
    local slots, raids = {}, {}
    for _, d in ipairs(wdays) do
        local m = Share.ToUTC(d, hour, minute)
        slots[#slots + 1] = m
        if dayRaids and dayRaids[d] then raids[m] = dayRaids[d] end
    end
    table.sort(slots)
    local ts = FT.Time()
    DB().schedule = { ts = ts, by = FT.Me(), slots = slots, raid = raid, size = size, raids = next(raids) and raids or nil, hours = tonumber(hours) }
    Bump(ts)
    SendSchedule("GUILD")
    FT.Fire("FT_SHARED_CHANGED", "schedule")
    return true
end

Comm.On("S", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts = tonumber(f[2])
    if not ts then return end
    local cur = Share.Schedule()
    if cur and cur.ts >= ts then return end
    local slots, raids = {}, {}
    for m in (f[3] or ""):gmatch("%d+") do slots[#slots + 1] = tonumber(m) end
    for m, name in (f[6] or ""):gmatch("(%d+)=([^;]+)") do raids[tonumber(m)] = name end
    DB().schedule = { ts = ts, by = FT.Roster.Short(sender), slots = slots, raid = f[4] ~= "" and f[4] or nil, size = tonumber(f[5]),
        raids = next(raids) and raids or nil, hours = tonumber(f[7]) }
    Bump(ts)
    FT.Fire("FT_SHARED_CHANGED", "schedule")
end)

---------------------------------------------------------------------------
-- In line: every purple a raider can wear or use; not recipes or trade goods (those go where the officers say)
---------------------------------------------------------------------------
local qualityCache = {}
function FT.InLine(itemID, link)
    if not itemID then return false end
    local q = qualityCache[itemID]
    if q == nil then
        local GetQ = C_Item and C_Item.GetItemQualityByID
        local ok, v = pcall(GetQ or function() end, itemID)
        q = ok and tonumber(v) or nil
        if not q then
            local ok2, _, _, v2 = pcall((C_Item and C_Item.GetItemInfo) or GetItemInfo, itemID)
            q = ok2 and tonumber(v2) or nil
        end
        if not q and link then
            q = tonumber(link:match("|cnIQ(%d):") or "") or (link:find("|cffa335ee", 1, true) and 4 or (link:find("|cffff8000", 1, true) and 5) or nil)
        end
        if q then qualityCache[itemID] = q end
    end
    -- practice mode (v1.7, for test sessions): greens and blues count as epics too, so a raid group in the open world
    -- can play the whole loot night on everyday drops
    local min = (FT.Practice and FT.Practice.on) and (FT.Practice.minQ or 2) or 4
    if not q or q < min then return false end
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local ok, _, _, _, _, _, classID = pcall(f or function() end, itemID)
    if ok and (classID == 7 or classID == 9) then return false end
    return true
end
function Share.ClearQualityCache() qualityCache = {} end

-- (Update 20) every purple in line is scored; the officers' stars went
function Share.Star(itemID)
    if FT.InLine(itemID) then return "GOLD", nil end
    return nil
end

---------------------------------------------------------------------------
-- BiS picks: an officer makes another item the best for a spec's slot (wowtbc.gg's order otherwise)
---------------------------------------------------------------------------
local function PickKey(spec, phase, slot) return spec .. "|" .. phase .. "|" .. slot end

function Share.Pick(spec, phase, slot)
    local s = DB()
    local p = s and s.picks[PickKey(spec, phase, slot)]
    return p and p.id, p and p.by
end

local function SendPick(key, channel, target)
    local p = DB().picks[key]
    if not p then return end
    local spec, phase, slot = key:match("^(.-)|(.-)|(.*)$")
    Comm.Send(table.concat({ "B", tostring(p.ts), spec, phase, slot, tostring(p.id or 0) }, "\t"), channel, target)
end

-- id 0 / nil: back to wowtbc.gg's pick
function Share.SetPick(spec, phase, slot, id)
    if not FT.Officers.IsMe() then return false end
    local ts = FT.Time()
    local key = PickKey(spec, phase, slot)
    DB().picks[key] = { id = (id and id > 0) and id or nil, ts = ts, by = FT.Me() }
    Bump(ts)
    SendPick(key, "GUILD")
    FT.Fire("FT_SHARED_CHANGED", "picks", key)
    return true
end

Comm.On("B", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts, id = tonumber(f[2]), tonumber(f[6])
    if not ts or not f[5] then return end
    -- an older copy's ready-check prep used this kind too: a pick names a real spec
    if not (FT.PREP and FT.PREP.specs[f[3] or ""]) then return end
    local key = PickKey(f[3], f[4], f[5])
    local cur = DB().picks[key]
    if cur and cur.ts >= ts then return end
    DB().picks[key] = { id = (id and id > 0) and id or nil, ts = ts, by = FT.Roster.Short(sender) }
    Bump(ts)
    FT.Fire("FT_SHARED_CHANGED", "picks", key)
end)

---------------------------------------------------------------------------
-- Catching up: someone's hello says how fresh their copy is; an officer whispers them what's newer
---------------------------------------------------------------------------
function Share.CatchUp(name, theirStamp)
    if not FT.Officers.IsMe() then return end
    theirStamp = tonumber(theirStamp) or 0
    if Share.Stamp() <= theirStamp then return end
    local sc = Share.Schedule()
    if sc and sc.ts > theirStamp then SendSchedule("WHISPER", name) end
    for key, p in pairs(DB().picks) do if p.ts > theirStamp then SendPick(key, "WHISPER", name) end end
end
