-- GHCLabs: Warcraft Logs' parse colours, and the advisor's gear: what everyone wears, read by their own copy and
-- shared with the guild. (Update 20: the star suggestions, the week page, the made-up leaderboard and the advisor's
-- on/off switch went.)
local ADDON, FT = ...
local L, D = FT.L, FT.Data
local Team, Loot = FT.Team, FT.Loot

-- the same made-up number for the same name, every time (the sample raiders' gear)
local function Hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
    return h
end

---------------------------------------------------------------------------
-- Warcraft Logs' colours (the officers' parse line on a raider's card)
---------------------------------------------------------------------------
local Board = {}
FT.Board = Board

-- Warcraft Logs' colours: 100 gold, 99 pink, 95+ orange, 75+ purple, 50+ blue, 25+ green, the rest grey
function Board.Color(p)
    if p >= 100 then return "e5cc80" end
    if p >= 99 then return "e268a8" end
    if p >= 95 then return "ff8000" end
    if p >= 75 then return "a335ee" end
    if p >= 50 then return "0070ff" end
    if p >= 25 then return "1eff00" end
    return "9d9d9d"
end
function Board.Text(p) return "|cff" .. Board.Color(p) .. tostring(p) .. "|r" end

---------------------------------------------------------------------------
-- The gold advisor: for a gold item, who deserves it most, and why. It weighs how big an upgrade the item is
-- over what they wear (their spec's BiS list: from #3 to BiS beats from #2 to BiS; item level when the item isn't
-- on their list), their attendance, how long since their last item, the gold they already have, and their place
-- on the list. Officers only see its reasons. It decides by itself (the loot call names its pick); officers can
-- give the item to someone else, and that's final. Officers can switch it off: then the list decides.
-- Gear: each copy reads what its raider wears (and BiS items in their bags) and shares it with the guild.
---------------------------------------------------------------------------
local Comm = FT.Comm
local Advisor = {}
FT.Advisor = Advisor

-- the BiS lists' slots and the game's inventory slots
local INV = { head = { 1 }, neck = { 2 }, shoulder = { 3 }, back = { 15 }, chest = { 5 }, wrist = { 9 }, hands = { 10 },
    waist = { 6 }, legs = { 7 }, feet = { 8 }, ["finger 1"] = { 11, 12 }, ["finger 2"] = { 11, 12 },
    ["trinket 1"] = { 13, 14 }, ["trinket 2"] = { 13, 14 }, weapon = { 16 }, ["off hand"] = { 17 }, ranged = { 18 } }
local EQUIP = { INVTYPE_HEAD = "head", INVTYPE_NECK = "neck", INVTYPE_SHOULDER = "shoulder", INVTYPE_CLOAK = "back",
    INVTYPE_CHEST = "chest", INVTYPE_ROBE = "chest", INVTYPE_WRIST = "wrist", INVTYPE_HAND = "hands", INVTYPE_WAIST = "waist",
    INVTYPE_LEGS = "legs", INVTYPE_FEET = "feet", INVTYPE_FINGER = "finger 1", INVTYPE_TRINKET = "trinket 1",
    INVTYPE_WEAPON = "weapon", INVTYPE_2HWEAPON = "weapon", INVTYPE_WEAPONMAINHAND = "weapon", INVTYPE_WEAPONOFFHAND = "off hand",
    INVTYPE_SHIELD = "off hand", INVTYPE_HOLDABLE = "off hand", INVTYPE_RANGED = "ranged", INVTYPE_RANGEDRIGHT = "ranged",
    INVTYPE_THROWN = "ranged", INVTYPE_RELIC = "ranged" }
local SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }

