-- GHCLabs (Update 16): our own Warcraft Logs parses (Extra/Spare16.lua, FT.WCLData, from tools/wcl/parses.py twice a
-- day). Jay, Dec 11: parses are out of the loot score (logs can't judge healers or see who was told to kick or CC).
-- They're for officers only: the raider card shows the recent ones, and flags a damage dealer who sits at the very
-- bottom of their own spec over many kills. Tanks and healers are never flagged (logs rank tanks on damage, and
-- healers split the same healing).
-- Names: Warcraft Logs writes everyone "First Last". GHCLabs keys a raider by first name, or "First Last" when two
-- share a first name (Live/Roster.lua): a full key matches exactly; a first name matches only when one logged
-- player has it (two of them: no guess).
local ADDON, FT = ...

local W = {}
FT.WCL = W

local index, indexOf -- first name -> { full names }, built for this data
local function Data() return FT.WCLData and FT.WCLData.players or {} end
local function Index()
    if index and indexOf == Data() then return index end
    index, indexOf = {}, Data()
    for full in pairs(Data()) do
        local first = full:match("^(%S+)") or full
        local t = index[first]
        if not t then t = {}; index[first] = t end
        t[#t + 1] = full
    end
    return index
end

-- the Warcraft Logs name for a GHCLabs key, or nil
function W.Name(key)
    if type(key) ~= "string" or key == "" then return nil end
    local P = Data()
    if P[key] then return key end
    if key:find(" ", 1, true) then return nil end
    local t = Index()[key]
    return t and #t == 1 and t[1] or nil
end

-- the last n logged kills (newest first): { parse, boss, t, raid, spec, metric }. Healers read their healing
-- parses, everyone else their damage (a raider who changed roles reads the other kind when that's all there is)
function W.Recent(key, n, healer)
    local full = W.Name(key)
    local p = full and Data()[full]
    if not p then return {} end
    local want = healer and "hps" or "dps"
    local out, other = {}, {}
    for i = #p.kills, 1, -1 do
        local k = p.kills[i]
        local row = { parse = k[6], boss = k[2], t = k[3], raid = k[1], metric = k[4], spec = k[5] }
        if k[4] == want then out[#out + 1] = row else other[#other + 1] = row end
    end
    if #out == 0 then out = other end
    local res = {}
    for i = 1, math.min(n or 16, #out) do res[i] = out[i] end
    return res
end

-- the average of the last 16 (the score's number) and how many kills it's from; nil when there are none
function W.Average(key, healer)
    local r = W.Recent(key, 16, healer)
    if #r == 0 then return nil, 0 end
    local sum = 0
    for _, x in ipairs(r) do sum = sum + x.parse end
    return sum / #r, #r
end

function W.Updated() return FT.WCLData and FT.WCLData.updated or nil end

-- the officer flag: a damage dealer averaging under W.FLAG_BELOW for their own spec over at least W.FLAG_KILLS logged
-- kills. Returns { avg, kills } or nil. Never in the score: a line for officers to look at, nothing more.
W.FLAG_KILLS, W.FLAG_BELOW = 8, 10
function W.Flag(key, role)
    if role == "tank" or role == "healer" then return nil end
    local r = W.Recent(key, 16, false)
    local n, sum = 0, 0
    for _, x in ipairs(r) do if x.metric == "dps" then n, sum = n + 1, sum + x.parse end end
    if n < W.FLAG_KILLS or sum / n >= W.FLAG_BELOW then return nil end
    return { avg = sum / n, kills = n }
end
