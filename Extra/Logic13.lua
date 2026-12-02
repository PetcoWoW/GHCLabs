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
    entry.w = time()
    r.list[#r.list + 1] = entry
    if #r.list > MAX then table.remove(r.list, 1) end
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
    if event == "CHAT_MSG_ADDON" and (...) ~= FT.Comm.PREFIX then return end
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
function Rec.Start()
    local r = DB()
    if not r then return end
    if r.on then FT.Print(RED .. L["already recording."] .. "|r " .. L["/ghc record again to stop."]) return end
    r.on = true
    r.started = time()
    r.version = FT.VERSION
    r.me = UnitName("player")
    local x = SNAP.PLAYER_ENTERING_WORLD()
    -- what the game's meter can tell (decides how tanks and healers can be graded)
    x.meterTypes = Keep(Enum and Enum.DamageMeterType, 1)
    x.meterSessions = Keep(Enum and Enum.DamageMeterSessionType, 1)
    Add({ e = "START", a = { n = 0 }, x = x })
    -- kept apart too: the list drops its oldest once it's full
    r.start = r.list[#r.list]
    FT.Print(RED .. L["RECORDING."] .. "|r " .. L["Play as usual. A red REC shows on the minimap button while it's on. When you're done, type /ghc record again."])
    Indicate()
end
function Rec.Stop()
    local r = DB()
    if not r then return end
    if not r.on then FT.Print(L["not recording. /ghc record starts it."]) return end
    Add({ e = "STOP", a = { n = 0 } })
    r.on = false
    r.toSend = #r.list
    Indicate()
    -- the game only writes it to the file on a reload or logout: do the reload for them (not in a fight)
    if ReloadUI and not (InCombatLockdown and InCombatLockdown()) then
        FT.Print(RED .. L["RECORDING STOPPED."] .. "|r " .. string.format(L["%d events. Saving: the game reloads in 3 seconds."], #r.list))
        C_Timer.After(3, function() if not (InCombatLockdown and InCombatLockdown()) then ReloadUI() end end)
    else
        FT.Print(RED .. L["RECORDING STOPPED."] .. "|r " .. string.format(L["%d events. Type /reload to save them."], #r.list))
    end
end
function Rec.Clear()
    local r = DB()
    if r then r.list = {}; r.start = nil; r.toSend = nil end
    FT.Print(L["recording cleared."])
end

local slash = SlashCmdList["GHCLABS"]
SlashCmdList["GHCLABS"] = function(msg)
    local m = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    -- (v1.9) /ghc record (or rec, recording) switches it; "record on" / "record off" say which
    if m == "record clear" or m == "rec clear" then Rec.Clear() return end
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
    if Rec.On() then
        FT.Print(RED .. L["STILL RECORDING"] .. "|r " .. string.format(L["(%d events). /ghc record to stop."], Rec.Count()))
    elseif r and r.toSend then
        -- just saved: where the file is, once
        FT.Print(RED .. L["RECORDING SAVED."] .. "|r " .. L["Send this file to Jay: your WoW Forever folder, then WTF, Account, your account name, SavedVariables, GHCLabs.lua"])
        r.toSend = nil
    end
end)
-- leaving a dungeon or raid while it records: a reminder it's still on
local wasIn
FT.On("PLAYER_ENTERING_WORLD", function()
    local inside = IsInInstance and IsInInstance()
    if wasIn and not inside and Rec.On() then
        FT.Print(RED .. L["STILL RECORDING."] .. "|r " .. L["Done for now? Type /ghc record to stop and save it."])
    end
    wasIn = inside
end)
