-- GHCLabs (Update 15): the fit engine. Who an item is for, from the stats each spec's own gear carries.
--
-- Jay, Dec 10: weights come from the gear a spec's BiS lists and sims pick, never hand-taught; armour type is not a
-- rule (Resto Shamans wear cloth, warriors leather). How it works:
--   1. The data robot (tools/fit/build.py) runs this same file over every spec's BiS lists and WoWSims gear and
--      learns a profile: the share of that gear's stat budget in each stat, what it looks for in a weapon, how
--      often it wears each armour type. It writes the profiles to Extra/Spare15.lua (FT.FitData).
--   2. A drop: each spec's fit = how much of the item's stat budget that spec uses (stats its gear never carries
--      are wasted), with how closely the item matches its gear's shape breaking ties, and armour type only a
--      light tiebreak. More than 40% wasted: not for them.
--   3. Main users: the best fit in the raid (at least 50) and every spec within 85% of it. Nobody: Disenchant.
--   4. The loot score (upgrade, attendance, parses...) picks among the main users.
-- The only things written by hand are game facts: what each class can equip, which spell schools a spec casts,
-- that only tanks use block value, that crit and haste help every spell, that not being dodged helps every melee
-- attacker. Tested on a 40-man Naxxramas season (tools/fit/naxx.py) and last night's Barrow Deeps drops.
--
-- Pure Lua (no game calls) except Fit.Read, so the robot and the tests run the very same code.
local ADDON, FT = ...
FT = FT or {}
local Fit = {}
FT.Fit = Fit

-- budget per point of each stat (how much of an item's power it costs). Stamina and armour are on everything
-- and every spec takes them, so they say nothing about who an item is for: left out.
Fit.COST = {
    str = 1, agi = 1, int = 1, spi = 1, mp5 = 2.5, hp5 = 2.5, spellpen = 0.8,
    hit = 1, crit = 1, haste = 1, antidodge = 1, arpen = 0.14, spellhit = 8, spellcrit = 14,
    defense = 1, block = 1, blockvalue = 0.65, dodge = 1, parry = 1,
    ap = 0.5, rap = 0.4, feralap = 0.5,
    sp_arcane = 0.7, sp_fire = 0.7, sp_frost = 0.7, sp_holy = 0.7, sp_nature = 0.7, sp_shadow = 0.7,
}
Fit.USE, Fit.FLOOR, Fit.NEAR, Fit.WASTE = 0.08, 50, 0.85, 0.40
-- the stats crit/haste floors apply to (Forever: one shared rating; the Classic test passes its own)
Fit.CASTER_FLOOR = { "crit", "haste" }

-- game facts ----------------------------------------------------------------------------------------------------
-- weapon types (WoWSims numbering): 1 axe 2 dagger 3 fist 4 mace 5 held in off hand 6 polearm 7 shield 8 staff 9 sword
-- ranged: 1 bow 2 crossbow 3 gun 4 thrown 5 wand 6 idol 7 libram 8 totem. hand: 1 main 2 one 3 off 4 two
local AX, DG, FI, MA, OH, PO, SH, ST, SW = 1, 2, 3, 4, 5, 6, 7, 8, 9
Fit.WAND = 5
local function Set(...) local t = {} for _, v in ipairs({ ... }) do t[v] = true end return t end
Fit.CAN = {
    WARRIOR = { Set(AX, DG, FI, MA, OH, PO, SH, ST, SW), Set(1, 2, 3, 4), true },
    PALADIN = { Set(AX, MA, OH, PO, SH, SW), Set(7), true },
    HUNTER = { Set(AX, DG, FI, OH, PO, ST, SW), Set(1, 2, 3, 4), true },
    ROGUE = { Set(DG, FI, MA, OH, SW), Set(1, 2, 3, 4), false },
    PRIEST = { Set(DG, MA, OH, ST), Set(5), false },
    SHAMAN = { Set(AX, DG, FI, MA, OH, SH, ST), Set(8), true },
    MAGE = { Set(DG, OH, ST, SW), Set(5), false },
    WARLOCK = { Set(DG, OH, ST, SW), Set(5), false },
    DRUID = { Set(DG, FI, MA, OH, PO, ST), Set(6), true },
}
-- the heaviest armour each class can wear (1 cloth 2 leather 3 mail 4 plate)
Fit.WEAR = { WARRIOR = 4, PALADIN = 4, HUNTER = 3, SHAMAN = 3, ROGUE = 2, DRUID = 2, PRIEST = 1, MAGE = 1, WARLOCK = 1 }
-- the spell schools a spec's damage spells use (school spell damage counts as spell damage for them)
Fit.SCHOOLS = {
    ["balance-druid"] = Set("nature", "arcane"), ["arcane-mage"] = Set("arcane"), ["fire-mage"] = Set("fire"),
    ["frost-mage"] = Set("frost"), ["mage"] = Set("arcane", "fire", "frost"), ["shadow-priest"] = Set("shadow"),
    ["affliction-warlock"] = Set("shadow"), ["demonology-warlock"] = Set("shadow", "fire"),
    ["destruction-warlock"] = Set("shadow", "fire"), ["warlock"] = Set("shadow", "fire"),
    ["elemental-shaman"] = Set("nature", "fire", "frost"), ["enhancement-shaman"] = Set("nature", "fire", "frost"),
    ["protection-paladin"] = Set("holy"), ["retribution-paladin"] = Set("holy"), ["shockadin-paladin"] = Set("holy"),
}
local NOPARRY = Set("DRUID", "PRIEST", "MAGE", "WARLOCK", "HUNTER")
local TANK = { "defense", "dodge", "parry", "block", "blockvalue" }

-- an item's budget -------------------------------------------------------------------------------------------------
-- stats: { str = 14, int = 13, ap = 20, rap = 20, spelldmg = 27, healing = 27, dps = 53.1, ... } (raw amounts)
-- info: { slot = 1-14, armor = 1-4, weapon = 1-9, hand = 1-4, ranged = 1-8, ilvl = 65 }
function Fit.Budget(stats, info, cost)
    cost = cost or Fit.COST
    local b = {}
    local function Add(k, v) if v and v > 0 then b[k] = (b[k] or 0) + v end end
    for k, v in pairs(stats) do
        local c = cost[k]
        if c and k ~= "ap" and k ~= "rap" and type(v) == "number" then Add(k, v * c) end
    end
    -- '+X attack power' reaches melee and ranged alike; ranged-only on top of it
    local ap, rap = stats.ap or 0, stats.rap or 0
    Add("ap", ap * (cost.ap or 0.5))
    if rap > ap then Add("rap", (rap - ap) * (cost.rap or 0.4)) end
    -- a healing item (its small damage part comes free); otherwise flat spell power (damage and healing alike)
    local heal, dmg = stats.healing or 0, stats.spelldmg or 0
    if heal > dmg then Add("healing", heal * (cost.healing or 0.45))
    elseif dmg > 0 then Add("spelldmg", dmg * (cost.spelldmg or 0.86)) end
    -- weapon damage beyond what a caster's weapon of that level carries (wands don't count)
    info = info or {}
    local dps = stats.dps
    if dps and dps > 0 and info.ranged ~= Fit.WAND then
        local ilvl = info.ilvl or 60
        if info.slot == 14 then Add("wdps", dps * 0.6)
        elseif info.hand == 4 then Add("wdps", (dps - 0.78 * ilvl) * 1.0)
        else Add("wdps", (dps - 0.55 * ilvl) * 2.0) end
    end
    return b
