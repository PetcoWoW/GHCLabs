-- GHCLabs: the loot score (v1.4). The one place the decision is made: plain numbers in, the ranking out. It
-- reads nothing from the game, so the addon and the simulator (tools/sim) run exactly this code.
--
--   Each purple: everyone in the raid who can use it gets six grades (seven in the first raid weeks) from 0 to 10, each times its weight, a
--   score out of 100. The highest wins; two within 3 points roll off. Winning resets the wait (halves it for a
--   small win); one purple per person per night unless nobody else can use it.
local ADDON, FT = ...
FT = FT or {}

local S = {}
FT.Score = S

-- (v1.11) geared: "Gear and enchants" (was "Came geared", launch weeks only): 5 points all season, more in the
-- first raid weeks (S.Launch). Every gear slot and every raid enchant counts the same (Logic8 F.Geared).
S.FACTORS = { "upgrade", "bis", "wait", "parse", "att", "prep", "geared" }
S.NAMES = { upgrade = "Upgrade", bis = "BiS", wait = "Waiting", parse = "Parses", att = "Attendance", prep = "Prep", geared = "Gear and enchants" }
-- (Update 16) Jay, Dec 11: parses are out of the score. Logs can't judge healers, can't see who was told to kick or
-- CC, and one bad week drags for a month; loot follows what raiders control. Its 10 went to Waiting (the fairness
-- simulator: every target met, the best-looted regular 1.41x the least instead of 1.50x, longest dry spell 3 nights
-- instead of 4). "parse" stays in the list at 0 so older copies still read the calls this one shares.
S.WEIGHTS = { upgrade = 30, bis = 15, wait = 30, parse = 0, att = 10, prep = 10, geared = 5 }
-- an upgrade this many % or more is a full grade (v1.8: was 25, which handed the launch weeks to whoever came in
-- the worst gear; now any real upgrade counts about the same)
S.UP_FULL = 5
-- extra Gear and enchants points in each of the first raid weeks, taken from Waiting (nobody has waited yet then):
-- 20, 20, 15 in all (as before v1.11), then 5 for the rest of the season
S.LAUNCH = { 15, 15, 5 }
-- (v1.10) chase items (officers mark them: a legendary's parts, the best trinkets): the raiders who've put in the
-- most nights get them, so Waiting and Attendance count for more and the upgrade size for less. Same 100.
-- (Update 16: was parses 30, attendance 15; parses are out of the score)
S.CHASE = { upgrade = 20, bis = 10, wait = 30, parse = 0, att = 30, prep = 10, geared = 0 }
S.CLOSE = 3        -- two scores this close roll off
S.SMALL = 10       -- a win under this % upgrade is small: the wait halves instead of resetting
S.WAIT_CAP = 10    -- raid nights of waiting that count (10 = a full grade)
S.ATT_WINDOW = 8   -- raid nights attendance looks back over
S.ATT_MIN = 4      -- a new raider is divided by at least this many nights
S.REGULAR = 0.75   -- raiders who came to this share of the window get first claim (0 = off)

local function Clamp(x, lo, hi) if x < lo then return lo elseif x > hi then return hi end return x end
local function Round1(x) return math.floor(x * 10 + 0.5) / 10 end

-- the six grades for one candidate, from what was measured; every missing number has a fixed fallback
--   c.up        upgrade in % (nil: their gear isn't known)      c.unreadable  the game won't describe the item
--   c.upScore   (Update 19) the upgrade over a pre-raid #1 when they wear worse than one (graded instead of c.up)
--   c.bis       share of the gap to their BiS piece closed, 0..1 (1 = as good or better; nil: no BiS piece)
--   c.wait      raid nights attended since their last purple
--   c.parse     0..100, against the same role in similar gear: damage for damage dealers, tanks against tanks,
--               a healer's duty grade (v1.6) for healers (nil or c.kills < 3: neutral; tanks and healers: half the
--               spread, v1.8)
--   c.attended  raid nights attended in the window      c.nights  raid nights in the window so far
--   c.prep      0..1 share of boss pulls with flask or elixirs plus food (nil: none recorded yet)
--   c.geared    0..1 share of their gear slots and raid enchants that count (Logic8 F.Geared; nil: gear unknown)
function S.Grades(c)
    local g = {}
    if c.unreadable then g.upgrade = 5
    elseif c.up == nil then g.upgrade = 2
    -- (Update 19) c.upScore: the upgrade over the spec's pre-raid #1 when they wear worse (the floor, Logic8)
    else g.upgrade = Clamp((c.upScore or c.up) * 10 / S.UP_FULL, 0, 10) end
    g.geared = c.geared == nil and 5 or Clamp(c.geared * 10, 0, 10)
    g.bis = c.bis == nil and 5 or Clamp(c.bis * 10, 0, 10)
    g.wait = Clamp(c.wait or 0, 0, S.WAIT_CAP) * 10 / S.WAIT_CAP
    if c.parse == nil or (c.kills or 0) < 3 then g.parse = 5 else g.parse = Clamp(c.parse / 10, 0, 10) end
    -- (v1.8) a tank's or healer's number says less about them than a damage dealer's: half the spread
    if (c.tank or c.healer) and g.parse ~= 5 then g.parse = 5 + (g.parse - 5) / 2 end
    local denom = math.max(S.ATT_MIN, math.min(S.ATT_WINDOW, c.nights or S.ATT_WINDOW))
    g.att = Clamp(10 * (c.attended or 0) / denom, 0, 10)
    g.prep = c.prep == nil and 5 or Clamp(c.prep * 10, 0, 10)
    for k, v in pairs(g) do g[k] = Round1(v) end
    return g
end

-- the weights for raid week n since launch (1 = the first): Gear and enchants takes extra points from Waiting
function S.Launch(w, week)
    local take = week and S.LAUNCH[week]
    if not take then return w end
    local out = {}
    for k, v in pairs(w) do out[k] = v end
    take = math.min(take, out.wait or 0)
    out.wait = (out.wait or 0) - take
    out.geared = (out.geared or 0) + take
    return out
end

-- points per factor (grade x weight / 10) and the total out of 100
function S.Points(g, w)
    w = w or S.WEIGHTS
    local pts, total = {}, 0
    for _, k in ipairs(S.FACTORS) do
        pts[k] = (g[k] or 0) * (w[k] or 0) / 10
        total = total + pts[k]
    end
    return pts, Round1(total)
end

-- the decision. cands: { { who = "Name", out = "reason" or nil, wonTonight = bool, <the inputs above> } }
-- returns { ranked = { the candidates in play, best first, then the rest }, pick = name or nil,
--   roll = { a, b } or nil, nobody = true when nobody can use it }
function S.Decide(cands, w)
    w = w or S.WEIGHTS
    -- regulars first: under the attendance share, you're in play only when no regular can use it
    local function Share(c)
        local denom = math.max(S.ATT_MIN, math.min(S.ATT_WINDOW, c.nights or S.ATT_WINDOW))
        return (c.attended or 0) / denom
    end
    if (S.REGULAR or 0) > 0 then
        local regular = false
        for _, c in ipairs(cands) do if not c.out and Share(c) >= S.REGULAR then regular = true end end
        if regular then
            for _, c in ipairs(cands) do
                if not c.out and Share(c) < S.REGULAR then c.out = string.format("under %d%% attendance", S.REGULAR * 100) end
            end
        end
    end
    -- one purple a night: those who won tonight sit out, unless nobody else can use it
    local others = false
    for _, c in ipairs(cands) do if not c.out and not c.wonTonight then others = true end end
    local inPlay, out = {}, {}
    for _, c in ipairs(cands) do
        if not c.out and c.wonTonight and others then c.out = "won an epic tonight" end
        if c.out then out[#out + 1] = c
        else
            c.grades = S.Grades(c)
            c.points, c.total = S.Points(c.grades, w)
            inPlay[#inPlay + 1] = c
        end
    end
    table.sort(inPlay, function(a, b)
        if a.total ~= b.total then return a.total > b.total end
        if (a.wait or 0) ~= (b.wait or 0) then return (a.wait or 0) > (b.wait or 0) end
        return tostring(a.who) < tostring(b.who)
    end)
    local r = { ranked = {} }
    for _, c in ipairs(inPlay) do r.ranked[#r.ranked + 1] = c end
    for _, c in ipairs(out) do r.ranked[#r.ranked + 1] = c end
    local a, b = inPlay[1], inPlay[2]
    if not a then r.nobody = true return r end
    r.pick = a.who
    if b and a.total - b.total <= S.CLOSE then r.roll = { a.who, b.who } end
    -- (Dec 12, testing Jay's idea in the simulator) S.ROLL_BAND: everyone within S.CLOSE of the top rolls, not just two
    if S.ROLL_BAND and r.roll then
        for i = 3, #inPlay do
            if a.total - inPlay[i].total <= S.CLOSE then r.roll[#r.roll + 1] = inPlay[i].who end
        end
    end
    return r
end

-- the wait after a win: back to 0, or halved for a small win
function S.WaitAfterWin(wait, up)
    if up and up > 0 and up < S.SMALL then return math.floor((wait or 0) / 2) end
    return 0
end

-- the factor that cost someone the most against the winner (for "why not me"): its key and the points lost
function S.BiggestGap(mine, winner)
    local best, gap
    for _, k in ipairs(S.FACTORS) do
        local d = (winner.points[k] or 0) - (mine.points[k] or 0)
        if not gap or d > gap then best, gap = k, d end
    end
    return best, gap
end

return S
