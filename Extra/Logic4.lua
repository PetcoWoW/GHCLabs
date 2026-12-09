-- GHCLabs: the officers' helpers.
--   Star suggestions: from what really dropped and what raiders wished for. An item three or more raiders want
--   that has dropped once or twice is a gold candidate; two or more, silver. Officers accept them in one click,
--   change them, or ignore them: officers decide.
--   The week: one page for this raid week - who came, who's ready for the next raid, who doesn't have GHCLabs
--   (or has an old one), and anything that needs an officer (a gold item that wasn't traded on, a gold winner
--   who didn't drop to the bottom, a spec that plays on another list).
local ADDON, FT = ...
local L, D = FT.L, FT.Data
local Team, Loot = FT.Team, FT.Loot

local Week = {}
FT.Week = Week

---------------------------------------------------------------------------
-- Star suggestions
---------------------------------------------------------------------------
local function Wanters(id)
    local out = {}
    for name, w in pairs(FT.db and FT.db.wants or {}) do
        for _, x in ipairs(w.ids or {}) do if x == id then out[#out + 1] = name end end
    end
    if not D.live then
        out = {}
        for name, ids in pairs(D.wants) do for _, x in ipairs(ids) do if x == id then out[#out + 1] = name end end end
    end
    table.sort(out)
    return out
end
Week.Wanters = Wanters

-- kind, role, how many want it; nil when there's nothing to suggest (or it already has a star)
function Week.Suggest(id)
    if FT.Share.Star(id) then return nil end
    local it = D.items[id]
    local seen = it and it.seen or 0
    local w = Wanters(id)
    local kind
    if #w >= 3 and seen <= 2 then kind = "GOLD" elseif #w >= 2 then kind = "SILVER" else return nil end
    -- a gold item goes down the list most of its wanters are on
    local count, role, best = {}, nil, 0
    for _, name in ipairs(w) do
        local r = Team.RoleOf(name) or (D.players[name] and D.players[name].role)
        if r then
            count[r] = (count[r] or 0) + 1
            if count[r] > best then role, best = r, count[r] end
        end
    end
    return kind, role, #w
end

-- every suggestion at once (officers): returns how many stars were set
function Week.AcceptAll(ids)
    if not FT.Officers.IsMe() then return 0 end
    local n = 0
    for _, id in ipairs(ids) do
        local kind, role = Week.Suggest(id)
        local cls = kind == "GOLD" and FT.Classes and FT.Classes.Join(FT.Classes.Suggest(id, role) or {}) or nil
        if kind and FT.Share.SetStar(id, kind, role, cls) then n = n + 1 end
    end
    return n
end

---------------------------------------------------------------------------
-- The week
---------------------------------------------------------------------------
-- rows: { head = "..." } or { text = "...", sub = "...", fix = { label, fn } }
function Week.Rows()
    local rows = {}
    local function Head(t) rows[#rows + 1] = { head = t } end
    local function Row(t, sub, fix) rows[#rows + 1] = { text = t, sub = sub, fix = fix } end
    local start = Loot.Week()
    local names = {}
    for _, r in ipairs(Team.ROLES) do for _, n in ipairs(Team.LiveList(r)) do names[#names + 1] = n end end
    table.sort(names)

    -- needs an officer
    Head(L["Needs an officer"])
    local any = false
    for _, d in ipairs(Loot.Drops()) do
        if (d.week or Loot.Week(d.time)) == start and d.itemID then
            if d.mistake then
                any = true
                Row(string.format(L["%s has %s, but it's %s's (gold list)."], FT.Name(d.winner), FT.ItemText(d.itemID), FT.Name(d.mistake)),
                    L["Not traded yet. Give it to them yourself, or keep it where it is."],
                    { L["Count it for them"], function() d.winner, d.mistake, d.tradedFrom, d.settled = d.mistake, nil, d.winner, nil; Loot.Changed(d) end })
            elseif FT.Share.Star(d.itemID) == "GOLD" and d.winner and not d.mistake then
                local role, place = Team.RoleOf(d.winner)
                if role and place < #Team.LiveList(role) and not d.moved and d.time > (FT.db.shared.lists[role] and FT.db.shared.lists[role].ts or 0) then
                    any = true
                    Row(string.format(L["%s won %s and isn't at the bottom of %s yet."], FT.Name(d.winner), FT.ItemText(d.itemID), D.roleName[role]),
                        L["No officer's copy was in the raid to move them."],
                        { L["To the bottom"], function() (Team.Bottom or Team.Place)(d.winner, role, 999); d.moved = true end })
                end
            end
        end
    end
    for _, n in ipairs(names) do
        local r = FT.db.roster[n]
        local specRole = r and r.spec and Team.SpecRole(r.spec)
        local on = Team.RoleOf(n)
        if specRole and on and specRole ~= on then
            any = true
            Row(string.format(L["%s plays %s now, but is on the %s list."], FT.Name(n), Team.SpecName(r.spec) or r.spec, D.roleName[on]),
                L["Move them if they changed for good."],
                { string.format(L["Move to %s"], D.roleName[specRole]), function() Team.Place(n, specRole, 999) end })
        end
    end
    if not any then Row(FT.C("dim", L["Nothing. The addon handled the week."])) end

    -- who came
    Head(L["Raid nights this week"])
    local nights, came = {}, {}
    for _, k in ipairs(Loot.Kills()) do
        if k.time >= start then
            local day = date("%Y-%m-%d", k.time)
            nights[day] = true
            for _, n in ipairs(k.names or {}) do came[n] = came[n] or {}; came[n][day] = true end
        end
    end
    local total = 0
    for _ in pairs(nights) do total = total + 1 end
    if total == 0 then
        Row(FT.C("dim", L["No raid boss killed this week yet."]))
    else
        local missed = {}
        for _, n in ipairs(names) do
            local c = 0
            for _ in pairs(came[n] or {}) do c = c + 1 end
            if c < total then missed[#missed + 1] = FT.Name(n) .. FT.C("dim", string.format(" (%d of %d)", c, total)) end
        end
        Row(string.format(L["%d raid nights."], total), #missed > 0 and (L["Missed some:"] .. " " .. table.concat(missed, ", ")) or L["Everyone on the lists came to every one."])
    end

    -- ready for the next raid
    Head(L["Ready for the next raid"])
    local board, key = FT.Prep.Board()
    if not key then
        Row(FT.C("dim", L["No raid time set yet: set one on Home."]))
    else
        local ready, notYet, noWord = 0, {}, {}
        for _, b in ipairs(board) do
            if not b.r then noWord[#noWord + 1] = FT.Name(b.name)
            elseif b.r.done >= b.r.total then ready = ready + 1
            else notYet[#notYet + 1] = FT.Name(b.name) .. FT.C("dim", string.format(" (%d of %d)", b.r.done, b.r.total)) end
        end
        Row(string.format(L["%d ready."], ready), #notYet > 0 and (L["Not yet:"] .. " " .. table.concat(notYet, ", ")) or nil,
            { L["Everyone's prep"], function() FT.Show("prep") end })
        if #noWord > 0 then Row(FT.C("dim", L["No word yet:"]) .. " " .. table.concat(noWord, ", ")) end
    end

    -- GHCLabs itself
    Head(L["GHCLabs"])
    local newest, newestB = FT.Ready.Newest()
    newest = newest or FT.VERSION
    local old, without = {}, {}
    for _, n in ipairs(names) do
        local r = FT.db.roster[n]
        if not r or not r.ver then without[#without + 1] = FT.Name(n)
        elseif FT.Roster.NewerCopy(newest, newestB, r.ver, r.build or newestB) then old[#old + 1] = FT.Name(n) end
    end
    if #without == 0 and #old == 0 then
        Row(FT.C("dim", L["Everyone on the lists has the newest GHCLabs."]))
    else
        if #old > 0 then Row(L["On an old version:"] .. " " .. table.concat(old, ", "), L["They update in CurseForge."]) end
        if #without > 0 then Row(L["Not seen with GHCLabs:"] .. " " .. table.concat(without, ", ")) end
    end
    return rows
end

---------------------------------------------------------------------------
-- The parse leaderboard (a mock for now): made-up parses for every raider and boss, the way Warcraft Logs shows
-- them (a percentile against everyone of the same spec). The real ones come from Warcraft Logs once it ranks
-- Forever's raids (tools/wcl), or from the game's own meter.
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

-- the same made-up number for the same raider and boss, every time
local function Hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
    return h
end

local BASE = { dps = { phys = 820, caster = 780 }, tank = { tank = 520 }, hps = { healer = 640 } }

-- rows for one raid: kind "dps" or "hps"; boss nil = the raider's best over every boss
function Board.Rows(raidKey, kind, boss)
    -- real kills (or the sample raid's made-up memory) when there are any (Extra/Logic5)
    if FT.Memory and FT.Memory.HasPerf(raidKey) then return FT.Memory.BoardRows(raidKey, kind, boss), true end
    local info = D.raidInfo[raidKey]
    local bosses = {}
    for _, b in ipairs(info and info.bosses or {}) do bosses[#bosses + 1] = b[1] end
    local out = {}
    for name, p in pairs(D.players) do
        local base = BASE[kind][p.role or ""]
        if base then
            local skill = 25 + Hash(name) % 60
            local parses, best, bestBoss, sum = {}, -1, nil, 0
            for _, b in ipairs(bosses) do
                local v = math.max(3, math.min(100, skill + (Hash(name .. b) % 41) - 18))
                parses[#parses + 1] = { boss = b, parse = v, amount = math.floor(base * (0.55 + v / 180)) }
                sum = sum + v
                if v > best then best, bestBoss = v, b end
            end
            if #parses > 0 then
                local row = { name = name, spec = p.spec, parses = parses, avg = math.floor(sum / #parses + 0.5) }
                -- healers: made-up duty parts, so the hover shows what a real one does
                if kind == "hps" then
                    local v = math.floor(sum / #parses + 0.5) / 10
                    row.parts = { cast = math.min(10, v + 1), mana = math.max(0, v - 1), deaths = math.min(10, 7 + Hash(name) % 4) }
                elseif kind == "tank" then
                    local v = math.floor(sum / #parses + 0.5) / 10
                    row.parts = { avoid = math.min(10, v + 1), alive = (Hash(name) % 5 == 0) and 0 or 10, kicks = math.max(0, v - 2), dmg = math.min(10, v) }
                end
                -- made-up kicks for the classes that have one
                local kicker = ({ ROGUE = true, WARRIOR = true, SHAMAN = true, MAGE = true })[(p.class or ""):upper()]
                if kicker then row.kicks, row.kickKills = 2 * #parses + Hash(name) % 7, #parses end
                if boss then
                    for _, x in ipairs(parses) do if x.boss == boss then row.parse, row.amount = x.parse, x.amount end end
                else
                    row.parse, row.boss = best, bestBoss
                    for _, x in ipairs(parses) do if x.boss == bestBoss then row.amount = x.amount end end
                end
                if row.parse then out[#out + 1] = row end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.parse ~= b.parse then return a.parse > b.parse end
        return a.name < b.name
    end)
    return out
end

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

---------------------------------------------------------------------------
-- On or off: an officers' setting the whole guild shares (on unless they switch it off)
---------------------------------------------------------------------------
function Advisor.On()
    local a = FT.db and FT.db.shared.advisor
    return not (a and a.on == false)
end

function Advisor.Set(on)
    if not FT.Officers.IsMe() then return false end
    local cur = FT.db.shared.advisor
    local ts = math.max(FT.Time(), (cur and cur.ts or 0) + 1)
    FT.db.shared.advisor = { ts = ts, on = on and true or false, by = FT.Me() }
    if ts > (FT.db.shared.stamp or 0) then FT.db.shared.stamp = ts end
    Comm.Send(table.concat({ "A", tostring(ts), on and "1" or "0" }, "\t"), "GUILD")
    FT.Fire("FT_SHARED_CHANGED", "advisor")
    return true
end

Comm.On("A", function(f, sender)
    if not FT.Officers.Is(sender) then return end
    local ts = tonumber(f[2])
    local cur = FT.db.shared.advisor
    if not ts or (cur and cur.ts >= ts) then return end
    FT.db.shared.advisor = { ts = ts, on = f[3] == "1", by = FT.Roster.Short(sender) }
    FT.Fire("FT_SHARED_CHANGED", "advisor")
end)

local catchMore = Team.CatchUpMore
function Team.CatchUpMore(name, theirStamp)
    if catchMore then catchMore(name, theirStamp) end
    local a = FT.db.shared.advisor
    if a and a.ts > theirStamp then Comm.Send(table.concat({ "A", tostring(a.ts), a.on and "1" or "0" }, "\t"), "WHISPER", name) end
end

---------------------------------------------------------------------------
-- The ranking
---------------------------------------------------------------------------
-- how big an upgrade: { steps, from, to } on the BiS list, or { ilvl } when it's not on it; nil without gear
local function Upgrade(name, slug, id)
    local g = Advisor.Gear(name)
    if not g then return nil end
    local slot = SlotFor(slug, id)
    if not slot then return { none = true } end
    local list = SlotIndex()[slug or ""] and SlotIndex()[slug][slot]
    -- what they'd swap out: the worse of the two for rings and trinkets
    local cur, curRank, curLvl
    for _, s in ipairs(INV[slot] or {}) do
        local have = g.slots[s]
        local r = have and list and list[have] or 99
        if cur == nil or r > curRank then cur, curRank = have, r end
    end
    -- a BiS item they already carry counts as worn
    for _, b in ipairs(g.bag or {}) do
        local r = list and list[b]
        if r and r < curRank then curRank = r end
    end
    local newRank = list and list[id]
    if newRank then
        return { steps = (curRank == 99 and 6 or curRank) - newRank, from = curRank, to = newRank }
    end
    local a, b = ItemLevel(id), ItemLevel(cur)
    if a and b then return { ilvl = a - b } end
    if a and not cur then return { ilvl = a } end
    return { none = true }
end

local function Place(name, role)
    for i, n in ipairs(D.lists[role] or {}) do if n == name then return i, #D.lists[role] end end
end

-- every candidate for a gold item, best first: { who, score, reasons = { ... }, upgrade, place }
function Advisor.Rank(id)
    Team.Sync()
    local it = D.items[id] or Team.ItemInfo(id)
    local role = it and it.role
    local list = D.lists[role or ""] or {}
    local cands, anyWanted = {}, false
    -- only raiders who can be called for it: in this raid, and of a class it's for (Extra/Logic8)
    local ok = {}
    for _, who in ipairs(list) do ok[who] = not FT.Lab.Eligible or FT.Lab.Eligible(who, id) end
    for _, who in ipairs(list) do if ok[who] and Team.IsWanted(who, id) then anyWanted = true end end
    for _, who in ipairs(list) do
        local wanted = Team.IsWanted(who, id)
        if ok[who] and (wanted or not anyWanted) then
            local p = D.players[who] or {}
            local up = Upgrade(who, p.slug, id)
            local place, n = Place(who, role)
            local score, why = 0, {}
            -- the upgrade (up to 40)
            if not up then
                score = score + 8
                why[#why + 1] = FT.C("dim", L["gear not shared yet"])
            elseif up.steps then
                if up.steps > 0 then
                    score = score + math.min(40, up.steps * 12)
                    local from = up.from == 99 and L["off their list"] or (up.from == 1 and L["BiS"] or ("#" .. up.from .. " " .. L["BiS"]))
                    local to = up.to == 1 and L["BiS"] or ("#" .. up.to .. " " .. L["BiS"])
                    why[#why + 1] = FT.C("up", string.format(L["%s to %s"], from, to))
                else
                    why[#why + 1] = FT.C("down", L["not an upgrade"])
                    score = score - 30
                end
            elseif up.ilvl then
                if up.ilvl > 0 then
                    score = score + math.min(30, up.ilvl * 2)
                    why[#why + 1] = FT.C("up", string.format(L["+%d item levels"], up.ilvl))
                else
                    score = score - 30
                    why[#why + 1] = FT.C("down", L["not an upgrade"])
                end
            else
                why[#why + 1] = FT.C("dim", L["can't compare"])
            end
            -- attendance (up to 25)
            local total = math.max(1, D.raids or 1)
            local att = math.min(p.att or 0, total)
            score = score + 25 * att / total
            why[#why + 1] = string.format(L["%d of %d raids"], att, total)
            -- how long without an item (up to 15)
            local days = p.last and p.last[2] or 30
            score = score + 15 * math.min(days, 21) / 21
            why[#why + 1] = p.last and string.format(L["%d days since an item"], days) or L["no item yet"]
            -- gold already (10 off each)
            local golds = #(p.gold or {})
            if golds > 0 then
                score = score - 10 * golds
                why[#why + 1] = FT.C("down", string.format(golds == 1 and L["%d gold item already"] or L["%d gold items already"], golds))
            end
            -- the list (up to 20 for the top)
            if place then
                score = score + (n > 1 and 20 * (n - place) / (n - 1) or 20)
                why[#why + 1] = string.format(L["#%d on the list"], place)
            end
            if not wanted then why[#why + 1] = FT.C("dim", L["didn't mark it"]) end
            cands[#cands + 1] = { who = who, score = math.floor(score + 0.5), reasons = why, upgrade = up, place = place or 99 }
        end
    end
    table.sort(cands, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.place < b.place
    end)
    return cands
end

-- who the addon picks, and one line why
function Advisor.Pick(id)
    local r = Advisor.Rank(id)
    if not r[1] then return nil end
    local why = {}
    for i = 1, math.min(3, #r[1].reasons) do why[i] = r[1].reasons[i] end
    return r[1].who, table.concat(why, "  ·  "), r
end
