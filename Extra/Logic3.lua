-- GHCLabs: loot night on its own. One officer's copy in the raid (Extra/Logic1: Team.Lead) does the jobs, so
-- nothing is said or done twice:
--   The loot call: a starred item drops, one line in raid chat ("[item] is GOLD (Physical DPS list): Kragg needs,
--   everyone else passes"). Unstarred items say nothing: they're main spec over off spec.
--   The list move: whoever ends up with a gold item drops to the bottom of their list.
--   The mistake catcher: a gold item won by the wrong raider gets one line asking them to trade it (the game
--   allows two hours); when they do, their copy says so and History and the lists fix themselves.
--   A star on the game's own roll window, so nobody has to hover.
-- Practice: a practice drop (a real item, made-up rolls) shows all of it on your own screen only, and practice
-- mode records non-raid drops too, marked as practice and kept out of the real history.
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data
local Team, Lab, Loot = FT.Team, FT.Lab, FT.Loot

local Auto = {}
FT.Auto = Auto
local Practice = { on = false }
FT.Practice = Practice

local function Me() return FT.Me() end
local function Short(n) return FT.Roster.Short(n) end

local function LinkOf(id, link)
    if link then return link end
    local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, _, lk = pcall(GetInfo, id)
    if ok and lk then return lk end
    return "[" .. (FT.Item(id) or ("#" .. tostring(id))) .. "]"
end

-- who a gold item should go to: an officer's own call for it (tonight), else the gold advisor's pick (Extra/Logic4),
-- else (advisor off) the first on its list who wants it
local decided = {}
Auto.decided = decided
function Auto.Expect(id)
    Team.Sync()
    local kind = Lab.StarOf(id)
    if kind ~= "GOLD" then return nil end
    local d = decided[id]
    if d and FT.Time() - d.t < 3 * 3600 then return d.who end
    -- an officers' copy: the advisor's pick (what it will most likely be); raiders' copies wait for the decision
    if FT.Officers.IsMe() or (FT.Test and FT.Test.on) then
        if FT.Advisor and FT.Advisor.On() then return (FT.Advisor.Pick(id)) end
        return Auto.ListPick(id)
    end
    return nil
end

-- the call for a gold item, settled once: tonight's drop expects that raider (and an officer can change it)
local function Decide(id, who, by, how)
    -- (v1.10) two copies, one call: both names
    local pair = FT.Calls and FT.Calls.PairOf and FT.Calls.PairOf(who)
    if pair then
        decided[id] = { pair = { [pair[1]] = true, [pair[2]] = true }, names = pair, won = {}, t = FT.Time(), by = by, how = "two" }
        return
    end
    local roll = FT.Calls and FT.Calls.RollOf(who)
    if roll then
        local set = {}
        for _, n in ipairs(roll) do set[n] = true end
        decided[id] = { roll = set, names = roll, t = FT.Time(), by = by, how = "roll" }
        return
    end
    decided[id] = { who = who, t = FT.Time(), by = by, how = how }
    local all = Loot.AllDrops()
    for i = #all, math.max(1, #all - 40), -1 do
        local d = all[i]
        if d.itemID == id and FT.Time() - (d.time or 0) < 3 * 3600 then
            d.expect, d.noExpect = who, nil
            if d.winner then d.settled = nil; Loot.Changed(d) end
            break
        end
    end
end

-- an officer gives a gold item to someone (the advisor's pick or anyone else): every copy in the raid hears it
function Auto.Give(id, who, practice, how, runner, note)
    if not (id and who) then return end
    if FT.Officers.IsMe() and not practice then
        Decide(id, who, FT.Me(), how)
        -- (v1.10) an officer's reason rides along (field 7)
        note = note or (FT.Calls and FT.Calls.Find and FT.Calls.Find(id) and FT.Calls.Find(id).note) or ""
        Comm.Send(table.concat({ "K", tostring(FT.Time()), tostring(id), who, how or "officer", runner or "", (tostring(note):gsub("\t", " ")) }, "\t"), "RAID")
    else
        Decide(id, who, FT.Me(), how)
    end
end

-- the list's own pick (the advisor off): the first on its list, here and of its classes, who wants it
function Auto.ListPick(id)
    if not FT.Feature("wishlist") then return FT.Advisor.Rank(id).front end
    local o = Lab.GoldOrder(id)
    return o[1] and o[1].who
end

-- the decision in raid chat: who, and who decided; nothing else
function Auto.DecisionText(id, link, who, how, wait)
    link = LinkOf(id, link)
    -- (v1.11) a raid drop nobody needs feeds the guild's tier crafts (Malleable Essence only comes from disenchanting
    -- Barrow Deeps and Hyjal items)
    -- (Update 15) the fit engine: nobody here it's for -> disenchant (anyone can still roll)
    if not who then return string.format(L["GHC: %s: nobody here it's for, so it's disenchanted for the guild bank. Anyone who wants it can still roll."], link) end
    local roll = FT.Calls.RollOf(who)
    if roll then
        -- (v1.10) with their scores, so the raid sees how close it was
        local call = FT.Calls.Find and FT.Calls.Find(id)
        local score = {}
        for _, r in ipairs(call and call.rank or {}) do if r.who and r.total then score[r.who] = r.total end end
        local names = {}
        for _, n in ipairs(roll) do names[#names + 1] = score[n] and string.format("%s (%s)", n, tostring(score[n])) or n end
        return string.format(L["GHC: %s: too close to call. %s roll Need, the game's roll decides; everyone else pass."], link, table.concat(names, " and "))
    end
    -- (v1.10) an officer's call says so, with their reason
    if how == "officer" then
        local call = FT.Calls.Find and FT.Calls.Find(id)
        local note = call and call.note and call.note ~= "" and call.note
        -- (v1.10) an officer who changes a call to themselves: the raid sees it said plainly
        local own = call and call.by and call.by == who
        if own then return string.format(L["GHC: %s goes to %s. Officer call by %s for themselves%s."], link, who, who, note and (": " .. note) or "") end
        return string.format(L["GHC: %s goes to %s. Officer call%s."], link, who, note and (": " .. note) or "")
    end
    -- (v1.10) chase items say so: waiting and attendance counted for more (Update 16)
    if FT.Share.Chase and FT.Share.Chase(id) then return string.format(L["GHC: %s goes to %s. Chase item, for the nights put in. Grats!"], link, who) end
    -- (v1.7) the win line: grats, and what was earned
    if wait and wait >= 2 then return string.format(L["GHC: %s goes to %s. Grats, waited %d nights."], link, who, wait) end
    return string.format(L["GHC: %s goes to %s. Grats!"], link, who)
end

Comm.On("K", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local id, who = tonumber(f[3]), f[4]
    if id and who and who ~= "" then Decide(id, who, FT.Roster.Short(sender), f[5] ~= "" and f[5] or "officer") end
end)

-- the loot call's words (nil for an item without a star)
function Auto.CallText(id, link)
    Team.Sync()
    local kind, role = Lab.StarOf(id)
    link = LinkOf(id, link)
    if kind == "GOLD" then
        local list = string.format(L["%s list"], D.roleName[role or ""] or L["its role"])
        local cls = FT.Classes and FT.Classes.Of(id)
        if cls then list = list .. ", " .. string.format(L["for %s"], FT.Classes.Words(cls)) end
        local who = Auto.Expect(id)
        if who then return string.format(L["GHC: %s is GOLD (%s): %s needs, everyone else passes."], link, list, who), who end
        return string.format(L["GHC: %s is GOLD (%s), and nobody on the list wants it: main spec roll."], link, list)
    elseif kind == "SILVER" then
        return string.format(L["GHC: %s is SILVER: main spec roll."], link)
    end
end

-- raid chat, never during a boss fight (Forever locks chat then: it waits). (Update 7) Off unless an officer turns it
-- on in Settings (FT.S.raidChat), for nights when everyone in the raid has GHCLabs: on other nights the lines read as
-- the addon typing at random.
local waiting = {}
local function Flush()
    while #waiting > 0 and not Comm.Held() do
        local m = table.remove(waiting, 1)
        if IsInRaid and IsInRaid() and SendChatMessage then pcall(SendChatMessage, m, "RAID") end
    end
end
C_Timer.NewTicker(1, function() if #waiting > 0 then Flush() end end)

function Auto.Say(text, practice)
    if not text then return end
    if practice then FT.Print(FT.C("muted", L["Practice, only you see this:"]) .. " " .. text) return end
    if not (FT.S and FT.S.raidChat) then return end
    waiting[#waiting + 1] = text
    Flush()
end

local called = {}
local function Call(id, link, key, ends)
    if not id or called[key] then return end
    called[key] = FT.Time()
    -- (Update 19, the mug) group loot is advice only: nothing called, nothing in chat, the game's Need / Greed decides
    if FT.Feature("mug") then return end
    -- (Update 3) officers paused it for tonight: plain rolls, nothing called (drops are still recorded)
    if FT.Pause and FT.Pause.On() then return end
    -- no officer with the addon in the raid (v1.7): one copy says so once a night, and epics are main spec rolls
    if not Team.Lead("raid") then
        if IsInRaid and IsInRaid() and Lab.StarOf(id) == "GOLD" and Team.FirstCopy() == Me() and FT.db and FT.db.noOfficerSaid ~= date("%Y-%m-%d") then
            FT.db.noOfficerSaid = date("%Y-%m-%d")
            Auto.Say(L["GHC: no officer with GHCLabs here tonight: epics are main spec rolls."])
        end
        return
    end
    if not Team.IsLead("raid") then return end
    -- the calls (Extra/Logic6): every gold item waits for an officer, until 10 seconds before the roll ends
    if FT.Calls then FT.Calls.Open(id, link, nil, { ends = ends }) return end
    local text, who = Auto.CallText(id, link)
    -- the pick goes to every copy in the raid, so they all expect the same raider
    if who then Auto.Give(id, who) end
    Auto.Say(text)
end
Auto.Call = Call

-- group loot: the roll starts
FT.On("START_LOOT_ROLL", function(rollID, rollTime)
    if not Loot.Recording() then return end
    local ok, link = pcall(GetLootRollItemLink, rollID)
    if not ok or not link then return end
    local id = Loot.ItemID(link)
    Call(id, link, "roll:" .. tostring(rollID), FT.Time() + (tonumber(rollTime) or 60000) / 1000)
end)

-- master loot: the master looter opens the boss
FT.On("LOOT_READY", function()
    if not (Loot.MasterLoot() and Loot.Recording() and FT.Officers.IsMe() and GetNumLootItems) then return end
    -- (Update 19, the mug) the roll's raid warning is the only line
    if FT.Feature("mug") then return end
    Team.Sync()
    for slot = 1, GetNumLootItems() do
        local ok, link = pcall(GetLootSlotLink, slot)
        local id = ok and Loot.ItemID(link)
        if id and Lab.StarOf(id) then
            local key = "ml:" .. id .. ":" .. math.floor(FT.Time() / 600)
            if not called[key] then
                called[key] = FT.Time()
                Auto.Say(Auto.CallText(id, link))
            end
        end
    end
end)

---------------------------------------------------------------------------
-- A drop is settled: the list move, or the mistake line
---------------------------------------------------------------------------
-- the pick passed on it: note the pass, and who's next in line (officers' copies rank again without them)
function Auto.PassedOn(d, who)
    local call = FT.Calls and FT.Calls.Find(d.itemID)
    if not d.practice and FT.Calls then FT.Calls.RecordPass(who, d.itemID, call and call.rank) end
    d.passedBy = who
    if FT.Factors then FT.Factors.Decline(d.itemID, who) end
    local nextUp
    if FT.Officers.IsMe() or d.practice or (FT.Test and FT.Test.on) then
        local pick, _, rank = FT.Advisor.Pick(d.itemID)
        nextUp = pick or (rank and rank.roll and rank.roll[1])
    end
    d.nextUp = nextUp
    return nextUp
end
-- everyone passed, the pick too: the next in line loots it from the boss (v1.7), before any disenchant
local function AllPassed(d)
    if d.nextSaid or not (d.allPassed and d.itemID) or Lab.StarOf(d.itemID) ~= "GOLD" then return end
    local dd = decided[d.itemID]
    local expect = d.expect or (dd and FT.Time() - dd.t < 3 * 3600 and (dd.who or (dd.names and dd.names[1])))
    if not expect then return end
    d.nextSaid = true
    local nextUp = Auto.PassedOn(d, expect)
    if not nextUp then return end
    d.nextLoot = nextUp
    local text = string.format(L["GHC: %s passed on %s. %s, please loot it from the boss."], expect, LinkOf(d.itemID, d.link), nextUp)
    if d.practice then Auto.Say(text, true) elseif Team.IsLead("raid") then Auto.Say(text) end
end
Auto.AllPassed = AllPassed

local function Settle(d)
    if not (d and d.itemID and d.winner) or d.settled then return end
    local kind = Lab.StarOf(d.itemID)
    if kind ~= "GOLD" then d.settled = true return end
    d.settled = true
    local practice = d.practice
    local expect = d.expect
    -- a roll-off: whichever of them won it; anyone else should trade it to the higher roller of them
    local dd = decided[d.itemID]
    -- (v1.10) two copies: each of the pair gets one; whoever won a second one trades it to the other
    if dd and dd.pair and FT.Time() - dd.t < 3 * 3600 then
        local a, b = dd.names[1], dd.names[2]
        if dd.pair[d.winner] and not dd.won[d.winner] then expect = d.winner
        else expect = (not dd.won[a]) and a or ((not dd.won[b]) and b or nil) end
        if expect then dd.won[expect] = true end
    elseif dd and dd.roll and FT.Time() - dd.t < 3 * 3600 then
        if dd.roll[d.winner] then
            expect = d.winner
            -- the roll-off's loser gets the runner-up night (v1.7)
            if not practice and FT.Calls then for n in pairs(dd.roll) do if n ~= d.winner then FT.Calls.Bonus(n, d.itemID) end end end
        else
            local best, bestRoll
            for _, r in ipairs(d.rolls or {}) do
                local n = r.name or r.playerName
                if n and dd.roll[Short(n)] and (tonumber(r.roll) or 0) > (bestRoll or -1) then best, bestRoll = Short(n), tonumber(r.roll) or 0 end
            end
            expect = best or dd.names[1]
        end
    end
    -- the one it was meant for passed on it (v1.7): their wait resets unless it was a small upgrade for them, and
    -- it goes to the next in line instead (whoever else won it trades it to them)
    if expect and expect ~= d.winner then
        for _, r in ipairs(d.rolls or {}) do
            local n = r.name or r.playerName
            if n and Short(n) == expect and tonumber(r.state) == 5 then
                expect = Auto.PassedOn(d, expect)
                break
            end
        end
    end
    if expect and expect ~= d.winner then
        d.mistake = expect
        -- until they trade it, they're out of every purple
        if not practice and not d.test then
            FT.db.owes = FT.db.owes or {}
            FT.db.owes[d.winner] = { id = d.itemID, to = expect, t = FT.Time() }
        end
        local text = string.format(L["GHC: %s went to %s, but it's %s's. %s, please trade it to %s: the game gives you two hours."],
            LinkOf(d.itemID, d.link), d.winner, expect, d.winner, expect)
        if practice then Auto.Say(text, true) elseif Team.IsLead("raid") then Auto.Say(text) end
        return
    end
    d.mistake = nil
    -- how big an upgrade the winner got (a small win only halves their wait)
    local call = FT.Calls and FT.Calls.Find(d.itemID)
    for _, r in ipairs(call and call.rank or {}) do if r.who == d.winner and r.up then d.winUp = r.up end end
    local role = Team.RoleOf(d.winner) or (D.players[d.winner] and D.players[d.winner].role)
    -- (Update 19) the old role lines are off (the score decides): a win restarts your Waiting (a small one, under 10%,
    -- halves it), nobody drops down a list. These lines said "drops to the bottom" all along (Jay, Dec 15).
    local lines = FT.Feature("lines")
    if practice then
        if lines and role then FT.Print(FT.C("muted", L["Practice, only you see this:"]) .. " " .. string.format(L["%s takes it and drops to the bottom of %s."], d.winner, D.roleName[role] or role))
        elseif not lines then
            local small = d.winUp and d.winUp > 0 and d.winUp < FT.Score.SMALL
            FT.Print(FT.C("muted", L["Practice, only you see this:"]) .. " " .. string.format(small and L["%s takes it: a small upgrade, so their Waiting halves."] or L["%s takes it: their Waiting starts again."], d.winner))
        end
        return
    end
    if lines and role and Team.RoleOf(d.winner) and (Team.IsLead("raid") or (not IsInRaid() and Team.IsLead("guild"))) then
        if (Team.Bottom or Team.Place)(d.winner, role, 999) then d.moved = true end
    end
end
Auto.Settle = Settle

FT.On("FT_LOOT_CHANGED", function(d)
    if not (d and d.itemID) then return end
    Team.Sync()
    -- (Update 19, the mug) the roll decides (master loot) or the game's Need / Greed (group loot): nobody "should" have
    -- got it, so nobody is asked to trade it on
    if FT.Feature("mug") and d.expect == nil then d.noExpect = true end
    -- the first time we see it: who it should go to, before anyone moves
    if d.expect == nil and not d.noExpect and Lab.StarOf(d.itemID) == "GOLD" then d.expect = Auto.Expect(d.itemID) or false end
    if d.expect == false then d.expect = nil; d.noExpect = true end
    if d.winner then Settle(d) elseif d.allPassed then AllPassed(d) end
end)

---------------------------------------------------------------------------
-- Trades: an item you were given goes to someone else; your copy tells the raid and the guild
---------------------------------------------------------------------------
local trade
local function Snap()
    if not trade or not GetTradePlayerItemLink then return end
    trade.items = {}
    for i = 1, 6 do
        local ok, link = pcall(GetTradePlayerItemLink, i)
        local id = ok and Loot.ItemID(link)
        if id then trade.items[#trade.items + 1] = id end
    end
end
FT.On("TRADE_SHOW", function() trade = { who = FT.Roster.UnitKey("NPC"), items = {} } end)
FT.On("TRADE_PLAYER_ITEM_CHANGED", Snap)
FT.On("TRADE_ACCEPT_UPDATE", Snap)

-- someone gave an item away: the drop's new owner
local function Traded(from, itemID, to)
    if not (from and itemID and to) then return end
    local all = Loot.AllDrops()
    for i = #all, math.max(1, #all - 60), -1 do
        local d = all[i]
        if d.itemID == itemID and d.winner == from and FT.Time() - (d.time or 0) < 3 * 3600 then
            -- a trade settles what they owed
            local o = FT.db.owes and FT.db.owes[from]
            if o and o.id == itemID then FT.db.owes[from] = nil end
            d.winner, d.tradedFrom, d.settled = to, from, nil
            d.how = d.how or "trade"
            Loot.Changed(d)
            return d
        end
    end
end
Auto.Traded = Traded

FT.On("UI_INFO_MESSAGE", function(_, msg)
    if not trade or msg ~= ERR_TRADE_COMPLETE then return end
    local t = trade
    trade = nil
    if not t.who then return end
    for _, id in ipairs(t.items or {}) do
        if Traded(Me(), id, t.who) then
            local text = table.concat({ "X", tostring(FT.Time()), tostring(id), t.who }, "\t")
            Comm.Send(text, "RAID")
            Comm.Send(text, "GUILD")
        end
    end
end)
FT.On("TRADE_CLOSED", function() C_Timer.After(1, function() trade = nil end) end)

Comm.On("X", function(f, sender)
    local id, to = tonumber(f[3]), f[4]
    if id and to and to ~= "" then Traded(Short(sender), id, to) end
end)

---------------------------------------------------------------------------
-- The star on the game's own roll window
---------------------------------------------------------------------------
local function Badge(f, rollID)
    if FT.Quiet and FT.Quiet.On() then if f.ghcStar then f.ghcStar:SetStar(nil) end return end
    Team.Sync()
    local ok, link = pcall(GetLootRollItemLink, rollID)
    local kind = ok and link and Lab.StarOf(Loot.ItemID(link)) or nil
    if not f.ghcStar then
        local anchor = f.IconFrame or f.Icon or f
        f.ghcStar = Lab.Star(f, 26)
        f.ghcStar:SetPoint("CENTER", anchor, "TOPRIGHT", -2, -2)
        if f.ghcStar.SetFrameLevel and f.GetFrameLevel then f.ghcStar:SetFrameLevel(f:GetFrameLevel() + 5) end
    end
    f.ghcStar:SetStar(kind)
end

local function StarRollFrames(rollID)
    local seen = {}
    for i = 1, 4 do
        local f = _G["GroupLootFrame" .. i]
        if f and f.rollID == rollID then seen[f] = true; pcall(Badge, f, rollID) end
    end
    local c = _G.GroupLootContainer
    for _, f in pairs(c and c.rollFrames or {}) do
        if type(f) == "table" and f.rollID == rollID and not seen[f] then pcall(Badge, f, rollID) end
    end
end
FT.On("START_LOOT_ROLL", function(rollID) C_Timer.After(0.2, function() pcall(StarRollFrames, rollID) end) end)

---------------------------------------------------------------------------
-- Practice
---------------------------------------------------------------------------
function Practice.Set(on)
    Practice.on = on and true or false
    FT.Print(Practice.on and L["practice mode on: drops anywhere are recorded (marked as practice), and greens and blues count as epics. /ghc practice again to stop."] or L["practice mode off."])
    FT.Fire("FT_LOOT_CHANGED")
end

local function Pick(t) return t[math.random(#t)] end

-- an item to drop: a starred one if there are any (a gold one most of the time), else one from your spec's BiS
local function PracticeItem()
    local gold, silver = {}, {}
    for id, it in pairs(D.items) do
        if it.star == "GOLD" then gold[#gold + 1] = id elseif it.star == "SILVER" then silver[#silver + 1] = id end
    end
    table.sort(gold); table.sort(silver)
    if #gold > 0 and (#silver == 0 or math.random() < 0.6) then return Pick(gold) end
    if #silver > 0 then return Pick(silver) end
    -- no stars yet: something from a raid's loot table (the stand-ins too)
    local any = {}
    for _, k in ipairs(D.raidOrder) do
        for _, b in ipairs(D.raidInfo[k] and D.raidInfo[k].bosses or {}) do for _, id in ipairs(b[2]) do any[#any + 1] = id end end
    end
    if #any > 0 then return Pick(any) end
    local lists = FT.BiSData and FT.BiSData.lists[Team.MySpec() or ""]
    local ph = lists and lists[FT.BiSData.phases[1]]
    local ids = {}
    for _, slot in ipairs(FT.BiSData and FT.BiSData.slots or {}) do
        local g = ph and ph[slot]
        if g and g[1] then ids[#ids + 1] = g[1][1] end
    end
    return #ids > 0 and Pick(ids) or nil
end

function Practice.Drop()
    Team.Sync()
    local id = PracticeItem()
    if not id then FT.Print(L["practice: no item to drop."]) return end
    local kind = Lab.StarOf(id)
    -- who's there: the raiders in the view, five of them besides you
    local names = {}
    for name in pairs(D.players) do if name ~= D.me then names[#names + 1] = name end end
    table.sort(names)
    local rolls, used = {}, {}
    local function Roll(name, state) if not used[name] then used[name] = true; rolls[#rolls + 1] = { name = name, state = state, roll = math.random(1, 100), class = D.players[name] and D.players[name].class } end end
    local expect = kind == "GOLD" and Auto.Expect(id) or nil
    if expect then
        Roll(expect, "MS")
        for _ = 1, 4 do if #names > 0 then Roll(Pick(names), "PASS") end end
    else
        for _ = 1, 5 do if #names > 0 then Roll(Pick(names), math.random() < 0.6 and "MS" or "OS") end end
    end
    local best
    for _, r in ipairs(rolls) do
        if r.state ~= "PASS" and (not best or (r.state == "MS" and best.state ~= "MS") or (r.state == best.state and r.roll > best.roll)) then best = r end
    end
    if best then best.winner = true end
    local link = LinkOf(id)
    local d = { practice = true, itemID = id, link = link, time = FT.Time(), boss = L["Practice"], zone = L["Practice"], rolls = rolls,
        winner = best and best.name, expect = expect }
    if kind and FT.Calls and FT.Officers.IsMe() then
        -- officers: the drop lands on the Officer tab's Calls, as on a raid night
        local e = FT.Calls.Open(id, link, true)
        if e and e.status == "waiting" then
            FT.Print(FT.C("muted", L["Practice, only you see this:"]) .. " " .. string.format(L["a close call: the advisor leans %s. Approve or change it on the Officer tab, Calls (it decides by itself in %d seconds)."], e.pick or "?", FT.Calls.WAIT))
        end
    else
        Auto.Say(Auto.CallText(id, link) or string.format(L["%s has no star: main spec over off spec, nothing is said in raid chat."], link), true)
    end
    Loot.Add(d)
    if FT.Show then FT.Show("tonight") end
    local page = FT.Pages.tonight
    if page and page.Select then page.Select(id) end
    return d
end