-- each spec's lists by slot: idx[slug][slot][itemID] = place (the best over every phase)
local slotIndex
local function SlotIndex()
    if slotIndex then return slotIndex end
    slotIndex = {}
    for slug, phases in pairs(FT.BiSData and FT.BiSData.lists or {}) do
        local bySlot = {}
        for _, slots in pairs(phases) do
            for slot, g in pairs(slots) do
                local key = slot:gsub(" 2$", " 1")
                bySlot[key] = bySlot[key] or {}
                for r, e in ipairs(g) do
                    if not bySlot[key][e[1]] or r < bySlot[key][e[1]] then bySlot[key][e[1]] = r end
                end
            end
        end
        slotIndex[slug] = bySlot
    end
    -- (Update 11) WoWSims' picks are BiS too: carried in your bags, they count
    for slug, sp in pairs(FT.WowSimsData and FT.WowSimsData.specs or {}) do
        local bySlot = slotIndex[slug] or {}
        slotIndex[slug] = bySlot
        for slot, id in pairs(sp.gear or {}) do
            local key = slot:gsub(" 2$", " 1")
            bySlot[key] = bySlot[key] or {}
            if type(id) == "number" then bySlot[key][id] = bySlot[key][id] or 1 end
        end
    end
    return slotIndex
end

local function Instant(id)
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (f and id) then return nil end
    local ok, _, _, _, equip = pcall(f, id)
    return ok and equip or nil
end

local function ItemLevel(id)
    if not id then return nil end
    if C_Item and C_Item.GetDetailedItemLevelInfo then
        local ok, lvl = pcall(C_Item.GetDetailedItemLevelInfo, id)
        if ok and type(lvl) == "number" and lvl > 0 then return lvl end
    end
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, _, _, _, lvl = pcall(f, id)
    return ok and tonumber(lvl) or nil
end

-- which list slot an item goes in for a spec (its BiS list first, else what the game says it is)
local function SlotFor(slug, id)
    for slot, ids in pairs(SlotIndex()[slug or ""] or {}) do if ids[id] then return slot end end
    return EQUIP[Instant(id) or ""]
end

---------------------------------------------------------------------------
-- Gear: db.gear[name] = { ts, slug, slots = { [invSlot] = itemID }, bag = { itemID, ... } }
---------------------------------------------------------------------------
-- (v1.11 fix) Forever can hide values in combat ("secret values"): never do maths or string work on those
local function Secret(v) return issecretvalue and issecretvalue(v) end
-- (v1.10) the slots with an enchant on them, from the item link (item:ID:enchantID:...)
local function EnchantOf(s)
    if not GetInventoryItemLink then return nil end
    local ok, link = pcall(GetInventoryItemLink, "player", s)
    if not (ok and type(link) == "string") or Secret(link) then return nil end
    local e = tonumber(link:match("item:%-?%d+:(%-?%d*)") or "")
    return e and e > 0 and e or nil
