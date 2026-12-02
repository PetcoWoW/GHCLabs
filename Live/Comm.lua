-- GHCLabs: hidden addon messages between copies (C_ChatInfo.SendAddonMessage), the way Wolf's network sends them.
-- Forever blocks addon messages during a boss fight (Midnight's rules), so everything waits in a queue while a
-- fight or combat is on and goes out after it, one message every 0.3 s. Nothing is ever shown in chat.
local ADDON, FT = ...

local Comm = {}
FT.Comm = Comm

Comm.PREFIX = "GHCLabs"
local queue = {}
-- the messages a loot call rides on: the call, a close one waiting, Not for me, a trade
local URGENT = { K = true, C = true, NF = true, X = true }
local handlers = {}
local encounter = false
local restricted = false
local ticker

-- a fight, combat, or the game's own chat lockdown: hold everything
function Comm.Held()
    if encounter or restricted then return true end
    if IsEncounterInProgress and IsEncounterInProgress() then return true end
    if InCombatLockdown and InCombatLockdown() then return true end
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
        local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
        if ok and locked then return true end
    end
    return false
end

local function Flush()
    if #queue == 0 then
        if ticker then ticker:Cancel(); ticker = nil end
        return
    end
    if Comm.Held() or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    local m = table.remove(queue, 1)
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, Comm.PREFIX, m.text, m.channel, m.target)
    if FT.Rec and FT.Rec.On() then pcall(FT.Rec.Sent, m, ok, res) end
end

local function Start()
    if not ticker and C_Timer and C_Timer.NewTicker then ticker = C_Timer.NewTicker(0.3, Flush) end
end

-- channel: "GUILD", "RAID", "PARTY" or "WHISPER" (with target). The same message to the same place is only
-- queued once.
-- (v1.9) whoever we've heard from, by short name: the full name the game gave ("Jolly Forever"), so a whisper to a
-- raider on another realm reaches them
Comm.full = {}
function Comm.Full(name)
    if type(name) ~= "string" or name:find("[%s%-]") then return name end
    return Comm.full[name] or name
end
function Comm.Heard(full)
    if type(full) ~= "string" or (issecretvalue and issecretvalue(full)) or not full:find("[%s%-]") then return end
    local s = FT.Roster and FT.Roster.Short(full)
    if s and s ~= full then Comm.full[s] = full end
end

function Comm.Send(text, channel, target)
    if channel == "WHISPER" then target = Comm.Full(target) end
    if channel == "GUILD" and not (IsInGuild and IsInGuild()) then return end
    if channel == "RAID" and not (IsInRaid and IsInRaid()) then return end
    if channel == "PARTY" and not (IsInGroup and IsInGroup()) then return end
    for _, m in ipairs(queue) do
        if m.text == text and m.channel == channel and m.target == target then return end
    end
    -- (v1.8) a loot call can't wait behind a roster or a batch of links: it goes ahead of everything but other calls
    local kind = text:match("^([^\t]+)")
    if URGENT[kind] then
        local at = 1
        while queue[at] and queue[at].urgent do at = at + 1 end
        table.insert(queue, at, { text = text, channel = channel, target = target, urgent = true })
    else
        queue[#queue + 1] = { text = text, channel = channel, target = target }
    end
    Start()
end

-- the plain send, which test mode's seal doesn't touch (the message check uses it: it's meant to reach people)
Comm.Raw = Comm.Send

-- what a message starts with ("H" for hello) -> fn(fields, sender, channel)
-- more than one handler for a kind runs each in turn (newer features listen to older messages too)
function Comm.On(kind, fn)
    local old = handlers[kind]
    if old then handlers[kind] = function(...) old(...); fn(...) end else handlers[kind] = fn end
end

function Comm.Queued() return #queue end

FT.On("PLAYER_LOGIN", function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, Comm.PREFIX) end
end)

FT.On("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
    if prefix ~= Comm.PREFIX or type(text) ~= "string" then return end
    if issecretvalue and (issecretvalue(text) or issecretvalue(sender)) then return end
    local fields = {}
    for part in (text .. "\t"):gmatch("(.-)\t") do fields[#fields + 1] = part end
    Comm.Heard(sender)
    local fn = handlers[fields[1]]
    if fn then fn(fields, sender, channel) end
end)

FT.On("ENCOUNTER_START", function() encounter = true end)
FT.On("ENCOUNTER_END", function() encounter = false; Start() end)
FT.On("PLAYER_REGEN_ENABLED", function() Start() end)
-- the game says when its addon limits switch on and off (RCLootCouncil watches the same event)
-- Only the encounter (1) and challenge-mode (2) limits stop messages, as RCLootCouncil found (its mask 0x6); the
-- map limit inside instances doesn't.
local active = {}
FT.On("ADDON_RESTRICTION_STATE_CHANGED", function(kind, state)
    local E = Enum and Enum.AddOnRestrictionState
    if not (E and E.Active ~= nil) then return end
    active[kind] = (state == E.Active or state == E.Activating) or nil
    restricted = (active[1] or active[2]) and true or false
    if not restricted then Start() end
end)
