-- GHCLabs: the raider list. Everyone who runs GHCLabs says hello to the guild when they log in, and to the raid
-- when they join one, with their class, level and version. Every copy writes them down (GHCLabsDB.roster), and
-- answers a newcomer with its own hello, so the list fills itself: nobody types a name.
local ADDON, FT = ...
local Comm = FT.Comm

local Roster = {}
FT.Roster = Roster

local seenThisSession = {}
local lastSent = { GUILD = 0, RAID = 0 }

-- a character's own name. (v1.9) Forever writes other realms' characters, and in the loot history and addon messages
-- even our own, as "Name Realm" (a space, not a dash): UnitName("player") is "Grimbear", the game says "Grimbear
-- Deathhoof". Found in two real recordings. The name is the first word either way.
-- (v1.10) Forever has no realms: every character has a last name ("Grimbear Deathhoof"), and first names repeat
-- (Gargul and DBM keep the whole name there). Each copy keys someone by their first name, unless it has seen two
-- people with that first name: then both go by "First Last". Every spelling the game uses is read: "First Last"
-- (addon messages, the loot history), "First-Last" or "First-Last-Server" (the guild list), and the first name with
-- the last apart (UnitName). The names seen are kept, so a copy decides the same way every session.
local names = {}
local function Names()
    if FT.db then
        FT.db.names = type(FT.db.names) == "table" and FT.db.names or names
        names = FT.db.names
    end
    return names
end
-- (Update 4.1) read once: the server doesn't change in a session, and this runs for every name
local realmLabel
local function RealmLabel()
    if realmLabel ~= nil then return realmLabel or nil end
    local r = GetRealmName and GetRealmName()
    if type(r) ~= "string" or r == "" then return nil end
    realmLabel = r:gsub("[%s%-]", ""):lower()
    return realmLabel
