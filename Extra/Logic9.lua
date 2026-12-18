-- GHCLabs: the loot list (what the mug reads for group loot, Extra/UI13.lua), the Officer tab's Now page and Raid mats.
--   The loot list: a raid epic on a group-loot roll (practice mode lets the rest through) waits there until its roll
--   ends; the mug shows who the advisor would give it to. (Update 20) The old loot window, its views and its roll
--   buttons are gone: the game's own roll frame does the rolling.
--   Now: everything that needs an officer right now, with its buttons on it; empty means nothing does.
--   Raid mats: every crafting material looted in a raid is written down (who has it, how many); officers say once
--   per kind where it goes (a crafter, the guild bank); handing it over in a trade marks it given.
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data
local Team, Lab, Loot, Share = FT.Team, FT.Lab, FT.Loot, FT.Share
local Auto = FT.Auto

local function Me() return FT.Me() end

local function Quality(id)
    local _, q = FT.Item(id)
    if q then return q end
    if FT.OLDLOOT and FT.OLDLOOT.names[id] then return 4 end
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
-- Raid mats: db.mats = { { t, week, who, id, n, zone, given } }; shared.matsTo[id] = { ts, to, by }
---------------------------------------------------------------------------
local Mats = {}
FT.Mats = Mats

-- crafting materials (the game's Tradeskill and Reagent kinds)
function Mats.Is(id)
    if FT.Feature and not FT.Feature("mats") then return false end
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (f and id) then return false end
    local ok, _, _, _, _, _, classID = pcall(f, id)
    return ok and (classID == 7 or classID == 5) or false
end

local function MatsTo() return FT.db.shared.matsTo end

-- where a kind of mat goes: a name, "bank", or nil (not said yet)
function Mats.To(id)
    local m = MatsTo()[id]
    return m and m.to
end

local function SendTo(id, channel, target)
    local m = MatsTo()[id]
    if m then Comm.Send(table.concat({ "N", tostring(m.ts), tostring(id), m.to or "" }, "\t"), channel, target) end
end

local SAMPLE_TO
function Mats.SetTo(id, to)
    if not D.live and SAMPLE_TO then SAMPLE_TO[id] = (to and to ~= "") and to or nil; FT.Fire("FT_MATS_CHANGED") return true end
    if not (id and FT.Officers.IsMe()) then return false end
    local cur = MatsTo()[id]
    local ts = math.max(FT.Time(), (cur and cur.ts or 0) + 1)
    MatsTo()[id] = { ts = ts, to = (to and to ~= "") and to or nil, by = Me() }
    if ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = ts end
    SendTo(id, "GUILD")
    FT.Fire("FT_MATS_CHANGED")
    return true
end

Comm.On("N", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts, id = tonumber(f[2]), tonumber(f[3])
    if not (ts and id) then return end
    local cur = MatsTo()[id]
    if cur and cur.ts >= ts then return end
    MatsTo()[id] = { ts = ts, to = (f[4] and f[4] ~= "") and f[4] or nil, by = FT.Roster.Short(sender) }
    FT.Fire("FT_MATS_CHANGED")
end)

local catchMore = Team.CatchUpMore
function Team.CatchUpMore(name, theirStamp)
    if catchMore then catchMore(name, theirStamp) end
    for id, m in pairs(MatsTo()) do if m.ts > theirStamp then SendTo(id, "WHISPER", name) end end
end

-- one mat looted
function Mats.Note(who, id, n, t)
    local list = FT.db.mats
    t = t or FT.Time()
    -- the same line heard twice (two copies sending it)
    for i = #list, math.max(1, #list - 20), -1 do
        local m = list[i]
        if m.who == who and m.id == id and math.abs(m.t - t) <= 2 and m.n == n then return end
    end
    local zone = GetInstanceInfo and GetInstanceInfo() or nil
    list[#list + 1] = { t = t, week = Loot.Week(t), who = who, id = id, n = n or 1, zone = zone }
    while #list > 600 do table.remove(list, 1) end
    FT.Fire("FT_MATS_CHANGED")
end

-- the loot lines: "Kragg receives loot: [Lava Core]x2." (each copy writes down what its own raid loots)
local pats
FT.On("CHAT_MSG_LOOT", function(msg)
    if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
    if not (FT.db and Loot.Recording()) then return end
    if not pats then
        pats = {}
        for _, g in ipairs({ "LOOT_ITEM_MULTIPLE", "LOOT_ITEM" }) do
            if type(_G[g]) == "string" then pats[#pats + 1] = { c = Loot.Compile(_G[g]) } end
        end
        for _, g in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF" }) do
            if type(_G[g]) == "string" then pats[#pats + 1] = { c = Loot.Compile(_G[g]), me = true } end
        end
    end
    for _, def in ipairs(pats) do
        local caps = { msg:match(def.c.pat) }
        if #caps > 0 then
            local a = {}
            for k, i in ipairs(def.c.order) do a[i] = caps[k] end
            local who = def.me and Me() or a[1]
            local link = def.me and a[1] or a[2]
            local n = tonumber(def.me and a[2] or a[3]) or 1
            local id = Loot.ItemID(link)
            if id and who and Mats.Is(id) then Mats.Note(FT.Roster.Short(who), id, n) end
            return
        end
    end
end)

-- given: a trade from the holder to where it goes
local traded = Auto.Traded
function Auto.Traded(from, itemID, to)
    local d = traded(from, itemID, to)
    if Mats.Is(itemID) then
        for _, m in ipairs(FT.db.mats) do
            if m.who == from and m.id == itemID and not m.given and FT.Time() - m.t < 14 * 86400 then
                m.given = { to = to, t = FT.Time() }
            end
        end
        FT.Fire("FT_MATS_CHANGED")
    end
    return d
end

-- officers mark it given by hand (the guild bank, or a trade the addon didn't see)
function Mats.MarkGiven(who, id)
    for _, m in ipairs(Mats.List()) do
        if m.who == who and m.id == id and not m.given then m.given = { to = Mats.Where(id) or "bank", t = FT.Time(), by = Me() } end
    end
    FT.Fire("FT_MATS_CHANGED")
end

-- the sample raid's mats: made up, the same every time
local SAMPLE_MATS = { { "Kragg", 17010, 2 }, { "Shivv", 17011, 1 }, { "Mendi", 17010, 1 }, { "Hexxa", 11382, 3 },
    { "Brakk", 17011, 2 }, { "Arrowyn", 17010, 1, true } }
local sampleMats
local function SampleMats()
    if sampleMats then return sampleMats end
    sampleMats = {}
    local t = FT.Time() - 2 * 86400
    for i, m in ipairs(SAMPLE_MATS) do
        sampleMats[i] = { t = t + i * 400, week = Loot.Week(t), who = m[1], id = m[2], n = m[3], zone = L["Barrow Deeps"],
            given = m[4] and { to = "Sarge", t = t + 3600 } or nil }
    end
    return sampleMats
end
SAMPLE_TO = { [17010] = "Sarge", [17011] = "Sarge", [11382] = "bank" }

function Mats.List() if D.live then return FT.db.mats end return SampleMats() end
function Mats.Where(id) if D.live then return Mats.To(id) end return SAMPLE_TO[id] end

-- by holder and kind: { who, id, n, given (all given), last, to }
function Mats.Rows(who)
    local by, order = {}, {}
    for _, m in ipairs(Mats.List()) do
        if (not who or m.who == who) and FT.Time() - m.t < 21 * 86400 then
            local key = m.who .. ":" .. m.id
            local r = by[key]
            if not r then r = { who = m.who, id = m.id, n = 0, owed = 0, last = m.t }; by[key] = r; order[#order + 1] = key end
            r.n = r.n + m.n
            if not m.given then r.owed = r.owed + m.n end
            r.last = math.max(r.last, m.t)
        end
    end
    local out = {}
    for _, k in ipairs(order) do
        local r = by[k]
        r.to = Mats.Where(r.id)
        out[#out + 1] = r
    end
    table.sort(out, function(a, b)
        if (a.owed > 0) ~= (b.owed > 0) then return a.owed > 0 end
        if a.last ~= b.last then return a.last > b.last end
        return a.who < b.who
    end)
    return out
end

-- "Sarge" or "the guild bank"
function Mats.ToText(to)
    if not to then return FT.C("dim", L["not set yet"]) end
    if to == "bank" then return L["the guild bank"] end
    return FT.Name(to)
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
    -- mats still not handed over from a past raid week
    for _, r in ipairs(Mats.Rows()) do
        if r.owed > 0 and Loot.Week(r.last) < Loot.Week() and r.to then
            rows[#rows + 1] = { text = string.format(L["%s still has %d %s for %s."], FT.Name(r.who), r.owed, FT.ItemText(r.id), Mats.ToText(r.to)),
                fix = { L["Mark it given"], function() Mats.MarkGiven(r.who, r.id) end } }
        end
    end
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


for _, ev in ipairs({ "FT_SHARED_CHANGED", "FT_LOOT_CHANGED", "FT_MATS_CHANGED" }) do
    FT.On(ev, function() FT.Fire("FT_NOW_CHANGED") end)
end

FT.OnFirst("FT_DB_READY", function()
    FT.db.mats = type(FT.db.mats) == "table" and FT.db.mats or {}
    FT.db.shared.matsTo = type(FT.db.shared.matsTo) == "table" and FT.db.shared.matsTo or {}
end)