end
local function Shares(b)
    local t = 0
    for _, v in pairs(b) do t = t + v end
    if t <= 0 then return nil end
    local s = {}
    for k, v in pairs(b) do s[k] = v / t end
    return s
end
Fit.Shares = Shares
local function Cos(a, b)
    local d, na, nb = 0, 0, 0
    for k, v in pairs(a) do d = d + v * (b[k] or 0); na = na + v * v end
    for _, v in pairs(b) do nb = nb + v * v end
    if na <= 0 or nb <= 0 then return 0 end
    return d / math.sqrt(na * nb)
end
Fit.Cos = Cos
local function Kind(info)
    if info.slot == 14 then return "ranged" end
    if info.slot == 13 and info.weapon ~= SH and info.weapon ~= OH then return "weapon" end
    return nil
end

-- what a spec does with an item --------------------------------------------------------------------------------------
local function IsTank(p)
    local t = 0
    for _, k in ipairs(TANK) do t = t + (p.stats[k] or 0) end
    return t >= 0.10
end
-- the item's budget as this spec sees it: their spell schools are spell damage to them; only tanks use a shield's
-- block value; a hunter's bow takes all attack power
local function ItemShares(stats, info, slug, p, cost)
    local b = Fit.Budget(stats, info, cost)
    if info.weapon == SH and not IsTank(p) then b.blockvalue = nil end
    if p.class == "HUNTER" and b.rap then b.ap = (b.ap or 0) + b.rap; b.rap = nil end
    local sh = Shares(b)
    if not sh then return nil end
    local schools = Fit.SCHOOLS[slug]
    if schools then
        for sc in pairs(schools) do
            local k = "sp_" .. sc
            if sh[k] then sh.spelldmg = (sh.spelldmg or 0) + sh[k]; sh[k] = nil end
        end
    end
    return sh
