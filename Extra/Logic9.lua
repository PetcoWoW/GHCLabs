-- GHCLabs: what the loot window, the Officer tab's Now page and Raid mats read.
--   The loot window: a starred item drops in a raid (or, for officers, an item nobody has starred yet), and a
--   small window shows it - officers get the advisor's pick with Approve and Change (or Gold / Silver / None for
--   a new item); raiders get the rule in plain words and their own place. It goes when the roll ends.
--   Now: everything that needs an officer right now, with its buttons on it; empty means nothing does.
--   Raid mats: every crafting material looted in a raid is written down (who has it, how many); officers say once
--   per kind where it goes (a crafter, the guild bank); handing it over in a trade marks it given.
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data
local Team, Lab, Loot, Share = FT.Team, FT.Lab, FT.Loot, FT.Share
local Classes, Calls, Auto, Advisor = FT.Classes, FT.Calls, FT.Auto, FT.Advisor

local function Me() return FT.Me() end

local function Quality(id)
    local _, q = FT.Item(id)
    if q then return q end
    if FT.OLDLOOT and FT.OLDLOOT.names[id] then return 4 end
    return nil
end

---------------------------------------------------------------------------
-- Starring an item in one click (the loot window, Now): the suggested list and classes; an officer can change
-- them on the Loot table
---------------------------------------------------------------------------
local Star = {}
FT.StarIt = Star

-- kind GOLD / SILVER / NONE; role and classes default to the suggestions
function Star.Set(id, kind, role, classes, specs)
    if not id then return false end
    if kind == "GOLD" then
        role = role or (FT.Week.Suggest(id) == "GOLD" and select(2, FT.Week.Suggest(id))) or Classes.SuggestRole(id)
        if classes == nil then classes = Classes.Suggest(id, role) end
    end
    local book = not D.live and FT.Sample.items[id]
    if book then
        -- the sample raid's book: only here
        book.star, book.role, book.classes = kind, role or book.role, kind == "GOLD" and (Classes.Parse(classes) or false) or nil
        Team.Dirty()
        FT.Fire("FT_SHARED_CHANGED", "stars", id)
        return true
    end
    if specs == nil and kind == "GOLD" then specs = Classes.SuggestSpecs(id, classes) end
    if not Share.SetStar(id, kind, role, classes and Classes.Join(classes) or nil, specs and table.concat(specs, ",") or nil) then return false end
    Team.Dirty()
    return true
end

-- an item nobody has decided on: no star, no "none", not in the sample book
function Star.Undecided(id)
    if not id or Share.Decided(id) then return false end
    local book = not D.live and FT.Sample.items[id]
    if book and book.star then return false end
    return true
end

