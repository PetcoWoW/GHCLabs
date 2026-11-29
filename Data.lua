-- GHCLabs: the sample book. Every raider, item, roll and list here is made up, so the screens have something
-- real-looking to show. Forever's raid loot is hidden until it drops, so the items have invented names; the
-- Barrow Deeps bosses are the announced ones.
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
-- each raider's own gear and bags). last = their last item and how many days ago. att = raids attended of the 4 so far.
---------------------------------------------------------------------------
D.players = {
    Brakk = { class = "WARRIOR", spec = "Protection", role = "tank", att = 4, last = { 900302, 14 } },
    Barkhide = { class = "DRUID", spec = "Feral (tank)", role = "tank", att = 3 },

    Kragg = { class = "WARRIOR", spec = "Fury", role = "phys", att = 4 },
    Shivv = { class = "ROGUE", spec = "Assassination", role = "phys", att = 4, last = { 900102, 14 } },
    Bladewyn = { class = "WARRIOR", spec = "Arms", role = "phys", att = 3, last = { 900402, 12 } },
    Vexx = { class = "ROGUE", spec = "Combat", role = "phys", att = 4, last = { 900401, 12 } },
    Arrowyn = { class = "HUNTER", spec = "Marksmanship", role = "phys", att = 3, last = { 900202, 7 } },
    Stormfist = { class = "SHAMAN", spec = "Enhancement", role = "phys", att = 4,
        gold = { { 900101, L["Soft-res in a pug"] } } },
    Gutsnare = { class = "HUNTER", spec = "Survival", role = "phys", att = 4, last = { 900801, 7 },
        gold = { { 900801, L["Barrow Deeps, week 2"] } } },

    Hexxa = { class = "WARLOCK", spec = "Affliction", role = "caster", att = 4, last = { 900403, 12 } },
    Frostbyte = { class = "MAGE", spec = "Frost", role = "caster", att = 4, last = { 900102, 7 } },
    Moonfyre = { class = "DRUID", spec = "Balance", role = "caster", att = 3, last = { 900103, 7 } },
    Cinder = { class = "MAGE", spec = "Fire", role = "caster", att = 2, last = { 900803, 12 } },
    Umbra = { class = "PRIEST", spec = "Shadow", role = "caster", att = 4, last = { 900802, 7 } },
    Gloomz = { class = "WARLOCK", spec = "Destruction", role = "caster", att = 4, last = { 900203, 7 },
        gold = { { 900203, L["Barrow Deeps, week 2"] } } },

    Mendi = { class = "PRIEST", spec = "Holy", role = "healer", att = 4, last = { 900602, 14 } },
    Totemz = { class = "SHAMAN", spec = "Restoration", role = "healer", att = 3, last = { 900502, 7 } },
    Lightwell = { class = "PALADIN", spec = "Holy", role = "healer", att = 4, last = { 900201, 14 } },
    Bloomz = { class = "DRUID", spec = "Restoration", role = "healer", att = 4, last = { 900501, 7 },
        gold = { { 900501, L["Barrow Deeps, week 2"] } } },
    Dawnmend = { class = "PALADIN", spec = "Holy", role = "healer", att = 2 },
}
D.raids = 4
D.tonightLabel = L["Week 3, Tuesday"]

-- each role's list, top first: officers set the order; a gold win sends you to the bottom
D.lists = {
    tank = { "Brakk", "Barkhide" },
    phys = { "Kragg", "Shivv", "Bladewyn", "Vexx", "Arrowyn", "Stormfist", "Gutsnare" },
    caster = { "Hexxa", "Frostbyte", "Moonfyre", "Cinder", "Umbra", "Gloomz" },
    healer = { "Mendi", "Totemz", "Lightwell", "Dawnmend", "Bloomz" },
}

-- what each raider marked as the gold items they're going for
D.wants = {
    Shivv = { 900101 }, Vexx = { 900101, 900801 }, Kragg = { 900801 }, Bladewyn = { 900801 },
    Arrowyn = { 900701 }, Brakk = { 900301 }, Hexxa = { 900203 }, Frostbyte = { 900203 }, Umbra = { 900203 },
    Mendi = { 900601, 900501 }, Totemz = { 900601 }, Lightwell = { 900601 },
}

