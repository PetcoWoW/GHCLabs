-- GHCLabs: what each spec brings to a raid (the raid prep list), and which role list each spec starts on.
-- The consumables come from Wolf's pre-raid study ("WoW Forever pre-raid study - what raiders will need",
-- 26 Nov 2026): only the ones several guide sites agree on (confirmed), each with who uses it and how many a
-- raider goes through on a raid night. Resist gear and resist potions are set per raid by the officers in game.
local ADDON, FT = ...

local P = {}
FT.PREP = P
P.studied = "2026-11-26"

-- id, kind (flask / elixir / potion / food), who uses it (tags), how many for a raid night; best first
-- (Update 6) the bag list follows Wowhead's Forever guides (Dec 9 2026): flasks only for tanks and healers (the
-- others' flask is optional and counts the same either way), Juju Power and Juju Might for physical specs.
P.consumables = {
    { 13510, "flask", { "tanks" }, 1 },                            -- Flask of the Titans
    { 13511, "flask", { "healers" }, 1 },                          -- Flask of Distilled Wisdom
    { 13454, "elixir", { "casters" }, 2 },                         -- Greater Arcane Elixir
    { 9264, "elixir", { "shadow" }, 2 },                           -- Elixir of Shadow Power
    { 250337, "elixir", { "casters" }, 2 },                        -- Elixir of the Owl
    { 250329, "elixir", { "tanks" }, 2 },                          -- Elixir of the Phalanx
    { 12451, "elixir", { "strength", "tanks", "rogueferal" }, 2 }, -- Juju Power
    { 13452, "elixir", { "agility", "hunters", "strength" }, 2 },  -- Elixir of the Mongoose
    { 12460, "elixir", { "hunters" }, 2 },                         -- Juju Might
    { 250333, "elixir", { "healers" }, 2 },                        -- Greater Cleric's Elixir
    { 250341, "elixir", { "healers" }, 2 },                        -- Greater Mageblood Elixir
    { 13444, "potion", { "casters", "healers", "hunters" }, 4 },   -- Major Mana Potion
    { 250943, "potion", { "melee", "hunters" }, 2 },               -- Forever's +80 attack power potion
    { 250937, "potion", { "casters" }, 2 },                        -- Forever's +47 spell damage potion
    { 13446, "potion", { "everyone" }, 2 },                        -- Major Healing Potion
    { 250949, "potion", { "healers" }, 2 },                        -- Forever's +88 healing potion
    { 13442, "potion", { "warriors" }, 2 },                        -- Mighty Rage Potion
    { 13455, "potion", { "tanks" }, 1 },                           -- Greater Stoneshield Potion
    { 249870, "food", { "healers" }, 2 },                          -- Sage's Tea
    { 20452, "food", { "strength" }, 2 },                          -- Smoked Desert Dumplings
    { 250072, "food", { "agility", "hunters" }, 2 },               -- +20 agility food
    { 13933, "food", { "casters" }, 2 },                           -- Lobster Stew
    { 250081, "food", { "tanks" }, 2 },                            -- Clam Linguine
}

