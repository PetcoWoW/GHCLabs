-- GHCLabs (v1.11): the clarity batch.
--   Leveling enchants count half in Gear and enchants (everything else in full).
--   My picks: a raider marks the piece they really use in a slot; it counts as their best once an officer OKs it, or
--   by itself when its stats are within 8% of the #1.
--   Tier: a set piece that gives you your 2-piece bonus counts as at least a 2.5% upgrade.
--   The full breakdown for everyone: the officer who hands an epic out from the roll card sends every candidate's
--   points (Update 20: it was the raid lead's copy after each call), so anyone can press Why and see what officers
--   see; everyone in line who missed it gets the runner-up night. Plain words for it, and a copy for Discord.
--   The rules for Discord, with this week's exact numbers.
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
-- The full breakdown for everyone. After each call the raid lead's copy sends every candidate it scored:
--   "XR" id, winner, the weights (7, comma), rows: who,total,7 points (comma),out ; joined with "|"
-- Every copy keeps it on the call, so Why shows the same thing officers see.
---------------------------------------------------------------------------
local Why = {}
FT.Why = Why
local SKIP_OUT = { [L["not in this raid"]] = true, [L["can't use it"]] = true, [L["not for their spec"]] = true }

local function Num(x) x = tonumber(x) or 0; return (x == math.floor(x)) and tostring(math.floor(x)) or string.format("%.1f", x) end

function Why.Pack(e)
    local rank, w = e.rank, Advisor.ScoreWeights()
    if e.rank and e.rank.chase then w = Advisor.ChaseWeights() end
    local wt, rows = {}, {}
    for i, k in ipairs(Score.FACTORS) do wt[i] = Num(w[k] or 0) end
    for _, r in ipairs(rank or {}) do
        if not (r.excluded and SKIP_OUT[r.excluded]) and #rows < 20 then
            local p = {}
            for i, k in ipairs(Score.FACTORS) do p[i] = r.points and Num(r.points[k] or 0) or "" end
            rows[#rows + 1] = table.concat({ r.who, r.total and Num(r.total) or "", table.concat(p, ","), ((r.excluded or ""):gsub("[|,\t]", " ")),
                tostring(r.wait or "") }, ",")
        end
    end
    return table.concat({ "XR", tostring(e.id), e.who or "", table.concat(wt, ","), table.concat(rows, "|"), e.rank and e.rank.chase and "1" or "" }, "\t")