---------------------------------------------------------------------------
-- Items. star = GOLD / SILVER / NONE (a roll). role = whose list a gold item goes down.
-- seen = how often it has dropped; from = where we know it from.
---------------------------------------------------------------------------
local I = "Interface\\Icons\\"
D.items = {
    [900101] = { name = "Matriarch's Venom Fang", slot = L["Dagger"], icon = I .. "INV_Weapon_ShortBlade_25", star = "GOLD", role = "phys", seen = 2 },
    [900102] = { name = "Chitin-Laced Gloves", slot = L["Mail hands"], icon = I .. "INV_Gauntlets_19", star = "NONE", role = "phys", seen = 2 },
    [900103] = { name = "Deepscar Pendant", slot = L["Neck"], icon = I .. "INV_Jewelry_Necklace_07", star = "SILVER", role = "caster", seen = 2 },

    [900201] = { name = "Dreadspinner's Silk Robe", slot = L["Cloth chest"], icon = I .. "INV_Chest_Cloth_05", star = "SILVER", role = "healer", seen = 2 },
    [900202] = { name = "Webwoven Cloak", slot = L["Back"], icon = I .. "INV_Misc_Cape_18", star = "NONE", role = "phys", seen = 2 },
    [900203] = { name = "Khalith's Eye", slot = L["Trinket"], icon = I .. "INV_Misc_Gem_Pearl_04", star = "GOLD", role = "caster", seen = 1 },

    [900301] = { name = "Amethyst Bulwark", slot = L["Shield"], icon = I .. "INV_Shield_10", star = "GOLD", role = "tank", seen = 1 },
    [900302] = { name = "Crystal-Shard Band", slot = L["Ring"], icon = I .. "INV_Jewelry_Ring_15", star = "SILVER", role = "phys", seen = 2 },
    [900303] = { name = "Gem-Studded Girdle", slot = L["Plate waist"], icon = I .. "INV_Belt_13", star = "NONE", role = "tank", seen = 1 },

    [900401] = { name = "Twinbound Bracers", slot = L["Leather wrist"], icon = I .. "INV_Bracer_07", star = "NONE", role = "phys", seen = 2 },
    [900402] = { name = "Ravus's Warhelm", slot = L["Plate head"], icon = I .. "INV_Helmet_08", star = "NONE", role = "phys", seen = 1 },
    [900403] = { name = "Darlissa's Lament", slot = L["Wand"], icon = I .. "INV_Wand_07", star = "SILVER", role = "caster", seen = 1 },

    [900501] = { name = "Tangleclaw Greatstaff", slot = L["Staff"], icon = I .. "INV_Staff_13", star = "GOLD", role = "healer", seen = 1 },
    [900502] = { name = "Rootbound Boots", slot = L["Leather feet"], icon = I .. "INV_Boots_05", star = "NONE", role = "healer", seen = 2 },

    [900601] = { name = "Tear of the Warden", slot = L["Trinket"], icon = I .. "INV_Misc_Gem_Sapphire_02", star = "GOLD", role = "healer", seen = 0 },
    [900602] = { name = "Sorrowmend Leggings", slot = L["Cloth legs"], icon = I .. "INV_Pants_Cloth_05", star = "SILVER", role = "healer", seen = 1 },

    [900701] = { name = "Songwood Longbow", slot = L["Bow"], icon = I .. "INV_Weapon_Bow_08", star = "GOLD", role = "phys", seen = 1, from = "import" },
    [900702] = { name = "Songwood Shoulderguards", slot = L["Mail shoulder"], icon = I .. "INV_Shoulder_25", star = "NONE", role = "phys", seen = 1 },

    [900801] = { name = "Blade of the Warden's Prison", slot = L["One-hand sword"], icon = I .. "INV_Sword_39", star = "GOLD", role = "phys", seen = 1 },
    [900802] = { name = "Darkhallow Signet", slot = L["Ring"], icon = I .. "INV_Jewelry_Ring_36", star = "SILVER", role = "caster", seen = 1 },
    [900803] = { name = "Darkhallow Mantle", slot = L["Cloth shoulder"], icon = I .. "INV_Shoulder_02", star = "NONE", role = "caster", seen = 2 },

    -- Hyjal Summit and Onyxia: only what another guild shared so far (an import)
    [910101] = { name = "Bough of the World Tree", slot = L["Staff"], icon = I .. "INV_Staff_20", star = "GOLD", role = "healer", seen = 1, from = "import" },
    [910102] = { name = "Ancient Sentinel's Greaves", slot = L["Plate legs"], icon = I .. "INV_Pants_Plate_17", star = "NONE", role = "tank", seen = 1, from = "import" },
    [910103] = { name = "Moonwell Circlet", slot = L["Cloth head"], icon = I .. "INV_Helmet_29", star = "SILVER", role = "caster", seen = 1, from = "import" },
    [920101] = { name = "Scale of the Brood Mother", slot = L["Back"], icon = I .. "INV_Misc_Cape_20", star = "GOLD", role = "phys", seen = 1, from = "import" },
    [920102] = { name = "Broodmother's Talon", slot = L["Fist weapon"], icon = I .. "INV_Gauntlets_04", star = "SILVER", role = "phys", seen = 1, from = "import" },
}
for _, it in pairs(D.items) do it.q = it.q or 4 end

