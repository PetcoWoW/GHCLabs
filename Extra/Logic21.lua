-- GHCLabs (Update 18): the master-loot roll. Jay, Dec 12: "the loot is going to be on master loot, so no one will get
-- a chance to actually roll on it... the add-on says these 3 people can roll on it, and then we approve... then it
-- should prompt a roll option for just those specific people, and then let the raid know".
--   The shortlist: the advisor's ranking (Extra/Logic8.lua), everyone at least half as good as the biggest upgrade,
--   Someone who won a purple tonight or last raid night sits out (officers can add
--   them back). Pugs are never listed or scored: officers tap them in, and they roll with no bonus.
--   Start roll: one raid chat line naming who rolls, and a Roll / Pass bar for the listed raiders who have GHCLabs.
--   The rolls are read from the game's "X rolls N (1-100)": listed names only, their first roll, inside the window.
--   Each roll gets its bonus: +20 prepared tonight, up to +20 for gear (Data/Extra4.lua). Give hands the item over through
--   master loot and says who took it in raid chat. Raid chat lines only ever go out on an officer's click.
--   The PvP roll: an item that's mostly stamina, has no tank stats and is nobody's real raid upgrade is flagged; an
--   officer flips it to a PvP roll, open to every spec that uses its stats, no bonus. A PvP win counts like any win.
local ADDON, FT = ...
local L, Comm = FT.L, FT.Comm

local ML = {}
FT.ML = ML

-- the numbers live with the rules (Data/Extra4.lua, Update 21), so the fairness simulator runs the same ones
local Score = FT.Score
ML.PREP = Score.PREP          -- added to the roll when prepared tonight
ML.GEAR = Score.GEAR          -- added to the roll for gear, at most
ML.SHORT = Score.SHORT        -- on the shortlist at half the biggest upgrade
ML.SIT_OUT = Score.SIT_OUT    -- raid nights a winner sits out (tonight counts as one)
ML.SECS = 20           -- how long the roll stays open
ML.PVP_UP = 5          -- a PvP piece: nobody's upgrade reaches this many percent

local function Now() return GetTime and GetTime() or 0 end
local function Short(n) return FT.Roster and FT.Roster.Short and FT.Roster.Short(n) or n end

---------------------------------------------------------------------------
-- raid chat: only on an officer's click; never during a boss fight (the game locks chat then: it waits)
---------------------------------------------------------------------------
-- (Update 20) practice and test mode: every line prints only for you, nothing is sent and nothing handed over
local function Sealed() return (FT.Practice and FT.Practice.on) or (FT.Test and FT.Test.on) or false end
ML.Sealed = Sealed
local said = {}
local function Flush()
    while #said > 0 and not Comm.Held() do
        local m = table.remove(said, 1)
        if IsInRaid and IsInRaid() and SendChatMessage then pcall(SendChatMessage, m.text, m.chan) end
    end
