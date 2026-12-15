-- GHCLabs: the recorder (v1.8). /ghc record, and play as usual: every game event the addon listens to, what the
-- game answers about loot rolls and loot history at that moment, every addon message we send (with what the game
-- said back), and any error in our code, go into the saved data (GHCLabsDB.rec, the last 6000). /ghc record again
-- to stop. The file is WTF\Account\<account>\SavedVariables\GHCLabs.lua; tools/test/replay.py plays it back
-- through the addon in the test harness, so the tests run on what Forever really does.
--   Nothing is sent or shown while recording, besides the one chat line that says it's on.
local ADDON, FT = ...
local L = FT.L

local Rec = {}
FT.Rec = Rec

local MAX = 6000
-- loud events the addon hears but a recording doesn't need every one of: at most one every n seconds
local THROTTLE = { GUILD_ROSTER_UPDATE = 30, GUILDBANKBAGSLOTS_CHANGED = 5, PLAYER_EQUIPMENT_CHANGED = 1 }
-- (v1.9) and ones it doesn't need at all: the first real recordings were mostly these, full in 35 minutes
local SKIP = { UNIT_POWER_UPDATE = true, GET_ITEM_INFO_RECEIVED = true, UNIT_SPELLCAST_START = true,
    UNIT_SPELLCAST_STOP = true, UNIT_SPELLCAST_SUCCEEDED = true, UNIT_SPELLCAST_FAILED = true,
    UNIT_SPELLCAST_INTERRUPTED = true, UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_CHANNEL_STOP = true,
    BAG_UPDATE_DELAYED = true, UNIT_RESISTANCES = true, PLAYER_INTERACTION_MANAGER_FRAME_SHOW = true,
    PLAYER_INTERACTION_MANAGER_FRAME_HIDE = true, UNIT_AURA = true, UNIT_HEALTH = true }
local last = {}

local function DB()
    local db = FT.db
    if not db then return nil end
    db.rec = type(db.rec) == "table" and db.rec or { on = false, list = {} }
    db.rec.list = db.rec.list or {}
    return db.rec
end
function Rec.On() local r = DB() return r and r.on or false end
function Rec.Count() local r = DB() return r and #r.list or 0 end

-- a value as saved data can keep it: plain values as they are, tables a few levels deep, the rest as words
local function Secret(v) return issecretvalue and issecretvalue(v) end
local function Keep(v, depth)
    if Secret(v) then return "<secret>" end
    local t = type(v)
    if t == "string" then return #v > 300 and v:sub(1, 300) or v end
    if t == "number" or t == "boolean" or t == "nil" then return v end
    if t == "table" then
        if (depth or 0) >= 4 then return "<table>" end
        local out, n = {}, 0
        for k, x in pairs(v) do
            n = n + 1
            if n > 60 then out["..."] = true break end
            local kk = (type(k) == "string" or type(k) == "number") and k or tostring(k)
            out[kk] = Keep(x, (depth or 0) + 1)
        end
        return out
    end
    return "<" .. t .. ">"
end
local function Pack(...)
    local n = select("#", ...)
    local out = { n = n }
    for i = 1, math.min(n, 16) do out[i] = Keep((select(i, ...)), 1) end
    return out
end
local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local res = { pcall(fn, ...) }
    if not res[1] then return { err = tostring(res[2]) } end
    table.remove(res, 1)
    return Pack(unpack(res))
end