-- the loot table, raid by raid: bosses and their items
D.raidOrder = { "bd", "hyjal", "ony" }
D.raidInfo = {
    bd = { name = L["Barrow Deeps"], size = 10, bosses = {
        { L["Deepscar Matriarch"], { 900101, 900102, 900103 } },
        { L["Khalith the Dreadspinner"], { 900201, 900202, 900203 } },
        { L["Amethrax"], { 900301, 900302, 900303 } },
        { L["Ravus and Darlissa"], { 900401, 900402, 900403 } },
        { L["Elder Tangleclaw"], { 900501, 900502 } },
        { L["Well of Sorrow"], { 900601, 900602 } },
        { L["Del'lynar Songwood"], { 900701, 900702 } },
        { L["Sonya Darkhallow"], { 900801, 900802, 900803 } },
    } },
    hyjal = { name = L["Hyjal Summit"], size = 20, bosses = {
        { L["First boss (name from the import)"], { 910101, 910102 } },
        { L["Second boss (name from the import)"], { 910103 } },
    } },
    ony = { name = L["Onyxia's Lair"], size = 40, bosses = {
        { L["Onyxia"], { 920101, 920102 } },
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
        { L["Deepscar Matriarch"], { 900101, 900102 } },
        { L["Khalith the Dreadspinner"], { 900203, 900201, 900202 } },
        { L["Amethrax"], { 900301, 900302, 900303 } },
    },
    rolls = {
        [900101] = { { "Shivv", "MS", 64 }, { "Vexx", "MS", 41 }, { "Kragg", "OS", 97 } },
        [900102] = { { "Arrowyn", "MS", 77 }, { "Stormfist", "MS", 83 }, { "Gutsnare", "OS", 12 } },
        [900203] = { { "Frostbyte", "MS", 22 }, { "Hexxa", "MS", 58 }, { "Umbra", "MS", 90 } },
        [900201] = { { "Mendi", "MS", 55 }, { "Cinder", "MS", 31 }, { "Umbra", "OS", 99 } },
        [900202] = { { "Vexx", "MS", 12 }, { "Arrowyn", "MS", 67 }, { "Kragg", "OS", 80 } },
        [900301] = { { "Brakk", "MS", 46 } },
        [900302] = { { "Vexx", "MS", 72 }, { "Kragg", "MS", 88 }, { "Arrowyn", "OS", 95 } },
        [900303] = { { "Brakk", "MS", 40 }, { "Bladewyn", "OS", 91 } },
    },
    -- what "you" (Vexx) already picked
    mine = { [900101] = "MS", [900202] = "MS", [900302] = "MS" },
}

---------------------------------------------------------------------------
-- History: what went where (newest first), and attendance
---------------------------------------------------------------------------
local function H(when, raid, boss, id, who, how) return { when = when, raid = raid, boss = boss, id = id, who = who, how = how } end
D.history = {
    H(L["Wk 2 · Tue"], "bd", L["Sonya Darkhallow"], 900801, "Gutsnare", L["Gold list: #1 of those who wanted it"]),
    H(L["Wk 2 · Tue"], "bd", L["Sonya Darkhallow"], 900802, "Umbra", L["Silver: roll 88"]),
    H(L["Wk 2 · Tue"], "bd", L["Elder Tangleclaw"], 900501, "Bloomz", L["Gold list: #1 of those who wanted it"]),
    H(L["Wk 2 · Tue"], "bd", L["Elder Tangleclaw"], 900502, "Totemz", L["Main spec roll 71"]),
    H(L["Wk 2 · Tue"], "bd", L["Khalith the Dreadspinner"], 900203, "Gloomz", L["Officer: Hexxa passed it to him"]),
    H(L["Wk 2 · Tue"], "bd", L["Khalith the Dreadspinner"], 900202, "Arrowyn", L["Main spec roll 67"]),
    H(L["Wk 2 · Tue"], "bd", L["Deepscar Matriarch"], 900103, "Moonfyre", L["Silver: roll 64"]),
    H(L["Wk 2 · Tue"], "bd", L["Deepscar Matriarch"], 900102, "Frostbyte", L["Off spec roll 40, nobody needed it"]),
    H(L["Wk 1 · Thu"], "bd", L["Sonya Darkhallow"], 900803, "Cinder", L["Main spec roll 93"]),
    H(L["Wk 1 · Thu"], "bd", L["Ravus and Darlissa"], 900402, "Bladewyn", L["Main spec roll 55"]),
    H(L["Wk 1 · Thu"], "bd", L["Ravus and Darlissa"], 900401, "Vexx", L["Main spec roll 81"]),
    H(L["Wk 1 · Thu"], "bd", L["Ravus and Darlissa"], 900403, "Hexxa", L["Main spec roll 76"]),
    H(L["Wk 1 · Tue"], "bd", L["Well of Sorrow"], 900602, "Mendi", L["Main spec roll 62"]),
    H(L["Wk 1 · Tue"], "bd", L["Amethrax"], 900302, "Brakk", L["Main spec roll 98"]),
    H(L["Wk 1 · Tue"], "bd", L["Khalith the Dreadspinner"], 900201, "Lightwell", L["Main spec roll 84"]),
    H(L["Wk 1 · Tue"], "bd", L["Deepscar Matriarch"], 900102, "Shivv", L["Main spec roll 49"]),
}