end
-- the spec's profile for this item: its whole gear, blended half and half with what it looks for in this kind of
-- weapon, plus the game facts
local function ProfileFor(p, info)
    local out = {}
    for k, v in pairs(p.stats) do out[k] = v end
    local kp = p.kinds and p.kinds[Kind(info) or ""]
    if kp then
        local all = {}
        for k in pairs(out) do all[k] = true end
        for k in pairs(kp) do all[k] = true end
        for k in pairs(all) do out[k] = 0.5 * (out[k] or 0) + 0.5 * (kp[k] or 0) end
    end
    if p.class == "HUNTER" and out.rap then out.ap = (out.ap or 0) + out.rap; out.rap = nil end
    if IsTank(p) then   -- every avoidance stat does the tank's one job, even ones pre-raid gear rarely offers
        for _, k in ipairs(TANK) do
            if not ((k == "parry" and NOPARRY[p.class]) or ((k == "block" or k == "blockvalue") and p.class == "DRUID")) then
                out[k] = math.max(out[k] or 0, 0.08)
            end
        end
    end
    if (out.healing or 0) >= 0.20 or (out.spelldmg or 0) >= 0.20 then   -- crit and haste help every heal and spell
        for _, k in ipairs(Fit.CASTER_FLOOR) do out[k] = math.max(out[k] or 0, 0.06) end
    end
    if p.class ~= "HUNTER" and (out.str or 0) + (out.agi or 0) >= 0.20 then   -- not being dodged helps every melee attacker
        out.antidodge = math.max(out.antidodge or 0, 0.06)
    end
    return out
end

function Fit.CanEquip(info, class)
    local c = Fit.CAN[class]
    if not c then return true end
    if info.slot == 13 and info.weapon then
        if not c[1][info.weapon] then return false end
        if info.hand == 4 and not c[3] and info.weapon ~= ST then return false end
    end
    if info.slot == 14 and info.ranged and not c[2][info.ranged] then return false end
    if info.armor and info.slot ~= 4 and info.armor > (Fit.WEAR[class] or 4) then return false end
    return true
end

-- fit 0-100 (how much of it they use, shape match, armour tiebreak) and wasted % ; fit 0 = can't or won't use it
function Fit.Score(stats, info, slug, profiles, cost)
    local p = profiles and profiles[slug]
    if not p then return nil, nil end
    if not Fit.CanEquip(info, p.class) then return 0, 100 end
    local sh = ItemShares(stats, info, slug, p, cost)
    if not sh then return 0, 100 end
    local prof = ProfileFor(p, info)
    local c = p.own and p.own > 0 and math.min(1, Cos(sh, prof) / p.own) or 0
    local waste = 0
    for k, v in pairs(sh) do waste = waste + v * (1 - math.min(1, (prof[k] or 0) / Fit.USE)) end
    local af = 1
    if info.armor and info.slot ~= 4 and p.armor and next(p.armor) then
        local top = 0
        for _, v in pairs(p.armor) do top = math.max(top, v) end
        af = 0.85 + 0.15 * (p.armor[info.armor] or 0) / top
    end
    return math.floor(100 * (1 - waste) * (0.5 + 0.5 * c) * af + 0.5), math.floor(100 * waste + 0.5)
end

