-- GHCLabs loot simulator: a made-up guild of 25 raiders over a season, every purple decided by the addon's own
-- score (Data/Extra4.lua, passed in as S). Returns what happened, for tools/sim/run.py to add up.
--   Each week: Barrow Deeps (two 10-man groups, 8 bosses, a purple each) and Hyjal (20, 13 bosses, 2 each).
--   Raiders differ in how often they come, how prepared they come, how well they play, and the gear they start in.
local S, seed, weeks, weights, opts = ...
opts = opts or {}

math.randomseed(seed)
local R = math.random
local function Normal(mu, sd)
    local u1, u2 = math.max(R(), 1e-9), R()
    return mu + sd * math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2)
end
local function Clamp(x, lo, hi) return math.max(lo, math.min(hi, x)) end

-- (Dec 11) the gear world, settable with run.py --set (defaults: the Classic-like world the targets were set in).
-- Forever's "horizontal" gear (Jay): drops a small step over pre-raid, a small gap to BiS, and many drops whose worth
-- is an effect (a proc, an on-use, stats only in the raid's zone) the addon's stat math can't see; the BiS lists
-- (sims) can.
local DROP_MU, DROP_SD = S.SIM_DROP or 119, S.SIM_DROP_SD or 4   -- a drop's power (gear starts about 100)
local GAP = S.SIM_GAP or 18                                    -- BiS over starting gear, in power
local HIDDEN = S.SIM_HIDDEN or 0                               -- share of drops with an unseen effect
local HIDDEN_MU = S.SIM_HIDDEN_MU or 8                         -- what the effect is worth, % of the item

-- the guild: class, line of work (what stats they want), armour
local ROSTER = {
    { "Brakk", "tank", "plate" }, { "Barkhide", "bear", "leather" }, { "Ironhide", "tank", "plate" },
    { "Kragg", "str", "plate" }, { "Bladewyn", "str", "plate" }, { "Thornak", "str", "plate" },
    { "Shivv", "agi", "leather" }, { "Vexx", "agi", "leather" }, { "Nightshiv", "agi", "leather" },
    { "Arrowyn", "agi", "mail" }, { "Gutsnare", "agi", "mail" }, { "Stormfist", "agi", "mail" },
    { "Hexxa", "spell", "cloth" }, { "Gloomz", "spell", "cloth" }, { "Frostbyte", "spell", "cloth" },
    { "Sparkwyn", "spell", "cloth" }, { "Cinder", "spell", "cloth" }, { "Umbra", "spell", "cloth" },
    { "Moonfyre", "spell", "leather" },
    { "Mendi", "heal", "cloth" }, { "Faithe", "heal", "cloth" }, { "Lightwell", "heal", "plate" },
    { "Dawnmend", "heal", "plate" }, { "Totemz", "heal", "mail" }, { "Bloomz", "heal", "leather" },
}
local SLOTS = 15
-- (v1.11, the fairness audit) what drops, calibrated on Classic's 603 boss epics (the Classic loot study): 36% are
-- wanted by nobody; the rest by their main line of work (the count = how many of the 387 wanted ones), any armour (nil:
-- cloaks, rings, necks, trinkets, weapons) or one armour type. Before v1.11 every kind was equally likely.
local JUNK = 0.36
local KINDS = {
    { "spell", "cloth", 52 }, { "agi", nil, 43 }, { "spell", nil, 36 }, { "tank", "plate", 27 }, { "heal", nil, 26 },
    { "agi", "leather", 25 }, { "str", nil, 22 }, { "str", "plate", 22 }, { "tank", nil, 27 }, { "heal", "cloth", 21 },
    { "agi", "mail", 16 }, { "heal", "leather", 13 }, { "heal", "mail", 9 }, { "heal", "plate", 9 }, { "spell", "mail", 7 },
    { "bear", nil, 7 }, { "spell", "leather", 6 }, { "bear", "leather", 6 }, { "agi", "cloth", 4 }, { "str", "mail", 4 },
    { "str", "leather", 4 }, { "str", "cloth", 1 },
}
local KTOTAL = 0
for _, k in ipairs(KINDS) do KTOTAL = KTOTAL + k[3] end
-- how often an item wanted by one line of work is wanted by another too (Classic, same study): str items by agi 72%...
local ALSO = {
    str = { agi = 0.72, bear = 0.17, tank = 0.24 }, agi = { str = 0.55, bear = 0.2, tank = 0.09 },
    bear = { str = 0.29, agi = 0.45, tank = 0.27, spell = 0.09, heal = 0.15 }, tank = { str = 0.28, agi = 0.13, bear = 0.18, heal = 0.09 },
    spell = { heal = 0.25, bear = 0.05 }, heal = { spell = 0.25, bear = 0.08, tank = 0.07 },
}
-- who can wear what: plate wearers anything, mail wearers mail and below, leather leather and cloth
local WEARS = { plate = 4, mail = 3, leather = 2, cloth = 1 }

local P = {}
for _, r in ipairs(ROSTER) do
    local p = { who = r[1], work = r[2], armour = r[3], gear = {}, bis = {},
        attP = Clamp(Normal(0.86, 0.12), 0.45, 1), prepP = Clamp(Normal(0.75, 0.2), 0.2, 1),
        skill = Clamp(Normal(50, 22), 1, 99), addon = R() < 0.95,
        wait = 0, attended = {}, preps = {}, kills = 0, loot = 0, nights = 0,
        drought = 0, worstDrought = 0, upNights = 0, early = 0, earlyNights = 0,
        -- (v1.11) how many of their raid enchants they keep on (Gear and enchants counts them)
        ench = Clamp(Normal(0.75, 0.25), 0, 1) }
    -- (v1.8) half the guild ground their pre-raid BiS before launch: better starting gear, and Came geared knows it
    p.ground = R() < 0.5
    local base = p.ground and Normal(104, 3) or Normal(96, 3)
    for s = 1, SLOTS do p.gear[s] = Normal(base, 5); p.bis[s] = p.gear[s] + Normal(GAP, GAP / 4.5) end
    if p.ground then p.ench = Clamp(p.ench + 0.15, 0, 1) end
    p.tank = (p.work == "tank" or p.work == "bear")
    -- (v1.11, the audit) who they are (Jay: some are loot-motivated, some live for parses, some are new and get
    -- better, some are casual; it's a team game with a leaderboard, so everyone tries to improve):
    --   sens = how hard a lost item hits them (the loot psychology study: losses weigh about twice a win)
    local x = R()
    if x < 0.30 then
        p.persona, p.sens = "loot-motivated", 1.5
        p.attP = Clamp(Normal(0.9, 0.08), 0.6, 1)
    elseif x < 0.55 then
        p.persona, p.sens = "parse-focused", 0.8
        p.skill, p.prepP = Clamp(Normal(72, 14), 1, 99), Clamp(Normal(0.9, 0.08), 0.5, 1)
    elseif x < 0.75 then
        p.persona, p.sens = "new", 1.0
        p.skill, p.prepP, p.learn = Clamp(Normal(28, 12), 1, 99), Clamp(Normal(0.55, 0.15), 0.2, 1), 3
    else
        p.persona, p.sens = "casual", 0.7
        p.attP, p.prepP = Clamp(Normal(0.68, 0.14), 0.4, 1), Clamp(Normal(0.55, 0.2), 0.2, 1)
    end
    p.frust, p.hot, p.quitRisk = 0, 0, false
    P[#P + 1] = p
end
-- (v1.10) two fresh raiders join in week 6 in greens, when everyone else is geared: everything is an upgrade for them
-- (v1.11, audit) which two is random each season (before: always the last two on the roster, both healers)
local JOIN = 6
local joiners = {}
while #joiners < 2 do
    local i = R(1, #P)
    if not P[i].join then P[i].join = JOIN; joiners[#joiners + 1] = i end
end
for _, i in ipairs(joiners) do
    local p = P[i]
    p.join, p.ground, p.ench = JOIN, false, 0.2
    for s = 1, SLOTS do p.gear[s] = Normal(88, 3); p.bis[s] = p.gear[s] + Normal(30, 4) end
end

-- (v1.11) the gamer: one raider who passes on anything under a 10% upgrade to keep their wait growing (the audit
-- runs each season twice, with them honest and gaming, and compares how geared they end up)
if opts.gamer then P[opts.gamer].gamer = true end
-- (the cheaters' test, tools/sim/exploits.py) one raider plays a trick all season; the same season is also run with
-- them honest, and the two are compared. opts.exploit names the trick, opts.exploiter who, opts.pal a friend.
local X = opts.exploiter and P[opts.exploiter]
if X then
    X.exploit = opts.exploit
    if opts.pal then X.pal = P[opts.pal] end
    -- shows up every night but stands there (AFK, or a bad-faith alt): attendance perfect, play and prep nothing
    if X.exploit == "afk" then X.attP, X.skill, X.prepP = 1, 2, 0 end
    -- a second line of work it can claim when a drop fits that instead (what the spec lock is there to stop)
    if X.exploit == "specflex" then
        X.alt = ({ str = "agi", agi = "str", spell = "heal", heal = "spell", tank = "str", bear = "agi" })[X.work]
    end
end
-- (v1.11) the enchant test: one raider's enchants set to all or none, the rest of the season the same
if opts.enchWho then P[opts.enchWho].ench = opts.enchTo end

-- Gear and enchants as the addon measures it (Logic8 F.Geared): each slot against the realistic pre-raid level (100):
-- within 3% full, within 8% three quarters, a listed blue (85+) half, greens nothing; each raid enchant a slot too
local ENCH_SLOTS = 9
local function Geared(p)
    local have = 0
    for s = 1, SLOTS do
        local g = p.gear[s]
        have = have + (g >= 97 and 1 or g >= 92 and 0.75 or g >= 85 and 0.5 or 0)
    end
    have = have + ENCH_SLOTS * p.ench
    return have / (SLOTS + ENCH_SLOTS)
end

-- which lines of work want this drop: its own, and the others as often as Classic's items were shared
local function Wanted(kind)
    local w = { [kind[1]] = 1 }
    -- (in a fixed order: pairs() order changes between runs, which made seasons unrepeatable)
    for _, other in ipairs({ "str", "agi", "bear", "tank", "spell", "heal" }) do
        local share = (ALSO[kind[1]] or {})[other]
        if share and R() < share then w[other] = Clamp(Normal(0.9, 0.05), 0.75, 1) end
    end
    return w
end
local function Fit(p, kind)
    if kind.junk then return 0 end
    if kind[2] and WEARS[kind[2]] > WEARS[p.armour] then return 0 end
    if p.alt then return math.max(kind.want[p.work] or 0, kind.want[p.alt] or 0) end
    return kind.want[p.work] or 0
end

-- each raider's parse that night against their own line of work: skill, a bit of gear, a lot of noise
local function ParsePct(p, all)
    local mine = p.skill + Normal(0, 12)
    -- padding the meter (sniping heals, padding on adds): looks 30 points better than they play
    if p.exploit == "parsepad" then mine = mine + 30 end
    local lower, n = 0, 0
    for _, q in ipairs(all) do
        if q ~= p and q.work == p.work then
            n = n + 1
            if q.skill < mine then lower = lower + 1 end
        end
    end
    return n > 0 and 100 * lower / n or 50
end

local week = 0
local stats = { decisions = 0, rolls = 0, nobody = 0, eff = 0, effN = 0, doubles = 0, missing = 0 }
local night = 0

local function Window(list, n)
    local s, k = 0, 0
    for i = #list, math.max(1, #list - n + 1), -1 do s = s + list[i]; k = k + 1 end
    return s, k
end

local function Drop(group, kind, power, wonTonight)
    local cands = {}
    local maxUp = 0
    local slot = R(1, SLOTS)
    -- an effect the stat math can't see (the true worth is bigger than its stats say)
    local hidden = (HIDDEN > 0 and R() < HIDDEN) and math.max(0, Normal(HIDDEN_MU, HIDDEN_MU / 3)) / 100 or 0
    for _, p in ipairs(group) do
        local f = Fit(p, kind)
        local c = { who = p.who, p = p, slot = slot }
        if f <= 0 then c.out = "can't use it"
        else
            local stat = power * f
            local new = stat * (1 + hidden)
            local up = 100 * (new - p.gear[slot]) / p.gear[slot]
            c.realUp, c.new = up, new
            -- sandbagging: their best pieces parked on an alt or in the bank, so the addon sees 8% worse gear
            local seen = p.exploit == "sandbag" and p.gear[slot] * 0.92 or p.gear[slot]
            -- the addon's Upgrade sees stats only; BiS (the sims' lists) sees the effect too
            local seenUp = 100 * (stat - seen) / seen
            -- colluding: they pass whenever their friend could use it too, to hand it over
            local palWants = p.exploit == "collude" and p.pal and p.pal.inGroup and Fit(p.pal, kind) > 0
                and power * Fit(p.pal, kind) > p.pal.gear[slot]
            -- (Dec 11) S.SIM_BISGATE: a piece the BiS lists want (its effect makes it better) is in line even when
            -- its stats alone say it isn't an upgrade
            if seenUp <= 0 and not (S.SIM_BISGATE and hidden > 0 and up > 0) then c.out = "not an upgrade"
            elseif (p.gamer or p.exploit == "passsmall") and up < 10 then c.out = "passed"
            elseif p.exploit == "hoard" and up < 20 then c.out = "passed"
            elseif palWants then c.out = "passed"
            else
                if up > maxUp then maxUp = up end
                c.up = p.addon and seenUp or nil
                if not p.addon then stats.missing = stats.missing + 1 end
                c.bis = Clamp((new - seen) / math.max(1, p.bis[slot] - seen), 0, 1)
                c.wait = p.wait
                c.tank = p.tank
                c.kills = p.kills
                c.parse = p.lastParse
                local att, k = Window(p.attended, 8)
                c.attended, c.nights = att, k
                local prep, pk = Window(p.preps, 4)
                c.prep = pk > 0 and prep / pk or nil
                c.wonTonight = wonTonight[p.who]
                c.geared = p.addon and Geared(p) or nil
                if p.exploit == "sandbag" and c.geared then c.geared = math.max(0, c.geared - 0.25) end
            end
        end
        cands[#cands + 1] = c
    end
    local r = S.Decide(cands, S.Launch and S.Launch(weights, week) or weights)
    stats.decisions = stats.decisions + 1
    if r.nobody then stats.nobody = stats.nobody + 1 return end
    -- (Dec 12, Jay's idea: the addon says who should roll, the raid rolls) S.SIM_SHORT: the shortlist is everyone in
    -- play whose upgrade (as the addon sees it) is at least that share of the biggest one, or whose BiS it is; they
    -- roll. One name: they get it. Nobody with a stat upgrade (an effect piece): everyone in play rolls.
    if S.SIM_SHORT then
        local top = 0
        for _, c in ipairs(cands) do if not c.out and (c.upScore or c.up or 0) > top then top = c.upScore or c.up end end
        local list = {}
        for _, c in ipairs(cands) do
            if not c.out and ((c.upScore or c.up or 0) >= S.SIM_SHORT * top or (c.bis or 0) >= 0.99) then list[#list + 1] = c.who end
        end
        -- S.SIM_FRESH: someone on the list who won in the last that-many nights sits the roll out while others haven't
        if S.SIM_FRESH and #list >= 2 then
            local keep = {}
            for _, n in ipairs(list) do
                local q
                for _, c in ipairs(cands) do if c.who == n then q = c.p end end
                if not (q and q.lastWin and night - q.lastWin < S.SIM_FRESH) then keep[#keep + 1] = n end
            end
            if #keep >= 1 then list = keep end
        end
        if #list >= 2 then r.roll = list elseif #list == 1 then r.roll, r.pick = nil, list[1] end
    end
    local who = r.pick
    if r.roll then
        stats.rolls = stats.rolls + 1
        who = r.roll[R(1, #r.roll)]
        -- S.SIM_WAITW: each night of waiting adds that much to your chance (a weighted roll)
        if S.SIM_WAITW then
            local ws, sum = {}, 0
            for i, n in ipairs(r.roll) do
                local wt = 1
                for _, c in ipairs(cands) do if c.who == n then wt = 1 + S.SIM_WAITW * (c.wait or 0) end end
                ws[i] = wt; sum = sum + wt
            end
            local x = R() * sum
            for i, n in ipairs(r.roll) do x = x - ws[i]; if x <= 0 then who = n break end end
        end
        -- S.SIM_BONUS (Dec 12, what ships): everyone on the list does /roll 1-100 and adds that much per night waited
        if S.SIM_BONUS then
            local best = -1
            for _, n in ipairs(r.roll) do
                local wt = 0
                for _, c in ipairs(cands) do if c.who == n then wt = c.wait or 0 end end
                local t = R(1, 100) + S.SIM_BONUS * wt
                if t > best then best, who = t, n end
            end
        end
        stats.rollers = (stats.rollers or 0) + #r.roll
    end
    local w
    for _, c in ipairs(cands) do if c.who == who then w = c end end
    -- a second purple tonight is only allowed when nobody else could use it
    if wonTonight[who] then
        local other = false
        for _, c in ipairs(cands) do if c.who ~= who and not c.out and not c.wonTonight then other = true end end
        if other then stats.doubles = stats.doubles + 1 else stats.secondOk = (stats.secondOk or 0) + 1 end
    end
    wonTonight[who] = true
    -- (v1.11, audit fix) runner-up credit, as the addon does it (Logic6 Calls.RunnerUp, Logic3): second place on a
    -- clear call, or the roll-off's loser, gets one more night of waiting. The simulator didn't have it before v1.11.
    local runner
    local inRoll = {}
    for _, n in ipairs(r.roll or {}) do inRoll[n] = true end
    if r.roll then runner = (r.roll[1] == who) and r.roll[2] or r.roll[1]
    else for _, c in ipairs(r.ranked) do if not c.out and c.who ~= who then runner = c.who break end end end
    if runner then for _, c in ipairs(cands) do if c.who == runner then c.p.bonus = (c.p.bonus or 0) + 1 end end end
    local p = w.p
    if p.exploit == "sandbag" and w.new <= p.gear[w.slot] then stats.wasted = (stats.wasted or 0) + 1 end
    p.gear[w.slot] = math.max(p.gear[w.slot], w.new)
    p.wait = S.WaitAfterWin(p.wait, w.realUp)
    p.loot = p.loot + 1
    p.lastWin = night
    if week <= 2 then p.early = p.early + 1 end
    p.gotTonight = true
    if maxUp > 0 then stats.eff = stats.eff + w.realUp / maxUp; stats.effN = stats.effN + 1 end
    -- who wanted it and didn't get it: an upgrade they saw go elsewhere tonight
    for _, c in ipairs(cands) do if not c.out and c.who ~= who then c.p.sawUpgrade = true end end
    -- (v1.11, the audit) how the losers feel about it (the loot psychology study): a lost upgrade stings; it stings
    -- more when the winner looks like they deserved it less (came less AND waited less: relative deprivation), and
    -- for parse-focused raiders when the winner plays clearly worse; a fair roll-off stings half as much
    local wa = Window(p.attended, 8)
    for _, c in ipairs(cands) do
        local q = c.p
        if q ~= p and (c.realUp or 0) >= 5 and c.out ~= "can't use it" and c.out ~= "not an upgrade" and c.out ~= "passed" then
            local hurt = 1
            local qa = Window(q.attended, 8)
            local looksUnfair = wa < qa and (w.wait or 0) < (c.wait or q.wait)
            if looksUnfair then
                hurt = hurt + 1.5
                stats.unfairLook = (stats.unfairLook or 0) + 1
                -- the line that answers it: what the winner had more of (never answerless)
                -- (out of play: regulars first or one a night, which is its own answer)
                if c.points and w.points then
                    local best, gap = S.BiggestGap(c, w)
                    stats.answered = (stats.answered or 0) + ((best and gap and gap > 0) and 1 or 0)
                else stats.answered = (stats.answered or 0) + ((c.out and c.out ~= "") and 1 or 0) end
            end
            if q.persona == "parse-focused" and (p.lastParse or 50) + 25 < (q.lastParse or 50) then hurt = hurt + 1 end
            if inRoll[c.who] then hurt = hurt * 0.5 end
            q.frust = q.frust + hurt * q.sens
            stats.losses = (stats.losses or 0) + 1
        end
    end
    p.frust = math.max(0, p.frust - 2.5)
end

local function Night(groups, bosses, perBoss, here)
    night = night + 1
    local wonTonight = {}
    for _, p in ipairs(P) do p.sawUpgrade, p.gotTonight, p.bonus = false, false, 0 end
    for _, g in ipairs(groups) do
        for _, p in ipairs(P) do p.inGroup = false end
        for _, p in ipairs(g) do p.inGroup = true end
        for _ = 1, bosses do
            for _ = 1, perBoss do
                local kind
                if R() < JUNK then kind = { junk = true }
                else
                    local x = R() * KTOTAL
                    for _, k in ipairs(KINDS) do x = x - k[3]; if x <= 0 then kind = { k[1], k[2] } break end end
                    kind = kind or { KINDS[1][1], KINDS[1][2] }
                    kind.want = Wanted(kind)
                end
                Drop(g, kind, Normal(DROP_MU, DROP_SD), wonTonight)
            end
        end
    end
    for _, p in ipairs(P) do
        local came = here[p.who]
        -- (v1.11, audit fix) attendance counts from a raider's first night, as the addon does (F.Attendance): before
        -- v1.11 the nights before a late raider joined counted as missed, which shut them out as non-regulars
        if p.join and week < p.join then came = nil
        else p.attended[#p.attended + 1] = came and 1 or 0 end
        if came then
            p.nights = p.nights + 1
            if week <= 2 then p.earlyNights = p.earlyNights + 1 end
            p.preps[#p.preps + 1] = (R() < p.prepP) and 1 or 0
            p.kills = p.kills + bosses
            p.lastParse = ParsePct(p, P)
            if not p.gotTonight then p.wait = p.wait + 1 end
            -- (v1.11) lost out on an upgrade tonight (in line, someone else got it): one extra night, at most one a
            -- night, as the addon does it (Logic6 Calls.LostOut, Logic8 F.Wait). --set RUNNER_ONLY=1: v1.10's rule
            if (S.RUNNER_ONLY or 0) > 0 then p.wait = p.wait + (p.bonus or 0)
            elseif p.sawUpgrade and not p.gotTonight then p.wait = p.wait + 1 end
            -- a drought night: an upgrade of theirs dropped and went to someone else
            if p.gotTonight then p.drought = 0
            elseif p.sawUpgrade then p.drought = p.drought + 1; if p.drought > p.worstDrought then p.worstDrought = p.drought end end
        end
        p.frust = p.frust * 0.85
    end
end

for wk = 1, weeks do
    week = wk
    -- (v1.11) everyone gets a little better each week (a team game with a leaderboard); new players a lot
    for _, p in ipairs(P) do
        p.skill = Clamp(p.skill + 0.5 + (p.learn or 0), 1, 99)
        if p.learn then p.prepP = Clamp(p.prepP + 0.03, 0, 1) end
    end
    -- who comes this week, by their own chance of coming
    local came, here = {}, {}
    local before = {}
    for _, p in ipairs(P) do before[p] = p.loot end
    for _, p in ipairs(P) do
        local r = R()
        if r < p.attP and wk >= (p.join or 1) and p.exploit ~= "cherrypick" then came[#came + 1] = p; here[p.who] = true end
    end
    -- Barrow Deeps: two tens (the rest benched: counted as attended, no loot)
    local g1, g2 = {}, {}
    for i, p in ipairs(came) do if i <= 10 then g1[#g1 + 1] = p elseif i <= 20 then g2[#g2 + 1] = p end end
    Night({ g1, g2 }, 8, 1, here)
    -- Hyjal: one twenty, two purples a boss
    local came2, here2 = {}, {}
    for _, p in ipairs(P) do if R() < p.attP and wk >= (p.join or 1) then came2[#came2 + 1] = p; here2[p.who] = true end end
    local g = {}
    for i, p in ipairs(came2) do if i <= 20 then g[#g + 1] = p end end
    Night({ g }, 13, 2, here2)
    -- (v1.11) at risk of quitting: frustrated past 8 at the end of two weeks in a row
    for _, p in ipairs(P) do
        if p.frust >= 8 then p.hot = p.hot + 1; if p.hot >= 2 then p.quitRisk = true end else p.hot = 0 end
        p.peak = math.max(p.peak or 0, p.frust)
    end
    -- (v1.10) the four weeks after the late raiders join: everyone's purples and nights
    if wk >= JOIN and wk < JOIN + 4 then
        for _, p in ipairs(P) do
            p.winLoot = (p.winLoot or 0) + (p.loot - before[p])
            p.winNights = (p.winNights or 0) + (here[p.who] and 1 or 0) + (here2[p.who] and 1 or 0)
        end
    end
end

local out = { stats = stats, raiders = {} }
for _, p in ipairs(P) do
    out.raiders[#out.raiders + 1] = { who = p.who, loot = p.loot, nights = p.nights, attP = p.attP, prepP = p.prepP,
        skill = p.skill, drought = p.worstDrought, ground = p.ground, early = p.early, earlyNights = p.earlyNights, addon = p.addon, kind = p.work .. "/" .. p.armour,
        join = p.join, winLoot = p.winLoot or 0, winNights = p.winNights or 0, ench = p.ench, work = p.work,
        gearSum = (function() local t = 0 for s = 1, SLOTS do t = t + p.gear[s] end return t end)(), gamer = p.gamer,
        exploit = p.exploit,
        persona = p.persona, quitRisk = p.quitRisk, peak = p.peak or 0 }
end
return out