end
function Why.Unpack(f)
    local id = tonumber(f[2])
    if not id then return nil end
    local w, i = {}, 0
    for v in (f[4] or ""):gmatch("[^,]+") do i = i + 1; if Score.FACTORS[i] then w[Score.FACTORS[i]] = tonumber(v) end end
    local rank = {}
    for row in (f[5] or ""):gmatch("[^|]+") do
        local parts = {}
        for v in (row .. ","):gmatch("([^,]*),") do parts[#parts + 1] = v end
        local nf = #Score.FACTORS
        local r = { who = parts[1], total = tonumber(parts[2]) }
        if parts[3] ~= "" then
            r.points, r.grades = {}, {}
            for j, k in ipairs(Score.FACTORS) do
                r.points[k] = tonumber(parts[2 + j]) or 0
                r.grades[k] = (w[k] or 0) > 0 and math.floor(r.points[k] * 100 / w[k] + 0.5) / 10 or 0
            end
        end
        local out = parts[3 + nf]
        r.excluded = (out and out ~= "") and out or nil
        r.wait = tonumber(parts[4 + nf])
        -- the same fields Advisor.Rank's rows have (the officer pages and the loot log read them)
        r.score = r.total or -1
        r.reasons = r.excluded and { FT.C("down", r.excluded) } or { string.format(L["score %s"], tostring(r.total)) }
        rank[#rank + 1] = r
    end
    rank.weights = w
    rank.chase = f[6] == "1" or nil
    if rank[1] and rank[2] and not rank[2].excluded and rank[1].total and rank[2].total and rank[1].total - rank[2].total <= Score.CLOSE then
        rank.roll = { rank[1].who, rank[2].who }
    end
    return id, f[3], rank
end

-- (v1.7) the runner-up night: one more night of Waiting for everyone in line who missed an epic (once per item
-- and person; Waiting reads db.bonus, Extra/Logic8.lua)
function Why.Bonus(who, id)
    if not (who and id and FT.db) then return end
    FT.db.bonus = FT.db.bonus or {}
    local list = FT.db.bonus[who] or {}
    FT.db.bonus[who] = list
    for _, b in ipairs(list) do if b.id == id and FT.Time() - (b.t or 0) < 3 * 3600 then return end end
    list[#list + 1] = { t = FT.Time(), id = id }
    while #list > 40 do table.remove(list, 1) end
end
function Why.LostOut(rank, who, id)
    for _, r in ipairs(rank or {}) do
        if not r.excluded and r.total and r.who ~= who then Why.Bonus(r.who, id) end
    end
end

-- the handed-out epics' rankings this session: got[id] = { rank, who, t }
Why.got = {}
-- the top three in play, for the log's second line: "Kragg 84, Shivv 71, Bladewyn 66"
local function Next(rank)
    local t = {}
    for _, r in ipairs(rank or {}) do
        if #t >= 3 then break end
        if not r.excluded and r.total then t[#t + 1] = r.who .. " " .. tostring(math.floor(r.total + 0.5)) end
    end
    return table.concat(t, ", ")
end
-- once per item and winner (the giving officer's own copy and the raid's message are the same event)
local function Got(id, who, rank, by, roll, pack)
    local had = Why.got[id]
    if had and had.who == who and FT.Time() - had.t < 600 then return end
    Why.got[id] = { rank = rank, who = who, t = FT.Time() }
    Why.LostOut(rank, who, id)
    if FT.LootLog then FT.LootLog.Add({ kind = "give", id = id, who = who, by = by, roll = roll, next = Next(rank), pack = pack }) end
    FT.Fire("FT_WHY_CHANGED")
end
-- (Update 20) an officer hands an epic out from the roll card: the ranking it was picked from goes to everyone,
-- with the winning roll ("88 + 10")
FT.On("FT_ML_GIVEN", function(id, who, roll)
    if not id or (FT.Practice and FT.Practice.on) or (FT.Test and FT.Test.on) then return end
    local ok, rank = pcall(Advisor.Rank, id)
    if not (ok and type(rank) == "table") then return end
    local pack = Why.Pack({ id = id, who = who, rank = rank })
    Got(id, who, rank, FT.Me(), roll, pack)
    if IsInRaid and IsInRaid() then Comm.Send(pack .. "\t" .. (roll or ""), "RAID") end
end)
Comm.On("XR", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local id, who, rank = Why.Unpack(f)
    if not id then return end
    -- Why.Pack's six fields, then the winning roll
    local packed = {}
    for i = 1, 6 do packed[i] = f[i] or "" end
    Got(id, who ~= "" and who or nil, rank, FT.Roster.Short(sender), (f[7] or "") ~= "" and f[7] or nil, table.concat(packed, "\t"))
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

-- the deciding factor between the winner and the next one, in plain words: { text, key, gap }
local PLAIN = {
    upgrade = L["a bigger upgrade"], bis = L["it's closer to their BiS"], wait = L["waited longer"], parse = L["better parses"],
    att = L["came to more raids"], prep = L["came better prepared"], geared = L["more of their gear and enchants"],
}
function Why.Decider(a, b)
    if not (a and b and a.points and b.points) then return nil end
    local key, gap = Score.BiggestGap(b, a)
    if not key or not gap or gap <= 0 then return nil end
    local what = PLAIN[key] or key
    if key == "wait" and a.wait and b.wait and a.wait > b.wait then
        what = string.format(a.wait - b.wait == 1 and L["waited 1 more night"] or L["waited %d more nights"], a.wait - b.wait)
    end
    return { text = what, key = key, gap = gap }
end
-- the one line on top: who got it and the reason, against the next one
function Why.Headline(rank, winner)
    if not rank then return nil end
    local inPlay = {}
    for _, r in ipairs(rank) do if not r.excluded and r.total then inPlay[#inPlay + 1] = r end end
    local a, b = inPlay[1], inPlay[2]
    if not a then return rank.fit and Advisor.DisenchantLine(rank) or L["Nobody could use it: main spec roll."] end
    if not b then return string.format(L["%s %s: the only one who could use it."], a.who, Num(a.total)) end
    local d = Why.Decider(a, b)
    local t = string.format(L["%s %s led %s %s by %s points."], a.who, Num(a.total), b.who, Num(b.total), Num(a.total - b.total))
    if d then t = t .. " " .. string.format(L["Biggest difference: %s (%s more points)."], d.text, Num(d.gap)) end
    if winner and winner ~= a.who then t = t .. " " .. string.format(L["It went to %s on the roll."], winner) end
    return t
end

-- the breakdown as Discord text, for answering "why didn't I get it": every candidate, every part, the numbers that add up
function Why.Discord(e, rank)
    rank = rank or Why.RankOf(e)
    if not rank then return "" end
    local w = rank.weights or (rank.chase and Advisor.ChaseWeights()) or Advisor.ScoreWeights()
    local name = e.link and FT.LinkText and FT.LinkText(e.link):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or FT.ItemText(e.id)
    local out = { "**" .. tostring(name):gsub("[%[%]]", "") .. "**  " .. (Why.Headline(rank, e.who) or "") }
    local head = {}
    for _, k in ipairs(Score.FACTORS) do if (w[k] or 0) > 0 then head[#head + 1] = string.format("%s /%s", L[Score.NAMES[k]], Num(w[k])) end end
    out[#out + 1] = "```"
    out[#out + 1] = L["Parts (points / most possible):"] .. " " .. table.concat(head, ", ")
    for i, r in ipairs(rank) do
        if i > 15 then break end
        if r.points then
            local bits = {}
            for _, k in ipairs(Score.FACTORS) do if (w[k] or 0) > 0 then bits[#bits + 1] = string.format("%s %s", L[Score.NAMES[k]], Num(r.points[k] or 0)) end end
            out[#out + 1] = string.format("%-12s %5s = %s", r.who, Num(r.total), table.concat(bits, " + "))
        elseif r.excluded then
            out[#out + 1] = string.format("%-12s   out: %s", r.who, r.excluded)
        end
    end
    out[#out + 1] = "```"
    out[#out + 1] = L["Fixed math, not AI: the same numbers always give the same result. Every part is explained in GHCLabs, Loot, How it works."]
    return table.concat(out, "\n")
end

---------------------------------------------------------------------------
-- The rules for Discord: this week's exact numbers
---------------------------------------------------------------------------
local Rules = {}
FT.RulesText = Rules
function Rules.Discord()
    local w = Advisor.ScoreWeights()
    local function P(k) return Num(w[k] or 0) end
    local wk = F.LaunchWeek and F.LaunchWeek() or 99
    local launch = Score.LAUNCH[wk]
    local t = {
        "**" .. L["How GHCLabs hands out epics"] .. "**",
        L["Fixed math, not AI. Every epic, step 1: who it's for. Each spec's stats come from the gear its own BiS lists pick, and an item is for the specs that would use the most of it. Only they're scored. Nobody here it's for: disenchant (anyone can still roll)."],
        L["Step 2: everyone it's for gets a score out of 100 (below). On master loot, everyone it's a real upgrade for (half the biggest upgrade or more) or BiS makes the shortlist; they /roll, +5 per raid night waited (10 nights at most). On group loot the game rolls and GHCLabs only says who it's best for. Everything that isn't epic: main spec roll."],
        "",
        "**" .. L["The score"] .. "**" .. (launch and ("  (" .. string.format(L["raid week %d: Gear and enchants is bigger this week"], wk) .. ")") or ""),
        string.format(L["- **Upgrade, up to %s**: how much better it is than the best you've worn in that slot, by your spec's sim stat weights. 5%% better or more = full points, 2.5%% = half. Not an upgrade: you're not in line. Wearing worse than your spec's pre-raid BiS in that slot? Upgrade and BiS count from pre-raid BiS, so coming in bad gear doesn't win you more."], P("upgrade")),
        string.format(L["- **BiS, up to %s**: it's your spec's raid best-in-slot (WoWSims, else wowtbc.gg's raid list; MythicSim's pick counts too) = full points; otherwise the share of the gap to it that it closes (closes half = half)."], P("bis")),
        string.format(L["- **Waiting, up to %s**: raid nights you came since your last epic, 10 nights = full. A win resets it; a small win (under 10%%) halves it. In line on an epic and someone else got it: one extra night (at most one a night)."], P("wait")),
        string.format(L["- **Attendance, up to %s**: raid nights you came, of the last 8 (bench counts). 75%% or more makes you a regular: regulars come first."], P("att")),
        string.format(L["- **Prep, up to %s**: boss pulls you came with one of each: a flask, an elixir, food, a Blasted Lands buff and a stone or oil. More never adds points."], P("prep")),
        string.format(L["- **Gear and enchants, up to %s**: each gear slot and each raid enchant, measured against your spec's raid BiS. The raid list's #1, #2 or #3 = full slot, so is anything within 3%% of the #1; within 8%% = 3/4. Pre-raid BiS (or as good) = 1/2, further down a pre-raid list = 1/4. Listed pieces in your bags count too. Leveling enchants (Minor, Lesser) = 1/2. 20 points in raid weeks 1-2, 10 in week 3, 5 after."], P("geared")),
        "",
        "**" .. L["Around the score"] .. "**",
        L["- Won tonight or last raid night? You sit out the next roll while someone else on the shortlist hasn't won."],
        L["- Off spec: set a second spec on Me. Its epics come to you only when nobody's main spec gets a real upgrade (5%+); it counts 6 hours after you set it. Hybrids (Enhancement, Ret, Shockadin, Prot Paladin...) are in on their main spec as usual."],
        L["- Parses don't count: logs can't judge healers or see who was told to kick or CC."],
        L["- Pieces worth it for an effect (a proc, a bonus in the raid or against undead or demons) count even when the stats alone aren't an upgrade. Waiting decides who."],
        L["- My picks: use a piece that isn't on your BiS list? Mark it on the BiS tab. Within 8% of the #1 it counts by itself; otherwise an officer OKs it."],
        L["- Tier: a set piece that gives you your 2-piece bonus counts as at least a 2.5% upgrade."],
        L["- Nobody here it's for: disenchanted for the guild bank (tier-crafting essence). Anyone who wants it can still roll."],
        L["- Officers start every roll, and can give an item to someone else."],
        L["- After every roll, Past nights in GHCLabs has Why: every candidate's points, to copy for Discord."],
    }
    return table.concat(t, "\n")
end

---------------------------------------------------------------------------
-- Worked examples for How it works: real inputs through the real score, so the numbers always match the rules
---------------------------------------------------------------------------
Rules.EXAMPLES = {
    {
        title = L["A newcomer and a veteran"],
        item = L["A belt that's a big upgrade for both."],
        a = { who = "Kael", note = L["new: 3 nights, all of them"], up = 12, bis = 0.6, wait = 3, attended = 3, nights = 3, parse = 50, kills = 2, prep = 0.8, geared = 0.7 },
        b = { who = "Brakka", note = L["veteran: 8 of 8, 7 nights waiting"], up = 6, bis = 0.4, wait = 7, attended = 8, nights = 8, parse = 55, kills = 24, prep = 0.9, geared = 0.9 },
        foot = L["Kael's bigger upgrade closes most of the gap, but 7 nights of waiting carry Brakka. Kael's wait keeps growing: his turn comes."],
    },
    {
        title = L["2nd BiS vs 1st BiS"],
        item = L["Same upgrade, same nights. Sela brought 2nd-BiS pieces (2% behind), Rynn 1st BiS everywhere:"],
        a = { who = "Sela", note = L["2nd BiS in most slots"], up = 8, bis = 0.5, wait = 5, attended = 8, nights = 8, parse = 60, kills = 20, prep = 0.85, geared = 0.92 },
        b = { who = "Rynn", note = L["1st BiS everywhere"], up = 8, bis = 0.5, wait = 5, attended = 8, nights = 8, parse = 60, kills = 20, prep = 0.85, geared = 1.0 },
        foot = L["Within 3% of the #1 counts as a full slot, so Sela's cheaper 2nd BiS costs her under half a point. Rynn's full BiS still counts."],
    },
    {
        title = L["Their BiS vs a big upgrade"],
        item = L["Felstriker drops. Two rogues can use it:"],
        a = { who = "Vexx", note = L["big upgrade, 4 nights waiting"], up = 9, bis = 0.7, wait = 4, attended = 7, nights = 8, parse = 45, kills = 20, prep = 0.7, geared = 0.8 },
        b = { who = "Shivv", note = L["it's his BiS, came every raid"], up = 5, bis = 1, wait = 4, attended = 8, nights = 8, parse = 70, kills = 20, prep = 0.9, geared = 0.9 },
        foot = L["Any upgrade of 5% or more is the same 30 points, so finishing a BiS slot and showing up count for more. Vexx's wait keeps growing."],
    },
}
function Rules.Example(i)
    local ex = Rules.EXAMPLES[i]
    if not ex then return nil end
    local w = Score.WEIGHTS
    local out = { title = ex.title, item = ex.item, foot = ex.foot, rows = {} }
    for _, k in ipairs({ "a", "b" }) do
        local c = ex[k]
        local g = Score.Grades(c)
        local pts, total = Score.Points(g, w)
        out.rows[#out.rows + 1] = { who = c.who, note = c.note, total = total, points = pts, wait = c.wait }
    end
    table.sort(out.rows, function(x, y) return x.total > y.total end)
    out.close = out.rows[1].total - out.rows[2].total <= Score.CLOSE
    out.decider = Why.Decider(out.rows[1], out.rows[2])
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
-- every row: { kind = "gear"/"ench", slot, id, credit, how, points }, plus the totals
function F.GearPoints(who)
    local p = D.players[who] or {}
    local share, _, _, det = F.Geared(who, true)
    if not share or not det then return nil end
    local w = (Advisor.ScoreWeights().geared or 0)
    local lists = F.GearLists(p.slug) or {}
    local n = 0
    for _ in pairs(lists) do n = n + 1 end
    n = n + (det.enchOf or 0)
    local per = n > 0 and w / n or 0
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
