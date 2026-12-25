-- GHCLabs: the gold advisor, second version: its weights, its stat scores and its first ranking.
--   Upgrades from stats: every item's stats (the game's GetItemStats) scored with weights for the raider's spec,
--   so a brand-new raid item still gets "a 9% upgrade for Kragg, 2% for Shivv". The BiS list place and item
--   level back it up when stats can't be read.
--   Hard rules first: never someone it isn't an upgrade for, never someone under the attendance minimum.
--   (Update 21) What's left here is the stat side: who it's an upgrade for and by how much. Who rolls is the loot
--   rules' (Data/Extra4.lua).
--   (Update 20) The officers' calls that used to follow are gone: on master loot the advisor's shortlist goes on the
--   mug's roll card (Extra/Logic21.lua); on group loot the mug only advises.
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data
local Team, Lab, Loot, Auto = FT.Team, FT.Lab, FT.Loot, FT.Auto
local Advisor, Memory = FT.Advisor, FT.Memory

local function Me() return FT.Me() end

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
    local ts = math.max(FT.Time(), (cur and cur.ts or 0) + 1)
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

-- (Update 21) the loot score's weights (and their "SW" message) went with the score: one system, the roll (Data/Extra4.lua)

local catchMore = Team.CatchUpMore
function Team.CatchUpMore(name, theirStamp)
    if catchMore then catchMore(name, theirStamp) end
    local s = FT.db.shared.weights
    if s and s.ts > theirStamp then SendWeights("WHISPER", name) end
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
    -- (v1.11) bears: no block or parry; Dire Bear Form multiplies armour on gear, and Forever's Thick Hide turns
    -- defense into armour (Icy Veins, Method, conquestcapped: armour and stamina first, defense to 440, then agility).
    -- The Classic study had bears at 31% exact with the plain tank weights.
    bears = { ITEM_MOD_STAMINA_SHORT = 1, RESISTANCE0_NAME = 0.18, ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 1.4, ITEM_MOD_AGILITY_SHORT = 0.8, ITEM_MOD_DODGE_RATING_SHORT = 0.9, ITEM_MOD_STRENGTH_SHORT = 0.3, ITEM_MOD_HIT_RATING_SHORT = 0.4, ITEM_MOD_EXPERTISE_RATING_SHORT = 0.4 },
}
-- (v1.11) healers each their own (Forever stat priorities from Icy Veins, Method and Warcraft Tavern; healing power = 1).
-- Healing power and spell power on an item are both counted at 1; spell damage alone is worth nothing to a healer.
-- The Classic study had healers at 31% exact with one shared set; these are still blended 50/50 with what each spec's
-- own pre-raid BiS items carry (Advisor.Learned).
local HEALERS = {
    ["holy-priest"] = { mp5 = 1.1, spi = 0.65, int = 0.45, crit = 0.25, haste = 0.3 },
    ["discipline-priest"] = { mp5 = 1.0, spi = 0.5, int = 0.55, crit = 0.3, haste = 0.3 },
    ["restoration-druid"] = { mp5 = 0.9, spi = 0.55, int = 0.55, crit = 0.3, haste = 0.3 },
    ["holy-paladin"] = { mp5 = 0.9, spi = 0.1, int = 0.65, crit = 0.65, haste = 0.35 },
    ["restoration-shaman"] = { mp5 = 1.1, spi = 0.25, int = 0.55, crit = 0.55, haste = 0.35 },
}
for slug, h in pairs(HEALERS) do
    W[slug] = { ITEM_MOD_SPELL_HEALING_DONE_SHORT = 1, ITEM_MOD_SPELL_POWER_SHORT = 1, ITEM_MOD_MANA_REGENERATION_SHORT = h.mp5,
        ITEM_MOD_SPIRIT_SHORT = h.spi, ITEM_MOD_INTELLECT_SHORT = h.int, ITEM_MOD_CRIT_RATING_SHORT = h.crit, ITEM_MOD_CRIT_SPELL_RATING_SHORT = h.crit,
        ITEM_MOD_HASTE_RATING_SHORT = h.haste, ITEM_MOD_HASTE_SPELL_RATING_SHORT = h.haste, ITEM_MOD_STAMINA_SHORT = 0.05 }
end
Advisor.HEALER_WEIGHTS = HEALERS

local function Base(slug)
    local s = FT.PREP.specs[slug or ""]
    local tags = {}
    for _, t in ipairs(s and s[1] or {}) do tags[t] = true end
    if slug == "feral-tank-druid" then return W.bears end
    if tags.tanks then return W.tanks end
    if tags.healers then return W[slug or ""] or W.healers end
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
    -- (v1.11) bears survive on armour, not block and parry
    for k, v in pairs(slug == "feral-tank-druid" and W.bears or W.tanks) do w[k] = (w[k] or 0) + v * 0.5 end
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
function Advisor.ResetWeightsCache() blended = {}; statCache = {}; if FT.Factors and FT.Factors.ClearCredit then FT.Factors.ClearCredit() end end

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
-- The slot an item goes in (the ranking itself lives in Extra/Logic8.lua; this file's second version went in Update 20)
---------------------------------------------------------------------------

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

