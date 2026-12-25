-- GHCLabs (v1.11): the clarity batch.
--   Leveling enchants count half on the BiS tab's gear view (everything else in full).
--   My picks: a raider marks the piece they really use in a slot; it counts as their best once an officer OKs it, or
--   by itself when its stats are within 8% of the #1.
--   Tier: a set piece that gives you your 2-piece bonus counts as at least a 2.5% upgrade.
--   The full breakdown for everyone: the officer who hands an epic out from the roll card sends who rolled and why
--   (Update 21: the roll's own numbers, not points), so anyone can press Why and see what officers saw. A copy for
--   Discord. The rules for Discord.
local ADDON, FT = ...
local L, Comm = FT.L, FT.Comm
local F, Advisor, Score = FT.Factors, FT.Advisor, FT.Score
local D = FT.Data

---------------------------------------------------------------------------
-- Leveling enchants (from MythicSim's enchant data: Minor, Lesser, the early armor kits, profession gloves; Lesser
-- Arcanums and Minor Speed are raid enchants and count in full; Update 6: Minor Haste (931) too, Wowhead's best gloves
-- enchant for several casters and healers)
---------------------------------------------------------------------------
FT.WEAK_ENCHANTS = { [1] = true, [15] = true, [24] = true, [34] = true, [44] = true, [63] = true, [65] = true, [66] = true,
    [241] = true, [242] = true, [243] = true, [246] = true, [247] = true, [248] = true, [249] = true, [250] = true,
    [255] = true, [256] = true, [723] = true, [744] = true, [783] = true, [804] = true, [805] = true, [823] = true,
    [844] = true, [845] = true, [846] = true, [847] = true, [849] = true, [853] = true, [854] = true, [863] = true,
    [865] = true, [866] = true, [906] = true, [909] = true, [924] = true, [930] = true, [1897] = true,
    [2603] = true, [2618] = true, [8203] = true, [8204] = true, [8208] = true, [8209] = true, [8210] = true,
    [8481] = true, [8484] = true, [8487] = true, [8734] = true }

---------------------------------------------------------------------------
-- My picks. db.myPicks[slot] = id (mine); db.raiderPicks[who] = { ts, picks = { [slot] = id } } (everyone's, as sent);
-- db.shared.pickOk[who|slot] = { id, ts, by } (officers' OKs, shared like the officers' BiS picks).
--   "MP" ts, "slot=id;slot=id"             a raider's picks (GUILD), from the raider
--   "MO" ts, who, slot, id (0 = taken back)  an officer's OK (GUILD; whispered to catch someone up)
---------------------------------------------------------------------------
local MP = {}
FT.MyPicks = MP

local function OkDB()
    FT.db.shared.pickOk = FT.db.shared.pickOk or {}
    return FT.db.shared.pickOk
end
local function Mine() FT.db.myPicks = FT.db.myPicks or {}; return FT.db.myPicks end
local function Theirs(who)
    if who == (D.me or FT.Me()) then return Mine() end
    local r = FT.db.raiderPicks and FT.db.raiderPicks[who]
    return r and r.picks or {}
end

-- an officer's OK on this pick (the id must match: a new pick needs a new OK)
function MP.Approved(who, slot, id)
    local o = OkDB()[who .. "|" .. slot]
    return o and o.id == id and o.by or nil
end
-- close enough to count without anyone's OK: within 8% of the #1 (by the lists or its stats)
function MP.Close(who, slot, id)
    local p = D.players[who] or {}
    return F.SlotCredit and F.SlotCredit(p.slug, slot, id) >= F.STEP_NEAR
end
-- { [slot] = { id, ok, why } }: ok when an officer OK'd it or it's close enough
function F.PicksOf(who)
    local out = {}
    for slot, id in pairs(Theirs(who)) do
        local by = MP.Approved(who, slot, id)
        local close = not by and MP.Close(who, slot, id)
        out[slot] = { id = id, ok = (by or close) and true or false, by = by, close = close or nil }
    end
    return out
end

local function SendMine(channel, target)
    local t = {}
    for slot, id in pairs(Mine()) do t[#t + 1] = slot .. "=" .. id end
    table.sort(t)
    Comm.Send(table.concat({ "MP", tostring(FT.db.myPicksTs or FT.Time()), table.concat(t, ";") }, "\t"), channel, target)
end
-- set (or clear, id nil) my pick for a slot
function MP.Set(slot, id)
    if not (FT.db and slot) then return end
    Mine()[slot] = id
    FT.db.myPicksTs = FT.Time()
    SendMine("GUILD")
    if FT.Advisor.ClearStats then FT.Advisor.ClearStats() end
    FT.Fire("FT_MYPICKS")
end
function MP.Get(slot) return FT.db and Mine()[slot] end

Comm.On("MP", function(f, sender)
    local who = FT.Roster.Short(sender)
    local ts = tonumber(f[2])
    if not (who and ts) or who == (D.me or FT.Me()) then return end
    FT.db.raiderPicks = FT.db.raiderPicks or {}
    local cur = FT.db.raiderPicks[who]
    if cur and cur.ts >= ts then return end
    local picks = {}
    for slot, id in (f[3] or ""):gmatch("([^=;]+)=(%d+)") do
        if F.GEAR_SLOTS and F.GEAR_SLOTS[slot] then picks[slot] = tonumber(id) end
    end
    FT.db.raiderPicks[who] = { ts = ts, picks = picks }
    FT.Fire("FT_MYPICKS", who)
end)

local function SendOk(key, channel, target)
    local o = OkDB()[key]
    if not o then return end
    local who, slot = key:match("^(.-)|(.*)$")
    Comm.Send(table.concat({ "MO", tostring(o.ts), who, slot, tostring(o.id or 0) }, "\t"), channel, target)
end
-- an officer OKs (id) or takes back (nil) a raider's pick
function MP.SetOk(who, slot, id)
    if not FT.Officers.IsMe() then return false end
    local key = who .. "|" .. slot
    local ts = math.max(FT.Time(), ((OkDB()[key] or {}).ts or 0) + 1)
    OkDB()[key] = { id = id, ts = ts, by = FT.Me() }
    if ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = ts end
    SendOk(key, "GUILD")
    FT.Fire("FT_MYPICKS", who)
    return true
end
Comm.On("MO", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts, who, slot, id = tonumber(f[2]), f[3], f[4], tonumber(f[5])
    if not (ts and who and slot) then return end
    local key = who .. "|" .. slot
    local cur = OkDB()[key]
    if cur and cur.ts >= ts then return end
    OkDB()[key] = { id = (id and id > 0) and id or nil, ts = ts, by = FT.Roster.Short(sender) }
    if ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = ts end
    FT.Fire("FT_MYPICKS", who)
end)
-- catching someone up: the OKs newer than their copy go with the rest of the officers' changes
local catchUp0 = FT.Share.CatchUp
function FT.Share.CatchUp(name, theirStamp)
    catchUp0(name, theirStamp)
    if not FT.Officers.IsMe() then return end
    theirStamp = tonumber(theirStamp) or 0
    for key, o in pairs(OkDB()) do if (o.ts or 0) > theirStamp then SendOk(key, "WHISPER", name) end end
end
-- my picks go out at login and when I join a raid group (at most every 10 minutes), so the lead's copy has them
local lastSent = 0
local function Announce()
    if not (FT.db and next(Mine()) and FT.Time() - lastSent > 600) then return end
    lastSent = FT.Time()
    SendMine("GUILD")
end
FT.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(30, Announce) end)
FT.On("GROUP_ROSTER_UPDATE", function() if IsInRaid and IsInRaid() then Announce() end end)

-- the picks waiting for an officer: { { who, slot, id } } (officers' list)
function MP.Waiting()
    local out = {}
    for who, r in pairs(FT.db and FT.db.raiderPicks or {}) do
        for slot, id in pairs(r.picks or {}) do
            if not MP.Approved(who, slot, id) and not MP.Close(who, slot, id) then out[#out + 1] = { who = who, slot = slot, id = id } end
        end
    end
    table.sort(out, function(a, b) return a.who == b.who and a.slot < b.slot or a.who < b.who end)
    return out
end

---------------------------------------------------------------------------
-- Tier: the piece that gives you your 2-piece bonus counts as at least a small upgrade (Forever's 2-piece bonuses
-- are flat: +1% hit, +7 defense, +10 spirit...). Pieces of the set you own, worn or seen on you.
---------------------------------------------------------------------------
function F.SetOf(id)
    if not id then return nil end
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not f then return nil end
    local ok, a = pcall(function() return select(16, f(id)) end)
    return ok and tonumber(a) and tonumber(a) > 0 and tonumber(a) or nil
end
function F.SetPieces(who, setID, skip)
    local g = Advisor.Gear(who)
    local seen, n = {}, 0
    local function Count(x) if x and not seen[x] and x ~= skip and F.SetOf(x) == setID then seen[x] = true; n = n + 1 end end
    for _, x in pairs(g and g.slots or {}) do Count(x) end
    for _, x in ipairs(g and g.bag or {}) do Count(x) end
    return n
end
-- the 2-piece floor on one candidate's numbers (c.up: their upgrade %, nil when their gear isn't known)
function F.TierBump(c, who, id)
    local set = F.SetOf(id)
    if set and c.up ~= nil and F.SetPieces(who, set, id) == 1 then
        local floor = Score.UP_FULL / 2
        if c.up < floor then c.up, c.setTwo = floor, true end
    end
    return c
end
local For0 = F.For
function F.For(who, id)
    local c = For0(who, id)
    if D.live and c then F.TierBump(c, who, id) end
    return c
end

---------------------------------------------------------------------------
-- The full breakdown for everyone (Update 21: the roll's, not points). The officer who hands an epic out from the roll
-- card sends what the shortlist was made of, so anyone can press Why and see what officers saw:
--   "XW" id, winner, rows, officer's call, the winning roll, who was named
--   rows: who,place,upgrade,bis,gear,bonus,prepared,out joined with "|"  (place: L on the roll, S sat out, G best
--   guess, I in line, O out; gear: the gear part of the bonus; prepared: 1, 0 or empty)
--   named: who:1 (rolled) or who:0 (passed or didn't roll), ","
-- Everyone named who passed or didn't roll is noted (officers see passes). Old copies' "XR" (the points) is ignored.
---------------------------------------------------------------------------
local Why = {}
FT.Why = Why
local SKIP_OUT = { [L["not in this raid"]] = true, [L["can't use it"]] = true, [L["not for their spec"]] = true }

local function Num(x) x = tonumber(x) or 0; return (x == math.floor(x)) and tostring(math.floor(x)) or string.format("%.1f", x) end
local function Clean(t) return ((t or ""):gsub("[|,\t:]", " ")) end

function Why.Pack(e)
    local rank = e.rank or {}
    local rows = {}
    for _, r in ipairs(rank) do
        if not (r.excluded and SKIP_OUT[r.excluded]) and #rows < 20 then
            local place = r.onList and "L" or r.sitting and "S" or (rank.officer and r.who == rank.guess) and "G" or r.excluded and "O" or "I"
            local up = r.up and tostring(Score.Up(r)) or ""
            local prep = r.prepped == true and "1" or r.prepped == false and "0" or ""
            rows[#rows + 1] = table.concat({ r.who, place, up, (r.bis or 0) >= 0.99 and "1" or "", tostring(r.gearBonus or Score.GearBonus(r)), tostring(r.bonus or ""), prep,
                Clean(r.excluded), r.effect and "1" or "" }, ",")
        end
    end
    local named = {}
    for who, rolled in pairs(e.named or {}) do named[#named + 1] = Clean(who) .. ":" .. (rolled and "1" or "0") end
    table.sort(named)
    return table.concat({ "XW", tostring(e.id), e.who or "", table.concat(rows, "|"), rank.officer or "", e.roll or "", table.concat(named, ",") }, "\t")
end
function Why.Unpack(f)
    local id = tonumber(f[2])
    if not id then return nil end
    -- the loot log's packs from before Update 21 ("XR", the points): who was in line, and the winner
    if f[1] == "XR" then
        local rank = { list = {}, sitting = {}, legacy = true }
        for row in (f[5] or ""):gmatch("[^|]+") do
            local p = {}
            for v in (row .. ","):gmatch("([^,]*),") do p[#p + 1] = v end
            local out = p[10]
            local r = { who = p[1], excluded = (out and out ~= "") and out or nil, legacy = true }
            r.score = r.excluded and -1 or 0
            r.reasons = r.excluded and { FT.C("down", r.excluded) } or { "" }
            rank[#rank + 1] = r
        end
        return id, f[3], rank, (f[7] or "") ~= "" and f[7] or nil, nil
    end
    if f[1] ~= "XW" then return nil end
    local rank = { list = {}, sitting = {} }
    for row in (f[4] or ""):gmatch("[^|]+") do
        local p = {}
        for v in (row .. ","):gmatch("([^,]*),") do p[#p + 1] = v end
        local r = { who = p[1], up = tonumber(p[3]), bis = p[4] == "1" and 1 or nil, gearBonus = tonumber(p[5]), bonus = tonumber(p[6]),
            prepped = p[7] == "1" or (p[7] == "0" and false) or nil, effect = p[9] == "1" or nil }
        r.excluded = (p[8] and p[8] ~= "") and p[8] or nil
        r.onList = p[2] == "L" or nil
        r.sitting = p[2] == "S" or nil
        if p[2] == "G" then rank.guess = r.who end
        if r.onList then rank.list[#rank.list + 1] = r.who end
        if r.sitting then rank.sitting[#rank.sitting + 1] = r.who end
        r.total = not r.excluded and r.bonus or nil
        r.score = r.excluded and -1 or (r.onList and 1000 or 0) + (r.bonus or 0)
        r.reasons = r.excluded and { FT.C("down", r.excluded) } or { Advisor.Why(r) }
        rank[#rank + 1] = r
    end
    rank.officer = (f[5] or "") ~= "" and f[5] or nil
    local named
    if (f[7] or "") ~= "" then
        named = {}
        for who, v in (f[7]):gmatch("([^:,]+):(%d)") do named[who] = v == "1" end
    end
    return id, f[3], rank, (f[6] or "") ~= "" and f[6] or nil, named
end

-- (Update 21) named on a roll and passed or didn't roll: noted for the officers (once per item and person)
function Why.Pass(who, id)
    if not (who and id and FT.db) then return end
    FT.db.passes = FT.db.passes or {}
    local list = FT.db.passes[who] or {}
    FT.db.passes[who] = list
    for _, b in ipairs(list) do if type(b) == "table" and b.id == id and FT.Time() - (b.t or 0) < 3 * 3600 then return end end
    list[#list + 1] = { t = FT.Time(), id = id, v21 = true }
    while #list > 40 do table.remove(list, 1) end
end
-- after an epic goes out: the named who didn't roll are noted as passing (nothing else carries over: no waiting)
function Why.LostOut(rank, who, id, named)
    for n, rolled in pairs(named or {}) do
        if n ~= who and not rolled then Why.Pass(n, id) end
    end
end

-- the handed-out epics' rankings this session: got[id] = { rank, who, t }
Why.got = {}
-- who was on the roll, for the log's second line: "Kragg +25, Shivv +10"
local function Next(rank)
    local t = {}
    for _, r in ipairs(rank or {}) do
        if #t >= 4 then break end
        if r.onList then t[#t + 1] = r.who .. " +" .. tostring(r.bonus or 0) end
    end
    if #t == 0 and rank and rank.officer then return L["officer's call"] end
    return table.concat(t, ", ")
end
-- once per item and winner (the giving officer's own copy and the raid's message are the same event)
local function Got(id, who, rank, by, roll, pack, named)
    local had = Why.got[id]
    if had and had.who == who and FT.Time() - had.t < 600 then return end
    Why.got[id] = { rank = rank, who = who, t = FT.Time() }
    Why.LostOut(rank, who, id, named)
    if FT.LootLog then FT.LootLog.Add({ kind = "give", id = id, who = who, by = by, roll = roll, next = Next(rank), pack = pack }) end
    FT.Fire("FT_WHY_CHANGED")
end
-- (Update 20) an officer hands an epic out from the roll card: the ranking it was picked from goes to everyone,
-- with the winning roll ("88 + 10") and (Update 21) who was named on the roll and whether they rolled
FT.On("FT_ML_GIVEN", function(id, who, roll, named)
    if not id or (FT.Practice and FT.Practice.on) or (FT.Test and FT.Test.on) then return end
    local ok, rank = pcall(Advisor.Rank, id)
    if not (ok and type(rank) == "table") then return end
    local pack = Why.Pack({ id = id, who = who, rank = rank, roll = roll, named = named })
    Got(id, who, rank, FT.Me(), roll, pack, named)
    if IsInRaid and IsInRaid() then Comm.Send(pack, "RAID") end
end)
Comm.On("XW", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local id, who, rank, roll, named = Why.Unpack(f)
    if not id then return end
    local packed = {}
    for i = 1, 7 do packed[i] = f[i] or "" end
    Got(id, who ~= "" and who or nil, rank, FT.Roster.Short(sender), roll, table.concat(packed, "\t"), named)
end)

-- the ranking a Why shows: the one handed out with it, else (test, practice, officers) this copy's own count
function Why.RankOf(e)
    if not e then return nil end
    local got = Why.got[e.id]
    if got and got.rank then return got.rank, got end
    local call = nil
    if (FT.Test and FT.Test.on) or e.practice or e.test or FT.Officers.IsMe() then
        local ok, rank = pcall(Advisor.Rank, e.id)
        if ok then return rank, call end
    end
    return nil, call
end

-- why the winner was on the roll and the next one wasn't, or lost it, in plain words: { text }
function Why.Decider(a, b)
    if not (a and b) then return nil end
    if a.onList and b.onList then return { text = L["the roll"] } end
    if a.onList and b.sitting then return { text = string.format(L["%s won an epic tonight or last raid night"], b.who) } end
    if a.onList and (b.up or 0) < (a.up or 0) then return { text = L["a bigger upgrade"] } end
    return nil
end
-- the one line on top: who got it and why
function Why.Headline(rank, winner)
    if not rank then return nil end
    local inPlay = {}
    for _, r in ipairs(rank) do if not r.excluded then inPlay[#inPlay + 1] = r end end
    if not inPlay[1] then return rank.fit and Advisor.DisenchantLine(rank) or L["Nobody could use it: main spec roll."] end
    if rank.officer then
        return string.format(L["Officer's call: %s."], Advisor.UnsureWords(rank.officer)) .. (winner and (" " .. string.format(L["The officers gave it to %s."], winner)) or "")
    end
    local list = rank.list or {}
    if #list <= 1 then return string.format(L["%s was the only one on the list."], list[1] or inPlay[1].who) end
    local t = string.format(L["%d rolled: %s."], #list, table.concat(list, ", "))
    if winner then t = t .. " " .. string.format(L["%s won the roll."], winner) end
    return t
end

-- the breakdown as Discord text, for answering "why didn't I get it": who rolled, with what, and why the rest didn't
function Why.Discord(e, rank)
    rank = rank or Why.RankOf(e)
    if not rank then return "" end
    local name = e.link and FT.LinkText and FT.LinkText(e.link):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or FT.ItemText(e.id)
    local out = { "**" .. tostring(name):gsub("[%[%]]", "") .. "**  " .. (Why.Headline(rank, e.who) or "") }
    if e.roll then out[#out + 1] = string.format(L["Winning roll: %s"], e.roll) end
    out[#out + 1] = "```"
    for i, r in ipairs(rank) do
        if i > 15 then break end
        local place = r.onList and L["rolled"] or r.sitting and L["sat out"] or (rank.officer and r.who == rank.guess) and L["best guess"] or r.excluded and ("out: " .. r.excluded) or L["in line"]
        local bits = r.excluded and "" or Advisor.Why(r)
        out[#out + 1] = string.format("%-12s %-10s %s", r.who, place, bits)
    end
    out[#out + 1] = "```"
    out[#out + 1] = L["Fixed rules, not AI: the same numbers always give the same list. Rules in GHCLabs explains them."]
    return table.concat(out, "\n")
end

---------------------------------------------------------------------------
-- The rules for Discord (Update 21: one system, the roll)
---------------------------------------------------------------------------
local Rules = {}
FT.RulesText = Rules
function Rules.Discord()
    local t = {
        "**" .. L["How GHCLabs hands out epics"] .. "**",
        L["Fixed rules, not AI. Every epic: an officer opens the mug, GHCLabs names who rolls, the officer starts the roll."],
        "",
        "**" .. L["1. Who's in line"] .. "**",
        L["- It's for your spec: each spec's stats come from the gear its own BiS lists pick, and an item is for the specs that would use the most of it. Nobody here it's for: disenchant (anyone can still roll)."],
        L["- It's an upgrade for you, by your spec's sim stat weights, against the best you've worn in that slot. Wearing worse than your spec's pre-raid BiS? It counts from pre-raid BiS, so coming in bad gear doesn't help."],
        L["- Off spec: set a second spec on Me. Its epics come to you only when nobody's main spec gets a real upgrade (5%+); it counts 6 hours after you set it."],
        "",
        "**" .. L["2. Who rolls"] .. "**",
        L["- Everyone in line whose upgrade is at least half the biggest one on offer. A BiS piece doesn't put you on by itself: the upgrade decides."],
        L["- Core raiders first: the officers tag who the raid is built around. Someone not core rolls when no core raider is on the list."],
        L["- An officer can take someone off a roll. The reason shows in the Why, for everyone."],
        L["- Won an epic tonight or last raid night? You sit out while someone else on the list hasn't won."],
        L["- One name on the list: it's theirs."],
        "",
        "**" .. L["3. The roll"] .. "**",
        L["- /roll, plus 20 if you came prepared tonight (flask, elixir, food, a Blasted Lands buff, a stone or oil, ready at the first boss pull or for half the pulls)."],
        L["- Plus up to 20 for your gear: half for your recommended enchants, half for your slots at pre-raid BiS or better. Raid gear counts too, but dungeon and crafted pre-raid BiS gets you all of it."],
        L["- No nights of waiting and no attendance: travel, alts and roster changes don't hold anyone back."],
        "",
        "**" .. L["4. The officer's call"] .. "**",
        L["- When GHCLabs can't tell who an item is for (the game won't describe it, its worth is an effect it can't measure, nobody gets a real 5% upgrade by its stats, even a BiS piece, or it isn't clearly any spec's), it doesn't make a list. It says its best guess, and the officers pick who rolls."],
        "",
        L["- Parses don't decide loot."],
        L["- Officers start every roll, and can give an item to someone else. After every epic, Past nights has Why: who rolled, with what, and why the rest didn't."],
    }
    return table.concat(t, "\n")
end

---------------------------------------------------------------------------
-- Worked examples for How it works: made-up raiders through the real rules (Data/Extra4.lua), so the examples
-- always match what happens
---------------------------------------------------------------------------
Rules.EXAMPLES = {
    {
        title = L["Who rolls"],
        item = L["A belt drops. Three can use it:"],
        cands = {
            { who = "Kael", note = L["+12% upgrade, prepared, gear 70%"], up = 12, gear = 0.7, prepped = true },
            { who = "Brakka", note = L["+7% upgrade, prepared, gear 40%"], up = 7, gear = 0.4, prepped = true },
            { who = "Vexx", note = L["+3% upgrade, it's his BiS"], up = 3, bis = 1, gear = 0.9, prepped = true },
        },
        foot = L["Half the biggest upgrade (12%) is 6%: Kael (+34) and Brakka (+28) roll. Vexx's 3% is too small for this one, even as his BiS."],
    },
    {
        title = L["Prepared or not"],
        item = L["Same item, same gear. Sela came with everything, Rynn forgot her flask:"],
        cands = {
            { who = "Sela", note = L["+8%, prepared, gear 50%"], up = 8, gear = 0.5, prepped = true },
            { who = "Rynn", note = L["+8%, no flask, gear 50%"], up = 8, gear = 0.5, prepped = false },
        },
        foot = L["Both roll. Sela adds 30 (20 prepared, 10 gear); Rynn adds 10 for her gear. Next raid with a flask, she gets the 20 too."],
    },
    {
        title = L["The officer's call"],
        item = L["A trinket drops: a little haste and an effect GHCLabs can't measure. Its stats aren't an upgrade for anyone."],
        cands = {
            { who = "Vexx", note = L["rogue"], up = -2, effect = true, gear = 0.6, prepped = true },
            { who = "Shivv", note = L["warrior"], up = -1, effect = true, gear = 0.8, prepped = true },
        },
        foot = L["Nobody gets a real upgrade by its stats, so GHCLabs doesn't guess a list: it names Shivv as its best guess and the officers pick who rolls."],
    },
}
function Rules.Example(i)
    local ex = Rules.EXAMPLES[i]
    if not ex then return nil end
    local cands = {}
    for _, c in ipairs(ex.cands) do
        local x = {}
        for k, v in pairs(c) do x[k] = v end
        cands[#cands + 1] = x
    end
    local r = Score.Decide(cands)
    local out = { title = ex.title, item = ex.item, foot = ex.foot, rows = {}, officer = r.officer, guess = r.guess }
    for _, c in ipairs(r.ranked) do
        out.rows[#out.rows + 1] = { who = c.who, note = c.note, onList = c.onList, bonus = c.bonus, guess = r.officer and c.who == r.guess,
            line = c.onList and string.format(L["rolls +%d"], c.bonus or 0) or (r.officer and c.who == r.guess) and L["best guess"] or L["doesn't roll"] }
    end
    return out
end

---------------------------------------------------------------------------
-- (v1.11) Gear points: what each of your slots and enchants adds to Gear and enchants, for the BiS tab
---------------------------------------------------------------------------
-- why a piece gets its credit: { credit, how } (how: "BiS", "listed, 2% behind", "by its stats, 5% behind", ...)
function F.SlotWhy(slug, slotName, id)
    local lists = F.GearLists(slug)
    local o = lists and lists[slotName]
    if not (o and id) then return 0, L["nothing counted"] end
    local raid = o.raid
    if o.bar == id then return 1, raid and L["the raid #1"] or L["the #1"] end
    local credit = F.SlotCredit(slug, slotName, id, lists)
    local function P(x) return string.format("%+.0f%%", x) end
    local function Pct(bid)
        local b = bid and Advisor.StatScore(bid, slug)
        local sc = b and b > 0 and Advisor.StatScore(id, slug)
        return sc and 100 * (sc - b) / b or nil
    end
    -- (Update 14, 19) where it sits on each list: "#2 Raid", "#3 Pre-raid, #2 Realistic"
    local rs = o.ranks and o.ranks[id]
    local t = {}
    if rs then
        if rs[F.BIS_PHASE] then t[#t + 1] = string.format(L["#%d Raid"], rs[F.BIS_PHASE]) end
        if rs["pre-raid"] then t[#t + 1] = string.format(L["#%d Pre-raid"], rs["pre-raid"]) end
        if rs["pre-raid-realistic"] then t[#t + 1] = string.format(L["#%d Realistic"], rs["pre-raid-realistic"]) end
    end
    local where = #t > 0 and table.concat(t, ", ") or nil
    local pct = Pct(o.bar)
    local vs = raid and L["by its stats: %s vs the raid #1"] or L["by its stats: %s vs the #1"]
    local why
    if credit >= 1 then
        why = (rs and rs[F.BIS_PHASE] and rs[F.BIS_PHASE] <= F.TOP_FULL) and L["counts in full"] or L["within 3% of the #1"]
    elseif credit >= 0.75 then why = L["within 8% of the #1"]
    elseif raid and credit >= F.PRE_SHARE then why = L["pre-raid BiS: counts half"]
    elseif raid and credit > 0 then why = L["pre-raid gear: counts a little"]
    elseif credit > 0 then why = L["further down the list"]
    elseif not pct then return 0, L["stats not known yet"]
    else return 0, string.format(vs, P(pct)) end
    if where then return credit, where .. ": " .. why end
    if pct and credit < 1 then return credit, string.format(vs, P(pct)) .. ": " .. why end
    return credit, why
end
-- every row: { kind = "gear"/"ench", slot, id, credit, how, points (= credit) }, plus the totals (weight = slots in all)
function F.GearPoints(who)
    local p = D.players[who] or {}
    local share, _, _, det = F.Geared(who, true)
    if not share or not det then return nil end
    -- (Update 21) no points any more: each slot and enchant counts 1 when it's at BiS level (the gear view's meter)
    local lists = F.GearLists(p.slug) or {}
    local n = 0
    for _ in pairs(lists) do n = n + 1 end
    n = n + (det.enchOf or 0)
    local w = n
    local per = 1
    local rows, picks = {}, F.PicksOf(who)
    local g = Advisor.Gear(who) or {}
    local ORDER = { "head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet", "finger 1", "finger 2", "trinket 1", "trinket 2", "weapon", "off hand", "ranged" }
    for _, sl in ipairs(ORDER) do
        if lists[sl] then
            local id = det.items[sl]
            local credit = det.slots[sl] or 0
            local how
            if id then
                local pk = picks[sl]
                if pk and pk.id == id and pk.ok and F.SlotWhy(p.slug, sl, id) < 1 then how = L["your pick, OK'd"]
                else _, how = F.SlotWhy(p.slug, sl, id) end
            else
                id = g.slots and g.slots[(F.GEAR_SLOTS[sl] or {})[1]]
                local _, h = F.SlotWhy(p.slug, sl, id)
                how = id and h or L["nothing worn"]
            end
            -- (Update 11) a piece you carry rather than wear
            if id and g.bag then for _, b in ipairs(g.bag) do if b == id then how = how .. "  ·  " .. L["in your bags"]; break end end end
            rows[#rows + 1] = { kind = "gear", slot = sl, id = id, credit = credit, how = how, points = credit * per }
        end
    end
    local rec = F.Enchants(p.slug) or {}
    for _, sl in ipairs(ORDER) do
        local r = rec[sl]
        if r then
            local have = F.EnchantIn(who, F.GEAR_SLOTS[sl], g)
            rows[#rows + 1] = { kind = "ench", slot = sl, name = r[2], credit = g.ench and have or 0, known = g.ench ~= nil,
                how = not g.ench and L["not seen yet"] or have >= 1 and L["enchanted"] or have > 0 and L["leveling enchant: half"] or L["missing"], points = have * per }
        end
    end
    local total = 0
    for _, r in ipairs(rows) do total = total + r.points end
    return { rows = rows, per = per, weight = w, share = share, total = total,
        sentAt = g.sentAt, ts = g.ts }
end
