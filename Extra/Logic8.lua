-- GHCLabs: who a gold item is for, who's here, and the raid roster.
--   Classes: officers tag a gold item with the classes it's for (Hand of Ragnaros: warriors, paladins, shamans).
--   The role list stays the line; only raiders of those classes are candidates. The addon pre-ticks the classes
--   from the BiS lists (which specs list the item), else from the armour, else from the role.
--   Who's here: in a raid, a call only looks at the raiders in it. Two 10-man groups share the lists; each
--   group's officer calls its own loot (Team.Lead("raid") is per group already).
--   Gold moves as single steps: "Kragg to the bottom of Physical DPS" goes out on its own, so two groups moving
--   people on the same list at once don't overwrite each other.
--   The roster: officers put raiders in Group 1, Group 2 or the bench for a 10-man (one roster for a 20 or 40);
--   Suggest groups fills it (an officer, tanks and healers in each group; raiders who need the same drops split).
--   Everyone sees where they are.
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data
local Team, Lab, Share = FT.Team, FT.Lab, FT.Share

local function Me() return UnitName("player") end

---------------------------------------------------------------------------
-- Classes
---------------------------------------------------------------------------
local Classes = {}
FT.Classes = Classes
Classes.ALL = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local ORDER = {}
for i, c in ipairs(Classes.ALL) do ORDER[c] = i end

local ROLE_CLASSES = {
    tank = { WARRIOR = true, PALADIN = true, DRUID = true },
    phys = { WARRIOR = true, ROGUE = true, HUNTER = true, PALADIN = true, SHAMAN = true, DRUID = true },
    caster = { MAGE = true, WARLOCK = true, PRIEST = true, DRUID = true, SHAMAN = true },
    healer = { PRIEST = true, PALADIN = true, SHAMAN = true, DRUID = true },
}
-- armour: 1 cloth, 2 leather, 3 mail, 4 plate, 6 shields
local ARMOR = {
    [1] = { MAGE = true, WARLOCK = true, PRIEST = true },
    [2] = { ROGUE = true, DRUID = true },
    [3] = { HUNTER = true, SHAMAN = true },
    [4] = { WARRIOR = true, PALADIN = true },
    [6] = { WARRIOR = true, PALADIN = true, SHAMAN = true },
}
Classes.ARMOR_OF = { WARRIOR = 4, PALADIN = 4, HUNTER = 3, SHAMAN = 3, ROGUE = 2, DRUID = 2, PRIEST = 1, MAGE = 1, WARLOCK = 1 }

function Classes.Name(c)
    local n = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c]
    return n or (c and (c:sub(1, 1) .. c:sub(2):lower()) or "")
end

