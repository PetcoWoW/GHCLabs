-- GHCLabs: hidden addon messages between copies (C_ChatInfo.SendAddonMessage), the way Wolf's network sends them.
-- Forever blocks addon messages during a boss fight (Midnight's rules), so everything waits in a queue while a
-- fight or combat is on and goes out after it. (v1.10) Within the game's limit: 10 a prefix, then 1 a second,
-- anything the game refuses tried again, loot calls on their own prefix. Nothing is ever shown in chat.
local ADDON, FT = ...

local Comm = {}
FT.Comm = Comm

Comm.PREFIX = "GHCLabs"
-- (v1.10) loot calls ride their own prefix: the game's limit is per prefix (10, then 1 a second), so a call never
-- waits behind a roster or gear update
Comm.PREFIX_CALL = "GHCLabsC"
Comm.PREFIXES = { [Comm.PREFIX] = true, [Comm.PREFIX_CALL] = true }
-- the messages a loot call rides on: the call, a close one waiting, Not for me, a trade
-- (Update 18) and the master-loot roll's Roll bar and Pass (a 20-second window), and an officer's raid call
-- jump the queue: a trade, a roll starting or done, who it went to and why (Update 20: XR, MD; the calls' K, C, NF went)
local URGENT = { X = true, MR = true, MD = true, XR = true, MP = true, RC = true }
local handlers = {}
local encounter = false
local restricted = false
local ticker
-- one queue and one allowance per prefix
local queues = { [Comm.PREFIX] = {}, [Comm.PREFIX_CALL] = {} }
local allow = {}
Comm.BURST, Comm.RATE = 10, 1
Comm.MAX = 255
Comm.CHUNK = 220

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

local function Now() return GetTime and GetTime() or 0 end
-- what the game answered, as its result code (older clients answer true/false)
local function Code(ok, res)
    if not ok then return 9 end
    if res == nil or res == true then return 0 end
    if res == false then return 9 end
    return tonumber(res) or 0
end
-- (v1.10) the game's answers, as BigWigs and ChatThrottleLib read them: 0 sent; 3 (too many), 8 (channel busy) and
-- 9 (an error) are worth another try in a moment; 11 (locked for a boss fight) waits for the lock to lift; the rest
-- (no such channel, not in a group, a bad message) won't ever go
local RETRY = { [3] = true, [8] = true, [9] = true }
local lockedUntil = 0
local function Allowance(prefix)
    local a = allow[prefix]
    local now = Now()
    if not a then a = { n = Comm.BURST, at = now }; allow[prefix] = a end
    a.n = math.min(Comm.BURST, a.n + (now - a.at) * Comm.RATE)
    a.at = now
    return a
end
local function Flush()
    local left = 0
    for _, q in pairs(queues) do left = left + #q end
    if left == 0 then
        if ticker then ticker:Cancel(); ticker = nil end
        return
    end
    if Comm.Held() or Now() < lockedUntil or not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    for prefix, q in pairs(queues) do
        local a = Allowance(prefix)
        if q[1] and a.n >= 1 then
            local m = q[1]
            local ok, res = pcall(C_ChatInfo.SendAddonMessage, prefix, m.text, m.channel, m.target)
            local code = Code(ok, res)
            if FT.Rec and FT.Rec.On() then pcall(FT.Rec.Sent, m, ok, ok and code or res) end
            if FT.TestLog then pcall(FT.TestLog.Sent, code, m) end
            if code == 0 then
                table.remove(q, 1)
                a.n = a.n - 1
            elseif RETRY[code] then
                -- the game's count and ours differ: wait for the allowance to come back
                a.n = 0
                m.tries = (m.tries or 0) + 1
                if m.tries > 30 then table.remove(q, 1); if FT.TestLog then pcall(FT.TestLog.Dropped) end end
            elseif code == 11 then
                lockedUntil = Now() + 2
            else
                table.remove(q, 1)
            end
        end
    end
end

local function Start()
    if not ticker and C_Timer and C_Timer.NewTicker then ticker = C_Timer.NewTicker(0.1, Flush) end
end

-- channel: "GUILD", "RAID", "PARTY" or "WHISPER" (with target). The same message to the same place is only
-- queued once.
-- (v1.10) a whisper reaches someone only as "First-Last" on Forever (Gargul whispers that way): Live/Roster.lua
-- works it out from the names this copy has seen
Comm.full = {}
function Comm.Full(name)
    if FT.Roster and FT.Roster.WhisperName then return FT.Roster.WhisperName(name) end
    return name
end
function Comm.Heard(full)
    if type(full) ~= "string" or (issecretvalue and issecretvalue(full)) then return end
    if FT.Roster and FT.Roster.Learn then FT.Roster.Learn(full) end
end

local partID = 0
local function Queue(text, channel, target)
    local kind = text:match("^([^\t]+)")
    local prefix = URGENT[kind] and Comm.PREFIX_CALL or Comm.PREFIX
    local q = queues[prefix]
    for _, m in ipairs(q) do
        if m.text == text and m.channel == channel and m.target == target then return end
    end
    q[#q + 1] = { text = text, channel = channel, target = target, urgent = URGENT[kind] or nil }
end
function Comm.Send(text, channel, target)
    if channel == "WHISPER" then target = Comm.Full(target) end
    if channel == "GUILD" and not (IsInGuild and IsInGuild()) then return end
    if channel == "RAID" and not (IsInRaid and IsInRaid()) then return end
    if channel == "PARTY" and not (IsInGroup and IsInGroup()) then return end
    if #text > Comm.MAX then
        -- (v1.10) longer than the game takes: in parts ("~", id, part, of, piece), put back together on arrival
        partID = (partID % 9999) + 1
        local id = tostring(partID) .. tostring(math.random(10, 99))
        local n = math.ceil(#text / Comm.CHUNK)
        for i = 1, n do
            Queue(table.concat({ "~", id, tostring(i), tostring(n), text:sub((i - 1) * Comm.CHUNK + 1, i * Comm.CHUNK) }, "\t"), channel, target)
        end
    else
        Queue(text, channel, target)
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

function Comm.Queued()
    local n = 0
    for _, q in pairs(queues) do n = n + #q end
    return n
end

FT.On("PLAYER_LOGIN", function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        for prefix in pairs(Comm.PREFIXES) do pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix) end
    end
end)

-- messages that came in parts, by sender and id, until every part is here
local parts = {}
local function Handle(text, channel, sender)
    local fields = {}
    for part in (text .. "\t"):gmatch("(.-)\t") do fields[#fields + 1] = part end
    if fields[1] == "~" then
        local key = tostring(sender) .. "|" .. tostring(fields[2])
        local i, n = tonumber(fields[3]), tonumber(fields[4])
        if not (i and n and n <= 40) then return end
        local b = parts[key] or { n = n, got = 0, at = Now() }
        parts[key] = b
        local piece = text:match("^~\t[^\t]*\t[^\t]*\t[^\t]*\t(.*)$") or ""
        if not b[i] then b[i] = piece; b.got = b.got + 1 end
        if b.got >= b.n then
            parts[key] = nil
            Handle(table.concat(b, "", 1, b.n), channel, sender)
        end
        -- parts that never finished: forgotten after two minutes
        for k, x in pairs(parts) do if Now() - x.at > 120 then parts[k] = nil end end
        return
    end
    local fn = handlers[fields[1]]
    if fn then fn(fields, sender, channel) end
end
FT.On("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
    if not Comm.PREFIXES[prefix] or type(text) ~= "string" then return end
    if issecretvalue and (issecretvalue(text) or issecretvalue(sender)) then return end
    Comm.Heard(sender)
    if FT.TestLog then pcall(FT.TestLog.Got, text) end
    Handle(text, channel, sender)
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
