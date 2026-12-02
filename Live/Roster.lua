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
local function Short(name)
    if not name or (issecretvalue and issecretvalue(name)) then return name end
    name = tostring(name)
    if Ambiguate then
        local ok, s = pcall(Ambiguate, name, "short")
        if ok and type(s) == "string" and s ~= "" then name = s end
    end
    return (name:match("^([^%s%-]+)")) or name
end
Roster.Short = Short

local function MyHello()
    local _, class = UnitClass("player")
    -- the last field: how fresh our copy of the officers' settings is (Live/Share.lua), so an officer can catch us up
    -- v0.5: your spec (the one you picked on BiS, or your class's usual one), so officers' copies place you
    local spec = FT.Team and FT.Team.MySpec() or ""
    -- v1.5: when you locked your spec in ("" if not)
    local lock = FT.S and FT.S.specLock
    return table.concat({ "H", tostring(FT.VERSION), class or "", tostring(UnitLevel("player") or 0), tostring(FT.Share and FT.Share.Stamp() or 0), spec or "", lock and tostring(lock) or "" }, "\t")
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
function Roster.Heard(name) return seenThisSession[Short(name)] or Short(name) == UnitName("player") end

function Roster.Note(name, class, level, ver, how, spec, lock)
    if not (FT.db and name) then return end
    local short = Short(name)
    local r = FT.db.roster[short] or { first = time() }
    r.class = (class and class ~= "") and class or r.class
    r.level = tonumber(level) or r.level
    r.ver = ver or r.ver
    r.seen = time()
    r.how = how or r.how
    if spec and spec ~= "" then r.spec = spec end
    -- v1.5: their spec lock, from their hello (false: not locked)
    if lock ~= nil then r.locked = lock or nil end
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

Comm.On("H", function(f, sender, channel)
    local short = Short(sender)
    if not short or short == UnitName("player") then return end
    Roster.Note(short, f[3], f[4], f[2], "addon", f[6], tonumber(f[7] or "") or false)
    -- an older copy of the officers' settings: an officer online whispers what's newer (a little later, after the
    -- hello's own answer)
    if FT.Share and FT.Officers.IsMe() and (tonumber(f[5]) or 0) < FT.Share.Stamp() then
        C_Timer.After(3 + math.random() * 4, function() FT.Share.CatchUp(sender, f[5]) end)
    end
    -- a newcomer: answer with our own hello, so they get us too
    if not seenThisSession[short] then
        seenThisSession[short] = true
        FT.Fire("FT_NEWCOMER", short, channel)
        if channel == "GUILD" or channel == "RAID" then
            C_Timer.After(2 + math.random() * 6, function() Roster.Hello(channel) end)
        end
    end
    if not toldNewer and f[2] and FT.VERSION ~= "dev" and Newer(f[2], FT.VERSION) then
        toldNewer = true
        FT.Print(string.format(FT.L["%s has a newer GHCLabs (%s): update in WowUp when you can."], short, f[2]))
    end
end)

FT.On("PLAYER_LOGIN", function()
    -- yourself first
    local _, class = UnitClass("player")
    Roster.Note(UnitName("player"), class, UnitLevel("player"), FT.VERSION, "me", FT.Team and FT.Team.MySpec())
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
