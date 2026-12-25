-- GHCLabs: the loot rules (Update 21). The one place a decision is made: plain numbers in, the shortlist out. It
-- reads nothing from the game, so the addon and the fairness simulator (tools/sim) run exactly this code.
--
-- Jay, Dec 24: "I don't want any complications with the actual grading system... beneficial for everyone and not
-- contradictory." So there is one system, and it is the roll (Update 18's master loot through the mug):
--   1. Who's in line: the item is for your spec (the fit engine) and an upgrade for you, or its worth is an effect.
--      One epic a night while someone else can use it.
--   2. The shortlist: everyone in line whose upgrade is at least half the biggest one on offer. Guild members first:
--      a pug rolls only when no guild member is on the list. Core raiders first (the officers tag them): someone not
--      core rolls only when no core raider is on the list. A winner from tonight or last raid night sits out while
--      someone else on the list hasn't won.
--   3. The roll: /roll 1-100, plus 20 if you came prepared tonight (flask, elixir, food), plus up to 20 for your gear
--      (your recommended enchants on, and your slots at least at pre-BiS).
--   4. GHCLabs isn't sure (the officer's call, Jay, Dec 24): the game can't describe the item, or nobody gets a real
--      upgrade (5%+): an effect piece, small stats nobody needs, or a BiS piece its stats don't show as better. Or the
--      fit engine finds nobody here it's clearly for. No shortlist then: its best guess, and the officers pick.
-- Jay, Dec 24: no nights of waiting and no attendance. "The nights of waiting only works if we're doing like a list
-- system and a BIS list... We're not doing any of that." Raiders who travel or swap in alts aren't held back, and
-- what you bring (prep and gear) is what tilts the roll. A BiS piece no longer puts you on the list by itself: the
-- upgrade decides.
local ADDON, FT = ...
FT = FT or {}

local S = {}
FT.Score = S

