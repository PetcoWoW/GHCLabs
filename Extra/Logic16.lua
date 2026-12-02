-- GHCLabs: (v1.10) combat logging for Warcraft Logs. Warcraft Logs has a Forever site (forever.warcraftlogs.com),
-- and every report starts from someone's combat log. An officer's copy turns the game's combat log on when they
-- walk into a raid, and off again when they leave (only if it turned it on: a log someone started by hand stays
-- on). Forever ignores logging requests for a few seconds after a loading screen (Forever Logs Companion found
-- about 10 in Ragefire Chasm), so it keeps asking for up to 30 seconds. Advanced combat logging goes on too: log
-- sites need it. /ghc combatlog off (or on) for your own copy.
-- (The game only picks up new files in the TOC after a full restart; this file was kept empty for that.)
local ADDON, FT = ...
local L = FT.L

local CL = {}
FT.CombatLog = CL
local started = false
local trying = 0

local function Wanted()
    if not (FT.Officers and FT.Officers.IsMe and FT.Officers.IsMe()) then return false end
    if FT.S and FT.S.combatLog == false then return false end
    local _, kind = GetInstanceInfo()
    return kind == "raid"
end
local function IsOn()
    if not LoggingCombat then return false end
    local ok, on = pcall(LoggingCombat)
    return ok and on and true or false
end
CL.IsOn = IsOn

local function Try(token)
    if token ~= trying or not Wanted() then return end
    if IsOn() then
        started = true
        FT.Print(L["combat log on for this raid (for Warcraft Logs). /ghc combatlog off to stop doing this."])
        return
    end
    if GetCVar and SetCVar and GetCVar("advancedCombatLogging") == "0" then pcall(SetCVar, "advancedCombatLogging", "1") end
    pcall(LoggingCombat, true)
    if CL.tries >= 15 then
        FT.Print(L["couldn't turn the combat log on: type /combatlog."])
        return
    end
    CL.tries = CL.tries + 1
    C_Timer.After(2, function() Try(token) end)
end

function CL.Check()
    if Wanted() then
        -- already on (by hand, or still on from before): leave it to whoever turned it on
        if started or IsOn() then return end
        trying = trying + 1
        CL.tries = 0
        Try(trying)
    elseif started then
        started = false
        trying = trying + 1
        local _, kind = GetInstanceInfo()
        if kind ~= "raid" and LoggingCombat then pcall(LoggingCombat, false) end
    end
end

FT.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(3, CL.Check) end)
FT.On("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(3, CL.Check) end)

local slash = SlashCmdList["GHCLABS"]
SlashCmdList["GHCLABS"] = function(msg)
    local m = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local w, arg = m:match("^(combatlog)%s*(%a*)$")
    if w then
        if not FT.S then return end
        if arg == "off" then FT.S.combatLog = false
        elseif arg == "on" then FT.S.combatLog = true
        else FT.S.combatLog = (FT.S.combatLog == false) end
        FT.Print(FT.S.combatLog == false and L["combat logging in raids: off."] or L["combat logging in raids: on (officers' copies)."])
        CL.Check()
        return
    end
    return slash(msg)
end
