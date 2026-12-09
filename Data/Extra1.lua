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
    [8410] = { "str" },             -- R.O.I.D.S.
    [13452] = { "agi", "crit" },    -- Elixir of the Mongoose
    [9187] = { "agi" },             -- Elixir of Greater Agility
    [250328] = { "agi", "int" },    -- Elixir of Cunning (25 Agility, 25 Intellect: WoWSims' item database)
    [8412] = { "agi" },             -- Ground Scorpok Assay
    [250337] = { "int", "crit" },   -- Elixir of the Owl
    [250338] = { "spi", "crit" },   -- Elixir of Sages
    [250348] = { "spi", "crit" },   -- Elixir of the Whale
    [12460] = { "ap" },             -- Juju Might
    [12820] = { "ap" },             -- Winterfall Firewater
    [246948] = { "ap" },            -- Distilled Firewater
    [13454] = { "sp" },             -- Greater Arcane Elixir
    [250333] = { "heal" },          -- Greater Cleric's Elixir
    [9179] = { "int" },             -- Elixir of Greater Intellect
    [8423] = { "int" },             -- Cerebral Cortex Compound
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
-- roles that need a flask at the pull (everyone else: optional, counts the same either way)
P.flaskRoles = { tank = true, healer = true }

-- how many of each kind make one spec's list
P.perKind = { flask = 1, elixir = 2, potion = 2, food = 1 }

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

-- one spec's consumables: { { id, need }, ... } (flask, elixirs, potions, food), best first
local cache = {}
-- (Update 9) WoWSims' consumables for the spec, when it has them (Extra/Spare12.lua): its flask (tanks and healers),
-- its first two elixirs that don't share a stat, its food and its potion
local function FromWowSims(slug, s)
    local ws = FT.WowSims and FT.WowSims.Consumes(slug)
    if not ws then return nil end
    local out = {}
    if P.flaskRoles[s and s[2] or ""] and ws.flask[1] then out[#out + 1] = { id = ws.flask[1], need = 1, kind = "flask" } end
    local used, n = {}, 0
    for _, id in ipairs(ws.elixir) do
        local st = P.elixirs[id]
        local clash = false
        for _, x in ipairs(st or {}) do if used[x] then clash = true end end
        if st and not clash and n < P.perKind.elixir then
            for _, x in ipairs(st) do used[x] = true end
            n = n + 1
            out[#out + 1] = { id = id, need = 2, kind = "elixir", from = "WoWSims" }
        end
    end
    local pots = 0
    for _, id in ipairs(ws.potion) do
        if pots < P.perKind.potion then pots = pots + 1; out[#out + 1] = { id = id, need = 4, kind = "potion", from = "WoWSims" } end
    end
    if ws.food[1] then out[#out + 1] = { id = ws.food[1], need = 2, kind = "food", from = "WoWSims" } end
    return #out > 0 and out or nil
end

function P.ForSpec(slug)
    if cache[slug] then return cache[slug] end
    local s = P.specs[slug]
    local ws = FromWowSims(slug, s)
    if ws then cache[slug] = ws return ws end
    local tags = {}
    for _, t in ipairs(s and s[1] or {}) do tags[t] = true end
    tags.everyone = true
    local out, taken = {}, {}
    if not P.flaskRoles[s and s[2] or ""] then taken.flask = P.perKind.flask end
    for _, c in ipairs(P.consumables) do
        local fits = false
        for _, t in ipairs(c[3]) do if tags[t] then fits = true end end
        if fits and (taken[c[2]] or 0) < P.perKind[c[2]] then
            taken[c[2]] = (taken[c[2]] or 0) + 1
            out[#out + 1] = { id = c[1], need = c[4], kind = c[2] }
        end
    end
    cache[slug] = out
    return out
end

-- each raid's prep note (from the advisor knowledge base, Nov 29 2026): one plain line on the prep list
P.notes = {
    ony = "Onyxia: bring 2 Greater Fire Protection Potions. A reminder, not points.",
    bd = "Barrow Deeps: your normal raid-night consumables.",
    hyjal = "Hyjal Summit: your normal raid-night consumables.",
}