local function Add(entry)
    local r = DB()
    if not (r and r.on) then return end
    entry.t = GetTime and math.floor(GetTime() * 1000 + 0.5) / 1000 or 0
    entry.w = FT.Time()
    r.list[#r.list + 1] = entry
    -- (Update 19, the performance pass) full: the oldest 500 go at once (one at a time shifted all 6000 on every
    -- event once it was full)
    if #r.list > MAX then
        local keep, n = {}, #r.list
        for i = 501, n do keep[#keep + 1] = r.list[i] end
        r.list = keep
    end
end

-- what the game says, right when it matters
local SNAP = {
    START_LOOT_ROLL = function(rollID)
        return { link = Call(GetLootRollItemLink, rollID), info = Call(GetLootRollItemInfo, rollID), left = Call(GetLootRollTimeLeft, rollID) }
    end,
    LOOT_HISTORY_UPDATE_DROP = function(enc, list)
        return { drop = C_LootHistory and Call(C_LootHistory.GetSortedInfoForDrop, enc, list) }
    end,
    LOOT_HISTORY_UPDATE_ENCOUNTER = function(enc)
        return { info = C_LootHistory and Call(C_LootHistory.GetInfoForEncounter, enc),
            drops = C_LootHistory and Call(C_LootHistory.GetSortedDropsForEncounter, enc) }
    end,
    PLAYER_ENTERING_WORLD = function() return { inst = Call(GetInstanceInfo), loot = Call(C_PartyInfo and C_PartyInfo.GetLootMethod or GetLootMethod) } end,
    ZONE_CHANGED_NEW_AREA = function() return { inst = Call(GetInstanceInfo) } end,
    GROUP_ROSTER_UPDATE = function()
        return { n = Call(GetNumGroupMembers), raid = Call(IsInRaid), loot = Call(C_PartyInfo and C_PartyInfo.GetLootMethod or GetLootMethod) }
    end,
    ENCOUNTER_START = function() return { inProgress = Call(IsEncounterInProgress) } end,
}

function Rec.Event(event, ...)
    if SKIP[event] then return end
    -- other addons' messages: not ours to keep
    if event == "CHAT_MSG_ADDON" and not FT.Comm.PREFIXES[(...)] then return end
    if THROTTLE[event] then
        local now = GetTime and GetTime() or 0
        if last[event] and now - last[event] < THROTTLE[event] then return end
        last[event] = now
    end
    local e = { e = event, a = Pack(...) }
    local snap = SNAP[event]
    if snap then
        local ok, x = pcall(snap, ...)
        e.x = ok and x or { err = tostring(x) }
    end
    Add(e)
end
-- an addon message we sent: where, and what the game said back
function Rec.Sent(m, ok, res)
    Add({ e = "SENT", a = { n = 4, m.channel, m.target, (m.text or ""):sub(1, 200), ok and Keep(res, 1) or ("error: " .. tostring(res)) } })
end
-- an error in one of our handlers
function Rec.Error(event, err)
    Add({ e = "ERROR", a = { n = 2, event, tostring(err):sub(1, 400) } })
end
-- (v1.10) something of ours worth seeing in a recording (a click on our roll buttons and what the game did with it):
-- kept as GHC_<kind>, which the replay reads but doesn't play as a game event
function Rec.Note(kind, ...)
    if not Rec.On() then return end
    Add({ e = "GHC_" .. kind, a = Pack(...) })
end

-- (v1.10) who's around: the group's names (on start and whenever who's in it changes) and the guild's (on start),
-- so a recording says which players had the addon and which didn't
local function Short(n) return FT.Roster and FT.Roster.Short and FT.Roster.Short(n) or n end
local lastGroup
local function GroupNames()
    local out = {}
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    local raid = IsInRaid and IsInRaid()
    for i = 1, n do
        local unit = raid and ("raid" .. i) or (i == 1 and "player" or ("party" .. (i - 1)))
        local ok, name, lastName = pcall(UnitName, unit)
        if ok and name and not Secret(name) then
            local ok2, _, cls = pcall(UnitClass, unit)
            -- (v1.10) and every spelling the game gave: UnitName's two parts and the raid list's name
            local rn = raid and GetRaidRosterInfo and select(2, pcall(GetRaidRosterInfo, i)) or ""
            out[#out + 1] = (FT.Roster.UnitKey(unit) or Short(name)) .. ":" .. ((ok2 and type(cls) == "string") and cls or "")
                .. ":" .. tostring(name) .. "/" .. tostring(lastName or "") .. "/" .. tostring(Secret(rn) and "?" or rn or "")
        end
    end
    table.sort(out)
    return out
end
local function SnapGroup(force)
    if not Rec.On() then return end
    local g = GroupNames()
    local sig = table.concat(g, ",")
    if sig == lastGroup and not force then return end
    lastGroup = sig
    -- which of them we've heard from (they run GHCLabs)
    local has = {}
    for _, x in ipairs(g) do
        local who = x:match("^[^:]+")
        if FT.Roster and FT.Roster.Heard and FT.Roster.Heard(who) and who ~= FT.Me() then has[#has + 1] = who end
    end
    Add({ e = "GHC_GROUP", a = { n = 2, sig, table.concat(has, ",") } })
end
local function SnapGuild()
    if not (Rec.On() and GetNumGuildMembers and GetGuildRosterInfo) then return end
    local out = {}
    for i = 1, math.min(GetNumGuildMembers() or 0, 1000) do
        local ok, name, _, rankIndex = pcall(GetGuildRosterInfo, i)
        if ok and name and not Secret(name) then out[#out + 1] = Short(name) .. ":" .. tostring(rankIndex or "") end
    end
    Add({ e = "GHC_GUILD", a = { n = 1, table.concat(out, ",") } })
end
-- (Update 8 bug check) a 40-player raid forming sends dozens of these: one snapshot 2 seconds after the last burst
local snapPending = false
FT.On("GROUP_ROSTER_UPDATE", function()
    if not Rec.On() or snapPending then return end
    snapPending = true
    C_Timer.After(2, function() snapPending = false; SnapGroup() end)
end)
-- the game blocking something of ours (a roll from our buttons, if Forever protects it): worth knowing
for _, ev in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do
    FT.On(ev, function(who, what)
        if who == ADDON or who == "GHCLabs" then
            if Rec.On() then Rec.Note("BLOCKED", ev, tostring(what)) end
        end
    end)
end

-- every game event the addon hears (FT_ events are ours: not recorded)
local fire = FT.Fire
function FT.Fire(event, ...)
    if Rec.On() and type(event) == "string" and not event:find("^FT_") then
        local ok, err = pcall(Rec.Event, event, ...)
        if not ok and geterrorhandler then geterrorhandler()(err) end
    end
    return fire(event, ...)
end

-- (v1.9) testers couldn't tell it was on: a red REC on the minimap button and on the loot window while it records,
-- and loud chat lines when it starts and stops
local function Indicate()
    local on = Rec.On()
    local mb = _G.GHCLabsMinimapButton
    if mb then
        if not mb.rec then
            mb.rec = mb:CreateFontString(nil, "OVERLAY")
            mb.rec:SetFont(FT.UI.FONT, 9, "OUTLINE")
            mb.rec:SetPoint("BOTTOM", mb, "BOTTOM", 0, -2)
            mb.rec:SetText("|cffff3030REC|r")
        end
        mb.rec:SetShown(on)
    end
    FT.Fire("FT_LOOTWIN")
end
Rec.Indicate = Indicate

local RED = "|cffff3030"
function Rec.Start(auto)
    local r = DB()
    if not r then return end
    if r.on then if not auto then FT.Print(RED .. L["already recording."] .. "|r " .. L["/ghc record again to stop."]) end return end
    r.on = true
    r.auto = auto and true or nil
    r.started = FT.Time()
    r.version = FT.VERSION
    r.me = UnitName("player")
    local x = SNAP.PLAYER_ENTERING_WORLD()
    -- what the game's meter can tell (decides how tanks and healers can be graded)
    x.meterTypes = Keep(Enum and Enum.DamageMeterType, 1)
    x.meterSessions = Keep(Enum and Enum.DamageMeterSessionType, 1)
    x.auto = auto and true or nil
    Add({ e = "START", a = { n = 0 }, x = x })
    -- kept apart too: the list drops its oldest once it's full
    r.start = r.list[#r.list]
    lastGroup = nil
    SnapGroup(true)
    SnapGuild()
    if auto then
        FT.Print(L["recording this group for the guild's test (until Dec 17). Nothing to do."])
    else
        FT.Print(RED .. L["RECORDING."] .. "|r " .. L["Play as usual. A red REC shows on the minimap button while it's on. Done? Right-click the minimap button (or /ghc record)."])
    end
    Indicate()
end
function Rec.Stop(auto)
    local r = DB()
    if not r then return end
    if not r.on then if not auto then FT.Print(L["not recording. /ghc record starts it."]) end return end
    Add({ e = "STOP", a = { n = 0 } })
    -- stopped by hand during an automatic one: not again until this group or dungeon is over
    if r.auto and not auto then Rec.skipAuto = true end
    r.on = false
    r.auto = nil
    -- the "send this file" line at the next login: for ones started by hand (the automatic ones: Jay asks)
    r.toSend = (not auto) and #r.list or r.toSend
    Indicate()
    if auto then
        FT.Print(L["recording paused until your next group. It saves when you log out or /reload."])
        return
    end
    -- the game writes it to the file on a reload or logout: say so (no reload forced on anyone mid-dungeon)
    FT.Print(RED .. L["RECORDING STOPPED."] .. "|r " .. string.format(L["%d events. Type /reload (or log out) to save it, then send the file."], #r.list))
end
function Rec.Clear()
    local r = DB()
    if r then r.list = {}; r.start = nil; r.toSend = nil end
    FT.Print(L["recording cleared."])
end

local slash = SlashCmdList["GHCLABS"]
SlashCmdList["GHCLABS"] = function(msg)
    local m = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    -- (v1.11, the guild test) raiders can't switch the test's recording off or wipe it by accident; officers can
    if m:find("^rec") and Rec.Locked(m:find("clear") or m:find("never")) then
        FT.Print(L["this records the guild test on its own until Dec 17 and stops by itself. Nothing to do."])
        return
    end
    -- (v1.9) /ghc record (or rec, recording) switches it; "record on" / "record off" say which
    if m == "record clear" or m == "rec clear" then Rec.Clear() return end
    -- (v1.10) no automatic recording on this character (a manual one still works)
    if m == "record never" or m == "rec never" then
        local r = DB()
        if r then r.autoNever = true end
        if Rec.On() then Rec.Stop() end
        FT.Print(L["automatic recording is off for you. /ghc record still records by hand."])
        return
    end
    local w, arg = m:match("^(rec%a*)%s*(%a*)$")
    if w and (w == "rec" or w == "record" or w == "recording") then
        if arg == "on" or arg == "start" then Rec.Start()
        elseif arg == "off" or arg == "stop" then Rec.Stop()
        elseif Rec.On() then Rec.Stop() else Rec.Start() end
        return
    end
    return slash(msg)
end

FT.On("PLAYER_LOGIN", function()
    local r = DB()
    C_Timer.After(1, Indicate)
    if Rec.On() and r.auto then
        -- an automatic one: it carries on or pauses by itself in a moment
    elseif Rec.On() then
        FT.Print(RED .. L["STILL RECORDING"] .. "|r " .. string.format(L["(%d events). Right-click the minimap button to stop."], Rec.Count()))
    elseif r and r.toSend then
        -- just saved: where the file is, once
        FT.Print(RED .. L["RECORDING SAVED."] .. "|r " .. L["Send this file to Jay: your WoW Forever folder, then WTF, Account, your account name, SavedVariables, GHCLabs.lua"])
        r.toSend = nil
    end
end)
-- leaving a dungeon or raid while it records by hand: a reminder it's still on
local wasIn
FT.On("PLAYER_ENTERING_WORLD", function()
    local inside = IsInInstance and IsInInstance()
    local r = DB()
    if wasIn and not inside and Rec.On() and not (r and r.auto) then
        FT.Print(RED .. L["STILL RECORDING."] .. "|r " .. L["Done for now? Right-click the minimap button to stop."])
    end
    wasIn = inside
end)

---------------------------------------------------------------------------
-- (v1.10) Automatic recording for the launch: no time left for test sessions, so the first raids are the test.
-- Until Dec 17 (through the first raid week), it records by itself whenever you're in a raid group, or in a group
-- inside a dungeon or raid, and pauses when that's over. Solo play is never recorded. /ghc record never: off.
---------------------------------------------------------------------------
Rec.AUTO_UNTIL = 1797465600   -- 2026-12-17 00:00 UTC
-- (v1.11) the guild test: a raider can't stop the automatic recording (or wipe or turn it off for good) by accident.
-- wipe = true: clearing or "never", which are blocked for raiders the whole test, recording or not.
function Rec.Locked(wipe)
    if FT.Time() >= Rec.AUTO_UNTIL then return false end
    if FT.Officers and FT.Officers.IsMe and FT.Officers.IsMe() then return false end
    if wipe then return true end
    local r = DB()
    return Rec.On() and r and r.auto and true or false
end
-- (Update 19, the performance pass) only inside a dungeon or raid, in a group: a raid group standing in town after
-- the raid kept it recording until the group broke up
function Rec.Wanted()
    if FT.Time() >= Rec.AUTO_UNTIL then return false end
    if not ((IsInRaid and IsInRaid()) or (IsInGroup and IsInGroup())) then return false end
    local _, kind = GetInstanceInfo()
    return kind == "party" or kind == "raid"
end
-- (Update 19) the guild test is over: three days after it, an automatic recording is cleared from the saved file
-- (it was most of it, read and written at every login, /reload and logout). One made by hand stays until it's sent.
Rec.CLEAR_AFTER = Rec.AUTO_UNTIL + 3 * 86400   -- 2026-12-20 00:00 UTC
function Rec.ClearOld()
    local r = DB()
    if not r or FT.Time() < Rec.CLEAR_AFTER then return end
    if r.on and r.auto then r.on, r.auto = false, nil end
    if r.on or r.toSend then return end
    local manual = false
    for _, e in ipairs(r.list) do if e.e == "START" and not (e.x and e.x.auto) then manual = true break end end
    if manual and #r.list > 0 then return end
    if #r.list > 0 or r.start then r.list, r.start = {}, nil end
end
FT.On("PLAYER_LOGIN", function() pcall(Rec.ClearOld) end)
local function AutoCheck()
    local r = DB()
    if not r or r.autoNever then return end
    local want = Rec.Wanted()
    if not want then
        Rec.skipAuto = nil
        if r.on and r.auto then Rec.Stop(true) end
        return
    end
    if not r.on and not Rec.skipAuto then Rec.Start(true) end
end
Rec.AutoCheck = AutoCheck
local autoSoon
local function AutoSoon()
    if autoSoon then return end
    autoSoon = true
    C_Timer.After(3, function() autoSoon = false; AutoCheck() end)
end
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "ZONE_CHANGED_NEW_AREA" }) do FT.On(ev, AutoSoon) end
