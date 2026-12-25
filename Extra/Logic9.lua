-- GHCLabs: the loot list (what the mug reads for group loot, Extra/UI13.lua) and the Officer tab's Now page.
--   The loot list: a raid epic on a group-loot roll (practice mode lets the rest through) waits there until its roll
--   ends; the mug shows who the advisor would give it to. (Update 20) The old loot window, its views and its roll
--   buttons are gone: the game's own roll frame does the rolling.
--   Now: everything that needs an officer right now, with its buttons on it; empty means nothing does.
--   (Update 21: Raid mats went; nobody had set where a mat goes.)
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data
local Team, Lab, Loot, Share = FT.Team, FT.Lab, FT.Loot, FT.Share
local Auto = FT.Auto

local function Me() return FT.Me() end

local function Quality(id)
    local _, q = FT.Item(id)
    if q then return q end
    return nil
end

---------------------------------------------------------------------------
-- The loot list
---------------------------------------------------------------------------
local LW = { list = {} }
FT.LootWin = LW

local function Changed() FT.Fire("FT_LOOTWIN") end

function LW.On() return not (FT.S and FT.S.lootWin == false) end

-- an item drops: opts = { rollID, ends (time), practice, test, group }
function LW.Add(id, link, opts)
    opts = opts or {}
    if not (id and LW.On()) then return end
    -- (Update 5) a 5-man with someone who isn't running GHCLabs: say nothing (Extra/Spare7.lua)
    if FT.Quiet and FT.Quiet.On() and not opts.test then return end
    Team.Sync()
    -- a pug raid (Open mode) runs its own loot: nothing on the mug
    if FT.Modes and FT.Modes.Open() and not opts.core then return end
    if not Lab.StarOf(id) then return end
    for _, e in ipairs(LW.list) do
        if (opts.rollID and e.rollID == opts.rollID) then return end
    end
    local e = { id = id, link = link, t = FT.Time(), ends = opts.ends or (FT.Time() + 60), rollID = opts.rollID,
        practice = opts.practice, test = opts.test, group = opts.group, testRoll = opts.testRoll }
    LW.list[#LW.list + 1] = e
    LW.current = #LW.list
    -- (5.3) a test drop gets its stand-in roll frame (Extra/Spare7.lua) before anything draws
    if e.testRoll and FT.RollWing and FT.RollWing.ShowTest then
        local ok, f = pcall(FT.RollWing.ShowTest, e)
        if not (ok and f) then
            if not ok and FT.RollWing.Oops then FT.RollWing.Oops("the test roll frame", f) end
            e.testRoll, e.wing = nil, nil
        end
    end
    Changed()
    return e
end

function LW.Remove(e)
    for i = #LW.list, 1, -1 do if LW.list[i] == e then table.remove(LW.list, i) end end
    LW.current = math.min(LW.current or 1, #LW.list)
    Changed()
end

function LW.Clear() LW.list = {}; LW.current = 0; Changed() end

C_Timer.NewTicker(1, function()
    if #LW.list == 0 then return end
    local gone = false
    for i = #LW.list, 1, -1 do
        if FT.Time() > (LW.list[i].ends or 0) then table.remove(LW.list, i); gone = true end
    end
    if gone then LW.current = math.min(LW.current or 1, #LW.list); Changed() end
end)

-- the game's roll window opens: the drop goes on the list (raid drops; practice mode lets the rest through)
FT.On("START_LOOT_ROLL", function(rollID, rollTime)
    if not Loot.Recording() then return end
    local ok, link = pcall(GetLootRollItemLink, rollID)
    if not ok or not link then return end
    local secs = (tonumber(rollTime) or 60000) / 1000
    local e = LW.Add(Loot.ItemID(link), link, { rollID = rollID, ends = FT.Time() + secs + 2 })
end)
-- Forever sends this the moment you roll (seen in recordings), and when the roll ends
FT.On("CANCEL_LOOT_ROLL", function(rollID)
    for _, e in ipairs(LW.list) do if e.rollID == rollID then e.gameTook = true; e.rolled = e.rolled or true; e.ends = math.min(e.ends, FT.Time() + 4) end end
end)

-- a practice drop shows it too
local practiceDrop = FT.Practice.Drop
function FT.Practice.Drop(...)
    local d = practiceDrop(...)
    if d and d.itemID then LW.Add(d.itemID, d.link, { practice = true, ends = FT.Time() + 45 }) end
    return d
end

---------------------------------------------------------------------------
-- Fixes (v1.1): only what actually went wrong, for the line at the top of the Officer tab. Nothing wrong: nothing
-- shows. rows: { text, sub, fix = { label, fn } }
---------------------------------------------------------------------------
local Now = {}
FT.Now = Now

function Now.Rows()
    local rows = {}
    Team.Sync()
    if Now.Extra then Now.Extra(function(r) rows[#rows + 1] = { text = r.text, sub = r.sub, fix = r.btns and r.btns[1] and { r.btns[1][1], r.btns[1][2] } } end) end
    return rows, #rows
end
function Now.Count() local _, n = Now.Rows() return n end
Now.Undecided = function() return {} end

---------------------------------------------------------------------------
-- The loot log: every trade and disenchant (and, from before Update 20, the old calls and list moves), kept on every
-- copy. db.lootlog = { { t, kind, id, who, how, by, pick, why, group, practice } }
---------------------------------------------------------------------------
local Log = {}
FT.LootLog = Log
local function LogDB() FT.db.lootlog = FT.db.lootlog or {}; return FT.db.lootlog end
function Log.Add(e)
    local list = LogDB()
    e.t = e.t or FT.Time()
    list[#list + 1] = e
    while #list > 500 do table.remove(list, 1) end
    FT.Fire("FT_LOG_CHANGED")
end
function Log.List() return LogDB() end

-- the words of a log line (officers: who the advisor picked and why)
function Log.Text(e, officer)
    local item = e.id and FT.ItemText(e.id) or ""
    if e.kind == "call" then
        -- (an old call, from before Update 20)
        local t = e.who and (item .. "  ->  " .. FT.Name(e.who) .. FT.C("muted", "  (" .. tostring(e.how or "") .. ")"))
            or (item .. FT.C("muted", "  ->  " .. L["main spec roll"]))
        local sub
        if officer then
            sub = (e.by and (L["by"] .. " " .. e.by) or L["by itself"]) .. (e.pick and e.pick ~= e.who and ("  ·  " .. string.format(L["the advisor had %s"], e.pick)) or "")
                .. (e.next and e.next ~= "" and ("  ·  " .. e.next) or "") .. (e.note and e.note ~= "" and ("  ·  " .. e.note) or "")
        end
        return t, sub
    elseif e.kind == "give" then
        -- (Update 20) handed out from the roll card
        local t = item .. "  ->  " .. FT.Name(e.who or "?") .. FT.C("muted", "  (" .. (e.roll and string.format(L["on the roll: %s"], e.roll) or L["given"]) .. ")")
        local sub = (e.by and (L["by"] .. " " .. FT.Name(e.by)) or "") .. (e.next and e.next ~= "" and ("  ·  " .. e.next) or "")
        return t, sub ~= "" and sub or nil
    elseif e.kind == "trade" then
        return item .. "  " .. string.format(L["traded from %s to %s"], FT.Name(e.from or "?"), FT.Name(e.who or "?")), nil
    elseif e.kind == "move" then
        return string.format(L["%s went to the bottom of %s"], FT.Name(e.who or "?"), D.roleName[e.role or ""] or "?"), nil
    elseif e.kind == "disenchant" then
        return item .. "  " .. string.format(L["everyone passed: %s disenchants it"], FT.Name(e.who or "?")), nil
    end
    return item, nil
end

-- trades go in the log too
local traded2 = Auto.Traded
function Auto.Traded(from, itemID, to)
    local d = traded2(from, itemID, to)
    if d then Log.Add({ kind = "trade", id = itemID, from = from, who = to }) end
    return d
end

-- everyone passed on a raid drop: the raid's enchanter disenchants it (the lead's copy says so once)
FT.On("FT_LOOT_CHANGED", function(d)
    if not FT.Feature("disenchant") then return end
    if not (d and d.itemID and d.allPassed) or d.deSaid or d.nextLoot then return end
    if (d.practice and not d.test) or (FT.Modes and FT.Modes.Open()) then return end
    if (Quality(d.itemID) or 0) < 3 then return end
    d.deSaid = true
    local who = FT.RaidRoster.WhoIs("enchanter")
    if not who then return end
    Log.Add({ kind = "disenchant", id = d.itemID, who = who })
    if Team.IsLead("raid") or d.test then
        Auto.Say(string.format(L["GHC: %s: everyone passed. %s, please disenchant it."], d.link or FT.ItemText(d.itemID), who))
    end
end)


for _, ev in ipairs({ "FT_SHARED_CHANGED", "FT_LOOT_CHANGED" }) do
    FT.On(ev, function() FT.Fire("FT_NOW_CHANGED") end)
end

