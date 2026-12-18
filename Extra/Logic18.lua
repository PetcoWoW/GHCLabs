-- GHCLabs (v1.10): the edge cases from Jay's list (Update 20: the ones about the old calls went with them).
--   Loot settings: officers are told at the first pull if the raid's loot method or threshold means epics won't roll.
--   Practice mode switches itself off in a raid.
local ADDON, FT = ...
local L, Comm = FT.L, FT.Comm
local Team = FT.Team

local E = {}
FT.Edge = E

---------------------------------------------------------------------------
-- Loot settings: told once a night, to officers only (their own screen), at the first pull in a raid
---------------------------------------------------------------------------
local ROLLS = { group = true, needbeforegreed = true, master = true }
function E.LootProblem()
    local method
    if C_PartyInfo and C_PartyInfo.GetLootMethod then
        local ok, m = pcall(C_PartyInfo.GetLootMethod); if ok then method = m end
    elseif GetLootMethod then
        local ok, m = pcall(GetLootMethod); if ok then method = m end
    end
    if type(method) == "number" and Enum and Enum.LootMethod then
        for k, v in pairs(Enum.LootMethod) do if v == method then method = tostring(k):lower() end end
    end
    if type(method) == "string" then
        method = method:lower():gsub("[^a-z]", "")
        if method == "masterlooter" then method = "master" end
        if method == "personal" then method = "personalloot" end
        if not ROLLS[method] then return string.format(L["loot is set to %s: GHCLabs won't see the epics. Set Master Loot (or Group Loot)."], method) end
    end
    local th = GetLootThreshold and select(2, pcall(GetLootThreshold))
    if type(th) == "number" and th >= 5 then
        return L["the loot threshold is above Epic: epics won't reach the master looter or a roll. Set it to Uncommon or Rare."]
    end
end
FT.On("ENCOUNTER_START", function()
    if not (FT.db and FT.Officers.IsMe() and IsInRaid and IsInRaid()) then return end
    local day = date("%Y-%m-%d")
    if FT.db.lootWarned == day then return end
    local msg = E.LootProblem()
    if msg then FT.db.lootWarned = day; FT.Print(FT.C("gold", msg)) end
end)

---------------------------------------------------------------------------
-- Practice mode off in a raid instance (practice drops in a real raid would muddle the night)
---------------------------------------------------------------------------
function E.CheckPractice()
    if not (FT.Practice and FT.Practice.on) or (FT.Test and FT.Test.on) then return end
    local ok, inInstance, kind = pcall(IsInInstance)
    if ok and inInstance and kind == "raid" then
        FT.Practice.on = false
        FT.Print(L["practice mode is off: you're in a raid, so drops count for real."])
        FT.Fire("FT_LOOT_CHANGED")
    end
end
FT.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(1, E.CheckPractice) end)
FT.On("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(1, E.CheckPractice) end)