end
local function MyGear()
    local slots, ench = {}, {}
    for _, s in ipairs(SLOTS) do
        local ok, id = pcall(GetInventoryItemID, "player", s)
        if ok and type(id) == "number" and not Secret(id) then
            slots[s] = id
            -- (v1.11) the enchant's id, so a leveling enchant can count half
            local e = EnchantOf(s)
            if e then ench[s] = e end
        end
    end
    -- BiS items you carry but don't wear count as yours
    local bag, want = {}, SlotIndex()[Team.MySpec() or ""] or {}
    if C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemID then
        for b = 0, 4 do
            for i = 1, (C_Container.GetContainerNumSlots(b) or 0) do
                local id = C_Container.GetContainerItemID(b, i)
                if id and not Secret(id) then for _, ids in pairs(want) do if ids[id] then bag[#bag + 1] = id break end end end
            end
        end
    end
    return slots, bag, ench
end
local function EnchList(ench)
    -- (v1.11) "slot:enchant" (v1.10 copies sent the slot alone, and read only the slot)
    local t = {}
    for _, s in ipairs(SLOTS) do
        local e = ench and ench[s]
        if e then t[#t + 1] = tostring(s) .. (type(e) == "number" and (":" .. e) or "") end
    end
    return table.concat(t, ",")
end

local lastGear
-- (v1.11) your own copy's record of your gear, right away: your Me page and score follow within seconds (before,
-- only when it was sent: a minute after the change, up to 10 minutes)
local function Capture()
    if not FT.db then return nil end
    local slots, bag, ench = MyGear()
    local me = FT.Me()
    local old = FT.db.gear[me]
    FT.db.gear[me] = { ts = FT.Time(), slug = Team.MySpec(), slots = slots, bag = bag, ench = ench,
        hit = (Advisor.MyHit and Advisor.MyHit()) or (old and old.hit), sentAt = old and old.sentAt }
    if Advisor.NoteSeen then Advisor.NoteSeen(me, FT.db.gear[me]) end
    return slots, bag, ench
end
Advisor.CaptureGear = Capture
local function SendGear(force)
    if not FT.db then return end
    -- (v1.11 fix) never in combat: try again when it ends
    if InCombatLockdown and InCombatLockdown() then C_Timer.After(10, function() SendGear(force) end) return end
    local slots, bag, ench = Capture()
    local parts = {}
    for _, s in ipairs(SLOTS) do parts[#parts + 1] = tostring(slots[s] or 0) end
    local sig = table.concat(parts, ",") .. "|" .. table.concat(bag, ",") .. "|" .. EnchList(ench)
    local me = FT.Me()
    if sig == lastGear and not force then return end
    lastGear = sig
    FT.db.gear[me].sentAt = FT.Time()
    -- two parts: the 17 slots, then the BiS items in the bags
    local ts = tostring(FT.Time())
    Comm.Send(table.concat({ "Q", ts, "1", Team.MySpec() or "", table.concat(parts, ",") }, "\t"), "GUILD")
    Comm.Send(table.concat({ "Q", ts, "2", Team.MySpec() or "", table.concat(bag, ",", 1, math.min(#bag, 25)) }, "\t"), "GUILD")
    -- your hit chance from gear (Forever: one Hit for melee, ranged and spells), for the advisor's hit cap check
    Comm.Send(table.concat({ "Q", ts, "3", Team.MySpec() or "", tostring(Advisor.MyHit() or "") }, "\t"), "GUILD")
    -- (v1.10) which slots are enchanted (Came geared counts them)
    Comm.Send(table.concat({ "Q", ts, "4", Team.MySpec() or "", EnchList(ench) }, "\t"), "GUILD")
end

-- your own hit from gear and talents: spell hit for casters, melee/ranged hit for everyone else
function Advisor.MyHit()
    local role = FT.RaidRoster and FT.RaidRoster.RoleOf and FT.RaidRoster.RoleOf(D.me)
    local order = (role == "caster") and { "GetSpellHitModifier", "GetHitModifier" } or { "GetHitModifier", "GetSpellHitModifier" }
    for _, fn in ipairs(order) do
        local f = _G[fn]
        if f then
            local ok, v = pcall(f)
            -- (v1.11 fix) Forever hides some numbers in combat ("secret values"): no maths on those, ask again later
            if ok and type(v) == "number" and not (issecretvalue and issecretvalue(v)) then return math.floor(v + 0.5) end
        end
    end
end
Advisor.SendGear = SendGear

local pendingQ = {}
Comm.On("Q", function(f, sender)
    local who = FT.Roster.Short(sender)
    local ts, part = tonumber(f[2]), f[3]
    if not (who and ts) or who == FT.Me() then return end
    local cur = FT.db.gear[who]
    if cur and cur.ts > ts then return end
    local p = pendingQ[who]
    if not p or p.ts ~= ts then p = { ts = ts, slug = f[4] ~= "" and f[4] or nil }; pendingQ[who] = p end
    if part == "3" then
        p.hit = tonumber(f[5])
        if FT.db.gear[who] and FT.db.gear[who].ts == ts then FT.db.gear[who].hit = p.hit end
        return
    end
    if part == "4" then
        p.ench = {}
        for n, e in (f[5] or ""):gmatch("(%d+):?(%d*)") do p.ench[tonumber(n)] = tonumber(e) or true end
        if FT.db.gear[who] and FT.db.gear[who].ts == ts then FT.db.gear[who].ench = p.ench end
        return
    end
    if part == "1" then
        p.slots = {}
        local i = 0
        for n in (f[5] or ""):gmatch("%d+") do
            i = i + 1
            local id = tonumber(n)
            if SLOTS[i] and id and id > 0 then p.slots[SLOTS[i]] = id end
        end
    else
        p.bag = {}
        for n in (f[5] or ""):gmatch("%d+") do p.bag[#p.bag + 1] = tonumber(n) end
    end
    if p.slots then
        FT.db.gear[who] = { ts = ts, slug = p.slug, slots = p.slots, bag = p.bag or {}, hit = p.hit, ench = p.ench }
        if Advisor.NoteSeen then Advisor.NoteSeen(who, FT.db.gear[who]) end
        Team.Dirty()
    end
end)

-- (v1.10) when to tell the guild: the first recordings had copies sending 30+ gear updates an hour (weapon swaps,
-- fishing poles, tank and damage sets). Now it waits until your gear has sat still for a minute and you're out of
-- combat; then it sends right away if you put on something it hasn't told the guild about (new loot), and
-- otherwise at most once every 10 minutes. Swapping back to what it last sent sends nothing.
local SETTLE, GAP = 60, 600
Advisor.GEAR_SETTLE, Advisor.GEAR_GAP = SETTLE, GAP
local gearToken, lastSentAt, told = 0, nil, {}
local function NowS() return GetTime and GetTime() or 0 end
local function NoteTold()
    local slots = MyGear()
    for _, id in pairs(slots) do told[id] = true end
end
local function GearCheck(token)
    if token ~= gearToken then return end
    if InCombatLockdown and InCombatLockdown() then
        C_Timer.After(10, function() GearCheck(token) end)
        return
    end
    local slots = MyGear()
    local fresh = false
    for _, id in pairs(slots) do if not told[id] then fresh = true break end end
    local wait = lastSentAt and (lastSentAt + GAP - NowS()) or 0
    if fresh or wait <= 0 then
        local before = lastGear
        SendGear()
        if lastGear ~= before then lastSentAt = NowS(); NoteTold() end
    else
        C_Timer.After(wait, function() GearCheck(token) end)
    end
end
FT.On("PLAYER_LOGIN", function() C_Timer.After(18, function() SendGear(true); lastSentAt = NowS(); NoteTold() end) end)
FT.On("PLAYER_EQUIPMENT_CHANGED", function()
    gearToken = gearToken + 1
    local token = gearToken
    C_Timer.After(SETTLE, function() GearCheck(token) end)
    -- (v1.11) your own copy follows in 3 seconds
    -- (in combat Forever hides some of it: wait until combat ends)
    local function Soon()
        if token ~= gearToken then return end
        if InCombatLockdown and InCombatLockdown() then C_Timer.After(5, Soon) return end
        Capture()
        Team.Dirty()
    end
    C_Timer.After(3, Soon)
end)
-- (v1.11) "Share now" on the BiS tab: send your gear to the guild now (at most every 30 seconds)
local shareAt = 0
function Advisor.ShareGearNow()
    if NowS() - shareAt < 30 or (InCombatLockdown and InCombatLockdown()) then return false end
    shareAt = NowS()
    SendGear(true); lastSentAt = NowS(); NoteTold()
    Team.Dirty()
    return true
end

-- the sample raiders wear made-up gear: somewhere between their spec's #2 and #6 in each slot
local sampleGear
local function SampleGear(name)
    sampleGear = sampleGear or {}
    if sampleGear[name] then return sampleGear[name] end
    local p = FT.Sample.players[name]
    local lists = p and FT.BiSData and FT.BiSData.lists[p.slug or ""]
    local ph = lists and lists[FT.BiSData.phases[1]]
    local slots = {}
    for slot, inv in pairs(INV) do
        local g = ph and ph[slot]
        if g and #g > 0 then
            local r = math.min(#g, 2 + Hash(name .. slot) % 5)
            for _, s in ipairs(inv) do
                if not slots[s] then slots[s] = g[r][1] break end
            end
        end
    end
    sampleGear[name] = { slots = slots, bag = {}, sample = true, hit = 2 + Hash(name .. "hit") % 9 }
    return sampleGear[name]
end

function Advisor.Gear(name)
    if not D.live then return SampleGear(name) end
    return FT.db.gear[name]
end

-- (Update 20) the advisor is always on: the mug's shortlist is built from it
function Advisor.On() return true end

-- (Update 20) the ranking lives in Extra/Logic8.lua (Advisor.Rank); the first two versions went
