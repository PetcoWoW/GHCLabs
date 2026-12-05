-- GHCLabs (v1.10): the edge cases from Jay's list.
--   Reload mid-roll: the loot window comes back for rolls still open, and the call is asked for again.
--   A winner who doesn't roll: one nudge in raid chat with 45 seconds left; with 20 left it goes to the next one.
--   Loot settings: officers are told at the first pull if the raid's loot method or threshold means epics won't roll.
--   Practice mode switches itself off in a raid. Recipes: anyone with the profession rolls Need.
local ADDON, FT = ...
local L, Comm = FT.L, FT.Comm
local LW, Calls, Auto, Team = FT.LootWin, FT.Calls, FT.Auto, FT.Team

local E = {}
FT.Edge = E

---------------------------------------------------------------------------
-- Reload mid-roll: db.openRolls[rollID] = { link, ends } while the game's roll is open
---------------------------------------------------------------------------
local function Open() FT.db.openRolls = FT.db.openRolls or {}; return FT.db.openRolls end

FT.On("START_LOOT_ROLL", function(rollID, rollTime)
    if not (FT.db and rollID) then return end
    local ok, link = pcall(GetLootRollItemLink, rollID)
    if not (ok and link) then return end
    Open()[rollID] = { link = link, ends = FT.Time() + (tonumber(rollTime) or 60000) / 1000 }
end)
FT.On("CANCEL_LOOT_ROLL", function(rollID) if FT.db and FT.db.openRolls then FT.db.openRolls[rollID] = nil end end)

-- after a /reload: every roll still open gets its window back; the raid lead's copy is asked for the call
function E.AfterReload()
    if not FT.db then return 0 end
    local now, n, asked = FT.Time(), 0, {}
    for rollID, r in pairs(Open()) do
        local ok, link = pcall(GetLootRollItemLink, rollID)
        if r.ends <= now or not (ok and link) then
            Open()[rollID] = nil
        else
            local id = FT.Loot.ItemID(link)
            local left = GetLootRollTimeLeft and select(2, pcall(GetLootRollTimeLeft, rollID))
            local ends = (type(left) == "number" and left > 0) and (now + left / 1000) or r.ends
            local e = LW.Add(id, link, { rollID = rollID, ends = ends + 2 })
            if e and GetLootRollItemInfo then
                local ok2, _, _, _, _, _, canNeed, canGreed = pcall(GetLootRollItemInfo, rollID)
                if ok2 then e.canNeed, e.canGreed = canNeed ~= false, canGreed ~= false end
            end
            n = n + 1
            if id and not asked[id] and not Team.IsLead("raid") then
                asked[id] = true
                Comm.Send(table.concat({ "KQ", tostring(id) }, "\t"), "RAID")
            end
        end
    end
    return n
end
FT.On("PLAYER_ENTERING_WORLD", function(_, isReload)
    if isReload then C_Timer.After(2, E.AfterReload) end
end)

-- the lead's copy answers with the call it made (only to whoever asked)
Comm.On("KQ", function(f, sender)
    local id = tonumber(f[2])
    if not (id and Team.IsLead("raid") and FT.Officers.IsMe()) then return end
    local c = Calls.Find(id)
    if not (c and c.status == "called" and c.who and not c.practice) then return end
    if FT.Time() - (c.t or 0) > 600 then return end
    Comm.Send(table.concat({ "K", tostring(FT.Time()), tostring(id), c.who, c.how or "officer", c.runner or "", ((c.note or ""):gsub("\t", " ")) }, "\t"),
        "WHISPER", FT.Roster.WhisperName and FT.Roster.WhisperName(FT.Roster.Short(sender)) or sender)
end)

---------------------------------------------------------------------------
-- A winner who doesn't roll (AFK, disconnected): the lead's copy watches the roll
---------------------------------------------------------------------------
E.NUDGE, E.MOVE = 45, 20

