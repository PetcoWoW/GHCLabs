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
local bis, bisSpecs = nil, {}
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
                        bisSpecs[id] = bisSpecs[id] or {}
                        bisSpecs[id][slug] = true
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

-- the specs of some classes, in the BiS data's order: { { slug, class, name } }
function Classes.SpecsOfClasses(list)
    local want, out = {}, {}
    for _, c in ipairs(Classes.Parse(list) or {}) do want[c] = true end
    for _, sp in ipairs(FT.BiSData and FT.BiSData.specs or {}) do if want[sp[2]] then out[#out + 1] = sp end end
    return out
end
-- the specs the addon would tick: those whose pre-raid BiS lists name the item, else every spec of its classes
function Classes.SuggestSpecs(id, classes)
    BiSIndex()
    local out, any = {}, false
    for _, sp in ipairs(Classes.SpecsOfClasses(classes)) do
        if bisSpecs[id] and bisSpecs[id][sp[1]] then out[#out + 1] = sp[1]; any = true end
    end
    if any then return out end
    for _, sp in ipairs(Classes.SpecsOfClasses(classes)) do out[#out + 1] = sp[1] end
    return out
end
function Classes.SpecsOf(id)
    if not id or (not D.live and FT.Sample.items[id]) then return nil end
    local s = Share.Specs(id)
    if not s then return nil end
    local out = {}
    for x in s:gmatch("[^,]+") do out[x] = true end
    return out
end

function Classes.Fits(who, id)
    local specs = Classes.SpecsOf(id)
    local p0 = D.players[who]
    if specs and p0 and p0.slug and not specs[p0.slug] then return false end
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
-- Rosters, one per raid (v1.1): shared.rosters[raid] = { ts, by, g = { [name] = 1 | 2 | 0 (bench) } }.
-- Barrow Deeps (10) has two groups; Hyjal Summit (20) and Onyxia (40, with pugs) one each.
---------------------------------------------------------------------------
local R = {}
FT.RaidRoster = R
local SAMPLE_OFFICERS = { Brakk = true, Mendi = true }
local samples = {}

function R.IsOfficer(name)
    if not D.live then return SAMPLE_OFFICERS[name] == true end
    return FT.Officers.Is(name)
end

-- the raid a page shows: picked on the page, else the next raid's, else Barrow Deeps
function R.NextKey()
    local _, raid = Share.NextRaid()
    return (raid and Team.RaidKey(raid)) or "bd"
end
function R.Key() return R.key or R.NextKey() end
function R.Size(key)
    local info = FT.Sample.raidInfo[key or R.Key()]
    return info and info.size or 10
end
function R.Groups(key) return R.Size(key) <= 10 and 2 or 1 end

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

-- the raid-wide buffs a raider brings (Forever: one of each covers the whole raid; two shamans for both air totems)
local function Brings(name)
    local p = D.players[name] or {}
    local c, slug = p.class, p.slug or ""
    local out = {}
    if c == "PALADIN" then out[#out + 1] = "kings" end
    if c == "PRIEST" then out[#out + 1] = "fort" end
    if c == "MAGE" then out[#out + 1] = "int" end
    if c == "WARRIOR" then out[#out + 1] = "shout" end
    if c == "DRUID" then out[#out + 1] = "wild" end
    if c == "SHAMAN" then out[#out + 1] = "totems" end
    if slug == "marksmanship-hunter" then out[#out + 1] = "trueshot" end
    if slug == "balance-druid" then out[#out + 1] = "moonkin" end
    if slug:find("feral") then out[#out + 1] = "pack" end
    return out
end
R.BUFFS = { { "kings", L["Kings"] }, { "fort", L["Fortitude"] }, { "int", L["Arcane Brilliance"] }, { "wild", L["Gift of the Wild"] },
    { "shout", L["Battle Shout"] }, { "totems", L["2 shamans"], 2 }, { "trueshot", L["Trueshot Aura"] },
    { "moonkin", L["Moonkin Aura"] }, { "pack", L["Leader of the Pack"] } }

-- the buffs a group is missing ("Moonkin Aura, Trueshot Aura")
function R.Missing(members)
    local have = {}
    for _, n in ipairs(members) do for _, b in ipairs(Brings(n)) do have[b] = (have[b] or 0) + 1 end end
    local out = {}
    for _, b in ipairs(R.BUFFS) do if (have[b[1]] or 0) < (b[3] or 1) then out[#out + 1] = b[2] end end
    return out
end

-- two raiders who need the same drops: same class and role most, same armour and role a little
local function Clash(a, b)
    local pa, pb = D.players[a] or {}, D.players[b] or {}
    if RoleOf(a) ~= RoleOf(b) then return 0 end
    if pa.class and pa.class == pb.class then return 3 end
    if pa.class and pb.class and Classes.ARMOR_OF[pa.class] == Classes.ARMOR_OF[pb.class] then return 1 end
    return 0
end

function R.Suggest(key)
    key = key or R.Key()
    local size, n = R.Size(key), R.Groups(key)
    local cap = n == 2 and 10 or size
    local needT = size <= 10 and 2 or (size <= 20 and 3 or 5)
    local needH = size <= 10 and 3 or (size <= 20 and 5 or 10)
    local pool = R.Pool()
    local score = {}
    for _, name in ipairs(pool) do score[name] = FT.Memory.Standing(name).score end
    table.sort(pool, function(a, b) if score[a] ~= score[b] then return score[a] > score[b] end return a < b end)
    local g, members, counts, have = {}, {}, {}, {}
    for k = 1, n do members[k] = {}; counts[k] = { tank = 0, healer = 0 }; have[k] = {} end
    local function Put(name, k)
        g[name] = k
        members[k][#members[k] + 1] = name
        local role = RoleOf(name)
        if role == "tank" or role == "healer" then counts[k][role] = counts[k][role] + 1 end
        for _, b in ipairs(Brings(name)) do have[k][b] = (have[k][b] or 0) + 1 end
    end
    local function Room(k) return #members[k] < cap end
    local function Value(name, k)
        local c = 0
        for _, m in ipairs(members[k]) do c = c + Clash(name, m) end
        local v = c * 10 + #members[k]
        -- a buff this group still lacks: put them here
        for _, b in ipairs(Brings(name)) do
            local need = (b == "totems") and 2 or 1
            if (have[k][b] or 0) < need then v = v - 15 end
        end
        return v
    end
    local function Best(name, filter)
        local best, bestV
        for k = 1, n do
            if Room(k) and (not filter or filter(k)) then
                local v = Value(name, k)
                if not bestV or v < bestV then best, bestV = k, v end
            end
        end
        return best
    end
    local k = 1
    for _, name in ipairs(pool) do
        if not g[name] and R.IsOfficer(name) and k <= n then Put(name, k); k = k + 1 end
    end
    for _, role in ipairs({ "tank", "healer" }) do
        local need = role == "tank" and needT or needH
        for _, name in ipairs(pool) do
            if not g[name] and RoleOf(name) == role then
                local to = Best(name, function(x) return counts[x][role] < need end)
                if to then Put(name, to) end
            end
        end
    end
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

local function Rosters()
    FT.db.shared.rosters = FT.db.shared.rosters or {}
    return FT.db.shared.rosters
end

function R.Get(key)
    key = key or R.Key()
    if not D.live then
        if not samples[key] then samples[key] = { ts = 0, g = R.Suggest(key), sample = true } end
        return samples[key]
    end
    return Rosters()[key]
end
function R.ResetSample() samples = {} end

function R.Where(name, key)
    local r = R.Get(key)
    return r and r.g and r.g[name]
end

function R.Members(k, key)
    local r = R.Get(key)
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

function R.Mix(k, key)
    local t, h, d = 0, 0, 0
    for _, n in ipairs(R.Members(k, key)) do
        local role = RoleOf(n)
        if role == "tank" then t = t + 1 elseif role == "healer" then h = h + 1 else d = d + 1 end
    end
    return string.format(L["%d tanks · %d healers · %d damage"], t, h, d)
end

function R.Leads(k, key)
    local out = {}
    for _, n in ipairs(R.Members(k, key)) do if R.IsOfficer(n) then out[#out + 1] = n end end
    return out
end

local function Parts(items)
    local parts, cur, len = {}, {}, 0
    for _, v in ipairs(items) do
        if len + #v + 1 > 170 and #cur > 0 then parts[#parts + 1] = cur; cur, len = {}, 0 end
        cur[#cur + 1] = v
        len = len + #v + 1
    end
    if #cur > 0 or #parts == 0 then parts[#parts + 1] = cur end
    return parts
end

-- G ts size part count raid name:k,name:k
local function SendRoster(key, channel, target)
    local r = Rosters()[key]
    if not r then return end
    local items = {}
    for name, k in pairs(r.g or {}) do items[#items + 1] = name .. ":" .. k end
    table.sort(items)
    local parts = Parts(items)
    for i, part in ipairs(parts) do
        Comm.Send(table.concat({ "G", tostring(r.ts), tostring(R.Size(key)), tostring(i), tostring(#parts), key, table.concat(part, ",") }, "\t"), channel, target)
    end
end

local sendSoon = {}
local function Save(g, key)
    key = key or R.Key()
    if not D.live then
        local s = R.Get(key)
        s.g = g
        FT.Fire("FT_ROSTER_SET")
        return true
    end
    if not FT.Officers.IsMe() then return false end
    local cur = Rosters()[key]
    local ts = math.max(time(), (cur and cur.ts or 0) + 1)
    Rosters()[key] = { ts = ts, by = Me(), g = g }
    if ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = ts end
    if not sendSoon[key] then
        sendSoon[key] = true
        C_Timer.After(2, function() sendSoon[key] = nil; SendRoster(key, "GUILD") end)
    end
    FT.Fire("FT_ROSTER_SET")
    return true
end

function R.Set(name, k, key)
    local r = R.Get(key)
    local g = {}
    for n, x in pairs(r and r.g or {}) do g[n] = x end
    g[name] = k
    return Save(g, key)
end
function R.SetAll(g, key) return Save(g, key) end
function R.Clear(key) return Save({}, key) end

local pendingG = {}
Comm.On("G", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts, part, count = tonumber(f[2]), tonumber(f[4]), tonumber(f[5])
    if not (ts and part and count) then return end
    -- v1.0 sent no raid: its names sit where the raid is now
    local key, list = f[6], f[7]
    if key and key:find(":") then key, list = "bd", f[6] end
    key = key or "bd"
    local cur = Rosters()[key]
    if cur and cur.ts >= ts then return end
    local p = pendingG[key]
    if not p or p.ts ~= ts then p = { ts = ts, got = {}, n = 0 }; pendingG[key] = p end
    if not p.got[part] then p.got[part] = list or ""; p.n = p.n + 1 end
    if p.n < count then return end
    local g = {}
    for i = 1, count do for name, k in (p.got[i] or ""):gmatch("([^:,]+):(%d)") do g[name] = tonumber(k) end end
    pendingG[key] = nil
    Rosters()[key] = { ts = ts, by = FT.Roster.Short(sender), g = g }
    if ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = ts end
    FT.Fire("FT_ROSTER_SET")
end)

-- raid roles officers hand out: enchanter, skinner, gatherer, crafter. shared.roles[name] = { ts, r = "a,b" }
R.ROLES = { { "enchanter", L["Enchanter"] }, { "skinner", L["Skinner"] }, { "gatherer", L["Gatherer"] }, { "crafter", L["Crafter"] } }
local sampleRoles = { Hexxa = { enchanter = true }, Gutsnare = { skinner = true }, Bloomz = { gatherer = true }, Brakk = { crafter = true } }
local function RolesDB() FT.db.shared.roles = FT.db.shared.roles or {}; return FT.db.shared.roles end
function R.Roles(name)
    if not D.live then return sampleRoles[name] or {} end
    local e = RolesDB()[name]
    local out = {}
    for r in tostring(e and e.r or ""):gmatch("[^,]+") do out[r] = true end
    return out
end
function R.RoleWords(name)
    local t = {}
    for _, r in ipairs(R.ROLES) do if R.Roles(name)[r[1]] then t[#t + 1] = r[2] end end
    return table.concat(t, ", ")
end
-- who has a role (the first one: the raid's enchanter)
function R.WhoIs(role)
    if not FT.Feature("raidRoles") then return nil end
    for _, n in ipairs(R.Pool()) do if R.Roles(n)[role] and FT.Here.Is(n) then return n end end
    for _, n in ipairs(R.Pool()) do if R.Roles(n)[role] then return n end end
end
function R.SetRole(name, role, on)
    if not D.live then
        sampleRoles[name] = sampleRoles[name] or {}
        sampleRoles[name][role] = on or nil
        FT.Fire("FT_ROSTER_SET")
        return true
    end
    if not FT.Officers.IsMe() then return false end
    local cur = R.Roles(name)
    cur[role] = on or nil
    local t = {}
    for r in pairs(cur) do t[#t + 1] = r end
    table.sort(t)
    local old = RolesDB()[name]
    local ts = math.max(time(), (old and old.ts or 0) + 1)
    RolesDB()[name] = { ts = ts, r = table.concat(t, ",") }
    if ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = ts end
    Comm.Send(table.concat({ "E", tostring(ts), name, RolesDB()[name].r }, "\t"), "GUILD")
    FT.Fire("FT_ROSTER_SET")
    return true
end
Comm.On("E", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts, name = tonumber(f[2]), f[3]
    if not (ts and name) then return end
    local cur = RolesDB()[name]
    if cur and cur.ts >= ts then return end
    RolesDB()[name] = { ts = ts, r = f[4] or "" }
    FT.Fire("FT_ROSTER_SET")
end)

local catchMore = Team.CatchUpMore
function Team.CatchUpMore(name, theirStamp)
    if catchMore then catchMore(name, theirStamp) end
    for key, r in pairs(Rosters()) do if r.ts > theirStamp then SendRoster(key, "WHISPER", name) end end
    for n, e in pairs(RolesDB()) do if e.ts > theirStamp then Comm.Send(table.concat({ "E", tostring(e.ts), n, e.r }, "\t"), "WHISPER", name) end end
end

-- your line for Home: "Group 2 · with Sarge", "On the bench", "Not on the roster yet" (nil: no roster)
function R.MyLine(name, key)
    name, key = name or D.me, key or R.NextKey()
    local r = R.Get(key)
    if not (r and r.g and next(r.g)) then return nil end
    local k = r.g[name]
    if k == nil then return L["Not on the roster yet"] end
    if k == 0 then return L["On the bench this time"] end
    local leads = {}
    for _, n in ipairs(R.Leads(k, key)) do if n ~= name then leads[#leads + 1] = n end end
    local where = R.Groups(key) == 2 and string.format(L["Group %d"], k) or L["In the raid"]
    return where .. (#leads > 0 and ("  ·  " .. string.format(L["with %s"], table.concat(leads, ", "))) or "")
end

FT.On("FT_ROSTER_SET", function() Team.Dirty() end)
FT.On("FT_VIEW_CHANGED", function() if D.live then samples = {} end end)

---------------------------------------------------------------------------
-- Raid modes: Core (the star system) or Open (pug raids: track everything, no loot calls, soft reserves instead).
-- Open by itself when someone outside the guild is in the raid; officers can force either on the Officer tab.
---------------------------------------------------------------------------
local Modes = {}
FT.Modes = Modes
local cacheOpen, openAt, told = nil, 0, false
function Modes.Open()
    if FT.Test and FT.Test.on then return Modes.testOpen == true end
    local force = FT.S and FT.S.raidMode
    if force == "core" then return false end
    if force == "open" then return true end
    if not (IsInRaid and IsInRaid()) then return false end
    if GetTime() - openAt < 5 and cacheOpen ~= nil then return cacheOpen end
    openAt = GetTime()
    cacheOpen = false
    for _, n in ipairs(FT.Loot.GroupNames()) do
        if not FT.Officers.InGuild(n) then cacheOpen = true break end
    end
    if cacheOpen and not told and FT.Officers.IsMe() then
        told = true
        FT.Print(L["players from outside the guild are in this raid: GHCLabs is in Open mode (tracking only, soft reserves, no gold calls)."])
    end
    return cacheOpen
end
FT.On("GROUP_ROSTER_UPDATE", function() openAt = 0 end)
---------------------------------------------------------------------------
-- The advisor's brain (v1.1): the list's rotation first, then the layers.
--   Only the top 3 eligible raiders on the list are in line (nobody jumps from #8); the higher one starts ahead.
--   Inside those three: how big an upgrade (stats learned from the spec's own pre-raid BiS items, hit under the
--   cap counts more), what they've won lately, and how they play (parses judged against their gear).
--   It explains in plain words; it asks officers when a house rule keeps costing one group.
---------------------------------------------------------------------------
local Advisor = FT.Advisor

-- stat weights a spec's pre-raid BiS items carry (read from the game; nil until enough items are cached)
local learned, learnedTried = {}, {}
local STATS = { "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_INTELLECT_SHORT",
    "ITEM_MOD_SPIRIT_SHORT", "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_RANGED_ATTACK_POWER_SHORT", "ITEM_MOD_CRIT_RATING_SHORT",
    "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HASTE_RATING_SHORT", "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_HEALING_DONE_SHORT",
    "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", "ITEM_MOD_DODGE_RATING_SHORT", "ITEM_MOD_PARRY_RATING_SHORT", "ITEM_MOD_MANA_REGENERATION_SHORT" }
function Advisor.Learned(slug)
    if not slug then return nil end
    if learned[slug] ~= nil then return learned[slug] or nil end
    if learnedTried[slug] and GetTime() - learnedTried[slug] < 60 then return nil end
    learnedTried[slug] = GetTime()
    local lists = FT.BiSData and FT.BiSData.lists[slug]
    local ph = lists and lists[FT.BiSData.phases[1]]
    local f = (C_Item and C_Item.GetItemStats) or GetItemStats
    if not (ph and f) then learned[slug] = false return nil end
    local sum, n = {}, 0
    for _, g in pairs(ph) do
        local id = g[1] and g[1][1]
        local ok, st = pcall(f, "item:" .. tostring(id))
        if ok and type(st) == "table" and next(st) then
            n = n + 1
            for _, k in ipairs(STATS) do if type(st[k]) == "number" then sum[k] = (sum[k] or 0) + st[k] end end
        end
    end
    if n < 5 then return nil end
    local max = 0
    for _, v in pairs(sum) do if v > max then max = v end end
    if max <= 0 then learned[slug] = false return nil end
    local w = {}
    for k, v in pairs(sum) do w[k] = v / max end
    learned[slug] = w
    if Advisor.ResetWeightsCache then Advisor.ResetWeightsCache() end
    return w
end

-- the hit a raider needs against a raid boss (Forever: 8% melee and ranged, 17% spells) and what they have
local CASTER = { caster = true, healer = true }
function Advisor.HitCap(who)
    local role = R.RoleOf(who)
    return (role == "caster") and 17 or 8
end
local function HitOf(who)
    local g = Advisor.Gear(who)
    return g and g.hit
end
local function ItemHasHit(id)
    local f = (C_Item and C_Item.GetItemStats) or GetItemStats
    local ok, st = pcall(f or function() end, "item:" .. tostring(id))
    return ok and type(st) == "table" and (st.ITEM_MOD_HIT_RATING_SHORT or st.ITEM_MOD_HIT_SPELL_RATING_SHORT) and true or false
end
local function ItemHasSpell(id)
    local f = (C_Item and C_Item.GetItemStats) or GetItemStats
    local ok, st = pcall(f or function() end, "item:" .. tostring(id))
    return ok and type(st) == "table" and (st.ITEM_MOD_SPELL_POWER_SHORT or st.ITEM_MOD_SPELL_DAMAGE_DONE_SHORT) and true or false
end

-- an average item level of what they wear (to judge parses against gear)
local lvlCache = {}
local function GearLevel(who)
    local g = Advisor.Gear(who)
    if not g then return nil end
    local key = who .. ":" .. tostring(g.ts or 0)
    if lvlCache[key] ~= nil then return lvlCache[key] or nil end
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local sum, n = 0, 0
    for _, id in pairs(g.slots or {}) do
        local ok, _, _, _, lvl = pcall(f, id)
        if ok and tonumber(lvl) then sum, n = sum + lvl, n + 1 end
    end
    lvlCache[key] = n >= 5 and (sum / n) or false
    return lvlCache[key] or nil
end

-- what they've won in the last three weeks (gold counts double)
local function RecentWins(who)
    local n = 0
    for _, d in ipairs(FT.Loot.Drops()) do
        if d.winner == who and time() - (d.time or 0) < 21 * 86400 then
            n = n + ((FT.Share.Star(d.itemID) == "GOLD") and 2 or 1)
        end
    end
    return n
end

---------------------------------------------------------------------------
-- The advisor's recipe (v1.2): one fixed recipe for every purple, so officers only click to overrule it.
--   1. Who can use it: the item's own stats say which lines (spell power: casters, tanks first; healing: healers;
--      strength / agility / attack power: physical and tanks; defense: tanks), then class and armour.
--   2. Who it's an upgrade for: against what they wear in that slot now, with their spec's weights; hit counts
--      extra under the cap. Not an upgrade: out. Under the attendance minimum: out for tonight.
--   3. Only the top 3 in line are in play (nobody jumps from #8).
--   4. The biggest upgrade of those wins; two within a few points roll off.
--   5. An item it can't read (a token, a trinket that's only an effect): the front of the line.
-- Everything older (stars, wishlists, standing, parses, recent wins) stays in the code, unused.
---------------------------------------------------------------------------
local statsCache = {}
local function Stats(id)
    if statsCache[id] ~= nil then return statsCache[id] or nil end
    local f = (C_Item and C_Item.GetItemStats) or GetItemStats
    local ok, st = pcall(f or function() end, "item:" .. tostring(id))
    if ok and type(st) == "table" and next(st) then statsCache[id] = st return st end
    return nil -- not cached yet: ask again next time
end
function Advisor.ClearStats() statsCache = {} end

local function Has(st, ...)
    for _, k in ipairs({ ... }) do if (tonumber(st[k]) or 0) > 0 then return true end end
    return false
end

local function SHash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
    return h
end

-- the lines an item is for, from its stats ({ caster = true, tank = true }); nil = it can't tell
-- (the sample raid and test mode: the sample book says whose line an item is for)
function Advisor.RolesFor(id)
    if not D.live then
        local it = D.items[id] or (FT.Sample and FT.Sample.items[id])
        if it and it.role then return { [it.role] = true } end
    end
    local st = Stats(id)
    if not st then return nil end
    local r = {}
    local spell = Has(st, "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT")
    local heal = Has(st, "ITEM_MOD_SPELL_HEALING_DONE_SHORT")
    if spell then r.caster = true; if FT.Feature("tankFirst") then r.tank = true end end
    if heal or (spell and Has(st, "ITEM_MOD_SPELL_POWER_SHORT")) then r.healer = true end
    if not spell and not heal and Has(st, "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_SPIRIT_SHORT", "ITEM_MOD_MANA_REGENERATION_SHORT") then
        r.caster, r.healer = true, true
    end
    if Has(st, "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_RANGED_ATTACK_POWER_SHORT") then
        r.phys, r.tank = true, true
    end
    if Has(st, "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", "ITEM_MOD_DODGE_RATING_SHORT", "ITEM_MOD_PARRY_RATING_SHORT", "ITEM_MOD_BLOCK_RATING_SHORT") then
        r.tank = true
    end
    if not next(r) then
        if Has(st, "ITEM_MOD_STAMINA_SHORT") then r.tank = true
        elseif Has(st, "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_CRIT_RATING_SHORT") then r.phys, r.caster = true, true end
    end
    return next(r) and r or nil
end

-- armour and weapons a class wears for its main spec (the best armour it can wear; cloaks and jewellery: anyone)
local ARMOUR = { WARRIOR = 4, PALADIN = 4, HUNTER = 3, SHAMAN = 3, ROGUE = 2, DRUID = 2, MAGE = 1, PRIEST = 1, WARLOCK = 1 }
local SHIELD = { WARRIOR = true, PALADIN = true, SHAMAN = true }
local RELIC = { [7] = "PALADIN", [8] = "DRUID", [9] = "SHAMAN" }
local WEAPON = {
    [0] = "WARRIOR PALADIN HUNTER SHAMAN", [1] = "WARRIOR PALADIN HUNTER SHAMAN", [2] = "WARRIOR HUNTER ROGUE",
    [3] = "WARRIOR HUNTER ROGUE", [4] = "WARRIOR PALADIN ROGUE SHAMAN DRUID PRIEST", [5] = "WARRIOR PALADIN SHAMAN DRUID",
    [6] = "WARRIOR PALADIN HUNTER DRUID", [7] = "WARRIOR PALADIN HUNTER ROGUE MAGE WARLOCK", [8] = "WARRIOR PALADIN HUNTER",
    [10] = "WARRIOR HUNTER SHAMAN DRUID MAGE PRIEST WARLOCK", [13] = "WARRIOR HUNTER ROGUE SHAMAN DRUID",
    [15] = "WARRIOR HUNTER ROGUE SHAMAN DRUID MAGE PRIEST WARLOCK", [16] = "WARRIOR HUNTER ROGUE", [18] = "WARRIOR HUNTER ROGUE",
    [19] = "MAGE PRIEST WARLOCK",
}
function Advisor.CanWear(who, id)
    local p = D.players[who]
    local class = p and p.class
    if not class then return true end
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local ok, _, _, _, equip, _, classID, subID = pcall(f or function() end, id)
    if not ok then return true end
    if classID == 4 then
        if equip == "INVTYPE_CLOAK" or subID == 0 then return true end
        if subID == 6 then return SHIELD[class] == true end
        if RELIC[subID] then return RELIC[subID] == class end
        if ARMOUR[class] and subID and subID >= 1 and subID <= 4 then return ARMOUR[class] == subID end
    elseif classID == 2 then
        local w = WEAPON[subID or -1]
        if w then return w:find(class, 1, true) ~= nil end
    end
    return true
end

-- how big an upgrade, in percent (nil: can't tell), against the worst of what it would replace; and that item
local function UpgradePct(who, id, slug)
    local g = Advisor.Gear(who)
    local _, inv = Advisor.InvFor(id)
    -- the sample raid and test mode: made-up upgrades, the same every time (most of them real, some not)
    if not D.live then
        local wears
        for _, s in ipairs(inv or { 5 }) do wears = wears or (g and g.slots and g.slots[s]) end
        return (SHash(who .. ":" .. id) % 56) - 10, wears
    end
    local new = Advisor.StatScore(id, slug)
    if not new then return nil end
    if not (g and inv) then return nil end
    -- hit under the cap counts extra
    if ItemHasHit(id) then
        local hit = HitOf(who)
        if hit and hit < Advisor.HitCap(who) then new = new * 1.15 end
    end
    local cur, wears
    for _, s in ipairs(inv) do
        local have = g.slots and g.slots[s]
        local sc = have and Advisor.StatScore(have, slug) or 0
        if cur == nil or sc < cur then cur, wears = sc, have end
    end
    if cur == nil then return nil end
    if cur <= 0 then return 100, wears end
    return math.floor(100 * (new - cur) / cur + 0.5), wears
end

local ROLE_ORDER = { tank = 1, phys = 2, caster = 3, healer = 4 }

-- every candidate, the pick first: { who, place, role, up, score, reasons, excluded = words or nil }
-- the list also says .roll = { a, b } (a close call: they roll off) and .readable (the advisor read its stats)
function Advisor.Rank(id)
    Team.Sync()
    local roles = Advisor.RolesFor(id)
    local lines = roles or { tank = true, phys = true, caster = true, healer = true }
    local w = Advisor.Weights()
    local total = math.max(1, D.raids or 1)
    local inPlay, out, seen = {}, {}, {}
    for role in pairs(lines) do
        for place, who in ipairs(D.lists[role] or {}) do
            if not seen[who] then
                seen[who] = true
                local p = D.players[who] or {}
                local row = { who = who, place = place, role = role, reasons = {}, total = total, att = math.min(p.att or 0, total),
                    lineSize = #(D.lists[role] or {}) }
                local g = Advisor.Gear(who)
                row.hit, row.cap = g and g.hit, Advisor.HitCap(who)
                row.reasons[1] = string.format(L["#%d in the %s line"], place, D.roleName[role] or role)
                local att = math.min(p.att or 0, total) / total
                if not Here.Is(who) then row.excluded = L["not in this raid"]
                elseif not Advisor.CanWear(who, id) or (FT.Feature("classTags") and not Classes.Fits(who, id)) then row.excluded = L["can't use it"]
                elseif total >= 2 and att * 100 < (w.minAtt or 0) then row.excluded = string.format(L["under %d%% attendance"], w.minAtt)
                elseif roles then
                    row.up, row.wears = UpgradePct(who, id, p.slug)
                    if row.up and row.up <= 0 then row.excluded = L["not an upgrade"] end
                end
                if row.up and row.up > 0 then table.insert(row.reasons, 1, FT.C("up", string.format(L["%d%% upgrade"], math.min(row.up, 999))))
                elseif roles and not row.excluded then row.reasons[#row.reasons + 1] = FT.C("dim", L["gear not shared yet"]) end
                if row.excluded then row.reasons = { FT.C("down", row.excluded), row.reasons[#row.reasons] } end
                local days = p.last and p.last[2] or 99
                row.wait = days
                if row.excluded then out[#out + 1] = row else inPlay[#inPlay + 1] = row end
            end
        end
    end
    -- the front of the line: by place; the same place on two lines: tanks first, then whoever has waited longer
    table.sort(inPlay, function(a, b)
        if a.place ~= b.place then return a.place < b.place end
        if ROLE_ORDER[a.role] ~= ROLE_ORDER[b.role] then return (ROLE_ORDER[a.role] or 9) < (ROLE_ORDER[b.role] or 9) end
        return a.wait > b.wait
    end)
    local n = FT.FEATURES.inLine or 3
    local window, rest = {}, {}
    for i, r in ipairs(inPlay) do
        if i <= n then window[#window + 1] = r else
            r.excluded = string.format(L["not in the top %d in line"], n)
            r.reasons = { FT.C("dim", r.excluded), r.reasons[#r.reasons] }
            rest[#rest + 1] = r
        end
    end
    -- the house rule: a spell item a tank in play gains from goes to the tank
    local pool, rows0tank = window, false
    if roles and roles.tank and roles.caster and FT.Feature("tankFirst") then
        local tanks = {}
        for _, r in ipairs(window) do if r.role == "tank" and r.up and r.up > 0 then tanks[#tanks + 1] = r end end
        if #tanks > 0 then pool = tanks; rows0tank = true end
    end
    -- the biggest upgrade wins (gear not known: a small one); the order in line breaks a tie
    local function Up(r) return r.up or 5 end
    local ordered = {}
    for _, r in ipairs(pool) do ordered[#ordered + 1] = r end
    if roles then
        table.sort(ordered, function(a, b)
            if Up(a) ~= Up(b) then return Up(a) > Up(b) end
            return a.place < b.place
        end)
    end
    local inPool = {}
    for _, r in ipairs(ordered) do inPool[r] = true end
    for _, r in ipairs(window) do if not inPool[r] then ordered[#ordered + 1] = r end end
    local rows = {}
    for i, r in ipairs(ordered) do r.score = Up(r); r.pos = i; rows[#rows + 1] = r end
    for _, r in ipairs(rest) do r.score = 0; rows[#rows + 1] = r end
    for _, r in ipairs(out) do r.score = -1; rows[#rows + 1] = r end
    rows.readable = roles ~= nil
    rows.front = inPlay[1] and inPlay[1].who
    rows.tankRule = rows0tank
    rows.lines = lines
    -- a close call: the two biggest upgrades within a few points roll off
    local a, b = ordered[1], ordered[2]
    if roles and FT.Feature("rolloff") and a and b and a.up and b.up and inPool[b]
        and math.abs(a.up - b.up) <= (FT.FEATURES.closeCall or 3) then
        rows.roll = { a.who, b.who }
    end
    -- test mode's roll-off scene
    if Advisor.testRoll and a and b then rows.roll = { a.who, b.who } end
    if not roles and a then a.reasons[#a.reasons + 1] = FT.C("dim", L["can't read it: the front of the line"]) end
    return rows
end

-- why: one sentence for the call, and every candidate in plain words (officers only; the loot window's Why)
--   { summary, rows = { { who, status, statusColor, line, detail = { bits } } } }
function Advisor.Explain(id, rank)
    rank = rank or Advisor.Rank(id)
    local top = rank[1]
    local n = FT.FEATURES.inLine or 3
    local function Line(r) return string.format(L["#%d of %d, %s line"], r.place, r.lineSize or 0, D.roleName[r.role] or r.role) end
    local summary
    if not top or top.excluded then
        summary = L["Nobody can use it, so it's a main spec roll. Why each one is out is below."]
    elseif rank.roll then
        local a, b = rank[1], rank[2]
        summary = string.format(L["%s (+%d%%) and %s (+%d%%) gain almost the same, within %d points, so they roll off."],
            a.who, a.up or 0, b.who, b.up or 0, FT.FEATURES.closeCall or 3)
    elseif not rank.readable then
        summary = string.format(L["It can't read this item's stats (a token or a special effect), so the front of the line gets it: %s, %s."], top.who, Line(top))
    elseif rank.tankRule then
        summary = string.format(L["A tank gains from this spell item, and tanks go first: %s (+%d%%)."], top.who, top.up or 0)
    else
        local second = rank[2] and not rank[2].excluded and rank[2] or nil
        summary = string.format(L["%s gains the most (+%d%%) of the top %d in line."], top.who, top.up or 0, n)
        if second then summary = summary .. " " .. string.format(L["Next: %s (+%d%%)."], second.who, second.up or 0) end
    end
    local rows = {}
    for i, r in ipairs(rank) do
        if i > 8 then break end
        local status, color
        if rank.roll and (r.who == rank.roll[1] or r.who == rank.roll[2]) then status, color = L["Roll-off"], "gold"
        elseif i == 1 and not r.excluded then status, color = L["Gets it"], "up"
        elseif r.excluded then status, color = string.format(L["Out: %s"], r.excluded), "dim"
        else status, color = string.format(L["In play, #%d"], i), "muted" end
        local d = {}
        d[#d + 1] = r.up and (r.up > 0 and FT.C("up", string.format(L["+%d%% upgrade"], r.up)) or FT.C("down", string.format(L["%d%%: not an upgrade"], r.up))) or FT.C("dim", L["upgrade unknown"])
        if r.wears then d[#d + 1] = L["wears"] .. " " .. FT.ItemText(r.wears) end
        if r.hit then d[#d + 1] = FT.C(r.hit >= (r.cap or 8) and "up" or "gold", string.format(L["hit %d%% of %d%%"], r.hit, r.cap or 8)) end
        d[#d + 1] = string.format(L["%d of %d raids"], r.att or 0, r.total or 0)
        d[#d + 1] = (r.wait and r.wait < 99) and string.format(L["%d days since an item"], r.wait) or L["no item yet"]
        rows[#rows + 1] = { who = r.who, status = status, color = color, line = Line(r), detail = d }
    end
    return { summary = summary, rows = rows }
end

-- who it goes to, one line why, the ranking, and whether it's sure (not a roll-off)
function Advisor.Pick(id)
    local r = Advisor.Rank(id)
    local top = r[1]
    if not top or top.excluded then return nil, L["nobody can use it"], r, false end
    if r.roll then
        return top.who, string.format(L["%s and %s are too close: they roll off"], r.roll[1], r.roll[2]), r, false
    end
    local why = {}
    for i = 1, math.min(2, #top.reasons) do why[i] = top.reasons[i] end
    return top.who, table.concat(why, "  ·  "), r, true
end

-- the tank's call: a tank's spell-power item a caster could use too. { tank, caster } or nil
function Advisor.TankCall(id, rank)
    if not FT.Feature("fairness") then return nil end
    local top = rank and rank[1]
    if not (top and not top.excluded and R.RoleOf(top.who) == "tank" and ItemHasSpell(id)) then return nil end
    for _, n in ipairs(D.lists.caster or {}) do
        if Here.Is(n) and Classes.Fits(n, id) then return { tank = top.who, caster = n } end
    end
    return { tank = top.who }
end

-- a house rule that keeps costing one group: ask the officers (rule 3)
function Advisor.Question(id, e)
    if not FT.Feature("fairness") then return nil end
    if not (e and e.tank and e.tank.caster) then return nil end
    local f = FT.db.fair or {}
    if (f.tankSpell or 0) >= 3 then
        return string.format(L["Casters lost the last %d spell items to tanks. Give this one to %s?"], f.tankSpell, e.tank.caster)
    end
end
FT.On("FT_CALLS_CHANGED", function()
    if not FT.db then return end
    FT.db.fair = FT.db.fair or {}
    for _, e in ipairs(FT.Calls.list) do
        if e.status == "called" and e.tank and not e.fairDone then
            e.fairDone = true
            if e.who == e.tank.tank then FT.db.fair.tankSpell = (FT.db.fair.tankSpell or 0) + 1
            elseif e.who == e.tank.caster then FT.db.fair.tankSpell = 0 end
        end
    end
end)
