-- GHCLabs: the sample book. Every raider, roll and list here is made up, so the screens have something
-- real-looking to show. Forever's raid loot is hidden until it drops, so real pre-raid BiS items stand in for it
-- (their BiS tags show); the Barrow Deeps bosses are the announced ones.
local ADDON, FT = ...
local L = FT.L

local D = {}
FT.Data = D

-- who "you" are in the raider view
D.me = "Vexx"

-- the role groups: each has its own gold list. Hybrid specs (Survival, Enhancement) sit where they play.
D.roles = {
    { key = "tank", name = L["Tank"] },
    { key = "phys", name = L["Physical DPS"], note = L["Melee and hunters. Survival and Enhancement play here."] },
    { key = "caster", name = L["Caster DPS"] },
    { key = "healer", name = L["Healer"] },
}
D.roleName = {}
for _, r in ipairs(D.roles) do D.roleName[r.key] = r.name end

---------------------------------------------------------------------------
-- The core raiders. gold = gold-list items they already have, wherever they came from (the addon finds them in
-- each raider's own gear and bags). last = their last item and how many days ago. att = raids attended of the 8 so far.
---------------------------------------------------------------------------
D.players = {
    Brakk = { class = "WARRIOR", spec = "Protection", slug = "protection-warrior", role = "tank", att = 8, last = { 19325, 14 } },
    Barkhide = { class = "DRUID", spec = "Feral (tank)", slug = "feral-tank-druid", role = "tank", att = 6 },
    Ironhide = { class = "WARRIOR", spec = "Protection", slug = "protection-warrior", role = "tank", att = 7, last = { 13142, 21 } },

    Kragg = { class = "WARRIOR", spec = "Fury", slug = "fury-warrior", role = "phys", att = 8 },
    Shivv = { class = "ROGUE", spec = "Assassination", slug = "assassination-rogue", role = "phys", att = 8, last = { 15063, 14 } },
    Bladewyn = { class = "WARRIOR", spec = "Arms", slug = "arms-warrior", role = "phys", att = 6, last = { 226829, 12 } },
    Vexx = { class = "ROGUE", spec = "Combat", slug = "combat-rogue", role = "phys", att = 8, last = { 226830, 12 } },
    Arrowyn = { class = "HUNTER", spec = "Marksmanship", slug = "marksmanship-hunter", role = "phys", att = 6, last = { 13340, 7 } },
    Stormfist = { class = "SHAMAN", spec = "Enhancement", slug = "enhancement-shaman", role = "phys", att = 8,
        gold = { { 12590, L["Soft-res in a pug"] } } },
    Gutsnare = { class = "HUNTER", spec = "Survival", slug = "survival-hunter", role = "phys", att = 8, last = { 6622, 7 },
        gold = { { 6622, L["Barrow Deeps, week 2"] } } },
    Thornak = { class = "WARRIOR", spec = "Fury", slug = "fury-warrior", role = "phys", att = 8, last = { 19325, 5 } },
    Nightshiv = { class = "ROGUE", spec = "Combat", slug = "combat-rogue", role = "phys", att = 6 },

    Hexxa = { class = "WARLOCK", spec = "Affliction", slug = "affliction-warlock", role = "caster", att = 8, last = { 19108, 12 } },
    Frostbyte = { class = "MAGE", spec = "Frost", slug = "frost-mage", role = "caster", att = 8, last = { 15063, 7 } },
    Moonfyre = { class = "DRUID", spec = "Balance", slug = "balance-druid", role = "caster", att = 6, last = { 22403, 7 } },
    Cinder = { class = "MAGE", spec = "Fire", slug = "fire-mage", role = "caster", att = 4, last = { 226936, 12 } },
    Umbra = { class = "PRIEST", spec = "Shadow", slug = "shadow-priest", role = "caster", att = 8, last = { 22339, 7 } },
    Gloomz = { class = "WARLOCK", spec = "Destruction", slug = "destruction-warlock", role = "caster", att = 8, last = { 272438, 7 },
        gold = { { 272438, L["Barrow Deeps, week 2"] } } },
    Sparkwyn = { class = "MAGE", spec = "Arcane", slug = "arcane-mage", role = "caster", att = 7, last = { 226935, 9 } },

    Mendi = { class = "PRIEST", spec = "Holy", slug = "holy-priest", role = "healer", att = 8, last = { 226946, 14 } },
    Totemz = { class = "SHAMAN", spec = "Restoration", slug = "restoration-shaman", role = "healer", att = 6, last = { 226952, 7 } },
    Lightwell = { class = "PALADIN", spec = "Holy", slug = "holy-paladin", role = "healer", att = 8, last = { 226945, 14 } },
    Bloomz = { class = "DRUID", spec = "Restoration", slug = "restoration-druid", role = "healer", att = 8, last = { 13360, 7 },
        gold = { { 13360, L["Barrow Deeps, week 2"] } } },
    Dawnmend = { class = "PALADIN", spec = "Holy", slug = "holy-paladin", role = "healer", att = 4 },
    Faithe = { class = "PRIEST", spec = "Holy", slug = "holy-priest", role = "healer", att = 8, last = { 18371, 3 } },
}
D.raids = 8
D.tonightLabel = L["Week 5, Tuesday"]

-- each role's list, top first: officers set the order; a gold win sends you to the bottom
D.lists = {
    tank = { "Brakk", "Barkhide", "Ironhide" },
    phys = { "Kragg", "Shivv", "Bladewyn", "Vexx", "Nightshiv", "Arrowyn", "Stormfist", "Thornak", "Gutsnare" },
    caster = { "Hexxa", "Frostbyte", "Moonfyre", "Sparkwyn", "Cinder", "Umbra", "Gloomz" },
    healer = { "Mendi", "Totemz", "Lightwell", "Faithe", "Dawnmend", "Bloomz" },
}

-- what each raider marked as the gold items they're going for
D.wants = {
    Shivv = { 12590 }, Vexx = { 12590, 6622 }, Kragg = { 6622 }, Bladewyn = { 6622 },
    Arrowyn = { 13023 }, Brakk = { 19321 }, Hexxa = { 272438 }, Frostbyte = { 272438 }, Umbra = { 272438 },
    Mendi = { 18371, 13360 }, Totemz = { 18371 }, Lightwell = { 18371 },
}

---------------------------------------------------------------------------
-- Items. star = GOLD / SILVER / NONE (a roll). role = whose list a gold item goes down.
-- seen = how often it has dropped; from = where we know it from.
---------------------------------------------------------------------------
local I = "Interface\\Icons\\"
D.items = {
    [12590] = { name = "Felstriker", slot = L["Weapon"], icon = I .. "inv_weapon_shortblade_25", q = 4, star = "GOLD", role = "phys", seen = 2 },
    [15063] = { name = "Devilsaur Gauntlets", slot = L["Hands"], icon = I .. "inv_gauntlets_26", q = 3, star = "NONE", role = "phys", seen = 2 },
    [22403] = { name = "Nacreous Shell Necklace", slot = L["Neck"], icon = I .. "inv_jewelry_necklace_10", q = 3, star = "SILVER", role = "caster", seen = 2 },

    [226945] = { name = "Virtuous Robe", slot = L["Chest"], icon = I .. "inv_chest_cloth_11", q = 4, star = "SILVER", role = "healer", seen = 2 },
    [13340] = { name = "Cape of the Black Baron", slot = L["Back"], icon = I .. "inv_misc_cape_20", q = 3, star = "NONE", role = "phys", seen = 2 },
    [272438] = { name = "Weakness Analyzer", slot = L["Trinket"], icon = I .. "inv_misc_blizzcon09_graphicscard", q = 3, star = "GOLD", role = "caster", seen = 1 },

    [19321] = { name = "The Immovable Object", slot = L["Off hand"], icon = I .. "spell_frost_chillingarmor", q = 4, star = "GOLD", role = "tank", seen = 1 },
    [19325] = { name = "Don Julio's Band", slot = L["Ring"], icon = I .. "inv_jewelry_ring_35", q = 4, star = "SILVER", role = "phys", seen = 2 },
    [13142] = { name = "Brigam Girdle", slot = L["Waist"], icon = I .. "inv_belt_33", q = 3, star = "NONE", role = "tank", seen = 1 },

    [226830] = { name = "Darkmantle Bracers", slot = L["Wrist"], icon = I .. "inv_bracer_07", q = 3, star = "NONE", role = "phys", seen = 2 },
    [226829] = { name = "Darkmantle Cap", slot = L["Head"], icon = I .. "inv_helmet_41", q = 4, star = "NONE", role = "phys", seen = 1 },
    [19108] = { name = "Wand of Biting Cold", slot = L["Ranged"], icon = I .. "inv_wand_01", q = 3, star = "SILVER", role = "caster", seen = 1 },

    [13360] = { name = "Gift of the Elven Magi", slot = L["Weapon"], icon = I .. "inv_weapon_shortblade_15", q = 3, star = "GOLD", role = "healer", seen = 1 },
    [226952] = { name = "Virtuous Sandals", slot = L["Feet"], icon = I .. "inv_boots_05", q = 4, star = "NONE", role = "healer", seen = 2 },

    [18371] = { name = "Mindtap Talisman", slot = L["Trinket"], icon = I .. "inv_battery_02", q = 3, star = "GOLD", role = "healer", seen = 0 },
    [226946] = { name = "Virtuous Skirt", slot = L["Legs"], icon = I .. "inv_pants_08", q = 3, star = "SILVER", role = "healer", seen = 1 },

    [13023] = { name = "Eaglehorn Long Bow", slot = L["Ranged"], icon = I .. "inv_weapon_bow_11", q = 3, star = "GOLD", role = "phys", seen = 1, from = "import" },
    [226826] = { name = "Darkmantle Spaulders", slot = L["Shoulder"], icon = I .. "inv_shoulder_07", q = 3, star = "NONE", role = "phys", seen = 1 },

    [6622] = { name = "Sword of Zeal", slot = L["Weapon"], icon = I .. "inv_sword_39", q = 3, star = "GOLD", role = "phys", seen = 1 },
    [22339] = { name = "Rune Band of Wizardry", slot = L["Ring"], icon = I .. "inv_jewelry_ring_35", q = 3, star = "SILVER", role = "caster", seen = 1 },
    [226936] = { name = "Sorcerer's Mantle", slot = L["Shoulder"], icon = I .. "inv_shoulder_23", q = 3, star = "NONE", role = "caster", seen = 2 },

    -- Hyjal Summit and Onyxia: only what another guild shared so far (an import)
    [272681] = { name = "Premier High Warlord's Battle Mace", slot = L["Weapon"], icon = I .. "inv_hammer_02", q = 4, star = "GOLD", role = "healer", seen = 1, from = "import" },
    [226868] = { name = "Legguards of Heroism", slot = L["Legs"], icon = I .. "inv_pants_04", q = 3, star = "NONE", role = "tank", seen = 1, from = "import" },
    [226935] = { name = "Sorcerer's Crown", slot = L["Head"], icon = I .. "inv_crown_02", q = 4, star = "SILVER", role = "caster", seen = 1, from = "import" },
    [20068] = { name = "Deathguard's Cloak", slot = L["Back"], icon = I .. "inv_misc_cape_02", q = 4, star = "GOLD", role = "phys", seen = 1, from = "import" },
    [272839] = { name = "Premier Grand Marshal's Handaxe", slot = L["Weapon"], icon = I .. "inv_axe_24", q = 4, star = "SILVER", role = "phys", seen = 1, from = "import" },
}

-- the loot table, raid by raid: bosses and their items
D.raidOrder = { "bd", "hyjal", "ony" }
D.raidInfo = {
    bd = { name = L["Barrow Deeps"], size = 10, bosses = {
        { L["Deepscar Matriarch"], { 12590, 15063, 22403 } },
        { L["Khalith the Dreadspinner"], { 226945, 13340, 272438 } },
        { L["Amethrax"], { 19321, 19325, 13142 } },
        { L["Ravus and Darlissa"], { 226830, 226829, 19108 } },
        { L["Elder Tangleclaw"], { 13360, 226952 } },
        { L["Well of Sorrow"], { 18371, 226946 } },
        { L["Del'lynar Songwood"], { 13023, 226826 } },
        { L["Sonya Darkhallow"], { 6622, 22339, 226936 } },
    } },
    hyjal = { name = L["Hyjal Summit"], size = 20, bosses = {
        { L["First boss (name from the import)"], { 272681, 226868 } },
        { L["Second boss (name from the import)"], { 226935 } },
    } },
    ony = { name = L["Onyxia's Lair"], size = 40, bosses = {
        { L["Onyxia"], { 20068, 272839 } },
    } },
}
D.importedFrom = "<Nightfall>"

---------------------------------------------------------------------------
-- Tonight: Barrow Deeps, three bosses down. Each drop: the rolls (main spec, off spec, pass and the number) and,
-- once stars are on, who marked it.
---------------------------------------------------------------------------
D.tonight = {
    raid = "bd",
    bosses = {
        { L["Deepscar Matriarch"], { 12590, 15063 } },
        { L["Khalith the Dreadspinner"], { 272438, 226945, 13340 } },
        { L["Amethrax"], { 19321, 19325, 13142 } },
    },
    rolls = {
        [12590] = { { "Shivv", "MS", 64 }, { "Vexx", "MS", 41 }, { "Kragg", "OS", 97 } },
        [15063] = { { "Arrowyn", "MS", 77 }, { "Stormfist", "MS", 83 }, { "Gutsnare", "OS", 12 } },
        [272438] = { { "Frostbyte", "MS", 22 }, { "Hexxa", "MS", 58 }, { "Umbra", "MS", 90 } },
        [226945] = { { "Mendi", "MS", 55 }, { "Cinder", "MS", 31 }, { "Umbra", "OS", 99 } },
        [13340] = { { "Vexx", "MS", 12 }, { "Arrowyn", "MS", 67 }, { "Kragg", "OS", 80 } },
        [19321] = { { "Brakk", "MS", 46 } },
        [19325] = { { "Vexx", "MS", 72 }, { "Kragg", "MS", 88 }, { "Arrowyn", "OS", 95 } },
        [13142] = { { "Brakk", "MS", 40 }, { "Bladewyn", "OS", 91 } },
    },
    -- what "you" (Vexx) already picked
    mine = { [12590] = "MS", [13340] = "MS", [19325] = "MS" },
}

---------------------------------------------------------------------------
-- History: what went where (newest first), and attendance
---------------------------------------------------------------------------
local function H(when, raid, boss, id, who, how) return { when = when, raid = raid, boss = boss, id = id, who = who, how = how } end
D.history = {
    H(L["Wk 2 · Tue"], "bd", L["Sonya Darkhallow"], 6622, "Gutsnare", L["Gold list: #1 of those who wanted it"]),
    H(L["Wk 2 · Tue"], "bd", L["Sonya Darkhallow"], 22339, "Umbra", L["Silver: roll 88"]),
    H(L["Wk 2 · Tue"], "bd", L["Elder Tangleclaw"], 13360, "Bloomz", L["Gold list: #1 of those who wanted it"]),
    H(L["Wk 2 · Tue"], "bd", L["Elder Tangleclaw"], 226952, "Totemz", L["Main spec roll 71"]),
    H(L["Wk 2 · Tue"], "bd", L["Khalith the Dreadspinner"], 272438, "Gloomz", L["Officer: Hexxa passed it to him"]),
    H(L["Wk 2 · Tue"], "bd", L["Khalith the Dreadspinner"], 13340, "Arrowyn", L["Main spec roll 67"]),
    H(L["Wk 2 · Tue"], "bd", L["Deepscar Matriarch"], 22403, "Moonfyre", L["Silver: roll 64"]),
    H(L["Wk 2 · Tue"], "bd", L["Deepscar Matriarch"], 15063, "Frostbyte", L["Off spec roll 40, nobody needed it"]),
    H(L["Wk 1 · Thu"], "bd", L["Sonya Darkhallow"], 226936, "Cinder", L["Main spec roll 93"]),
    H(L["Wk 1 · Thu"], "bd", L["Ravus and Darlissa"], 226829, "Bladewyn", L["Main spec roll 55"]),
    H(L["Wk 1 · Thu"], "bd", L["Ravus and Darlissa"], 226830, "Vexx", L["Main spec roll 81"]),
    H(L["Wk 1 · Thu"], "bd", L["Ravus and Darlissa"], 19108, "Hexxa", L["Main spec roll 76"]),
    H(L["Wk 1 · Tue"], "bd", L["Well of Sorrow"], 226946, "Mendi", L["Main spec roll 62"]),
    H(L["Wk 1 · Tue"], "bd", L["Amethrax"], 19325, "Brakk", L["Main spec roll 98"]),
    H(L["Wk 1 · Tue"], "bd", L["Khalith the Dreadspinner"], 226945, "Lightwell", L["Main spec roll 84"]),
    H(L["Wk 1 · Tue"], "bd", L["Deepscar Matriarch"], 15063, "Shivv", L["Main spec roll 49"]),
}
