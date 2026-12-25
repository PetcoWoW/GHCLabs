-- GHCLabs: the team, live. Three things everyone shares, and the switch from the sample book to the real thing.
--   The role lists: since Update 20 only who the raiders are (their order no longer counts anywhere). One officer's
--   copy keeps them by itself: a new raider goes on the list their spec plays on; alts and bank characters stay off.
--   Your spec: the one you picked on BiS for your own class (else your class's usual raid spec), sent in your
--   hello, so lists and BiS tags know it.
-- The pages read FT.Data. Until any real list or star exists (or with "Show the sample raid" in Settings), that's
-- the sample book; after, the same fields hold the live team, items and tonight's drops.
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data

local Team = {}
FT.Team = Team
Team.ROLES = { "tank", "phys", "caster", "healer" }

-- the sample book, kept aside
local S = {}
for _, k in ipairs({ "lists", "wants", "players", "me", "items", "raidInfo", "tonight", "raids", "tonightLabel", "history" }) do S[k] = D[k] end
FT.Sample = S

local function Shared() return FT.db and FT.db.shared end
local function Me() return FT.Me() end
local function Short(n) return FT.Roster.Short(n) end
local function Officer() return FT.Officers.IsMe() end

local function Stamp(ts)
    local s = Shared()
    if ts > (s.stamp or 0) then s.stamp = ts end
end

-- a timestamp newer than `cur`, even twice in one second
local function NextTS(cur) return math.max(FT.Time(), (cur or 0) + 1) end

-- a long list split into parts that fit an addon message (255 bytes)
local function Parts(items, size)
    local parts, cur = {}, {}
    local len = 0
    for _, v in ipairs(items) do
        v = tostring(v)
        if len + #v + 1 > (size or 190) and #cur > 0 then parts[#parts + 1] = cur; cur, len = {}, 0 end
        cur[#cur + 1] = v
        len = len + #v + 1
    end
    if #cur > 0 or #parts == 0 then parts[#parts + 1] = cur end
    return parts
end

---------------------------------------------------------------------------
-- Specs
---------------------------------------------------------------------------
local specName = {}
for _, s in ipairs(FT.BiSData and FT.BiSData.specs or {}) do specName[s[1]] = s[3] end
function Team.SpecName(slug) return specName[slug or ""] end
-- the short name, for tight places (a roster slot): what raiders call it
local SHORT = {
    ["beast-mastery-hunter"] = "BM", ["marksmanship-hunter"] = "MM", ["survival-melee-hunter"] = "SV Melee",
    ["assassination-rogue"] = "Assassin", ["subtlety-rogue"] = "Sub", ["restoration-druid"] = "Resto",
    ["restoration-shaman"] = "Resto", ["retribution-paladin"] = "Ret", ["protection-paladin"] = "Prot",
    ["protection-warrior"] = "Prot", ["enhancement-shaman"] = "Enh", ["elemental-shaman"] = "Ele",
    ["destruction-warlock"] = "Destro", ["demonology-warlock"] = "Demo", ["affliction-warlock"] = "Affli",
    ["discipline-priest"] = "Disc", ["feral-dps-druid"] = "Cat", ["feral-tank-druid"] = "Bear",
    ["fury-protection-warrior"] = "Fury-prot", ["ret-protection-paladin"] = "Ret-prot", ["holy-protection-paladin"] = "Holy-prot",
    ["shockadin-paladin"] = "Shock", ["frostfire-mage"] = "FFB", ["elehance-shaman"] = "Elehance",
}
function Team.SpecShort(slug) return SHORT[slug or ""] or specName[slug or ""] end
function Team.SpecRole(slug)
    local s = FT.PREP.specs[slug or ""]
    return s and s[2]
end
function Team.SpecClass(slug)
    for _, s in ipairs(FT.BiSData and FT.BiSData.specs or {}) do if s[1] == slug then return s[2] end end
end

function Team.MySpec()
    local s = FT.S and FT.S.mySpec
    local _, class = UnitClass("player")
    if s and FT.PREP.specs[s] and Team.SpecClass(s) == class then return s end
    return FT.PREP.classSpec[class or ""]
end

-- your spec: picked on Me; once you lock it in, it stays until an officer unlocks it (v1.5)
function Team.SetMySpec(slug)
    local _, class = UnitClass("player")
    if not (slug and Team.SpecClass(slug) == class) or (FT.S.mySpec == slug) then return end
    if Team.MyLock() then return false end
    FT.S.mySpec = slug
    local r = FT.db.roster[Me()]
    if r then r.spec = slug end
    FT.Roster.Hello("GUILD", true)
    Team.Dirty()
    -- (Update 9) the BiS tab follows your spec
    FT.Fire("FT_SPEC_SET")
    return true
end

-- (Update 20, Jay Dec 17) your second spec (an off spec you'd also play): FT.S.flexSpec. Epics for it come to you
-- only when nobody's main spec gets a real upgrade (Extra/Logic8.lua). Same class, not your main spec; nil = none.
function Team.MyFlex()
    local s = FT.S and FT.S.flexSpec
    local _, class = UnitClass("player")
    if s and FT.PREP.specs[s] and Team.SpecClass(s) == class and s ~= Team.MySpec() then return s end
    return nil
end
function Team.SetMyFlex(slug)
    local _, class = UnitClass("player")
    if slug and not (FT.PREP.specs[slug] and Team.SpecClass(slug) == class) then return false end
    if slug == Team.MySpec() then slug = nil end
    if FT.S.flexSpec == slug then return true end
    FT.S.flexSpec, FT.S.flexTs = slug, slug and FT.Time() or nil
    local r = FT.db.roster[Me()]
    if r then r.flex, r.flexTs = slug, FT.S.flexTs end
    FT.Roster.Hello("GUILD", true)
    Team.Dirty()
    FT.Fire("FT_SPEC_SET")
    return true
end
-- someone's second spec, once it's 6 hours old (set mid-raid, it waits for the next night). The sample raid: a
-- couple of made-up ones
Team.FLEX_WAIT = 6 * 3600
local SAMPLE_FLEX = { Bladewyn = "protection-warrior", Mendi = "shadow-priest" }
function Team.FlexOf(name)
    local s, ts
    if name == Me() then s, ts = Team.MyFlex(), FT.S and FT.S.flexTs
    elseif not D.live then
        s = SAMPLE_FLEX[name]
        return s and FT.PREP.specs[s] and s or nil
    else
        local r = FT.db.roster[name]
        s, ts = r and r.flex, r and r.flexTs
    end
    if not (s and FT.PREP.specs[s] and s ~= Team.EpicSpec(name)) then return nil end
    if ts and FT.Time() - ts < Team.FLEX_WAIT then return nil end
    return s
end

---------------------------------------------------------------------------
-- Spec lock (v1.5): FT.S.specLock = when you locked it. Your hello carries it; officers see who's locked (People)
-- and can unlock one (SU name ts, to the guild; kept in shared.unlocks so a raider who was away hears it later)
---------------------------------------------------------------------------
function Team.MyLock() return FT.S and FT.S.specLock end
function Team.LockSpec()
    if not (FT.S and FT.S.mySpec) or Team.MyLock() then return false end
    FT.S.specLock = FT.Time()
    local r = FT.db.roster[Me()]
    if r then r.locked = FT.S.specLock end
    FT.Roster.Hello("GUILD", true)
    FT.Fire("FT_SPEC_LOCK")
    return true
end
-- someone's spec and whether it's locked (sample mode: the made-up guild, all locked but two)
local SAMPLE_UNLOCKED = { Cinder = true, Gutsnare = true }
function Team.SpecOf(name)
    if name == Me() then return Team.MySpec(), Team.MyLock() ~= nil end
    if not D.live then
        local p = D.players[name]
        if p and not p.slug and p.class then p.slug = FT.PREP.classSpec[p.class] end
        return p and p.slug, p ~= nil and not SAMPLE_UNLOCKED[name] and not (FT.db.sampleUnlocks or {})[name]
    end
    local r = FT.db.roster[name]
    return r and r.spec, (r and r.locked) ~= nil
end
-- the spec an epic is scored for (v1.7): your locked spec; no lock, your class's main spec (so switching spec just
-- before a drop changes nothing)
function Team.EpicSpec(name)
    local slug, locked = Team.SpecOf(name)
    if locked and slug then return slug end
    local p, r = D.players[name], FT.db and FT.db.roster and FT.db.roster[name]
    local class = (p and p.class) or (r and r.class)
    if name == Me() then local _, c = UnitClass("player"); class = class or c end
    return FT.PREP.classSpec[class or ""] or slug
end
local function Unlocks() FT.db.shared.unlocks = FT.db.shared.unlocks or {}; return FT.db.shared.unlocks end
function Team.UnlockSpec(name)
    if D.live and not FT.Officers.IsMe() then return false end
    if not D.live then
        FT.db.sampleUnlocks = FT.db.sampleUnlocks or {}
        FT.db.sampleUnlocks[name] = true
        FT.Fire("FT_SPEC_LOCK")
        return true
    end
    local ts = FT.Time()
    Unlocks()[name] = ts
    local r = FT.db.roster[name]
    if r then r.locked = nil end
    if name == Me() then FT.S.specLock = nil end
    FT.Comm.Send(table.concat({ "SU", name, tostring(ts) }, "\t"), "GUILD")
    FT.Fire("FT_SPEC_LOCK")
    return true
end
local function HeardUnlock(name, ts)
    Unlocks()[name] = math.max(Unlocks()[name] or 0, ts)
    local r = FT.db.roster[name]
    if r and (r.locked or 0) < ts then r.locked = nil end
    if name == Me() and (FT.S.specLock or 0) < ts then
        FT.S.specLock = nil
        FT.Print(FT.L["an officer unlocked your spec. Pick it again on Me and lock it in."])
        FT.Roster.Hello("GUILD", true)
    end
    FT.Fire("FT_SPEC_LOCK")
end
FT.Comm.On("SU", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local name, ts = f[2], tonumber(f[3])
    if name and ts then HeardUnlock(name, ts) end
end)
-- a raider's hello still says locked from before an unlock they missed: an officer online tells them
FT.On("FT_ROSTER_CHANGED", function(name)
    local r = name and FT.db.roster[name]
    local u = name and Unlocks()[name]
    if r and r.locked and u and r.locked < u and FT.Officers.IsMe() and name ~= Me() then
        r.locked = nil
        FT.Comm.Send(table.concat({ "SU", name, tostring(u) }, "\t"), "WHISPER", name)
    end
end)

---------------------------------------------------------------------------
-- The role lists: shared.lists[role] = { ts, by, names = {...} }; shared.lists.off = those taken off
---------------------------------------------------------------------------
local function Lists() return Shared().lists end

function Team.LiveList(role)
    local l = Shared() and Lists()[role]
    return l and l.names or {}
end

-- which list someone is on, and where
function Team.RoleOf(name)
    for _, r in ipairs(Team.ROLES) do
        for i, n in ipairs(Team.LiveList(r)) do if n == name then return r, i end end
    end
end

local function IsOff(name)
    for _, n in ipairs(Team.LiveList("off")) do if n == name then return true end end
    return false
end

local function SendList(role, channel, target)
    local l = Lists()[role]
    if not l then return end
    local parts = Parts(l.names)
    for i, part in ipairs(parts) do
        Comm.Send(table.concat({ "L", tostring(l.ts), role, tostring(i), tostring(#parts), table.concat(part, ",") }, "\t"), channel, target)
    end
end

-- an officer's copy changes a list: kept, sent to the guild (many moves at once go out as one message per list)
local outgoing, outSoon = {}, false
local function SetList(role, names)
    if not Officer() then return false end
    local cur = Lists()[role]
    local ts = NextTS(cur and cur.ts)
    Lists()[role] = { ts = ts, by = Me(), names = names }
    Stamp(ts)
    outgoing[role] = true
    if not outSoon then
        outSoon = true
        C_Timer.After(2, function()
            outSoon = false
            for r in pairs(outgoing) do SendList(r, "GUILD") end
            outgoing = {}
        end)
    end
    Team.Dirty()
    return true
end
Team.SetList = SetList

local function Copy(t) local o = {} for i, v in ipairs(t) do o[i] = v end return o end

-- take someone off every list (they stay off until put back), or off the "off" list
local function Without(role, name)
    local out, had = {}, false
    for _, n in ipairs(Team.LiveList(role)) do if n == name then had = true else out[#out + 1] = n end end
    return out, had
end

-- put someone on a role list at a place (999 = the bottom), off any other
function Team.Place(name, role, pos)
    if not Officer() then return false end
    for _, r in ipairs(Team.ROLES) do
        if r ~= role then
            local out, had = Without(r, name)
            if had then SetList(r, out) end
        end
    end
    local off, wasOff = Without("off", name)
    if wasOff then SetList("off", off) end
    local list = Without(role, name)
    pos = math.max(1, math.min(#list + 1, pos or 999))
    table.insert(list, pos, name)
    return SetList(role, list)
end

-- incoming lists (only from officers), in parts
local pendingL = {}
Comm.On("L", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts, role, part, count = tonumber(f[2]), f[3], tonumber(f[4]), tonumber(f[5])
    if not (ts and role and part and count) then return end
    local cur = Lists()[role]
    if cur and cur.ts >= ts then return end
    local p = pendingL[role]
    if not p or p.ts ~= ts then p = { ts = ts, got = {}, n = 0 }; pendingL[role] = p end
    if not p.got[part] then
        p.got[part] = {}
        for n in (f[6] or ""):gmatch("[^,]+") do p.got[part][#p.got[part] + 1] = n end
        p.n = p.n + 1
    end
    if p.n < count then return end
    local names = {}
    for i = 1, count do for _, n in ipairs(p.got[i] or {}) do names[#names + 1] = n end end
    pendingL[role] = nil
    Lists()[role] = { ts = ts, by = Short(sender), names = names }
    Stamp(ts)
    -- a gold winner's move that this list didn't know about yet (another raid group's) still stands (Extra/Logic8)
    Team.Dirty()
end)

---------------------------------------------------------------------------
-- (Update 21, Jay Dec 24) Core raiders: officers tag who the raid is built around. On a roll, core raiders go first:
-- someone not core rolls only when no core raider is on the list. Nobody tagged: the rule does nothing. It's the
-- officers' call in place of the attendance rule (travel and alts don't decide it). Shared as the "core" list.
---------------------------------------------------------------------------
function Team.CoreList()
    if not D.live then return (FT.db and FT.db.sampleCore) or {} end
    return Team.LiveList("core")
end
function Team.AnyCore() return #Team.CoreList() > 0 end
function Team.IsCore(name)
    for _, n in ipairs(Team.CoreList()) do if n == name then return true end end
    return false
end
function Team.SetCore(name, on)
    if not name then return false end
    if not D.live then
        local out = {}
        for _, n in ipairs(Team.CoreList()) do if n ~= name then out[#out + 1] = n end end
        if on then out[#out + 1] = name end
        FT.db.sampleCore = out
        Team.Dirty()
        return true
    end
    local out = Without("core", name)
    if on then out[#out + 1] = name end
    table.sort(out)
    return SetList("core", out)
end

---------------------------------------------------------------------------
-- One officer's copy does the automatic jobs (so nothing happens twice): of the officers whose copy is running
-- right now (and, for raid jobs, who are in your raid), the first by name.
---------------------------------------------------------------------------
function Team.Lead(scope)
    local raid = scope == "raid"
    if raid and not (IsInRaid and IsInRaid()) then return nil end
    local cands = {}
    if Officer() then cands[#cands + 1] = Me() end
    for name, r in pairs(FT.db and FT.db.roster or {}) do
        if name ~= Me() and r.how == "addon" and FT.Roster.Heard(name) and FT.Officers.Is(name) and FT.Officers.Online(name) then
            if not raid or (UnitInRaid and UnitInRaid(name)) then cands[#cands + 1] = name end
        end
    end
    table.sort(cands)
    return cands[1]
end
function Team.IsLead(scope) local l = Team.Lead(scope) return l ~= nil and l == Me() end
-- the first GHCLabs copy in the raid by name, officer or not (v1.7: says "no officer here" once)
function Team.FirstCopy()
    if not (IsInRaid and IsInRaid()) then return nil end
    local cands = { Me() }
    for name, r in pairs(FT.db and FT.db.roster or {}) do
        if name ~= Me() and r.how == "addon" and FT.Roster.Heard(name) and UnitInRaid and UnitInRaid(name) then cands[#cands + 1] = name end
    end
    table.sort(cands)
    return cands[1]
end

-- (v1.11) a bank alt or a low alt, not a raider: under max level (the guild roster's level, else what their copy
-- said), or a guild rank named like Alt or Bank. Officers can still put anyone on a list by hand.
function Team.LooksLikeAlt(name)
    local info = FT.Officers.Info and FT.Officers.Info(name)
    local rank = info and info.rank and info.rank:lower() or ""
    if rank:find("alt") or rank:find("bank") then return true, L["a bank or alt rank"] end
    local lvl = (info and info.level) or (FT.db and FT.db.roster and FT.db.roster[name] and FT.db.roster[name].level)
    local max = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
    if type(max) ~= "number" or max < 10 then max = 60 end
    if type(lvl) == "number" and lvl > 0 and lvl < max then return true, string.format(L["level %d"], lvl) end
    return false
end
-- (v1.11) core by guild rank: when the guild has a rank named like Raider (or Trial), only those ranks and the
-- officers go on the raid lists by themselves; with no such rank, everyone at max level who isn't an alt does
function Team.CoreRank(name)
    local O = FT.Officers
    if not (O.GuildHasRank and (O.GuildHasRank("raider") or O.GuildHasRank("trial"))) then return true end
    if O.Is(name) then return true end
    local rank = O.RankName and O.RankName(name)
    return O.RankWord(rank, "raider") or O.RankWord(rank, "trial")
end
-- off the role lists, without going on the "off" list (they come back by themselves once they qualify)
function Team.Unplace(name)
    if not Officer() then return false end
    local changed = false
    for _, r in ipairs(Team.ROLES) do
        local out, had = Without(r, name)
        if had then SetList(r, out); changed = true end
    end
    return changed
end

-- the lead's copy puts a raider with GHCLabs on a list: the bottom of the one their spec plays on
local function AutoPlace(name)
    if not (FT.db and Team.IsLead("guild")) then return end
    if Team.RoleOf(name) or IsOff(name) or not FT.Officers.InGuild(name) then return end
    if Team.LooksLikeAlt(name) or not Team.CoreRank(name) then return end
    local r = FT.db.roster[name]
    local slug = (r and r.spec) or FT.PREP.classSpec[r and r.class or ""]
    local role = Team.SpecRole(slug)
    if role and Team.Place(name, role, 999) then
        -- the Officer tab's Now page asks an officer to check it once
        FT.db.placed[name] = { t = FT.Time(), role = role }
        FT.Fire("FT_PLACED", name)
    end
end
Team.AutoPlace = AutoPlace

local function PlaceEveryone()
    if not (FT.db and Team.IsLead("guild")) then return end
    -- (v1.11) bank alts and low alts the addon put on a list by itself come off again (not ones an officer placed)
    for name in pairs(FT.db.placed or {}) do
        if Team.RoleOf(name) and (Team.LooksLikeAlt(name) or not Team.CoreRank(name)) and Team.Unplace(name) then FT.db.placed[name] = nil end
    end
    for name in pairs(FT.db.roster) do
        if FT.Roster.Heard(name) then AutoPlace(name) end
    end
end
FT.On("FT_NEWCOMER", function(name) C_Timer.After(4, function() AutoPlace(name) end) end)
FT.On("PLAYER_LOGIN", function() C_Timer.After(10, PlaceEveryone) end)
FT.On("FT_RANKS_CHANGED", function() C_Timer.After(1, PlaceEveryone) end)

---------------------------------------------------------------------------
-- Catching up: an officer's copy also whispers the lists (and the raids' prep, Extra/Logic2) a newcomer missed
---------------------------------------------------------------------------
local catchUp = FT.Share.CatchUp
function FT.Share.CatchUp(name, theirStamp)
    catchUp(name, theirStamp)
    if not Officer() then return end
    theirStamp = tonumber(theirStamp) or 0
    for role, l in pairs(Lists()) do if l.ts > theirStamp then SendList(role, "WHISPER", name) end end
    if Team.CatchUpMore then Team.CatchUpMore(name, theirStamp) end
end

---------------------------------------------------------------------------
-- The view: sample or live
---------------------------------------------------------------------------
function Team.HasLive()
    local s = Shared()
    if not s then return false end
    for _, r in ipairs(Team.ROLES) do if #Team.LiveList(r) > 0 then return true end end
    return false
end

-- (Update 12, Jay: no made-up names or items) the real guild's data always, even before officers set a star or a
-- list; the made-up raid only in test mode or when you tick Show the sample raid in Settings. (FT.SAMPLE_WHEN_EMPTY:
-- the old way, made-up until the guild has data; the lab test's older steps use it)
-- (Update 14) the Show the sample raid switch is gone from Settings: anyone who had it on gets the real guild back
FT.On("PLAYER_LOGIN", function()
    if FT.S and not FT.S.sampleCleared then FT.S.sample, FT.S.sampleCleared = nil, true end
end)
function Team.Live()
    if FT.S and FT.S.sample then return false end
    return Team.HasLive() or not FT.SAMPLE_WHEN_EMPTY
end

-- a raid's key from a zone's name
-- (Update 8 bug check) one word each too, in case Forever names the instance a little differently ("Mount Hyjal",
-- "The Barrow Deeps"): a zone that doesn't match would leave a raid night's kills and attendance unrecorded
local RAID_WORD = { bd = "barrow", hyjal = "hyjal" }
function Team.RaidKey(zone)
    if type(zone) ~= "string" or zone == "" then return nil end
    local z = zone:lower()
    for _, k in ipairs(D.raidOrder) do
        local n = S.raidInfo[k].name:lower()
        if z == n or z:find(n, 1, true) or n:find(z, 1, true) then return k end
    end
    for _, k in ipairs(D.raidOrder) do
        local w = RAID_WORD[k]
        if w and z:find(w, 1, true) then return k end
    end
end

local function SlotText(id)
    if C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant then
        local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        local ok, _, _, _, equip = pcall(f, id)
        if ok and equip and equip ~= "" and _G[equip] then return _G[equip] end
    end
    return L["Item"]
end

local function Days(t) return math.max(0, math.floor((FT.Time() - (t or FT.Time())) / 86400)) end

local function Build()
    local me = Me()
    local V = {}
    V.me = me
    -- the lists
    V.lists = {}
    for _, r in ipairs(Team.ROLES) do V.lists[r] = Copy(Team.LiveList(r)) end
    -- the items: every raid drop
    V.items = {}
    local drops = FT.Loot.Drops()
    for _, d in ipairs(drops) do
        if d.itemID then
            local it = V.items[d.itemID]
            if not it then
                it = { seen = 0, slot = SlotText(d.itemID), star = FT.Share.Star(d.itemID) or "NONE" }
                V.items[d.itemID] = it
            end
            it.seen = it.seen + 1
            it.zone, it.boss = d.zone, d.boss
        end
    end
    -- the raids: bosses and their items, from what dropped
    V.raidInfo = {}
    for _, k in ipairs(D.raidOrder) do
        local info = S.raidInfo[k]
        V.raidInfo[k] = { name = info.name, size = info.size, bosses = {} }
    end
    local seenIn = {}
    for _, d in ipairs(drops) do
        local k = d.itemID and Team.RaidKey(d.zone)
        if k and not seenIn[k .. ":" .. d.itemID] then
            seenIn[k .. ":" .. d.itemID] = true
            local bosses = V.raidInfo[k].bosses
            local boss = d.boss or L["Trash"]
            local b
            for _, x in ipairs(bosses) do if x[1] == boss then b = x end end
            if not b then b = { boss, {} }; bosses[#bosses + 1] = b end
            b[2][#b[2] + 1] = d.itemID
        end
    end
    -- (Update 19) the full table: every boss in order and everything it drops (Data/RaidLoot.lua), with what we've
    -- seen drop marked by its count. Drops we've seen that aren't in it stay under their boss (added above).
    local RL = FT.RaidLoot
    if RL then
        for _, k in ipairs(D.raidOrder) do
            local full = RL[k]
            local info = full and V.raidInfo[k]
            if info then
                local mine = info.bosses
                local function Ours(name)
                    for i, x in ipairs(mine) do
                        -- our kills carry the encounter's full name ("Bandalar, Summit Guardian")
                        if x[1] == name or x[1]:sub(1, #name + 1) == name .. "," then return i, x end
                    end
                end
                local bosses, used = {}, {}
                for _, fb in ipairs(full) do
                    local name, ids = fb[1], fb[2]
                    local b = { name, {} }
                    local have = {}
                    for _, id in ipairs(ids) do b[2][#b[2] + 1] = id; have[id] = true end
                    local i, ours = Ours(name)
                    if ours then
                        used[i] = true
                        for _, id in ipairs(ours[2]) do if not have[id] then b[2][#b[2] + 1] = id; have[id] = true end end
                    end
                    for _, id in ipairs(b[2]) do
                        if not V.items[id] then
                            local star, role = FT.Share.Star(id)
                            V.items[id] = { seen = 0, slot = SlotText(id), star = star or "NONE", role = role, from = "table" }
                        end
                    end
                    bosses[#bosses + 1] = b
                end
                for i, x in ipairs(mine) do if not used[i] then bosses[#bosses + 1] = x end end
                info.bosses = bosses
                info.full = RL.read
            end
        end
    end
    -- the raiders: everyone on a list, everyone with GHCLabs, and you
    local nights, total = FT.Loot.Attendance()
    local att = {}
    for _, a in ipairs(nights) do att[a.name] = a.nights end
    V.raids = math.max(total or 0, 1)
    V.players = {}
    -- who won what, newest first
    local won = {}
    for i = #drops, 1, -1 do
        local d = drops[i]
        if d.winner then won[d.winner] = won[d.winner] or {}; table.insert(won[d.winner], d) end
    end
    local function Add(name)
        if V.players[name] then return end
        local r = FT.db.roster[name] or {}
        local slug = r.spec or FT.PREP.classSpec[r.class or ""]
        local role = Team.RoleOf(name) or Team.SpecRole(slug) or "phys"
        local p = { class = r.class, slug = slug, spec = Team.SpecName(slug) or "", role = role, att = att[name] or 0 }
        -- their items: the last one, and the gold ones (wherever we saw them won)
        local mine = won[name] or {}
        for _, d in ipairs(mine) do
            if FT.Share.Star(d.itemID) == "GOLD" then
                p.gold = p.gold or {}
                p.gold[#p.gold + 1] = { d.itemID, (d.zone or L["a raid"]) .. ", " .. date("%b %d", d.time) }
            end
        end
        if mine[1] then p.last = { mine[1].itemID, Days(mine[1].time) } end
        V.players[name] = p
    end
    for _, r in ipairs(Team.ROLES) do for _, n in ipairs(V.lists[r]) do Add(n) end end
    for name in pairs(FT.db.roster) do Add(name) end
    Add(me)
    -- (v1.7) guild raiders in the raid without GHCLabs are in the running too (scored with their gear unknown):
    -- their class from the raid roster
    if IsInRaid and IsInRaid() and GetNumGroupMembers and GetRaidRosterInfo then
        for i = 1, GetNumGroupMembers() do
            local ok, _, _, _, _, _, class = pcall(GetRaidRosterInfo, i)
            -- (v1.10) the name from the unit (first and last), the class from the raid list
            local name = ok and FT.Roster.UnitKey("raid" .. i)
            if name and not V.players[name] and FT.Officers.InGuild(name) then
                Add(name)
                if V.players[name] and not V.players[name].class and class then
                    local p = V.players[name]
                    p.class = class
                    p.slug = FT.PREP.classSpec[class]
                    p.spec = Team.SpecName(p.slug) or ""
                    p.role = Team.RoleOf(name) or Team.SpecRole(p.slug) or "phys"
                end
            end
        end
    end
    V.wants = {}   -- (Update 20: wishlists went; the field stays empty for old readers)
    V.tonight, V.tonightLabel = Team.TonightFrom(V.items, Add)
    V.players[""] = nil
    V.history = {}
    return V
end


-- tonight: the last eight hours of drops (practice ones too), as the Tonight page reads it. items: where new
-- items go (the live view's, or a side book in the sample view); add(name): a raider to know about
function Team.TonightFrom(items, add)
    local me = Me()
    local recent = {}
    for _, d in ipairs(FT.Loot.AllDrops()) do
        if d.itemID and FT.Time() - (d.time or 0) < 8 * 3600 then recent[#recent + 1] = d end
    end
    local tn = { raid = "bd", bosses = {}, rolls = {}, mine = {}, drops = {}, live = true }
    for _, d in ipairs(recent) do
        tn.raid = Team.RaidKey(d.zone) or tn.raid
        local boss = d.practice and L["Practice"] or (d.boss or L["Trash"])
        local b
        for _, x in ipairs(tn.bosses) do if x[1] == boss then b = x end end
        if not b then b = { boss, {} }; tn.bosses[#tn.bosses + 1] = b end
        local dup = false
        for _, id in ipairs(b[2]) do if id == d.itemID then dup = true end end
        if not dup then b[2][#b[2] + 1] = d.itemID end
        local rl = {}
        for _, r in ipairs(d.rolls or {}) do
            if r.state == "MS" or r.state == "OS" or r.state == "PASS" then rl[#rl + 1] = { r.name, r.state, r.roll or 0 } end
            if r.name == me then tn.mine[d.itemID] = r.state end
        end
        tn.rolls[d.itemID] = rl
        tn.drops[d.itemID] = d
        if not items[d.itemID] then
            local star, role = FT.Share.Star(d.itemID)
            items[d.itemID] = { seen = 0, slot = SlotText(d.itemID), star = star or "NONE", role = role }
        end
        if d.practice then items[d.itemID].practice = true end
        if add then
            add(d.winner or "")
            for _, r in ipairs(d.rolls or {}) do add(r.name) end
        end
    end
    tn.empty = #recent == 0
    return tn, #recent > 0 and date("%A", recent[#recent].time) or L["Tonight"]
end

-- what the Tonight page shows: the live night, a practice night over the sample book, or the sample night
local extra = {}
function Team.Tonight()
    if D.live then return D.tonight end
    local tn = Team.TonightFrom(extra)
    if tn.empty then return D.tonight end
    return tn
end

-- an item's entry: the view's, else one made from the game (practice items over the sample book)
function Team.ItemInfo(id)
    if not id then return nil end
    local it = D.items[id] or extra[id]
    if it then return it end
    local star, role = FT.Share.Star(id)
    it = { seen = 0, slot = SlotText(id), star = star or "NONE", role = role }
    extra[id] = it
    return it
end

local dirty = true
function Team.Dirty() dirty = true end

function Team.Sync(force)
    if not FT.db then return end
    if not (dirty or force) then return end
    dirty = false
    local live = Team.Live()
    local V = live and Build() or S
    for k, v in pairs(V) do D[k] = v end
    D.live = live
    -- a raider in the view without a list's role falls back to their spec's
    for _, r in ipairs(Team.ROLES) do D.lists[r] = D.lists[r] or {} end
    FT.Fire("FT_VIEW_CHANGED")
end

-- before any page draws, and whenever what it's built from changes
for _, ev in ipairs({ "FT_SHARED_CHANGED", "FT_ROSTER_CHANGED", "FT_LOOT_CHANGED", "FT_RANKS_CHANGED", "GROUP_ROSTER_UPDATE" }) do
    FT.OnFirst(ev, function()
        dirty = true
        if GHCLabsFrame and GHCLabsFrame:IsShown() then Team.Sync() end
    end)
end
FT.OnFirst("FT_DB_READY", function() Team.Sync(true) end)
local select = FT.SelectPage
function FT.SelectPage(...)
    Team.Sync()
    return select(...)
end
local refresh = FT.RefreshAll
function FT.RefreshAll(...)
    Team.Sync()
    return refresh(...)
end

-- a change the pages should show right away (lists, wishlists, spec)
local queued
local dirtyFn = Team.Dirty
function Team.Dirty()
    dirtyFn()
    if queued then return end
    queued = true
    -- (Update 6) a burst (40 hellos at raid start, a roster share) redraws once, not once per message
    C_Timer.After(0.2, function()
        queued = false
        Team.Sync()
        if GHCLabsFrame and GHCLabsFrame:IsShown() then FT.RefreshAll() end
    end)
end