end
C_Timer.NewTicker(1, function() if #said > 0 then Flush() end end)
function ML.Say(text, chan)
    if not text then return end
    if Sealed() then FT.Print(FT.C("muted", L["Practice, only you see this:"]) .. " " .. text) return end
    said[#said + 1] = { text = text, chan = chan or "RAID" }
    Flush()
end
-- (Update 19, Jay: Gargul's way) a raid warning: the leader's or an assist's; anyone else's goes to raid chat
function ML.Warn(text)
    local lead = (UnitIsGroupLeader and UnitIsGroupLeader("player")) or (UnitIsGroupAssistant and UnitIsGroupAssistant("player"))
    ML.Say(text, lead and "RAID_WARNING" or "RAID")
end

---------------------------------------------------------------------------
-- who sits out: a purple won tonight or last raid night
---------------------------------------------------------------------------
function ML.RecentWin(who)
    local today = date("%Y-%m-%d", FT.Time())
    local nights = FT.Factors and FT.Factors.Nights and FT.Factors.Nights() or {}
    local days = { [today] = true }
    local k = 1
    for i = #nights, 1, -1 do
        if k >= ML.SIT_OUT then break end
        if nights[i].day ~= today then days[nights[i].day] = true; k = k + 1 end
    end
    local found
    for _, d in ipairs(FT.Loot.Drops()) do
        -- tonight is the last 6 hours (as the advisor's WonTonight), so a raid past midnight stays one night
        local recent = d.time and (FT.Time() - d.time < 6 * 3600 or days[date("%Y-%m-%d", d.time)])
        if d.winner == who and recent and FT.InLine(d.itemID, d.link) then
            if not found or d.time > found.time then found = d end
        end
    end
    return found
end

---------------------------------------------------------------------------
-- pugs: in the raid, not in the guild
---------------------------------------------------------------------------
function ML.Pugs()
    local out = {}
    if not (IsInRaid and IsInRaid()) then return out end
    for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do
        local ok, name, _, _, _, _, class = pcall(GetRaidRosterInfo, i)
        if ok and name and not (issecretvalue and issecretvalue(name)) then
            local s = Short(name)
            if s ~= FT.Me() and FT.Officers.InGuild and not FT.Officers.InGuild(s) then out[#out + 1] = { who = s, class = class } end
        end
    end
    table.sort(out, function(a, b) return a.who < b.who end)
    return out
end
function ML.ClassOf(who)
    for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do
        local ok, name, _, _, _, _, class = pcall(GetRaidRosterInfo, i)
        if ok and name and Short(name) == who then return class end
    end
    local p = FT.Data.players[who]
    local r = FT.db and FT.db.roster and FT.db.roster[who]
    return (p and p.class) or (r and r.class)
end

---------------------------------------------------------------------------
-- a PvP piece: mostly stamina, no tank stats, nobody's real raid upgrade
---------------------------------------------------------------------------
-- rough worth of each of the game's stats, to see how much of an item is stamina
local WORTH = {
    ITEM_MOD_STAMINA_SHORT = 1, ITEM_MOD_STRENGTH_SHORT = 1, ITEM_MOD_AGILITY_SHORT = 1, ITEM_MOD_INTELLECT_SHORT = 1,
    ITEM_MOD_SPIRIT_SHORT = 1, ITEM_MOD_ATTACK_POWER_SHORT = 0.5, ITEM_MOD_RANGED_ATTACK_POWER_SHORT = 0.4,
    ITEM_MOD_SPELL_POWER_SHORT = 0.86, ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 0.86, ITEM_MOD_SPELL_HEALING_DONE_SHORT = 0.45,
    ITEM_MOD_HIT_RATING_SHORT = 10, ITEM_MOD_CRIT_RATING_SHORT = 10, ITEM_MOD_HIT_SPELL_RATING_SHORT = 10,
    ITEM_MOD_CRIT_SPELL_RATING_SHORT = 10, ITEM_MOD_MANA_REGENERATION_SHORT = 2.5, ITEM_MOD_POWER_REGEN0_SHORT = 2.5,
}
local TANK = { ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = true, ITEM_MOD_DODGE_RATING_SHORT = true, ITEM_MOD_PARRY_RATING_SHORT = true,
    ITEM_MOD_BLOCK_RATING_SHORT = true, ITEM_MOD_BLOCK_VALUE_SHORT = true }
function ML.StatsOf(id, link)
    local gs = (C_Item and C_Item.GetItemStats) or GetItemStats
    local ok, st = pcall(gs or function() end, link or ("item:" .. tostring(id)))
    if ok and type(st) == "table" and next(st) then return st end
    local log = FT.db and FT.db.itemBook and FT.db.itemBook.items and FT.db.itemBook.items[id]
    return log and log.stats or nil
end
-- true, stamina, its share: when the item reads as a PvP piece
function ML.StaminaHeavy(id, link)
    local st = ML.StatsOf(id, link)
    if not st then return false end
    local sta = st.ITEM_MOD_STAMINA_SHORT or 0
    if sta <= 0 then return false end
    local total, biggest = 0, 0
    for k, v in pairs(st) do
        if TANK[k] and (v or 0) > 0 then return false end
        local w = WORTH[k]
        if w and type(v) == "number" then
            total = total + w * v
            if k ~= "ITEM_MOD_STAMINA_SHORT" and w * v > biggest then biggest = w * v end
        end
    end
    return total > 0 and sta >= biggest and sta / total >= 0.4, sta, total > 0 and sta / total or 0
end
function ML.LooksPvP(id, link, rank)
    if not ML.StaminaHeavy(id, link) then return false end
    for _, c in ipairs(rank or {}) do
        if not c.excluded and (c.up or 0) >= ML.PVP_UP then return false end
    end
    return true
end

---------------------------------------------------------------------------
-- the shortlist
---------------------------------------------------------------------------
-- out for reasons nothing changes (not here, can't wear it, not in the guild, owes a trade, said no)
local function HardOut(c)
    local o = c.excluded
    return o == L["not in this raid"] or o == L["can't use it"] or o == L["not in the guild"] or o == L["owes a trade"]
        or o == L["said not for me"] or o == L["gets the other one"]
end
-- one line on why someone's on it (the advisor's, so every screen says the same; Extra/Logic8.lua)
function ML.Why(c)
    local t = FT.Advisor.Why(c)
    if c.noAddon then t = t .. " · " .. FT.C("orange", L["no addon"]) end
    return t
end
-- the roll's bonus (Data/Extra4.lua): +20 prepared tonight, up to +20 for gear; PvP rolls and pugs none
function ML.Bonus(c, pvp)
    if pvp or not c or c.pug then return 0 end
    return c.bonus or Score.Bonus(c)
end
-- { list = { c... }, sitting = { { c, drop } }, others = { c... }, pugs = { { who, class } }, pvp = bool, rank,
--   officer = why it's the officers' call (no list then), guess = its best guess }
function ML.Shortlist(id, link)
    local rank = FT.Advisor.Rank(id)
    local list, others, sitting, pvpList = {}, {}, {}, {}
    local guess
    for _, c in ipairs(rank) do
        if c.onList then list[#list + 1] = c
        elseif c.sitting then sitting[#sitting + 1] = { c = c, drop = ML.RecentWin(c.who) }
        elseif not c.excluded then others[#others + 1] = c; if rank.officer and c.who == rank.guess then guess = c end
        elseif not HardOut(c) and c.excluded == L["not an upgrade"] then others[#others + 1] = c end
        -- the PvP roll's list: every spec that uses most of the item's stats
        if not HardOut(c) and (c.waste == nil or c.waste < 50) and c.excluded ~= L["tanks first on this item"] then pvpList[#pvpList + 1] = c end
    end
    for i = #sitting, 1, -1 do table.insert(others, 1, sitting[i].c) end
    -- the officer's call: its best guess first among everyone who can use it
    if guess then
        for i, c in ipairs(others) do if c == guess then table.remove(others, i) break end end
        table.insert(others, 1, guess)
    end
    local pvp = ML.LooksPvP(id, link, rank)
    return { list = list, sitting = sitting, others = others, pugs = ML.Pugs(), pvp = pvp, pvpList = pvpList, rank = rank, top = rank.top or 0,
        officer = rank.officer, guess = guess }
end

---------------------------------------------------------------------------
-- the roll
---------------------------------------------------------------------------
-- the session the officer runs: { id, sid, link, pvp, names = { who = { bonus, pug } }, order, rolls = { who = n },
--   passed = { who = true }, ends, closed }
ML.session = nil
-- what a raider was asked: { sid, id, link, bonus, pvp, ends, by }
ML.asked = nil

local rollPat
local function RollPattern()
    if rollPat then return rollPat end
    local s = type(RANDOM_ROLL_RESULT) == "string" and RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
    local order, i = {}, 0
    -- "%1$s"-style placeholders keep their order; plain ones go in turn
    local pat = s:gsub("([%(%)%.%[%]%*%+%-%?%^%$])", "%%%1")
    pat = pat:gsub("%%(%d)%%%$([sd])", function(n, k) order[#order + 1] = tonumber(n); return k == "s" and "\001" or "\002" end)
    pat = pat:gsub("%%([sd])", function(k) i = i + 1; order[#order + 1] = i; return k == "s" and "\001" or "\002" end)
    pat = "^" .. pat:gsub("\001", "(.+)"):gsub("\002", "(%%d+)") .. "$"
    if #order == 0 then for n = 1, 4 do order[n] = n end end
    rollPat = { pat = pat, order = order }
    return rollPat
end
-- "Love rolls 88 (1-100)" -> "Love", 88, 1, 100
function ML.ParseRoll(msg)
    if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return nil end
    local p = RollPattern()
    local caps = { msg:match(p.pat) }
    if #caps < 4 then return nil end
    local a = {}
    for k, n in ipairs(p.order) do a[n] = caps[k] end
    return Short(a[1]), tonumber(a[2]), tonumber(a[3]), tonumber(a[4])
end

local function Fire() FT.Fire("FT_ML") end
-- the rolls so far, best first: { who, roll, bonus, total, pug, passed }
function ML.Results(s)
    s = s or ML.session
    local out = {}
    if not s then return out end
    for _, who in ipairs(s.order) do
        local n = s.names[who]
        local r = s.rolls[who]
        out[#out + 1] = { who = who, roll = r, bonus = n.bonus, total = r and (r + n.bonus) or nil, pug = n.pug, passed = s.passed[who] }
    end
    table.sort(out, function(a, b)
        if (a.total or -1) ~= (b.total or -1) then return (a.total or -1) > (b.total or -1) end
        if (a.roll or -1) ~= (b.roll or -1) then return (a.roll or -1) > (b.roll or -1) end
        return a.who < b.who
    end)
    return out
end
-- everyone has rolled or passed
local function AllIn(s)
    for _, who in ipairs(s.order) do if not (s.rolls[who] or s.passed[who]) then return false end end
    return true
end
-- tied at the top: their names (2 or more), else nil
function ML.Tie(s)
    local r = ML.Results(s)
    if not (r[1] and r[1].total and r[2] and r[2].total and r[1].total == r[2].total) then return nil end
    local out = {}
    for _, x in ipairs(r) do if x.total == r[1].total then out[#out + 1] = x.who end end
    return out
end
function ML.Close()
    local s = ML.session
    if not s or s.closed then return end
    s.closed = true
    Fire()
end

-- entries: { { who, bonus, pug, nights } }; pvp: the PvP roll
function ML.Start(id, link, entries, pvp, rolloff)
    if not (FT.Officers.IsMe() or (FT.Test and FT.Test.on)) then return end
    local sid = tostring(math.floor(FT.Time())) .. tostring(math.random(10, 99))
    local s = { id = id, link = link, pvp = pvp and true or nil, sid = sid, names = {}, order = {}, rolls = {}, passed = {},
        ends = Now() + ML.SECS, started = Now(), rolloff = rolloff }
    -- (Update 21) a tie's roll-off keeps who was on the first roll (lost it: a night; didn't roll: halved)
    local prev = ML.session
    if rolloff and prev and prev.id == id then
        s.prior = prev.prior or {}
        for n, x in pairs(prev.names or {}) do if not x.pug then s.prior[n] = (prev.rolls[n] ~= nil) and not prev.passed[n] end end
    end
    local parts, words = {}, {}
    for _, e in ipairs(entries) do
        s.names[e.who] = { bonus = e.bonus or 0, pug = e.pug }
        s.order[#s.order + 1] = e.who
        parts[#parts + 1] = e.who .. ":" .. tostring(e.bonus or 0)
        words[#words + 1] = e.who
    end
    ML.session = s
    local what = link or FT.ItemText(id)
    local names = table.concat(words, ", ")
    -- (Update 19, the mug) one raid warning names who rolls; they type /roll. No Roll / Pass bar, no other line.
    if rolloff then
        ML.Warn(string.format(L["TIE %s: %s roll again. /roll"], what, names))
    elseif pvp then
        ML.Warn(string.format(L["PvP ROLL %s: %s. /roll (no bonuses)"], what, names))
    else
        ML.Warn(string.format(L["ROLL %s: %s. /roll"], what, names))
    end
    -- who's rolling, for every copy's mug (the listed raider's glows)
    if not Sealed() then
        Comm.Send(table.concat({ "MR", sid, tostring(id), pvp and "1" or "0", tostring(ML.SECS), table.concat(parts, ",") }, "\t"), "RAID")
    end
    C_Timer.After(ML.SECS + 2, function() if ML.session == s then ML.Close() end end)
    Fire()
    return s
end

-- a roll the game reported
function ML.OnSystem(msg)
    -- (Update 19) a raider's mug card counts the rolls too
    local wt = ML.watch
    if wt and not wt.done then
        local who, n, lo, hi = ML.ParseRoll(msg)
        if who and n and lo == 1 and hi == 100 and wt.bonus[who] and not wt.rolls[who] and Now() <= wt.ends + 2 then
            wt.rolls[who] = n
            FT.Fire("FT_ML_WATCH")
        end
    end
    local s = ML.session
    if not s or s.closed then return end
    local who, n, lo, hi = ML.ParseRoll(msg)
    if not (who and n) or lo ~= 1 or hi ~= 100 then return end
    if not s.names[who] or s.rolls[who] or s.passed[who] then return end
    if Now() > s.ends + 2 then return end
    s.rolls[who] = n
    if AllIn(s) then s.closed = true end
    Fire()
end
FT.On("CHAT_MSG_SYSTEM", function(msg) ML.OnSystem(msg) end)

-- a listed raider passed (their bar's Pass)
Comm.On("MP", function(f, sender)
    local s = ML.session
    if not (s and f[2] == s.sid) or s.closed then return end
    local who = Short(sender)
    if s.names[who] and not s.rolls[who] then
        s.passed[who] = true
        if AllIn(s) then s.closed = true end
        Fire()
    end
end)

-- the officer gives it: through master loot when the loot window has it, and the line in raid chat
local function SlotOf(id, link)
    for slot = 1, (GetNumLootItems and GetNumLootItems() or 0) do
        local ok, l = pcall(GetLootSlotLink, slot)
        if ok and l and (l == link or tonumber(tostring(l):match("item:(%d+)")) == id) then return slot end
    end
end
function ML.CanHand(id, link)
    if not (GetMasterLootCandidate and GiveMasterLoot) then return false end
    local slot = SlotOf(id, link)
    if not slot then return false end
    local ok, c = pcall(GetMasterLootCandidate, slot, 1)
    return ok and c ~= nil, slot
end
local function Hand(id, link, who)
    local can, slot = ML.CanHand(id, link)
    if not can then return false end
    for i = 1, 40 do
        local ok, c = pcall(GetMasterLootCandidate, slot, i)
        if not ok or not c then break end
        if Short(c) == who then pcall(GiveMasterLoot, slot, i) return true end
    end
    return false
end
function ML.Give(who, id, link, why)
    local s = ML.session
    id = id or (s and s.id)
    link = link or (s and s.link)
    if not (who and id) then return end
    local what = link or FT.ItemText(id)
    local line
    local r
    if s and s.id == id then for _, x in ipairs(ML.Results(s)) do if x.who == who then r = x end end end
    if why then
        line = string.format(L["GHC: %s takes %s (%s). Grats!"], who, what, why)
    elseif r and r.roll and s.pvp then
        line = string.format(L["GHC: %s takes %s (PvP roll, %d). Grats!"], who, what, r.roll)
    elseif r and r.roll and (r.bonus or 0) > 0 then
        line = string.format(L["GHC: %s takes %s (%d + %d bonus = %d). Grats!"], who, what, r.roll, r.bonus, r.total)
    elseif r and r.roll then
        line = string.format(L["GHC: %s takes %s (%d). Grats!"], who, what, r.roll)
    else
        line = string.format(L["GHC: %s takes %s. Grats!"], who, what)
    end
    ML.Say(line)
    local handed = not Sealed() and Hand(id, link, who)
    if not handed and not Sealed() then
        FT.Print(string.format(L["Hand %s to %s from the loot window (it wasn't open)."], what, FT.Name(who)))
    end
    if s and s.id == id then
        if not Sealed() then Comm.Send(table.concat({ "MD", s.sid, who }, "\t"), "RAID") end
        ML.session = nil
    end
    -- the winning roll, for the loot log ("88 + 10"; Extra/Logic19.lua)
    local rollText = r and r.roll and (s and s.pvp and tostring(r.roll) or ((r.bonus or 0) > 0 and (r.roll .. " + " .. r.bonus) or tostring(r.roll))) or nil
    -- (Update 21) who was named on the roll and whether they rolled (passes are noted for the officers). Not for a PvP
    -- roll, pugs, or a Give with no roll started.
    local named
    if s and s.id == id and not s.pvp then
        named = {}
        for n, rolled in pairs(s.prior or {}) do named[n] = rolled end
        for n, x in pairs(s.names or {}) do if not x.pug then named[n] = (s.rolls[n] ~= nil) and not s.passed[n] end end
    end
    FT.Fire("FT_ML_GIVEN", id, who, rollText, named)
    Fire()
    return handed
end
function ML.Cancel()
    local s = ML.session
    if s and not Sealed() then Comm.Send(table.concat({ "MD", s.sid, "" }, "\t"), "RAID") end
    ML.session = nil
    Fire()
end
-- (Update 19) the roll's over: raiders' mugs let it go
-- (Update 21) a roll's end can reach a copy before its start (the raid simulator's slow messages showed it): the
-- ended ones are kept a while, so a late start doesn't leave a roll stuck on the mug
local ended = {}
Comm.On("MD", function(f, sender)
    if not FT.Officers.Is(Short(sender)) then return end
    if f[2] then ended[f[2]] = Now() end
    for k, t in pairs(ended) do if Now() - t > 600 then ended[k] = nil end end
    local wt = ML.watch
    if not (wt and f[2] == wt.sid) then return end
    wt.done, wt.winner = true, (f[3] or "") ~= "" and f[3] or nil
    ML.watch = nil
    FT.Fire("FT_ML_WATCH")
end)

---------------------------------------------------------------------------
-- a raider asked to roll
---------------------------------------------------------------------------
Comm.On("MR", function(f, sender)
    local by = Short(sender)
    if not FT.Officers.Is(by) then return end
    local sid, id, pvp, secs, list = f[2], tonumber(f[3]), f[4] == "1", tonumber(f[5]) or ML.SECS, f[6] or ""
    if sid and ended[sid] then return end
    local me, names, bonus = FT.Me(), {}, {}
    local mine
    for part in list:gmatch("[^,]+") do
        local who, b = part:match("^(.-):(%-?%d+)$")
        if who then names[#names + 1] = who; bonus[who] = tonumber(b) or 0; if who == me then mine = tonumber(b) or 0 end end
    end
    -- (Update 19, the mug) no Roll / Pass bar and no chat line: the mug shows up (glowing for the listed raiders),
    -- and its card shows who's rolling and the rolls as they come in
    ML.watch = { sid = sid, id = id, pvp = pvp, mine = mine ~= nil, myBonus = mine, ends = Now() + secs, by = by,
        names = names, bonus = bonus, rolls = {} }
    local w = ML.watch
    C_Timer.After(secs + 120, function() if ML.watch == w then ML.watch = nil; FT.Fire("FT_ML_WATCH") end end)
    FT.Fire("FT_ML_WATCH")
end)
function ML.RollNow()
    local a = ML.asked
    if not a then return end
    if RandomRoll then pcall(RandomRoll, 1, 100) end
    a.rolled = true
    ML.asked = nil
    FT.Fire("FT_ML_ASKED")
end
function ML.PassNow()
    local a = ML.asked
    if not a then return end
    Comm.Send(table.concat({ "MP", a.sid }, "\t"), "RAID")
    ML.asked = nil
    FT.Fire("FT_ML_ASKED")
end

---------------------------------------------------------------------------
-- the master looter opens a corpse: the purples in it, one card each
---------------------------------------------------------------------------
ML.queue = {}
local function Quality(link, id)
    local q = tonumber(tostring(link or ""):match("|cnIQ(%d):") or "")
    if q then return q end
    if C_Item and C_Item.GetItemQualityByID then local ok, x = pcall(C_Item.GetItemQualityByID, link or id); if ok and x then return x end end
    local _, q2 = FT.Item(id)
    return q2
end
function ML.Queue(id, link)
    for _, e in ipairs(ML.queue) do if e.id == id and (e.link == link or not link) and not e.done then return e end end
    local e = { id = id, link = link, t = FT.Time() }
    ML.queue[#ML.queue + 1] = e
    Fire()
    return e
end
function ML.Current()
    -- (Update 19) the drop the officer picked on the card's tabs, else the first waiting
    local p = ML.pick
    if p and not p.done then return p end
    for _, e in ipairs(ML.queue) do if not e.done then return e end end
end
-- the drops still waiting
function ML.Pending()
    local out = {}
    for _, e in ipairs(ML.queue) do if not e.done then out[#out + 1] = e end end
    return out
end
-- (Update 19) handed out some other way (the game's own master-loot menu, a trade): the mug lets it go once the
-- game says someone got it
FT.On("FT_LOOT_CHANGED", function()
    local changed = false
    for _, e in ipairs(ML.queue) do
        if not e.done and not (ML.session and ML.session.id == e.id) then
            for _, d in ipairs(FT.db and FT.db.drops or {}) do
                if d.itemID == e.id and d.winner and (d.time or 0) >= (e.t or 0) - 5 and not d.mugSeen then
                    d.mugSeen, e.done, changed = true, true, true
                    break
                end
            end
        end
    end
    if changed then Fire() end
end)
function ML.Done(e)
    if e then e.done = true end
    Fire()
end
FT.On("LOOT_OPENED", function()
    if not (FT.Loot.MasterLoot and FT.Loot.MasterLoot()) then return end
    if not FT.Officers.IsMe() then return end
    for slot = 1, (GetNumLootItems and GetNumLootItems() or 0) do
        local ok, link = pcall(GetLootSlotLink, slot)
        local id = ok and link and tonumber(tostring(link):match("item:(%d+)"))
        if id then
            local mine = GetMasterLootCandidate and select(2, pcall(GetMasterLootCandidate, slot, 1))
            if mine and (Quality(link, id) or 0) >= 4 and FT.InLine(id, link) then ML.Queue(id, link) end
        end
    end
end)
FT.On("FT_ML_GIVEN", function(id)
    for _, e in ipairs(ML.queue) do if e.id == id and not e.done then e.done = true break end end
end)

-- /ghc roll [item]: the card for any item, for an officer who isn't the master looter (they hand it over by trade)
local slash = SlashCmdList and SlashCmdList["GHCLABS"]
if slash then
    SlashCmdList["GHCLABS"] = function(msg)
        local raw = msg or ""
        local cmd = raw:lower():match("^%s*(%S+)")
        if cmd == "roll" then
            local id = tonumber(raw:match("item:(%d+)") or raw:match("roll%s+(%d+)") or "")
            local link = raw:match("(|c.-|h|r)")
            if not FT.Officers.IsMe() then FT.Print(L["Only officers start a roll."]) return end
            if not id then FT.Print(L["Type /ghc roll and shift-click the item."]) return end
            ML.Queue(id, link)
            return
        elseif cmd == "call" then
            if FT.RaidCall and FT.RaidCall.Open then FT.RaidCall.Open() end
            return
        end
        return slash(msg)
    end
end