-- has `who` clicked anything on this drop yet (the game's loot history and roll lines, as the drop records them)
function E.Rolled(who, id, since)
    for i = #(FT.db and FT.db.drops or {}), 1, -1 do
        local d = FT.db.drops[i]
        if (d.time or 0) < since - 30 then break end
        if d.itemID == id then
            for _, r in ipairs(d.rolls or {}) do
                if r.name == who and r.state and r.state ~= "WAIT" then return true end
            end
        end
    end
    -- their own copy said so (the window's Need button)
    return E.clicked and E.clicked[id .. ":" .. who] and true or false
end
-- the game's roll for it has ended (a winner, or everyone passed)
function E.Over(id, since)
    for i = #(FT.db and FT.db.drops or {}), 1, -1 do
        local d = FT.db.drops[i]
        if (d.time or 0) < since - 30 then break end
        if d.itemID == id and (d.winner or d.allPassed) then return true end
    end
    return false
end
Comm.On("RN", function(f, sender)
    local id = tonumber(f[2])
    if not id then return end
    E.clicked = E.clicked or {}
    E.clicked[id .. ":" .. FT.Roster.Short(sender)] = FT.Time()
end)
-- my own Need from the window: the lead's copy hears it (in case the game's loot history is slow to show it)
local roll0 = LW.Roll
function LW.Roll(e, what)
    roll0(e, what)
    if what == "need" and e and e.id and not e.practice and not e.test and IsInRaid and IsInRaid() then
        Comm.Send(table.concat({ "RN", tostring(e.id), what or "" }, "\t"), "RAID")
    end
end

function E.Watch()
    if not (Team.IsLead("raid") and FT.Officers.IsMe()) then return end
    local now = FT.Time()
    for _, c in ipairs(Calls.list or {}) do
        local who = c.who
        if c.status == "called" and who and not c.practice and c.ends and not c.afkDone
            and not who:find("+", 1, true) and not who:find("&", 1, true) then
            local left = c.ends - now
            -- called too late to judge (the clock ran out on a close call), or the roll's already over
            if not c.afkSeen then c.afkSeen = left; if left < E.NUDGE + 10 then c.afkDone = true end end
            if not c.afkDone and E.Over(c.id, c.t or now) then c.afkDone = true end
            if c.afkDone then -- nothing
            elseif left <= 0 then c.afkDone = true
            elseif left <= E.MOVE and not E.Rolled(who, c.id, c.t or now) then
                c.afkDone = true
                local nextUp = Calls.RunnerUp(c.rank, who)
                if nextUp then
                    c.afkFrom = who
                    if FT.TestLog then FT.TestLog.Use("afk: moved to the next") end
                    Calls.Finish(c, nextUp, "afk")
                end
            elseif left <= E.NUDGE and not c.nudged and not E.Rolled(who, c.id, c.t or now) then
                c.nudged = true
                if FT.TestLog then FT.TestLog.Use("afk: nudged") end
                Auto.Say(string.format(L["GHC: %s, %s is yours: roll Need (%d seconds left)."], who, c.link or FT.ItemText(c.id), math.floor(left)))
            end
        end
    end
end
C_Timer.NewTicker(5, function() pcall(E.Watch) end)

-- the line for a move: who didn't roll, and who it goes to now
local text0 = Auto.DecisionText
function Auto.DecisionText(id, link, who, how, wait)
    if how == "afk" then
        local c = Calls.Find(id)
        local from = c and c.afkFrom or "?"
        return string.format(L["GHC: %s didn't roll: %s goes to %s instead. %s, roll Need."], from, link or FT.ItemText(id), who, who)
    end
    return text0(id, link, who, how, wait)
end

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
        if not ROLLS[method] then return string.format(L["loot is set to %s: epics won't come up as rolls, so GHCLabs can't call them. Set Group Loot."], method) end
    end
    local th = GetLootThreshold and select(2, pcall(GetLootThreshold))
    if type(th) == "number" and th >= 5 then
        return L["the loot threshold is above Epic: epics won't come up as rolls. Set it to Uncommon or Rare."]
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

---------------------------------------------------------------------------
-- Recipes: the advisor can't score them, so anyone with the profession rolls Need (one line, the lead's copy)
---------------------------------------------------------------------------
local recipeSaid = {}
function E.IsRecipe(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (f and id) then return false end
    local ok, _, _, _, _, _, classID = pcall(f, id)
    return ok and classID == 9
end
local open0 = Calls.Open
function Calls.Open(id, link, practice, opts)
    if id and E.IsRecipe(id) then
        if (practice or Team.IsLead("raid")) and not (FT.Modes and FT.Modes.Open() and not practice) then
            local key = id .. ":" .. math.floor(FT.Time() / 600)
            if not recipeSaid[key] then
                recipeSaid[key] = true
                Auto.Say(string.format(L["GHC: %s is a recipe: anyone with the profession rolls Need, everyone else passes."], link or FT.ItemText(id)), practice)
            end
        end
        return nil
    end
    return open0(id, link, practice, opts)
end
