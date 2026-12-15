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

local function Me() return FT.Me() end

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
    while #ops > 40 or (ops[1] and FT.Time() - ops[1].ts > 2 * 86400) do table.remove(ops, 1) end
    return true
end

-- the lead's copy: a gold winner to the bottom of their list
function Team.Bottom(name, role)
    if not Team.Place(name, role, 999) then return false end
    local op = { ts = FT.Time(), role = role, name = name, by = Me() }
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
        if op.role == role and (op.ts > ts or (op.by ~= by and op.ts >= ts - 900 and FT.Time() - op.ts < 3600)) then
            if ApplyOp(op) then again = true end
        end
    end
    if again then Team.Dirty() end
end

---------------------------------------------------------------------------
-- Rosters, one per raid (v1.1): shared.rosters[raid] = { ts, by, g = { [name] = 1 | 2 | 0 (bench) } }.
-- Barrow Deeps (10) has two groups; Hyjal Summit (20) one.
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

-- (v1.8) someone the addon doesn't know (no GHCLabs, a Raid-Helper sign-up): their class and spec from the sign-up
-- (R.hints while the roster's being built), else the spec the comp gave them
local function Hint(name)
    local h = R.hints and R.hints[name]
    if h then return h.class, h.slug end
    local r = FT.db and FT.db.shared and FT.db.shared.rosters
    for _, ros in pairs(r or {}) do
        local sp = ros.specs and ros.specs[name]
        if sp then return Team.SpecClass(sp), sp end
    end
end
R.Hint = Hint
local function RoleOf(name)
    for _, role in ipairs(Team.ROLES) do
        for _, n in ipairs(D.lists[role] or {}) do if n == name then return role end end
    end
    if D.players[name] then return D.players[name].role end
    local _, slug = Hint(name)
    return slug and Team.SpecRole(slug) or nil
end
R.RoleOf = RoleOf

-- the raid-wide buffs a raider brings (Forever: one of each covers the whole raid; two shamans for both air totems)
local function Brings(name)
    local p = D.players[name] or {}
    local c, slug = p.class, p.slug or ""
    if not c then local hc, hs = Hint(name); c, slug = hc, hs or "" end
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

-- pool: who to place (Raid-Helper's sign-ups); the guild's raiders when not given
function R.Suggest(key, pool)
    key = key or R.Key()
    local size, n = R.Size(key), R.Groups(key)
    local cap = n == 2 and 10 or size
    local needT = size <= 10 and 2 or (size <= 20 and 3 or 5)
    local needH = size <= 10 and 3 or (size <= 20 and 5 or 10)
    if pool then local copy = {} for i, n in ipairs(pool) do copy[i] = n end pool = copy else pool = R.Pool() end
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

-- which raid team someone's in: 1 (or 2 for the second Barrow Deeps 10), 0 bench, nil not on it
function R.Where(name, key)
    local r = R.Get(key)
    local x = r and r.g and r.g[name]
    if x == nil then return nil end
    return R.RaidOf(x, key)
end

---------------------------------------------------------------------------
-- Groups of five (v1.5, the comp planner): a place is group * 10 + slot (11 .. 85). Barrow Deeps has two raids of
-- two groups (groups 1-2 are Raid 1, 3-4 Raid 2), Hyjal four groups. Older rosters said only the
-- raid (1, 2) or the bench (0): they're laid into the first open slots of that raid when read.
---------------------------------------------------------------------------
function R.Parties(key) local s = R.Size(key); return s <= 10 and 4 or math.floor(s / 5) end
function R.RaidOf(x, key)
    if not x or x == 0 then return x end
    if x < 10 then return x end
    local party = math.floor(x / 10)
    if R.Size(key) <= 10 then return party <= 2 and 1 or 2 end
    return 1
end
function R.PartyLabel(party, key)
    if R.Size(key) <= 10 then return string.format(L["Raid %d · Group %d"], party <= 2 and 1 or 2, (party - 1) % 2 + 1) end
    return string.format(L["Group %d"], party)
end
-- the groups: cells[party][slot] = name; and where everyone sits (older entries laid in)
function R.Cells(key)
    key = key or R.Key()
    local r = R.Get(key)
    local cells, at = {}, {}
    local P = R.Parties(key)
    for p = 1, P do cells[p] = {} end
    local later = {}
    local names = {}
    for n in pairs(r and r.g or {}) do names[#names + 1] = n end
    table.sort(names)
    for _, n in ipairs(names) do
        local x = r.g[n]
        local p, s = math.floor(x / 10), x % 10
        if x >= 11 and p <= P and s >= 1 and s <= 5 and not cells[p][s] then cells[p][s] = n; at[n] = x
        elseif x ~= 0 then later[#later + 1] = n end
    end
    -- older ones: by raid, into the first open slot
    local rank = { tank = 1, healer = 2, phys = 3, caster = 4 }
    table.sort(later, function(a, b)
        local ra, rb = rank[RoleOf(a) or ""] or 9, rank[RoleOf(b) or ""] or 9
        if ra ~= rb then return ra < rb end
        return a < b
    end)
    for _, n in ipairs(later) do
        local raid = R.RaidOf(r.g[n], key)
        for p = 1, P do
            if (R.Size(key) > 10 or (p <= 2 and 1 or 2) == raid) and not at[n] then
                for s = 1, 5 do if not cells[p][s] and not at[n] then cells[p][s] = n; at[n] = p * 10 + s end end
            end
        end
    end
    return cells, at
end
local function Positions(key)
    local _, at = R.Cells(key)
    local g = {}
    for n, x in pairs(at) do g[n] = x end
    return g
end
-- put someone in a slot: whoever's there swaps to where they came from (or off the roster)
function R.Place(name, party, slot, key)
    key = key or R.Key()
    local g = Positions(key)
    local x = party * 10 + slot
    local from = g[name]
    for n, y in pairs(g) do if y == x and n ~= name then g[n] = from end end
    g[name] = x
    return R.SaveCells(g, key)
end
-- the first open slot (from the first group): clicking a name in the class list
function R.AddFirst(name, key)
    key = key or R.Key()
    local cells = R.Cells(key)
    for p = 1, R.Parties(key) do
        for s = 1, 5 do if not cells[p][s] then return R.Place(name, p, s, key), p, s end end
    end
    return false
end
function R.Unplace(name, key)
    key = key or R.Key()
    local g = Positions(key)
    g[name] = nil
    return R.SaveCells(g, key)
end
-- the spec someone plays in this comp: an officer's pick for it, else theirs
function R.SpecIn(name, key)
    local r = R.Get(key)
    local s = r and r.specs and r.specs[name]
    if s then return s, true end
    return (Team.SpecOf and Team.SpecOf(name)) or (D.players[name] and D.players[name].slug), false
end
function R.CycleSpec(name, key)
    key = key or R.Key()
    local cur = R.SpecIn(name, key)
    local class = Team.SpecClass(cur or "") or (D.players[name] and D.players[name].class)
    local specs = {}
    for _, sp in ipairs(FT.BiSData and FT.BiSData.specs or {}) do if sp[2] == class then specs[#specs + 1] = sp[1] end end
    if #specs == 0 then return false end
    local i = 0
    for j, s in ipairs(specs) do if s == cur then i = j end end
    local r = R.Get(key)
    local sp = {}
    for n, s in pairs(r and r.specs or {}) do sp[n] = s end
    sp[name] = specs[i % #specs + 1]
    return R.SaveCells(Positions(key), key, sp)
end

function R.Members(k, key)
    local r = R.Get(key)
    local out = {}
    for name, x in pairs(r and r.g or {}) do if R.RaidOf(x, key) == k then out[#out + 1] = name end end
    local rank = { tank = 1, healer = 2, phys = 3, caster = 4 }
    table.sort(out, function(a, b)
        local ra, rb = rank[RoleOf(a) or ""] or 9, rank[RoleOf(b) or ""] or 9
        if ra ~= rb then return ra < rb end
        return a < b
    end)
    return out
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
    for name, k in pairs(r.g or {}) do
        local sp = r.specs and r.specs[name]
        items[#items + 1] = name .. ":" .. k .. (sp and (":" .. sp) or "")
    end
    table.sort(items)
    local parts = Parts(items)
    for i, part in ipairs(parts) do
        Comm.Send(table.concat({ "G", tostring(r.ts), tostring(R.Size(key)), tostring(i), tostring(#parts), key, table.concat(part, ",") }, "\t"), channel, target)
    end
end

local sendSoon = {}
local function Save(g, key, specs)
    key = key or R.Key()
    local old = R.Get(key)
    -- the comp's specs stay with whoever's still on it
    if specs == nil then
        specs = {}
        for n, s in pairs(old and old.specs or {}) do if g[n] then specs[n] = s end end
    end
    if not D.live then
        local s = R.Get(key)
        s.g, s.specs = g, specs
        FT.Fire("FT_ROSTER_SET")
        return true
    end
    if not FT.Officers.IsMe() then return false end
    local cur = Rosters()[key]
    local ts = math.max(FT.Time(), (cur and cur.ts or 0) + 1)
    Rosters()[key] = { ts = ts, by = Me(), g = g, specs = specs }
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
function R.SaveCells(g, key, specs) return Save(g, key, specs) end
function R.Clear(key) return Save({}, key) end

---------------------------------------------------------------------------
-- The comp planner (v1.4): the raid's buffs, raid-wide as Forever has them, and presets
---------------------------------------------------------------------------
-- Forever: auras, shouts and totems reach the whole raid; paladins give one Greater Blessing each, and two air
-- totems (Windfury, Grace of Air) need two shamans
R.RAID_BUFFS = {
    { "fort", L["Fortitude"] }, { "wild", L["Mark of the Wild"] }, { "int", L["Arcane Intellect"] },
    { "bless", L["Blessings"], 3 }, { "shout", L["Battle Shout"] }, { "trueshot", L["Trueshot Aura"] },
    { "pack", L["Leader of the Pack"] }, { "moonkin", L["Moonkin Aura"] }, { "totems", L["Shaman totems"], 2 },
}
-- the buffs and debuffs a comp brings (the list wowtbc.gg's planner shows): { label, kind, class, specs (any of
-- these slugs; nil: any spec), need (how many raiders it takes), short (the word on a group's line) }
local ANY_PRIEST_HEAL = { "discipline-priest", "holy-priest" }
R.COMP = {
    { L["Power Word: Fortitude"], "buff", "PRIEST", nil, 1, L["Fort"] },
    { L["Shadow Protection"], "buff", "PRIEST", nil, 1, L["Shadow Prot"] },
    { L["Divine Spirit"], "buff", "PRIEST", { "discipline-priest" }, 1, L["Spirit"] },
    { L["Power Infusion"], "buff", "PRIEST", { "discipline-priest" }, 1, L["PI"] },
    { L["Inspiration"], "buff", "PRIEST", ANY_PRIEST_HEAL, 1, L["Inspiration"] },
    { L["Arcane Intellect"], "buff", "MAGE", nil, 1, L["Int"] },
    { L["Mark of the Wild"], "buff", "DRUID", nil, 1, L["MotW"] },
    { L["Innervate"], "buff", "DRUID", nil, 1, L["Innervate"] },
    { L["Leader of the Pack"], "buff", "DRUID", { "feral-dps-druid", "feral-tank-druid" }, 1, L["LotP"] },
    { L["Moonkin Form"], "buff", "DRUID", { "balance-druid" }, 1, L["Moonkin"] },
    { L["Blessing of Kings"], "buff", "PALADIN", nil, 1, L["Kings"] },
    { L["Blessing of Might"], "buff", "PALADIN", nil, 2, L["Might"] },
    { L["Blessing of Wisdom"], "buff", "PALADIN", nil, 3, L["Wisdom"] },
    { L["Battle Shout"], "buff", "WARRIOR", nil, 1, L["Shout"] },
    { L["Trueshot Aura"], "buff", "HUNTER", { "marksmanship-hunter" }, 1, L["Trueshot"] },
    { L["Windfury Totem"], "buff", "SHAMAN", nil, 1, L["Windfury"] },
    { L["Grace of Air Totem"], "buff", "SHAMAN", nil, 2, L["Grace"] },
    { L["Strength of Earth Totem"], "buff", "SHAMAN", nil, 1, L["SoE"] },
    { L["Flametongue Totem"], "buff", "SHAMAN", nil, 1, L["Flametongue"] },
    { L["Ancestral Healing"], "buff", "SHAMAN", { "restoration-shaman" }, 1, L["Ancestral"] },
    { L["Sunder Armor"], "debuff", "WARRIOR", nil, 1, L["Sunder"] },
    { L["Demoralizing Shout"], "debuff", "WARRIOR", nil, 1, L["Demo"] },
    { L["Thunder Clap"], "debuff", "WARRIOR", nil, 1, L["Clap"] },
    { L["Expose Armor"], "debuff", "ROGUE", nil, 1, L["Expose"] },
    { L["Faerie Fire"], "debuff", "DRUID", nil, 1, L["FF"] },
    { L["Insect Swarm"], "debuff", "DRUID", { "balance-druid" }, 1, L["Swarm"] },
    { L["Demoralizing Roar"], "debuff", "DRUID", { "feral-tank-druid" }, 1, L["Roar"] },
    { L["Curse of Recklessness"], "debuff", "WARLOCK", nil, 1, L["CoR"] },
    { L["Curse of the Elements"], "debuff", "WARLOCK", nil, 1, L["CoE"] },
    { L["Scorpid Sting"], "debuff", "HUNTER", nil, 1, L["Scorpid"] },
    { L["Demoralizing Screech"], "debuff", "HUNTER", nil, 1, L["Screech"] },
    { L["Vindication"], "debuff", "PALADIN", { "retribution-paladin", "ret-protection-paladin" }, 1, L["Vindication"] },
}
local function ClassOf(name)
    local p = D.players[name]
    if p and p.class then return p.class end
    local r = FT.db and FT.db.roster and FT.db.roster[name]
    if r and r.class then return r.class end
    return (Hint(name))
end
R.ClassOf = ClassOf
local function Gives(e, class, slug)
    if e[3] ~= class then return false end
    if not e[4] then return true end
    for _, s in ipairs(e[4]) do if s == slug then return true end end
    return false
end
-- what a list of raiders brings: { { label, kind, have, need, ok, who = {...}, short } } (every entry)
function R.CompOf(names, key)
    local out = {}
    for _, e in ipairs(R.COMP) do
        local who = {}
        for _, n in ipairs(names) do
            if Gives(e, ClassOf(n), (R.SpecIn(n, key))) then who[#who + 1] = n end
        end
        out[#out + 1] = { label = e[1], kind = e[2], have = #who, need = e[5], ok = #who >= e[5], who = who, short = e[6] }
    end
    return out
end
-- everyone placed in the raid's groups
function R.Placed(key)
    local _, at = R.Cells(key)
    local out = {}
    for n in pairs(at) do out[#out + 1] = n end
    table.sort(out)
    return out
end

-- tanks, healers and DPS in the raid's groups
function R.Counts(key)
    local t, h, d = 0, 0, 0
    for k = 1, R.Groups(key) do
        for _, n in ipairs(R.Members(k, key)) do
            local role = RoleOf(n)
            if role == "tank" then t = t + 1 elseif role == "healer" then h = h + 1 else d = d + 1 end
        end
    end
    return t, h, d
end

-- presets: a roster saved by name, per raid, shared with officers: shared.presets[key][name] = { ts, g } (g nil: deleted)
local function Presets()
    FT.db.shared.presets = FT.db.shared.presets or {}
    return FT.db.shared.presets
end
function R.Presets(key)
    key = key or R.Key()
    local out = {}
    for name, p in pairs(Presets()[key] or {}) do if p.g then out[#out + 1] = name end end
    table.sort(out)
    return out
end
local function SendPreset(key, name, channel, target)
    local p = Presets()[key] and Presets()[key][name]
    if not p then return end
    local items = {}
    for n, k in pairs(p.g or {}) do items[#items + 1] = n .. ":" .. k end
    table.sort(items)
    local parts = Parts(items)
    if #parts == 0 then parts = { { "-" } } end
    for i, part in ipairs(parts) do
        Comm.Send(table.concat({ "PS", tostring(p.ts), key, name, tostring(i), tostring(#parts), p.g and table.concat(part, ",") or "-" }, "\t"), channel, target)
    end
end
local function PutPreset(key, name, g)
    Presets()[key] = Presets()[key] or {}
    local cur = Presets()[key][name]
    local ts = math.max(FT.Time(), (cur and cur.ts or 0) + 1)
    Presets()[key][name] = { ts = ts, g = g, by = Me() }
    if ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = ts end
    if D.live then SendPreset(key, name, "GUILD") end
    FT.Fire("FT_ROSTER_SET")
end
function R.SavePreset(name, key)
    key = key or R.Key()
    name = (name or ""):gsub("[\t,:|]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" or not (FT.Officers.IsMe() or not D.live) then return false end
    local r = R.Get(key)
    local g = {}
    for n, k in pairs(r and r.g or {}) do g[n] = k end
    PutPreset(key, name, g)
    return true
end
function R.DeletePreset(name, key)
    key = key or R.Key()
    if not (FT.Officers.IsMe() or not D.live) then return false end
    PutPreset(key, name, nil)
    return true
end
-- apply a preset to the raid's roster; returns the names in it who aren't around any more
function R.ApplyPreset(name, key)
    key = key or R.Key()
    local p = Presets()[key] and Presets()[key][name]
    if not (p and p.g) then return nil end
    local pool = {}
    for _, n in ipairs(R.Pool()) do pool[n] = true end
    local g, gone = {}, {}
    for n, k in pairs(p.g) do if pool[n] then g[n] = k else gone[#gone + 1] = n end end
    table.sort(gone)
    Save(g, key)
    return gone
end
local pendingP = {}
Comm.On("PS", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts, key, name, part, count = tonumber(f[2]), f[3], f[4], tonumber(f[5]), tonumber(f[6])
    if not (ts and key and name and part and count) then return end
    local cur = Presets()[key] and Presets()[key][name]
    if cur and cur.ts >= ts then return end
    local id = key .. "|" .. name
    local p = pendingP[id]
    if not p or p.ts ~= ts then p = { ts = ts, got = {}, n = 0 }; pendingP[id] = p end
    if not p.got[part] then p.got[part] = f[7] or ""; p.n = p.n + 1 end
    if p.n < count then return end
    pendingP[id] = nil
    local g
    if p.got[1] ~= "-" then
        g = {}
        for i = 1, count do for n, k in (p.got[i] or ""):gmatch("([^:,]+):(%d+)") do g[n] = tonumber(k) end end
    end
    Presets()[key] = Presets()[key] or {}
    Presets()[key][name] = { ts = ts, g = g, by = FT.Roster.Short(sender) }
    FT.Fire("FT_ROSTER_SET")
end)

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
    local g, specs = {}, {}
    for i = 1, count do
        for item in (p.got[i] or ""):gmatch("[^,]+") do
            local name, k, sp = item:match("^([^:]+):(%d+):?([%w%-]*)$")
            if name then g[name] = tonumber(k); if sp ~= "" then specs[name] = sp end end
        end
    end
    pendingG[key] = nil
    Rosters()[key] = { ts = ts, by = FT.Roster.Short(sender), g = g, specs = specs }
    if ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = ts end
    FT.Fire("FT_ROSTER_SET")
end)

-- raid roles officers hand out: enchanter, skinner, gatherer, crafter. shared.roles[name] = { ts, r = "a,b" }
-- (v1.10) Trial: a label officers give a new raider. No penalty of its own (attendance already starts them lower);
-- it shows on the roster and in the officers' Why
R.ROLES = { { "enchanter", L["Enchanter"] }, { "skinner", L["Skinner"] }, { "gatherer", L["Gatherer"] }, { "crafter", L["Crafter"] }, { "trial", L["Trial"] },
    -- (Update 2) tank gear goes to main tanks first, then off-tanks, then any other tank
    { "maintank", L["Main tank"] }, { "offtank", L["Off-tank"] } }
-- (v1.11) a Trial guild rank counts too
function R.Trial(name)
    if FT.Feature("raidRoles") == false then return false end
    return R.Roles(name).trial == true or (FT.Officers.RankWord and FT.Officers.RankWord(FT.Officers.RankName(name), "trial")) or false
end
local sampleRoles = { Hexxa = { enchanter = true }, Gutsnare = { skinner = true }, Bloomz = { gatherer = true }, Brakk = { crafter = true } }
local function RolesDB() FT.db.shared.roles = FT.db.shared.roles or {}; return FT.db.shared.roles end
function R.Roles(name)
    if not D.live then return sampleRoles[name] or {} end
    local e = RolesDB()[name]
    local out = {}
    for r in tostring(e and e.r or ""):gmatch("[^,]+") do out[r] = true end
    return out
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
    local ts = math.max(FT.Time(), (old and old.ts or 0) + 1)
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
    local _, at = R.Cells(key)
    local x = at[name]
    if r.g[name] == nil then return L["Not on the roster yet"] end
    if r.g[name] == 0 or not x then return L["On the bench this time"] end
    local k = R.RaidOf(x, key)
    local leads = {}
    for _, n in ipairs(R.Leads(k, key)) do if n ~= name then leads[#leads + 1] = n end end
    local where = R.PartyLabel(math.floor(x / 10), key)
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
function Advisor.ClearStats() statsCache = {}; if FT.Factors and FT.Factors.ClearCredit then FT.Factors.ClearCredit() end end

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

-- (Update 2) main users first. What an item is for, from its stats: "tank" (defense, dodge, parry or block),
-- "spell" (spell power or healing, nothing physical), "phys" (strength, agility or attack power, no spell power);
-- nil: both or neither (everyone it helps competes, as before)
function Advisor.ItemKind(id)
    local st = Stats(id)
    if not st then return nil end
    if Has(st, "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", "ITEM_MOD_DODGE_RATING_SHORT", "ITEM_MOD_PARRY_RATING_SHORT", "ITEM_MOD_BLOCK_RATING_SHORT") then return "tank" end
    local spell = Has(st, "ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT", "ITEM_MOD_SPELL_HEALING_DONE_SHORT")
    local phys = Has(st, "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_RANGED_ATTACK_POWER_SHORT")
    if spell and not phys then return "spell" end
    if phys and not spell then return "phys" end
    return nil
end
-- a melee weapon (not a bow, gun, crossbow, thrown or wand): melee specs before hunters' stat sticks
local RANGED_SUB = { [2] = true, [3] = true, [16] = true, [18] = true, [19] = true }
function Advisor.MeleeWeapon(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local ok, _, _, _, _, _, classID, subID = pcall(f or function() end, id)
    return ok and classID == 2 and not RANGED_SUB[subID or -1] or false
end
-- paladin tanks turn spell power into threat: on spell items they're in the casters' pool
Advisor.SPELL_TANKS = { ["protection-paladin"] = true, ["holy-protection-paladin"] = true }

-- (Update 8) hybrids: the pools a spec enters, from its own top 3 "pool stats" in MythicSim's weights (each worth at
-- least half its best one). Pool stats say whose gear it is: Strength, Agility, attack power (physical); spell power,
-- Intellect (caster); healing, mp5, Spirit (healer); block, defense, dodge, parry (tank). Crit, hit, haste and
-- expertise are on every pool's gear, so they don't say. Only these specs (hunters stay physical: Jay, Dec 9).
-- The weights update with the data robot, so the pools follow them.
Advisor.HYBRIDS = {
    ["enhancement-shaman"] = true, ["retribution-paladin"] = true, ["shockadin-paladin"] = true,
    ["protection-paladin"] = true, ["ret-protection-paladin"] = true, ["holy-protection-paladin"] = true,
}
local POOL_STAT = {
    ITEM_MOD_STRENGTH_SHORT = "phys", ITEM_MOD_AGILITY_SHORT = "phys", ITEM_MOD_ATTACK_POWER_SHORT = "phys",
    ITEM_MOD_SPELL_POWER_SHORT = "caster", ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "caster", ITEM_MOD_INTELLECT_SHORT = "caster",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT = "healer", ITEM_MOD_MANA_REGENERATION_SHORT = "healer", ITEM_MOD_SPIRIT_SHORT = "healer",
    ITEM_MOD_BLOCK_RATING_SHORT = "tank", ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "tank", ITEM_MOD_DODGE_RATING_SHORT = "tank", ITEM_MOD_PARRY_RATING_SHORT = "tank",
}
Advisor.POOL_STAT = POOL_STAT
local poolCache = {}
-- { phys = true, caster = true, top = { {stat, weight}, ... } } or nil (not a hybrid, or no weights)
function Advisor.PoolsFor(slug)
    if not (slug and Advisor.HYBRIDS[slug]) then return nil end
    -- MythicSim's own numbers (not the tank mix the upgrade score uses), the same ones the pools were picked from
    local sim = FT.SimData and FT.SimData.weights and FT.SimData.weights[slug]
    local w = sim and (sim.dps or sim.threat)
    if not w then return nil end
    local c = poolCache[slug]
    if c and c.w == w then return c.pools end
    local list = {}
    for k, v in pairs(w) do if POOL_STAT[k] and (tonumber(v) or 0) > 0 then list[#list + 1] = { k, v } end end
    table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    local pools = { top = {} }
    local best = list[1] and list[1][2] or 0
    -- the spell damage and spell power keys are one stat: count it once
    local seen = {}
    for _, x in ipairs(list) do
        if #pools.top >= 3 or x[2] < best / 2 then break end
        local key = (x[1] == "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT") and "ITEM_MOD_SPELL_POWER_SHORT" or x[1]
        if not seen[key] then
            seen[key] = true
            pools.top[#pools.top + 1] = x
            pools[POOL_STAT[x[1]]] = true
        end
    end
    poolCache[slug] = { w = w, pools = pools }
    return pools
end
-- (Update 8) is a hybrid in one of the item's lines through its pools
function Advisor.InPool(roles, slug)
    local pools = Advisor.PoolsFor(slug)
    if not (pools and roles) then return false end
    for r in pairs(roles) do if pools[r] then return true end end
    return false
end
-- the tier a candidate is in for this kind of item (1 first); main tanks 1, off-tanks 2, other tanks 3 on tank gear
function Advisor.TierOf(kind, c, melee)
    local role, slug = c.role, c.slug or ""
    if kind == "tank" then
        if role ~= "tank" then return 9 end
        local tags = R.Roles(c.who)
        if tags.maintank then return 1 elseif tags.offtank then return 2 end
        return 3
    elseif kind == "spell" then
        local pools = Advisor.PoolsFor(slug)
        return (role == "caster" or role == "healer" or Advisor.SPELL_TANKS[slug] or (pools and (pools.caster or pools.healer))) and 1 or 9
    elseif kind == "phys" then
        local pools = Advisor.PoolsFor(slug)
        if role ~= "phys" and role ~= "tank" and not (pools and pools.phys) then return 9 end
        if melee and slug:find("hunter", 1, true) and slug ~= "survival-melee-hunter" then return 9 end
        return 1
    end
    return 1
end
-- the first tier with someone who gains a real upgrade (5%+) takes it; everyone after waits. Nobody gains 5%+:
-- everyone it helps competes on their score, as before.
local TIER_WHY = {
    tank = { [2] = L["main tanks first"], [3] = L["main tanks and off-tanks first"], [9] = L["tank gear: tanks first"] },
    spell = { [9] = L["casters and healers first"] }, phys = { [9] = L["physical specs first"] }, melee = { [9] = L["melee first on this weapon"] },
}
function Advisor.Tiers(kind, cands, melee)
    if not kind then return end
    local full = FT.Score and FT.Score.UP_FULL or 5
    local best
    for _, c in ipairs(cands) do
        if not c.out then
            c.tier = Advisor.TierOf(kind, c, melee)
            if (c.unreadable or (c.up or 0) >= full) and (not best or c.tier < best) then best = c.tier end
        end
    end
    if not best then return end
    for _, c in ipairs(cands) do
        if not c.out and c.tier and c.tier > best then
            local why = (kind == "tank" and (c.tier == 9 and TIER_WHY.tank[9] or TIER_WHY.tank[best + 1] or TIER_WHY.tank[3]))
                or (kind == "phys" and melee and TIER_WHY.melee[9]) or TIER_WHY[kind][9]
            c.out = why
        end
    end
    return best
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
    -- the sims' weights know what hit is worth below the cap; at the cap, more is worth nothing
    local sim = Advisor.HasSim and Advisor.HasSim(slug)
    local hit, mode = HitOf(who), nil
    if sim and hit then mode = hit >= Advisor.HitCap(who) and "capped" or "under" end
    local new = Advisor.StatScore(id, slug, mode)
    if not new then return nil end
    if not (g and inv) then return nil end
    -- the guide weights: hit under the cap counts extra
    if not sim and ItemHasHit(id) then
        if hit and hit < Advisor.HitCap(who) then new = new * 1.15 end
    end
    local cur, wears
    for _, s in ipairs(inv) do
        local have = g.slots and g.slots[s]
        local sc = have and Advisor.StatScore(have, slug, mode) or 0
        if cur == nil or sc < cur then cur, wears = sc, have end
    end
    if cur == nil then return nil end
    if cur <= 0 then return 100, wears end
    return math.floor(100 * (new - cur) / cur + 0.5), wears
end

---------------------------------------------------------------------------
-- The loot score (v1.4): no lines. Everyone in the raid who can use a purple gets six grades (Data/Extra4.lua,
-- FT.Score, the same code the simulator runs); the highest score wins, two within 3 points roll off; regulars
-- (75%+ of the last 8 raid nights) first. Here: the measured numbers that go in, from what the addon records.
---------------------------------------------------------------------------
local Score = FT.Score
local F = {}
FT.Factors = F
-- "not for me" before a call (v1.7): id -> { name = true }, for 3 hours
F.declined = setmetatable({}, { __index = function() return nil end })
function F.Decline(id, who)
    F.declined[id] = F.declined[id] or {}
    F.declined[id][who] = true
end

-- every piece a raider has been seen wearing, per slot, kept for good (so wearing old gear, or leaving the good
-- piece in the bank for a while, doesn't pay). Up to 10 a slot; past that the weakest for their spec goes.
local SEEN_KEEP = 10
-- (Update 6) enchants too: the best enchant seen in each slot this past week still counts, so wearing an unenchanted
-- fire resist cloak for one fight doesn't cost the cloak's enchant. db.enchSeen[who][inv] = { e, t }
F.ENCH_KEEP = 7 * 86400
local function NoteEnch(who, g, now)
    if not g.ench then return end
    FT.db.enchSeen = FT.db.enchSeen or {}
    local seen = FT.db.enchSeen[who] or {}
    FT.db.enchSeen[who] = seen
    for inv, e in pairs(g.ench) do
        if e and g.slots and g.slots[inv] then
            local cur = seen[inv]
            local w, cw = F.EnchantWorth(e), cur and F.EnchantWorth(cur.e) or -1
            if not cur or w >= cw or now - (cur.t or 0) > F.ENCH_KEEP then seen[inv] = { e = e, t = now } end
        end
    end
end
function F.SeenEnchant(who, inv)
    local s = FT.db and FT.db.enchSeen and FT.db.enchSeen[who] and FT.db.enchSeen[who][inv]
    if s and FT.Time() - (s.t or 0) <= F.ENCH_KEEP then return s.e end
end
-- (Update 6) what a slot's enchant is worth (0, 0.5, 1): the one worn, or the best seen there this past week
function F.EnchantIn(who, inv, g)
    local best = 0
    for _, sx in ipairs(inv or {}) do
        if g and g.ench and g.ench[sx] and g.slots and g.slots[sx] then best = math.max(best, F.EnchantWorth(g.ench[sx])) end
        local seen = F.SeenEnchant(who, sx)
        if seen then best = math.max(best, F.EnchantWorth(seen)) end
        if best > 0 then break end
    end
    return best
end
function Advisor.NoteSeen(who, g)
    if not (FT.db and who and g and g.slots) then return end
    pcall(NoteEnch, who, g, FT.Time())
    FT.db.gearSeen = FT.db.gearSeen or {}
    local seen = FT.db.gearSeen[who] or {}
    FT.db.gearSeen[who] = seen
    local now = FT.Time()
    local slug = (D.players[who] and D.players[who].slug) or (FT.Team and FT.Team.SpecOf and FT.Team.SpecOf(who))
    for slot, id in pairs(g.slots) do
        local cur = seen[slot] or { list = {} }
        seen[slot] = cur
        local found
        for _, x in ipairs(cur.list) do if x.id == id then x.t = now; found = true end end
        if not found then
            cur.list[#cur.list + 1] = { id = id, t = now }
            while #cur.list > SEEN_KEEP do
                local worst, ws = 1, nil
                for k, x in ipairs(cur.list) do
                    local sc = slug and Advisor.StatScore(x.id, slug)
                    if sc and (not ws or sc < ws) then worst, ws = k, sc end
                end
                table.remove(cur.list, worst)
            end
        end
    end
end

local function SeenIds(who, slot)
    local out = {}
    local s = FT.db and FT.db.gearSeen and FT.db.gearSeen[who] and FT.db.gearSeen[who][slot]
    for _, x in ipairs(s and s.list or {}) do out[#out + 1] = x.id end
    return out
end

-- the purples someone won in our raids, for one slot: theirs whether or not anyone has seen them wear it. One
-- they still owe someone (the wrong person rolled it) counts for who it was meant for instead.
function F.WonIds(who, inv)
    local out = {}
    if not (inv and inv[1]) then return out end
    local owes = FT.db and FT.db.owes or {}
    local function Same(id)
        local _, xinv = Advisor.InvFor(id)
        return xinv and xinv[1] == inv[1]
    end
    for _, d in ipairs(FT.Loot.Drops()) do
        local mine = d.winner == who and not (owes[who] and owes[who].id == d.itemID)
        if mine and d.itemID and FT.InLine(d.itemID, d.link) and Same(d.itemID) then out[#out + 1] = d.itemID end
    end
    for _, o in pairs(owes) do if o.to == who and o.id and Same(o.id) then out[#out + 1] = o.id end end
    return out
end

-- the raid nights, oldest first: { day, t, kills, present = { name = kills there }, bench = { name = true } }
local nightsCache, nightsFor
function F.Nights()
    local kills = FT.Loot.Kills()
    if nightsCache and nightsFor == #kills then return nightsCache end
    local byDay, days = {}, {}
    for _, k in ipairs(kills) do
        local day = date("%Y-%m-%d", k.time)
        local n = byDay[day]
        if not n then n = { day = day, kills = 0, present = {}, bench = {}, t = k.time }; byDay[day] = n; days[#days + 1] = n end
        n.kills = n.kills + 1
        for _, name in ipairs(k.names or {}) do n.present[name] = (n.present[name] or 0) + 1 end
        for _, name in ipairs(k.bench or {}) do n.bench[name] = true end
    end
    table.sort(days, function(x, y) return x.day < y.day end)
    nightsCache, nightsFor = days, #kills
    return days
end
FT.On("FT_LOOT_CHANGED", function() nightsCache = nil end)
-- a night counts if they were there for half its boss kills, or on the bench
local function Came(n, who) return n.bench[who] or (n.present[who] or 0) * 2 >= math.max(1, n.kills) end

-- attendance over the last 8 raid nights: attended, and the nights that count for them (since they first came)
function F.Attendance(who)
    local nights = F.Nights()
    local first
    for i, n in ipairs(nights) do if n.present[who] or n.bench[who] then first = i break end end
    local att, k = 0, 0
    for i = #nights, math.max(1, #nights - Score.ATT_WINDOW + 1), -1 do
        if first and i >= first then
            k = k + 1
            if Came(nights[i], who) then att = att + 1 end
        end
    end
    return att, k
end

-- (Update 3) how many real upgrades (10%+) someone passed in the last `days` days (officers' copies log passes)
function F.PassCount(who, days)
    local since, n, small = FT.Time() - (days or 30) * 86400, 0, 0
    for _, t in ipairs(FT.db and FT.db.passes and FT.db.passes[who] or {}) do
        local at = type(t) == "table" and (t.t or 0) or t
        if at >= since then
            if type(t) == "table" and t.small then small = small + 1 else n = n + 1 end
        end
    end
    return n, small
end

-- the wait: raid nights attended since their last purple (a small win halves it, a pass resets it), up to 10
function F.Wait(who)
    local events = {}
    for _, n in ipairs(F.Nights()) do if Came(n, who) then events[#events + 1] = { t = n.t, night = true } end end
    for _, d in ipairs(FT.Loot.Drops()) do
        if d.winner == who and FT.InLine(d.itemID, d.link) and not (FT.Bank.GuildItem and FT.Bank.GuildItem(d.itemID)) then events[#events + 1] = { t = (d.time or 0) + 1, win = true, up = d.winUp } end
    end
    for _, t in ipairs(FT.db and FT.db.passes and FT.db.passes[who] or {}) do
        -- a pass on a small upgrade (v1.7) keeps the wait; older entries are plain times
        if type(t) == "table" then
            if not t.small then events[#events + 1] = { t = t.t or 0, pass = true } end
        else events[#events + 1] = { t = t, pass = true } end
    end
    -- runner-up credit (v1.7): second place on an epic, or the roll-off's loser, gets one more night. (v1.11) Anyone
    -- in line who lost out gets it, at most one a raid night (a night runs 6am to 6am server time)
    local nightOf = {}
    for _, b in ipairs(FT.db and FT.db.bonus and FT.db.bonus[who] or {}) do
        local n = math.floor(((b.t or 0) - 6 * 3600) / 86400)
        if not nightOf[n] then nightOf[n] = true; events[#events + 1] = { t = b.t or 0, bonus = true } end
    end
    table.sort(events, function(x, y) return x.t < y.t end)
    local wait = 0
    for _, e in ipairs(events) do
        if e.night then wait = wait + 1
        elseif e.win then wait = Score.WaitAfterWin(wait, e.up)
        elseif e.pass then wait = 0
        elseif e.bonus then wait = wait + 1 end
    end
    return math.min(wait, Score.WAIT_CAP)
end

-- the dry spells (v1.7): regulars, longest waiting first (at least 3 raid nights)
function F.DrySpells(n)
    local out = {}
    local w = Advisor.ScoreWeights()
    local seen = {}
    local names = {}
    for _, list in pairs(D.lists or {}) do for _, x in ipairs(list) do if not seen[x] then seen[x] = true; names[#names + 1] = x end end end
    for x in pairs(D.players or {}) do if not seen[x] then seen[x] = true; names[#names + 1] = x end end
    for _, who in ipairs(names) do
        local m = F.Mine(who)
        local wait = m.c.wait or 0
        if m.regular and wait >= 3 then out[#out + 1] = { who = who, wait = wait } end
    end
    table.sort(out, function(a, b) if a.wait ~= b.wait then return a.wait > b.wait end return a.who < b.who end)
    while #out > (n or 5) do table.remove(out) end
    return out
end

-- prep: share of boss pulls (ready checks, where no pulls were recorded) they were ready for, last 4 raid nights
function F.Prep(who)
    if not D.live then
        local ok, n = FT.Memory.PrepRecord(who)
        return n > 0 and ok / n or nil
    end
    local list = FT.db and FT.db.prepLog and FT.db.prepLog[who]
    if not list or #list == 0 then return nil end
    local ok, n = 0, 0
    for i = #list, math.max(1, #list - 3), -1 do
        local e = list[i]
        if e.pulls and e.pulls > 0 then ok, n = ok + (e.okPulls or 0), n + e.pulls
        else n = n + 1; if e.ok then ok = ok + 1 end end
    end
    return n > 0 and ok / n or nil
end

-- parses: where their average guild parse sits among the same role in similar gear (the middle = 50)
local function ItemLevel(id)
    local f = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
    local ok, v = pcall(f or function() end, id)
    if ok and tonumber(v) then return tonumber(v) end
    local ok2, _, _, _, lvl = pcall((C_Item and C_Item.GetItemInfo) or GetItemInfo, id)
    return ok2 and tonumber(lvl) or nil
end
local function GearLevel(who)
    local g = Advisor.Gear(who)
    if not (g and g.slots) then return nil end
    local sum, n = 0, 0
    for _, id in pairs(g.slots) do local l = ItemLevel(id); if l then sum = sum + l; n = n + 1 end end
    return n > 0 and sum / n or nil
end
local function AvgParse(who)
    local r = FT.Memory.Recent(who, 16)
    if #r == 0 then return nil, 0 end
    local sum = 0
    for _, x in ipairs(r) do sum = sum + x.parse end
    return sum / #r, #r
end
-- (v1.8) damage dealers are compared with their own class once 3 of it have parses (class balance stays out of
-- it), and in the launch weeks without the gear match (out-damaging your class in better gear is gear you earned:
-- it backs Came geared); after them, against similar gear again. Tanks and healers: Score halves their spread.
function F.Parse(who)
    local role = R.RoleOf(who)
    -- (Update 16) Jay, Dec 11: our Warcraft Logs parses first (Extra/Spare10.lua): each kill is already a percentile
    -- against the raider's own spec on Warcraft Logs, the average of the last 16; the guild meter below when a raider
    -- has no logged kill yet
    if FT.WCL then
        local v, k = FT.WCL.Average(who, role == "healer")
        if v then return v, k, "wcl" end
    end
    local mine, kills = AvgParse(who)
    if not mine then return nil, 0 end
    local myLvl = GearLevel(who)
    local myClass = (D.players[who] or {}).class
    local dps = role ~= "tank" and role ~= "healer"
    local peers, mates = {}, {}
    for n, p in pairs(D.players) do
        if n ~= who and p.role == role then
            local v, k = AvgParse(n)
            if v and k >= 3 then
                local q = { v = v, lvl = GearLevel(n) }
                peers[#peers + 1] = q
                if dps and myClass and p.class == myClass then mates[#mates + 1] = q end
            end
        end
    end
    if #mates >= 3 then peers = mates end
    if #peers == 0 then return 50, kills end
    local near = {}
    local launch = dps and (Score.LAUNCH[F.LaunchWeek()] or 0) > 0
    if myLvl and not launch then for _, q in ipairs(peers) do if q.lvl and math.abs(q.lvl - myLvl) <= 5 then near[#near + 1] = q end end end
    local group = #near >= 3 and near or peers
    local below = 0
    for _, q in ipairs(group) do if q.v < mine then below = below + 1 elseif q.v == mine then below = below + 0.5 end end
    return 100 * below / #group, kills
end

-- their spec's BiS piece for a slot (wowtbc.gg, the first phase)
-- (Update 19, Jay Dec 15) the score's BiS is the raid's now: WoWSims' raid set where it has one, else wowtbc.gg's
-- T1 list, else (a spec with no raid list yet) the pre-raid one. MythicSim's pick counts as BiS too (F.SimPick).
F.BIS_PHASE = "t1"
local function BisId(slug, slotName)
    local ws = FT.WowSims and FT.WowSims.Spec(slug)
    if ws and ws.raid and slotName and ws.raid[slotName] then return ws.raid[slotName] end
    local lists = FT.BiSData and FT.BiSData.lists[slug or ""]
    local ph = lists and (lists[F.BIS_PHASE] or lists[FT.BiSData.phases[1]])
    local g = ph and ph[slotName or ""]
    return g and g[1] and g[1][1]
end
F.BisId = BisId

-- MythicSim's pre-raid pick for this slot (rings and trinkets: either of the two)
local PAIR = { ["finger 1"] = "finger 2", ["trinket 1"] = "trinket 2" }
function F.SimPick(slug, slotName, id)
    local b = FT.SimData and FT.SimData.bis and FT.SimData.bis[slug or ""]
    if not (b and slotName and id) then return false end
    return b[slotName] == id or (PAIR[slotName] ~= nil and b[PAIR[slotName]] == id)
end

local function SHash2(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
    return h
end

-- (v1.11) Gear and enchants (v1.8's Came geared, now all season): how close their gear is to their spec's BiS, worn
-- or seen on them, and their raid enchants. (Update 19, Jay Dec 15) The bar per slot is the RAID BiS now (WoWSims'
-- raid set, else wowtbc.gg's T1 #1), and good pre-raid gear still counts half, so a raider in a sensible pre-raid set
-- still outscores one in trash while nobody has raid gear yet. Credit by how close the piece really is:
--   full: the raid #1, the top 3 of the raid list, anything within 3% of the #1 (on the list or by its stats);
--   3/4:  anything within 8% of the raid #1;
--   1/2:  a pre-raid BiS piece: the top 3 of a pre-raid list, or within 3% of the pre-raid #1 by its stats
--         (3/8 within 8%; further down a pre-raid list 1/4);
--   a spec nobody has a raid list for yet: the pre-raid list is its bar, in full (as before Update 19);
--   a listed piece in your bags counts like one you wear (swap to a niche piece for its effect: no points lost);
--   your pick (My picks, Logic19) counts in full once an officer OKs it.
-- Each slot wowtbc.gg recommends an enchant for counts as a slot of its own: any enchant on it counts in full, a
-- leveling enchant (Minor, Lesser...) half. Returns share 0..1, gear slots (rounded), out of, and the details.
local GEAR_SLOTS = { head = { 1 }, neck = { 2 }, shoulder = { 3 }, back = { 15 }, chest = { 5 }, wrist = { 9 },
    hands = { 10 }, waist = { 6 }, legs = { 7 }, feet = { 8 }, ["finger 1"] = { 11, 12 }, ["finger 2"] = { 11, 12 },
    ["trinket 1"] = { 13, 14 }, ["trinket 2"] = { 13, 14 }, weapon = { 16 }, ["off hand"] = { 17 }, ranged = { 18 } }
F.GEAR_SLOTS = GEAR_SLOTS
F.CLOSE_PCT = -3     -- within this % of the #1: full
F.NEAR_PCT = -8      -- within this %: three quarters
F.STEP_FULL, F.STEP_NEAR, F.STEP_LISTED = 1, 0.75, 0.5
F.TOP_FULL = 3       -- (Update 11) a list's top 3 count in full
-- what a list's % behind the #1 is worth
function F.StepOf(pct)
    if pct == nil or pct >= F.CLOSE_PCT then return F.STEP_FULL end
    if pct >= F.NEAR_PCT then return F.STEP_NEAR end
    return F.STEP_LISTED
end
-- (Update 19) what a pre-raid piece is worth when the bar is the raid's
F.PRE_SHARE = 0.5
-- per slot: credit = { id = step }, bar = the raid #1 (or pre-raid #1 when there's no raid list), pre = the pre-raid
-- #1 (the floor for Upgrade and BiS, F.Floor), rank/ranks = places on the lists
local gearLists = {}
-- (Update 2) officers edited a list (Extra/Spare2.lua): read them again
function F.ClearLists() gearLists = {} end
local PRE_PHASES = { "pre-raid-realistic", "pre-raid" }
local function GearLists(slug)
    slug = slug or ""
    if gearLists[slug] ~= nil then return gearLists[slug] end
    local out = {}
    local lists = FT.BiSData and FT.BiSData.lists and FT.BiSData.lists[slug] or {}
    local ws = FT.WowSims and FT.WowSims.Spec(slug)
    local sim = FT.SimData and FT.SimData.bis and FT.SimData.bis[slug]
    local raidList = lists[F.BIS_PHASE]
    local raidWs = ws and ws.raid
    local hasRaid = (raidList and next(raidList)) or raidWs
    local share = hasRaid and F.PRE_SHARE or 1
    local function Slot(slotName)
        if not GEAR_SLOTS[slotName] then return nil end
        out[slotName] = out[slotName] or { credit = {}, rank = {}, ranks = {} }
        return out[slotName]
    end
    local function Give(o, id, c) if c > (o.credit[id] or 0) then o.credit[id] = c end end
    -- the pre-raid #1 per slot: WoWSims' pre-raid pick, else wowtbc.gg's realistic #1, else MythicSim's
    for _, phase in ipairs(PRE_PHASES) do
        for slotName, g in pairs(lists[phase] or {}) do
            local o = Slot(slotName)
            if o and not o.pre and g[1] then o.pre = g[1][1] end
        end
    end
    if not next(out) and sim then
        for slotName, id in pairs(sim) do local o = Slot(slotName); if o then o.pre = id end end
    end
    if ws and ws.gear then
        for slotName, id in pairs(ws.gear) do local o = Slot(slotName); if o then o.pre, o.preFrom = id, "WoWSims" end end
    end
    -- pre-raid lists: their step, times the pre-raid share (top 3: the share in full)
    for _, phase in ipairs(PRE_PHASES) do
        for slotName, g in pairs(lists[phase] or {}) do
            local o = out[slotName]
            if o then
                for i, e in ipairs(g) do
                    local st = (i <= F.TOP_FULL) and 1 or (F.StepOf(e[2]) >= 1 and 1 or 0.5)
                    Give(o, e[1], st * share)
                    o.ranks[e[1]] = o.ranks[e[1]] or {}
                    if not o.ranks[e[1]][phase] then o.ranks[e[1]][phase] = i end
                    if not hasRaid and (not o.rank[e[1]] or i < o.rank[e[1]]) then o.rank[e[1]] = i end
                end
            end
        end
    end
    for _, o in pairs(out) do if o.pre then Give(o, o.pre, share) end end
    if hasRaid then
        -- the raid list: its steps in full; its top 3 in full
        for slotName, g in pairs(raidList or {}) do
            local o = Slot(slotName)
            if o then
                if g[1] then o.bar = g[1][1] end
                for i, e in ipairs(g) do
                    Give(o, e[1], i <= F.TOP_FULL and 1 or F.StepOf(e[2]))
                    if not o.rank[e[1]] or i < o.rank[e[1]] then o.rank[e[1]] = i end
                    o.ranks[e[1]] = o.ranks[e[1]] or {}
                    if not o.ranks[e[1]][F.BIS_PHASE] then o.ranks[e[1]][F.BIS_PHASE] = i end
                end
            end
        end
        -- WoWSims' raid pick is the #1 every slot is measured against
        for slotName, id in pairs(raidWs or {}) do
            local o = Slot(slotName)
            if o then o.bar, o.from = id, "WoWSims"; Give(o, id, 1) end
        end
    else
        for _, o in pairs(out) do o.bar, o.from = o.pre, o.preFrom end
    end
    -- a slot with no raid #1 (a raid list missing it): its pre-raid #1 is the bar, in full
    for _, o in pairs(out) do
        if not o.bar then o.bar = o.pre; if o.pre then Give(o, o.pre, 1) end end
        if o.bar == o.pre then o.pre = nil end
        o.raid = hasRaid and true or nil
    end
    for k, o in pairs(out) do if not o.bar then out[k] = nil end end
    if not next(out) then out = nil end
    gearLists[slug] = out or false
    return out
end
F.GearLists = GearLists
-- (Update 19, Jay Dec 15) the floor: for the Upgrade and BiS parts nobody counts as wearing worse than their spec's
-- pre-raid #1 in that slot (for rings and trinkets: the weaker of the two). Coming to raid in trash doesn't make every
-- drop a big upgrade; whether it's an upgrade at all (who's in) still goes by what they really have.
local PAIR_OF = { ["finger 1"] = "finger 2", ["finger 2"] = "finger 1", ["trinket 1"] = "trinket 2", ["trinket 2"] = "trinket 1" }
function F.Floor(slug, slotName)
    local lists = GearLists(slug)
    if not (lists and slotName) then return nil end
    local lo
    for _, sl in ipairs({ slotName, PAIR_OF[slotName] }) do
        local o = lists[sl]
        local id = o and (o.pre or (not o.raid and o.bar))
        local sc = id and Advisor.StatScore(id, slug)
        if sc and sc > 0 and (not lo or sc < lo) then lo = sc end
    end
    return lo
end
-- what one item is worth in a slot for this spec: its list credit, or its stats against the bar's
-- (remembered per spec, slot and item: Who's next asks for every raider's every slot; cleared when the weights or
-- item stats are reset; a piece whose stats aren't readable yet is asked again next time)
local creditMemo = {}
function F.ClearCredit() creditMemo = {} end
function F.SlotCredit(slug, slotName, id, lists)
    lists = lists or GearLists(slug)
    local o = lists and lists[slotName]
    if not (o and id) then return 0 end
    local key = (slug or "") .. "|" .. slotName .. "|" .. id
    if creditMemo[key] then return creditMemo[key] end
    local best = o.credit[id] or 0
    local known = true
    if best < 1 then
        local bar = Advisor.StatScore(o.bar, slug)
        local sc = bar and bar > 0 and Advisor.StatScore(id, slug)
        if sc then
            local pct = 100 * (sc - bar) / bar
            local st = pct >= F.CLOSE_PCT and F.STEP_FULL or pct >= F.NEAR_PCT and F.STEP_NEAR or 0
            -- (Update 19) short of the raid's: as good as the pre-raid #1 counts half
            if st == 0 and o.pre then
                local pb = Advisor.StatScore(o.pre, slug)
                if pb and pb > 0 then
                    local pp = 100 * (sc - pb) / pb
                    st = F.PRE_SHARE * (pp >= F.CLOSE_PCT and F.STEP_FULL or pp >= F.NEAR_PCT and F.STEP_NEAR or 0)
                end
            end
            if st > best then best = st end
        else known = false end
    end
    if known then creditMemo[key] = best end
    return best
end
function F.Geared(who, real)
    local p = D.players[who] or {}
    local lists = GearLists(p.slug)
    local g = Advisor.Gear(who)
    if not (lists and g and g.slots and next(g.slots)) then return nil end
    -- (the sample raiders: a made-up share, unless the slot by slot detail is asked for)
    if not D.live and not real then
        local h = SHash2(who .. ":geared")
        local n = 16
        local have = h % 17
        return have / n, have, n
    end
    local names = {}
    for slotName in pairs(lists) do names[#names + 1] = slotName end
    table.sort(names)
    local function Owned(slotName)
        local ids = {}
        for _, s in ipairs(GEAR_SLOTS[slotName]) do
            if g.slots[s] then ids[#ids + 1] = g.slots[s] end
            for _, x in ipairs(SeenIds(who, s)) do ids[#ids + 1] = x end
        end
        -- (Update 11) listed pieces in your bags (your copy reads them; others get them with your gear)
        for _, x in ipairs(g.bag or {}) do
            local _, inv = Advisor.InvFor(x)
            for _, s in ipairs(inv or {}) do
                for _, want in ipairs(GEAR_SLOTS[slotName]) do if s == want then ids[#ids + 1] = x; break end end
            end
        end
        return ids
    end
    -- best piece per slot (a ring or trinket counts for one slot only): the slots that can earn the most go first
    local picks = F.PicksOf and F.PicksOf(who) or {}
    local got, used, detail = {}, {}, {}
    -- each slot's pieces and their credit, worked out once (Who's next asks this for every raider and every item)
    local cand = {}
    for _, slotName in ipairs(names) do
        local t = {}
        for _, x in ipairs(Owned(slotName)) do
            local c = F.SlotCredit(p.slug, slotName, x, lists)
            local pk = picks[slotName]
            if pk and pk.id == x and pk.ok then c = 1 end
            if c > 0 then t[#t + 1] = { x, c } end
        end
        cand[slotName] = t
    end
    for _, want in ipairs({ 1, 0.75, 0.5, 0.375, 0.25 }) do
        for _, slotName in ipairs(names) do
            if not got[slotName] then
                for _, xc in ipairs(cand[slotName]) do
                    local x, c = xc[1], xc[2]
                    if not got[slotName] and not used[x] and c >= want then used[x], got[slotName], detail[slotName] = true, c, x end
                end
            end
        end
    end
    local have = 0
    for _, v in pairs(got) do have = have + v end
    local n = #names
    if n == 0 then return nil end
    -- (v1.11) enchants: each slot wowtbc.gg recommends one for is a slot of its own (was half a slot in v1.10). Copies too
    -- old to say what's enchanted aren't marked down for it.
    local slotsHave, slotsOf = have, n
    local eh, eo = F.EnchantCount(who)
    if eh and eo and eo > 0 then n, have = n + eo, have + eh end
    return have / n, math.floor(slotsHave + 0.5), slotsOf, { slots = got, items = detail, ench = eh, enchOf = eo }
end
-- (v1.10) the enchants wowtbc.gg recommends for a spec: { [slot] = { id, name } } (the realistic list, else the first)
-- (Update 9) WoWSims' enchant for a slot comes first, wowtbc.gg's fills the slots WoWSims leaves empty
local enchMemo = {}
function F.ClearEnchants() enchMemo = {} end
function F.Enchants(slug)
    slug = slug or ""
    if enchMemo[slug] ~= nil then return enchMemo[slug] or nil end
    local E = FT.BiSData and FT.BiSData.enchants and FT.BiSData.enchants[slug]
    local base = E and (E["pre-raid-realistic"] or E[(FT.BiSData.phases or {})[1] or ""] or select(2, next(E)))
    local ws = FT.WowSims and FT.WowSims.Spec(slug)
    local out
    if base or (ws and ws.enchants) then
        out = {}
        for k, v in pairs(base or {}) do out[k] = v end
        for k, v in pairs(ws and ws.enchants or {}) do if GEAR_SLOTS[k] then out[k] = { v[1], v[2] } end end
    end
    enchMemo[slug] = out or false
    return out
end
-- (v1.11) a leveling enchant (Minor, Lesser, the early armor kits, profession gloves): half; anything else in full.
-- ench[slot] is the enchant's id from the item link (true from copies older than v1.11: counted in full)
function F.EnchantWorth(e)
    if not e then return 0 end
    if e == true then return 1 end
    return (FT.WEAK_ENCHANTS and FT.WEAK_ENCHANTS[e]) and 0.5 or 1
end
-- how many of those your gear has (nil: not known); weak enchants count half
function F.EnchantCount(who)
    local p = D.players[who] or {}
    local rec, g = F.Enchants(p.slug), Advisor.Gear(who)
    if not (rec and g and g.ench) then return nil end
    local have, of = 0, 0
    for slotName in pairs(rec) do
        local inv = GEAR_SLOTS[slotName]
        if inv then
            of = of + 1
            have = have + F.EnchantIn(who, inv, g)
        end
    end
    return have, of
end
-- the raid week since launch (1 = the first week with a raid): the weeks before this one with a boss kill, plus one
function F.LaunchWeek()
    if F.weekOverride then return F.weekOverride end
    if not D.live then return 99 end
    local now = FT.Loot.Week()
    local weeks, n = {}, 0
    for _, k in ipairs(FT.Loot.Kills()) do
        local wk = FT.Loot.Week(k.time)
        if not k.practice and wk < now and not weeks[wk] then weeks[wk] = true; n = n + 1 end
    end
    return n + 1
end

-- one candidate's measured numbers for an item (what FT.Score grades)
function F.For(who, id)
    local p = D.players[who] or {}
    local c = { who = who, role = p.role, tank = p.role == "tank", healer = p.role == "healer" }
    local slotName, inv = Advisor.InvFor(id)
    local g = Advisor.Gear(who)
    c.hit, c.cap = g and g.hit, Advisor.HitCap(who)
    if not D.live then
        -- the sample raid and test mode: made-up numbers, steady, different for everyone
        local h = SHash2(who .. ":" .. id)
        c.up = (h % 56) - 10
        for _, s in ipairs(inv or { 5 }) do c.wears = c.wears or (g and g.slots and g.slots[s]) end
        if h % 11 == 0 then c.worse = 6 + h % 15 end
        c.bis = (h % 7) / 6
        c.wait = p.last and math.min(10, math.floor(p.last[2] / 3.5 + 0.5)) or (6 + h % 5)
        c.attended, c.nights = math.floor((p.att or 0) * 8 / math.max(1, D.raids or 8) + 0.5), 8
        c.prep = F.Prep(who)
        c.parse, c.kills = 20 + SHash2(who .. "parse") % 75, 12
        c.geared = F.Geared(who)
        return c
    end
    c.up, c.wears = UpgradePct(who, id, p.slug)
    c.geared = F.Geared(who)
    -- against the best piece they own: anything ever seen on them or in their bags, and every purple they won
    -- here, if that's better than what they wear now
    if c.up and inv then
        local new = Advisor.StatScore(id, p.slug)
        local ids = {}
        for _, s in ipairs(inv) do for _, x in ipairs(SeenIds(who, s)) do ids[#ids + 1] = x end end
        for _, x in ipairs(F.WonIds(who, inv)) do ids[#ids + 1] = x end
        for _, x in ipairs(g and g.bag or {}) do
            local _, xinv = Advisor.InvFor(x)
            if xinv and xinv[1] == inv[1] then ids[#ids + 1] = x end
        end
        local best, bestId
        for _, x in ipairs(ids) do
            local sc = Advisor.StatScore(x, p.slug)
            if sc and (not best or sc > best) then best, bestId = sc, x end
        end
        local cur = c.wears and Advisor.StatScore(c.wears, p.slug)
        if best and new and cur and best > cur and best > 0 then
            c.up = math.floor(100 * (new - best) / best + 0.5)
            -- wearing noticeably worse than their best: a flag for officers (the score already uses the best)
            local under = math.floor(100 * (best - cur) / best + 0.5)
            if under >= 5 then c.worse, c.wornId = under, c.wears end
            c.wears = bestId
        end
    end
    -- (Update 19) the floor: scored as if they wore at least a pre-raid #1 (c.up stays their real upgrade)
    local floor = F.Floor(p.slug, slotName)
    if floor and c.up ~= nil then
        local new = Advisor.StatScore(id, p.slug)
        local cur = c.wears and Advisor.StatScore(c.wears, p.slug) or 0
        if new and cur < floor then
            c.upScore = math.floor(100 * (new - floor) / floor + 0.5)
            c.floored = math.floor(100 * (floor - cur) / floor + 0.5)
        end
    end
    local bisId = BisId(p.slug, slotName)
    if bisId and c.up ~= nil then
        local new, bis = Advisor.StatScore(id, p.slug), Advisor.StatScore(bisId, p.slug)
        local cur = c.wears and Advisor.StatScore(c.wears, p.slug) or 0
        if floor and cur < floor then cur = floor end
        if new and bis then
            if bisId == id or new >= bis then c.bis = 1
            elseif bis > cur then c.bis = math.max(0, math.min(1, (new - cur) / (bis - cur))) end
        end
    end
    -- MythicSim's pick for the slot counts as BiS too (either source)
    if F.SimPick(p.slug, slotName, id) then c.bis, c.simPick = 1, true end
    c.wait = F.Wait(who)
    c.attended, c.nights = F.Attendance(who)
    c.prep = F.Prep(who)
    -- (Update 19, the performance pass) parses are out of the score (Update 16): working one out read every logged
    -- kill for every candidate, half of a ranking's time. Only when a weight gives them points again.
    if F.ParsesCount() then c.parse, c.kills, c.parseFrom = F.Parse(who) end
    return c
end
function F.ParsesCount()
    return (Score.WEIGHTS.parse or 0) > 0 or (Score.CHASE.parse or 0) > 0
end

-- your standing: the four grades that are about you, not the item (waiting, parses, attendance, prep)
F.MINE = { "wait", "att", "prep", "geared" }  -- (Update 16) parses out of the score
function F.Mine(who)
    local p = D.players[who] or {}
    local c = { who = who, tank = p.role == "tank", healer = p.role == "healer" }
    if not D.live then
        local h = SHash2(who .. ":0")
        c.wait = p.last and math.min(10, math.floor(p.last[2] / 3.5 + 0.5)) or (6 + h % 5)
        c.attended, c.nights = math.floor((p.att or 0) * 8 / math.max(1, D.raids or 8) + 0.5), 8
        c.prep = F.Prep(who)
        c.parse, c.kills = 20 + SHash2(who .. "parse") % 75, 12
    else
        c.wait = F.Wait(who)
        c.attended, c.nights = F.Attendance(who)
        c.prep = F.Prep(who)
        if F.ParsesCount() then c.parse, c.kills, c.parseFrom = F.Parse(who) end
    end
    c.geared, c.gearedHave, c.gearedOf, c.gearedDetail = F.Geared(who)
    local g = Score.Grades(c)
    local w = Advisor.ScoreWeights()
    local pts, total, max = {}, 0, 0
    for _, k in ipairs(F.MINE) do
        pts[k] = (g[k] or 0) * (w[k] or 0) / 10
        total, max = total + pts[k], max + (w[k] or 0)
    end
    local denom = math.max(Score.ATT_MIN, math.min(Score.ATT_WINDOW, c.nights or Score.ATT_WINDOW))
    return { total = math.floor(total + 0.5), max = max, grades = g, points = pts, c = c,
        regular = (c.attended or 0) / denom >= ((w.regular or 75) / 100) }
end

-- purples won tonight (the last 6 hours)
function F.WonTonight()
    local out = {}
    for _, d in ipairs(FT.Loot.Drops()) do
        -- (v1.10) not the drop being ranked right now: its own win would knock its winner out of its own list
        local same = F.current and d.itemID == F.current and FT.Time() - (d.time or 0) < 600
        if not same and FT.Time() - (d.time or 0) < 6 * 3600 and d.winner and FT.InLine(d.itemID, d.link) and not (FT.Bank.GuildItem and FT.Bank.GuildItem(d.itemID)) then out[d.winner] = true end
    end
    for _, e in ipairs(FT.Calls and FT.Calls.list or {}) do
        if e.status == "called" and e.who and FT.Time() - (e.t or 0) < 6 * 3600 and not e.who:find("+", 1, true) and e.id ~= F.current then out[e.who] = true end
    end
    return out
end
-- someone who kept an item that went to someone else, and hasn't traded it yet
function F.Owes(who)
    local o = FT.db and FT.db.owes and FT.db.owes[who]
    return o and FT.Time() - (o.t or 0) < 7 * 86400 and o or nil
end

local function Pool()
    local seen, out = {}, {}
    for _, list in pairs(D.lists or {}) do for _, n in ipairs(list) do if not seen[n] then seen[n] = true; out[#out + 1] = n end end end
    for n in pairs(D.players or {}) do if not seen[n] then seen[n] = true; out[#out + 1] = n end end
    table.sort(out)
    return out
end

-- the weights officers set (Settings, the advisor), else the spec's
-- (v1.8) in the first raid weeks, Came geared takes its points from Waiting (Score.Launch)
-- (Update 16) parses are out of the score: weights officers saved with Parses in them give those points to Waiting
local function NoParse(w)
    if type(w) ~= "table" or (w.parse or 0) == 0 then return w end
    local c = {}
    for k, v in pairs(w) do c[k] = v end
    c.wait, c.parse = (c.wait or 0) + c.parse, 0
    return c
end
local BaseWeights0
local function BaseWeights() return NoParse(BaseWeights0()) end
function BaseWeights0()
    local w = FT.db and FT.db.shared and FT.db.shared.scoreWeights
    local e = Advisor.EffectiveWeights and Advisor.EffectiveWeights(w)
    -- (v1.11) weights officers set before Gear and enchants counted all season: its 5 come out of their Waiting
    if e and e.geared == nil then
        local c = {}
        for k, v in pairs(e) do c[k] = v end
        c.geared = math.min(Score.WEIGHTS.geared, c.wait or 0)
        c.wait = (c.wait or 0) - c.geared
        e = c
    end
    if e then return e end
    if type(w) == "table" and w.upgrade and not Advisor.EffectiveWeights then return w end
    return Score.WEIGHTS
end
function Advisor.ScoreWeights()
    return Score.Launch(BaseWeights(), F.LaunchWeek())
end
-- (v1.10) the chase recipe (Score.CHASE), with the officers' regulars line kept
function Advisor.ChaseWeights()
    local out = {}
    for k, v in pairs(Score.CHASE) do out[k] = v end
    out.regular = BaseWeights().regular
    return out
end

-- (Update 19, the performance pass) one drop was ranked about a dozen times in a row on an officer's copy (the loot
-- window, the call, the Why, the roll list, the pages: each asked again), ~7 ms each on a real night's data, so a
-- drop froze the game 100-200 ms. Inside one game event a ranking (and each raider's Gear and enchants) is worked out
-- once and shared. Nothing is kept between events, and it starts over whenever anything changes on the way: the
-- view rebuilt (Team.Dirty) or any of our FT_ events.
local memo = { on = 0, rank = {}, geared = {} }
local function Memo()
    if memo.on <= 0 then return nil end
    return memo
end
local function Fresh() memo.rank, memo.geared = {}, {} end
F.Forget = Fresh
-- what's changed since: goes up with every change the addon announces (our FT_ events, the view rebuilt), so a page
-- can keep a ranking until then (the loot window on a copy that isn't running the call)
local gen = 0
function F.Gen() return gen end
local dirty0 = Team.Dirty
function Team.Dirty() Fresh(); gen = gen + 1; return dirty0() end
-- a Not for me changes who's in line but only asks for a redraw: it counts as a change
local decline0 = F.Decline
if decline0 then function F.Decline(...) Fresh(); gen = gen + 1; return decline0(...) end end
local fire0 = FT.Fire
-- our events that only ask for a redraw: nothing a ranking reads has changed
local REDRAW = { FT_LOOTWIN = true }
function FT.Fire(ev, ...)
    local ours = type(ev) == "string" and ev:sub(1, 3) == "FT_"
    if ours and REDRAW[ev] then return fire0(ev, ...) end
    if ours then gen = gen + 1 end
    if ours or memo.on <= 0 then Fresh() end
    if ours then return fire0(ev, ...) end
    memo.on = memo.on + 1
    local ok, err = pcall(fire0, ev, ...)
    memo.on = memo.on - 1
    if memo.on <= 0 then memo.on = 0; Fresh() end
    if not ok then error(err, 0) end
end
-- a raider's Gear and enchants is kept until something it reads changes: their gear record (a new one comes with
-- every update, yours or theirs), anything the addon announces (gen), the BiS lists, the weights, an item's stats
-- (the caches below), or their spec. Each ranking asked it again for every candidate: half a ranking's time.
local gearedKeep = {}
local geared0 = F.Geared
local function Bump() gearedKeep = {}; Fresh(); gen = gen + 1 end
for _, k in ipairs({ "ClearLists", "ClearCredit", "ClearEnchants" }) do
    local f = F[k]
    if f then F[k] = function(...) Bump(); return f(...) end end
end
local seen0 = Advisor.NoteSeen
if seen0 then function Advisor.NoteSeen(...) Bump(); return seen0(...) end end
local reset0 = Advisor.ResetWeightsCache
if reset0 then function Advisor.ResetWeightsCache(...) Bump(); return reset0(...) end end
function F.Geared(who, real)
    if real or not D.live then return geared0(who, real) end
    local g = Advisor.Gear(who)
    local slug = (D.players[who or ""] or {}).slug
    local k = gearedKeep[who or ""]
    if k and k.g == g and k.gen == gen and k.slug == slug and k.week == F.LaunchWeek() then return k[1], k[2], k[3], k[4] end
    local a, b, c, d = geared0(who, real)
    gearedKeep[who or ""] = { a, b, c, d, g = g, gen = gen, slug = slug, week = F.LaunchWeek() }
    return a, b, c, d
end

-- every candidate, the pick first: { who, total, grades, points, up, wears, hit, cap, excluded = words or nil }
-- the list also says .roll = { a, b }, .readable, .nobody, .tankRule
local Rank0
function Advisor.Rank(id, skip)
    local m = Memo()
    if skip or not id or not m then return Rank0(id, skip) end
    local r = m.rank[id]
    if r then return r end
    r = Rank0(id, skip)
    -- (ranking can fire our events, which start over: this one is still the newest)
    m.rank[id] = r
    return r
end
function Rank0(id, skip)
    Team.Sync()
    F.current = id
    local roles = Advisor.RolesFor(id)
    local kind = D.live and Advisor.ItemKind(id) or nil
    local tonight = F.WonTonight()
    local cands = {}
    for _, who in ipairs(Pool()) do
        local p = D.players[who] or {}
        local out
        if not Here.Is(who) then out = L["not in this raid"]
        elseif not Advisor.CanWear(who, id) or (FT.Feature("classTags") and not Classes.Fits(who, id)) then out = L["can't use it"]
        elseif roles and p.role and not roles[p.role] and not kind and not Advisor.InPool(roles, Team.SpecOf(who)) then out = L["not for their spec"]
        elseif F.Owes(who) then out = L["owes a trade"] end
        if not out and F.declined[id] and F.declined[id][who] then out = L["said not for me"] end
        -- (v1.10) Jay: pugs are a different loot system (Open mode). If one is in a Core raid, they're never in line.
        if not out and D.live and not (FT.Test and FT.Test.on) and FT.Officers.InGuild and not FT.Officers.InGuild(who) then out = L["not in the guild"] end
        -- (v1.10) the same item twice on one boss: whoever has the first copy is out of the second
        if not out and skip and skip[who] then out = L["gets the other one"] end
        local c
        if out then c = { who = who, out = out }
        else
            -- (v1.7) scored for their locked spec only
            local saved = p.slug
            if D.live and D.players[who] then D.players[who].slug = Team.EpicSpec(who) end
            c = F.For(who, id)
            c.slug = D.players[who] and D.players[who].slug or nil
            if D.live and D.players[who] then D.players[who].slug = saved end
            c.noAddon = D.live and not (who == D.me or (FT.db.roster[who] and FT.db.roster[who].how == "addon")) or nil
            if not roles then c.unreadable = true end
            -- (practice mode: everyday drops are rarely upgrades, so everyone who can use it stays in play)
            if c.up and c.up <= 0 and not c.unreadable and not (FT.Practice and FT.Practice.on) then
                -- (Update 17) an epic whose worth is a proc, an on-use or a bonus only in the raid's zone: its stats
                -- alone can't say (Forever's gear, Jay Dec 11). It stays in: Waiting and the rest decide; the
                -- upgrade part gives it nothing. (Fairness simulator: more epics used, loot more even.)
                if Advisor.HasEffect(id) then c.effect = true else c.out = L["not an upgrade"] end
            end
            c.wonTonight = tonight[who] or nil
        end
        cands[#cands + 1] = c
    end
    -- (Update 15) the fit engine (Extra/Spare14.lua): who the item is for, from the stats each spec's own BiS gear
    -- carries. Only its main users are scored; nobody here it's for: disenchant.
    local fit = D.live and Advisor.FitGate(id, cands) or nil
    -- (Update 2) main users first: tanks on tank gear (main tanks, then off-tanks), casters and healers on spell
    -- items, physical specs on physical ones, melee before hunters on melee weapons. With the fit engine deciding
    -- who it's for, only the main-tank order is left of this.
    if fit then kind = (kind == "tank") and "tank" or nil end
    local tier = Advisor.Tiers(kind, cands, kind == "phys" and Advisor.MeleeWeapon(id))
    -- the house rule: a spell item a tank gains from goes to the tanks first
    local tankRule = false
    if roles and roles.tank and roles.caster and FT.Feature("tankFirst") then
        local tank = false
        for _, c in ipairs(cands) do if not c.out and c.tank then tank = true end end
        if tank then
            tankRule = true
            for _, c in ipairs(cands) do if not c.out and not c.tank then c.out = L["tanks first on this item"] end end
        end
    end
    local w = Advisor.ScoreWeights()
    Score.REGULAR = (w.regular or 75) / 100
    local chase = FT.Share.Chase and FT.Share.Chase(id)
    if chase then w = Advisor.ChaseWeights() end
    local r = Score.Decide(cands, w)
    F.current = nil
    local rows = {}
    for _, c in ipairs(r.ranked) do
        c.excluded = c.out
        c.score = c.total or -1
        c.reasons = c.out and { FT.C("down", c.out) } or { string.format(L["score %s"], tostring(c.total)) }
        rows[#rows + 1] = c
    end
    if Advisor.testRoll and rows[1] and rows[2] and not rows[2].excluded then r.roll = { rows[1].who, rows[2].who } end
    rows.roll, rows.readable, rows.nobody, rows.tankRule, rows.front = r.roll, roles ~= nil, r.nobody, tankRule, r.pick
    rows.chase = chase or nil
    rows.kind, rows.tier = kind, tier
    if fit then rows.fit, rows.forWhom, rows.disenchant = true, fit.forWhom, fit.none end
    return rows
end

-- (Update 15) why a drop goes to disenchant, in one line
function Advisor.DisenchantLine(rank)
    if rank.disenchant then
        return (rank.forWhom and string.format(L["Disenchant: it's a %s item and nobody here plays one."], rank.forWhom) or L["Disenchant: nobody here it's for."])
            .. " " .. L["Anyone can still roll."]
    end
    return L["Disenchant: it's not an upgrade for anyone it's for."] .. " " .. L["Anyone can still roll."]
end
-- (Update 15) a spec's name with its class ("Holy Paladin")
function Advisor.SpecWords(slug)
    local p = FT.FitData and FT.FitData.profiles and FT.FitData.profiles[slug]
    local cls = p and p.class
    local cn = cls and ((LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls]) or (cls:sub(1, 1) .. cls:sub(2):lower()))
    local n = Team.SpecName(slug)
    if n and cn then return n .. " " .. cn end
    return n or slug or "?"
end
-- the fit engine on this raid's candidates: who's not a main user goes out, with how much of the item their spec
-- would use. nil when the item can't be read yet or there are no profiles (then the old lines decide, as before).
-- Returns { none = true when nobody here it's for, forWhom = "Holy Paladin" (its best users anywhere) }
-- (Update 17) an epic whose worth is an effect (a proc, an on-use, a bonus only in the raid's zone or against one kind
-- of creature): the data robot
-- lists them from WoWSims' item data (tools/fit/build.py -> FT.FitData.effects)
function Advisor.HasEffect(id)
    local e = FT.FitData and FT.FitData.effects
    return (e and id and e[id]) and true or false
end

function Advisor.FitGate(id, cands)
    local Fit = FT.Fit
    if not (Fit and FT.FitData and FT.FitData.profiles) then return nil end
    local specs, seen = {}, {}
    -- everyone here who got as far as a score counts toward who the main users are, even if this one isn't an
    -- upgrade for them (otherwise an item a main user doesn't need would slide to someone it isn't for)
    for _, c in ipairs(cands) do
        if c.slug and FT.FitData.profiles[c.slug] and not seen[c.slug] then seen[c.slug] = true; specs[#specs + 1] = c.slug end
    end
    local mains, all = Fit.Call(id, specs)
    if not mains then return nil end
    local ok, of = {}, {}
    for _, m in ipairs(mains) do ok[m[1]] = true end
    for _, x in ipairs(all) do of[x[1]] = x end
    for _, c in ipairs(cands) do
        if c.slug and of[c.slug] then
            local x = of[c.slug]
            c.fit, c.waste = x[4], x[3]
            if not ok[c.slug] and not c.out then
                c.out = (x[4] or 0) <= 0 and L["can't use it"]
                    or (x[3] > Fit.WASTE * 100 and string.format(L["their spec uses only %d%% of it"], 100 - x[3]))
                    or string.format(L["not who it's for (fit %d)"], x[2] > 0 and x[2] or x[4])
            end
        end
    end
    -- who it's for anywhere (said when nobody here is)
    local words = {}
    if #mains == 0 then
        local stats, info = Fit.Read(id)
        local m = stats and Fit.Mains(stats, info, nil, FT.FitData.profiles) or {}
        for i = 1, math.min(2, #m) do words[#words + 1] = Advisor.SpecWords(m[i][1]) end
    end
    return { none = #mains == 0, forWhom = #words > 0 and table.concat(words, L[" or "]) or nil }
end

-- the two biggest reasons a score is what it is, in a few words
local WHY = {
    upgrade = L["biggest upgrade"], bis = L["finishes their BiS"], wait = L["waited %d nights"],
    parse = L["plays well for their gear"], att = L["comes every raid"], prep = L["comes prepared"], geared = L["came geared"],
}
function Advisor.Because(c)
    if not (c and c.points) then return "" end
    local keys = {}
    for _, k in ipairs(Score.FACTORS) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return (c.points[a] or 0) > (c.points[b] or 0) end)
    local out = {}
    for i = 1, 2 do
        local k = keys[i]
        out[i] = k == "wait" and string.format(WHY.wait, c.wait or 0) or WHY[k]
    end
    return table.concat(out, ", ")
end

-- who it goes to, one line why, the ranking, and whether it's sure (not a roll-off)
function Advisor.Pick(id, skip)
    local r = Advisor.Rank(id, skip)
    local top = r[1]
    if not top or top.excluded then return nil, r.fit and L["disenchant: nobody here it's for"] or L["nobody can use it"], r, false end
    if r.roll then
        local b = r[2]
        return top.who, string.format(L["%s %s and %s %s: too close, they roll off"], r.roll[1], tostring(top.total), r.roll[2], tostring(b and b.total or "")), r, false
    end
    return top.who, string.format(L["%s %s: %s"], top.who, tostring(top.total), Advisor.Because(top)), r, true
end

-- the Why: one short line, then every candidate with their score and its six parts
function Advisor.Explain(id, rank)
    rank = rank or Advisor.Rank(id)
    local top = rank[1]
    local summary
    if (not top or top.excluded) and rank.fit then summary = Advisor.DisenchantLine(rank)
    elseif not top or top.excluded then summary = L["Nobody can use it: main spec roll."]
    elseif rank.roll and rank[2] then
        summary = string.format(L["%s %s and %s %s: too close, they roll off."], rank[1].who, tostring(rank[1].total), rank[2].who, tostring(rank[2].total))
    else
        summary = string.format(L["%s %s: %s."], top.who, tostring(top.total), Advisor.Because(top))
        if rank.tankRule then summary = summary .. " " .. L["Tanks first on this item."] end
    end
    if rank.chase then summary = FT.C("orange", L["Chase item: waiting and attendance count for more."]) .. " " .. summary end
    -- the pick wears worse than their best: scored against the best already, but worth a look
    -- (Update 17) the item's worth is its effect
    if top and not top.excluded and top.effect then
        summary = summary .. " " .. FT.C("gold", L["Its worth is its effect (a proc or a bonus in the raid), so it counts even where its stats aren't an upgrade."])
    end
    if top and not top.excluded and top.worse then
        summary = summary .. " " .. FT.C("gold", string.format(L["%s wears worse than their best in this slot (%d%% under); scored against their best."], top.who, top.worse))
    end
    local rows = {}
    for i, r in ipairs(rank) do
        if i > 8 then break end
        local status, color
        if rank.roll and (r.who == rank.roll[1] or r.who == rank.roll[2]) then status, color = L["Roll-off"], "gold"
        elseif i == 1 and not r.excluded then status, color = L["Gets it"], "up"
        elseif r.excluded then status, color = string.format(L["Out: %s"], r.excluded), "dim"
        else status, color = "#" .. i, "muted" end
        local d = {}
        if r.grades then
            local wts = Advisor.ScoreWeights()
            for _, k in ipairs(Score.FACTORS) do
                local g = r.grades[k]
                -- a part worth nothing right now (Gear and enchants some weeks; Parses since Update 16): not listed
                if (wts[k] or 0) == 0 then g = nil end
                if g then d[#d + 1] = string.format("%s %s", L[Score.NAMES[k]], (g == math.floor(g)) and tostring(math.floor(g)) or string.format("%.1f", g)) end
            end
        end
        if r.worse then table.insert(d, 1, FT.C("gold", string.format(L["wearing %d%% under their best"], r.worse))) end
        if r.floored then table.insert(d, 1, FT.C("gold", string.format(L["gear %d%% under pre-raid BiS: scored from pre-raid BiS"], r.floored))) end
        if r.effect and (r.up or 0) <= 0 then table.insert(d, 1, FT.C("gold", L["in for its effect"])) end
        if r.noAddon then table.insert(d, 1, FT.C("orange", L["no addon"])) end
        if FT.RaidRoster.Trial(r.who) then table.insert(d, 1, FT.C("accent", L["Trial"])) end
        rows[#rows + 1] = { who = r.who, total = r.total, points = r.points, status = status, color = color, worse = r.worse,
            line = r.total and string.format(L["score %s"], tostring(r.total)) or "", detail = d }
    end
    return { summary = summary, rows = rows }
end

-- the tank's call: a tank's spell-power item a caster could use too. { tank, caster } or nil
function Advisor.TankCall(id, rank)
    if not FT.Feature("fairness") or not FT.Feature("tankFirst") then return nil end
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