function Classes.Parse(s)
    if type(s) == "table" then return s end
    local out = {}
    for c in tostring(s or ""):gmatch("[A-Z]+") do if ORDER[c] then out[#out + 1] = c end end
    table.sort(out, function(a, b) return ORDER[a] < ORDER[b] end)
    return #out > 0 and out or nil
end

function Classes.Join(list)
    if type(list) == "string" then return list end
    local t = {}
    for _, c in ipairs(list or {}) do t[#t + 1] = c end
    table.sort(t, function(a, b) return (ORDER[a] or 99) < (ORDER[b] or 99) end)
    return table.concat(t, ",")
end

-- "Warrior, Paladin, Shaman"
function Classes.Words(list)
    local t = {}
    for _, c in ipairs(Classes.Parse(list) or {}) do t[#t + 1] = Classes.Name(c) end
    return table.concat(t, ", ")
end

-- class icons in a row
function Classes.Icons(list, size)
    local t = {}
    for _, c in ipairs(Classes.Parse(list) or {}) do t[#t + 1] = Lab.ClassIcon(c, size) end
    return table.concat(t, "")
end

-- which classes (and their specs' roles) list each item on their BiS lists
local bis
local function BiSIndex()
    if bis then return bis end
    bis = {}
    for slug, phases in pairs(FT.BiSData and FT.BiSData.lists or {}) do
        local class, role = Team.SpecClass(slug), Team.SpecRole(slug)
        if class then
            for _, slots in pairs(phases) do
                for _, g in pairs(slots) do
                    for _, e in ipairs(g) do
                        local id = e[1]
                        bis[id] = bis[id] or {}
                        bis[id][class] = bis[id][class] or {}
                        if role then bis[id][class][role] = true end
                    end
                end
            end
        end
    end
    return bis
end

local function Instant(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (f and id) then return nil end
    local ok, _, _, _, equip, _, classID, subID = pcall(f, id)
    if not ok then return nil end
    return equip, classID, subID
end

local function ToList(set)
    local out = {}
    for c in pairs(set or {}) do out[#out + 1] = c end
    table.sort(out, function(a, b) return ORDER[a] < ORDER[b] end)
    return #out > 0 and out or nil
end

-- the classes the addon would tick for an item (and a role list), nil when it can't tell
function Classes.Suggest(id, role)
    local b = BiSIndex()[id or 0]
    if b then
        local set, all = {}, {}
        for class, roles in pairs(b) do
            all[class] = true
            if not role or roles[role] then set[class] = true end
        end
        return ToList(next(set) and set or all)
    end
    local equip, classID, subID = Instant(id)
    local rc = role and ROLE_CLASSES[role]
    local armour = classID == 4 and ARMOR[subID or -1]
    if armour and equip ~= "INVTYPE_CLOAK" then
        local set = {}
        for c in pairs(armour) do if not rc or rc[c] then set[c] = true end end
        return ToList(next(set) and set or armour)
    end
    return rc and ToList(rc) or nil
end

-- the role list most specs that want it play on
function Classes.SuggestRole(id)
    local b = BiSIndex()[id or 0]
    local count, best, n = {}, nil, 0
    for _, roles in pairs(b or {}) do
        for r in pairs(roles) do
            count[r] = (count[r] or 0) + 1
            if count[r] > n then best, n = r, count[r] end
        end
    end
    if best then return best end
    local _, classID, subID = Instant(id)
    if classID == 4 and subID == 1 then return "caster" end
    return "phys"
end

-- the classes a gold item is for: the officers' tags (shared), the sample book's, else nil (anyone on its list)
function Classes.Of(id)
    if not id then return nil end
    local book = not D.live and FT.Sample.items[id]
    if book then
        if book.star ~= "GOLD" then return nil end
        if book.classes == nil then book.classes = Classes.Suggest(id, book.role) or false end
        return book.classes or nil
    end
    return Classes.Parse(Share.Classes(id))
end

function Classes.Fits(who, id)
    local list = Classes.Of(id)
    if not list then return true end
    local p = D.players[who]
    local class = p and p.class
    if not class then return true end
    for _, c in ipairs(list) do if c == class then return true end end
    return false
end

---------------------------------------------------------------------------
-- Who's here: in a raid, only its raiders are candidates (the test mode sets its own group)
---------------------------------------------------------------------------
local Here = {}
FT.Here = Here
local cache, cacheAt = nil, 0

local function Group()
    if GetTime() - cacheAt < 2 and cache then return cache end
    cache, cacheAt = {}, GetTime()
    for _, n in ipairs(FT.Loot.GroupNames()) do cache[n] = true end
    return cache
end

function Here.Filtering()
    if Here.test then return true end
    return D.live and IsInRaid and IsInRaid() or false
end

function Here.Is(name)
    if Here.test then return Here.test[name] == true end
    if not (D.live and IsInRaid and IsInRaid()) then return true end
    return Group()[name] == true
end

-- a raider can be called for an item: here, and of a class it's for
function Lab.Eligible(who, id) return Here.Is(who) and Classes.Fits(who, id) end

---------------------------------------------------------------------------
-- Gold moves as single steps: O ts role name
---------------------------------------------------------------------------
local function Ops() return FT.db.shared.ops end

local function ApplyOp(op)
    local l = FT.db.shared.lists[op.role]
    if not (l and l.names) then return false end
    local out, had = {}, false
    for _, n in ipairs(l.names) do if n == op.name then had = true else out[#out + 1] = n end end
    if not had then return false end
    out[#out + 1] = op.name
    l.names = out
    return true
end

local function Remember(op)
    local ops = Ops()
    for _, o in ipairs(ops) do if o.ts == op.ts and o.name == op.name then return false end end
    ops[#ops + 1] = op
    table.sort(ops, function(a, b) return a.ts < b.ts end)
    while #ops > 40 or (ops[1] and time() - ops[1].ts > 2 * 86400) do table.remove(ops, 1) end
    return true
end

-- the lead's copy: a gold winner to the bottom of their list
function Team.Bottom(name, role)
    if not Team.Place(name, role, 999) then return false end
    local op = { ts = time(), role = role, name = name, by = Me() }
    Remember(op)
    Comm.Send(table.concat({ "O", tostring(op.ts), role, name }, "\t"), "GUILD")
    return true
end

Comm.On("O", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts, role, name = tonumber(f[2]), f[3], f[4]
    if not (ts and role and name and name ~= "") then return end
    local op = { ts = ts, role = role, name = name, by = FT.Roster.Short(sender) }
    if Remember(op) and ApplyOp(op) then Team.Dirty() end
end)

-- a whole list arrived: moves it didn't know about yet (newer than it, or another officer's from the last
-- quarter hour) are put back on top of it
function Team.AfterList(role, ts, by)
    local again = false
    for _, op in ipairs(Ops()) do
        if op.role == role and (op.ts > ts or (op.by ~= by and op.ts >= ts - 900 and time() - op.ts < 3600)) then
            if ApplyOp(op) then again = true end
        end
    end
    if again then Team.Dirty() end
end

---------------------------------------------------------------------------
-- The roster: shared.roster = { ts, by, size, g = { [name] = 1 | 2 | 0 (bench) } }
---------------------------------------------------------------------------
local R = {}
FT.RaidRoster = R
local SAMPLE_OFFICERS = { Brakk = true, Mendi = true }
local sample

function R.IsOfficer(name)
    if not D.live then return SAMPLE_OFFICERS[name] == true end
    return FT.Officers.Is(name)
end

-- the raid's size: the next raid's (10, 20 or 40); the sample raid is a 10
function R.Size()
    if not D.live then return 10 end
    local r = FT.db.shared.roster
    local _, _, size = Share.NextRaid()
    return tonumber(size) or (r and r.size) or 10
end
function R.Groups(size) return (size or R.Size()) <= 10 and 2 or 1 end

-- everyone the roster is made from: everyone on a list
function R.Pool()
    local out, seen = {}, {}
    for _, role in ipairs(Team.ROLES) do
        for _, n in ipairs(D.lists[role] or {}) do
            if not seen[n] then seen[n] = true; out[#out + 1] = n end
        end
    end
    return out
end

local function RoleOf(name)
    for _, role in ipairs(Team.ROLES) do
        for _, n in ipairs(D.lists[role] or {}) do if n == name then return role end end
    end
    return D.players[name] and D.players[name].role
end
R.RoleOf = RoleOf

-- two raiders who need the same drops: same class and role most, same armour and role a little
local function Clash(a, b)
    local pa, pb = D.players[a] or {}, D.players[b] or {}
    if RoleOf(a) ~= RoleOf(b) then return 0 end
    if pa.class and pa.class == pb.class then return 3 end
    if pa.class and pb.class and Classes.ARMOR_OF[pa.class] == Classes.ARMOR_OF[pb.class] then return 1 end
    return 0
end

-- groups: { [name] = 1 | 2 | 0 }
function R.Suggest(size)
    size = size or R.Size()
    local n = R.Groups(size)
    local cap = n == 2 and 10 or size
    local needT = size <= 10 and 2 or (size <= 20 and 3 or 5)
    local needH = size <= 10 and 3 or (size <= 20 and 5 or 10)
    local pool = R.Pool()
    local score = {}
    for _, name in ipairs(pool) do score[name] = FT.Memory.Standing(name).score end
    table.sort(pool, function(a, b) if score[a] ~= score[b] then return score[a] > score[b] end return a < b end)
    local g, members, counts = {}, {}, {}
    for k = 1, n do members[k] = {}; counts[k] = { tank = 0, healer = 0 } end
    local function Put(name, k)
        g[name] = k
        members[k][#members[k] + 1] = name
        local role = RoleOf(name)
        if role == "tank" or role == "healer" then counts[k][role] = counts[k][role] + 1 end
    end
    local function Room(k) return #members[k] < cap end
    local function ClashIn(name, k)
        local c = 0
        for _, m in ipairs(members[k]) do c = c + Clash(name, m) end
        return c
    end
    local function Best(name, filter)
        local best, bestV
        for k = 1, n do
            if Room(k) and (not filter or filter(k)) then
                local v = ClashIn(name, k) * 10 + #members[k]
                if not bestV or v < bestV then best, bestV = k, v end
            end
        end
        return best
    end
    -- an officer in each group first
    local k = 1
    for _, name in ipairs(pool) do
        if not g[name] and R.IsOfficer(name) and k <= n then Put(name, k); k = k + 1 end
    end
    -- then tanks and healers, spread evenly
    for _, role in ipairs({ "tank", "healer" }) do
        local need = role == "tank" and needT or needH
        for _, name in ipairs(pool) do
            if not g[name] and RoleOf(name) == role then
                local to = Best(name, function(x) return counts[x][role] < need end)
                if to then Put(name, to) end
            end
        end
    end
    -- then damage, by standing, wherever they clash least with who's there
    for _, name in ipairs(pool) do
        local role = RoleOf(name)
        if not g[name] and role ~= "tank" and role ~= "healer" then
            local to = Best(name)
            if to then Put(name, to) end
        end
    end
    for _, name in ipairs(pool) do if not g[name] then g[name] = 0 end end
    return g
end

local function SampleRoster()
    if not sample then sample = { ts = 0, size = 10, g = R.Suggest(10), sample = true } end
    return sample
end
function R.ResetSample() sample = nil end

-- the roster in the view: live (shared) or the sample raid's
function R.Get()
    if not D.live then return SampleRoster() end
    return FT.db.shared.roster
end

-- where a raider is: 1, 2, 0 (bench), or nil (no roster, or not on it)
function R.Where(name)
    local r = R.Get()
    return r and r.g and r.g[name]
end

-- the names in a group (0 = bench), by role then name
function R.Members(k)
    local r = R.Get()
    local out = {}
    for name, x in pairs(r and r.g or {}) do if x == k then out[#out + 1] = name end end
    local rank = { tank = 1, healer = 2, phys = 3, caster = 4 }
    table.sort(out, function(a, b)
        local ra, rb = rank[RoleOf(a) or ""] or 9, rank[RoleOf(b) or ""] or 9
        if ra ~= rb then return ra < rb end
        return a < b
    end)
    return out
end

-- "2 tanks · 3 healers · 5 damage"
function R.Mix(k)
    local t, h, d = 0, 0, 0
    for _, n in ipairs(R.Members(k)) do
        local role = RoleOf(n)
        if role == "tank" then t = t + 1 elseif role == "healer" then h = h + 1 else d = d + 1 end
    end
    return string.format(L["%d tanks · %d healers · %d damage"], t, h, d)
end

-- the officers in a group
function R.Leads(k)
    local out = {}
    for _, n in ipairs(R.Members(k)) do if R.IsOfficer(n) then out[#out + 1] = n end end
    return out
end

-- sending: G ts size part count name:k,name:k (in parts)
local function Parts(items)
    local parts, cur, len = {}, {}, 0
    for _, v in ipairs(items) do
        if len + #v + 1 > 180 and #cur > 0 then parts[#parts + 1] = cur; cur, len = {}, 0 end
        cur[#cur + 1] = v
        len = len + #v + 1
    end
    if #cur > 0 or #parts == 0 then parts[#parts + 1] = cur end
    return parts
end

local function SendRoster(channel, target)
    local r = FT.db.shared.roster
    if not r then return end
    local items = {}
    for name, k in pairs(r.g or {}) do items[#items + 1] = name .. ":" .. k end
    table.sort(items)
    local parts = Parts(items)
    for i, part in ipairs(parts) do
        Comm.Send(table.concat({ "G", tostring(r.ts), tostring(r.size or 10), tostring(i), tostring(#parts), table.concat(part, ",") }, "\t"), channel, target)
    end
end

local sendSoon
local function Save(g, size)
    if not D.live then
        local s = SampleRoster()
        s.g, s.size = g, size or s.size
        FT.Fire("FT_ROSTER_SET")
        return true
    end
    if not FT.Officers.IsMe() then return false end
    local cur = FT.db.shared.roster
    local ts = math.max(time(), (cur and cur.ts or 0) + 1)
    FT.db.shared.roster = { ts = ts, by = Me(), size = size or R.Size(), g = g }
    if ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = ts end
    if not sendSoon then
        sendSoon = true
        C_Timer.After(2, function() sendSoon = false; SendRoster("GUILD") end)
    end
    FT.Fire("FT_ROSTER_SET")
    return true
end

-- an officer puts one raider somewhere (k = 1, 2 or 0; nil takes them off the roster)
function R.Set(name, k)
    local r = R.Get()
    local g = {}
    for n, x in pairs(r and r.g or {}) do g[n] = x end
    g[name] = k
    return Save(g, r and r.size)
end
function R.SetAll(g, size) return Save(g, size) end
function R.Clear() return Save({}, R.Size()) end

local pendingG = {}
Comm.On("G", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts, size, part, count = tonumber(f[2]), tonumber(f[3]), tonumber(f[4]), tonumber(f[5])
    if not (ts and part and count) then return end
    local cur = FT.db.shared.roster
    if cur and cur.ts >= ts then return end
    local p = pendingG
    if p.ts ~= ts then pendingG = { ts = ts, got = {}, n = 0 }; p = pendingG end
    if not p.got[part] then
        p.got[part] = f[6] or ""
        p.n = p.n + 1
    end
    if p.n < count then return end
    local g = {}
    for i = 1, count do
        for name, k in (p.got[i] or ""):gmatch("([^:,]+):(%d)") do g[name] = tonumber(k) end
    end
    pendingG = {}
    FT.db.shared.roster = { ts = ts, by = FT.Roster.Short(sender), size = size or 10, g = g }
    if ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = ts end
    FT.Fire("FT_ROSTER_SET")
end)

local catchMore = Team.CatchUpMore
function Team.CatchUpMore(name, theirStamp)
    if catchMore then catchMore(name, theirStamp) end
    local r = FT.db.shared.roster
    if r and r.ts > theirStamp then SendRoster("WHISPER", name) end
end

-- your line for Home: "Group 2 · with Sarge", "On the bench", "Not on the roster yet" (nil: there's no roster)
function R.MyLine(name)
    name = name or D.me
    local r = R.Get()
    if not (r and r.g and next(r.g)) then return nil end
    local k = r.g[name]
    if k == nil then return L["Not on the roster yet"] end
    if k == 0 then return L["On the bench this time"] end
    local leads = {}
    for _, n in ipairs(R.Leads(k)) do if n ~= name then leads[#leads + 1] = n end end
    local where = R.Groups(r.size) == 2 and string.format(L["Group %d"], k) or L["On the roster"]
    return where .. (#leads > 0 and ("  ·  " .. string.format(L["with %s"], table.concat(leads, ", "))) or "")
end

FT.On("FT_ROSTER_SET", function() Team.Dirty() end)
FT.On("FT_VIEW_CHANGED", function() if D.live then sample = nil end end)