end
-- first and last from any spelling (last is nil when there isn't one, or it's just the server's label)
local function Parts(name)
    if not name or (issecretvalue and issecretvalue(name)) then return nil end
    name = tostring(name)
    local f, l = name:match("^([^%s%-]+)[%s%-]+([^%s%-]+)")
    if not f then return (name:match("^([^%s%-]+)")) or name, nil end
    local label = RealmLabel()
    if label and l:lower() == label then l = nil end
    return f, l
end
Roster.Parts = Parts
local function Learn(f, l)
    if not (f and l) then return end
    local n = Names()
    local t = n[f]
    if not t then t = {}; n[f] = t end
    t[l] = true
end
local function Shared(f)
    local t = Names()[f]
    if not t then return false end
    local k = next(t)
    return k ~= nil and next(t, k) ~= nil
end
Roster.Shared = Shared
local function Short(name)
    if not name or (issecretvalue and issecretvalue(name)) then return name end
    local f, l = Parts(name)
    if not f then return name end
    Learn(f, l)
    if l and Shared(f) then return f .. " " .. l end
    return f
end
Roster.Learn = function(name) Learn(Parts(name)) end
-- a unit's key ("raid3", "party1", "player"): UnitName gives the first and last names apart
function Roster.UnitKey(unit)
    local ok, f, l = pcall(UnitName, unit)
    if not ok or not f or (issecretvalue and (issecretvalue(f) or issecretvalue(l))) then return nil end
    return Short(l and l ~= "" and (f .. " " .. l) or f)
end
function Roster.Me() return Roster.UnitKey("player") or (FT.Me()) end
-- the spelling a whisper reaches them by: "First-Last" (Gargul), from the full name when we have it, else the one
-- last name we've seen for that first name
function Roster.WhisperName(key)
    if type(key) ~= "string" or key == "" then return key end
    local f, l = Parts(key)
    if not f then return key end
    if not l then
        local t = Names()[f]
        if t then
            local only = next(t)
            if only and next(t, only) == nil then l = only end
        end
    end
    if not l then return key end
    return f .. "-" .. l
end
-- everyone in the group and the guild, so every copy knows who shares a first name before it matters
local function LearnGroup()
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    local raid = IsInRaid and IsInRaid()
    Roster.UnitKey("player")
    for i = 1, n do Roster.UnitKey(raid and ("raid" .. i) or ("party" .. i)) end
end
local guildAt = 0
local function LearnGuild()
    if not (GetNumGuildMembers and GetGuildRosterInfo) then return end
    local now = GetTime and GetTime() or 0
    if now - guildAt < 10 then return end
    guildAt = now
    for i = 1, GetNumGuildMembers() or 0 do
        local ok, name = pcall(GetGuildRosterInfo, i)
        if ok and name then Roster.Learn(name) end
    end
end
Roster.LearnGroup, Roster.LearnGuild = LearnGroup, LearnGuild
FT.On("GROUP_ROSTER_UPDATE", LearnGroup)
FT.On("GUILD_ROSTER_UPDATE", LearnGuild)
FT.On("PLAYER_LOGIN", function() Names(); LearnGroup(); LearnGuild() end)
Roster.Short = Short

local function MyHello()
    local _, class = UnitClass("player")
    -- the last field: how fresh our copy of the officers' settings is (Live/Share.lua), so an officer can catch us up
    -- v0.5: your spec (the one you picked on BiS, or your class's usual one), so officers' copies place you
    local spec = FT.Team and FT.Team.MySpec() or ""
    -- v1.5: when you locked your spec in ("" if not)
    local lock = FT.S and FT.S.specLock
    -- (Update 20) your second spec ("" if none): epics for it once nobody's main spec gets a real upgrade
    -- and when you set it (it counts once it's 6 hours old: nobody picks a second spec as an epic drops)
    local flex = FT.Team and FT.Team.MyFlex and FT.Team.MyFlex() or ""
    local flexTs = flex ~= "" and FT.S and FT.S.flexTs or nil
    return table.concat({ "H", tostring(FT.VERSION), class or "", tostring(UnitLevel("player") or 0), tostring(FT.Share and FT.Share.Stamp() or 0), spec or "", lock and tostring(lock) or "", tostring(FT.BUILD or 0), flex or "", flexTs and tostring(flexTs) or "" }, "\t")
end

-- say hello on a channel, at most once a minute there
function Roster.Hello(channel, force)
    local now = GetTime and GetTime() or 0
    if not force and now - (lastSent[channel] or 0) < 60 then return end
    lastSent[channel] = now
    Comm.Send(MyHello(), channel)
end

-- write someone down (or update them)
-- heard from this session (their copy is running right now)
function Roster.Heard(name) return seenThisSession[Short(name)] or Short(name) == FT.Me() end
-- (Update 10) the copies running right now: yours and every one heard this session. Every copy answers a newcomer,
-- so everyone online counts the same
function Roster.OnlineNow()
    -- (someone heard who has since logged off drops out, once the guild list has been read)
    local known = FT.Officers and FT.Officers.online and next(FT.Officers.online) ~= nil
    local n = 1
    for name in pairs(seenThisSession) do
        if name ~= FT.Me() and (not known or FT.Officers.Online(name)) then n = n + 1 end
    end
    return n
end

function Roster.Note(name, class, level, ver, how, spec, lock, build, flex, flexTs)
    if not (FT.db and name) then return end
    local short = Short(name)
    local r = FT.db.roster[short] or { first = FT.Time() }
    r.class = (class and class ~= "") and class or r.class
    r.level = tonumber(level) or r.level
    if ver and ver ~= r.ver then r.build = nil end
    r.ver = ver or r.ver
    if build then r.build = build end
    r.seen = FT.Time()
    r.how = how or r.how
    -- (Update 14) an older copy may still send a spec we've retired: its replacement
    if spec and FT.RETIRED_SPECS and FT.RETIRED_SPECS[spec] then spec = FT.RETIRED_SPECS[spec] end
    if spec and spec ~= "" then r.spec = spec end
    -- v1.5: their spec lock, from their hello (false: not locked)
    if lock ~= nil then r.locked = lock or nil end
    -- (Update 20) their second spec, from their hello ("": none; an older copy sends nothing and changes nothing)
    if flex ~= nil then
        r.flex = (flex ~= "" and flex ~= r.spec) and flex or nil
        r.flexTs = r.flex and (tonumber(flexTs or "") or r.flexTs or FT.Time()) or nil
    end
    FT.db.roster[short] = r
    FT.Fire("FT_ROSTER_CHANGED", short)
    return r
end

function Roster.List()
    local out = {}
    for name, r in pairs(FT.db and FT.db.roster or {}) do out[#out + 1] = name end
    table.sort(out, function(a, b)
        local ra, rb = FT.db.roster[a], FT.db.roster[b]
        if (ra.seen or 0) ~= (rb.seen or 0) then return (ra.seen or 0) > (rb.seen or 0) end
        return a < b
    end)
    return out
end

function Roster.Count()
    local n = 0
    for _ in pairs(FT.db and FT.db.roster or {}) do n = n + 1 end
    return n
end

-- a version newer than ours somewhere: one quiet chat line per session
local toldNewer
-- "0.10.2026..." newer than "0.9.2026...": number by number
local function Newer(a, b)
    local x = {}
    for n in tostring(a):gmatch("%d+") do x[#x + 1] = tonumber(n) end
    local y = {}
    for n in tostring(b):gmatch("%d+") do y[#y + 1] = tonumber(n) end
    for i = 1, math.max(#x, #y) do
        if (x[i] or 0) ~= (y[i] or 0) then return (x[i] or 0) > (y[i] or 0) end
    end
    return false
end
Roster.Newer = Newer
-- (Update 2) a whole copy: its number first, then (same number) its build
function Roster.NewerCopy(verA, buildA, verB, buildB)
    if Newer(verA, verB) then return true end
    if Newer(verB, verA) then return false end
    return (tonumber(buildA) or 0) > (tonumber(buildB) or 0)
end

Comm.On("H", function(f, sender, channel)
    local short = Short(sender)
    if not short or short == FT.Me() then return end
    Roster.Note(short, f[3], f[4], f[2], "addon", f[6], tonumber(f[7] or "") or false, tonumber(f[8] or ""), f[9], f[10])
    -- an older copy of the officers' settings: an officer online whispers what's newer (a little later, after the
    -- hello's own answer)
    if FT.Share and FT.Officers.IsMe() and (tonumber(f[5]) or 0) < FT.Share.Stamp() then
        C_Timer.After(3 + math.random() * 4, function() FT.Share.CatchUp(sender, f[5]) end)
    end
    -- a newcomer: answer with our own hello, so they get us too
    if not seenThisSession[short] then
        seenThisSession[short] = true
        FT.Fire("FT_NEWCOMER", short, channel)
        if channel == "GUILD" or channel == "RAID" or channel == "PARTY" then
            C_Timer.After(2 + math.random() * 6, function() Roster.Hello(channel) end)
        end
    end
    -- (Update 2) someone runs a newer number: tell them once per login, short (data-only refreshes don't count)
    if not toldNewer and f[2] and FT.VERSION ~= "dev" and Newer(f[2], FT.VERSION) then
        toldNewer = true
        FT.Print(string.format(FT.L["|cffff6060Update %s is out|r (you have %s). Update it in CurseForge (not WowUp), then type /reload. Feedback: our Discord or Petco."],
            tostring(f[2]):match("^[%d%.]+") or f[2], tostring(FT.VERSION)))
    end
end)

FT.On("PLAYER_LOGIN", function()
    -- yourself first
    local _, class = UnitClass("player")
    Roster.Note(FT.Me(), class, UnitLevel("player"), FT.VERSION, "me", FT.Team and FT.Team.MySpec(), nil, FT.BUILD)
    C_Timer.After(8, function() Roster.Hello("GUILD", true) end)
end)

-- joining a raid: hello to the raid (not during a fight: the queue holds it)
local pending
FT.On("GROUP_ROSTER_UPDATE", function()
    if not (IsInRaid and IsInRaid()) or pending then return end
    pending = true
    C_Timer.After(5, function()
        pending = false
        if IsInRaid() then Roster.Hello("RAID") end
    end)
end)
