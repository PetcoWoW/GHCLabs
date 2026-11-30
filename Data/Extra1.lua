-- GHCLabs: what each spec brings to a raid (the raid prep list), and which role list each spec starts on.
-- The consumables come from Wolf's pre-raid study ("WoW Forever pre-raid study - what raiders will need",
-- 26 Nov 2026): only the ones several guide sites agree on (confirmed), each with who uses it and how many a
-- raider goes through on a raid night. Resist gear and resist potions are set per raid by the officers in game.
local ADDON, FT = ...

local P = {}
FT.PREP = P
P.studied = "2026-11-26"

-- id, kind (flask / elixir / potion / food), who uses it (tags), how many for a raid night; best first
P.consumables = {
    { 13512, "flask", { "casters" }, 1 },                          -- Flask of Supreme Power
    { 13510, "flask", { "tanks", "melee" }, 1 },                   -- Flask of the Titans
    { 13511, "flask", { "healers" }, 1 },                          -- Flask of Distilled Wisdom
    { 13454, "elixir", { "casters" }, 2 },                         -- Greater Arcane Elixir
    { 13452, "elixir", { "agility", "hunters" }, 2 },              -- Elixir of the Mongoose
    { 250351, "elixir", { "strength" }, 2 },                       -- Forever's strength elixir
    { 250333, "elixir", { "healers" }, 2 },                        -- Forever's +40 healing elixir
    { 9264, "elixir", { "shadow" }, 2 },                           -- Elixir of Shadow Power
    { 250341, "elixir", { "healers" }, 1 },                        -- Forever's mana regen elixir
    { 250337, "elixir", { "casters", "healers" }, 2 },             -- Forever's intellect and crit elixir
    { 250329, "elixir", { "tanks" }, 1 },                          -- Forever's health and armor elixir
    { 250350, "elixir", { "rogueferal" }, 1 },                     -- Forever's strength and agility elixir
    { 246948, "elixir", { "melee" }, 1 },                          -- Forever's attack power elixir
    { 250328, "elixir", { "hunters" }, 1 },                        -- Forever's agility and intellect elixir
    { 13444, "potion", { "casters", "healers", "hunters" }, 4 },   -- Major Mana Potion
    { 250943, "potion", { "melee", "hunters" }, 2 },               -- Forever's +80 attack power potion
    { 250937, "potion", { "casters" }, 2 },                        -- Forever's +47 spell damage potion
    { 13446, "potion", { "everyone" }, 2 },                        -- Major Healing Potion
    { 250949, "potion", { "healers" }, 2 },                        -- Forever's +88 healing potion
    { 13442, "potion", { "warriors" }, 2 },                        -- Mighty Rage Potion
    { 13455, "potion", { "tanks" }, 1 },                           -- Greater Stoneshield Potion
    { 249870, "food", { "healers" }, 2 },                          -- +44 healing food
    { 20452, "food", { "strength" }, 2 },                          -- +20 strength food
    { 250072, "food", { "agility", "hunters" }, 2 },               -- +20 agility food
    { 13933, "food", { "casters" }, 2 },                           -- spell damage food
    { 250068, "food", { "tanks" }, 2 },                            -- +20 stamina food
}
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
function P.ForSpec(slug)
    if cache[slug] then return cache[slug] end
    local s = P.specs[slug]
    local tags = {}
    for _, t in ipairs(s and s[1] or {}) do tags[t] = true end
    tags.everyone = true
    local out, taken = {}, {}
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
    ony = "Onyxia: a fire fight. Bring 2 Greater Fire Protection Potions; tanks wear fire resistance. Keep the Drakefire Amulet in your bags.",
    bd = "Barrow Deeps: bring Nature and Shadow Protection Potions (not confirmed yet).",
    hyjal = "Hyjal Summit: your normal raid-night consumables.",
}