---------------------------------------------------------------------------
-- The loot window's model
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
    local kind = Lab.StarOf(id)
    local open = FT.Modes and FT.Modes.Open() and not opts.core
    if open then
        if not (FT.SoftRes and FT.SoftRes.Any(id)) then return end
    elseif not kind then return end
    for _, e in ipairs(LW.list) do
        if (opts.rollID and e.rollID == opts.rollID) then return end
    end
    local e = { id = id, link = link, t = FT.Time(), ends = opts.ends or (FT.Time() + 60), rollID = opts.rollID,
        practice = opts.practice, test = opts.test, group = opts.group, open = open, testRoll = opts.testRoll }
    LW.list[#LW.list + 1] = e
    LW.current = #LW.list
    -- (5.3) a test drop gets its stand-in roll frame (Extra/Spare7.lua) before anything draws
    if e.testRoll and FT.RollWing and FT.RollWing.ShowTest then
        -- (5.7) no stand-in (it couldn't be drawn): the full window, as before, so a test always shows something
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

-- the one showing (1 of n)
function LW.Shown()
    local n = #LW.list
    if n == 0 then return nil, 0, 0 end
    local i = math.max(1, math.min(LW.current or n, n))
    return LW.list[i], i, n
end
function LW.Step(d)
    LW.current = math.max(1, math.min(#LW.list, (LW.current or 1) + d))
    -- (Update 5) paging in the window opens that item there too
    local e = LW.list[LW.current]
    if e then e.opened = true end
    Changed()
end

C_Timer.NewTicker(1, function()
    if #LW.list == 0 then return end
    local gone = false
    for i = #LW.list, 1, -1 do
        if FT.Time() > (LW.list[i].ends or 0) then table.remove(LW.list, i); gone = true end
    end
    if gone then LW.current = math.min(LW.current or 1, #LW.list); Changed() end
end)

-- the game's roll window opens: the loot window too (raid drops; practice mode lets the rest through)
FT.On("START_LOOT_ROLL", function(rollID, rollTime)
    if not Loot.Recording() then return end
    local ok, link = pcall(GetLootRollItemLink, rollID)
    if not ok or not link then return end
    local secs = (tonumber(rollTime) or 60000) / 1000
    local e = LW.Add(Loot.ItemID(link), link, { rollID = rollID, ends = FT.Time() + secs + 2 })
    -- (v1.9) what the game lets you roll, for the window's Need / Greed / Pass
    if e and GetLootRollItemInfo then
        local ok2, _, _, _, _, _, canNeed, canGreed = pcall(GetLootRollItemInfo, rollID)
        if ok2 then e.canNeed, e.canGreed = canNeed ~= false, canGreed ~= false end
    end
end)
-- Forever sends this the moment you roll (seen in recordings), and when the roll ends
FT.On("CANCEL_LOOT_ROLL", function(rollID)
    for _, e in ipairs(LW.list) do if e.rollID == rollID then e.gameTook = true; e.rolled = e.rolled or true; e.ends = math.min(e.ends, FT.Time() + 4) end end
end)

-- (v1.9) the window's Need / Greed / Pass: the game's roll for you (1 Need, 2 Greed, 0 Pass). Pass when you're the
-- one named (or the call isn't out yet) also tells the raid you don't want it: the next one in line gets it.
LW.ROLL = { need = 1, greed = 2, pass = 0 }

-- (v1.10) the top 3 by score, for everyone's window, and what put #1 ahead of #2 ("waited 2 more nights").
-- Worked out once per drop (and again every 10 seconds at most).
local EDGE = {
    upgrade = L["a bigger upgrade"], bis = L["it finishes their BiS"], parse = L["better parses for their gear"],
    att = L["comes more often"], prep = L["comes better prepared"], geared = L["came geared"],
}
function LW.Edge(a, b)
    if not (a and b and a.points and b.points) then return nil end
    if (a.total or 0) - (b.total or 0) <= FT.Score.CLOSE then
        return string.format(L["%s and %s are within %d points: they roll off."], a.who, b.who, FT.Score.CLOSE)
    end
    local best, gap = nil, 0
    for k, v in pairs(a.points) do
        local d = v - (b.points[k] or 0)
        if d > gap then best, gap = k, d end
    end
    if not best then return nil end
    local why
    if best == "wait" then
        local more = (a.wait or 0) - (b.wait or 0)
        why = more > 0 and string.format(more == 1 and L["waited 1 more night"] or L["waited %d more nights"], more) or L["waited longer"]
    else why = EDGE[best] or best end
    return string.format(L["%s is ahead of %s on: %s."], a.who, b.who, why)
end
function LW.Top3(e)
    if not (e and e.id) or Lab.StarOf(e.id) ~= "GOLD" or not FT.Advisor then return nil end
    -- once it's called, the list stays as it was when it was called (the win itself would knock the winner out of a
    -- fresh count); the call's own ranking first, when this copy has it
    if e.top3 and (e.top3Frozen or FT.Time() - (e.top3At or 0) < 10) then return e.top3 end
    local call = FT.Calls and FT.Calls.Find and FT.Calls.Find(e.id)
    local ok, rank = true, call and call.rank
    if not rank then ok, rank = pcall(FT.Advisor.Rank, e.id) end
    local out = { rows = {} }
    if ok and rank then
        for _, r in ipairs(rank) do
            if not r.excluded and r.total then out.rows[#out.rows + 1] = r end
            if #out.rows >= 3 then break end
        end
        out.edge = LW.Edge(out.rows[1], out.rows[2])
    end
    e.top3, e.top3At = out, FT.Time()
    local v = LW.RaiderView and LW.RaiderView(e)
    if call and call.status == "called" then e.top3Frozen = true end
    if v and (v.state == "going" or v.state == "roll-off") then e.top3Frozen = true end
    return out
end
-- (v1.10) the rolls clicked on our window (by roll), so the game's "this will bind to you" popup is answered for
-- them, and hidden: they clicked Need on purpose (Gargul's auto-roll does the same)
LW.clicked = {}
FT.On("CONFIRM_LOOT_ROLL", function(rollID, kind)
    local c = LW.clicked[rollID]
    if not c or (kind and c.kind ~= kind) then return end
    if (GetTime and GetTime() or 0) - c.at > 15 then return end
    LW.clicked[rollID] = nil
    if ConfirmLootRoll then pcall(ConfirmLootRoll, rollID, kind or c.kind) end
    if StaticPopup_Hide then pcall(StaticPopup_Hide, "CONFIRM_LOOT_ROLL") end
    if FT.Rec then FT.Rec.Note("CONFIRMED", rollID, kind) end
end)
function LW.Roll(e, what)
    if not e then return false end
    local kind = LW.ROLL[what]
    if kind == nil then return false end
    if what == "pass" and e.declineOnPass then FT.Calls.NotForMe(e.id) end
    local ok, err = false, nil
    -- (v1.10) a Need or Greed from here on a bind-on-pickup item: the game asks to confirm; we answer for them
    if e.rollID then LW.clicked[e.rollID] = { kind = kind, at = GetTime and GetTime() or 0 } end
    if e.rollID and RollOnLoot then ok, err = pcall(RollOnLoot, e.rollID, kind) end
    if FT.Rec then FT.Rec.Note("CLICK", what, e.rollID, ok, ok and "" or tostring(err)) end
    if not ok and not (e.practice or e.test) then
        FT.Print(L["couldn't roll for you: use the game's roll window for this one."])
        return false
    end
    local wasRolled = e.rolled
    e.rolled = what
    e.ends = math.min(e.ends or FT.Time(), FT.Time() + 4)
    -- (v1.10) the game says it took the roll (CANCEL_LOOT_ROLL, at once in Forever). Nothing in 3 seconds: it didn't,
    -- so say so in chat and bring the buttons back
    if e.rollID and not (e.practice or e.test) and not e.gameTook then
        local rollID = e.rollID
        C_Timer.After(3, function()
            if FT.Rec then FT.Rec.Note("CLICK_RESULT", what, rollID, e.gameTook and "took" or "nothing") end
            if e.gameTook then return end
            e.rolled = wasRolled
            e.ends = math.max(e.ends or 0, FT.Time() + 30)
            FT.Print(L["the game didn't take that roll: use the game's roll window for this one."])
            Changed()
        end)
    end
    Changed()
    return true
end

-- the top of the score for an item, from this copy's own numbers: who'd be #1, #2, #3 (no officer needed)
function LW.Top(id, n)
    local ok, _, _, rank = pcall(FT.Advisor.Pick, id)
    local out = {}
    if ok and type(rank) == "table" then
        for _, r in ipairs(rank) do
            if not r.excluded and r.who then out[#out + 1] = r.who end
            if #out >= (n or 3) then break end
        end
    end
    return out
end
-- master loot: the officer opening the boss sees it too
FT.On("LOOT_READY", function()
    if not (Loot.MasterLoot() and Loot.Recording() and FT.Officers.IsMe() and GetNumLootItems) then return end
    for slot = 1, GetNumLootItems() do
        local ok, link = pcall(GetLootSlotLink, slot)
        local id = ok and Loot.ItemID(link)
        if id then
            local dup = false
            for _, e in ipairs(LW.list) do if e.id == id and FT.Time() - e.t < 120 then dup = true end end
            if not dup then LW.Add(id, link, { ends = FT.Time() + 90 }) end
        end
    end
end)
FT.On("FT_CALLS_CHANGED", Changed)
FT.On("FT_SHARED_CHANGED", function(kind) if kind == "stars" and #LW.list > 0 then Changed() end end)

-- a practice drop shows it too
local practiceDrop = FT.Practice.Drop
function FT.Practice.Drop(...)
    local d = practiceDrop(...)
    if d and d.itemID then LW.Add(d.itemID, d.link, { practice = true, ends = FT.Time() + 45 }) end
    return d
end

-- what officers see: { kind, pick, why, next = { rows }, waiting, left, who, how, by, tank, question }
function LW.OfficerView(e)
    local kind, role = Lab.StarOf(e.id)
    local v = { kind = kind, role = role, classes = Classes.Of(e.id) }
    if kind ~= "GOLD" then return v end
    local call = Calls.Find(e.id)
    -- (Update 19, the performance pass) a call keeps its own ranking: the window redraws every second while it counts
    -- down, and ranking the drop again each time froze officers' games (83 of every 96 rankings on a raid night)
    local who, why, rank
    if call and call.rank and call.why then who, why, rank = call.pick, call.why, call.rank
    else
        -- (a copy that isn't running the call has no ranking with it: its last one, until anything changes)
        local k = e.pickMemo
        local g = FT.Factors.Gen and FT.Factors.Gen()
        if k and g and k.gen == g then who, why, rank = k[1], k[2], k[3]
        else
            who, why, rank = Advisor.Pick(e.id)
            if g then e.pickMemo = { who, why, rank, gen = g } end
        end
    end
    v.pick, v.why, v.rank = who, why, rank
    if call then
        v.pick = call.pick or who
        v.why = call.why or why
        v.rank = call.rank or rank
        v.roll = call.roll
        v.tank, v.question = call.tank, call.question
        v.waiting = call.status == "waiting"
        v.left = call.deadline and math.max(0, call.deadline - FT.Time()) or nil
        if call.status == "called" then v.who, v.how, v.by = call.who, call.how, call.by end
    end
    if not call then v.roll = rank and rank.roll end
    v.next = {}
    for _, r in ipairs(v.rank or {}) do
        if #v.next >= 2 then break end
        if r.who ~= v.pick and not r.excluded then v.next[#v.next + 1] = r end
    end
    return v
end

local function Ord(n)
    if n == 1 then return L["1st"] elseif n == 2 then return L["2nd"] elseif n == 3 then return L["3rd"] end
    return string.format(L["%dth"], n)
end
LW.Ord = Ord

-- what raiders see: the officers are deciding, then who and who decided. Nothing about the advisor's reasons.
-- (Update 3) my upgrade on this item, from the call's ranking (else the advisor's), nil when unknown
-- (only I'm scored, not the whole raid, and it's kept a few seconds: the loot window redraws often)
local myUp = {}
function LW.MyUp(id)
    local me = D.me or FT.Me()
    local call = Calls.Find(id)
    for _, r in ipairs(call and call.rank or {}) do if r.who == me then return r.up end end
    local c = myUp[id]
    if c and FT.Time() - c.t < 10 then return c.up end
    -- scored for my locked spec, as the advisor does
    local p, saved = D.players[me], nil
    if D.live and p then saved = p.slug; p.slug = FT.Team.EpicSpec(me) end
    local ok, x = pcall(FT.Factors.For, me, id)
    if D.live and p then p.slug = saved end
    local up = ok and x and x.up or nil
    myUp[id] = { t = FT.Time(), up = up }
    return myUp[id].up
end
function LW.RaiderView(e)
    local id = e.id
    local kind = Lab.StarOf(id)
    local v = { kind = kind, classes = Classes.Of(id) }
    local _, ex = Calls.MyExplain and Calls.MyExplain(id)
    if ex then v.mine = FT.C("gold", ex.line) end
    if e.open then
        v.state = "open"
        v.line = FT.SoftRes.Line(id)
        return v
    end
    -- (Update 3) paused by an officer: a plain roll
    if FT.Pause and FT.Pause.On() and not e.practice and not e.test then
        v.state = "paused"
        v.line = string.format(L["Plain rolls tonight (%s paused GHCLabs): main spec over off spec."], FT.Name(FT.Pause.By() or "?"))
        return v
    end
    if kind == "GOLD" then
        local call = Calls.Find(id)
        local d = Auto.decided[id]
        if d and FT.Time() - d.t < 3 * 3600 then v.who, v.how, v.roll = d.who, d.how, (not d.pair) and d.names or nil end
        -- (v1.10) two copies: both of them need
        if d and d.pair and FT.Time() - d.t < 3 * 3600 then
            v.who = d.names[1] .. " " .. L["and"] .. " " .. d.names[2]
            if d.pair[D.me] then v.mine = FT.C("up", L["It's yours: click Need (there are two)."]) end
        end
        if not v.who and not v.roll and call and call.status == "called" then
            v.who, v.how = call.who, call.how
            v.roll = Calls.RollOf(call.who)
            if v.roll then v.who = nil end
        end
        if v.roll then
            v.state = "roll-off"
            v.line = string.format(L["%s roll Need, everyone else passes."], table.concat(v.roll, " and "))
            for _, n in ipairs(v.roll) do if n == D.me then v.mine = v.mine or FT.C("up", L["You're in the roll-off: click Need."]) end end
        elseif v.who then
            v.state = "going"
            v.line = (d and d.pair) and string.format(L["%s need, everyone else passes."], v.who) or string.format(L["%s needs, everyone else passes."], v.who)
            if v.who == D.me then v.mine = v.mine or FT.C("up", L["It's yours: click Need."] .. ((FT.Festive and FT.Festive.On()) and ("  " .. FT.Festive.Present(14) .. " " .. L["Merry loot!"]) or "")) end
        elseif call and call.status == "called" then
            v.state = "nobody"
            v.line = L["Nobody here it's for: disenchant. Anyone can still roll."]
        elseif not call and IsInRaid and IsInRaid() and not (e.practice or e.test) and not Team.Lead("raid") then
            v.state = "noofficer"
            v.top = LW.Top(id)
            v.line = L["No officer with GHCLabs here tonight: main spec roll."]
        elseif not call and not (IsInRaid and IsInRaid()) then
            -- (v1.9) a 5-man or solo: nobody calls it, but say who the score puts first
            v.state = "party"
            v.top = LW.Top(id)
            v.line = e.practice and L["Practice: roll as your group agrees. In a raid, this is who it would go to."]
                or L["In a group the addon doesn't call it: a normal roll. In a raid, this is who it would go to."]
        else
            v.state = "deciding"
            v.line = L["The addon is picking. Don't roll yet."]
        end
        -- Not for me (v1.7): before the call, or once it names you
        local me = D.me
        local declined = Calls.SaidNotForMe and Calls.SaidNotForMe(id, me)
        if declined then
            v.mine = FT.C("muted", L["You said not for me: click Pass."])
        elseif FT.Advisor.CanWear(me, id) and (v.state == "deciding" or (v.state == "going" and v.who == me)
            or (v.state == "roll-off" and v.roll and (v.roll[1] == me or v.roll[2] == me))) then
            v.canDecline = true
            -- (Update 3) a real upgrade (10%+): passing it resets your Waiting, like winning it. Said before they pass.
            local up = LW.MyUp(id)
            if up and up >= FT.Score.SMALL then
                v.passCost = true
                local warn = FT.C("gold", L["Passing this resets your Waiting, like winning it."])
                v.mine = v.mine and (v.mine .. "\n" .. warn) or warn
            end
        end
    elseif kind == "SILVER" then
        v.state = "roll"
        v.line = L["Everyone who wants it rolls Need. Main spec first."]
    else
        v.state = "roll"
        v.line = L["Main spec Need, off spec Greed."]
    end
    return v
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
    local inNeeds = false
    for _, r in ipairs(FT.Week.Rows()) do
        if r.head then inNeeds = r.head == L["Needs an officer"]
        elseif inNeeds and r.fix then rows[#rows + 1] = { text = r.text, sub = r.sub, fix = r.fix } end
    end
    -- mats still not handed over from a past raid week
    for _, r in ipairs(Mats.Rows()) do
        if r.owed > 0 and Loot.Week(r.last) < Loot.Week() and r.to then
            rows[#rows + 1] = { text = string.format(L["%s still has %d %s for %s."], FT.Name(r.who), r.owed, FT.ItemText(r.id), Mats.ToText(r.to)),
                fix = { L["Mark it given"], function() Mats.MarkGiven(r.who, r.id) end } }
        end
    end
    -- someone kept a purple that went to someone else: out of every purple until they trade it
    for who, o in pairs(FT.db.owes or {}) do
        if FT.Time() - (o.t or 0) < 7 * 86400 then
            rows[#rows + 1] = { text = string.format(L["%s still has %s, which went to %s. They're out of every epic until they trade it."], FT.Name(who), FT.ItemText(o.id), FT.Name(o.to)),
                fix = { L["Clear it"], function() FT.db.owes[who] = nil; FT.Fire("FT_LOOT_CHANGED") end } }
        end
    end
    if Now.Extra then Now.Extra(function(r) rows[#rows + 1] = { text = r.text, sub = r.sub, fix = r.btns and r.btns[1] and { r.btns[1][1], r.btns[1][2] } } end) end
    return rows, #rows
end
function Now.Count() local _, n = Now.Rows() return n end
Now.Undecided = function() return {} end

---------------------------------------------------------------------------
-- The loot log: every call (who, and whether it was the advisor's or the officers'), trade, list move and
-- disenchant, kept on every copy. db.lootlog = { { t, kind, id, who, how, by, pick, why, group, practice } }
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
-- a call is written once, when it's settled
function Log.Note(c)
    if not c or c.logged or c.kind ~= "GOLD" then return end
    c.logged = true
    local nextNames = {}
    for _, r in ipairs(c.rank or {}) do
        if #nextNames >= 3 then break end
        if not r.excluded then nextNames[#nextNames + 1] = r.who .. " " .. r.score end
    end
    Log.Add({ kind = "call", id = c.id, who = c.who, how = c.how, by = c.by, pick = c.pick, why = c.why,
        next = table.concat(nextNames, ", "), group = c.group, practice = c.practice or (FT.Test and FT.Test.on) or nil, note = c.note })
end
function Log.List() return LogDB() end

-- the words of a log line (officers: who the advisor picked and why)
function Log.Text(e, officer)
    local item = e.id and FT.ItemText(e.id) or ""
    if e.kind == "call" then
        local t = e.who and (item .. "  ->  " .. FT.Name(e.who) .. FT.C("muted", "  (" .. (Calls.Words(e.how) or "") .. ")"))
            or (item .. FT.C("muted", "  ->  " .. L["main spec roll"]))
        local sub
        if officer then
            sub = (e.by and (L["by"] .. " " .. e.by) or L["by itself"]) .. (e.pick and e.pick ~= e.who and ("  ·  " .. string.format(L["the advisor had %s"], e.pick)) or "")
                .. (e.next and e.next ~= "" and ("  ·  " .. e.next) or "") .. (e.note and e.note ~= "" and ("  ·  " .. e.note) or "")
        end
        return t, sub
    elseif e.kind == "trade" then
        return item .. "  " .. string.format(L["traded from %s to %s"], FT.Name(e.from or "?"), FT.Name(e.who or "?")), nil
    elseif e.kind == "move" then
        return string.format(L["%s went to the bottom of %s"], FT.Name(e.who or "?"), D.roleName[e.role or ""] or "?"), nil
    elseif e.kind == "disenchant" then
        return item .. "  " .. string.format(L["everyone passed: %s disenchants it"], FT.Name(e.who or "?")), nil
    end
    return item, nil
end

-- trades and list moves go in the log too
local traded2 = Auto.Traded
function Auto.Traded(from, itemID, to)
    local d = traded2(from, itemID, to)
    if d then Log.Add({ kind = "trade", id = itemID, from = from, who = to }) end
    return d
end
local bottom = Team.Bottom
function Team.Bottom(name, role)
    local ok = bottom(name, role)
    if ok then Log.Add({ kind = "move", who = name, role = role }) end
    return ok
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

---------------------------------------------------------------------------
-- Soft reserves (Open mode, pug raids): an officer pastes softres.it's export; hard reserves are items the guild
-- keeps (BoEs, floor items, some BiS), marked on the Loot table. Shared with the raid.
---------------------------------------------------------------------------
local SR = {}
FT.SoftRes = SR
local function SRDB() FT.db.softres = FT.db.softres or { list = {} }; return FT.db.softres end
local function HRDB() FT.db.shared.hr = FT.db.shared.hr or {}; return FT.db.shared.hr end

-- softres.it's CSV: a header with ItemId and Name (any order), or lines with an item id and a name
function SR.Parse(text)
    local list, idCol, nameCol = {}, nil, nil
    local n = 0
    for line in (text or ""):gmatch("[^\r\n]+") do
        local cells = {}
        for c in (line .. ","):gmatch('"?([^,"]*)"?,') do cells[#cells + 1] = c:gsub("^%s+", ""):gsub("%s+$", "") end
        if not idCol then
            for i, c in ipairs(cells) do
                local l = c:lower()
                if l == "itemid" or l == "item id" then idCol = i end
                if l == "name" or l == "player" or l == "character" then nameCol = i end
            end
            if idCol and nameCol then cells = nil end
        end
        if cells then
            local id = idCol and tonumber(cells[idCol]) or nil
            local name = nameCol and cells[nameCol] or nil
            if not id then for _, c in ipairs(cells) do if not id and tonumber(c) and tonumber(c) > 1000 then id = tonumber(c) end end end
            if not name then for _, c in ipairs(cells) do if not name and c:match("^%a[%a']+$") then name = c end end end
            if id and name and name ~= "" then
                list[id] = list[id] or {}
                local dup = false
                for _, x in ipairs(list[id]) do if x == name then dup = true end end
                if not dup then table.insert(list[id], name); n = n + 1 end
            end
        end
    end
    return list, n
end

function SR.Set(list)
    local db = SRDB()
    db.list, db.ts = list or {}, FT.Time()
    -- the raid's copies get it too: Z ts id:name.name,...
    local items = {}
    for id, names in pairs(db.list) do items[#items + 1] = id .. ":" .. table.concat(names, ".") end
    table.sort(items)
    local cur, len, parts = {}, 0, {}
    for _, v in ipairs(items) do
        if len + #v > 170 and #cur > 0 then parts[#parts + 1] = cur; cur, len = {}, 0 end
        cur[#cur + 1] = v; len = len + #v + 1
    end
    if #cur > 0 then parts[#parts + 1] = cur end
    for i, part in ipairs(parts) do
        Comm.Send(table.concat({ "Z", tostring(db.ts), tostring(i), tostring(#parts), table.concat(part, ",") }, "\t"), "RAID")
    end
    FT.Fire("FT_SOFTRES_CHANGED")
end
function SR.Clear() SR.Set({}) end
local pendingZ
Comm.On("Z", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts, part, count = tonumber(f[2]), tonumber(f[3]), tonumber(f[4])
    if not (ts and part and count) then return end
    if (SRDB().ts or 0) >= ts then return end
    if not pendingZ or pendingZ.ts ~= ts then pendingZ = { ts = ts, got = {}, n = 0 } end
    if not pendingZ.got[part] then pendingZ.got[part] = f[5] or ""; pendingZ.n = pendingZ.n + 1 end
    if pendingZ.n < count then return end
    local list = {}
    for i = 1, count do
        for id, names in (pendingZ.got[i] or ""):gmatch("(%d+):([^,]+)") do
            list[tonumber(id)] = {}
            for nm in names:gmatch("[^.]+") do table.insert(list[tonumber(id)], nm) end
        end
    end
    SRDB().list, SRDB().ts = list, ts
    pendingZ = nil
    FT.Fire("FT_SOFTRES_CHANGED")
end)

function SR.Names(id) return SRDB().list[id] end
function SR.Count() local n = 0 for _, v in pairs(SRDB().list) do n = n + #v end return n end
function SR.Hard(id) return HRDB()[id] == true end
function SR.SetHard(id, on)
    if not FT.Officers.IsMe() then return false end
    HRDB()[id] = on and true or nil
    Comm.Send(table.concat({ "I", tostring(FT.Time()), tostring(id), on and "1" or "0" }, "\t"), "GUILD")
    FT.Fire("FT_SOFTRES_CHANGED")
    return true
end
Comm.On("I", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local id = tonumber(f[3])
    if id then HRDB()[id] = (f[4] == "1") or nil; FT.Fire("FT_SOFTRES_CHANGED") end
end)
function SR.Any(id)
    if not FT.Feature("softres") then return false end
    return SR.Hard(id) or (SR.Names(id) ~= nil)
end
-- the raider's line for an Open-mode drop
function SR.Line(id)
    if SR.Hard(id) then return L["Hard reserve: the guild keeps this one. Please pass."] end
    local names = SR.Names(id)
    if names and #names > 0 then
        return string.format(L["Soft-reserved by %s: only they roll."], table.concat(names, ", "))
    end
    return L["Free roll: main spec Need, off spec Greed."]
end

for _, ev in ipairs({ "FT_SHARED_CHANGED", "FT_LOOT_CHANGED", "FT_MATS_CHANGED" }) do
    FT.On(ev, function() FT.Fire("FT_NOW_CHANGED") end)
end

FT.OnFirst("FT_DB_READY", function()
    FT.db.mats = type(FT.db.mats) == "table" and FT.db.mats or {}
    FT.db.shared.matsTo = type(FT.db.shared.matsTo) == "table" and FT.db.shared.matsTo or {}
end)