S.SHORT = 0.5      -- on the shortlist at this share of the biggest upgrade
S.REAL = 5         -- a real upgrade, in %: below it nobody needs the item (the officer's call)
S.UP_FULL = S.REAL -- (older name, the off-spec rule reads it)
S.PREP = 20        -- added to the roll when you came prepared tonight
S.GEAR = 20        -- added to the roll for your gear, at most (half enchants, half slots at pre-BiS or better)
S.SIT_OUT = 2      -- raid nights a winner sits out (tonight counts as one)

local function Clamp(x, lo, hi) if x < lo then return lo elseif x > hi then return hi end return x end

-- a candidate's inputs (every missing number has a fixed fallback):
--   c.up        upgrade in % (nil: their gear isn't known)      c.unreadable  the game won't describe the item
--   c.upScore   the upgrade over the spec's pre-raid #1 when they wear worse than one (Update 19: used instead of up)
--   c.bis       share of the gap to their BiS piece closed, 0..1 (1 = it's their BiS)
--   c.effect    its worth is an effect (a proc, an on-use, a bonus in the raid) and its stats aren't an upgrade
--   c.prepped   prepared tonight (true; false: not; nil: not checked)
--   c.gear      gear readiness 0..1: half the recommended enchants on, half the slots at pre-BiS or better (nil: unseen)
--   c.wonTonight  won an epic tonight          c.recentWin  won one tonight or last raid night (S.SIT_OUT)
--   c.pug       not in the guild: rolls only when no guild member is on the list, with no bonus
--   c.core      the officers tagged them core (true), tagged others but not them (false), tag nobody (nil)

-- the upgrade the shortlist reads
function S.Up(c) return c.upScore or c.up or 0 end

-- the two parts of the roll's bonus
function S.PrepBonus(c) return (c and not c.pug and c.prepped == true) and S.PREP or 0 end
function S.GearBonus(c)
    if not c or c.pug or not c.gear then return 0 end
    return math.floor(S.GEAR * Clamp(c.gear, 0, 1) + 0.5)
end
-- the roll's bonus: prep plus gear (a pug: none)
function S.Bonus(c)
    if not c or c.pug then return 0 end
    return S.PrepBonus(c) + S.GearBonus(c)
end

-- the officer's call: why GHCLabs can't name who it's for (nil: it can). inPlay: the candidates in line; top: the
-- biggest upgrade among them; unsure: what the fit engine said ("nomain": nobody here it's clearly for)
function S.Unsure(inPlay, top, unsure)
    if #inPlay == 0 then return nil end
    for _, c in ipairs(inPlay) do if c.unreadable then return "unreadable" end end
    if top < S.REAL then
        for _, c in ipairs(inPlay) do if c.effect then return "effect" end end
        return "small"
    end
    if unsure then
        for _, c in ipairs(inPlay) do if (c.bis or 0) >= 0.99 then return nil end end
        return unsure
    end
    return nil
end

-- the decision. cands: { { who = "Name", out = "reason" or nil, <the inputs above> } }; opts.unsure from the fit
-- engine. Returns { ranked = { the shortlist (biggest bonus first), the rest in line (biggest upgrade first), then
-- those out }, list = { names on the roll }, sitting = { names sitting out }, pick = the likeliest (biggest bonus,
-- then upgrade), officer = why it's the officers' call or nil, guess = its best guess then, nobody = true when
-- nobody can use it, top = the biggest upgrade }
function S.Decide(cands, opts)
    opts = opts or {}
    -- one epic a night: those who won tonight are out, unless nobody else can use it
    local others = false
    for _, c in ipairs(cands) do if not c.out and not c.wonTonight then others = true end end
    local inPlay, out = {}, {}
    local top = 0
    for _, c in ipairs(cands) do
        if not c.out and c.wonTonight and others then c.out = "won an epic tonight" end
        c.onList, c.sitting, c.guildFirst, c.coreFirst = nil, nil, nil, nil
        if c.out then c.bonus, c.total = nil, nil; out[#out + 1] = c
        else
            c.bonus = S.Bonus(c)
            c.total = c.bonus
            inPlay[#inPlay + 1] = c
            if S.Up(c) > top then top = S.Up(c) end
        end
    end
    local r = { ranked = {}, list = {}, sitting = {}, top = top }
    if #inPlay == 0 then
        r.nobody = true
        for _, c in ipairs(out) do r.ranked[#r.ranked + 1] = c end
        return r
    end
    r.officer = S.Unsure(inPlay, top, opts.unsure)
    local list, rest = {}, {}
    for _, c in ipairs(inPlay) do
        local on = not r.officer and S.Up(c) >= S.SHORT * top and S.Up(c) > 0
        if on then list[#list + 1] = c else rest[#rest + 1] = c end
    end
    -- guild members first: a pug rolls only when no guild member is on the list
    local guild = false
    for _, c in ipairs(list) do if not c.pug then guild = true end end
    if guild then
        local keep = {}
        for _, c in ipairs(list) do
            if c.pug then c.guildFirst = true; rest[#rest + 1] = c else keep[#keep + 1] = c end
        end
        list = keep
    end
    -- (Jay, Dec 24) core raiders first: when the officers tagged anyone core and a core raider is on the list,
    -- the rest wait (c.core false: tagged lists exist and they're not on it; nil: nobody's tagged)
    local core = false
    for _, c in ipairs(list) do if c.core then core = true end end
    if core then
        local keep = {}
        for _, c in ipairs(list) do
            if c.core == false then c.coreFirst = true; rest[#rest + 1] = c else keep[#keep + 1] = c end
        end
        list = keep
    end
    -- a recent winner sits out while someone else on the list hasn't won
    local fresh = false
    for _, c in ipairs(list) do if not c.recentWin then fresh = true end end
    if fresh then
        local keep = {}
        for _, c in ipairs(list) do
            if c.recentWin then c.sitting = true; r.sitting[#r.sitting + 1] = c.who; rest[#rest + 1] = c else keep[#keep + 1] = c end
        end
        list = keep
    end
    table.sort(list, function(a, b)
        if a.bonus ~= b.bonus then return a.bonus > b.bonus end
        if S.Up(a) ~= S.Up(b) then return S.Up(a) > S.Up(b) end
        return tostring(a.who) < tostring(b.who)
    end)
    table.sort(rest, function(a, b)
        local ab, bb = (a.bis or 0) >= 0.99, (b.bis or 0) >= 0.99
        if ab ~= bb then return ab end
        if S.Up(a) ~= S.Up(b) then return S.Up(a) > S.Up(b) end
        if a.bonus ~= b.bonus then return a.bonus > b.bonus end
        return tostring(a.who) < tostring(b.who)
    end)
    for _, c in ipairs(list) do c.onList = true; r.list[#r.list + 1] = c.who; r.ranked[#r.ranked + 1] = c end
    for _, c in ipairs(rest) do r.ranked[#r.ranked + 1] = c end
    for _, c in ipairs(out) do r.ranked[#r.ranked + 1] = c end
    if r.officer then
        -- its best guess: someone it's a BiS for, else the biggest upgrade, else the biggest bonus (a guild member
        -- before a pug; a winner from tonight or last raid night only when nobody else is in line)
        local g
        for _, c in ipairs(rest) do if not c.recentWin and not c.pug then g = c break end end
        for _, c in ipairs(rest) do if not g and not c.recentWin then g = c end end
        g = g or rest[1]
        for _, c in ipairs(rest) do
            if not c.recentWin and not c.pug and S.Up(g) <= 0 and S.Up(c) <= 0 and c.bonus > g.bonus then g = c end
        end
        r.guess = g and g.who
        r.pick = r.guess
    else
        r.pick = list[1] and list[1].who
    end
    return r
end

return S