-- main users among these specs (all profiled specs when nil): list of { slug, fit } best first, and every spec's
-- { slug, fit, waste } for the Why. Empty main list: nobody it's for (Disenchant).
function Fit.Mains(stats, info, specs, profiles, cost)
    local all = {}
    if not specs then specs = {} for s in pairs(profiles) do specs[#specs + 1] = s end end
    for _, s in ipairs(specs) do
        local f, w = Fit.Score(stats, info, s, profiles, cost)
        if f then all[#all + 1] = { s, (w <= 100 * Fit.WASTE) and f or 0, w, f } end
    end
    table.sort(all, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    local mains = {}
    local best = all[1] and all[1][2] or 0
    if best >= Fit.FLOOR then
        for _, x in ipairs(all) do if x[2] >= best * Fit.NEAR then mains[#mains + 1] = { x[1], x[2] } end end
    end
    return mains, all
end

-- how much of an item's whole budget this spec can use (the Naxx season test sizes upgrades with it)
function Fit.Value(stats, info, slug, profiles, cost)
    local p = profiles and profiles[slug]
    if not (p and Fit.CanEquip(info, p.class)) then return 0 end
    if info.armor and info.slot ~= 4 and info.armor > (Fit.WEAR[p.class] or 4) then return 0 end
    local b = Fit.Budget(stats, info, cost)
    local total = 0
    for _, v in pairs(b) do total = total + v end
    local sh = ItemShares(stats, info, slug, p, cost)
    if not sh then return 0 end
    local prof, used = ProfileFor(p, info), 0
    for k, v in pairs(sh) do used = used + v * math.min(1, (prof[k] or 0) / Fit.USE) end
    return total * used
end

-- learning (run by the robot and the tests) ------------------------------------------------------------------------
-- gear[slug] = { { stats, info, weight }, ... }; class[slug] = "DRUID". Returns profiles[slug] =
-- { class, stats = shares, armor = { [1-4] = share }, kinds = { weapon = shares, ranged = shares }, own = cosine }
function Fit.Learn(gear, class, cost)
    local P = {}
    for slug, list in pairs(gear) do
        local prof, arm, kinds, tw, ta = {}, {}, {}, 0, 0
        for _, g in ipairs(list) do
            local st, info, w = g[1], g[2], g[3] or 1
            local sh = Shares(Fit.Budget(st, info, cost))
            if sh then
                for k, v in pairs(sh) do prof[k] = (prof[k] or 0) + v * w end
                tw = tw + w
                local kd = Kind(info)
                if kd then
                    kinds[kd] = kinds[kd] or {}
                    for k, v in pairs(sh) do kinds[kd][k] = (kinds[kd][k] or 0) + v * w end
                end
            end
            if info.armor and info.slot ~= 4 then arm[info.armor] = (arm[info.armor] or 0) + w; ta = ta + w end
        end
        local function Norm(t)
            local s = 0
            for _, v in pairs(t) do s = s + v end
            local o = {}
            for k, v in pairs(t) do o[k] = s > 0 and v / s or 0 end
            return o
        end
        local p = { class = class[slug], stats = Norm(prof), armor = Norm(arm), kinds = {} }
        for kd, t in pairs(kinds) do p.kinds[kd] = Norm(t) end
        P[slug] = p
    end
    -- the yardstick: how well a spec's own gear matches its own profile
    for slug, list in pairs(gear) do
        local p, sum, n = P[slug], 0, 0
        for _, g in ipairs(list) do
            local sh = ItemShares(g[1], g[2], slug, p, cost)
            if sh then sum = sum + (g[3] or 1) * Cos(sh, ProfileFor(p, g[2])); n = n + (g[3] or 1) end
        end
        p.own = n > 0 and sum / n or 1
    end
    return P
end

-- in game ------------------------------------------------------------------------------------------------------------
local KEYS = {
    ITEM_MOD_STRENGTH_SHORT = "str", ITEM_MOD_AGILITY_SHORT = "agi", ITEM_MOD_INTELLECT_SHORT = "int",
    ITEM_MOD_SPIRIT_SHORT = "spi", ITEM_MOD_MANA_REGENERATION_SHORT = "mp5", ITEM_MOD_HEALTH_REGEN_SHORT = "hp5",
    ITEM_MOD_HIT_RATING_SHORT = "hit", ITEM_MOD_HIT_MELEE_RATING_SHORT = "hit", ITEM_MOD_HIT_RANGED_RATING_SHORT = "hit",
    ITEM_MOD_HIT_SPELL_RATING_SHORT = "hit", ITEM_MOD_CRIT_RATING_SHORT = "crit", ITEM_MOD_CRIT_MELEE_RATING_SHORT = "crit",
    ITEM_MOD_CRIT_RANGED_RATING_SHORT = "crit", ITEM_MOD_CRIT_SPELL_RATING_SHORT = "crit", ITEM_MOD_HASTE_RATING_SHORT = "haste",
    ITEM_MOD_HASTE_MELEE_RATING_SHORT = "haste", ITEM_MOD_HASTE_SPELL_RATING_SHORT = "haste",
    ITEM_MOD_EXPERTISE_RATING_SHORT = "antidodge", ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT = "arpen",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "defense", ITEM_MOD_DODGE_RATING_SHORT = "dodge", ITEM_MOD_PARRY_RATING_SHORT = "parry",
    ITEM_MOD_BLOCK_RATING_SHORT = "block", ITEM_MOD_BLOCK_VALUE_SHORT = "blockvalue",
    ITEM_MOD_ATTACK_POWER_SHORT = "ap", ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rap", ITEM_MOD_FERAL_ATTACK_POWER_SHORT = "feralap",
    ITEM_MOD_SPELL_PENETRATION_SHORT = "spellpen", ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "dps",
}
-- the game's item class/subclass to the engine's words
local EQUIP = {
    INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CLOAK = 4, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5,
    INVTYPE_WRIST = 6, INVTYPE_HAND = 7, INVTYPE_WAIST = 8, INVTYPE_LEGS = 9, INVTYPE_FEET = 10, INVTYPE_FINGER = 11,
    INVTYPE_TRINKET = 12, INVTYPE_WEAPON = 13, INVTYPE_2HWEAPON = 13, INVTYPE_WEAPONMAINHAND = 13, INVTYPE_WEAPONOFFHAND = 13,
    INVTYPE_SHIELD = 13, INVTYPE_HOLDABLE = 13, INVTYPE_RANGED = 14, INVTYPE_RANGEDRIGHT = 14, INVTYPE_THROWN = 14, INVTYPE_RELIC = 14,
}
local HAND = { INVTYPE_WEAPONMAINHAND = 1, INVTYPE_WEAPON = 2, INVTYPE_WEAPONOFFHAND = 3, INVTYPE_SHIELD = 3, INVTYPE_HOLDABLE = 3, INVTYPE_2HWEAPON = 4 }
local WEAPON_SUB = { [0] = AX, [1] = AX, [4] = MA, [5] = MA, [6] = PO, [7] = SW, [8] = SW, [10] = ST, [13] = FI, [15] = DG }
local RANGED_SUB = { [2] = 1, [18] = 2, [3] = 3, [16] = 4, [19] = 5 }
local RELIC_SUB = { [8] = 6, [7] = 7, [9] = 8 }
-- a stat table from GetItemStats (or the raid item log's copy) and GetItemInfoInstant's equip slot, class, subclass
function Fit.FromGame(st, equip, classID, subID, ilvl)
    local stats = {}
    for k, v in pairs(st or {}) do
        local key = KEYS[k]
        if key and tonumber(v) then stats[key] = (stats[key] or 0) + tonumber(v) end
    end
    local sp = tonumber(st and st.ITEM_MOD_SPELL_POWER_SHORT) or 0
    local dmg = tonumber(st and st.ITEM_MOD_SPELL_DAMAGE_DONE_SHORT) or 0
    local heal = tonumber(st and st.ITEM_MOD_SPELL_HEALING_DONE_SHORT) or 0
    if sp + dmg + heal > 0 then stats.spelldmg = sp + dmg; stats.healing = sp + math.max(heal, dmg) end
    local info = { slot = EQUIP[equip or ""], hand = HAND[equip or ""], ilvl = ilvl }
    if classID == 4 then
        if subID == 6 then info.weapon = SH
        elseif RELIC_SUB[subID or -1] then info.ranged = RELIC_SUB[subID]
        elseif subID and subID >= 1 and subID <= 4 and equip ~= "INVTYPE_CLOAK" then info.armor = subID end
        if equip == "INVTYPE_HOLDABLE" then info.weapon = OH end
    elseif classID == 2 then
        if RANGED_SUB[subID or -1] then info.ranged = RANGED_SUB[subID] else info.weapon = WEAPON_SUB[subID or -1] end
    end
    if not info.slot then return nil end
    return stats, info
end
-- the item's stats and info from the game (nil while it isn't cached yet)
function Fit.Read(id)
    local gs = (C_Item and C_Item.GetItemStats) or GetItemStats
    local ok, st = pcall(gs or function() end, "item:" .. tostring(id))
    if not (ok and type(st) == "table" and next(st)) then
        local log = FT.db and FT.db.itemBook and FT.db.itemBook.items and FT.db.itemBook.items[id]   -- the raid item log kept them
        st = log and log.stats
    end
    if not st then return nil end
    local gi = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local ok2, _, _, _, equip, _, classID, subID = pcall(gi or function() end, id)
    if not ok2 then return nil end
    local ilvl
    local gd = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
    if gd then local ok3, l = pcall(gd, id); ilvl = ok3 and l or nil end
    return Fit.FromGame(st, equip, classID, subID, ilvl)
end
-- main users among these specs for an item id; nil when the item can't be read or there are no profiles
-- (the loot window can rank a drop many times: the answer is kept per item and raid, until the profiles change)
local cache, cacheData = {}, nil
function Fit.Call(id, specs)
    local data = FT.FitData
    if not (data and data.profiles) then return nil end
    if cacheData ~= data then cache, cacheData = {}, data end
    local key = tostring(id) .. "|" .. table.concat(specs or {}, ",")
    local hit = cache[key]
    if hit then return hit[1], hit[2] end
    local stats, info = Fit.Read(id)
    if not stats then return nil end
    local mains, all = Fit.Mains(stats, info, specs, data.profiles)
    cache[key] = { mains, all }
    return mains, all
end
return Fit
