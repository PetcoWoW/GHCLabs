-- GHCLabs: who is an officer. The top two guild ranks (the Guild Master and the rank under it: the guild's
-- leaders), read from the game's own guild roster, never from a message, are always officers. The leaders can
-- make anyone else an officer from inside the addon (Officer, People): that list is shared, and only taken from
-- a leader (the game's roster says so). Everyone else is a raider.
local ADDON, FT = ...

local Officers = {}
FT.Officers = Officers

Officers.TOP_RANKS = 2 -- rank index 0 (Guild Master) and 1
local ranks = {}        -- short name -> rank index, from the guild roster
local myRank

local function Secret(v) return issecretvalue and issecretvalue(v) end

local function Short(name) return FT.Roster and FT.Roster.Short(name) or name end

local function ReadMine()
    if not (IsInGuild and IsInGuild() and GetGuildInfo) then myRank = nil return end
    local ok, _, _, rankIndex = pcall(GetGuildInfo, "player")
    if ok and type(rankIndex) == "number" and not Secret(rankIndex) then myRank = rankIndex end
end

local function ReadRoster()
    if not (GetNumGuildMembers and GetGuildRosterInfo) then return end
    local n = GetNumGuildMembers() or 0
    for i = 1, n do
        local ok, name, rankName, rankIndex, level, _, _, _, _, online = pcall(GetGuildRosterInfo, i)
        if ok and name and not Secret(name) and type(rankIndex) == "number" then
            local s = Short(name)
            -- (v1.11) rank name and level: bank alts and low alts stay off the raid lists (Team.LooksLikeAlt)
            Officers.info = Officers.info or {}
            Officers.info[s] = { rank = type(rankName) == "string" and not Secret(rankName) and rankName or nil,
                level = type(level) == "number" and not Secret(level) and level or nil }
            if FT.Comm and FT.Comm.Heard then FT.Comm.Heard(name) end
            ranks[s] = rankIndex
            Officers.online = Officers.online or {}
            Officers.online[s] = online and true or nil
        end
    end
end

-- (v1.11) what the guild roster says about someone: { rank = rank name, level }
function Officers.Info(name)
    local s = Short(name)
    if not (Officers.info and Officers.info[s]) then ReadRoster() end
    return Officers.info and Officers.info[s]
end

-- the officers the leaders added in the addon
local function Added()
    local o = FT.db and FT.db.shared and FT.db.shared.officers
    return o and o.names or {}
end
local function IsAdded(s)
    for _, n in ipairs(Added()) do if n == s then return true end end
    return false
end

-- a guild leader: the top two ranks, by the game's guild roster
function Officers.IsLeaderMe()
    if myRank == nil then ReadMine() end
    return myRank ~= nil and myRank < Officers.TOP_RANKS
end
function Officers.IsLeader(name)
    local s = Short(name)
    if s == FT.Me() then return Officers.IsLeaderMe() end
    local r = ranks[s]
    if r == nil then ReadRoster(); r = ranks[s] end
    return r ~= nil and r < Officers.TOP_RANKS
end

-- am I an officer? (a leader, or made one)
function Officers.IsMe()
    return Officers.IsLeaderMe() or IsAdded(FT.Me())
end

-- is this player an officer?
function Officers.Is(name)
    return Officers.IsLeader(name) or IsAdded(Short(name))
end

-- every officer: { name, leader = true or nil }, leaders first
function Officers.List()
    local out, seen = {}, {}
    for s, r in pairs(ranks) do
        if r < Officers.TOP_RANKS then out[#out + 1] = { name = s, leader = true }; seen[s] = true end
    end
    if Officers.IsLeaderMe() and not seen[FT.Me()] then
        out[#out + 1] = { name = FT.Me(), leader = true }; seen[FT.Me()] = true
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    local added = {}
    for _, n in ipairs(Added()) do if not seen[n] then added[#added + 1] = { name = n } end end
    table.sort(added, function(a, b) return a.name < b.name end)
    for _, a in ipairs(added) do out[#out + 1] = a end
    return out
end

-- a leader makes someone an officer, or not: shared with the guild ("F ts name,name")
local function SendOfficers(channel, target)
    local o = FT.db.shared.officers
    FT.Comm.Send(table.concat({ "F", tostring(o.ts), table.concat(o.names, ",") }, "\t"), channel, target)
end
Officers.Send = SendOfficers
function Officers.Set(name, on)
    if not (FT.db and Officers.IsLeaderMe() and name and name ~= "") then return false end
    name = Short(name)
    if Officers.IsLeader(name) then return false end
    local o = FT.db.shared.officers
    local names = {}
    for _, n in ipairs(o.names) do if n ~= name then names[#names + 1] = n end end
    if on then names[#names + 1] = name end
    table.sort(names)
    o.names, o.ts = names, math.max(FT.Time(), (o.ts or 0) + 1)
    SendOfficers("GUILD")
    FT.Fire("FT_RANKS_CHANGED")
    return true
end
FT.Comm.On("F", function(f, sender)
    if not Officers.IsLeader(sender) then return end
    local ts = tonumber(f[2])
    local o = FT.db and FT.db.shared.officers
    if not (ts and o) or ts <= (o.ts or 0) then return end
    local names = {}
    for n in (f[3] or ""):gmatch("[^,]+") do names[#names + 1] = n end
    o.names, o.ts = names, ts
    FT.Fire("FT_RANKS_CHANGED")
end)

-- in the guild at all, by the guild roster
function Officers.InGuild(name)
    local s = Short(name)
    if s == FT.Me() then return IsInGuild and IsInGuild() or false end
    if ranks[s] == nil then ReadRoster() end
    return ranks[s] ~= nil
end

-- online now, by the guild roster
function Officers.Online(name)
    return Officers.online and Officers.online[Short(name)] or false
end

FT.On("PLAYER_LOGIN", function()
    ReadMine()
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) elseif GuildRoster then pcall(GuildRoster) end
end)

FT.On("GUILD_ROSTER_UPDATE", function()
    ReadMine()
    ReadRoster()
    FT.Fire("FT_RANKS_CHANGED")
end)
FT.On("PLAYER_GUILD_UPDATE", function() ReadMine() end)

-- keep the roster fresh while the window is open (the game answers at most every 10 s)
C_Timer.NewTicker(60, function()
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
end)
