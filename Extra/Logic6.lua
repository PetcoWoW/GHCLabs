-- GHCLabs: the gold advisor, second version, and the officers' calls.
--   Upgrades from stats: every item's stats (the game's GetItemStats) scored with weights for the raider's spec,
--   so a brand-new raid item still gets "a 9% upgrade for Kragg, 2% for Shivv". The BiS list place and item
--   level back it up when stats can't be read.
--   Hard rules first: never someone it isn't an upgrade for, never someone under the attendance minimum.
--   Then the score: upgrade, attendance, performance, prep, time waiting for loot and place on the list, each
--   with a weight officers set with sliders (shared with the guild); gold already owned counts against.
--   Confidence: a clear winner is called by itself; a close call waits about 30 seconds for an officer to approve
--   or change it on the Officer tab (Calls), then goes out anyway. Whichever officer clicks first decides.
--   The scorecard: how often officers kept the advisor's pick, so its weights can be tuned.
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data
local Team, Lab, Loot, Auto = FT.Team, FT.Lab, FT.Loot, FT.Auto
local Advisor, Memory = FT.Advisor, FT.Memory

local function Me() return UnitName("player") end

---------------------------------------------------------------------------
-- Weights (officers' sliders): shared.weights = { ts, w = { upgrade, att, perf, prep, wait, list, gold, minAtt } }
---------------------------------------------------------------------------
Advisor.KEYS = { "upgrade", "att", "perf", "prep", "wait", "list", "gold", "minAtt" }
Advisor.DEFAULT = { upgrade = 40, att = 20, perf = 15, prep = 15, wait = 10, list = 15, gold = 10, minAtt = 50 }

function Advisor.Weights()
    local s = FT.db and FT.db.shared.weights
    local w = {}
    for _, k in ipairs(Advisor.KEYS) do w[k] = (s and s.w and s.w[k]) or Advisor.DEFAULT[k] end
    return w
end

local function SendWeights(channel, target)
    local s = FT.db.shared.weights
    if not s then return end
    local v = {}
    for i, k in ipairs(Advisor.KEYS) do v[i] = tostring(s.w[k] or Advisor.DEFAULT[k]) end
    Comm.Send(table.concat({ "V", tostring(s.ts), table.concat(v, ",") }, "\t"), channel, target)
end

function Advisor.SetWeight(key, value)
    if not FT.Officers.IsMe() then return false end
    local cur = FT.db.shared.weights
    local w = Advisor.Weights()
    w[key] = math.max(0, math.min(key == "minAtt" and 100 or 60, math.floor(value + 0.5)))
    local ts = math.max(time(), (cur and cur.ts or 0) + 1)
    FT.db.shared.weights = { ts = ts, w = w, by = Me() }
    if ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = ts end
    -- many slider clicks go out as one message
    if not Advisor.sendSoon then
        Advisor.sendSoon = true
        C_Timer.After(2, function() Advisor.sendSoon = false; SendWeights("GUILD") end)
    end
    FT.Fire("FT_SHARED_CHANGED", "weights")
    return true
end

function Advisor.ResetWeights()
    for _, k in ipairs(Advisor.KEYS) do Advisor.SetWeight(k, Advisor.DEFAULT[k]) end
end

Comm.On("V", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts = tonumber(f[2])
    local cur = FT.db.shared.weights
    if not ts or (cur and cur.ts >= ts) then return end
    local w, i = {}, 0
    for n in (f[3] or ""):gmatch("%d+") do i = i + 1; if Advisor.KEYS[i] then w[Advisor.KEYS[i]] = tonumber(n) end end
    FT.db.shared.weights = { ts = ts, w = w, by = FT.Roster.Short(sender) }
    FT.Fire("FT_SHARED_CHANGED", "weights")
end)

-- the loot score's weights (v1.4): shared.scoreWeights = { ts, upgrade, bis, wait, parse, att, prep, regular }
local SKEYS = { "upgrade", "bis", "wait", "parse", "att", "prep", "regular" }
local function SendScoreWeights(channel, target)
    local s = FT.db.shared.scoreWeights
    if not (s and s.ts) then return end
    local t = {}
    for i, k in ipairs(SKEYS) do t[i] = tostring(s[k] or "") end
    Comm.Send(table.concat({ "SW", tostring(s.ts), table.concat(t, ",") }, "\t"), channel, target)
end
function Advisor.SetScoreWeight(key, value)
    if not FT.Officers.IsMe() then return false end
    local cur = Advisor.ScoreWeights()
    local w = {}
    for _, k in ipairs(SKEYS) do w[k] = cur[k] end
    w.regular = w.regular or 75
    w[key] = math.max(0, math.min(key == "regular" and 100 or 60, math.floor(value + 0.5)))
    local old = FT.db.shared.scoreWeights
    w.ts = math.max(time(), (old and old.ts or 0) + 1)
    FT.db.shared.scoreWeights = w
    if w.ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = w.ts end
    if not Advisor.scoreSoon then
        Advisor.scoreSoon = true
        C_Timer.After(2, function() Advisor.scoreSoon = false; SendScoreWeights("GUILD") end)
    end
    FT.Fire("FT_SHARED_CHANGED", "weights")
    return true
end
Comm.On("SW", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts = tonumber(f[2])
    local cur = FT.db.shared.scoreWeights
    if not ts or (cur and cur.ts and cur.ts >= ts) then return end
    local w, i = { ts = ts }, 0
    for n in (f[3] or ""):gmatch("[^,]+") do i = i + 1; if SKEYS[i] then w[SKEYS[i]] = tonumber(n) end end
    if not w.upgrade then return end
    FT.db.shared.scoreWeights = w
    FT.Fire("FT_SHARED_CHANGED", "weights")
end)

local catchMore = Team.CatchUpMore
function Team.CatchUpMore(name, theirStamp)
    if catchMore then catchMore(name, theirStamp) end
    local s = FT.db.shared.weights
    if s and s.ts > theirStamp then SendWeights("WHISPER", name) end
    local sw = FT.db.shared.scoreWeights
    if sw and (sw.ts or 0) > theirStamp then SendScoreWeights("WHISPER", name) end
end

---------------------------------------------------------------------------
-- Stat weights per kind of spec (roughly what guides use; spell power and healing read the same in Forever)
---------------------------------------------------------------------------
local W = {
    strength = { ITEM_MOD_STRENGTH_SHORT = 1, ITEM_MOD_AGILITY_SHORT = 0.6, ITEM_MOD_ATTACK_POWER_SHORT = 0.45, ITEM_MOD_CRIT_RATING_SHORT = 1.1, ITEM_MOD_HIT_RATING_SHORT = 1.3, ITEM_MOD_STAMINA_SHORT = 0.1 },
    agility = { ITEM_MOD_AGILITY_SHORT = 1, ITEM_MOD_STRENGTH_SHORT = 0.5, ITEM_MOD_ATTACK_POWER_SHORT = 0.45, ITEM_MOD_CRIT_RATING_SHORT = 1.1, ITEM_MOD_HIT_RATING_SHORT = 1.3, ITEM_MOD_STAMINA_SHORT = 0.1 },
    hunters = { ITEM_MOD_AGILITY_SHORT = 1, ITEM_MOD_ATTACK_POWER_SHORT = 0.45, ITEM_MOD_RANGED_ATTACK_POWER_SHORT = 0.4, ITEM_MOD_CRIT_RATING_SHORT = 1, ITEM_MOD_HIT_RATING_SHORT = 1.3, ITEM_MOD_INTELLECT_SHORT = 0.3, ITEM_MOD_STAMINA_SHORT = 0.1 },
    casters = { ITEM_MOD_SPELL_POWER_SHORT = 1, ITEM_MOD_INTELLECT_SHORT = 0.4, ITEM_MOD_CRIT_RATING_SHORT = 0.9, ITEM_MOD_HIT_RATING_SHORT = 1.2, ITEM_MOD_HASTE_RATING_SHORT = 0.8, ITEM_MOD_SPIRIT_SHORT = 0.1, ITEM_MOD_STAMINA_SHORT = 0.1 },
    healers = { ITEM_MOD_SPELL_POWER_SHORT = 1, ITEM_MOD_SPELL_HEALING_DONE_SHORT = 1, ITEM_MOD_INTELLECT_SHORT = 0.6, ITEM_MOD_MANA_REGENERATION_SHORT = 1.2, ITEM_MOD_SPIRIT_SHORT = 0.5, ITEM_MOD_CRIT_RATING_SHORT = 0.5, ITEM_MOD_HASTE_RATING_SHORT = 0.5, ITEM_MOD_STAMINA_SHORT = 0.1 },
    tanks = { ITEM_MOD_STAMINA_SHORT = 1, ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 1.2, ITEM_MOD_DODGE_RATING_SHORT = 1, ITEM_MOD_PARRY_RATING_SHORT = 0.9, ITEM_MOD_BLOCK_RATING_SHORT = 0.5, ITEM_MOD_AGILITY_SHORT = 0.6, ITEM_MOD_STRENGTH_SHORT = 0.4, RESISTANCE0_NAME = 0.04, ITEM_MOD_HIT_RATING_SHORT = 0.4 },
}

local function Base(slug)
    local s = FT.PREP.specs[slug or ""]
    local tags = {}
    for _, t in ipairs(s and s[1] or {}) do tags[t] = true end
    if tags.tanks then return W.tanks end
    if tags.healers then return W.healers end
    if tags.casters then return W.casters end
    if tags.hunters then return W.hunters end
    if tags.agility then return W.agility end
    return W.strength
end

-- MythicSim's stat weights for the spec (Data/Sims.lua): DPS specs as simmed; tanks half the sims' threat weights,
-- half survival (the sims don't score staying alive); healers have none (they keep the guide weights below)
local function SimWeights(slug)
    local sim = FT.SimData and FT.SimData.weights and FT.SimData.weights[slug or ""]
    if not sim then return nil end
    local s = FT.PREP.specs[slug or ""]
    local tank = false
    for _, t in ipairs(s and s[1] or {}) do if t == "tanks" then tank = true end end
    if not tank then return sim.dps, sim end
    local w = {}
    for k, v in pairs(sim.threat or sim.dps) do w[k] = v * 0.5 end
    for k, v in pairs(W.tanks) do w[k] = (w[k] or 0) + v * 0.5 end
    return w, sim
end
function Advisor.HasSim(slug) return SimWeights(slug) ~= nil end
Advisor.SimWeights = SimWeights

-- the guide weights, blended half and half with what the spec's own pre-raid BiS items carry (Extra/Logic8);
-- a spec MythicSim has sims for uses those instead
local blended, statCache = {}, {}
local function Template(slug)
    if blended[slug or ""] then return blended[slug or ""] end
    local sim = SimWeights(slug)
    if sim then blended[slug or ""] = sim; return sim end
    local base = Base(slug)
    local learned = Advisor.Learned and Advisor.Learned(slug)
    if not learned then return base end
    local w = {}
    for k, v in pairs(base) do w[k] = v * 0.5 end
    for k, v in pairs(learned) do w[k] = (w[k] or 0) + v * 0.5 end
    blended[slug or ""] = w
    return w
end
function Advisor.ResetWeightsCache() blended = {}; statCache = {} end

local HIT = { ITEM_MOD_HIT_RATING_SHORT = true, ITEM_MOD_HIT_MELEE_RATING_SHORT = true, ITEM_MOD_HIT_RANGED_RATING_SHORT = true, ITEM_MOD_HIT_SPELL_RATING_SHORT = true }
-- hit: "capped" (at the cap: hit is worth nothing more), "under" (below it: hit is worth at least as much as crit,
-- even where the sim build was already capped and read 0), nil (as the weights say)
local function StatScore(id, slug, hit)
    if not id then return nil end
    local key = id .. "|" .. (slug or "") .. "|" .. (hit or "")
    if statCache[key] ~= nil then return statCache[key] or nil end
    local f = (C_Item and C_Item.GetItemStats) or GetItemStats
    if not f then statCache[key] = false return nil end
    local ok, stats = pcall(f, "item:" .. id)
    if not ok or type(stats) ~= "table" then return nil end
    local w, score, any = Template(slug), 0, false
    local hitW
    if hit == "capped" then hitW = 0
    elseif hit == "under" then hitW = math.max(w.ITEM_MOD_HIT_RATING_SHORT or 0, w.ITEM_MOD_CRIT_RATING_SHORT or 0) end
    for k, v in pairs(stats) do
        local wk = w[k]
        if hitW and HIT[k] then wk = hitW end
        if wk and type(v) == "number" then score, any = score + wk * v, true end
    end
    statCache[key] = any and score or false
    return any and score or nil
end
Advisor.StatScore = StatScore

---------------------------------------------------------------------------
-- The ranking, second version
---------------------------------------------------------------------------
local baseRank = Advisor.Rank
local function Clamp(x) return math.max(0, math.min(1, x)) end

-- how big an upgrade, 0-1, and its words (nil = can't tell; false = not an upgrade)
local function Upgrade(who, slug, id, old)
    -- stats: the new item against the worst of what it would replace
    local g = Advisor.Gear(who)
    local newScore = StatScore(id, slug)
    if g and newScore then
        local slot = old and old.slot
        local cur
        for _, s in ipairs(old and old.inv or {}) do
            local have = g.slots[s]
            local sc = have and StatScore(have, slug) or 0
            if cur == nil or sc < cur then cur = sc end
        end
        if cur ~= nil then
            local pct = cur > 0 and math.floor(100 * (newScore - cur) / cur + 0.5) or 100
            if pct <= 0 then return false, FT.C("down", L["not an upgrade"]) end
            return Clamp(pct / 15), FT.C("up", string.format(L["%d%% upgrade"], math.min(pct, 999)))
        end
    end
    -- the BiS list, then item level (the first version's measure)
    local up = old and old.up
    if up and up.steps then
        if up.steps <= 0 then return false, FT.C("down", L["not an upgrade"]) end
        local from = up.from == 99 and L["off their list"] or (up.from == 1 and L["BiS"] or ("#" .. up.from .. " " .. L["BiS"]))
        local to = up.to == 1 and L["BiS"] or ("#" .. up.to .. " " .. L["BiS"])
        return Clamp(up.steps / 3), FT.C("up", string.format(L["%s to %s"], from, to))
    elseif up and up.ilvl then
        if up.ilvl <= 0 then return false, FT.C("down", L["not an upgrade"]) end
        return Clamp(up.ilvl / 15), FT.C("up", string.format(L["+%d item levels"], up.ilvl))
    end
    if not g then return nil, FT.C("dim", L["gear not shared yet"]) end
    return nil, FT.C("dim", L["can't compare"])
end

local INV = { head = { 1 }, neck = { 2 }, shoulder = { 3 }, back = { 15 }, chest = { 5 }, wrist = { 9 }, hands = { 10 },
    waist = { 6 }, legs = { 7 }, feet = { 8 }, ["finger 1"] = { 11, 12 }, ["trinket 1"] = { 13, 14 }, weapon = { 16 },
    ["off hand"] = { 17 }, ranged = { 18 } }
local EQUIP = { INVTYPE_HEAD = "head", INVTYPE_NECK = "neck", INVTYPE_SHOULDER = "shoulder", INVTYPE_CLOAK = "back",
    INVTYPE_CHEST = "chest", INVTYPE_ROBE = "chest", INVTYPE_WRIST = "wrist", INVTYPE_HAND = "hands", INVTYPE_WAIST = "waist",
    INVTYPE_LEGS = "legs", INVTYPE_FEET = "feet", INVTYPE_FINGER = "finger 1", INVTYPE_TRINKET = "trinket 1",
    INVTYPE_WEAPON = "weapon", INVTYPE_2HWEAPON = "weapon", INVTYPE_WEAPONMAINHAND = "weapon", INVTYPE_WEAPONOFFHAND = "off hand",
    INVTYPE_SHIELD = "off hand", INVTYPE_HOLDABLE = "off hand", INVTYPE_RANGED = "ranged", INVTYPE_RANGEDRIGHT = "ranged",
    INVTYPE_THROWN = "ranged", INVTYPE_RELIC = "ranged" }
local function InvFor(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local ok, _, _, _, equip = pcall(f or function() end, id)
    local slot = ok and EQUIP[equip or ""]
    return slot, slot and INV[slot]
end

Advisor.InvFor = InvFor

-- every candidate, best first: { who, score, reasons, place, excluded = reason or nil }
function Advisor.Rank(id)
    local first = baseRank(id)
    local w = Advisor.Weights()
    local total = math.max(1, D.raids or 1)
    local slotName, inv = InvFor(id)
    local out, out2 = {}, {}
    for _, c in ipairs(first) do
        local who = c.who
        local p = D.players[who] or {}
        local up, upWords = Upgrade(who, p.slug, id, { up = c.upgrade, slot = slotName, inv = inv or {} })
        local why, score = { upWords }, 0
        local st = Memory.Standing(who)
        local att = math.min(p.att or 0, total) / total
        -- the hard rules
        local excluded
        if up == false then excluded = L["not an upgrade"] end
        if total >= 2 and att * 100 < (w.minAtt or 0) then excluded = excluded or string.format(L["under %d%% attendance"], w.minAtt) end
        score = score + w.upgrade * (up or 0.25)
        score = score + w.att * att
        why[#why + 1] = string.format(L["%d of %d raids"], math.min(p.att or 0, total), total)
        score = score + w.perf * st.perf
        if st.perfN > 0 then why[#why + 1] = string.format(L["parse %d"], math.floor(st.perf * 100 + 0.5)) end
        score = score + w.prep * st.prep
        if st.prepN > 0 then why[#why + 1] = st.prep >= 0.8 and L["comes prepared"] or FT.C("down", L["misses prep"]) end
        local days = p.last and p.last[2] or 21
        score = score + w.wait * math.min(days, 21) / 21
        why[#why + 1] = p.last and string.format(L["%d days since an item"], days) or L["no item yet"]
        local golds = #(p.gold or {})
        if golds > 0 then
            score = score - w.gold * golds
            why[#why + 1] = FT.C("down", string.format(golds == 1 and L["%d gold item already"] or L["%d gold items already"], golds))
        end
        local list = D.lists[(D.items[id] or Team.ItemInfo(id) or {}).role or ""] or {}
        local n = #list
        if c.place and c.place < 99 then
            score = score + w.list * (n > 1 and (n - c.place) / (n - 1) or 1)
            why[#why + 1] = string.format(L["#%d on the list"], c.place)
        end
        local row = { who = who, score = math.floor(score + 0.5), reasons = why, place = c.place, upgrade = c.upgrade, excluded = excluded }
        if excluded then
            row.reasons = { FT.C("down", excluded), why[2] }
            out2[#out2 + 1] = row
        else
            out[#out + 1] = row
        end
    end
    table.sort(out, function(a, b) if a.score ~= b.score then return a.score > b.score end return (a.place or 99) < (b.place or 99) end)
    table.sort(out2, function(a, b) return a.score > b.score end)
    for _, r in ipairs(out2) do out[#out + 1] = r end
    return out
end

-- who the addon picks, one line why, the ranking, and whether it's sure (a clear lead and their gear known)
function Advisor.Pick(id)
    local r = Advisor.Rank(id)
    local top = r[1]
    if not top or top.excluded then return nil, L["nobody it's an upgrade for"], r, false end
    local second = r[2] and not r[2].excluded and r[2] or nil
    local sure = (not second or top.score - second.score >= 12) and not tostring(top.reasons[1] or ""):find(L["gear not shared yet"], 1, true)
    local why = {}
    for i = 1, math.min(3, #top.reasons) do why[i] = top.reasons[i] end
    return top.who, table.concat(why, "  ·  "), r, sure
end

---------------------------------------------------------------------------
-- The calls (v1.1): every gold drop waits for an officer. The loot window shows officers the advisor's pick and
-- why; raiders see "the officers are deciding". An officer approves it or picks someone else; if nobody clicks,
-- the advisor's pick goes out 10 seconds before the roll ends. Raid chat names who and who decided, nothing more.
---------------------------------------------------------------------------
local Calls = { list = {} }
FT.Calls = Calls
Calls.WAIT, Calls.EARLY = 50, 10

local function Find(id)
    for i = #Calls.list, 1, -1 do
        local e = Calls.list[i]
        if e.id == id and time() - e.t < 3 * 3600 then return e end
    end
end
Calls.Find = Find

local function Changed() FT.Fire("FT_CALLS_CHANGED") end

-- "advisor's call" / "officers' call" (the officer log; raid chat names only who)
function Calls.Words(how)
    if how == "officer" then return L["officers' call"] end
    if how == "advisor" or how == "default" then return L["advisor's call"] end
    if how == "roll" then return L["roll-off"] end
    return nil
end

-- the call goes out: the lead's copy (or yours, practising) says it in raid chat and writes it in the log
-- a roll-off's names ("Kragg+Shivv") and back
function Calls.RollText(roll) return roll and table.concat(roll, "+") or nil end
function Calls.RollOf(who)
    if not (who and who:find("+", 1, true)) then return nil end
    local t = {}
    for n in who:gmatch("[^+]+") do t[#t + 1] = n end
    return t
end
-- what the advisor would do: a name, or a roll-off's names
function Calls.Choice(e) return e and (e.roll and Calls.RollText(e.roll) or e.pick) end

local function Finish(e, who, how, by)
    if how == "default" and who and Calls.RollOf(who) then how = "roll" end
    e.status, e.who, e.how, e.by = "called", who, how, by
    e.deadline = nil
    if who then Auto.Give(e.id, who, e.practice, how) end
    -- the winner's upgrade, for the leaderboard's "biggest upgrade" this week
    if who and not e.practice and FT.db then
        for _, r in ipairs(e.rank or {}) do
            if r.who == who and r.up and r.up > 0 then
                FT.db.ups = FT.db.ups or {}
                table.insert(FT.db.ups, { t = time(), who = who, id = e.id, up = r.up })
                while #FT.db.ups > 30 do table.remove(FT.db.ups, 1) end
            end
        end
    end
    if e.practice or Team.IsLead("raid") then
        Auto.Say(Auto.DecisionText(e.id, e.link, who, how), e.practice)
        Calls.SendExplain(e)
    end
    if FT.LootLog then FT.LootLog.Note(e) end
    Changed()
end
Calls.Finish = Finish

---------------------------------------------------------------------------
-- Why it wasn't you: after a call, each raider who was in the running gets their own result, privately: the
-- winner's score, theirs, and what cost them most. Nobody sees anyone else's breakdown.
--   "XB" id, winner (or "A+B"), winner's total, winner's points (6), my total or "", my points (6), my reason out
---------------------------------------------------------------------------
local Score = FT.Score
local function Pts(p)
    local t = {}
    for i, k in ipairs(Score.FACTORS) do t[i] = string.format("%.1f", p and p[k] or 0) end
    return table.concat(t, ",")
end
local function UnPts(s)
    local p, i = {}, 0
    for v in (s or ""):gmatch("[^,]+") do i = i + 1; p[Score.FACTORS[i]] = tonumber(v) end
    return p
end
-- the words a raider reads: { line, chat }
function Calls.ExplainText(x)
    local me = D.me or UnitName("player")
    local roll = Calls.RollOf(x.winner)
    if x.out then
        return { line = string.format(L["You were out: %s."], x.out), chat = string.format(L["GHC (only you see this): %s: you were out (%s)."], x.link or "", x.out) }
    end
    if roll then
        for _, n in ipairs(roll) do
            if n == me then
                local other = roll[1] == me and roll[2] or roll[1]
                return { line = string.format(L["Roll-off with %s: %s to your %s. Click Need."], other, tostring(x.winTotal), tostring(x.myTotal)),
                    chat = string.format(L["GHC (only you see this): %s: a roll-off with %s, %s to your %s."], x.link or "", other, tostring(x.winTotal), tostring(x.myTotal)) }
            end
        end
    end
    if x.winner == me then
        local keys = {}
        for _, k in ipairs(Score.FACTORS) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return (x.myPoints[a] or 0) > (x.myPoints[b] or 0) end)
        local why = L[Score.NAMES[keys[1]]] .. ", " .. L[Score.NAMES[keys[2]]]
        return { line = string.format(L["You got it: score %s. Most from %s."], tostring(x.myTotal), why),
            chat = string.format(L["GHC (only you see this): you got %s, score %s (most from %s)."], x.link or "", tostring(x.myTotal), why) }
    end
    local who = roll and table.concat(roll, " and ") or x.winner
    local gapKey, gap
    for _, k in ipairs(Score.FACTORS) do
        local d = (x.winPoints[k] or 0) - (x.myPoints[k] or 0)
        if not gap or d > gap then gapKey, gap = k, d end
    end
    local cost = gapKey and string.format(L["%s cost you the most (%.1f points)"], L[Score.NAMES[gapKey]], gap) or ""
    return { line = string.format(L["%s got it, %s to your %s. %s."], who, tostring(x.winTotal), tostring(x.myTotal), cost),
        chat = string.format(L["GHC (only you see this): %s went to %s, %s to your %s. %s."], x.link or "", who, tostring(x.winTotal), tostring(x.myTotal), cost) }
end
local function Store(x)
    FT.db.explain = FT.db.explain or {}
    x.t = time()
    FT.db.explain[x.id] = x
    local w = Calls.ExplainText(x)
    FT.Print(FT.C("muted", w.chat))
    FT.Fire("FT_EXPLAIN", x.id)
end
-- the out-reasons worth explaining (not "can't use it")
local SAY_OUT = { [L["won a purple tonight"]] = true, [L["owes a trade"]] = true, [L["tanks first on this item"]] = true }
function Calls.SendExplain(e)
    local rank = e.rank
    if not (rank and rank[1] and e.who) then return end
    local win = rank[1]
    if not Calls.RollOf(e.who) then for _, r in ipairs(rank) do if r.who == e.who then win = r end end end
    local me = D.me or UnitName("player")
    for _, r in ipairs(rank) do
        local out = r.excluded
        local regular = out and out:find("attendance", 1, true)
        if (not out) or SAY_OUT[out] or regular then
            local x = { id = e.id, link = e.link, winner = e.who, winTotal = win.total, winPoints = win.points or {},
                myTotal = r.total, myPoints = r.points or {}, out = out }
            if r.who == me or (FT.Test and FT.Test.on) or e.practice then
                if r.who == me then Store(x) end
            else
                Comm.Send(table.concat({ "XB", tostring(e.id), e.who, tostring(win.total or ""), Pts(win.points), tostring(r.total or ""), Pts(r.points), out or "" }, "\t"), "WHISPER", r.who)
            end
        end
    end
end
Comm.On("XB", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local id = tonumber(f[2])
    if not id then return end
    local link
    local ok, _, lk = pcall((C_Item and C_Item.GetItemInfo) or GetItemInfo, id)
    if ok then link = lk end
    Store({ id = id, link = link, winner = f[3], winTotal = tonumber(f[4]), winPoints = UnPts(f[5]),
        myTotal = tonumber(f[6]), myPoints = UnPts(f[7]), out = f[8] ~= "" and f[8] or nil })
end)
function Calls.MyExplain(id)
    local x = FT.db and FT.db.explain and FT.db.explain[id]
    if x and time() - (x.t or 0) < 3 * 3600 then return x, Calls.ExplainText(x) end
end

-- a starred item dropped; opts = { ends = when the roll ends, group = test group, close = (old, ignored) }
function Calls.Open(id, link, practice, opts)
    local kind = Lab.StarOf(id)
    if not kind then return end
    if not practice and FT.Modes and FT.Modes.Open() then return end
    if Find(id) and not practice then return end
    local e = { id = id, link = link, kind = kind, t = time(), practice = practice, group = opts and opts.group }
    Calls.list[#Calls.list + 1] = e
    if kind ~= "GOLD" then
        e.status, e.how = "called", "rule"
        if practice or Team.IsLead("raid") then Auto.Say(Auto.CallText(id, link), practice) end
        Changed()
        return e
    end
    local who, why, rank, sure = Advisor.Pick(id)
    if not FT.Advisor.On() then who, why = Auto.ListPick(id), L["first on the list who wants it"] end
    e.pick, e.why, e.rank, e.sure = who, why, rank, sure
    e.roll = rank and rank.roll
    e.tank = Advisor.TankCall and Advisor.TankCall(id, rank)
    e.question = Advisor.Question and Advisor.Question(id, e)
    local d = Auto.decided[id]
    if d and time() - d.t < 3 * 3600 and d.who then Finish(e, d.who, d.how or "officer", d.by) return e end
    if not who then Finish(e, nil, "nobody") return e end
    local ends = (opts and opts.ends) or (time() + Calls.WAIT + Calls.EARLY)
    e.status, e.deadline = "waiting", math.max(time() + 5, ends - Calls.EARLY)
    if not practice then
        Comm.Send(table.concat({ "C", tostring(e.t), tostring(id), Calls.Choice(e) or "", tostring(e.deadline) }, "\t"), "RAID")
    end
    Changed()
    return e
end

-- an officer decides: the advisor's pick (Approve) or someone else
function Calls.Approve(id, who, note)
    if not who then return end
    local e = Find(id)
    if not e then
        e = { id = id, kind = "GOLD", t = time(), status = "waiting", pick = (Advisor.Pick(id)) }
        Calls.list[#Calls.list + 1] = e
    end
    local how = (who == Calls.Choice(e)) and "advisor" or "officer"
    if Calls.RollOf(who) then how = (how == "advisor") and "roll" or "officer" end
    local stats = FT.db.advStats
    if how == "officer" then
        stats.changed = (stats.changed or 0) + 1
        stats.notes = stats.notes or {}
        table.insert(stats.notes, { t = time(), id = id, pick = e.pick, who = who, note = note })
        while #stats.notes > 30 do table.remove(stats.notes, 1) end
    else
        stats.agree = (stats.agree or 0) + 1
    end
    stats.recent = stats.recent or {}
    table.insert(stats.recent, how == "officer")
    while #stats.recent > 8 do table.remove(stats.recent, 1) end
    e.note = note
    if e.practice or Team.IsLead("raid") then
        if e.status == "called" and e.who and e.who ~= who and not e.practice then
            Auto.Say(L["GHC: change of call."] .. " " .. (Auto.DecisionText(id, e.link, who, how) or ""))
            e.status = "waiting"
        end
        Finish(e, who, how, UnitName("player"))
    else
        -- an officer who isn't running the raid: the lead's copy hears it and calls it
        Auto.Give(id, who, nil, how)
        e.status, e.who, e.how, e.by = "called", who, how, UnitName("player")
        Changed()
    end
end

function Calls.Hold() end

-- nobody clicked: the advisor's pick, 10 seconds before the roll ends
C_Timer.NewTicker(1, function()
    for _, e in ipairs(Calls.list) do
        if e.status == "waiting" and e.deadline and time() >= e.deadline then
            local choice = Calls.Choice(e)
            local how = e.roll and "roll" or "default"
            if e.practice or Team.IsLead("raid") then Finish(e, choice, how)
            else e.status, e.who, e.how = "called", choice, how; Changed() end
        end
    end
end)

-- every copy in the raid: a gold call waiting (raiders see "deciding"), and the decision when it comes
Comm.On("C", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local id = tonumber(f[3])
    if not id or Find(id) then return end
    local choice = f[4] ~= "" and f[4] or nil
    local roll = Calls.RollOf(choice)
    local e = { id = id, kind = "GOLD", t = tonumber(f[2]) or time(), pick = roll and roll[1] or choice, roll = roll,
        status = "waiting", deadline = tonumber(f[5]) }
    if FT.Officers.IsMe() then
        local _, why, rank = Advisor.Pick(id)
        e.why, e.rank = why, rank
        e.tank = Advisor.TankCall and Advisor.TankCall(id, rank)
    end
    Calls.list[#Calls.list + 1] = e
    Changed()
end)
Comm.On("K", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local id, who, how = tonumber(f[3]), f[4], f[5] ~= "" and f[5] or "officer"
    if not (id and who and who ~= "") then return end
    local by = FT.Roster.Short(sender)
    local e = Find(id)
    if not e then
        e = { id = id, kind = "GOLD", t = tonumber(f[2]) or time(), pick = who, status = "waiting" }
        Calls.list[#Calls.list + 1] = e
    end
    if e.status == "waiting" and Team.IsLead("raid") then Finish(e, who, how, by)
    else
        if e.status == "called" and e.who and e.who ~= who and Team.IsLead("raid") then
            Auto.Say(L["GHC: change of call."] .. " " .. (Auto.DecisionText(id, e.link, who, how) or ""))
        end
        e.status, e.who, e.how, e.by = "called", who, how, by
        if FT.LootLog then FT.LootLog.Note(e) end
        Changed()
    end
end)

function Calls.Scorecard()
    local s = FT.db.advStats
    local agree, changed = s.agree or 0, s.changed or 0
    return agree, agree + changed, s.notes or {}, s.recent or {}
end
