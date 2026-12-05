-- GHCLabs (Update 2): officers edit the BiS lists. A slot's edited list (and its enchant) sits on top of the
-- robot's (wowtbc.gg's) and goes to everyone; slots nobody edited keep updating from the robot. Everything that reads
-- the lists (the BiS tab, the loot score's BiS grade, Gear and enchants, the tooltips) sees the same merged list,
-- so what raiders see is what decides loot. An officer's older "make it the best" pick still counts (newest wins).
--   shared.bisEdit[spec|phase|slot] = { ts, by, ids = "id,id,..." (nil: back to the robot's), ench = name or nil,
--     enchSet = true when the enchant was edited, base = the robot's ids when it was edited (to see it changed since) }
--   "BL" ts, spec, phase, slot, ids, enchSet, ench, base   (GUILD; officers catch others up like the rest)
local ADDON, FT = ...
local L, Comm = FT.L, FT.Comm

local E = {}
FT.BiSEdit = E

local function DB()
    local s = FT.db and FT.db.shared
    if not s then return nil end
    s.bisEdit = s.bisEdit or {}
    return s.bisEdit
end
local function Key(spec, phase, slot) return spec .. "|" .. phase .. "|" .. slot end
local function Split(key) return key:match("^(.-)|(.-)|(.*)$") end
local function Ids(text)
    local out = {}
    for n in tostring(text or ""):gmatch("%d+") do out[#out + 1] = tonumber(n) end
    return out
end

-- the robot's own rows and enchant for a slot, kept the first time a slot is touched (so edits can be undone)
local orig, origEnch = {}, {}
local function Lists(spec, phase)
    local d = FT.BiSData
    if not (d and d.lists and d.lists[spec]) then return nil end
    d.lists[spec][phase] = d.lists[spec][phase] or {}
    return d.lists[spec][phase]
end
local function EnchTable(spec, phase)
    local d = FT.BiSData
    if not d then return nil end
    d.enchants = d.enchants or {}
    d.enchants[spec] = d.enchants[spec] or {}
    d.enchants[spec][phase] = d.enchants[spec][phase] or {}
    return d.enchants[spec][phase]
end
function E.Robot(spec, phase, slot)
    local key = Key(spec, phase, slot)
    if orig[key] ~= nil then return orig[key] or {} end
    local l = Lists(spec, phase)
    return l and l[slot] or {}
end
local function RobotIds(spec, phase, slot)
    local t = {}
    for _, e in ipairs(E.Robot(spec, phase, slot)) do t[#t + 1] = tostring(e[1]) end
    return table.concat(t, ",")
end
local function Remember(key, spec, phase, slot)
    if orig[key] == nil then
        local l = Lists(spec, phase)
        orig[key] = (l and l[slot]) or false
    end
    if origEnch[key] == nil then
        local et = EnchTable(spec, phase)
        origEnch[key] = (et and et[slot]) or false
    end
end

-- the slot's list as everyone sees it now
local function Build(key)
    local spec, phase, slot = Split(key)
    local l = Lists(spec, phase)
    if not l then return end
    Remember(key, spec, phase, slot)
    local robot = orig[key] or {}
    local delta = {}
    for _, e in ipairs(robot) do delta[e[1]] = e end
    local out
    local ed = DB() and DB()[key]
    local pick = FT.db and FT.db.shared.picks and FT.db.shared.picks[key]
    if ed and ed.ids and (not pick or (pick.ts or 0) <= ed.ts) then
        out = {}
        for i, id in ipairs(Ids(ed.ids)) do
            local r = delta[id]
            -- the officers' first is the best (no "behind the best" on it); robot rows keep their numbers
            out[#out + 1] = { id, i > 1 and r and r[2] or nil, r and r[3], true }
        end
    elseif pick and pick.id then
        out = { { pick.id, nil, delta[pick.id] and delta[pick.id][3], true } }
        for _, e in ipairs(robot) do if e[1] ~= pick.id then out[#out + 1] = e end end
    else
        out = robot
    end
    l[slot] = (out and #out > 0) and out or nil
    local et = EnchTable(spec, phase)
    if ed and ed.enchSet then
        et[slot] = (ed.ench and ed.ench ~= "") and { 0, ed.ench } or nil
    elseif origEnch[key] ~= nil then
        et[slot] = origEnch[key] or nil
    end
end

local function Refresh()
    if FT.Factors and FT.Factors.ClearLists then FT.Factors.ClearLists() end
    if FT.Factors and FT.Factors.ClearCredit then FT.Factors.ClearCredit() end
    FT.Fire("FT_SHARED_CHANGED", "picks")
end

-- everything edited (on login, and after the robot's lists load)
function E.ApplyAll()
    for key in pairs(DB() or {}) do pcall(Build, key) end
    for key in pairs(FT.db and FT.db.shared.picks or {}) do pcall(Build, key) end
    Refresh()
end
FT.On("PLAYER_LOGIN", function() pcall(E.ApplyAll) end)

-- an officer's picks (the old way) rebuild their slot too
FT.On("FT_SHARED_CHANGED", function(kind, key)
    if kind == "picks" and type(key) == "string" and key:find("|", 1, true) then pcall(Build, key); if FT.Factors and FT.Factors.ClearLists then FT.Factors.ClearLists() end end
end)

function E.Get(spec, phase, slot)
    local ed = DB() and DB()[Key(spec, phase, slot)]
    if not (ed and (ed.ids or ed.enchSet)) then return nil end
    return ed
end
-- the robot's list changed since the officers edited this slot
function E.RobotChanged(spec, phase, slot)
    local ed = E.Get(spec, phase, slot)
    return ed and ed.ids and ed.base and ed.base ~= RobotIds(spec, phase, slot) or false
end

local function Send(key, channel, target)
    local ed = DB()[key]
    if not ed then return end
    local spec, phase, slot = Split(key)
    Comm.Send(table.concat({ "BL", tostring(ed.ts), spec, phase, slot, ed.ids or "", ed.enchSet and "1" or "",
        (ed.ench or ""):gsub("[\t|]", " "), ed.base or "" }, "\t"), channel, target)
end

-- officers: a slot's whole list (ids, best first; nil = back to the robot's); ench: false = leave it, "" = none
function E.Set(spec, phase, slot, ids, ench)
    if not FT.Officers.IsMe() then return false end
    local key = Key(spec, phase, slot)
    local cur = DB()[key] or {}
    local ts = math.max(FT.Time(), (cur.ts or 0) + 1)
    local ed = { ts = ts, by = FT.Me(), ids = cur.ids, enchSet = cur.enchSet, ench = cur.ench, base = cur.base }
    if ids ~= false then
        if ids and #ids > 0 then
            local t = {}
            for _, id in ipairs(ids) do t[#t + 1] = tostring(id) end
            ed.ids, ed.base = table.concat(t, ","), RobotIds(spec, phase, slot)
        else
            ed.ids, ed.base = nil, nil
        end
    end
    if ench ~= false and ench ~= nil then ed.enchSet, ed.ench = true, ench end
    if ench == nil and ids == nil then ed.enchSet, ed.ench = nil, nil end
    DB()[key] = ed
    if ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = ts end
    Build(key)
    Send(key, "GUILD")
    Refresh()
    return true
end
-- the slot as the officers see it now (ids, best first)
function E.Current(spec, phase, slot)
    local l = Lists(spec, phase)
    local out = {}
    for _, e in ipairs(l and l[slot] or {}) do out[#out + 1] = e[1] end
    return out
end
-- back to the robot's list and enchant
function E.Reset(spec, phase, slot)
    if FT.db and FT.db.shared.picks and FT.db.shared.picks[Key(spec, phase, slot)] and FT.Share.SetPick then
        FT.Share.SetPick(spec, phase, slot, nil)
    end
    return E.Set(spec, phase, slot, nil, nil)
end

Comm.On("BL", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts = tonumber(f[2])
    if not (ts and f[5] and FT.PREP and FT.PREP.specs[f[3] or ""]) then return end
    local key = Key(f[3], f[4], f[5])
    local cur = DB()[key]
    if cur and (cur.ts or 0) >= ts then return end
    DB()[key] = { ts = ts, by = FT.Roster.Short(sender), ids = (f[6] or "") ~= "" and f[6] or nil, enchSet = f[7] == "1" or nil,
        ench = (f[8] or "") ~= "" and f[8] or nil, base = (f[9] or "") ~= "" and f[9] or nil }
    if ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = ts end
    Build(key)
    Refresh()
end)

local catchUp0 = FT.Share.CatchUp
function FT.Share.CatchUp(name, theirStamp)
    if catchUp0 then catchUp0(name, theirStamp) end
    if not FT.Officers.IsMe() then return end
    theirStamp = tonumber(theirStamp) or 0
    for key, ed in pairs(DB() or {}) do if (ed.ts or 0) > theirStamp then Send(key, "WHISPER", name) end end
end