-- (Update 6) every raid elixir that counts at the boss pull, and the stats it gives. Elixirs giving the same stat
-- don't stack in Forever (only one 2% crit counts either), so two only count as two when they share no stat.
-- From Wowhead's "Consumables for Raiding Overview" (Forever, Dec 9 2026). The lower ranks don't count.
P.elixirs = {
    [12451] = { "str" },            -- Juju Power
    [9206] = { "str" },             -- Elixir of Greater Strength
    [250351] = { "str", "crit" },   -- Elixir of the Grizzly
    [13452] = { "agi", "crit" },    -- Elixir of the Mongoose
    [9187] = { "agi" },             -- Elixir of Greater Agility
    [250328] = { "agi", "int" },    -- Elixir of Cunning (25 Agility, 25 Intellect: WoWSims' item database)
    [250337] = { "int", "crit" },   -- Elixir of the Owl
    [250338] = { "spi", "crit" },   -- Elixir of Sages
    [250348] = { "spi", "crit" },   -- Elixir of the Whale
    [12460] = { "ap" },             -- Juju Might
    [12820] = { "ap" },             -- Winterfall Firewater
    [246948] = { "ap" },            -- Distilled Firewater
    [13454] = { "sp" },             -- Greater Arcane Elixir
    [250333] = { "heal" },          -- Greater Cleric's Elixir
    [9179] = { "int" },             -- Elixir of Greater Intellect
    [250347] = { "spi" },           -- Elixir of Greater Spirit
    [250329] = { "hp", "armor" },   -- Elixir of the Phalanx
    [250335] = { "hp" },            -- Elixir of Greater Fortitude
    [13445] = { "armor" },          -- Elixir of Greater Defense
    [250341] = { "mp5" },           -- Greater Mageblood Elixir
    [20007] = { "mp5" },            -- Mageblood Elixir
    [9264] = { "shadow" },          -- Elixir of Shadow Power
    [250343] = { "nature" },        -- Elixir of Nature Power
    [6373] = { "fire" },            -- Elixir of Fire Power
    [21546] = { "holy" },           -- Elixir of Holy Power
    [17708] = { "frost" },          -- Elixir of Frost Power
    [9088] = { "gift" },            -- Gift of Arthas
}
-- the stats that help each role (so a cheap pair that does nothing for you doesn't tick the box)
P.elixirStats = {
    phys = { str = true, agi = true, crit = true, ap = true, hp = true, armor = true },
    tank = { str = true, agi = true, crit = true, ap = true, hp = true, armor = true, gift = true },
    caster = { sp = true, shadow = true, nature = true, fire = true, frost = true, holy = true, crit = true, mp5 = true, int = true, hp = true },
    healer = { heal = true, mp5 = true, crit = true, int = true, spi = true, hp = true },
}
-- hybrids that use mana or spell power in a physical or tank role (Wowhead's Ret, Enhancement, Prot Paladin lists)
P.elixirClassStats = {
    PALADIN = { mp5 = true, sp = true, holy = true, int = true },
    SHAMAN = { mp5 = true, sp = true, nature = true, int = true },
    HUNTER = { mp5 = true, int = true },
    DRUID = { mp5 = true },
}
-- (Update 14) the Blasted Lands buffs: a category of their own in Forever (Wowhead's stacking guide), so they sit
-- beside the elixirs, one at a time. One is required (Jay, Dec 9): the spec's WoWSims pick, else by role
P.blasted = { [8412] = "agi", [8410] = "str", [8423] = "int", [8411] = "sta", [8424] = "spi" }
-- (Update 19) healers: Gizzard Gum (Wowhead's Resto Shaman and Resto Druid guides: the better one; Cerebral Cortex
-- Compound is the cheaper backup)
P.blastedByRole = { caster = 8423, healer = 8424, tank = 8411, phys = 8410 }
-- (Update 14) a weapon stone or oil is required too (cheap, Jay): the spec's WoWSims pick (poisons aside), else by
-- role; a spec WoWSims gives none and its role has none (feral tanks) isn't asked
P.imbueByRole = { caster = 20750, healer = 20747 }
P.poisons = { [8928] = true, [8985] = true, [8927] = true, [8926] = true, [8984] = true, [20844] = true }
-- every weapon stone and oil worth counting in the bags (any of them on the main hand counts at the pull)
P.imbues = { 12404, 12643, 3241, 20749, 20750, 20748, 20747, 20745, 20746, 3824, 3829, 13701, 277502 }
-- (Update 15) Jay, Dec 11: everyone brings one of each, the spec's own pick (its WoWSims settings): a flask (tanks:
-- Flask of the Titans), a Blasted Lands buff, an elixir, food and a weapon stone or oil. One is the minimum; more
-- never adds points. How many of each make the list (change a number here to ask for more):
P.need = { flask = 1, elixir = 1, food = 10, blasted = 1, imbue = 1 }
-- (Update 19, Jay Dec 15: "4 hour runs", one raid a night) how many the bag list asks for scales with the raid's
-- length (Officer's raid times, 4 hours by default): enough of each to last the whole night, by how long one lasts
-- (Wowhead's Forever tooltips): a flask 2 hours, an elixir 1 hour (30-minute elixirs went to 1 hour), a stone or
-- oil 30 minutes. Food stays 10. A Blasted Lands buff is one per raid (it means a trip back to the Blasted Lands).
-- P.need above is what has to be on you at a pull (one of each); this is what to bring.
P.lasts = { flask = 120, elixir = 60, imbue = 30 }
function P.Need(kind, hours)
    hours = hours or (FT.Share and FT.Share.RaidHours and FT.Share.RaidHours()) or 4
    local mins = P.lasts[kind]
    if mins then return math.max(P.need[kind] or 1, math.ceil(hours * 60 / mins)) end
    return P.need[kind] or 1
end
-- every role needs a flask at the pull now
P.flaskRoles = { tank = true, healer = true, caster = true, phys = true }
-- a spec whose WoWSims settings have no flask: its role's (phys: Forever's Natural Aggression, crit in Hyjal)
P.flaskByRole = { tank = 13510, healer = 13511, caster = 13512, phys = 274274 }
-- (Update 15) picks nobody sells (no listing on any of Wolf's 12 auction houses, Dec 11): the closest variant that
-- is sold (Jay: "just find the next best thing"). The Blasted Lands buffs are quest rewards: their parts are sold.
P.offMarket = {
    [250066] = 250067,  -- Soaring Pamplona -> Bat Hachee (both +20 Intellect)
    [20749] = 20750,    -- Brilliant Wizard Oil -> Wizard Oil
    [20748] = 20747,    -- Brilliant Mana Oil -> Lesser Mana Oil
}
function P.Buyable(id) return id and P.offMarket[id] or id end
-- (Update 19, Jay Dec 15) ranged hunters bring Lesser Mana Oil too (WoWSims' pick and Wowhead's: mana, on any weapon)
P.noImbue = {}

-- (Update 19) the checked picks (Jay, Dec 15). WoWSims lists every elixir its sim stacks, in no order, so its first
-- isn't the best one to ask for; these were checked spec by spec against WoWSims and Wowhead's Forever guides
-- (tools/prep/check.py reports any spec where they disagree later). A spec not here keeps WoWSims' first pick.
P.picks = {
    ["holy-priest"] = { elixir = 250333 },          -- Greater Cleric's Elixir (was Elixir of the Grizzly: Strength)
    ["discipline-priest"] = { elixir = 250333 },    -- Greater Cleric's Elixir
    ["enhancement-shaman"] = { elixir = 13452 },    -- Elixir of the Mongoose (was Greater Mageblood Elixir)
    ["feral-tank-druid"] = { elixir = 13452 },      -- Elixir of the Mongoose (was Gift of Arthas)
    ["restoration-druid"] = { food = 249870 },      -- Sage's Tea (was Bat Hachee)
    ["holy-paladin"] = { food = 249870 },           -- Sage's Tea
    ["protection-warrior"] = { blasted = 8411 },    -- Lung Juice Cocktail (was R.O.I.D.S.), like the other tanks
}

-- (Update 19) a stone goes by the weapon (Wowhead: sharpening stones for blades, weightstones for maces and staves).
-- The list shows the spec's pick; your own list shows the one for the weapon in your main hand.
P.stones = { [12643] = true, [12404] = true }
local BLUNT = { [4] = true, [5] = true, [10] = true }                         -- one- and two-handed maces, staves
local BLADE = { [0] = true, [1] = true, [6] = true, [7] = true, [8] = true, [15] = true }  -- axes, polearms, swords, daggers
function P.StoneFor(id, weaponSubclass)
    if not P.stones[id] or not weaponSubclass then return id end
    if BLUNT[weaponSubclass] then return 12643 end
    if BLADE[weaponSubclass] then return 12404 end
    return id
end

-- how many of each kind make one spec's list (the old table list, used where WoWSims has nothing)
P.perKind = { flask = 1, elixir = 1, potion = 2, food = 1 }

-- the protection potion for each school, added when officers set a resistance for a raid
P.protection = { fire = 13457, nature = 13458, shadow = 13459, frost = 13456, arcane = 13461 }
P.schools = { "fire", "nature", "frost", "shadow", "arcane" }
-- UnitResistance's index for each school
P.schoolIndex = { fire = 2, nature = 3, frost = 4, shadow = 5, arcane = 6 }

-- each BiS spec (Data/BiS.lua): who it is for the list above, and the role list it starts on
P.specs = {
    ["balance-druid"] = { { "casters" }, "caster" },
    ["feral-tank-druid"] = { { "tanks" }, "tank" },
    ["feral-dps-druid"] = { { "agility", "melee", "rogueferal" }, "phys" },
    ["restoration-druid"] = { { "healers" }, "healer" },
    ["beast-mastery-hunter"] = { { "hunters" }, "phys" },
    ["marksmanship-hunter"] = { { "hunters" }, "phys" },
    ["survival-hunter"] = { { "hunters" }, "phys" },
    ["survival-melee-hunter"] = { { "hunters", "agility", "melee" }, "phys" },
    ["arcane-mage"] = { { "casters" }, "caster" },
    ["fire-mage"] = { { "casters" }, "caster" },
    ["frost-mage"] = { { "casters" }, "caster" },
    ["holy-paladin"] = { { "healers" }, "healer" },
    ["protection-paladin"] = { { "tanks" }, "tank" },
    ["retribution-paladin"] = { { "strength", "melee" }, "phys" },
    ["shockadin-paladin"] = { { "casters" }, "caster" },
    ["discipline-priest"] = { { "healers" }, "healer" },
    ["holy-priest"] = { { "healers" }, "healer" },
    ["shadow-priest"] = { { "casters", "shadow" }, "caster" },
    ["assassination-rogue"] = { { "agility", "melee", "rogueferal" }, "phys" },
    ["combat-rogue"] = { { "agility", "melee", "rogueferal" }, "phys" },
    ["subtlety-rogue"] = { { "agility", "melee", "rogueferal" }, "phys" },
    ["elemental-shaman"] = { { "casters" }, "caster" },
    ["enhancement-shaman"] = { { "strength", "melee" }, "phys" },
    ["restoration-shaman"] = { { "healers" }, "healer" },
    ["affliction-warlock"] = { { "casters", "shadow" }, "caster" },
    ["demonology-warlock"] = { { "casters", "shadow" }, "caster" },
    ["destruction-warlock"] = { { "casters", "shadow" }, "caster" },
    ["arms-warrior"] = { { "strength", "melee", "warriors" }, "phys" },
    ["fury-warrior"] = { { "strength", "melee", "warriors" }, "phys" },
    ["protection-warrior"] = { { "tanks", "warriors" }, "tank" },
}
-- a raider who hasn't picked a spec yet: the class's most common raid spec
P.classSpec = {
    WARRIOR = "fury-warrior", ROGUE = "combat-rogue", HUNTER = "marksmanship-hunter", MAGE = "frost-mage",
    WARLOCK = "destruction-warlock", PRIEST = "holy-priest", DRUID = "restoration-druid", SHAMAN = "restoration-shaman",
    PALADIN = "holy-paladin",
}

-- one spec's consumables: { { id, need, kind }, ... }: flask, elixir, food, Blasted Lands buff, stone or oil
local cache = {}

-- the old table's first pick of a kind for the spec (its tags), for what WoWSims leaves out
local function Legacy(kind, s)
    local tags = { everyone = true }
    for _, t in ipairs(s and s[1] or {}) do tags[t] = true end
    for _, c in ipairs(P.consumables) do
        if c[2] == kind then
            for _, t in ipairs(c[3]) do if tags[t] then return c[1] end end
        end
    end
end

-- (Update 15) the spec's flask: tanks Flask of the Titans (Jay), else WoWSims' pick, else the role's
function P.FlaskFor(slug)
    local s = P.specs[slug or ""]
    local role = s and s[2] or "phys"
    if role == "tank" then return P.flaskByRole.tank end   -- Titans for every tank (Jay, Dec 15: "for now")
    local ws = FT.WowSims and FT.WowSims.Consumes(slug)
    return ws and ws.flask[1] or P.flaskByRole[role]
end

-- (Update 14) the spec's Blasted Lands buff and weapon stone or oil
function P.BlastedFor(slug)
    local pick = P.picks[slug or ""]
    if pick and pick.blasted then return pick.blasted end
    local s0 = P.specs[slug or ""]
    -- healers: Gizzard Gum over WoWSims' extras (it doesn't sim Spirit's worth)
    if s0 and s0[2] == "healer" then return P.blastedByRole.healer end
    local c = FT.WowSims and FT.WowSims.Spec(slug) and FT.WowSims.Spec(slug).consumes
    for _, id in ipairs(c and c.extra or {}) do if P.blasted[id] then return id end end
    local s = P.specs[slug or ""]
    return P.blastedByRole[s and s[2] or "phys"]
end
function P.ImbueFor(slug)
    if P.noImbue[slug or ""] then return nil end
    local c = FT.WowSims and FT.WowSims.Spec(slug) and FT.WowSims.Spec(slug).consumes
    if c then
        for _, id in ipairs(c.imbue or {}) do if not P.poisons[id] then return P.Buyable(id) end end
    end
    local s = P.specs[slug or ""]
    return P.imbueByRole[s and s[2] or "phys"]
end

function P.ForSpec(slug)
    -- (Update 19) the list depends on the raid's length too
    local hours = (FT.Share and FT.Share.RaidHours and FT.Share.RaidHours()) or 4
    local ck = (slug or "") .. "@" .. hours
    if cache[ck] then return cache[ck] end
    local s = P.specs[slug]
    local ws = FT.WowSims and FT.WowSims.Consumes(slug)
    local out = {}
    local function Add(id, kind, from) if id then out[#out + 1] = { id = P.Buyable(id), need = P.Need(kind, hours), kind = kind, from = from } end end
    Add(P.FlaskFor(slug), "flask")
    -- the first elixir on the spec's WoWSims list the addon knows (its best: WoWSims lists them best first)
    local pick = P.picks[slug] or {}
    local el = pick.elixir
    if not el then for _, id in ipairs(ws and ws.elixir or {}) do if P.elixirs[id] then el = id break end end end
    Add(el or Legacy("elixir", s), "elixir", pick.elixir and "checked" or el and "WoWSims" or nil)
    local food = pick.food or (ws and ws.food[1])
    Add(food or Legacy("food", s), "food", pick.food and "checked" or food and "WoWSims" or nil)
    Add(P.BlastedFor(slug), "blasted")
    Add(P.ImbueFor(slug), "imbue")
    cache[ck] = out
    return out
end

-- each raid's prep note (from the advisor knowledge base, Nov 29 2026): one plain line on the prep list
P.notes = {
    bd = "Barrow Deeps: your normal raid-night consumables.",
    hyjal = "Hyjal Summit: your normal raid-night consumables.",
}
