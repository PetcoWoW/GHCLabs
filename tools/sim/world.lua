-- GHCLabs loot simulator: a made-up guild of 25 raiders over a season, every purple decided by the addon's own
-- score (Data/Extra4.lua, passed in as S). Returns what happened, for tools/sim/run.py to add up.
--   Each week: Barrow Deeps (two 10-man groups, 8 bosses, a purple each) and Hyjal (20, 13 bosses, 2 each).
--   Raiders differ in how often they come, how prepared they come, how well they play, and the gear they start in.
local S, seed, weeks, weights = ...

math.randomseed(seed)
local R = math.random
local function Normal(mu, sd)
    local u1, u2 = math.max(R(), 1e-9), R()
    return mu + sd * math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2)
end
local function Clamp(x, lo, hi) return math.max(lo, math.min(hi, x)) end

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
-- how much an item's stats suit each line of work
local FIT = {
    str = { str = 1, tank = 0.8 }, agi = { agi = 1, bear = 0.95, str = 0.7 }, tank = { tank = 1, str = 0.75, bear = 0.9 },
    spell = { spell = 1, heal = 0.45 }, heal = { heal = 1, spell = 0.5 },
}
-- the kinds of purple that drop: stats + armour (nil = cloak, ring, neck, trinket: any armour)
local KINDS = {
    { "str", "plate" }, { "tank", "plate" }, { "heal", "plate" }, { "agi", "leather" }, { "spell", "leather" },
    { "heal", "leather" }, { "agi", "mail" }, { "heal", "mail" }, { "spell", "cloth" }, { "heal", "cloth" },
    { "spell", "cloth" }, { "str", nil }, { "agi", nil }, { "spell", nil }, { "heal", nil }, { "tank", nil },
}

local P = {}
for _, r in ipairs(ROSTER) do
    local p = { who = r[1], work = r[2], armour = r[3], gear = {}, bis = {},
        attP = Clamp(Normal(0.86, 0.12), 0.45, 1), prepP = Clamp(Normal(0.75, 0.2), 0.2, 1),
        skill = Clamp(Normal(50, 22), 1, 99), addon = R() < 0.95,
        wait = 0, attended = {}, preps = {}, kills = 0, loot = 0, nights = 0,
        drought = 0, worstDrought = 0, upNights = 0, early = 0, earlyNights = 0 }
    -- (v1.8) half the guild ground their pre-raid BiS before launch: better starting gear, and Came geared knows it
    p.ground = R() < 0.5
    local base = p.ground and Normal(104, 3) or Normal(96, 3)
    p.geared = Clamp(p.ground and Normal(0.8, 0.1) or Normal(0.3, 0.12), 0, 1)
    for s = 1, SLOTS do p.gear[s] = Normal(base, 5); p.bis[s] = p.gear[s] + Normal(18, 4) end
    p.tank = (p.work == "tank" or p.work == "bear")
    P[#P + 1] = p
end
-- (v1.10) two fresh raiders join in week 6 in greens, when everyone else is geared: everything is an upgrade for them
local JOIN = 6
for i = #P - 1, #P do
    local p = P[i]
    p.join, p.ground, p.geared = JOIN, false, 0.05
    for s = 1, SLOTS do p.gear[s] = Normal(88, 3); p.bis[s] = p.gear[s] + Normal(30, 4) end
end

local function Fit(p, kind)
    if kind[2] and kind[2] ~= p.armour then return 0 end
    local f = FIT[kind[1]] and FIT[kind[1]][p.work]
    if kind[1] == "tank" and p.work == "bear" then f = 0.9 end
    if kind[1] == "agi" and p.work == "bear" then f = 0.95 end
    return f or 0
end

-- each raider's parse that night against their own line of work: skill, a bit of gear, a lot of noise
local function ParsePct(p, all)
    local mine = p.skill + Normal(0, 12)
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
    for _, p in ipairs(group) do
        local f = Fit(p, kind)
        local c = { who = p.who, p = p, slot = slot }
        if f <= 0 then c.out = "can't use it"
        else
            local new = power * f
            local up = 100 * (new - p.gear[slot]) / p.gear[slot]
            c.realUp, c.new = up, new
            if up <= 0 then c.out = "not an upgrade"
            else
                if up > maxUp then maxUp = up end
                c.up = p.addon and up or nil
                if not p.addon then stats.missing = stats.missing + 1 end
                c.bis = Clamp((new - p.gear[slot]) / math.max(1, p.bis[slot] - p.gear[slot]), 0, 1)
                c.wait = p.wait
                c.tank = p.tank
                c.kills = p.kills
                c.parse = p.lastParse
                local att, k = Window(p.attended, 8)
                c.attended, c.nights = att, k
                local prep, pk = Window(p.preps, 4)
                c.prep = pk > 0 and prep / pk or nil
                c.wonTonight = wonTonight[p.who]
                c.geared = p.addon and p.geared or nil
            end
        end
        cands[#cands + 1] = c
    end
    local r = S.Decide(cands, S.Launch and S.Launch(weights, week) or weights)
    stats.decisions = stats.decisions + 1
    if r.nobody then stats.nobody = stats.nobody + 1 return end
    local who = r.pick
    if r.roll then
        stats.rolls = stats.rolls + 1
        who = r.roll[R(1, 2)]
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
    local p = w.p
    p.gear[w.slot] = math.max(p.gear[w.slot], w.new)
    p.wait = S.WaitAfterWin(p.wait, w.realUp)
    p.loot = p.loot + 1
    if week <= 2 then p.early = p.early + 1 end
    p.gotTonight = true
    if maxUp > 0 then stats.eff = stats.eff + w.realUp / maxUp; stats.effN = stats.effN + 1 end
    -- who wanted it and didn't get it: an upgrade they saw go elsewhere tonight
    for _, c in ipairs(cands) do if not c.out and c.who ~= who then c.p.sawUpgrade = true end end
end

local function Night(groups, bosses, perBoss, here)
    night = night + 1
    local wonTonight = {}
    for _, p in ipairs(P) do p.sawUpgrade, p.gotTonight = false, false end
    for _, g in ipairs(groups) do
        for _ = 1, bosses do
            for _ = 1, perBoss do
                local kind = KINDS[R(1, #KINDS)]
                Drop(g, kind, Normal(119, 4), wonTonight)
            end
        end
    end
    for _, p in ipairs(P) do
        local came = here[p.who]
        p.attended[#p.attended + 1] = came and 1 or 0
        if came then
            p.nights = p.nights + 1
            if week <= 2 then p.earlyNights = p.earlyNights + 1 end
            p.preps[#p.preps + 1] = (R() < p.prepP) and 1 or 0
            p.kills = p.kills + bosses
            p.lastParse = ParsePct(p, P)
            if not p.gotTonight then p.wait = p.wait + 1 end
            -- a drought night: an upgrade of theirs dropped and went to someone else
            if p.gotTonight then p.drought = 0
            elseif p.sawUpgrade then p.drought = p.drought + 1; if p.drought > p.worstDrought then p.worstDrought = p.drought end end
        end
    end
end

for wk = 1, weeks do
    week = wk
    -- who comes this week, by their own chance of coming
    local came, here = {}, {}
    local before = {}
    for _, p in ipairs(P) do before[p] = p.loot end
    for _, p in ipairs(P) do if R() < p.attP and wk >= (p.join or 1) then came[#came + 1] = p; here[p.who] = true end end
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
        join = p.join, winLoot = p.winLoot or 0, winNights = p.winNights or 0 }
end
return out
