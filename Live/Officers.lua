-- GHCLabs: who is an officer. The top two guild ranks (the Guild Master and the rank under it), read from the
-- game's own guild roster, never from a message: a change an officer sends (a raid time, a star, a BiS pick) is
-- only taken when the game says its sender holds one of those ranks. Everyone else is a raider.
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
        local ok, name, _, rankIndex, _, _, _, _, _, online = pcall(GetGuildRosterInfo, i)
        if ok and name and not Secret(name) and type(rankIndex) == "number" then
            local s = Short(name)
            ranks[s] = rankIndex
            Officers.online = Officers.online or {}
            Officers.online[s] = online and true or nil
        end
    end
end

-- am I an officer?
function Officers.IsMe()
    if myRank == nil then ReadMine() end
    return myRank ~= nil and myRank < Officers.TOP_RANKS
end

-- is this player an officer, by the game's guild roster?
function Officers.Is(name)
    local s = Short(name)
    if s == UnitName("player") then return Officers.IsMe() end
    local r = ranks[s]
    if r == nil then ReadRoster(); r = ranks[s] end
    return r ~= nil and r < Officers.TOP_RANKS
end

-- in the guild at all, by the guild roster
function Officers.InGuild(name)
    local s = Short(name)
    if s == UnitName("player") then return IsInGuild and IsInGuild() or false end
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
