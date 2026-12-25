# Load GHCLabs in the fake WoW (wowmock.lua, from Wolf), open every page as a raider and as an officer, click
# through every mode, item, answer, list, raid, spec and popup, and print every error, any text that overlaps,
# runs out of its frame or is cut short, and any step over its time budget.
# GHC_LOOK=dark for the dark look, GHC_TEXT=2 for the largest text.
import sys, os, re
import lupa.lua51 as L51
root = sys.argv[1] if len(sys.argv) > 1 else '.'
here = os.path.dirname(os.path.abspath(__file__))
lua = L51.LuaRuntime(unpack_returned_tuples=True)
lua.execute(open(os.path.join(here, 'wowmock.lua')).read())
lua.execute(open(os.path.join(here, 'layout.lua')).read())
toc = [l.strip().replace('\\', '/') for l in open(os.path.join(root, 'GHCLabs.toc')) if l.strip() and not l.startswith('#')]
loader = lua.eval('''function(src, name, ns)
  local f, e = loadstring(src, "@" .. name)
  if not f then mock.err("load " .. name, e) return end
  mock.call("run " .. name, f, "GHCLabs", ns)
end''')
# a raid for the live parts: ten raiders, a guild, the game's loot history and its roll wording
lua.execute(r'''
mock.raid = { "Jay", "Kragg", "Shivv", "Brakk", "Mendi", "Hexxa", "Arrowyn", "Totemz", "Frostbyte", "Bloomz" }
mock.inRaid, mock.encounter = false, false
mock.sent = {}
local baseName = UnitName
function UnitName(u)
  local i = type(u) == "string" and tonumber(u:match("^raid(%d+)$"))
  if i then return mock.raid[i] end
  return baseName(u)
end
function IsInGuild() return true end
mock.rank = 1
mock.guild = { { "Jay-Doomhowl", 1, true }, { "Kragg-Doomhowl", 0, true }, { "Shivv-Doomhowl", 4, true }, { "Mendi-Doomhowl", 4, false } }
for _, n in ipairs({ "Brakk", "Hexxa", "Arrowyn", "Totemz", "Frostbyte", "Bloomz", "Aa", "Bb", "Cc", "Dd", "Ee", "Zz" }) do table.insert(mock.guild, { n .. "-Doomhowl", 4, true }) end
-- (v1.11) the rank's name matters now ("Officer" makes officers): ranks 0-1 are the leaders, 4 is Raider
function GetGuildInfo(u) if u == "player" then return "Get Some Help", (mock.rank or 4) <= 1 and "Guild Master" or "Raider", mock.rank end end
function GetNumGuildMembers() return #mock.guild end
function GetGuildRosterInfo(i) local g = mock.guild[i] if g then return g[1], "Rank", g[2], 60, "Warrior", "", "", "", g[3] end end
C_GuildInfo = { GuildRoster = function() end }
function GetInventoryItemID(_, slot) if slot == 1 then return 20000 end end
function IsModifiedClick() return mock.mod or false end
function IsInRaid() return mock.inRaid end
function IsInGroup() return mock.inRaid end
function GetHitModifier() return 6 end
function GetSpellHitModifier() return 9 end
function GetNumGroupMembers() return mock.inRaid and #mock.raid or 0 end
function GetRaidRosterInfo(i) return mock.raid[i], 0, 1, 60, "Rogue", "ROGUE" end
function GetInstanceInfo() if mock.inRaid then return "Barrow Deeps", "raid", 9, "10 Player", 10 end return "Stormwind", "none", 0, "", 5 end
function IsEncounterInProgress() return mock.encounter end
function Ambiguate(n) return (n:match("^[^-]+")) end
function InCombatLockdown() return false end
C_ChatInfo.SendAddonMessage = function(prefix, text, channel, target)
  mock.sent[#mock.sent + 1] = { prefix = prefix, text = text, channel = channel, target = target, encounter = mock.encounter }
  return true
end
mock.sam = C_ChatInfo.SendAddonMessage
Enum.EncounterLootDropRollState = { NeedMainSpec = 0, NeedOffSpec = 1, Transmog = 2, Greed = 3, NoRoll = 4, Pass = 5 }
Enum.AddOnRestrictionState = { Inactive = 0, Activating = 1, Active = 2, Deactivating = 3 }
mock.rolls = {}
function GetLootRollItemLink(id) local r = mock.rolls[id] return r and r.link end
function GetLootRollItemInfo(id) local r = mock.rolls[id] if not r then return nil end return 134400, "x", 1, 4, true, r.canNeed ~= false, true, false end
mock.myRolls = {}
function RollOnLoot(id, kind) if not mock.rolls[id] then error("no such roll") end mock.myRolls[id] = kind; mock.fire("CANCEL_LOOT_ROLL", id) end
C_LootHistory = {
  GetSortedInfoForDrop = function(enc, list) return mock.lootInfo and mock.lootInfo[list] end,
  GetInfoForEncounter = function(enc) return { encounterName = "Amethrax" } end,
  GetSortedDropsForEncounter = function(enc) local out = {} for k in pairs(mock.lootInfo or {}) do out[#out + 1] = { lootListID = k } end return out end,
}
LOOT_ROLL_ROLLED_NEED = "Need Roll - %d for %s by %s"
LOOT_ROLL_ROLLED_GREED = "Greed Roll - %d for %s by %s"
LOOT_ROLL_WON = "%s won: %s"
LOOT_ROLL_ALL_PASSED = "Everyone passed on: %s"
LOOT_ROLL_NEED = "%s has selected Need for: %s"
LOOT_ROLL_PASSED = "%s passed on: %s"
LOOT_ITEM = "%s receives loot: %s."
LOOT_ITEM_SELF = "You receive loot: %s."
ERR_TRADE_COMPLETE = "Trade complete."
mock.chat = {}
function SendChatMessage(msg, channel) mock.chat[#mock.chat + 1] = { msg = msg, channel = channel } end
mock.lootMethod = "group"
C_PartyInfo = { GetLootMethod = function() return mock.lootMethod end }
function UnitResistance(u, i) return 30, 120, 0, 0 end
''')
look, text = os.environ.get('GHC_LOOK', 'classic'), os.environ.get('GHC_TEXT', '0')
# the sample raid first (the live team takes over in the live part, below)
lua.execute('GHCLabsDB = { settings = { look = "%s", textSize = %s, cozyOnce = true, parchOnce = true, cozyAgain = true, sample = true, sampleCleared = true } }' % (look, text))
ns = lua.eval('{}')
for f in toc:
    loader(open(os.path.join(root, f), encoding='utf-8').read(), f, ns)
# no BiS lists yet (before the robot's first run): the test fixture's two made-up specs
if lua.eval('function(ns) return #ns.BiSData.specs end')(ns) == 0:
    loader(open(os.path.join(here, 'bis_fixture.lua'), encoding='utf-8').read(), 'tools/test/bis_fixture.lua', ns)
lua.execute('''
mock.fire("ADDON_LOADED", "GHCLabs")
mock.fire("PLAYER_LOGIN")
mock.fire("PLAYER_ENTERING_WORLD", true, false)
mock.run(2)
''')
script = r'''
local FT = ...
-- (Update 12) the addon shows the real guild from the start now; most of these steps were written for the made-up
-- raid until the guild has data, so they keep that (a u12 step checks the new way)
FT.SAMPLE_WHEN_EMPTY = true
FT.Team.Dirty(); FT.Team.Sync(true)
local slow = 0
local function step(name, fn) mock.call("step " .. name, fn) end
local seen, overlaps, cuts = {}, 0, 0
local function check(key, root)
  if not root then return end
  mock.layout.Settle(root)
  mock.run(0.3)
  mock.layout.Settle(root)
  local found, texts = mock.layout.Overlaps(root)
  -- GHC_SHOTS: keep where every text and box landed, for tools/test/shots.py (wireframes and dead space)
  if mock.shotsOn then
    local shot = { key = key, root = mock.layout.Rect(root), texts = {}, boxes = {} }
    for _, t in ipairs(texts) do
      shot.texts[#shot.texts + 1] = { ink = t.ink, text = t.text, size = t.f.__fsize or 12, kind = t.f.__kind, color = t.f.__tcolor }
    end
    mock.layout.Reset()
    local function walk(f)
      if f.__shown == false then return end
      local k = f.__kind or ""
      if f ~= root and (k:find("Button") or k == "EditBox" or k == "ScrollFrame" or k:find("Model") or rawget(f, "bg") or rawget(f, "ink")) then
        shot.boxes[#shot.boxes + 1] = { rect = mock.layout.Rect(f), kind = k, ink = (rawget(f, "ink") or k:find("Model")) and true or false }
      end
      for _, c in ipairs(f.__kids or {}) do walk(c) end
    end
    walk(root)
    mock.shots[#mock.shots + 1] = shot
  end
  for _, t in ipairs(texts) do
    for _, kind in ipairs({ "out", "spill", "cut" }) do
      if t[kind] and not seen[kind .. "|" .. t.text] then
        seen[kind .. "|" .. t.text] = true
        cuts = cuts + 1
        print(string.format("%s [%s] %q  in %s", kind:upper(), key, t.text:sub(1, 70), mock.layout.Where(t.f)))
      end
    end
  end
  for _, o in ipairs(found) do
    local k = o[1].text .. "|" .. o[2].text
    if not seen[k] then
      seen[k] = true
      overlaps = overlaps + 1
      print(string.format("OVERLAP [%s] %q x %q (%dx%d px)  in %s", key, o[1].text:sub(1, 50), o[2].text:sub(1, 50), o[3], o[4], mock.layout.Where(o[1].f)))
    end
  end
end
local function pick(seg, v)
  for _, b in ipairs(seg.buttons) do if b.value == v then b.onClick() end end
end

-- a raider or an officer: the guild rank decides (mock.rank), and an officer's tools on
local function role(v)
  mock.rank = (v == "officer") and 1 or 4
  mock.fire("GUILD_ROSTER_UPDATE")
  FT.SetView(v)
end
-- purples: the switchboard puts every purple in line. The tests' items are made up, so a gold star on one makes it
-- purple (and armour anyone wears) in the fake game; the star itself is parked.
mock.quality = {}
local q0 = C_Item.GetItemQualityByID
C_Item.GetItemQualityByID = function(id) return mock.quality[id] or q0(id) end
local inst0 = C_Item.GetItemInfoInstant
local function Inst(id)
  local n = type(id) == "string" and tonumber(id:match("item:(%d+)")) or tonumber(id)
  if n and mock.quality[n] and mock.quality[n] >= 4 then return n, "Armor", "Miscellaneous", "INVTYPE_CHEST", 134400, 4, 0 end
  return inst0(id)
end
C_Item.GetItemInfoInstant = Inst
GetItemInfoInstant = Inst
local function Purple(id, on) mock.quality[id] = on and 4 or nil; FT.Share.ClearQualityCache(); FT.Team.Dirty() end
-- (Update 20) the stars went: a test that wants an item in line makes it purple
FT.Share.SetStar = function(id, star) Purple(id, star == "GOLD"); return true end
-- a parked feature on for one block of tests (its code stays, so it stays tested)
local function parked(keys, fn)
  for _, k in ipairs(keys) do FT.FEATURES[k] = true end
  FT.Share.ClearQualityCache(); FT.Team.Dirty(); FT.Team.Sync(true)
  local ok, err = pcall(fn)
  for _, k in ipairs(keys) do FT.FEATURES[k] = false end
  FT.Share.ClearQualityCache(); FT.Team.Dirty(); FT.Team.Sync(true)
  if not ok then mock.err("parked " .. table.concat(keys, ","), tostring(err)) end
end
-- (v1.8) past the launch weeks unless a test says otherwise (Came geared has its own tests)
-- (v1.10) the automatic recorder stays out of the way of the other tests (its own test turns it back on)
FT.db.rec = FT.db.rec or { on = false, list = {} }
FT.db.rec.autoNever = true
-- (Update 7) raid chat is off unless an officer turns it on: off says nothing; the rest of the test has it on
step("u7: raid chat off by default", function()
  local was = #mock.chat
  local s = FT.S.raidChat
  FT.S.raidChat = nil
  FT.Auto.Say("GHC: should not be said")
  if #mock.chat ~= was then mock.err("chat", "raid chat spoke while the setting is off") end
  FT.S.raidChat = true
end)
-- (Update 8) hybrids enter the pools their own top 3 pool stats say; hunters stay physical
step("u8: hybrid pools", function()
  local A = FT.Advisor
  local function P(slug) local p = A.PoolsFor(slug) or {} return (p.phys and "P" or "") .. (p.caster and "C" or "") .. (p.healer and "H" or "") .. (p.tank and "T" or "") end
  -- (Update 21) the pools follow the sims' weights, which move: each hybrid must at least be in these (the Holy-Prot
  -- Paladin picked up the physical pool on Dec 23, when MythicSim put crit and strength in its top stats)
  local want = { ["enhancement-shaman"] = "PC", ["retribution-paladin"] = "PC", ["shockadin-paladin"] = "PC", ["protection-paladin"] = "PCT", ["holy-protection-paladin"] = "CT" }
  for slug, w in pairs(want) do
    local got = P(slug)
    for ch in w:gmatch(".") do
      if FT.SimData.weights[slug] and not got:find(ch, 1, true) then mock.err("hybrid", slug .. " enters " .. got .. ", want at least " .. w) end
    end
  end
  if A.PoolsFor("hunter") or A.PoolsFor("survival-hunter") or A.PoolsFor("fury-warrior") then mock.err("hybrid", "a non-hybrid got pools") end
  if not A.InPool({ caster = true }, "enhancement-shaman") then mock.err("hybrid", "Enhancement isn't in line for caster mail") end
  if A.InPool({ healer = true }, "retribution-paladin") then mock.err("hybrid", "Ret is in line for healer plate") end
  -- spell items: Enhancement and Ret are main users with the casters; a Fury Warrior isn't
  if A.TierOf("spell", { role = "phys", slug = "enhancement-shaman" }) ~= 1 then mock.err("hybrid", "Enhancement waits behind casters on spell items") end
  if A.TierOf("spell", { role = "phys", slug = "fury-warrior" }) ~= 9 then mock.err("hybrid", "a Fury Warrior is first on spell items") end
end)
-- (Update 8 bug check) an elixir the game hadn't loaded at login is asked for again, and counts once it answers
step("u8: item cache retry", function()
  local M = FT.Memory
  C_Item = C_Item or {}
  local was, calls = C_Item.GetItemSpell, 0
  C_Item.GetItemSpell = function(id)
    if id == 12451 then calls = calls + 1; if calls == 1 then return nil end; return "Juju Power", 16323 end
    return nil
  end
  M.SpellInfoReset()
  if M.SpellInfo()[16323] then mock.err("cache", "an unloaded item counted before it answered") end
  mock.run(6, 1)
  local x = M.SpellInfo()[16323]
  if not (x and x.kind == "elixir" and x.id == 12451) then mock.err("cache", "Juju Power never counted after the game loaded it") end
  C_Item.GetItemSpell = was
  M.SpellInfoReset()
end)
-- (Update 9) WoWSims first: its weights, its pick as the bar, its enchants, its consumables, its talents, its link
step("u9: wowsims first", function()
  local WS, S, F = FT.WowSimsData.specs, FT.SimData, FT.Factors
  local e = WS["enhancement-shaman"]
  if not e then mock.err("wowsims", "no WoWSims data for Enhancement") return end
  if S.weights["enhancement-shaman"].from ~= "WoWSims" then mock.err("wowsims", "Enhancement's weights aren't WoWSims'") end
  F.ClearLists()
  local gl = F.GearLists("enhancement-shaman")
  -- (Update 19) WoWSims' pre-raid pick is the pre-raid #1 (the raid #1 is the bar when there's a raid list)
  if not (gl and gl.head and (gl.head.pre or gl.head.bar) == e.gear.head) then mock.err("wowsims", "the head's pre-raid #1 isn't WoWSims' pick") end
  if not F.SimPick("enhancement-shaman", "head", e.gear.head) then mock.err("wowsims", "WoWSims' pick doesn't count as BiS") end
  local en = F.Enchants("enhancement-shaman")
  if not (en and en.neck and en.neck[1] == e.enchants.neck[1]) then mock.err("wowsims", "WoWSims' neck enchant isn't recommended") end
  if S.talents["enhancement-shaman"].string ~= e.talents then mock.err("wowsims", "the talent build isn't WoWSims'") end
  local list = FT.PREP.ForSpec("enhancement-shaman")
  local el = {}
  local fl
  for _, c in ipairs(list) do if c.kind == "elixir" then el[#el + 1] = c.id end; if c.kind == "flask" then fl = c.id end end
  if fl ~= e.consumes.flask[1] then mock.err("wowsims", "Enhancement's flask isn't WoWSims' pick") end
  -- (Update 19) a spec's own pick (Jay, Dec 15: Mongoose for Enhancement) comes before WoWSims' first
  local pk = FT.PREP.picks["enhancement-shaman"]
  local wantEl = pk and pk.elixir or e.consumes.elixir[1]
  if #el ~= 1 or el[1] ~= wantEl then mock.err("wowsims", "the prep list's elixir isn't the pick: " .. tostring(el[1])) end
  -- a WoWSims elixir counts for its spec even off its role's stats (Shadow Power for Enhancement)
  local useful = FT.Memory.UsefulStats("enhancement-shaman", "SHAMAN")
  if FT.Memory.CountElixirs({ { id = 9264, stats = FT.PREP.elixirs[9264] } }, useful) ~= 1 then mock.err("wowsims", "WoWSims' Shadow Power doesn't count for Enhancement") end
  local link = FT.WowSims.Link("enhancement-shaman")
  if not (link or ""):find("wowsims.com/forever/shaman/enhancement") then mock.err("wowsims", "no WoWSims link: " .. tostring(link)) end
end)
-- (Update 14) a raider on Survival Melee moves to Survival (weave), and an older copy's hello saying it is read so
step("u14: survival melee retired", function()
  local my = FT.S.mySpec
  FT.S.mySpec = "survival-melee-hunter"
  FT.WowSims.MoveRetired()
  if FT.S.mySpec ~= "survival-hunter" then mock.err("u14", "Survival Melee wasn't moved to Survival: " .. tostring(FT.S.mySpec)) end
  FT.S.mySpec = my
  local r = FT.Roster.Note("Oldcopy", "HUNTER", 60, "13", "hello", "survival-melee-hunter")
  if not (r and r.spec == "survival-hunter") then mock.err("u14", "an older copy's Survival Melee wasn't read as Survival") end
  FT.db.roster.Oldcopy = nil
end)
-- (Update 14) what counts: a flask for tanks and healers (1), two elixirs (2 each), food (2), one Blasted Lands buff,
-- a stone or oil (2); the rest of WoWSims' list is optional
step("u14: consumables", function()
  local P = FT.PREP
  if P.BlastedFor("combat-rogue") ~= 8412 then mock.err("u14", "Combat's Blasted Lands buff isn't Scorpok: " .. tostring(P.BlastedFor("combat-rogue"))) end
  -- (Update 19) healers: Gizzard Gum (Spirit), not Cerebral Cortex
  if P.BlastedFor("holy-priest") ~= 8424 then mock.err("u14", "a healer's Blasted Lands buff isn't Gizzard Gum") end
  local imb = P.ImbueFor("combat-rogue")
  if not imb or P.poisons[imb] then mock.err("u14", "Combat's stone is a poison or missing: " .. tostring(imb)) end
  if P.ImbueFor("feral-tank-druid") ~= nil then mock.err("u14", "a feral tank is asked for a weapon stone") end
  -- (Update 15) Brilliant Mana Oil isn't sold anywhere: the next best, Lesser Mana Oil
  if P.ImbueFor("holy-paladin") ~= 20747 then mock.err("u14", "a Holy Paladin isn't asked for Lesser Mana Oil") end
  for _, s in ipairs({ "holy-paladin", "restoration-druid", "affliction-warlock", "holy-priest" }) do
    for _, c in ipairs(P.ForSpec(s)) do if P.offMarket[c.id] then mock.err("u15", s .. " is asked for an item nobody sells: " .. c.id) end
      if c.kind == "food" and c.need ~= 10 then mock.err("u15", "food isn't 10") end end
  end
  if P.elixirs[8412] or P.elixirs[8410] then mock.err("u14", "a Blasted Lands buff still counts as an elixir") end
  local w = FT.Memory.Wants("combat-rogue")
  if not (w.flask and w.blasted and w.imbue and w.elixirs == 1) then mock.err("u14", "Combat's wants are wrong") end
  local pr = FT.Control.Prep()
  local kinds, opt = {}, {}
  for _, s in ipairs(pr.sockets) do kinds[#kinds + 1] = s.kind .. ":" .. tostring(s.want) end
  for _, o in ipairs(pr.optional or {}) do opt[o.kind] = true end
  local k = table.concat(kinds, ",")
  -- (Update 15) one of each
  if k:gsub("imbue:1", "") ~= "flask:1,elixir:1,food:10,blasted:1," and k ~= "flask:1,elixir:1,food:10,blasted:1" then mock.err("u14", "the slots aren't right: " .. k) end
  if not (opt.extra or opt.potion) then mock.err("u14", "the optional list is empty") end
end)
-- (Update 16) our Warcraft Logs parses: names matched the way the addon keys raiders, the last 16 kills, healers by
-- their healing, and the Parses factor reading them first
step("u16: Warcraft Logs parses", function()
  local W, F = FT.WCL, FT.Factors
  local d0 = FT.WCLData
  FT.WCLData = { updated = "2026-12-11 10:00", players = {
    ["Kragg Stonefist"] = { class = "Warrior", kills = { { "bd", "A", 1, "dps", "Fury", 40 }, { "bd", "B", 2, "dps", "Fury", 60 }, { "hyjal", "C", 3, "dps", "Fury", 80 } } },
    ["Mendi Brightwater"] = { class = "Priest", kills = { { "bd", "A", 1, "dps", "Holy", 5 }, { "bd", "A", 1, "hps", "Holy", 90 } } },
    ["Big Jakey"] = { class = "Mage", kills = { { "bd", "A", 1, "dps", "Arcane", 64 } } },
    ["Big Other"] = { class = "Mage", kills = { { "bd", "A", 1, "dps", "Frost", 10 } } },
  } }
  if W.Name("Kragg") ~= "Kragg Stonefist" then mock.err("u16", "a first name didn't find its Warcraft Logs name") end
  if W.Name("Big") ~= nil then mock.err("u16", "a first name two players share was guessed") end
  if W.Name("Big Jakey") ~= "Big Jakey" then mock.err("u16", "a full name didn't match") end
  if W.Name("Nobody") ~= nil then mock.err("u16", "a raider with no logs matched someone") end
  local v, k = W.Average("Kragg")
  if not (v == 60 and k == 3) then mock.err("u16", "Kragg's average isn't 60 from 3 kills: " .. tostring(v) .. " " .. tostring(k)) end
  local r = W.Recent("Kragg", 16)
  if r[1].parse ~= 80 then mock.err("u16", "the newest kill isn't first") end
  if select(1, W.Average("Mendi", true)) ~= 90 then mock.err("u16", "a healer didn't read their healing parse") end
  if select(1, W.Average("Mendi", false)) ~= 5 then mock.err("u16", "a damage reader got the healing parse") end
  local live0 = FT.Data.live
  FT.Data.live = true
  local p, n, from = F.Parse("Kragg")
  if not (p == 60 and n == 3 and from == "wcl") then mock.err("u16", "the Parses factor didn't use Warcraft Logs: " .. tostring(p) .. " " .. tostring(from)) end
  FT.Data.live = live0
  -- (Update 21) parses decide nothing: no ranking reads them
  if F.ParsesCount() then mock.err("u16", "parses still count for a ranking") end
  -- the officer flag: a damage dealer at the very bottom of their spec over 8+ kills; never tanks or healers
  local low = {}
  for i = 1, 9 do low[i] = { "bd", "A", i, "dps", "Fury", 4 } end
  FT.WCLData = { players = { ["Lowe Dps"] = { class = "Warrior", kills = low }, ["Kragg Stonefist"] = { class = "Warrior", kills = { { "bd", "A", 1, "dps", "Fury", 3 } } } } }
  if not W.Flag("Lowe", "melee") then mock.err("u16", "a damage dealer at the bottom over 9 kills wasn't flagged") end
  if W.Flag("Lowe", "tank") or W.Flag("Lowe", "healer") then mock.err("u16", "a tank or healer was flagged") end
  if W.Flag("Kragg", "melee") then mock.err("u16", "one low kill was flagged") end
  FT.WCLData = d0
  if W.Name("Kragg") then mock.err("u16", "old data stayed after it changed") end
end)

-- (Update 15) a 40-player raid runs its own loot system: GHCLabs records nothing there and makes no calls
step("u15: 40-player raid", function()
  local gi0 = GetInstanceInfo
  GetInstanceInfo = function() return "Some Lair", "raid", 9, "40 Player", 40 end
  local _, kind = FT.Instance()
  if kind ~= "none" then mock.err("u15", "a 40-player raid counts as a guild raid") end
  if FT.Loot.Recording() then mock.err("u15", "loot is recorded in a 40-player raid") end
  if FT.ItemBook and FT.ItemBook.Recording and FT.ItemBook.Recording() then mock.err("u15", "the item log records in a 40-player raid") end
  GetInstanceInfo = function() return "Hyjal Summit", "raid", 9, "20 Player", 20 end
  local _, k2 = FT.Instance()
  if k2 ~= "raid" then mock.err("u15", "Hyjal isn't a guild raid") end
  GetInstanceInfo = gi0
end)

-- (Update 15) the fit engine: profiles learned for every spec; last night's five Barrow Deeps drops (their stats as
-- the game gave them, from Jay's saved raid log) go where Jay said; the advisor puts everyone else out
step("u15: fit engine", function()
  local Fit, data = FT.Fit, FT.FitData
  local n = 0
  for s, p in pairs(data and data.profiles or {}) do
    n = n + 1
    if not (p.class and p.own and p.stats) then mock.err("u15", "profile without class, own or stats: " .. s) end
  end
  if n < 25 then mock.err("u15", "only " .. n .. " spec profiles") end
  local raid = { Love = "feral-dps-druid", Pretty = "restoration-druid", Jolly = "combat-rogue", ["Biggay Wolf"] = "enhancement-shaman",
    Skitty = "protection-warrior", Wooli = "restoration-shaman", Butane = "survival-hunter", Petco = "survival-hunter",
    ["Big Jakey"] = "arcane-mage", Odinsblade = "holy-priest", Tellin = "shadow-priest" }
  local drops = {
    { 278616, "INVTYPE_WAIST", 2, { ITEM_MOD_STRENGTH_SHORT = 14, ITEM_MOD_STAMINA_SHORT = 14, ITEM_MOD_INTELLECT_SHORT = 13, ITEM_MOD_AGILITY_SHORT = 13, ITEM_MOD_EXPERTISE_RATING_SHORT = 9, RESISTANCE0_NAME = 111 }, "Love" },
    { 279496, "INVTYPE_FEET", 4, { ITEM_MOD_SPELL_HEALING_DONE_SHORT = 66, ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 22, ITEM_MOD_STAMINA_SHORT = 15, ITEM_MOD_INTELLECT_SHORT = 14, RESISTANCE0_NAME = 581 }, nil },
    { 278992, "INVTYPE_SHIELD", 6, { ITEM_MOD_DODGE_RATING_SHORT = 12, ITEM_MOD_STAMINA_SHORT = 15, ITEM_MOD_NATURE_RESISTANCE_SHORT = 10, ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 6, RESISTANCE0_NAME = 2468 }, "Skitty" },
    { 278931, "INVTYPE_CHEST", 3, { ITEM_MOD_CRIT_RATING_SHORT = 7, ITEM_MOD_STAMINA_SHORT = 23, ITEM_MOD_INTELLECT_SHORT = 23, ITEM_MOD_SPELL_POWER_SHORT = 27, RESISTANCE0_NAME = 416 }, "Biggay Wolf" },
    { 279494, "INVTYPE_WRIST", 3, { ITEM_MOD_CRIT_RATING_SHORT = 14, ITEM_MOD_STAMINA_SHORT = 11, ITEM_MOD_INTELLECT_SHORT = 12, ITEM_MOD_SPELL_POWER_SHORT = 16, RESISTANCE0_NAME = 208 }, "Biggay Wolf" },
  }
  local book = FT.db.itemBook
  FT.db.itemBook = { items = {}, kills = {} }
  for _, d in ipairs(drops) do
    FT.db.itemBook.items[d[1]] = { stats = d[4] }
    mock.items[d[1]] = { equip = d[2], class = 4, sub = d[3] }
    local cands = {}
    for who, slug in pairs(raid) do cands[#cands + 1] = { who = who, slug = slug } end
    table.sort(cands, function(a, b) return a.who < b.who end)
    local g = FT.Advisor.FitGate(d[1], cands)
    if not g then mock.err("u15", d[1] .. ": the fit engine couldn't read it") else
      local inn = {}
      for _, c in ipairs(cands) do if not c.out then inn[#inn + 1] = c.who end end
      local got = table.concat(inn, ",")
      if d[5] == nil then
        if not g.none or got ~= "" then mock.err("u15", d[1] .. " should be disenchanted, main users: " .. got) end
        local line = FT.Advisor.DisenchantLine({ disenchant = g.none, forWhom = g.forWhom })
        if not line:find("Holy Paladin") then mock.err("u15", "the Sabatons' disenchant line doesn't say it's a Holy Paladin item: " .. line) end
      elseif got ~= d[5] then mock.err("u15", d[1] .. " should go to " .. d[5] .. ", main users: " .. got) end
      for _, c in ipairs(cands) do
        if c.out and not (c.out:find("uses only") or c.out:find("not who it's for") or c.out:find("can't use")) then mock.err("u15", "odd reason: " .. c.out) end
      end
    end
    mock.items[d[1]] = nil
  end
  FT.db.itemBook = book
  -- a mage can't wear mail; a druid can't equip a sword; anyone can wear a cloak
  local st = { int = 20, spelldmg = 20, healing = 20 }
  if Fit.CanEquip({ slot = 5, armor = 3 }, "MAGE") then mock.err("u15", "a mage can wear mail") end
  if Fit.CanEquip({ slot = 13, weapon = 9, hand = 2 }, "DRUID") then mock.err("u15", "a druid can wear a sword") end
  if not Fit.CanEquip({ slot = 4, armor = 1 }, "WARRIOR") then mock.err("u15", "a warrior can't wear a cloak") end
  -- a pure healing item: healers only; a flat spell power item: casters first, healers waste most of it
  local m = Fit.Mains({ healing = 60, int = 15 }, { slot = 6, armor = 1 }, { "holy-priest", "fire-mage" }, data.profiles)
  if not (m[1] and m[1][1] == "holy-priest" and #m == 1) then mock.err("u15", "a healing bracer went to " .. tostring(m[1] and m[1][1])) end
end)
-- (Update 13) the raid item log: a boss's drop seen two ways counts once; trash after the boss window; nothing in
-- test mode or outside a raid; the export reads back
step("u13: raid item log", function()
  local B = FT.ItemBook
  local saved, inRaid, li = FT.db.itemBook, mock.inRaid, LOOT_ITEM
  local kills0 = {}
  for i, x in ipairs(FT.db.kills or {}) do kills0[i] = x end
  FT.db.itemBook = nil
  mock.inRaid = false
  B.Saw(19019, nil, "chat", "Kragg")
  if B.Count() ~= 0 then mock.err("u13", "logged an item outside a raid") end
  mock.inRaid = true
  FT.Fire("ENCOUNTER_END", 1, "Chillhowl", 9, 10, 1)
  B.Saw(19019, nil, "roll")
  B.Saw(19019, nil, "chat", "Kragg")
  B.Saw(18205, nil, "chat", "Shivv")
  local T = B.Tables()
  local bt = T["bd"] and T["bd"]["Chillhowl"]
  if not (bt and bt.kills == 1 and bt.items[19019] == 1 and bt.items[18205] == 1) then mock.err("u13", "the boss's drops weren't counted once each") end
  -- "X receives loot" lines
  LOOT_ITEM = "%s receives loot: %s."
  B.OnLootLine("Mendi receives loot: |cffa335ee|Hitem:17078::::::::60:::::|h[Sapphiron Drape]|h|r.")
  local k = FT.db.itemBook.kills[#FT.db.itemBook.kills]
  if not (k.items[17078] == 1 and k.got[17078] and k.got[17078][1] == "Mendi") then mock.err("u13", "a loot line wasn't logged with who got it") end
  -- test mode logs nothing
  FT.Test.on = true
  B.Saw(12345, nil, "chat")
  FT.Test.on = false
  if FT.db.itemBook.items[12345] then mock.err("u13", "test mode logged an item") end
  local text = B.Export()
  if not (text:find("%[19019%]") and text:find('%["Chillhowl"%] = { kills = 1')) then mock.err("u13", "the export is missing the drops") end
  B.Show()
  FT.db.itemBook, mock.inRaid, LOOT_ITEM = saved, inRaid, li
  FT.db.kills = kills0
end)
-- (Update 12) real data from the start: no made-up raiders unless asked; testing's calls and practice drops cleared
step("u12: real data only", function()
  local hl, sw, smp = FT.Team.HasLive, FT.SAMPLE_WHEN_EMPTY, FT.S.sample
  FT.Team.HasLive = function() return false end
  FT.SAMPLE_WHEN_EMPTY, FT.S.sample = nil, nil
  if not FT.Team.Live() then mock.err("u12", "an empty guild still shows the made-up raid") end
  FT.S.sample = true
  if FT.Team.Live() then mock.err("u12", "Show the sample raid doesn't show it") end
  FT.Team.HasLive, FT.SAMPLE_WHEN_EMPTY, FT.S.sample = hl, sw, smp
end)
-- (Update 19) the score's BiS is the raid's: WoWSims' raid set, else wowtbc.gg's T1, else pre-raid
step("u19: raid BiS", function()
  local F = FT.Factors
  local ws = FT.WowSims.Spec("marksmanship-hunter")
  if not (ws and ws.raid and ws.raid.head) then mock.err("u19bis", "no WoWSims raid set for MM hunter") return end
  if F.BisId("marksmanship-hunter", "head") ~= ws.raid.head then mock.err("u19bis", "MM hunter's BiS isn't WoWSims' raid set") end
  local t1 = FT.BiSData.lists["holy-priest"] and FT.BiSData.lists["holy-priest"].t1
  local want = t1 and t1.head and t1.head[1] and t1.head[1][1]
  if not want then mock.err("u19bis", "no T1 list for holy priest") return end
  if F.BisId("holy-priest", "head") ~= want then mock.err("u19bis", "holy priest's BiS isn't wowtbc.gg's T1") end
end)
-- (Update 19, Jay) coming to raid in trash doesn't win more: Upgrade and BiS count from the pre-raid #1
step("u19: trash gear floor", function()
  local F, A, D = FT.Factors, FT.Advisor, FT.Data
  local slug = "arms-warrior"
  F.ClearLists(); F.ClearCredit()
  local gl = F.GearLists(slug)
  local sl, o
  for _, x in ipairs({ "head", "chest", "legs", "hands", "shoulder", "feet", "waist", "wrist", "back", "neck" }) do
    -- (a slot whose pre-raid #1 doesn't count in full on the raid list: WoWSims' raid sets keep some pre-raid pieces)
    if gl and gl[x] and gl[x].pre and ((gl[x].credit or {})[gl[x].pre] or 0) < 1 then sl, o = x, gl[x]; break end
  end
  if not o then mock.err("u19floor", "no slot with a pre-raid #1 under a raid #1 for Arms") return end
  -- made-up stats: raid #1 120, pre-raid #1 100, a near pre-raid piece 98, trash 50
  local ss0 = A.StatScore
  local NEAR, TRASH = 990001, 990002
  local val = { [o.bar] = 120, [o.pre] = 100, [NEAR] = 98, [TRASH] = 50 }
  A.StatScore = function(id) return val[id] end
  F.ClearCredit()
  local fl = F.Floor(slug, sl)
  if fl ~= 100 then mock.err("u19floor", "the floor isn't the pre-raid #1's stats (" .. sl .. "): " .. tostring(fl)) end
  -- Gear and enchants: raid #1 full, pre-raid #1 half, as good by its stats half, trash nothing
  local c1, c2, c3, c4 = F.SlotCredit(slug, sl, o.bar), F.SlotCredit(slug, sl, o.pre), F.SlotCredit(slug, sl, NEAR), F.SlotCredit(slug, sl, TRASH)
  if c1 ~= 1 or c2 ~= 0.5 or c3 ~= 0.5 or c4 ~= 0 then mock.err("u19floor", string.format("credits %s %s %s %s, not 1 0.5 0.5 0", c1, c2, c3, c4)) end
  A.StatScore = ss0
  F.ClearCredit()
  -- the shortlist reads a trash wearer's upgrade from pre-raid BiS
  local S = FT.Score
  if S.Up({ up = 80, upScore = 2 }) ~= S.Up({ up = 2 }) then mock.err("u19floor", "the floored upgrade isn't what the shortlist reads") end
  -- the shortlist: someone in trash doesn't push the others off it
  local Rank0 = A.Rank
  A.Rank = function()
    local r = FT.Score.Decide({ { who = "Tr", up = 90, upScore = 8 }, { who = "Ok", up = 7 }, { who = "Ok2", up = 6 } })
    local rows = {}
    for _, c in ipairs(r.ranked) do rows[#rows + 1] = c end
    rows.list, rows.officer, rows.top = r.list, r.officer, r.top
    return rows
  end
  local ok, sl = pcall(FT.ML.Shortlist, 1)
  A.Rank = Rank0
  if not ok then mock.err("u19floor", "the roll list broke: " .. tostring(sl))
  elseif #sl.list + #(sl.sitting or {}) < 3 then mock.err("u19floor", "trash gear pushed others off the roll list: " .. #sl.list .. " on it") end
end)
-- (Update 11) a 2nd or 3rd BiS costs nothing; a listed piece in your bags counts like one you wear
step("u11: top 3 in full, bags count", function()
  local F, slug = FT.Factors, "combat-rogue"
  F.ClearLists(); F.ClearCredit()
  local lists = FT.BiSData.lists[slug]
  -- (Update 19) the raid list is the bar now
  local g = lists and (lists.t1 or lists["pre-raid-realistic"] or lists["pre-raid"])
  local chest = g and g.chest
  if not (chest and chest[3]) then mock.err("u11", "no chest list to test with") return end
  local gl = F.GearLists(slug)
  for i = 2, 3 do
    local id = chest[i][1]
    if id ~= gl.chest.bar and (gl.chest.credit[id] or 0) < 1 then mock.err("u11", "the chest's #" .. i .. " doesn't count in full") end
  end
  local id3 = chest[3][1]
  local _, how = F.SlotWhy(slug, "chest", id3)
  if id3 ~= gl.chest.bar and not tostring(how):find("counts in full") then mock.err("u11", "the #3 doesn't say it counts in full: " .. tostring(how)) end
  -- carried, not worn
  local D = FT.Data
  local me = D.me
  local p = D.players[me]
  local oldSlug, oldGear, oldSeen = p.slug, FT.db.gear[me], FT.db.gearSeen and FT.db.gearSeen[me]
  p.slug = slug
  if FT.db.gearSeen then FT.db.gearSeen[me] = nil end
  Purple(id3, true)
  FT.db.gear[me] = { ts = FT.Time(), slug = slug, slots = { [1] = 1 }, bag = { id3 }, ench = {} }
  local live0 = D.live
  D.live = true
  local _, _, _, det = F.Geared(me, true)
  D.live = live0
  if not (det and det.items.chest == id3 and (det.slots.chest or 0) >= 1) then mock.err("u11", "a BiS chest in your bags doesn't count") end
  Purple(id3, false)
  p.slug, FT.db.gear[me] = oldSlug, oldGear
  if FT.db.gearSeen then FT.db.gearSeen[me] = oldSeen end
  F.ClearLists(); F.ClearCredit()
end)
-- (Update 7) a raider's test panel: the loot drops only
step("u7: raider test panel", function()
  local isMe = FT.Officers.IsMe
  FT.Officers.IsMe = function() return false end
  FT.TestPanel.Show()
  local f = FT.TestPanel.Frame()
  local shown = 0
  for _, b in ipairs({ f:GetChildren() }) do
    local t = b.label and b.label:GetText()
    if b:IsShown() and t and (t:find("Play a full raid night") or t:find("Message check") or t:find("Boss kill")) then mock.err("test", "a raider sees " .. t) end
  end
  f:Hide()
  FT.Test.Stop()
  FT.Officers.IsMe = isMe
end)
check("u7 raider test", GHCLabsFrame)
step("slash", function() SlashCmdList["GHCLABS"]("") end)
mock.run(1)
local D = FT.Data
for _, view in ipairs({ "raider", "officer" }) do
  step("view " .. view, function() role(view) end)
  if FT.Lab.Officer() ~= (view == "officer") then mock.err("officer", view .. ": officer tools are " .. tostring(FT.Lab.Officer())) end
  for _, key in ipairs({ "home", "loot", "history", "rules", "raiders", "everyone", "gear", "bis", "prep", "table", "mine",
      "officer", "now", "bank", "advisor", "oraiders", "settings", "roster", "people" }) do
    step(view .. " page " .. key, function() FT.Show(key) end)
    check(view .. " " .. key, GHCLabsFrame)
  end
  -- (Update 20) pages that went open what took their place
  for _, key in ipairs({ "tonight", "next", "lists", "board", "profile", "calls", "olists", "week", "bring", "lootwin" }) do
    step(view .. " old page " .. key, function() FT.Show(key) end)
  end
  for _, v in ipairs({ "roster", "everyone" }) do
    step(view .. " raiders " .. v, function() FT.Show("raiders"); FT.Pages.raiders.Pick(v) end)
    check(view .. " raiders " .. v, GHCLabsFrame)
  end
  -- the gold advisor on the sample raid: made-up gear, a ranking with reasons
  local adv = FT.Advisor.Rank(12590)
  if #adv < 1 or adv[1].excluded or #adv[1].reasons < 1 then mock.err("advisor", "the sample ranking for Felstriker is thin: " .. #adv) end
  -- the star tooltip, the rules
  step(view .. " star tip", function() FT.Lab.StarTip(GHCLabsFrame, "GOLD"); FT.Lab.StarTip(GHCLabsFrame, "SILVER") end)
  step(view .. " rules", function() FT.Show("rules") end)
  check(view .. " rules", GHCLabsFrame)
  -- Raid: its parts
  for _, v in ipairs({ "raiders", "table", "mine", "history" }) do
    step(view .. " loot " .. v, function() FT.Show("loot"); pick(FT.Pages.loot.seg, v) end)
    check(view .. " loot " .. v, GHCLabsFrame)
  end
  -- Loot table: every raid, where you'd stand on each item
  for _, k in ipairs(D.raidOrder) do
    step(view .. " raid " .. k, function() FT.Show("table"); pick(FT.Pages.table.seg, k) end)
    check(view .. " raid " .. k, GHCLabsFrame)
  end
  step(view .. " loot table rows", function()
    local P = FT.Pages.table
    for _, r in ipairs(P.list.items or {}) do if r.id then P.list.opts.onEnter(GHCLabsFrame, r) end end
  end)
  -- BiS: every slot of the panel
  step(view .. " bis slots", function()
    FT.Show("bis")
    for _, b in ipairs(FT.Pages.bis.slots) do b:GetScript("OnClick")(b); b:GetScript("OnEnter")(b) end
  end)
  check(view .. " bis", GHCLabsFrame)
  -- History: both views
  for _, v in ipairs({ "loot", "att" }) do
    step(view .. " history " .. v, function() FT.Show("history"); pick(FT.Pages.history.seg, v) end)
    check(view .. " history " .. v, GHCLabsFrame)
  end
end
-- BiS: every class icon, every spec button, every phase
for _, cb in ipairs(FT.Pages.bis.classBtns) do
  step("bis class " .. cb.class, function() FT.Show("bis"); cb:GetScript("OnClick")(cb) end)
  local seg = FT.Pages.bis.specSegs[cb.class]
  if not (seg and seg:IsShown()) then mock.err("bis", cb.class .. ": its specs don't show") end
  for _, b in ipairs(seg and seg.buttons or {}) do
    step("bis spec " .. tostring(b.value), function() b.onClick() end)
    for _, ph in ipairs(FT.BiSData.phases) do
      step("bis phase " .. ph, function() pick(FT.Pages.bis.phase, ph) end)
      check("bis " .. tostring(b.value) .. " " .. ph, GHCLabsFrame)
      if #FT.Pages.bis.list.items == 0 then mock.err("bis", tostring(b.value) .. " " .. ph .. ": the head slot is empty") end
    end
  end
end
-- BiS search and only-missing
step("bis search", function()
  FT.Show("bis")
  local first = FT.BiSData.items[FT.BiSData.lists[FT.BiSData.specs[1][1]][FT.BiSData.phases[1]]["head"][1][1]]
  FT.Pages.bis.search:SetText(first[1]:sub(1, 6))
  FT.Pages.bis.search:GetScript("OnTextChanged")(FT.Pages.bis.search, true)
  if #FT.Pages.bis.list.items == 0 then mock.err("bis search", "nothing found for " .. first[1]:sub(1, 6)) end
  if not FT.Pages.bis.list.items[1].search then mock.err("bis search", "the list isn't showing search results") end
end)
check("bis search", GHCLabsFrame)
step("bis search back", function() FT.Pages.bis.SelectSlot("chest") end)
if FT.Pages.bis.query then mock.err("bis search", "picking a slot didn't leave the search") end
step("bis only missing", function() FT.Pages.bis.missing:GetScript("OnClick")(FT.Pages.bis.missing) end)
check("bis only missing", GHCLabsFrame)
step("bis try it on", function() FT.Pages.bis.try.onClick(FT.Pages.bis.try); FT.Pages.bis.mine.onClick(FT.Pages.bis.mine) end)
step("bis shift-click", function() mock.mod = true; FT.Pages.bis.list.opts.onClick(FT.Pages.bis.list.items[1]); mock.mod = false end)
-- (v1.11) another spec's list says whose it is, with the way back; the enchants view lists every slot's enchant
step("bis other spec", function()
  FT.Show("bis")
  local B = FT.Pages.bis
  local my = FT.Team.MySpec()
  local other
  for _, sp in ipairs(FT.BiSData.specs) do if sp[1] ~= my and not other then other = sp end end
  local cb
  for _, b in ipairs(B.classBtns) do if b.class == other[2] then cb = b end end
  cb:GetScript("OnClick")(cb)
  for _, b in ipairs(B.specSegs[other[2]].buttons) do if b.value == other[1] then b.onClick() end end
end)
check("bis other spec", GHCLabsFrame)
do
  local B = FT.Pages.bis
  if FT.Team.MySpec() and not B.back:IsShown() then mock.err("bis", "no way back to my spec on another spec's list") end
  if not (B.slotTitle:GetText() or ""):find(" ") then mock.err("bis", "another spec's list doesn't say whose it is") end
end
step("bis enchants view", function() local B = FT.Pages.bis; B.ench.onClick(B.ench) end)
check("bis enchants", GHCLabsFrame)
do
  local B = FT.Pages.bis
  local items = B.list.items
  if #items == 0 or not items[1].ench then mock.err("bis", "the enchants view lists no enchants") end
  if (B.ench.label:GetText() or "") ~= "Items" then mock.err("bis", "the enchants button doesn't offer the way back") end
end
step("bis back to mine", function() local B = FT.Pages.bis; if B.back:IsShown() then B.back.onClick(B.back) end end)
check("bis enchants mine", GHCLabsFrame)
do
  local B = FT.Pages.bis
  if FT.Team.MySpec() and B.back:IsShown() then mock.err("bis", "Back to my spec is still shown on my spec") end
  if #B.list.items > 0 and not B.list.items[1].ench then mock.err("bis", "switching spec left the enchants view") end
end
-- (v1.11) gear points: every slot and enchant with what it adds; the rows add up; Share now; Me's Gear row opens it
step("bis gear points", function() FT.Pages.bis.OpenGearPoints() end)
check("bis gear points", GHCLabsFrame)
do
  local B = FT.Pages.bis
  if FT.Team.MySpec() then
    local items = B.list.items
    local gp = FT.Factors.GearPoints(FT.Data.me)
    if gp and (#items == 0 or not items[1].kind) then mock.err("bis", "gear points lists nothing") end
    if gp then
      local sum = 0
      for _, r in ipairs(gp.rows) do sum = sum + r.points end
      local share = FT.Factors.Geared(FT.Data.me, true)
      if math.abs(sum - share * gp.weight) > 0.05 then mock.err("bis", "gear points don't add up to Gear and enchants: " .. sum .. " vs " .. share * gp.weight) end
      if not B.share:IsShown() then mock.err("bis", "no Share my gear now on gear points") end
    end
    if (B.points.label:GetText() or "") ~= "Items" then mock.err("bis", "the gear points button doesn't offer the way back") end
  end
end
step("bis gear points share", function() local B = FT.Pages.bis; B.share.onClick(B.share); B.share.onClick(B.share) end)
step("bis gear points row", function()
  local B = FT.Pages.bis
  if B.list.items[1] then B.list.opts.onEnter(B.list.rows and B.list.rows[1] or GHCLabsFrame, B.list.items[1]); B.list.opts.onClick(B.list.items[1])
  elseif (B.points.label:GetText() or "") == "Items" then B.points.onClick(B.points) end
end)
step("bis enchant row click", function()
  local B = FT.Pages.bis
  local r = B.list.items[1]
  if r and r.ench then B.list.opts.onClick(r) end
  if B.list.items[1] then B.list.opts.onEnter(B.list.rows and B.list.rows[1] or GHCLabsFrame, B.list.items[1]) end
end)
do
  if FT.Pages.bis.list.items[1] and FT.Pages.bis.list.items[1].ench then mock.err("bis", "clicking an enchant didn't open its slot") end
end
-- officer actions: the raider card, a BiS change, raid times, a history fix
step("officer", function() role("officer") end)
step("raider card", function()
  FT.OpenRaider("Kragg")
  if FT.Pages.oraiders.selected ~= "Kragg" then mock.err("raider card", "a name didn't open their card") end
  FT.OpenProfile(D.me)
end)
check("officer raiders", GHCLabsFrame)
-- an officer's BiS pick: the second item becomes the best, shared with the guild; then back to wowtbc.gg's
step("bis pick", function()
  FT.Show("bis"); FT.Pages.bis.SelectSlot("head")
  local second = FT.Pages.bis.list.items[2]
  local before = #mock.sent
  FT.Pages.bis.list.opts.onClick(second)
  if FT.Pages.bis.list.items[1].id ~= second.id then mock.err("bis pick", "the officer's pick isn't first") end
  mock.run(2)
  local sent
  for i = before + 1, #mock.sent do if mock.sent[i].text:find("^B\t") and mock.sent[i].channel == "GUILD" then sent = true end end
  if not sent then mock.err("bis pick", "the pick wasn't sent to the guild") end
end)
check("bis picked", GHCLabsFrame)
step("bis pick reset", function() FT.Pages.bis.reset.onClick(FT.Pages.bis.reset) end)
-- an officer sets the raid times (Update 9: on the Raid tab's Next raid card)
step("raid times", function()
  FT.Show("roster")
  FT.Pages.home.raid.set.onClick(FT.Pages.home.raid.set)
  for _, c in ipairs(GHCLabsTimes.days) do if c.wday == 3 or c.wday == 5 then c:SetChecked(true) end end
  GHCLabsTimes.hour:SetValue(7); GHCLabsTimes.min:SetValue(30); GHCLabsTimes.ampm:SetValue("pm")
  GHCLabsTimes.save.onClick(GHCLabsTimes.save)
  local sc = FT.Share.Schedule()
  if not (sc and #sc.slots == 2) then mock.err("raid times", "not saved") end
  local wd, h, m = FT.Share.ToLocal(sc.slots[1])
  if wd ~= 3 or h ~= 19 or m ~= 30 then mock.err("raid times", "Tue 7:30 pm came back as " .. wd .. " " .. h .. ":" .. m) end
  if not FT.Share.NextRaid() then mock.err("raid times", "no next raid") end
end)
check("raid times popup", GHCLabsTimes)
check("home with raid times", GHCLabsFrame)
step("history fix", function() FT.Show("history"); pick(FT.Pages.history.seg, "loot"); FT.Pages.history.loot.list.opts.onClick(D.history[1]) end)
step("history fix ok", function() GHCLabsConfirm.input:SetText("Kragg"); GHCLabsConfirm.ok.onClick(GHCLabsConfirm.ok) end)
check("history fixed", GHCLabsFrame)
if not D.history[1].edited then mock.err("history", "the fix wasn't marked") end
-- a raider can't change anything
step("raider", function() role("raider") end)
-- tooltips
step("tips", function()
  FT.Lab.ItemTip(GHCLabsFrame, 12590)
  for who in pairs(D.players) do FT.Lab.PlayerTip(GHCLabsFrame, who) end
end)
-- (v1.9) shift-right-click: officer tools (a plain right-click is the recorder)
local function ShiftRight() local s0 = IsShiftKeyDown; IsShiftKeyDown = function() return true end
  GHCLabsMinimapButton:GetScript("OnClick")(GHCLabsMinimapButton, "RightButton"); IsShiftKeyDown = s0 end
step("minimap as raider", function() ShiftRight() end)
if FT.Lab.Officer() then mock.err("minimap", "a raider got officer tools from the minimap") end
step("minimap as officer", function() role("officer"); FT.SetView("raider"); ShiftRight() end)
if not FT.Lab.Officer() then mock.err("minimap", "an officer's shift-right-click didn't turn the tools on") end
step("minimap open", function() GHCLabsFrame:Hide(); GHCLabsMinimapButton:GetScript("OnClick")(GHCLabsMinimapButton, "LeftButton") end)
if not GHCLabsFrame:IsShown() then mock.err("minimap", "click didn't open the window") end
step("minimap tip", function() GHCLabsMinimapButton:GetScript("OnEnter")(GHCLabsMinimapButton) end)

-- The live parts: hellos, a fight (messages wait), a boss kill (attendance), group loot (both ways in)
step("live: logged in", function()
  mock.run(10)
  local hello
  for _, m in ipairs(mock.sent) do if m.text:find("^H\t") and m.channel == "GUILD" then hello = m end end
  if not hello then mock.err("hello", "no hello to the guild after logging in") end
  if FT.Roster.Count() ~= 1 then mock.err("roster", "you should be on the list, count " .. FT.Roster.Count()) end
end)
step("live: others say hello", function()
  for i, who in ipairs({ "Kragg-Doomhowl", "Shivv-Doomhowl", "Mendi-Doomhowl" }) do
    mock.fire("CHAT_MSG_ADDON", "GHCLabs", "H\t0." .. (i == 1 and "9" or "2") .. "\tWARRIOR\t60", "GUILD", who)
  end
  mock.fire("CHAT_MSG_ADDON", "OtherAddon", "H\t9\tMAGE\t60", "GUILD", "Nope-Doomhowl")
  mock.run(12)
  if FT.Roster.Count() ~= 4 then mock.err("roster", "expected 4 raiders, got " .. FT.Roster.Count()) end
  if FT.db.roster["Nope"] then mock.err("roster", "another addon's message was taken as a hello") end
end)
step("live: everyone page", function() FT.Show("everyone") end)
check("everyone", GHCLabsFrame)
if #FT.Pages.raiders.every.list.items ~= 4 then mock.err("everyone", "the list shows " .. #FT.Pages.raiders.every.list.items) end
step("live: a fight holds messages", function()
  mock.inRaid = true
  mock.fire("GROUP_ROSTER_UPDATE")
  mock.encounter = true
  mock.fire("ENCOUNTER_START", 3001, "Amethrax", 9, 10)
  local before = #mock.sent
  FT.Roster.Hello("RAID", true)
  mock.run(6)
  for i = before + 1, #mock.sent do
    if mock.sent[i].encounter then mock.err("comm", "a message went out during the fight: " .. mock.sent[i].text) end
  end
  mock.encounter = false
  mock.fire("ENCOUNTER_END", 3001, "Amethrax", 9, 10, 1)
  mock.run(3)
  local raidHello
  for i = before + 1, #mock.sent do if mock.sent[i].channel == "RAID" then raidHello = true end end
  if not raidHello then mock.err("comm", "the held hello never went out after the fight") end
end)
if #FT.Loot.Kills() ~= 1 then mock.err("kills", "the kill wasn't written down") end
step("live: group loot through the loot history", function()
  local link = "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r"
  mock.rolls[7] = { link = link }
  mock.fire("START_LOOT_ROLL", 7, 60)
  mock.lootInfo = { [1] = { itemHyperlink = link, rollInfos = {
      { playerName = "Kragg", playerClass = "WARRIOR", state = 0, roll = 88, isWinner = true },
      { playerName = "Shivv", playerClass = "ROGUE", state = 3, roll = 99 },
      { playerName = "Mendi", playerClass = "PRIEST", state = 5 } },
    winner = { playerName = "Kragg" } } }
  mock.fire("LOOT_HISTORY_UPDATE_DROP", 3001, 1)
  mock.fire("LOOT_HISTORY_UPDATE_DROP", 3001, 1)
  mock.fire("CANCEL_LOOT_ROLL", 7)
end)
local drops = FT.Loot.Drops()
if #drops ~= 1 then mock.err("loot", "expected one drop, got " .. #drops)
else
  local d = drops[1]
  if d.winner ~= "Kragg" then mock.err("loot", "winner " .. tostring(d.winner)) end
  if d.boss ~= "Amethrax" then mock.err("loot", "boss " .. tostring(d.boss)) end
  if d.zone ~= "Barrow Deeps" or d.size ~= 10 then mock.err("loot", "place " .. tostring(d.zone) .. " " .. tostring(d.size)) end
  local states = {}
  for _, r in ipairs(d.rolls) do states[r.name] = r.state end
  if states.Kragg ~= "MS" or states.Shivv ~= "OS" or states.Mendi ~= "PASS" then mock.err("loot", "Need/Greed/Pass read wrong") end
end
if FT.Loot.Won("Kragg") ~= 1 then mock.err("loot", "Kragg's win isn't counted") end
-- the chat way in (a client without the loot history)
step("live: group loot through chat", function()
  local api = C_LootHistory
  C_LootHistory = nil
  local link = "|cff0070dd|Hitem:18832::::::::60:::::|h[Brutality Blade]|h|r"
  mock.rolls[8] = { link = link }
  mock.fire("START_LOOT_ROLL", 8, 60)
  mock.fire("CHAT_MSG_LOOT", "Need Roll - 41 for " .. link .. " by Shivv")
  mock.fire("CHAT_MSG_LOOT", "Greed Roll - 97 for " .. link .. " by Brakk")
  mock.fire("CHAT_MSG_LOOT", "Shivv won: " .. link)
  mock.fire("CHAT_MSG_LOOT", "Everyone passed on: |cff1eff00|Hitem:7078::::::::60:::::|h[Essence of Fire]|h|r")
  C_LootHistory = api
end)
drops = FT.Loot.Drops()
if #drops ~= 3 then mock.err("chat loot", "expected 3 drops, got " .. #drops)
else
  if drops[2].winner ~= "Shivv" then mock.err("chat loot", "winner " .. tostring(drops[2].winner)) end
  if not drops[3].allPassed then mock.err("chat loot", "everyone-passed not seen") end
end
for _, v in ipairs({ "raider", "officer" }) do
  step("live view " .. v, function() role(v) end)
  step("live home " .. v, function() FT.Show("home") end)
  check("live home " .. v, GHCLabsFrame)
  step("live history " .. v, function() FT.Show("history"); pick(FT.Pages.history.seg, "loot") end)
  check("live history " .. v, GHCLabsFrame)
  local nrows = 0
  for _, r in ipairs(FT.Pages.history.loot.list.items) do if r.live then nrows = nrows + 1 end end
  if nrows ~= 3 then mock.err("history", "live rows: " .. nrows) end
  if not FT.Pages.history.loot.list.items[1].head then mock.err("history", "no raid week line at the top") end
  step("live attendance " .. v, function() pick(FT.Pages.history.seg, "att") end)
  check("live attendance " .. v, GHCLabsFrame)
  if #FT.Pages.history.att.list.items ~= 10 then mock.err("attendance", "rows: " .. #FT.Pages.history.att.list.items) end
  step("live seen by us " .. v, function() FT.Show("table"); pick(FT.Pages.table.seg, "live") end)
  check("live seen by us " .. v, GHCLabsFrame)
end
step("live tips", function()
  for _, r in ipairs(FT.Pages.table.list.items) do if r.live then FT.Pages.table.list.opts.onEnter(GHCLabsFrame, r) end end
  for _, r in ipairs(FT.Pages.history.loot.list.items) do FT.Pages.history.loot.list.opts.onEnter(GHCLabsFrame, r) end
end)
step("live fix", function()
  role("officer"); FT.Show("history"); pick(FT.Pages.history.seg, "loot")
  FT.Pages.history.loot.list.opts.onClick(FT.Pages.history.loot.list.items[3])
  GHCLabsConfirm.input:SetText("Vexx"); GHCLabsConfirm.ok.onClick(GHCLabsConfirm.ok)
end)
if FT.Loot.Drops()[2].winner ~= "Vexx" then mock.err("fix", "a live fix didn't take") end

-- shared changes: only from officers (by the game's guild roster)
step("shared: from a raider", function()
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "S\t" .. (mock.now + 999) .. "\t100,200\tHyjal Summit\t20", "GUILD", "Shivv-Doomhowl")
  if FT.Share.Schedule().raid == "Hyjal Summit" then mock.err("shared", "a raider changed the raid times") end
end)
step("shared: from an officer", function()
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "S\t" .. (mock.now + 999) .. "\t1500,4380\tHyjal Summit\t20", "GUILD", "Kragg-Doomhowl")
  if FT.Share.Schedule().raid ~= "Hyjal Summit" then mock.err("shared", "an officer's raid times weren't taken") end
end)
step("shared: an officer catches up a newcomer", function()
  role("officer")
  local before = #mock.sent
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "H\t0.3\tPRIEST\t60\t0", "GUILD", "Newbie-Doomhowl")
  mock.run(12)
  local n = 0
  for i = before + 1, #mock.sent do if mock.sent[i].channel == "WHISPER" then n = n + 1 end end
  if n < 2 then mock.err("catch up", "only " .. n .. " whispers to a newcomer with nothing") end
end)
-- The live team: the sample goes, the real lists, wishlists, loot call, mistakes, trades, prep, practice
step("team: live", function()
  role("officer")
  -- the items the team tests use are purples
  for _, id in ipairs({ 19019, 7078, 18832 }) do Purple(id, true) end
  mock.run(30)
  FT.S.sample = nil
  FT.Team.Dirty(); FT.Team.Sync(true)
end)
if not D.live then mock.err("team", "the live team didn't take over") end
if not FT.Team.RoleOf("Jay") then mock.err("team", "you weren't put on a list") end
if FT.Team.RoleOf("Kragg") ~= "phys" then mock.err("team", "Kragg (warrior) isn't on Physical DPS: " .. tostring(FT.Team.RoleOf("Kragg"))) end
if FT.Team.RoleOf("Newbie") then mock.err("team", "someone outside the guild was put on a list") end
for _, key in ipairs({ "me", "home", "raiders", "loot", "history", "rules", "gear", "prep", "bis", "mine",
    "officer", "people", "now", "table", "bank", "advisor", "oraiders", "settings", "roster" }) do
  step("live team page " .. key, function() FT.Show(key) end)
  check("live team " .. key, GHCLabsFrame)
end
-- the stand-in loot tables: raids we haven't killed in hold old raid loot
-- (v1.11) the guild test: no made-up loot for raiders; Barrow Deeps and Hyjal fill in from kills. (Update 15) the
-- guild's 10- and 20-player raids only
if D.raidInfo.ony or #D.raidOrder ~= 2 then mock.err("stand-in", "a raid besides Barrow Deeps and Hyjal is listed") end
if D.raidInfo.hyjal.standIn then mock.err("stand-in", "Hyjal shows made-up loot") end
-- (Update 19) the full table: every boss in order, everything it drops, marked "not yet" until it drops for us
do
  local hy = D.raidInfo.hyjal
  if not (hy.full and #hy.bosses >= 13 and hy.bosses[1][1] == "Bandalar") then mock.err("loot table", "Hyjal's full table isn't there: " .. #hy.bosses .. " bosses") end
  local n = 0
  for _, b in ipairs(hy.bosses) do n = n + #b[2] end
  if n < 200 then mock.err("loot table", "Hyjal has only " .. n .. " items") end
  local it = D.items[278453]
  if not (it and it.from == "table" and it.seen == 0) then mock.err("loot table", "Whisperchain Amulet isn't in the table as not seen yet") end
  if #D.raidInfo.bd.bosses < 5 then mock.err("loot table", "Barrow Deeps' bosses are missing") end
end
step("live loot hyjal", function() FT.Show("table"); pick(FT.Pages.table.seg, "hyjal") end)
check("live loot hyjal", GHCLabsFrame)
if D.raidInfo.bd.standIn then mock.err("stand-in", "Barrow Deeps has real drops but still shows the stand-in") end
-- (Update 20) the loot table is the raiders' now: where you'd stand on every item, nothing to click for officers
step("team: loot table", function()
  role("raider"); FT.Show("table"); pick(FT.Pages.table.seg, "bd")
  local row
  for _, r in ipairs(FT.Pages.table.list.items) do if r.id == 18832 then row = r end end
  if not row then mock.err("loot table", "Barrow Deeps' table is missing 18832") return end
  FT.Pages.table.list.opts.onClick(row, "LeftButton")
  FT.Pages.table.list.opts.onEnter(GHCLabsFrame, row)
  role("officer")
end)
check("team loot table", GHCLabsFrame)
step("team: loot table hyjal", function() FT.Show("table"); pick(FT.Pages.table.seg, "hyjal") end)
check("team loot table hyjal", GHCLabsFrame)
step("team: a raider's list from a raider is ignored", function()
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "L\t" .. (mock.now + 999) .. "\tphys\t1\t1\tShivv,Kragg", "GUILD", "Shivv-Doomhowl")
  if FT.Team.LiveList("phys")[1] == "Shivv" and FT.Team.LiveList("phys")[2] == "Kragg" then mock.err("lists", "a raider reordered a list") end
end)
step("team: an officer's list in two parts", function()
  local ts = mock.now + 1000
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "L\t" .. ts .. "\ttank\t1\t2\tBrakk", "GUILD", "Kragg-Doomhowl")
  if FT.Team.LiveList("tank")[1] == "Brakk" then mock.err("lists", "half a list was taken") end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "L\t" .. ts .. "\ttank\t2\t2\tBarkhide", "GUILD", "Kragg-Doomhowl")
  local t = FT.Team.LiveList("tank")
  if not (t[1] == "Brakk" and t[2] == "Barkhide") then mock.err("lists", "an officer's two-part list wasn't taken") end
end)
if FT.Lab.BiSTag("Jay", 12590) == nil then mock.err("bis tag", "no tag function") end
local advPick = FT.Advisor.Pick(19019)
if not advPick then mock.err("advisor", "no pick for an epic three raiders can use") end
step("team: a pug joins", function()
  table.insert(mock.raid, "Randompug")
  mock.fire("GROUP_ROSTER_UPDATE")
  if not FT.Modes.Open() then mock.err("modes", "a player from outside the guild didn't put the raid in Open mode") end
  table.remove(mock.raid)
  mock.fire("GROUP_ROSTER_UPDATE")
  if FT.Modes.Open() then mock.err("modes", "the raid stayed in Open mode after the pug left") end
end)
-- (Update 20) group loot: the mug only advises. Nothing goes to raid chat, nothing is sent
step("team: group loot advice", function()
  mock.chat = {}
  local before = #mock.sent
  local link = "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r"
  mock.rolls[21] = { link = link }
  mock.fire("START_LOOT_ROLL", 21, 60)
  mock.run(2)
  local found
  for _, e in ipairs(FT.LootWin.list) do if e.id == 19019 then found = true end end
  if not found then mock.err("group loot", "the mug has no advice for a group-loot epic") end
  for _, c in ipairs(mock.chat) do if c.channel == "RAID" or c.channel == "RAID_WARNING" then mock.err("group loot", "raid chat on group loot: " .. c.msg) end end
  for i = before + 1, #mock.sent do if mock.sent[i].channel == "RAID" then mock.err("group loot", "sent to the raid on group loot: " .. mock.sent[i].text) end end
  mock.fire("CANCEL_LOOT_ROLL", 21)
  FT.LootWin.Clear()
end)
-- gear from another copy
step("team: gear shared", function()
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "Q\t" .. mock.now .. "\t1\tfury-warrior\t12590,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0", "GUILD", "Kragg-Doomhowl")
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "Q\t" .. mock.now .. "\t2\tfury-warrior\t", "GUILD", "Kragg-Doomhowl")
end)
if not (FT.db.gear.Kragg and FT.db.gear.Kragg.slots[1] == 12590) then mock.err("gear", "Kragg's gear wasn't kept") end
-- (Update 5) a 5-man with someone not running GHCLabs: nothing at drops
step("u5: quiet with pugs", function()
  local iig, iir, ue, uk = rawget(_G, "IsInGroup"), rawget(_G, "IsInRaid"), rawget(_G, "UnitExists"), FT.Roster.UnitKey
  IsInGroup = function() return true end
  IsInRaid = function() return false end
  UnitExists = function(u) return u == "party1" end
  FT.Roster.UnitKey = function(u) if u == "party1" then return "Randompug" end return uk(u) end
  mock.fire("GROUP_ROSTER_UPDATE")
  if not FT.Quiet.On() then mock.err("quiet", "a pug in the party didn't quiet the addon") end
  local n = #FT.LootWin.list
  FT.LootWin.Add(19019, "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r", { rollID = 77 })
  if #FT.LootWin.list ~= n then mock.err("quiet", "a drop in a pug run still showed up") end
  mock.fire("GROUP_ROSTER_UPDATE")
  FT.Roster.UnitKey = function(u) if u == "party1" then return "Kragg" end return uk(u) end
  FT.Roster.Heard = (function(h) return function(n) if n == "Kragg" then return true end return h(n) end end)(FT.Roster.Heard)
  if FT.Quiet.On() then mock.err("quiet", "a party of GHCLabs users was quiet") end
  -- (5.2) a pug raid (someone from outside the guild): quiet; an officer's mode set by hand turns it back on
  IsInRaid = function() return true end
  local mo = FT.Modes.Open
  FT.Modes.Open = function() return true end
  if not FT.Quiet.On() then mock.err("quiet", "a pug raid wasn't quiet") end
  FT.S.raidMode = "open"
  if FT.Quiet.On() then mock.err("quiet", "an officer's Open mode stayed quiet") end
  FT.S.raidMode = nil
  FT.Modes.Open = function() return false end
  if FT.Quiet.On() then mock.err("quiet", "a guild raid was quiet") end
  FT.Modes.Open = mo
  rawset(_G, "IsInGroup", iig); rawset(_G, "IsInRaid", iir); rawset(_G, "UnitExists", ue); FT.Roster.UnitKey = uk
  mock.fire("GROUP_ROSTER_UPDATE")
end)
-- master loot
step("team: master loot", function()
  mock.lootMethod = "master"
  local n = #FT.Loot.Drops()
  mock.fire("CHAT_MSG_LOOT", "Kragg receives loot: |cffa335ee|Hitem:12590::::::::60:::::|h[Felstriker]|h|r.")
  mock.lootMethod = "group"
  local d = FT.Loot.Drops()[#FT.Loot.Drops()]
  if #FT.Loot.Drops() ~= n + 1 or d.winner ~= "Kragg" or d.how ~= "master" then mock.err("master loot", "the master looter's handout wasn't read") end
end)
-- raid drops only; practice mode lets the rest in, marked
step("team: no raid, no record", function()
  mock.inRaid = false
  local n = #FT.Loot.AllDrops()
  local link = "|cff0070dd|Hitem:18833::::::::60:::::|h[Something]|h|r"
  mock.rolls[30] = { link = link }
  mock.fire("START_LOOT_ROLL", 30, 60)
  mock.fire("LOOT_HISTORY_UPDATE_DROP", 3003, 9)
  if #FT.Loot.AllDrops() ~= n then mock.err("raid only", "a drop outside a raid was recorded") end
  FT.Practice.Set(true)
  mock.lootInfo = { [9] = { itemHyperlink = link, rollInfos = {}, winner = { playerName = "Jay" } } }
  mock.fire("LOOT_HISTORY_UPDATE_DROP", 3003, 9)
  local last = FT.Loot.AllDrops()[#FT.Loot.AllDrops()]
  if not (last and last.practice and last.itemID == 18833) then mock.err("practice", "practice mode didn't record the drop as practice") end
end)
step("team: practice drop", function()
  local n = #FT.Loot.Drops()
  local d = FT.Practice.Drop()
  if not (d and d.practice) then mock.err("practice", "no practice drop") end
  if #FT.Loot.Drops() ~= n then mock.err("practice", "a practice drop counted as real") end
end)
check("practice night", GHCLabsFrame)
step("team: clear practice", function() FT.Practice.Set(false) end)
for _, d in ipairs(FT.Loot.AllDrops()) do if d.practice then mock.err("practice", "clear left a practice drop") break end end
-- prep: the officers' resistance, your list, your status to the guild, someone else's
step("team: prep", function()
  FT.Show("prep")
  local f = FT.Pages.prep.f
  f.school:SetValue("fire"); f.target:SetText("150")
  local before = #mock.sent
  f.save.onClick(f.save)
  mock.run(12)
  local p, r
  for i = before + 1, #mock.sent do
    if mock.sent[i].text:find("^P\t") then p = true end
    if mock.sent[i].text:find("^R\t") then r = true end
  end
  if not p then mock.err("prep", "the raid's resistance wasn't sent") end
  if not r then mock.err("prep", "your prep wasn't sent") end
  local m = FT.Prep.Mine()
  if not (m.resist and m.resist.target == 150) then mock.err("prep", "your list has no resistance line") end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "R\t" .. mock.now .. "\t" .. m.key .. "\t3\t7\t\t13512:1,13454:2", "GUILD", "Kragg-Doomhowl")
  if not (FT.db.ready.Kragg and FT.db.ready.Kragg.done == 3) then mock.err("prep", "Kragg's prep wasn't kept") end
end)
step("team: prep page", function() FT.Show("prep") end)
check("team prep", GHCLabsFrame)
for _, v in ipairs({ "raider", "officer" }) do
  step("team view " .. v, function() role(v) end)
  for _, key in ipairs({ "home", "raiders", "prep", "table", "mine", "history" }) do
    step("team " .. v .. " " .. key, function() FT.Show(key) end)
    check("team " .. v .. " " .. key, GHCLabsFrame)
  end
end
-- the raid's memory: your numbers from the game's meter after a kill, someone else's, a ready check
Enum.DamageMeterSessionType = { Overall = 0, Current = 1, Expired = 2 }
-- (v1.10) the types Forever's meter has (from the first recordings)
Enum.DamageMeterType = { DamageDone = 0, Dps = 1, HealingDone = 2, Hps = 3, Absorbs = 4, Interrupts = 5, Dispels = 6, DamageTaken = 7, AvoidableDamageTaken = 8, Deaths = 9, EnemyDamageTaken = 10 }
C_DamageMeter = { GetCombatSessionFromType = function(st, kind)
  return { durationSeconds = 120, combatSources = { { isLocalPlayer = true, amountPerSecond = (kind == 1) and 812 or 40, totalAmount = (kind == 5) and 3 or 0 } } }
end }
step("team: memory", function()
  role("officer")
  mock.inRaid = true
  local before = #mock.sent
  mock.fire("ENCOUNTER_END", 3010, "Deepscar Matriarch", 14, 10, 1)
  mock.run(4)
  local sent
  for i = before + 1, #mock.sent do if mock.sent[i].text:find("^M\t") then sent = true end end
  if not sent then mock.err("memory", "your boss-kill numbers weren't sent") end
  if not (FT.db.perf.Jay and FT.db.perf.Jay[1] and FT.db.perf.Jay[1].dps == 812) then mock.err("memory", "your numbers weren't kept") end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "M\t" .. mock.now .. "\tBarrow Deeps\tDeepscar Matriarch\t990\t30\t120\tfury-warrior", "RAID", "Kragg-Doomhowl")
  if not FT.db.perf.Kragg then mock.err("memory", "Kragg's numbers weren't kept") end
  if FT.Memory.Parse("Kragg", FT.db.perf.Kragg[1]) ~= 100 then mock.err("memory", "the guild's best should parse 100") end
  mock.fire("READY_CHECK", "Jay", 30)
  mock.run(2)
  if not FT.db.prepLog.Jay then mock.err("memory", "the ready check wasn't noted") end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "B\t" .. mock.now .. "\t1\t2\t1\t1", "RAID", "Kragg-Doomhowl")
  if not (FT.db.prepLog.Kragg and FT.db.prepLog.Kragg[1].ok) then mock.err("memory", "Kragg's prep wasn't kept") end
  local st = FT.Memory.Standing("Kragg")
  if not (tostring(st.score):find("^%+") and #st.parts == 2) then mock.err("memory", "no standing for Kragg") end  -- (Update 21) their roll bonus: gear, prep
end)
-- (v1.10) kicks for everyone; tanks graded on avoidable damage, staying alive, kicks and some damage; shields count
step("team: tank grade and kicks", function()
  if not (FT.db.perf.Jay and FT.db.perf.Jay[1].kicks == 3) then mock.err("tank", "your kicks weren't read from the meter: " .. tostring(FT.db.perf.Jay and FT.db.perf.Jay[1].kicks)) end
  for _, n in ipairs({ "Tanka", "Tankb" }) do
    mock.fire("CHAT_MSG_ADDON", "GHCLabs", "H\t1.5.1\tWARRIOR\t60\t9999999999\tprotection-warrior\t", "GUILD", n .. "-Doomhowl")
  end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "H\t1.5.1\tPRIEST\t60\t9999999999\tdiscipline-priest\t", "GUILD", "Shieldy-Doomhowl")
  if FT.Memory.KindOf("Tanka") ~= "tank" then mock.err("tank", "a protection warrior isn't a tank: " .. tostring(FT.Memory.KindOf("Tanka"))) return end
  local t = mock.now
  -- Tanka: less damage, but kicks, little avoidable damage, alive; Tankb: more damage, stood in it, died
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "M\t" .. t .. "\tBarrow Deeps\tGrave Warden\t300\t0\t120\tprotection-warrior\t\t\t0\t\t\t4\t400000\t8000\t0\t", "RAID", "Tanka-Doomhowl")
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "M\t" .. t .. "\tBarrow Deeps\tGrave Warden\t450\t0\t120\tprotection-warrior\t\t\t0\t\t\t0\t380000\t60000\t1\t", "RAID", "Tankb-Doomhowl")
  local a, b = FT.Memory.Parse("Tanka", FT.db.perf.Tanka[1]), FT.Memory.Parse("Tankb", FT.db.perf.Tankb[1])
  if not (a and b and a > b) then mock.err("tank", string.format("the careful tank should grade above the one who stood in it and died (%s vs %s)", tostring(a), tostring(b))) end
  local _, parts = FT.Memory.TankDuty(FT.db.perf.Tankb[1])
  if not (parts and parts.alive == 0 and parts.kicks and parts.avoid and parts.dmg) then mock.err("tank", "the tank grade is missing a part") end
  -- an older copy (no damage taken shared): the damage parse, as before
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "M\t" .. (t + 2000) .. "\tBarrow Deeps\tThe Hollow King\t300\t0\t120\tprotection-warrior", "RAID", "Tanka-Doomhowl")
  if not FT.Memory.Parse("Tanka", FT.db.perf.Tanka[2]) then mock.err("tank", "an old tank kill has no parse") end
end)
-- the profile: yours, and an officer's look at Kragg with gear and bags
step("team: profile", function() FT.OpenProfile("Jay") end)
check("team profile", GHCLabsFrame)
step("team: someone's profile", function() FT.OpenProfile("Kragg") end)
check("team their profile", GHCLabsFrame)
if FT.Pages.oraiders.selected ~= "Kragg" then mock.err("profile", "an officer couldn't open Kragg's profile") end
step("team: ask for bags", function()
  local before = #mock.sent
  FT.Pages.oraiders.card.ask.onClick(FT.Pages.oraiders.card.ask)
  mock.run(2)
  local asked
  for i = before + 1, #mock.sent do if mock.sent[i].text == "Y\treq" and mock.sent[i].channel == "WHISPER" then asked = true end end
  if not asked then mock.err("bags", "no request for the bags") end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "Y\t" .. mock.now .. "\t1\t1\t12590,19019,7078", "WHISPER", "Kragg-Doomhowl")
end)
if not (FT.db.bags.Kragg and #FT.db.bags.Kragg.ids == 3) then mock.err("bags", "Kragg's bags weren't kept") end
check("team bags", GHCLabsFrame)
step("team: answer an officer's request", function()
  local before = #mock.sent
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "Y\treq", "WHISPER", "Kragg-Doomhowl")
  mock.run(2)
  local ans
  for i = before + 1, #mock.sent do if mock.sent[i].text:find("^Y\t%d") then ans = true end end
  if not ans then mock.err("bags", "didn't answer an officer's request") end
  before = #mock.sent
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "Y\treq", "WHISPER", "Newbie-Doomhowl")
  mock.run(2)
  for i = before + 1, #mock.sent do if mock.sent[i].text:find("^Y\t%d") then mock.err("bags", "answered someone who isn't an officer") end end
end)
-- the advisor's weights
step("team: the advisor page", function()
  FT.Show("advisor")
  -- (Update 21) nothing to set: the rules, the same for everyone
  local AD = FT.Pages.advisor
  if #(AD.rows or {}) ~= 0 then mock.err("advisor", "the advisor page still has weights to set") end
  if not (AD.recipe:GetText() or ""):find("officer's call") then mock.err("advisor", "the advisor page's rules don't say the officer's call") end
  if FT.Advisor.SetScoreWeight or FT.Advisor.ScoreWeights then mock.err("advisor", "the score's weights are still there") end
end)
check("team advisor", GHCLabsFrame)
-- stats from the game: the advisor reads them when it can
function GetItemStats(link)
  local id = tonumber(tostring(link):match("item:(%d+)")) or 0
  return { ITEM_MOD_STRENGTH_SHORT = id % 13 + 5, ITEM_MOD_STAMINA_SHORT = 8 }
end
step("team: stats", function() FT.Advisor.Rank(19019) end)
step("team: officer tab hidden for raiders", function() role("raider") end)
for _, b in ipairs(GHCLabsFrame and {} or {}) do end
-- (the Officer tab's open-to-all switch off: this checks the gate itself)
step("team: officer page as a raider", function() FT.Show("people") end)
do
  local f, shown = FT.Pages.people.list, true
  while f do if not f:IsShown() then shown = false end f = f:GetParent() end
  if shown then mock.err("officer tab", "a raider reached the Officer tab") end
end
step("team: settings", function() role("officer"); FT.Show("settings") end)
check("team settings", GHCLabsFrame)

-- v1.2: the advisor's recipe, roll-offs, Make officer, Me, the short rules, the switchboard, clicks
step("v12: officer", function() role("officer"); mock.inRaid = false; FT.Here.test = nil end)
-- the purple rule: a purple anyone can wear is in line; a blue or an epic recipe isn't
do
  Purple(55501, true)
  if FT.Share.Star(55501) ~= "GOLD" then mock.err("purple", "a purple isn't in line") end
  if FT.Share.Star(55502) then mock.err("purple", "a blue is in line") end
  mock.quality[55503] = 4
  local inst = GetItemInfoInstant
  GetItemInfoInstant = function(id) if tonumber(id) == 55503 then return 55503, "Recipe", "Book", "", 134400, 9, 0 end return inst(id) end
  C_Item.GetItemInfoInstant = GetItemInfoInstant
  FT.Share.ClearQualityCache()
  if FT.Share.Star(55503) then mock.err("purple", "an epic recipe is in line") end
  GetItemInfoInstant = inst; C_Item.GetItemInfoInstant = inst
  FT.Share.ClearQualityCache()
end
-- the score (v1.4), with four made-up raiders and the upgrades it should see; everything else equal unless a test
-- changes it (their gear, prep, a win tonight)
local function Recipe(ups, fn, extra)
  local A, Fa = FT.Advisor, FT.Factors
  local gear, score, stats0 = A.Gear, A.StatScore, GetItemStats
  local gr0, won0, rec0, prep0 = Fa.GearReady, Fa.WonTonight, Fa.RecentWins, Fa.PrepTonight
  FT.Team.Sync(true)
  local lists, players, raids = {}, {}, D.raids
  for k, v in pairs(D.lists) do lists[k] = v; D.lists[k] = {} end
  for k, v in pairs(D.players) do players[k] = v; D.players[k] = nil end
  local names = { "Aa", "Bb", "Cc", "Dd" }
  D.lists.phys = names
  for i, n in ipairs(names) do
    D.players[n] = { class = "WARRIOR", role = "phys", slug = "fury-warrior", att = math.max(1, D.raids or 1) }
  end
  GetItemStats = function(link) return { ITEM_MOD_STRENGTH_SHORT = 20, ITEM_MOD_STAMINA_SHORT = 10 } end
  A.ClearStats()
  A.Gear = function(who) local i = 0 for k, n in ipairs(names) do if n == who then i = k end end return i > 0 and { slots = { [5] = 60000 + i } } or nil end
  A.StatScore = function(id) if id == 55501 then return 100 end local i = id - 60000 local u = ups[i] return u and (100 / (1 + u / 100)) or nil end
  extra = extra or {}
  Fa.GearReady = function(who) local g = extra.gear and extra.gear[who] or 0 return g, { ready = 0, slots = 16 } end
  Fa.WonTonight = function() return extra.won or {} end
  if extra.recent then Fa.RecentWins = function() return extra.recent end end
  Fa.PrepTonight = function(who) if extra.prep and extra.prep[who] ~= nil then return extra.prep[who] end return true end
  local sync = FT.Team.Sync
  FT.Team.Sync = function() end
  local ok, err = pcall(fn)
  FT.Team.Sync = sync
  A.Gear, A.StatScore, GetItemStats = gear, score, stats0
  Fa.GearReady, Fa.WonTonight, Fa.RecentWins, Fa.PrepTonight = gr0, won0, rec0, prep0
  A.ClearStats()
  for k, v in pairs(lists) do D.lists[k] = v end
  for _, n in ipairs(names) do D.players[n] = nil end
  for k, v in pairs(players) do D.players[k] = v end
  D.raids = raids
  FT.Team.Dirty()
  if not ok then mock.err("score", tostring(err)) end
end
local function Row(rank, who) for _, r in ipairs(rank) do if r.who == who then return r end end end
step("v14: all else equal, a real upgrade beats a sliver", function()
  Recipe({ 2, 3, 1, 50 }, function()
    local who, why, rank, sure = FT.Advisor.Pick(55501)
    if who ~= "Dd" or not sure then mock.err("score", "a real upgrade (Dd, 50%) should beat 1-3% slivers outright, got " .. tostring(who)) end
    if not tostring(why):find("+50% upgrade", 1, true) then mock.err("score", "the why doesn't give the upgrade: " .. tostring(why)) end
    if not (#rank.list == 1 and rank.list[1] == "Dd" and rank[1].onList) then mock.err("score", "Dd should be the only one on the list") end
  end)
end)
-- wearing worse doesn't pay: the drop is weighed against the best piece they own (seen on them, for good, or won
-- here), and officers see a flag
step("gear check: a better piece seen months ago still counts", function()
  Recipe({ 3, 18, 10, 50, [10] = 2 }, function()
    FT.db.gearSeen = { Dd = { [5] = { list = { { id = 60010, t = time() - 90 * 86400 } } } } }
    local who, _, rank = FT.Advisor.Pick(55501)
    if who == "Dd" then mock.err("gearcheck", "Dd swapped in worse gear and still won") end
    local dd = Row(rank, "Dd")
    if not (dd and dd.worse and dd.worse >= 30) then mock.err("gearcheck", "Dd isn't flagged as wearing under their best: " .. tostring(dd and dd.worse)) end
    local ex = FT.Advisor.Explain(55501, rank)
    local flagged
    for _, r in ipairs(ex.rows) do if r.who == "Dd" and table.concat(r.detail, " "):find("under their best") then flagged = true end end
    if not flagged then mock.err("gearcheck", "the officers' Why doesn't flag Dd") end
    FT.db.gearSeen = nil
  end)
end)
step("gear check: a purple won here counts even if never worn", function()
  Recipe({ 3, 18, 10, 50, [11] = 2 }, function()
    mock.quality[60011] = 4
    local d = { key = "gc:1", itemID = 60011, link = "item:60011", winner = "Dd", kind = "raid", time = time() - 30 * 86400 }
    table.insert(FT.db.drops, d)
    FT.Loot.dirty = true
    local who, _, rank = FT.Advisor.Pick(55501)
    if who == "Dd" then mock.err("gearcheck", "Dd's won purple wasn't counted") end
    for i = #FT.db.drops, 1, -1 do if FT.db.drops[i] == d then table.remove(FT.db.drops, i) end end
    FT.Loot.dirty = true
    mock.quality[60011] = nil
  end)
end)
step("gear check: kept for good, the weakest goes past ten", function()
  local A, sc0 = FT.Advisor, FT.Advisor.StatScore
  D.players.Gc = { class = "WARRIOR", role = "phys", slug = "fury-warrior" }
  A.StatScore = function(id) return id - 70000 end
  FT.db.gearSeen = nil
  for i = 1, 12 do A.NoteSeen("Gc", { slots = { [5] = 70000 + ((i * 7) % 13) + 1 } }) end
  local list = FT.db.gearSeen.Gc[5].list
  local best, low = 0, 99
  for _, x in ipairs(list) do best = math.max(best, x.id - 70000); low = math.min(low, x.id - 70000) end
  if #list ~= 10 then mock.err("gearcheck", "kept " .. #list .. " pieces, not 10") end
  if best ~= 13 then mock.err("gearcheck", "the best piece was dropped") end
  if low < 3 then mock.err("gearcheck", "the weakest pieces weren't the ones dropped") end
  A.StatScore = sc0
  D.players.Gc = nil
  FT.db.gearSeen = nil
end)
-- (Update 21, Jay Dec 24) gear is part of the roll: up to +20, half enchants, half slots at pre-raid BiS or better.
-- It never puts anyone on or off the list: the upgrade does.
step("u21: gear adds to the roll", function()
  if FT.Score.Launch or FT.Score.WEIGHTS then mock.err("u21", "the old score's weights are still there") end
  Recipe({ 30, 60, -5, -5 }, function()
    local _, _, rank = FT.Advisor.Pick(55501)
    -- half of 60 is 30: both roll, however geared; the better geared one adds more
    if not (Row(rank, "Aa").onList and Row(rank, "Bb").onList) then mock.err("u21", "Aa (30%) and Bb (60%) should both roll") end
    if Row(rank, "Aa").bonus ~= 38 or Row(rank, "Bb").bonus ~= 24 then mock.err("u21", "gear 90% and 20% prepared should be +38 and +24, got " .. tostring(Row(rank, "Aa").bonus) .. " " .. tostring(Row(rank, "Bb").bonus)) end
  end, { gear = { Aa = 0.9, Bb = 0.2 } })
  -- the readiness itself: half the slots at pre-raid BiS or better (credit 0.5+), half the recommended enchants
  do
    local Fa = FT.Factors
    local g0, l0, live0 = Fa.Geared, Fa.GearLists, D.live
    D.live = true
    Fa.Geared = function() return 0.5, 0, 0, { slots = { head = 1, chest = 0.5, legs = 0.25 }, ench = 3, enchOf = 6 } end
    Fa.GearLists = function() return { head = {}, chest = {}, legs = {}, feet = {} } end
    local share, parts = Fa.GearReady("Aa")
    Fa.Geared = function() return 0.5, 0, 0, { slots = { head = 1 } } end
    local share2 = Fa.GearReady("Aa")
    Fa.Geared, Fa.GearLists, D.live = g0, l0, live0
    if not (share and math.abs(share - 0.5) < 1e-6 and parts.ready == 2 and parts.slots == 4) then mock.err("u21", "2 of 4 slots and 3 of 6 enchants should be 50% ready, got " .. tostring(share)) end
    if not (share2 and math.abs(share2 - 0.25) < 1e-6) then mock.err("u21", "enchants not seen: the slots alone (1 of 4), got " .. tostring(share2)) end
  end
  -- the measure itself: the pre-raid picks they have (worn or seen), out of the spec's list
  if D.live then
    local A, gear0 = FT.Advisor, FT.Advisor.Gear
    -- (Update 19) the raid list is the bar: its top 3 count in full; pre-raid BiS counts half; trash nothing
    local slug = "arms-warrior"
    local L2 = FT.BiSData.lists[slug]
    local real, t1 = L2["pre-raid-realistic"], L2.t1
    FT.Factors.ClearLists(); FT.Factors.ClearCredit()
    local gl = FT.Factors.GearLists(slug)
    D.players.Gz = { class = "WARRIOR", slug = slug, role = "phys" }
    local function Count(slots, seen)
      A.Gear = function(who) if who == "Gz" then return { slots = slots } end return gear0(who) end
      FT.db.gearSeen = seen
      local share, _, n = FT.Factors.Geared("Gz")
      return share * n
    end
    -- the raid head and weapon (2), a pre-raid #1 ring worn and the other seen (1/2 each, unless the raid list has
    -- them too), and a trash chest (0)
    local r1, r2 = real["finger 1"][1][1], real["finger 2"][1][1]
    -- (the raid bar's own #1s: WoWSims' raid set where it has one, else wowtbc.gg's T1)
    local got = Count({ [1] = gl.head.bar or t1.head[1][1], [16] = gl.weapon.bar or t1.weapon[1][1], [11] = r1, [5] = 1 }, { Gz = { [12] = { list = { { id = r2, t = time() } } } } })
    local want = 2 + math.max(FT.Factors.SlotCredit(slug, "finger 1", r1) or 0, 0.5) + math.max(FT.Factors.SlotCredit(slug, "finger 2", r2) or 0, 0.5)
    if math.abs(got - want) > 0.26 then mock.err("launch", "Gear and enchants counted " .. tostring(got) .. ", not about " .. want) end
    -- a full pre-raid set beats trash: about half of every slot
    local pre, trash = {}, {}
    for sl, inv in pairs(FT.Factors.GEAR_SLOTS) do
      local x = real[sl] and real[sl][1] and real[sl][1][1]
      if x and not pre[inv[1]] then pre[inv[1]] = x elseif x then pre[inv[2] or inv[1]] = x end
      trash[inv[1]] = 1
    end
    local gp, gt = Count(pre, nil), Count(trash, nil)
    if not (gp > gt + 3) then mock.err("launch", "a pre-raid set (" .. tostring(gp) .. ") should count well over trash (" .. tostring(gt) .. ")") end
    A.Gear = gear0
    D.players.Gz = nil
    FT.db.gearSeen = nil
    -- (v1.10) enchants: each slot wowtbc.gg recommends one for is worth half a slot; unknown enchants mark nobody down
    local rs = "combat-rogue"
    local R2 = FT.BiSData.lists[rs]["pre-raid-realistic"]
    local ench0 = FT.BiSData.enchants
    local E4 = { chest = { 20025, "Enchant Chest - Greater Stats" }, hands = { 20012, "Enchant Gloves - Greater Agility" }, head = { 15402, "Lesser Arcanum of Voracity" }, weapon = { 20034, "Enchant Weapon - Crusader" } }
    FT.BiSData.enchants = { [rs] = { ["pre-raid"] = E4, ["pre-raid-realistic"] = E4 } }
    -- (Update 9) this checks the counting, on these four: WoWSims' own enchants for the spec are off for it
    local wsRogue = FT.WowSimsData.specs[rs]
    FT.WowSimsData.specs[rs] = nil
    FT.Factors.ClearEnchants(); FT.Factors.ClearLists(); FT.Factors.ClearCredit()
    D.players.Gc = { class = "ROGUE", slug = rs, role = "phys" }
    local slots = { [1] = R2.head[1][1], [5] = R2.chest and R2.chest[1][1] or 1, [10] = R2.hands and R2.hands[1][1] or 1, [16] = R2.weapon[1][1] }
    A.Gear = function(who) if who == "Gc" then return { slots = slots } end return gear0(who) end
    local s0, h0, n0 = FT.Factors.Geared("Gc")
    A.Gear = function(who) if who == "Gc" then return { slots = slots, ench = { [1] = true, [5] = true } } end return gear0(who) end
    local s1, h1, n1 = FT.Factors.Geared("Gc")
    local eh, eo = FT.Factors.EnchantCount("Gc")
    if not (s0 and s1 and s1 > s0 - 0.5) then mock.err("enchants", "enchants changed nothing in Gear and enchants: " .. tostring(s0) .. " " .. tostring(s1)) end
    -- (v1.11) each recommended enchant is a slot of its own: 2 of 4 add 2 of 4 slots
    if math.abs(s1 * (n0 + 4) - (s0 * n0 + 2)) > 0.01 then mock.err("enchants", "2 of 4 enchants should add 2 slots of 4: " .. tostring(s1 * (n0 + 4)) .. " vs " .. tostring(s0 * n0 + 2)) end
    -- a leveling enchant counts half
    A.Gear = function(who) if who == "Gc" then return { slots = slots, ench = { [1] = 2583, [5] = 847 } } end return gear0(who) end
    local eh2 = FT.Factors.EnchantCount("Gc")
    if eh2 ~= 1.5 then mock.err("enchants", "a Minor enchant should count half: " .. tostring(eh2) .. " of 2") end
    if not (eh == 2 and eo == 4) then mock.err("enchants", "enchant count " .. tostring(eh) .. " of " .. tostring(eo)) end
    if h1 ~= h0 or n1 ~= n0 then mock.err("enchants", "the pieces count changed with enchants") end
    A.Gear = gear0
    D.players.Gc = nil
    FT.BiSData.enchants = ench0
    FT.WowSimsData.specs[rs] = wsRogue
    FT.Factors.ClearEnchants(); FT.Factors.ClearLists(); FT.Factors.ClearCredit()
  end
end)
-- (v1.10) gear capture reads enchants from the links and sends them as a fourth part
-- (v1.11) the clarity batch: BiS steps, My picks, leveling enchants, healer and bear weights, tier, the full Why
-- (v1.11) bank alts and low alts stay off the raid lists; ones the addon put on by itself come off
step("v111: alts off the lists", function()
  local T = FT.Team
  local info0 = FT.Officers.Info
  FT.Officers.Info = function(n)
    if n == "Kwoolwhipa" then return { rank = "Bank Alt", level = 60 } end
    if n == "Kwoolwhipb" then return { rank = "Member", level = 5 } end
    if n == "Kwoolwhip" then return { rank = "Raider", level = 60 } end
    return info0(n)
  end
  if not T.LooksLikeAlt("Kwoolwhipa") then mock.err("alts", "a Bank Alt rank wasn't seen as an alt") end
  if not T.LooksLikeAlt("Kwoolwhipb") then mock.err("alts", "a level 5 character wasn't seen as an alt") end
  if T.LooksLikeAlt("Kwoolwhip") then mock.err("alts", "a level 60 raider was seen as an alt") end
  FT.Officers.Info = info0
end)
-- (v1.11) guild ranks: Officer makes officers, Raider and Trial are core, Member isn't, Alt and Bank never
step("v111: guild ranks", function()
  local O, T = FT.Officers, FT.Team
  local info0, has0 = O.Info, O.GuildHasRank
  local R = { Offy = "Officer", Raidy = "Raider", Tri = "Trial", Memb = "Member", Banky = "Bank" }
  O.Info = function(n) if R[n] then return { rank = R[n], level = 60 } end return info0(n) end
  O.GuildHasRank = function(w) return w == "raider" or w == "trial" or w == "officer" end
  if not O.Is("Offy") then mock.err("ranks", "the Officer rank didn't make an officer") end
  if O.Is("Raidy") then mock.err("ranks", "a Raider became an officer") end
  if not T.CoreRank("Raidy") or not T.CoreRank("Tri") or not T.CoreRank("Offy") then mock.err("ranks", "Raider, Trial or Officer isn't core") end
  if T.CoreRank("Memb") then mock.err("ranks", "a Member is core") end
  if not T.LooksLikeAlt("Banky") then mock.err("ranks", "a Bank rank isn't an alt") end
  if not FT.RaidRoster.Trial("Tri") then mock.err("ranks", "the Trial rank isn't tagged Trial") end
  -- no Raider or Trial rank in the guild: everyone at max level counts
  O.GuildHasRank = function() return false end
  if not T.CoreRank("Memb") then mock.err("ranks", "without a Raider rank, a member should count") end
  O.Info, O.GuildHasRank = info0, has0
end)
-- (v1.11) the guild test's metrics: the ready line, who needs what, error reports reach officers
step("v111: ready and errors", function()
  local line = FT.Ready.MyLine()
  if not (line:find("spec") and line:find("gear")) then mock.err("ready", "the ready line is missing parts: " .. line) end
  if not FT.Ready.Discord():find("GHCLabs check") then mock.err("ready", "the Discord check has no title") end
  local isMe = FT.Officers.IsMe
  FT.Officers.IsMe = function() return true end
  FT.db.errors = {}
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "ER\t1.5.1\tGHCLabs/Extra/Logic4.lua:392: attempt to perform arithmetic", "GUILD", "Shivv-Doomhowl")
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "ER\t1.5.1\tGHCLabs/Extra/Logic4.lua:392: attempt to perform arithmetic", "GUILD", "Shivv-Doomhowl")
  local e = FT.Ready.Errors()
  if not (#e == 1 and e[1].n == 2 and e[1].who == "Shivv") then mock.err("ready", "a raider's error wasn't kept once with its count") end
  if not FT.Ready.Discord():find("Logic4.lua:392") then mock.err("ready", "the Discord copy misses the errors") end
  FT.Ready.Report("Interface/AddOns/OtherAddon/x.lua:1: boom")
  FT.Officers.IsMe = isMe
  FT.Ready.ClearErrors()
end)
-- (v1.12) in a party: the tooltip says whose top 5 BiS a piece of gear is
-- (Update 21, Jay Dec 25: "remove tooltip messages for GHCLabs") nothing on the game's item tooltips
step("u21: no item tooltip lines", function()
  if mock.tdp then mock.err("u21", "GHCLabs still adds lines to item tooltips") end
  if FT.Lab.PartyBiS or FT.Lab.Lineup then mock.err("u21", "the item tooltip's helpers are still there") end
end)
-- (v1.12) the window opened mid-fight: nothing the game blocks in combat
step("v112: open in combat", function()
  mock.combat = true
  FT.Lab.Star(UIParent, 16)
  FT.Show("me"); FT.Show("loot")
  mock.combat = false
end)
-- (Update 2) main users first: tank gear (main tanks, off-tanks, other tanks), spell items, hybrids, melee weapons
step("u2: main users first", function()
  local A = FT.Advisor
  local R = FT.Roster2 or FT.Team
  local function C(who, role, slug, up) return { who = who, role = role, slug = slug, up = up } end
  local function outs(cands) local o = {} for _, c in ipairs(cands) do o[c.who] = c.out or "in" end return o end
  -- tank gear: DPS waits while a tank gains 5%+; a DPS gets it when no tank does
  local o = outs((function() local t = { C("James", "tank", "protection-warrior", 12), C("Kragg", "phys", "fury-warrior", 30) }; A.Tiers("tank", t); return t end)())
  if not (o.James == "in" and o.Kragg ~= "in") then mock.err("tiers", "tank gear went to a DPS while a tank gains") end
  o = outs((function() local t = { C("James", "tank", "protection-warrior", 2), C("Kragg", "phys", "fury-warrior", 30) }; A.Tiers("tank", t); return t end)())
  if not (o.James == "in" and o.Kragg == "in") then mock.err("tiers", "nobody tank gains 5%: everyone should compete") end
  -- main tanks, then off-tanks
  local roles0 = FT.Advisor.TierOf
  local tags = { Sarge = { maintank = true }, James = { maintank = true }, Brakk = { offtank = true } }
  A.TierOf = function(kind, c, melee)
    if kind == "tank" and c.role == "tank" then local t = tags[c.who] or {} return t.maintank and 1 or (t.offtank and 2) or 3 end
    return roles0(kind, c, melee)
  end
  local t = { C("Sarge", "tank", "protection-paladin", 8), C("Brakk", "tank", "feral-tank-druid", 40), C("Tanky", "tank", "protection-warrior", 50) }
  A.Tiers("tank", t)
  o = outs(t)
  if not (o.Sarge == "in" and o.Brakk ~= "in" and o.Tanky ~= "in") then mock.err("tiers", "main tanks don't come first") end
  t = { C("Sarge", "tank", "protection-paladin", 1), C("Brakk", "tank", "feral-tank-druid", 40), C("Tanky", "tank", "protection-warrior", 50) }
  A.Tiers("tank", t)
  o = outs(t)
  if not (o.Brakk == "in" and o.Tanky ~= "in") then mock.err("tiers", "off-tanks don't come next once the main tanks are geared") end
  A.TierOf = roles0
  -- spell items: Sarge (prot paladin) in the casters' pool; (Update 8) an enhancement shaman too (Intellect and
  -- spell power are in his top 3); a fury warrior waits
  t = { C("Sarge", "tank", "protection-paladin", 10), C("Hexxa", "caster", "fire-mage", 9), C("Stormy", "phys", "enhancement-shaman", 25), C("Grunt", "phys", "fury-warrior", 30) }
  A.Tiers("spell", t)
  o = outs(t)
  if not (o.Sarge == "in" and o.Hexxa == "in" and o.Stormy == "in" and o.Grunt ~= "in") then mock.err("tiers", "spell item pools are wrong") end
  -- melee weapons: melee first, a hunter's stat stick after; survival melee counts as melee
  t = { C("Arrowyn", "phys", "marksmanship-hunter", 40), C("Kragg", "phys", "fury-warrior", 9), C("Spear", "phys", "survival-melee-hunter", 20) }
  A.Tiers("phys", t, true)
  o = outs(t)
  if not (o.Kragg == "in" and o.Spear == "in" and o.Arrowyn ~= "in") then mock.err("tiers", "melee weapons don't go to melee first") end
  -- the job list has the tank tags, and the spell-item tanks-first rule is off
  local has = {}
  for _, r in ipairs(FT.Roster.ROLES or {}) do has[r[1]] = true end
  if FT.Feature("tankFirst") then mock.err("tiers", "tanks-first on spell items is still on") end
end)
-- (Update 2) officers edit a BiS list: everyone sees it, the score uses it, the robot's changes are noticed
step("u2: bis edit", function()
  local E, B = FT.BiSEdit, FT.Pages.bis
  local isMe = FT.Officers.IsMe
  FT.Officers.IsMe = function() return true end
  role("officer")
  FT.Show("bis")
  B.SelectSlot("chest")
  local slug, phase = B.Where()
  local is0 = FT.Officers.Is
  FT.Officers.Is = function(n) return true end
  local before = E.Current(slug, phase, "chest")
  if #before < 2 then mock.err("bisedit", "no chest list to edit for " .. tostring(slug)) FT.Officers.IsMe = isMe return end
  B.edit.onClick(B.edit)
  if not B.tools:IsShown() then mock.err("bisedit", "Edit mode shows no buttons") end
  -- select the second, make it BiS
  B.list.opts.onClick(B.list.items[2])
  B.toolBtns[1].onClick(B.toolBtns[1])
  local after = E.Current(slug, phase, "chest")
  if after[1] ~= before[2] then mock.err("bisedit", "Make BiS didn't move it to the top") end
  -- (Update 19) the score uses the raid (T1) list, unless WoWSims has a raid set for the spec
  local wsr = FT.WowSims and FT.WowSims.Spec(slug)
  local scored = (FT.BiSData.lists[slug] or {})[FT.Factors.BIS_PHASE] and FT.Factors.BIS_PHASE or FT.BiSData.phases[1]
  if phase == scored and not (wsr and wsr.raid and wsr.raid.chest) and FT.Factors.BisId(slug, "chest") ~= before[2] then mock.err("bisedit", "the score doesn't use the officers' list") end
  -- add an item by ID
  B.toolBtns[5].onClick(B.toolBtns[5])
  GHCLabsConfirm.input:SetText("item:777001")
  GHCLabsConfirm.ok.onClick(GHCLabsConfirm.ok)
  local ids = E.Current(slug, phase, "chest")
  if ids[#ids] ~= 777001 then mock.err("bisedit", "Add item didn't add it") end
  -- the enchant
  B.toolBtns[6].onClick(B.toolBtns[6])
  GHCLabsConfirm.input:SetText("Greater Stats")
  GHCLabsConfirm.ok.onClick(GHCLabsConfirm.ok)
  local en = FT.BiSData.enchants[slug][phase].chest
  if not (en and en[2] == "Greater Stats") then mock.err("bisedit", "the enchant didn't change") end
  -- another officer's newer edit arrives
  local key = slug .. "|" .. phase .. "|chest"
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", table.concat({ "BL", tostring(FT.Time() + 50), slug, phase, "chest", "777002," .. before[1], "", "", "" }, "\t"), "GUILD", "Sarge-Doomhowl")
  if E.Current(slug, phase, "chest")[1] ~= 777002 then mock.err("bisedit", "another officer's edit didn't arrive") end
  -- the robot's list changes underneath: noticed
  local ed = FT.db.shared.bisEdit[key]
  ed.base = "1,2,3"
  if not E.RobotChanged(slug, phase, "chest") then mock.err("bisedit", "a robot change isn't noticed") end
  B.Show()
  -- back to the robot's
  B.reset.onClick(B.reset)
  local back = E.Current(slug, phase, "chest")
  if back[1] ~= before[1] or #back ~= #before then mock.err("bisedit", "Back to the robot's list didn't restore it") end
  B.edit.onClick(B.edit)
  FT.Officers.IsMe, FT.Officers.Is = isMe, is0
end)
-- (Update 3) the pause switch: plain rolls tonight on every copy; the Test button is for officers
step("u3: test button", function()
  local isMe, is0 = FT.Officers.IsMe, FT.Officers.Is
  -- the Test button: hidden for raiders
  role("raider")
  FT.Lab.HeaderButtons()
  -- (Update 14) everyone has the Test button: raiders get the small version
  if not FT.Lab.testBtn:IsShown() then mock.err("pause", "raiders don't see the Test button") end
  FT.Officers.Is, FT.Officers.IsMe = is0, isMe
  role("officer")
  FT.Lab.HeaderButtons()
  if not FT.Lab.testBtn:IsShown() then mock.err("pause", "officers lost the Test button") end
end)
-- (Update 3) passes officers' copies logged before Update 20 still count
step("u3: passes", function()
  local p0 = FT.db.passes
  FT.db.passes = { Kragg = { { t = FT.Time() - 3600, id = 1 }, { t = FT.Time() - 7200, id = 2, small = true }, { t = FT.Time() - 40 * 86400, id = 3 } } }
  local n, small = FT.Factors.PassCount("Kragg", 30)
  if n ~= 1 or small ~= 1 then mock.err("passes", "pass count wrong: " .. n .. "/" .. small) end
  FT.db.passes = p0
end)
-- (Update 14) How it counts left the BiS tab (Rules says it); its card still works for the code that opens it
step("u3: bis how it counts", function()
  FT.Show("bis")
  local B = FT.Pages.bis
  if B.how:IsShown() then mock.err("bishow", "How it counts is still on the BiS tab") end
  B.how.onClick(B.how)
  if not (B.howText and B.howText:IsShown() and tostring(B.howText:GetText()):find("#2 or #3")) then mock.err("bishow", "How it counts doesn't show") end
end)
check("bis how it counts", GHCLabsFrame)
step("u3: bis how it counts off", function() local B = FT.Pages.bis; B.how.onClick(B.how); if B.howText:IsShown() then mock.err("bishow", "How it counts doesn't go back") end end)
-- (Update 3) the night recap (Update 20: the roll card's gives from the loot log)
step("u3: night recap", function()
  local drops0, log0 = FT.db.drops, FT.db.lootlog
  local now = FT.Time()
  local inLine0, roles0 = FT.InLine, FT.Advisor.RolesFor
  FT.InLine = function() return true end
  FT.Advisor.RolesFor = function(id) if id == 30002 then return nil end return { phys = true } end
  FT.db.drops = {
    { key = "a", itemID = 30001, link = "|cffa335ee|Hitem:30001|h[Barrow Girdle]|h|r", time = now - 600, winner = "Kragg", boss = "Barrow-Lord", kind = "raid" },
    { key = "b", itemID = 30002, link = "|cffa335ee|Hitem:30002|h[Mystery Ring]|h|r", time = now - 300, winner = "Shivv", kind = "raid" },
    { key = "c", itemID = 30003, link = "|cffa335ee|Hitem:30003|h[Old Drop]|h|r", time = now - 30 * 3600, winner = "Vexx", kind = "raid" },
  }
  FT.db.lootlog = {}
  FT.LootLog.Add({ kind = "give", id = 30001, who = "Kragg", by = "Sarge", roll = "88 + 10" })
  if FT.Loot.Rebuild then pcall(FT.Loot.Rebuild) end
  local text = FT.Recap.Text(12)
  local function has(x) if not text:find(x, 1, true) then mock.err("recap", "missing: " .. x .. "\n" .. text) end end
  has("Barrow Girdle: Kragg (roll 88 + 10, Sarge)")
  has("Mystery Ring: Shivv")
  has("1 handed out from the roll card")
  has("Stats not readable yet")
  if text:find("Old Drop", 1, true) then mock.err("recap", "an old night's drop is in tonight's recap") end
  FT.Show("people")
  FT.Pages.people.recap.onClick(FT.Pages.people.recap)
  if GHCLabsCopy then GHCLabsCopy:Hide() end
  FT.db.drops, FT.db.lootlog, FT.InLine, FT.Advisor.RolesFor = drops0, log0, inLine0, roles0
  if FT.Loot.Rebuild then pcall(FT.Loot.Rebuild) end
end)
-- (Update 3) festive touches: on in season (or by choice), off by choice; presents on your wins
step("u3: festive", function()
  local F = FT.Festive
  local f0, s0 = FT.S.festive, FT.S.snow
  if not F.InSeason(time({ year = 2026, month = 12, day = 20, hour = 12 })) or F.InSeason(time({ year = 2027, month = 1, day = 5, hour = 12 })) then mock.err("festive", "the season is wrong") end
  FT.S.festive = true
  FT.Show("home")
  F.Refresh()
  if not F.On() then mock.err("festive", "On didn't turn it on") end
  FT.Show("settings")
  FT.Pages.settings.festive:SetValue("off")
  FT.S.festive = false
  F.Refresh()
  if F.On() then mock.err("festive", "Off didn't turn it off") end
  if not tostring(F.Present(12)):find("|T") then mock.err("festive", "no present icon") end
  FT.S.festive, FT.S.snow = true, true
  FT.Show("home")
  F.Refresh()
end)
check("festive on", GHCLabsFrame)
step("u3: festive back", function() FT.S.festive = nil; FT.Festive.Refresh() end)
step("v111: rules of the batch", function()
  local F, A = FT.Factors, FT.Advisor
  -- credit by how close: within 3% full, within 8% three quarters, else half
  if F.StepOf(0) ~= 1 or F.StepOf(-3) ~= 1 or F.StepOf(-3.1) ~= 0.75 or F.StepOf(-8) ~= 0.75 or F.StepOf(-8.5) ~= 0.5 or F.StepOf(nil) ~= 1 then
    mock.err("v111", "the BiS steps are wrong") end
  -- leveling enchants half, raid enchants and unknown ids full, old copies (true) full
  if F.EnchantWorth(847) ~= 0.5 or F.EnchantWorth(2583) ~= 1 or F.EnchantWorth(true) ~= 1 or F.EnchantWorth(911) ~= 1 then mock.err("v111", "enchant worth is wrong") end
  -- healers each their own: a crit piece is worth more to a holy paladin than a holy priest; spell damage nothing
  local gs0 = C_Item.GetItemStats
  C_Item.GetItemStats = function(link)
    local id = tonumber(tostring(link):match("item:(%d+)"))
    if id == 990001 then return { ITEM_MOD_CRIT_RATING_SHORT = 14 } end
    if id == 990002 then return { RESISTANCE0_NAME = 500 } end
    if id == 990003 then return { ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 20 } end
    return gs0 and gs0(link)
  end
  A.ResetWeightsCache()
  local pal, pri = A.StatScore(990001, "holy-paladin") or 0, A.StatScore(990001, "holy-priest") or 0
  if not (pal > pri) then mock.err("v111", "crit should be worth more to a holy paladin than a holy priest: " .. pal .. " vs " .. pri) end
  local bear, war = A.StatScore(990002, "feral-tank-druid") or 0, A.StatScore(990002, "protection-warrior") or 0
  if not (bear > war * 3) then mock.err("v111", "armour should be worth far more to a bear: " .. bear .. " vs " .. war) end
  if (A.StatScore(990003, "restoration-shaman") or 0) > 0.01 then mock.err("v111", "spell damage alone is worth something to a healer") end
  C_Item.GetItemStats = gs0
  A.ResetWeightsCache()
  -- tier: the piece that gives you the 2-piece counts as at least 2.5%; not the 3rd or 4th
  local so, sp = F.SetOf, F.SetPieces
  F.SetOf = function(id) return (id == 77001 or id == 77002) and 501 or nil end
  F.SetPieces = function(who, set, skip) return who == "Aa" and 1 or 2 end
  local c = F.TierBump({ up = 1 }, "Aa", 77002)
  if c.up ~= 2.5 or not c.setTwo then mock.err("v111", "the 2-piece floor didn't apply: " .. tostring(c.up)) end
  c = F.TierBump({ up = 1 }, "Bb", 77002)
  if c.up ~= 1 then mock.err("v111", "the 2-piece floor applied to a 3rd piece") end
  c = F.TierBump({ up = 8 }, "Aa", 77002)
  if c.up ~= 8 then mock.err("v111", "the 2-piece floor lowered a bigger upgrade") end
  F.SetOf, F.SetPieces = so, sp
  -- My picks: a raider's pick, an officer's OK (only from an officer), the waiting list
  local MP = FT.MyPicks
  FT.db.raiderPicks = { Zz = { ts = 1, picks = { head = 12345 } } }
  local close0 = MP.Close
  MP.Close = function() return false end
  if #MP.Waiting() ~= 1 then mock.err("v111", "a far pick isn't waiting for an officer") end
  if F.PicksOf("Zz").head.ok then mock.err("v111", "a far pick counts before an officer's OK") end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "MO\t" .. tostring(mock.now + 1) .. "\tZz\thead\t12345", "GUILD", "Shivv-Doomhowl")
  local isOff = FT.Officers.Is
  FT.Officers.Is = function(n) return tostring(n):find("Jelly") ~= nil or isOff(n) end
  if F.PicksOf("Zz").head.ok and not isOff("Shivv-Doomhowl") then mock.err("v111", "a raider's OK counted") end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "MO\t" .. tostring(mock.now + 2) .. "\tZz\thead\t12345", "GUILD", "Jelly-Doomhowl")
  if not F.PicksOf("Zz").head.ok then mock.err("v111", "an officer's OK didn't count") end
  if #MP.Waiting() ~= 0 then mock.err("v111", "an OK'd pick is still waiting") end
  -- a new pick needs a new OK
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "MP\t" .. tostring(mock.now + 3) .. "\thead=12399;nonsense=5", "GUILD", "Zz-Doomhowl")
  if F.PicksOf("Zz").head.ok then mock.err("v111", "a changed pick kept the old OK") end
  if FT.db.raiderPicks.Zz.picks.nonsense then mock.err("v111", "a pick for a slot that doesn't exist was kept") end
  FT.Officers.Is = isOff
  MP.Close = close0
  FT.db.raiderPicks = nil
  FT.db.shared.pickOk = nil
  -- the full Why: packed by the lead, read back the same by everyone
  local rank = A.Rank(19019)
  local packed = FT.Why.Pack({ id = 19019, who = rank[1] and rank[1].who, rank = rank })
  local f = {}
  for v in (packed .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = v end
  local id, who, back = FT.Why.Unpack(f)
  if id ~= 19019 then mock.err("v111", "the Why's message lost the item") end
  local n = 0
  for _, r in ipairs(rank) do
    if not r.excluded then
      n = n + 1
      local b
      for _, x in ipairs(back) do if x.who == r.who then b = x end end
      if not (b and (b.bonus or 0) == (r.bonus or 0) and (b.onList or false) == (r.onList or false) and b.gearBonus == FT.Score.GearBonus(r)) then mock.err("v111", "the Why's message changed " .. r.who .. "'s place or bonus") break end
    end
  end
  if n == 0 then mock.err("v111", "nobody in play to check the Why's message with") end
  if #packed > 255 * 8 then mock.err("v111", "the Why's message is too long: " .. #packed) end
  -- (Update 21, Jay Dec 24: no waiting) after an epic: nothing banks for losing a roll; who was named and didn't roll
  -- is noted as passing, for the officers
  local p0 = FT.db.passes
  FT.db.passes = {}
  FT.Why.LostOut({ { who = "Qa", onList = true }, { who = "Qb", onList = true } }, "Qa", 555)
  if next(FT.db.passes) then mock.err("v111", "no names: nobody should be noted as passing") end
  FT.Why.LostOut({}, "Qa", 556, { Qa = true, Qf = true, Qg = false })
  if not (FT.db.passes.Qg and FT.db.passes.Qg[1].v21) or FT.db.passes.Qf then mock.err("v111", "named: only who didn't roll is noted as passing") end
  if FT.Why.Bonus or FT.Factors.Wait then mock.err("v111", "the waiting nights are still there") end
  FT.db.passes = p0
end)
step("v110: enchants go out with the gear", function()
  local link0, id0 = GetInventoryItemLink, GetInventoryItemID
  GetInventoryItemID = function(_, slot) if slot == 1 then return 20000 elseif slot == 5 then return 20001 end end
  GetInventoryItemLink = function(_, slot)
    if slot == 1 then return "|cffa335ee|Hitem:20000:2583::::::::60:::::|h[Helm]|h|r" elseif slot == 5 then return "|cffa335ee|Hitem:20001::::::::60:::::|h[Chest]|h|r" end
  end
  local n0 = #mock.sent
  FT.Advisor.SendGear(true)
  mock.run(15)
  local part4
  for i = n0 + 1, #mock.sent do if mock.sent[i].text:find("^Q\t[%d%.]+\t4\t") then part4 = mock.sent[i].text end end
  if not part4 then mock.err("enchants", "no enchant part in the gear message")
  elseif not part4:match("\t1:2583$") then mock.err("enchants", "the enchanted slots read wrong (v1.11: slot:enchant): " .. part4) end
  local me = FT.db.gear[FT.Me()]
  if not (me and me.ench and me.ench[1] and not me.ench[5]) then mock.err("enchants", "my own gear doesn't keep which slots are enchanted") end
  -- and a raider's copy reads it
  local ts = tostring(mock.now + 5)
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "Q\t" .. ts .. "\t1\tcombat-rogue\t20000,0,0,0,20001", "GUILD", "Shivv-Doomhowl")
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "Q\t" .. ts .. "\t4\tcombat-rogue\t1,5", "GUILD", "Shivv-Doomhowl")
  local g = FT.db.gear.Shivv
  if not (g and g.ench and g.ench[1] and g.ench[5]) then mock.err("enchants", "the enchant part from another copy wasn't kept") end
  -- (v1.11) with the enchant's id
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "Q\t" .. ts .. "\t4\tcombat-rogue\t1:2583,5:847", "GUILD", "Shivv-Doomhowl")
  g = FT.db.gear.Shivv
  if not (g and g.ench and g.ench[1] == 2583 and g.ench[5] == 847) then mock.err("enchants", "the enchant ids from another copy weren't kept") end
  GetInventoryItemLink, GetInventoryItemID = link0, id0
end)
step("u21: half the biggest upgrade makes the list", function()
  Recipe({ 3, 18, 16, -5 }, function()
    local _, _, rank = FT.Advisor.Pick(55501)
    local l = table.concat(rank.list or {}, ",")
    if not (l == "Bb,Cc" or l == "Cc,Bb") then mock.err("score", "18% and 16% should roll (half of 18 is 9; 3% isn't), got " .. l) end
  end)
  -- the bonus orders the list: +20 prepared tonight, up to +20 for gear
  Recipe({ 3, 18, 16, -5 }, function()
    local _, why, rank = FT.Advisor.Pick(55501)
    if not (rank.list[1] == "Cc" and Row(rank, "Cc").bonus == 25 and Row(rank, "Bb").bonus == 10) then
      mock.err("score", "Cc (prepared, gear 25%) +25 should lead Bb (unprepared, gear 50%) +10: " .. tostring(rank.list[1]) .. " " .. tostring(Row(rank, "Cc").bonus) .. " " .. tostring(Row(rank, "Bb").bonus)) end
    if not tostring(why):find("Cc +25", 1, true) then mock.err("score", "the pick's line doesn't name the roll: " .. tostring(why)) end
  end, { gear = { Bb = 0.5, Cc = 0.25 }, prep = { Bb = false, Cc = true } })
  -- a recent winner sits out while someone else on the list hasn't won
  Recipe({ 3, 18, 16, -5 }, function()
    local _, _, rank = FT.Advisor.Pick(55501)
    if not (#rank.list == 1 and rank.list[1] == "Cc" and Row(rank, "Bb").sitting) then mock.err("score", "Bb won last raid night: Cc rolls alone, Bb sits out") end
  end, { recent = { Bb = true } })
end)
-- (Update 21, Jay Dec 24) the officer's call: when GHCLabs can't tell who it's for, no list, a best guess
step("u21: the officer's call", function()
  -- nobody gets a real upgrade (5%+) and it's nobody's BiS
  Recipe({ 2, 3, 1, -5 }, function()
    local who, why, rank, sure = FT.Advisor.Pick(55501)
    if rank.officer ~= "small" or #rank.list ~= 0 or sure then mock.err("officer", "small upgrades should be the officers' call: " .. tostring(rank.officer)) end
    if who ~= "Bb" then mock.err("officer", "its best guess should be the biggest upgrade (Bb, 3%), got " .. tostring(who)) end
    local ex = FT.Advisor.Explain(55501, rank)
    if not ex.summary:find("Officer's call") then mock.err("officer", "the Why doesn't say it's the officers' call: " .. ex.summary) end
    local sl = FT.ML.Shortlist(55501)
    if #sl.list ~= 0 or not sl.officer or not (sl.others[1] and sl.others[1].who == "Bb") then mock.err("officer", "the roll card should start empty with the guess first") end
  end)
  -- an effect piece: its stats aren't an upgrade for anyone, but it has an on-use or equip effect the game names
  local spell0, gspell0 = C_Item.GetItemSpell, GetItemSpell
  C_Item.GetItemSpell = function(id) if tonumber(id) == 55501 then return "Quick Retreat", 99001 end end
  GetItemSpell = C_Item.GetItemSpell
  Recipe({ -2, -1, -3, -4 }, function()
    local who, _, rank = FT.Advisor.Pick(55501)
    if rank.officer ~= "effect" then mock.err("officer", "an item with an effect nobody's stats want should be the officers' call, got " .. tostring(rank.officer) .. " / " .. tostring(rank[1] and rank[1].excluded)) end
    if who ~= "Dd" then mock.err("officer", "the guess with no stat upgrade should be the biggest bonus (Dd), got " .. tostring(who)) end
  end, { gear = { Dd = 0.6 } })
  C_Item.GetItemSpell, GetItemSpell = spell0, gspell0
  -- a real upgrade or a BiS: GHCLabs is sure
  Recipe({ 2, 3, 1, 8 }, function()
    local _, _, rank = FT.Advisor.Pick(55501)
    if rank.officer or rank.list[1] ~= "Dd" then mock.err("officer", "an 8% upgrade isn't the officers' call") end
  end)
end)
step("v14: not an upgrade is out", function()
  Recipe({ -5, 3, -1, 50 }, function()
    local who, _, rank = FT.Advisor.Pick(55501)
    if who ~= "Dd" then mock.err("score", "Dd should win, got " .. tostring(who)) end
    if not (Row(rank, "Aa").excluded and Row(rank, "Cc").excluded) then mock.err("score", "a downgrade was in play") end
  end)
end)
-- (Update 17) an epic whose worth is an effect: stats saying "not an upgrade" don't put anyone out; the officers decide
-- (Update 20, Jay Dec 17) off spec after main specs: a second spec comes in only when nobody's main spec gets a real
-- upgrade; it counts 6 hours after it's set
step("u20: off spec after main specs", function()
  local A = FT.Advisor
  local r0 = FT.db.roster.Aa
  local function Flex(age) FT.db.roster.Aa = { class = "WARRIOR", spec = "fury-warrior", flex = "protection-warrior", flexTs = FT.Time() - age, how = "addon" } end
  local roles0 = A.RolesFor
  A.RolesFor = function() return { phys = true, tank = true } end
  local function Run(ups, fn)
    Recipe(ups, function()
      local ss = A.StatScore
      A.StatScore = function(id, slug) if id == 55501 and slug == "protection-warrior" then return 130 end return ss(id, slug) end
      A.ClearStats()
      local ok, err = pcall(fn)
      A.StatScore = ss
      if not ok then mock.err("flex", tostring(err)) end
    end)
  end
  -- nobody's main spec gains 5%: Aa comes in on Protection
  Flex(7 * 3600)
  Run({ 2, 1, 3, 1 }, function()
    local who, _, rank = A.Pick(55501)
    local a = Row(rank, "Aa")
    if not (a and a.flex == "protection-warrior" and not a.excluded) then mock.err("flex", "with no main-spec upgrade, Aa's off spec didn't come in: " .. tostring(a and (a.excluded or a.flex))) end
    if who ~= "Aa" then mock.err("flex", "the off-spec upgrade should be the pick, got " .. tostring(who)) end
    if not FT.ML.Why(a):find("off spec") then mock.err("flex", "the shortlist doesn't say off spec: " .. FT.ML.Why(a)) end
  end)
  -- someone's main spec gains a real upgrade: off specs stay out
  Run({ 2, 8, 3, 1 }, function()
    local _, _, rank = A.Pick(55501)
    local a = Row(rank, "Aa")
    if a and a.flex then mock.err("flex", "an off spec came in while Bb's main spec gains 8%") end
  end)
  -- set an hour ago: it waits
  Flex(3600)
  Run({ 2, 1, 3, 1 }, function()
    local _, _, rank = A.Pick(55501)
    local a = Row(rank, "Aa")
    if a and a.flex then mock.err("flex", "an off spec set an hour ago already counts") end
  end)
  FT.db.roster.Aa = r0
  A.RolesFor = roles0
  -- your own: any other spec of your class, not your main one; the hello carries it
  local s0, t0 = FT.S.flexSpec, FT.S.flexTs
  local _, class = UnitClass("player")
  local other
  for _, sp in ipairs(FT.BiSData.specs) do if sp[2] == class and sp[1] ~= FT.Team.MySpec() then other = sp[1] break end end
  if other then
    FT.Team.SetMyFlex(other)
    if FT.Team.MyFlex() ~= other then mock.err("flex", "your off spec wasn't kept") end
    mock.run(2)
    local hello
    for i = #mock.sent, 1, -1 do if mock.sent[i].text:find("^H\t") then hello = mock.sent[i].text break end end
    if not (hello and hello:find("\t" .. other .. "\t", 1, true)) then mock.err("flex", "the hello doesn't carry your off spec: " .. tostring(hello)) end
    if FT.Team.SetMyFlex("frost-mage") ~= false and class ~= "MAGE" then mock.err("flex", "another class's spec was taken as your off spec") end
    FT.Show("home")
  end
  FT.S.flexSpec, FT.S.flexTs = s0, t0
  -- another copy's hello
  FT.Roster.Note("Zflex", "WARRIOR", 60, "20", "addon", "fury-warrior", false, 1, "protection-warrior", tostring(FT.Time() - 8 * 3600))
  if FT.db.roster.Zflex.flex ~= "protection-warrior" then mock.err("flex", "another copy's off spec wasn't kept") end
  FT.db.roster.Zflex = nil
end)
check("u20 off spec on me", GHCLabsFrame)
step("u17: effect pieces stay in", function()
  FT.FitData = FT.FitData or {}
  local e0 = FT.FitData.effects
  FT.FitData.effects = { [55501] = 1 }
  if not FT.Advisor.HasEffect(55501) or FT.Advisor.HasEffect(55502) then mock.err("u17", "HasEffect reads the list wrong") end
  Recipe({ -5, 3, -1, 50 }, function()
    local who, _, rank = FT.Advisor.Pick(55501)
    if Row(rank, "Aa").excluded or Row(rank, "Cc").excluded then mock.err("u17", "an effect piece's stat downgrade still put someone out") end
    if not Row(rank, "Aa").effect then mock.err("u17", "Aa isn't marked in for the effect") end
    if who ~= "Dd" then mock.err("u17", "Dd (+50%) should still win, got " .. tostring(who)) end
  end)
  -- nobody's stats say upgrade: the biggest bonus is the guess, not the disenchant
  Recipe({ -5, -3, -1, -8 }, function()
    local who, _, rank = FT.Advisor.Pick(55501)
    if who ~= "Cc" then mock.err("u17", "with no stat upgrade, the biggest bonus (Cc) should be the guess for the effect piece, got " .. tostring(who)) end
    local why = FT.Advisor.Explain(55501, rank)
    if not (why and why.summary or ""):find("effect") then mock.err("u17", "Why doesn't say it went for its effect") end
  end, { gear = { Cc = 0.6 } })
  FT.FitData.effects = e0
end)
-- (Update 18) the master-loot roll, the PvP roll and Call the raid (Extra/Logic21.lua, UI11.lua, UI12.lua)
RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
mock.mlGiven, mock.randomRolls, mock.sounds = {}, 0, 0
function GiveMasterLoot(slot, i) mock.mlGiven[#mock.mlGiven + 1] = { slot = slot, i = i } end
function GetMasterLootCandidate(slot, i) return mock.mlCands and mock.mlCands[i] or nil end
function RandomRoll(a, b) mock.randomRolls = mock.randomRolls + 1 end
local sound0 = PlaySound
PlaySound = function(...) mock.sounds = mock.sounds + 1 return true end
local function Said(pat)
  for i = #mock.chat, math.max(1, #mock.chat - 8), -1 do if mock.chat[i].msg:find(pat) then return mock.chat[i].msg end end
end
local function SentKind(kind)
  for i = #mock.sent, math.max(1, #mock.sent - 30), -1 do if mock.sent[i].text:match("^([^\t]+)") == kind then return mock.sent[i] end end
end
local ML, RC = FT.ML, FT.RaidCall
local u18rank, u18tools, u18inRaid = mock.rank, FT.state.tools, mock.inRaid
local function InRaid(on)
  for _, n in ipairs({ "Aa", "Bb", "Cc", "Dd", "Pugz" }) do
    for i = #mock.raid, 1, -1 do if mock.raid[i] == n then table.remove(mock.raid, i) end end
    if on then table.insert(mock.raid, n) end
  end
  mock.inRaid = on and true or false
  if FT.Team.Dirty then FT.Team.Dirty() end
end
step("u18: the shortlist", function()
  role("officer")
  Recipe({ 30, 20, 5, -5 }, function()
    local sl = ML.Shortlist(55501)
    local names = {}
    for _, c in ipairs(sl.list) do names[#names + 1] = c.who end
    table.sort(names)
    if table.concat(names, ",") ~= "Aa,Bb" then mock.err("u18", "the shortlist should be Aa and Bb (at least half of +30%), got " .. table.concat(names, ",")) end
    local others = {}
    for _, c in ipairs(sl.others) do others[c.who] = true end
    if not others.Cc then mock.err("u18", "Cc (+5%) isn't offered to add") end
    for _, c in ipairs(sl.list) do if c.who == "Bb" and ML.Bonus(c) ~= 15 then mock.err("u18", "gear 75% and unprepared should be +15, got " .. ML.Bonus(c)) end end
    if sl.pvp then mock.err("u18", "a strength piece was called a PvP piece") end
  end, { gear = { Bb = 0.75 }, prep = { Aa = false, Bb = false, Cc = false, Dd = false } })
end)
step("u18: a recent winner sits out", function()
  role("officer")
  Recipe({ 30, 20, 5, -5 }, function()
    mock.quality[60099] = 4
    local d = { key = "u18:1", itemID = 60099, link = "item:60099", winner = "Aa", kind = "raid", time = time() - 3600 }
    table.insert(FT.db.drops, d)
    FT.Loot.dirty = true
    local sl = ML.Shortlist(55501)
    if #sl.list ~= 1 or sl.list[1].who ~= "Bb" then mock.err("u18", "Aa won tonight and should sit out") end
    if not (sl.sitting[1] and sl.sitting[1].c.who == "Aa") then mock.err("u18", "Aa isn't shown sitting out") end
    for i = #FT.db.drops, 1, -1 do if FT.db.drops[i] == d then table.remove(FT.db.drops, i) end end
    FT.Loot.dirty = true
    mock.quality[60099] = nil
  end)
end)
step("u18: a PvP piece", function()
  local stats0 = GetItemStats
  GetItemStats = function() return { ITEM_MOD_STAMINA_SHORT = 18, ITEM_MOD_ATTACK_POWER_SHORT = 14, ITEM_MOD_RANGED_ATTACK_POWER_SHORT = 14, ITEM_MOD_CRIT_RATING_SHORT = 1 } end
  if not ML.StaminaHeavy(55501) then mock.err("u18", "Drape of the Black Thorn's stats should read as a PvP piece") end
  if not ML.LooksPvP(55501, nil, { { who = "Aa", up = 2 }, { who = "Bb", up = 1 } }) then mock.err("u18", "nobody's upgrade: it should be flagged PvP") end
  if ML.LooksPvP(55501, nil, { { who = "Aa", up = 12 } }) then mock.err("u18", "a real upgrade for someone: not a PvP piece") end
  GetItemStats = function() return { ITEM_MOD_STAMINA_SHORT = 25, ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 8, ITEM_MOD_STRENGTH_SHORT = 6 } end
  if ML.StaminaHeavy(55501) then mock.err("u18", "tank gear (defense) was called a PvP piece") end
  GetItemStats = stats0
end)
step("u18: the roll, read and handed over", function()
  role("officer")
  InRaid(true)
  Recipe({ 30, 20, 5, -5 }, function()
    local sl = ML.Shortlist(55501)
    local list = {}
    for _, c in ipairs(sl.list) do list[#list + 1] = { who = c.who, bonus = ML.Bonus(c) } end
    list[#list + 1] = { who = "Pugz", bonus = 0, pug = true }
    mock.chat = {}
    ML.Start(55501, nil, list, false)
    mock.run(1.5)
    if not Said("^ROLL .*/roll") then mock.err("u18", "Start roll didn't post the roll call") end
    if not SentKind("MR") then mock.err("u18", "who's rolling didn't go to the raid's mugs") end
    mock.fire("CHAT_MSG_SYSTEM", "Aa rolls 40 (1-100)")
    mock.fire("CHAT_MSG_SYSTEM", "Zz rolls 99 (1-100)")
    mock.fire("CHAT_MSG_SYSTEM", "Aa rolls 95 (1-100)")
    mock.fire("CHAT_MSG_SYSTEM", "Bb rolls 30 (1-50)")
    mock.fire("CHAT_MSG_SYSTEM", "Bb rolls 30 (1-100)")
    local s = ML.session
    if s.rolls.Zz then mock.err("u18", "someone not on the list was counted") end
    if s.rolls.Aa ~= 40 then mock.err("u18", "only the first roll counts: Aa should be 40, got " .. tostring(s.rolls.Aa)) end
    if s.closed then mock.err("u18", "closed before the pug rolled") end
    mock.fire("CHAT_MSG_ADDON", "GHCLabs", "MP\t" .. s.sid, "RAID", "Pugz-Doomhowl")
    if not s.closed then mock.err("u18", "everyone rolled or passed: the roll should close") end
    local r = ML.Results(s)
    if r[1].who ~= "Bb" or r[1].total ~= 45 then mock.err("u18", "Bb 30 + 15 bonus = 45 should lead, got " .. tostring(r[1].who) .. " " .. tostring(r[1].total)) end
    mock.loot = { { id = 55501 } }
    mock.mlCands = { "Kragg", "Bb", "Aa" }
    mock.mlGiven = {}
    ML.Give("Bb")
    mock.run(1.5)
    if not (mock.mlGiven[1] and mock.mlGiven[1].slot == 1 and mock.mlGiven[1].i == 2) then mock.err("u18", "Give didn't hand it to Bb through master loot") end
    if not Said("Bb takes .*30 %+ 15 bonus = 45") then mock.err("u18", "the result line is wrong: " .. tostring(mock.chat[#mock.chat] and mock.chat[#mock.chat].msg)) end
    if ML.session then mock.err("u18", "the roll didn't end after Give") end
    mock.loot, mock.mlCands = {}, nil
  end, { gear = { Bb = 0.75 }, prep = { Aa = false, Bb = false, Cc = false, Dd = false } })
  InRaid(false)
end)
step("u18: a tie rolls off", function()
  role("officer")
  InRaid(true)
  local s = ML.Start(55501, nil, { { who = "Aa", bonus = 5 }, { who = "Bb", bonus = 0 } }, false)
  mock.fire("CHAT_MSG_SYSTEM", "Aa rolls 50 (1-100)")
  mock.fire("CHAT_MSG_SYSTEM", "Bb rolls 55 (1-100)")
  local tie = ML.Tie(s)
  if not (tie and #tie == 2) then mock.err("u18", "55 and 55 should tie") end
  ML.Cancel()
  InRaid(false)
end)
step("u18: officer card", function()
  role("officer")
  InRaid(true)
  Recipe({ 30, 20, 5, -5 }, function()
    ML.queue = {}
    ML.Queue(55501)
    if ML.Frame() and ML.Frame():IsShown() then mock.err("u18", "the card opened by itself (the mug opens it)") end
    ML.cardOpen = false
    ML.Toggle()
    if not (ML.Frame() and ML.Frame():IsShown()) then mock.err("u18", "the officer's card didn't open from the mug") end
  end, { gear = { Bb = 0.75 }, prep = { Aa = false, Bb = false, Cc = false, Dd = false } })
end)
check("u18 officer card", ML.Frame())
-- (Update 21, Jay Dec 24) the X on someone the advisor listed asks why; the reason goes in their Why
step("u21: officer card, take off with a reason", function()
  Recipe({ 30, 20, 5, -5 }, function()
    ML.queue = {}
    ML.Queue(55501)
    ML.cardOpen = true
    ML.Draw()
    local w = ML.Frame()
    if not (w and w:IsShown()) then mock.err("u21", "no officer card") return end
    local e = ML.Current()
    local first = e and e.st and e.st.chosen[1]
    if not first then mock.err("u21", "nobody on the card's list") return end
    -- the first row's X
    local row = ML.CardRows()[1]
    if not row then mock.err("u21", "no row with an X") return end
    row.x.onClick()
    if not (w.ask and w.ask:IsShown()) then mock.err("u21", "the X on a listed raider should ask why") return end
    mock.snap = true
  end, { gear = { Bb = 0.75 }, prep = { Aa = false, Bb = false, Cc = false, Dd = false } })
end)
check("u21 officer card asking", ML.Frame())
step("u21: officer card, taken off", function()
  Recipe({ 30, 20, 5, -5 }, function()
    local w = ML.Frame()
    local e = ML.Current()
    local who = e.st.asking
    w.askBox:SetText("core healer first")
    w.askGo.onClick()
    if not FT.Advisor.TakenOff(e.id, who) then mock.err("u21", "Take off didn't take " .. tostring(who) .. " off") end
    for _, n in ipairs(ML.Current().st.chosen) do if n == who then mock.err("u21", who .. " is still on the card's list") end end
    if w.ask:IsShown() then mock.err("u21", "the why box stayed open") end
  end, { gear = { Bb = 0.75 }, prep = { Aa = false, Bb = false, Cc = false, Dd = false } })
end)
check("u21 officer card taken off", ML.Frame())
step("u21: officer card, put back", function()
  local e = ML.Current()
  for who in pairs((FT.Advisor.off[e.id] or { who = {} }).who) do FT.Advisor.PutBack(e.id, who) end
  ML.Draw()
end)
step("u18: officer card, PvP", function()
  local looks = ML.LooksPvP
  ML.LooksPvP = function() return true end
  Recipe({ 2, 1, -5, -5 }, function()
    ML.queue = {}
    ML.Queue(55502)
  end)
  ML.LooksPvP = looks
end)
check("u18 officer card pvp", ML.Frame())
step("u18: officer card, PvP on", function()
  local w = ML.Frame()
  if w and w.pvp and w.pvp:IsShown() then w.pvp:GetScript("OnClick")(w.pvp) else mock.err("u18", "no PvP switch on a PvP piece") end
end)
check("u18 officer card pvp on", ML.Frame())
step("u18: officer card, rolling", function()
  local w = ML.Frame()
  w.btn1.onClick()
  if not ML.session then mock.err("u18", "Start roll didn't start the roll") return end
  ML.session.rolls[ML.session.order[1]] = 77
  ML.Draw()
end)
check("u18 officer card rolling", ML.Frame())
step("u18: officer card, roll in", function()
  if ML.session then ML.Close() end
  ML.GiveMenu()
end)
check("u18 officer card roll in", ML.Frame())
step("u18: officer card done", function()
  ML.Cancel()
  for _, e in ipairs(ML.queue) do e.done = true end
  ML.Draw()
  InRaid(false)
  if ML.Frame():IsShown() then mock.err("u18", "the card should close when nothing's left") end
end)
-- (Update 19) no Roll / Pass bar: a raider's copy keeps who's rolling for the mug, and counts the rolls
step("u18: raider's mug watch", function()
  role("raider")
  mock.inRaid = true
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "MR\t991\t55501\t0\t20\tJay:15,Kragg:0", "RAID", "Kragg-Doomhowl")
  local w = ML.watch
  if not (w and w.mine and w.myBonus == 15) then mock.err("u18", "a listed raider's copy doesn't know they're on the roll") end
  if ML.asked then mock.err("u18", "the old Roll bar was asked for") end
  mock.fire("CHAT_MSG_SYSTEM", "Jay rolls 61 (1-100)")
  mock.fire("CHAT_MSG_SYSTEM", "Shivv rolls 99 (1-100)")
  if not (w.rolls.Jay == 61 and not w.rolls.Shivv) then mock.err("u18", "the raider's card counted the wrong rolls") end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "MD\t991\tJay", "RAID", "Kragg-Doomhowl")
  if ML.watch then mock.err("u18", "the roll's end didn't clear the raider's mug") end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "MR\t993\t55501\t0\t20\tKragg:0", "RAID", "Kragg-Doomhowl")
  if not ML.watch or ML.watch.mine then mock.err("u18", "someone not on the list should watch, not roll") end
  ML.watch = nil
  -- a raider can't start a roll
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "MR\t994\t55501\t0\t20\tJay:0", "RAID", "Shivv-Doomhowl")
  if ML.watch and ML.watch.sid == "994" then mock.err("u18", "a raider's roll message was obeyed") end
  ML.watch = nil
  mock.inRaid = false
end)
step("u18: call the raid", function()
  role("officer")
  RC.lastSent = nil
  mock.sent = {}
  if not RC.Send("Hyjal in 15, invites going out") then mock.err("u18", "the call didn't go") end
  mock.run(1.5)
  local m = SentKind("RC")
  if not (m and m.channel == "GUILD") then mock.err("u18", "the call didn't go to the guild") end
  if RC.Send("again") then mock.err("u18", "a second call inside 5 minutes went out") end
  local c = RC.Latest()
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "RA\t" .. c.id .. "\tcoming", "GUILD", "Kragg-Doomhowl")
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "RA\t" .. c.id .. "\tlate", "GUILD", "Shivv-Doomhowl")
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "RA\t" .. c.id .. "\tno", "GUILD", "Brakk-Doomhowl")
  local t = RC.Tally(c)
  if #t.coming ~= 1 or #t.late ~= 1 or #t.no ~= 1 then mock.err("u18", "the answers weren't counted") end
  RC.Open()
end)
check("u18 call panel", RC.Panel())
step("u18: a raider gets the call", function()
  if RC.Panel() then RC.Panel():Hide() end
  role("raider")
  local s0 = mock.sounds
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "RC\t5551\tHyjal in 15, invites going out", "GUILD", "Kragg-Doomhowl")
  if not (RC.Banner() and RC.Banner():IsShown()) then mock.err("u18", "no banner for the raider") end
  if mock.sounds ~= s0 + 1 then mock.err("u18", "no ready-check sound") end
end)
check("u18 call banner", RC.Banner())
step("u18: answering, settings, combat, raiders can't call", function()
  mock.sent = {}
  RC.Answer("coming")
  mock.run(1.5)
  if RC.Banner():IsShown() then mock.err("u18", "the banner stayed after answering") end
  if not SentKind("RA") then mock.err("u18", "the answer didn't go back") end
  -- banner and sound off
  FT.S.callBanner, FT.S.callSound = false, false
  local s0 = mock.sounds
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "RC\t5552\tPulling in 5", "GUILD", "Kragg-Doomhowl")
  if RC.Banner():IsShown() or mock.sounds ~= s0 then mock.err("u18", "banner or sound came with both turned off") end
  FT.S.callBanner, FT.S.callSound = nil, nil
  -- in combat: it waits
  local icl = InCombatLockdown
  InCombatLockdown = function() return true end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "RC\t5553\tSummons up", "GUILD", "Kragg-Doomhowl")
  if RC.Banner():IsShown() then mock.err("u18", "the banner showed in combat") end
  InCombatLockdown = icl
  mock.fire("PLAYER_REGEN_ENABLED")
  if not RC.Banner():IsShown() then mock.err("u18", "the banner didn't show after combat") end
  RC.HideBanner()
  -- a raider's call isn't obeyed
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "RC\t5554\tfake", "GUILD", "Shivv-Doomhowl")
  if RC.Banner():IsShown() then mock.err("u18", "a raider's call was shown") end
  if RC.Send("me too") then mock.err("u18", "a raider sent a call") end
  PlaySound = sound0
  -- back as it was for the tests after these
  RC.heard, RC.lastSent = nil, nil
  ML.queue, ML.session, ML.asked = {}, nil, nil
  mock.rank, mock.inRaid = u18rank, u18inRaid
  mock.fire("GUILD_ROSTER_UPDATE")
  FT.SetView(u18tools and "officer" or "raider")
end)
step("u21: prep and gear tilt the roll", function()
  -- Aa +20%, unprepared, no gear part; Bb +12%, prepared, gear 50%: both roll (half of 20 is 10), Bb +30 leads
  Recipe({ 20, 12, -5, -5 }, function()
    local who, _, rank = FT.Advisor.Pick(55501)
    if who ~= "Bb" or #rank.list ~= 2 then mock.err("score", "Bb (+30) should lead Aa (+0) on the roll, got " .. tostring(who)) end
    if Row(rank, "Bb").bonus ~= 30 or Row(rank, "Aa").bonus ~= 0 then mock.err("score", "the bonuses should be 30 and 0") end
  end, { gear = { Bb = 0.5 }, prep = { Aa = false, Bb = true } })
end)
-- (Update 21, Jay Dec 24) core raiders first (officers tag them), an officer taking someone off with a reason, and
-- the healers' line from our logs (officers only, never part of the roll)
step("u21: core first, taken off, healers", function()
  local S = FT.Score
  local function D(c) local r = S.Decide(c) return r, table.concat(r.list, ",") end
  local _, l1 = D({ { who = "A", up = 20, core = false }, { who = "B", up = 12, core = true } })
  if l1 ~= "B" then mock.err("core", "a core raider on the list: the rest wait, got " .. l1) end
  local _, l2 = D({ { who = "A", up = 20, core = false }, { who = "B", up = 3, core = true } })
  if l2 ~= "A" then mock.err("core", "no core raider on the list (B's 3% is too small): A rolls, got " .. l2) end
  local _, l3 = D({ { who = "A", up = 20 }, { who = "B", up = 12 } })
  if l3 ~= "A,B" and l3 ~= "B,A" then mock.err("core", "nobody tagged: the rule does nothing, got " .. l3) end
  -- through the advisor: tag Bb core, then take Bb off with a reason
  Recipe({ 20, 12, -5, -5 }, function()
    FT.db.sampleCore = nil
    FT.Team.SetCore("Bb", true)
    local _, _, rank = FT.Advisor.Pick(55501)
    if not (Row(rank, "Bb").onList and not Row(rank, "Aa").onList and Row(rank, "Aa").coreFirst) then mock.err("core", "Bb (core) should roll alone, Aa waits") end
    if not FT.Advisor.Why(Row(rank, "Aa")):find("core raiders first", 1, true) then mock.err("core", "Aa's Why should say core raiders first") end
    FT.Advisor.TakeOff(55501, "Bb", "  core healer, first, | ")
    _, _, rank = FT.Advisor.Pick(55501)
    local b = Row(rank, "Bb")
    if not (b.takenOff and tostring(b.excluded):find("taken off by an officer: core healer", 1, true)) then mock.err("takeoff", "Bb should be out with the reason, got " .. tostring(b.excluded)) end
    if not Row(rank, "Aa").onList then mock.err("takeoff", "with Bb off, Aa should roll") end
    local pack = FT.Why.Pack({ id = 55501, who = "Aa", rank = rank })
    if not pack:find("taken off by an officer", 1, true) then mock.err("takeoff", "the Why message doesn't carry the reason") end
    FT.Advisor.PutBack(55501, "Bb")
    _, _, rank = FT.Advisor.Pick(55501)
    if not Row(rank, "Bb").onList then mock.err("takeoff", "put back: Bb rolls again") end
    FT.Advisor.TakeOff(55501, "Bb", "")
    _, _, rank = FT.Advisor.Pick(55501)
    if not tostring(Row(rank, "Bb").excluded):find("officer's call", 1, true) then mock.err("takeoff", "no reason given: it says officer's call") end
    FT.Fire("FT_ML_GIVEN", 55501, "Aa")
    if FT.Advisor.TakenOff(55501, "Bb") then mock.err("takeoff", "a given item forgets who was taken off") end
    FT.Team.SetCore("Bb", false)
    FT.db.sampleCore = nil
  end, { prep = { Aa = false, Bb = false } })
  -- the healers: their percentile against the other healers on the same kills
  local w0 = FT.WCLData
  FT.WCLData = { players = {
    H1 = { kills = { { "bd", "X", 1, "hps", "Holy", 10 }, { "bd", "Y", 2, "hps", "Holy", 80 }, { "bd", "Z", 3, "hps", "Holy", 5 } } },
    H2 = { kills = { { "bd", "X", 1, "hps", "Restoration", 60 }, { "bd", "Y", 2, "hps", "Restoration", 40 } } },
    H3 = { kills = { { "bd", "X", 1, "hps", "Restoration", 50 } } },
    D1 = { kills = { { "bd", "X", 1, "dps", "Fury", 99 } } },
  } }
  local h = FT.Factors.HealerVs("H1")
  if not (h and h.below == 1 and h.of == 2 and h.median == 45) then mock.err("healers", "H1: below on 1 of 2 shared kills, median 45 of those (Z had nobody to compare)") end
  if FT.Factors.HealerVs("D1") then mock.err("healers", "a DPS gets no healer line") end
  if not tostring(FT.Factors.HealerLine("H1")):find("1 of 2", 1, true) then mock.err("healers", "the line should say 1 of 2") end
  FT.WCLData = w0
end)
step("v14: one purple a night", function()
  Recipe({ 50, 8, -5, -5 }, function()
    local who, _, rank = FT.Advisor.Pick(55501)
    if who ~= "Bb" then mock.err("score", "Aa won tonight: Bb should get it, got " .. tostring(who)) end
  end, { won = { Aa = true } })
  Recipe({ 50, -5, -5, -5 }, function()
    local who = FT.Advisor.Pick(55501)
    if who ~= "Aa" then mock.err("score", "nobody else can use it: Aa should get a second one, got " .. tostring(who)) end
  end, { won = { Aa = true } })
end)
step("u21: unreadable: the officers' call", function()
  Recipe({ 3, 18, 10, 50 }, function()
    GetItemStats = function() return {} end
    FT.Advisor.ClearStats()
    local _, _, rank = FT.Advisor.Pick(55501)
    if rank.readable then mock.err("score", "it read an item with no stats") end
    if rank.officer ~= "unreadable" or #rank.list ~= 0 then mock.err("score", "an unreadable item should be the officers' call, got " .. tostring(rank.officer)) end
  end)
end)
step("v14: recipe, armour", function()
  local inst = GetItemInfoInstant
  if not (FT.Advisor.CanWear and D.players.Jay) then return end
  GetItemInfoInstant = function(id) if tonumber(id) == 55504 then return 55504, "Armor", "Plate", "INVTYPE_CHEST", 134400, 4, 4 end return inst(id) end
  C_Item.GetItemInfoInstant = GetItemInfoInstant
  local class = D.players.Jay.class
  D.players.Jay.class = "ROGUE"
  if FT.Advisor.CanWear("Jay", 55504) then mock.err("recipe", "a rogue can wear plate") end
  D.players.Jay.class = "WARRIOR"
  if not FT.Advisor.CanWear("Jay", 55504) then mock.err("recipe", "a warrior can't wear plate") end
  D.players.Jay.class = class
  GetItemInfoInstant = inst; C_Item.GetItemInfoInstant = inst
end)
-- the rules themselves (Update 21): the same answers the simulator relies on
do
  local S = FT.Score
  if S.Bonus({ prepped = true }) ~= 20 or S.Bonus({ gear = 0.5, prepped = false }) ~= 10 or S.Bonus({ gear = 1, prepped = true }) ~= 40
    or S.Bonus({ gear = 0.3 }) ~= 6 or S.Bonus({ gear = 2, prepped = true }) ~= 40 then
    mock.err("score", "the bonus is 20 prepared plus up to 20 for gear") end
  if S.Bonus({ gear = 1, prepped = true, pug = true }) ~= 0 then mock.err("score", "a pug rolls with no bonus") end
  if S.Bonus({ wait = 9, attended = 8, nights = 8 }) ~= 0 then mock.err("score", "nights of waiting or attendance still count") end
  local function D(c) local r = S.Decide(c) return r, table.concat(r.list, ",") end
  local _, l = D({ { who = "A", up = 12 }, { who = "B", up = 6 }, { who = "C", up = 5.9 } })
  if l ~= "A,B" then mock.err("score", "half of 12% is 6%: A and B roll, got " .. l) end
  local _, l2 = D({ { who = "A", up = 12 }, { who = "B", up = 2, bis = 1 } })
  if l2 ~= "A" then mock.err("score", "a BiS with a small upgrade shouldn't roll against a big one, got " .. l2) end
  local r2b = D({ { who = "A", up = 3 }, { who = "B", up = 2, bis = 1 } })
  if r2b.officer ~= "small" or r2b.guess ~= "B" then mock.err("score", "a BiS under 5%: the officers' call, its BiS raider the guess") end
  local r3 = D({ { who = "A", up = 3 }, { who = "B", up = 4 } })
  if r3.officer ~= "small" or r3.guess ~= "B" then mock.err("score", "under 5% for all: the officers' call, guess B") end
  local r4 = D({ { who = "A", up = 12, recentWin = true }, { who = "B", up = 8 } })
  if table.concat(r4.list, ",") ~= "B" or r4.sitting[1] ~= "A" then mock.err("score", "a recent winner sits out while someone else hasn't won") end
  local r5 = D({ { who = "A", up = 12, recentWin = true } })
  if r5.list[1] ~= "A" then mock.err("score", "a recent winner alone on the list still rolls") end
  local _, l6 = D({ { who = "A", up = 12, attended = 1, nights = 8 }, { who = "B", up = 6, attended = 8, nights = 8 } })
  if l6 ~= "A,B" and l6 ~= "B,A" then mock.err("score", "attendance shouldn't keep anyone off the list, got " .. l6) end
  local _, l8 = D({ { who = "A", up = 12, pug = true }, { who = "B", up = 8 } })
  if l8 ~= "B" then mock.err("score", "guild first: the pug rolls only when no guild member is on the list, got " .. l8) end
  local _, l9 = D({ { who = "A", up = 12, pug = true } })
  if l9 ~= "A" then mock.err("score", "a pug alone on the list rolls, got " .. l9) end
  local r10 = D({ { who = "A", up = 10, gear = 0.2, prepped = true }, { who = "B", up = 10, gear = 0.9, prepped = true } })
  if r10.list[1] ~= "B" then mock.err("score", "the bigger bonus leads the list") end
  local r7 = D({ { who = "A", up = 1, unreadable = true }, { who = "B", up = 1, unreadable = true } })
  if r7.officer ~= "unreadable" then mock.err("score", "an unreadable item is the officers' call") end
end
-- (v1.9) Forever's names: "Name Realm" (a space) is the character Name; saved long names go short once
do
  local S = FT.Roster.Short
  for _, t in ipairs({ { "Grimbear Deathhoof", "Grimbear" }, { "Jolly-Forever", "Jolly" }, { "Kragg", "Kragg" }, { "Ð\195\169ath Wrath", "Ð\195\169ath" } }) do
    if S(t[1]) ~= t[2] then mock.err("names", t[1] .. " should be " .. t[2] .. ", got " .. tostring(S(t[1]))) end
  end
  FT.Comm.Heard("Jolly Forever")
  -- (v1.10) whispers go to "First-Last" (Forever: Gargul whispers that way)
  if FT.Comm.Full("Jolly") ~= "Jolly-Forever" then mock.err("names", "a whisper to Jolly wouldn't use First-Last: " .. tostring(FT.Comm.Full("Jolly"))) end
  -- two people with one first name: both go by their full name, and a whisper finds the right one
  FT.Comm.Heard("Cline Gloomhaunt"); FT.Comm.Heard("Cline Brightwater")
  if S("Cline Gloomhaunt") ~= "Cline Gloomhaunt" or S("Cline-Brightwater") ~= "Cline Brightwater" then mock.err("names", "two Clines became one: " .. tostring(S("Cline Gloomhaunt"))) end
  if FT.Comm.Full("Cline Brightwater") ~= "Cline-Brightwater" then mock.err("names", "a whisper to Cline Brightwater: " .. tostring(FT.Comm.Full("Cline Brightwater"))) end
  if S("Jolly Forever") ~= "Jolly" then mock.err("names", "a first name nobody shares should stay short") end
end
-- (v1.8) parses (shown to officers, not part of loot): damage dealers against their own class
do
  local rec0, players = FT.Memory.Recent, {}
  local P = { Pw1 = { "WARRIOR", 60 }, Pw2 = { "WARRIOR", 50 }, Pw3 = { "WARRIOR", 55 }, Pw4 = { "WARRIOR", 70 },
    Pr1 = { "ROGUE", 90 }, Pr2 = { "ROGUE", 95 }, Pr3 = { "ROGUE", 99 } }
  for n, x in pairs(P) do players[n] = D.players[n]; D.players[n] = { class = x[1], role = "phys", slug = x[1] == "ROGUE" and "combat-rogue" or "fury-warrior" } end
  FT.Memory.Recent = function(who, n) local x = P[who] if not x then return rec0(who, n) end return { { parse = x[2] }, { parse = x[2] }, { parse = x[2] } } end
  local v = FT.Factors.Parse("Pw1")
  if not v or math.abs(v - 100 * 2 / 3) > 0.5 then mock.err("parse", "a warrior should be compared with warriors (66.7), got " .. tostring(v)) end
  FT.Memory.Recent = rec0
  for n in pairs(P) do D.players[n] = players[n] end
end
-- (Update 20) My loot: every epic handed out from the roll card you were in line for, from the loot log's Why
step("u20: my loot from the roll card", function()
  local me = D.me or UnitName("player")
  local log0 = FT.db.lootlog
  FT.db.lootlog = {}
  local rank = { list = { "Bb", me },
    { who = "Bb", onList = true, up = 9, gear = 0.75, bonus = 15, prepped = false },
    { who = me, onList = true, up = 12, gear = 0.5, bonus = 10, prepped = false },
    { who = "Cc", excluded = "won an epic tonight" } }
  local pack = FT.Why.Pack({ id = 55501, who = "Bb", rank = rank, roll = "71 + 15", named = { Bb = true, [me] = true } })
  FT.LootLog.Add({ kind = "give", id = 55501, who = "Bb", by = "Sarge", roll = "71 + 15", pack = pack })
  FT.LootLog.Add({ kind = "give", id = 55502, who = "Bb", by = "Sarge", pack = FT.Why.Pack({ id = 55502, who = "Bb", rank = { list = { "Bb" }, { who = "Bb", onList = true, bonus = 5 } } }) })
  local M = FT.Pages.mine
  local calls = M.Calls()
  if #calls ~= 1 then mock.err("mine", "My loot should list the one epic you were in line for, got " .. #calls) end
  local x = calls[1]
  if x and not (x.winner == "Bb" and x.roll == "71 + 15" and x.onList and x.bonus == 10) then
    mock.err("mine", "My loot's row is wrong: " .. tostring(x.winner) .. " " .. tostring(x.roll) .. " " .. tostring(x.onList) .. " +" .. tostring(x.bonus)) end
  FT.Show("mine")
  -- the log row opens Why for Discord
  FT.Show("history")
  local H = FT.Pages.history
  if not H.log then mock.err("mine", "Past nights has no log list") else H.log.opts.onClick(FT.db.lootlog[1]) end
  if not (GHCLabsCopy and GHCLabsCopy:IsShown()) then mock.err("mine", "clicking a roll-card give in the log didn't open Why") end
  if GHCLabsCopy then GHCLabsCopy:Hide() end
  FT.db.lootlog = log0
end)
check("u20 my loot", GHCLabsFrame)
-- prep is read at each boss pull
step("v14: prep at the pull", function()
  mock.inRaid = true
  local me = UnitName("player")
  local sent0 = #mock.sent
  mock.encounter = true
  mock.fire("ENCOUNTER_START", 1, "Test Boss", 1, 20)
  mock.run(1)
  -- messages wait for the fight to end
  mock.encounter = false
  mock.fire("ENCOUNTER_END", 1, "Test Boss", 1, 20, 0)
  mock.run(3)
  local list = FT.db.prepLog[me]
  local last = list and list[#list]
  if not (last and (last.pulls or 0) >= 1) then mock.err("prep", "the pull wasn't counted") end
  local j
  for i = sent0 + 1, #mock.sent do if mock.sent[i].text:find("^J\t") and mock.sent[i].text:find("\tP$") then j = true end end
  if not j then mock.err("prep", "the pull wasn't shared") end
  mock.inRaid = false
end)
-- Make officer: a leader makes Shivv an officer; only a leader's list is taken
step("v12: make officer", function()
  role("officer")
  local sent0 = #mock.sent
  if not FT.Officers.Set("Shivv", true) then mock.err("officers", "a leader couldn't make Shivv an officer") end
  if not FT.Officers.Is("Shivv") then mock.err("officers", "Shivv isn't an officer") end
  mock.run(3)
  local f
  for i = sent0 + 1, #mock.sent do if mock.sent[i].text:find("^F\t") and mock.sent[i].text:find("Shivv") then f = true end end
  if not f then mock.err("officers", "the officer list wasn't shared") end
  FT.Show("people")
end)
check("v12 people", GHCLabsFrame)
step("v12: people buttons", function()
  -- (Update 3) Make / Remove officer is in the side panel for whoever you click
  local PE = FT.Pages.people
  PE.Select("Shivv")
  local b = PE.side.officer
  local remove = b:IsShown() and b.label:GetText()
  if remove ~= "Remove officer" then mock.err("officers", "Shivv's panel doesn't say Remove officer: " .. tostring(remove)) end
end)
step("v12: a raider's officer list is ignored", function()
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "F\t" .. (mock.now + 5000) .. "\tMendi", "GUILD", "Shivv-Doomhowl")
  if FT.Officers.Is("Mendi") then mock.err("officers", "a non-leader made someone an officer") end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "F\t" .. (mock.now + 6000) .. "\tMendi,Shivv", "GUILD", "Kragg-Doomhowl")
  if not FT.Officers.Is("Mendi") then mock.err("officers", "a leader's officer list wasn't taken") end
  FT.Officers.Set("Mendi", false)
  FT.Officers.Set("Shivv", false)
  if FT.Officers.Is("Shivv") then mock.err("officers", "Remove officer didn't take") end
end)
step("v12: people as a raider", function() role("raider"); FT.Show("people") end)
do
  local f, shown = FT.Pages.people.list, true
  while f do if not f:IsShown() then shown = false end f = f:GetParent() end
  if shown then mock.err("officers", "a raider reached People") end
end
-- Me: your spot, what changed, the next raid, what to bring
step("v12: me", function()
  role("raider")
  FT.Team.Sync(true)
  local m = FT.Factors.Mine(D.me)
  FT.db.spot = { day = "2000-01-01", place = (m.full or 0) - 5, role = "bonus" }
  FT.S.mySpec = nil; FT.S.specLock = nil
  FT.Show("home")
  -- no spec yet: Me asks for one, top right
  if not FT.Pages.home.place.prompt:IsShown() then mock.err("me", "no spec, and Me doesn't ask for one") end
  FT.Team.SetMySpec("combat-rogue")
  FT.Pages.home.Show()
end)
check("v12 me", GHCLabsFrame)
do
  local P = FT.Pages.home
  local m = FT.Factors.Mine(D.me)
  local t = P.place.why:GetText() or ""
  if not t:find("bonus is up 5 since") then mock.err("me", "Me didn't say your bonus is up 5: " .. t) end
  for i, w in ipairs({ "Prep", "Pre-BiS", "Enchants" }) do
    local r = P.place.rows[i]
    if not (r and r:IsShown() and (r.name:GetText() or "") == w and (r.note:GetText() or "") ~= "") then mock.err("me", "Me doesn't show " .. w .. " with what it's made of") end
  end
  -- (Update 16) parses are out of the score: no row for them
  for _, r in ipairs(P.place.rows) do if r:IsShown() and (r.name:GetText() or "") == "Parses" then mock.err("me", "Me still shows Parses") end end
  -- the spec: lock it in, then it can't change until an officer unlocks it
  if not P.lock:IsShown() then mock.err("spec", "no Lock in button") end
  P.lock.onClick(P.lock)
  if not FT.Team.MyLock() then mock.err("spec", "Lock in didn't lock") end
  if P.lock:IsShown() then mock.err("spec", "still offering Lock in after locking") end
  if FT.Team.SetMySpec("assassination-rogue") ~= false or FT.Team.MySpec() ~= "combat-rogue" then mock.err("spec", "a locked spec changed") end
  local sent = false
  mock.run(1)
  -- (the lock is the 7th field: H, version, class, level, stamp, spec, lock, build, off spec, its time)
  for _, m2 in ipairs(mock.sent) do
    local f = {}
    for v in (m2.text .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = v end
    if f[1] == "H" and tonumber(f[7] or "") then sent = true end
  end
  if not sent then
    local last = {}
    for i = math.max(1, #mock.sent - 3), #mock.sent do last[#last + 1] = tostring(mock.sent[i].text) end
    mock.err("spec", "the hello doesn't carry the lock: live=" .. tostring(D.live) .. " officer(Shivv)=" .. tostring(FT.Officers.Is("Shivv")) .. " last: " .. table.concat(last, " | "))
  end
  -- an officer unlocks it: it hears and lets go
  local off
  for _, n in ipairs({ "Shivv", "Kragg", "Mendi", "Brakk", "Hexxa", "Ironhide" }) do if not off and FT.Officers.Is(n) and n ~= D.me then off = n end end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", table.concat({ "SU", D.me, tostring(time() + 5) }, "\t"), "GUILD", (off or "Shivv") .. "-Doomhowl")
  if FT.Team.MyLock() then mock.err("spec", "an officer's unlock didn't unlock it") end
  P.Show()
  if (P.place.big:GetText() or "") ~= ("+" .. tostring(m.bonus)) then mock.err("me", "the big number isn't your roll's bonus: " .. tostring(P.place.big:GetText())) end
  if not P.place.meter:IsShown() then mock.err("me", "no meter toward your next epic") end
  if (P.place.of:GetText() or ""):find(" line") then mock.err("me", "Me still talks about a line") end
  if not P.bring.big:GetText() or P.bring.big:GetText() == "" then mock.err("me", "Bring says nothing") end
  if (P.bring.hit:GetText() or ""):find("Hit") then mock.err("me", "Bring still shows hit (it's on Talents now)") end
end
step("u21: home's next epic", function()
  FT.Show("home")
  -- (Update 21, Jay Dec 24) what your roll's bonus comes from: prep, and gear's two halves; no waiting, no attendance
  local rows = FT.Pages.home.place.rows
  if (rows[1].name:GetText() or "") ~= "Prep" then mock.err("home", "Home's first row isn't Prep") end
  for _, r in ipairs(rows) do
    local n = r:IsShown() and r.name:GetText() or ""
    if n == "Waiting" or n == "Attendance" then mock.err("home", "Home still shows " .. n) end
  end
  if rows[4] and rows[4]:IsShown() then mock.err("home", "Home shows a fourth row") end
end)
check("u21 home next epic", GHCLabsFrame)
step("v12: bring", function() FT.Show("bring") end)
check("v12 bring", GHCLabsFrame)
-- the rules are short: no card over 16 words, no line over 10
do
  local function Words(t) local n = 0 for _ in tostring(t):gmatch("%S+") do n = n + 1 end return n end
  step("v12: rules", function() FT.Show("rules") end)
  for _, c in ipairs(FT.Pages.rules.cards) do if Words(c.text) > 16 then mock.err("rules", "a card is too long: " .. c.text) end end
  -- (v1.10) How it works: five steps, a card per part (its points, exactly what earns them, where you stand), the
  -- rules around it, an example; no Questions card
  local R = FT.Pages.rules
  if #R.stepRows ~= 5 then mock.err("rules", "not five steps on your end") end
  if R.faq or (R.qRows and #R.qRows > 0) then mock.err("rules", "the Questions card is back") end
  local open = 0
  for _, r in ipairs(R.partRows) do if r.card:IsShown() and r.name:IsShown() then open = open + 1 end end
  if open ~= #R.partRows then mock.err("rules", "not every part has a card (" .. open .. " shown)") end
  -- (Update 21) one card per rule of the roll; no points anywhere
  local keys = {}
  for _, r in ipairs(R.partRows) do keys[#keys + 1] = r.key end
  if table.concat(keys, ",") ~= "line,list,roll,prep,call,gear,core" then mock.err("rules", "the cards aren't the roll's rules: " .. table.concat(keys, ",")) end
  for _, r in ipairs(R.partRows) do
    if Words(r.words) > 40 then mock.err("rules", "a part's card is too long: " .. r.words) end
    if r.words:find("points") then mock.err("rules", r.key .. "'s card still talks about points") end
    if (r.key == "roll" or r.key == "prep" or r.key == "gear") and not (r.you:GetText() or ""):find("You") then mock.err("rules", r.key .. "'s card doesn't say where you stand") end
  end
  for _, r in ipairs(R.ruleRows) do if Words(r.words) > 20 then mock.err("rules", "a rule is too long: " .. r.words) end end
  -- (Update 21) three worked examples through the real rules (Data/Extra4.lua): who rolls, prepared or not, the
  -- officer's call. Each example's words must say what the rules do.
  if not (R.exFoot:GetText() or ""):find("roll") then mock.err("rules", "the first example doesn't end in who rolls: " .. tostring(R.exFoot:GetText())) end
  if not (R.lead:GetText() or ""):find("not AI") then mock.err("rules", "How it works doesn't say it's fixed math, not AI") end
  local function Of(ex, who) for _, x in ipairs(ex.rows) do if x.who == who then return x end end end
  local e1, e2, e3 = FT.RulesText.Example(1), FT.RulesText.Example(2), FT.RulesText.Example(3)
  if not (Of(e1, "Kael").onList and Of(e1, "Brakka").onList and not Of(e1, "Vexx").onList and Of(e1, "Kael").bonus == 34 and Of(e1, "Brakka").bonus == 28) then mock.err("rules", "example 1: Kael (+34) and Brakka (+28) roll, Vexx (BiS, 3%) doesn't") end
  if not (Of(e2, "Sela").bonus == 30 and Of(e2, "Rynn").bonus == 10) then mock.err("rules", "example 2: Sela +30 prepared, Rynn +10 not") end
  if not (e3.officer and e3.guess == "Shivv") then mock.err("rules", "example 3: the officer's call, best guess Shivv") end
  local dtxt = FT.RulesText.Discord()
  for _, k in ipairs({ "plus 20 if you came prepared", "up to 20 for your gear", "No nights of waiting", "officer's call", "not AI" }) do if not dtxt:find(k, 1, true) then mock.err("rules", "the Discord rules miss: " .. k) end end
  if dtxt:find("points") then mock.err("rules", "the Discord rules still talk about points") end
  check("rules, the roll", GHCLabsFrame)
end
-- v1.4 MythicSim: sim stat weights, either source counts as BiS, hybrid specs, the Talents page
step("v14: sims data", function()
  local S = FT.SimData
  local n = 0
  for _ in pairs(S.weights) do n = n + 1 end
  if n < 30 then mock.err("sims", "only " .. n .. " specs have sim weights") end
  local w = FT.Advisor.SimWeights("fire-mage")
  -- (Dec 9) the robot updates the sims twice a day: read today's number rather than writing one in
  local want = S.weights["fire-mage"].dps.ITEM_MOD_HIT_RATING_SHORT
  if not (w and want and want > 0 and w.ITEM_MOD_HIT_RATING_SHORT == want) then mock.err("sims", "fire mage's hit isn't the sim's " .. tostring(want)) end
  -- (Update 9) WoWSims has the priests' healing weights; a healer with none there (Holy Paladin) keeps the guide's
  if FT.Advisor.SimWeights("holy-paladin") then mock.err("sims", "a healer got sim weights no sim has") end
  if not FT.Advisor.SimWeights("holy-priest") then mock.err("sims", "WoWSims' Holy Priest weights didn't come through") end
  local t = FT.Advisor.SimWeights("protection-paladin")
  if not (t and (t.ITEM_MOD_STAMINA_SHORT or 0) >= 0.5) then mock.err("sims", "a tank's weights left out survival") end
  -- (Dec 9) today's picks, read from the data the robot keeps up to date
  local mm = S.bis["marksmanship-hunter"] or {}
  if not (mm.head and FT.Factors.SimPick("marksmanship-hunter", "head", mm.head)) then mock.err("sims", "MythicSim's head pick isn't BiS") end
  if not (mm["finger 2"] and FT.Factors.SimPick("marksmanship-hunter", "finger 1", mm["finger 2"])) then mock.err("sims", "a ring in MythicSim's second ring slot isn't BiS") end
  if FT.Factors.SimPick("marksmanship-hunter", "head", 12345) then mock.err("sims", "any old item counts as BiS") end
  local found
  for _, sp in ipairs(FT.BiSData.specs) do if sp[1] == "fury-protection-warrior" then found = true end end
  if not found then mock.err("sims", "Fury-prot isn't in the spec list") end
  if not FT.PREP.specs["ret-protection-paladin"] then mock.err("sims", "Ret-prot has no raid prep") end
  if not FT.BiSData.lists["frostfire-mage"] then mock.err("sims", "Frostfire has no BiS list") end
  -- hit: worth nothing at the cap, at least crit under it
  local A = FT.Advisor
  local stats0 = GetItemStats
  GetItemStats = function() return { ITEM_MOD_HIT_RATING_SHORT = 10, ITEM_MOD_STRENGTH_SHORT = 10 } end
  A.ResetWeightsCache()
  local capped, under = A.StatScore(424242, "arms-warrior", "capped"), A.StatScore(424242, "arms-warrior", "under")
  if not (capped and under and under > capped) then mock.err("sims", "hit under the cap isn't worth more than at it") end
  GetItemStats = stats0
  A.ResetWeightsCache()
end)
-- v1.5 Talents: the game's own trees (a made-up rogue's, MythicSim's talent names), the sim build's points on them
do
  local TREES = {
    { "Assassination", { { "Improved Gouge", 3 }, { "Remorseless Attacks", 2 }, { "Malice", 5 }, { "Ruthlessness", 3 }, { "Improved Expose Armor", 2 },
      { "Improved Slice and Dice", 3 }, { "Vigor", 2 }, { "Blood Splatter", 1 }, { "Lethality", 2 }, { "Vile Poisons", 5 }, { "Cold Blood", 1 },
      { "Improved Poisons", 5 }, { "Relentless Strikes", 5 }, { "Venom", 1 }, { "Improved Kidney Shot", 2 }, { "Seal Fate", 3 }, { "Mutilate", 1 } } },
    { "Combat", { { "Coup de Grace", 3 }, { "Efficient Strikes", 2 }, { "Lightning Reflexes", 5 }, { "Puncturing Wounds", 3 }, { "Deflection", 3 },
      { "Precision", 3 }, { "Improved Sprint", 2 }, { "Endurance", 2 }, { "Riposte", 1 }, { "Composure", 2 }, { "Improved Kick", 2 },
      { "Flawless Execution", 1 }, { "Weapon Expertise", 2 }, { "Aggression", 3 }, { "Dual Wield Specialization", 2 }, { "Blade Flurry", 1 },
      { "Hack and Slash", 5 }, { "Flash of Steel", 5 }, { "Adrenaline Rush", 1 } } },
    { "Subtlety", { { "Setup", 3 }, { "Master of Deception", 3 }, { "Opportunity", 5 }, { "Dirty Deeds", 2 }, { "Camouflage", 3 },
      { "Improved Ambush", 3 }, { "Dirty Tricks", 2 }, { "Initiative", 3 }, { "Premeditation", 1 }, { "Serrated Blades", 3 }, { "Elusiveness", 2 },
      { "Ghostly Strike", 1 }, { "Quick Getaway", 2 }, { "Heightened Senses", 2 }, { "Preparation", 1 }, { "Hemorrhage", 1 }, { "Boot Knife", 5 }, { "Death Mark", 1 } } },
  }
  function GetNumTalentTabs() return 3 end
  function GetTalentTabInfo(t) return TREES[t] and TREES[t][1], 132292, 0, "tree" .. t end
  function GetNumTalents(t) return TREES[t] and #TREES[t][2] or 0 end
  -- the game lists them in its own order, not row by row: reversed here, so the page has to sort
  function GetTalentInfo(t, i)
    local list = TREES[t] and TREES[t][2]
    if not list then return nil end
    local j = #list - i + 1
    local x = list[j]
    return x[1], 132292, math.floor((j - 1) / 3) + 1, (j - 1) % 3 + 1, 0, x[2]
  end
end
-- (Update 4.1, the guild test) your casts count toward duty; another unit's secret name in a fight is never compared
step("u41: duty casts, secret units", function()
  local M = FT.Memory
  local realGetTime, now = GetTime, 100
  GetTime = function() return now end
  M.StartDuty()
  M.OnMe("UNIT_SPELLCAST_START"); now = now + 2.5; M.OnMe("UNIT_SPELLCAST_STOP")
  now = now + 3; M.OnMe("UNIT_SPELLCAST_SUCCEEDED")
  local f = M.meFrame
  -- a secret unit name, the way Forever hands one over in a fight: comparing it is an error in the game
  local realSecret = issecretvalue
  local secret = setmetatable({}, { __eq = function() error("attempt to compare a secret string value") end,
    __tostring = function() return "secret" end })
  issecretvalue = function(v) return v == nil and false or rawequal(v, secret) end
  local ok, err = pcall(f:GetScript("OnEvent"), f, "UNIT_SPELLCAST_START", secret, secret)
  if not ok then mock.err("duty", "a secret unit name broke the duty tracker: " .. tostring(err)) end
  issecretvalue = realSecret
  local act = M.EndDuty(10)
  GetTime = realGetTime
  -- 2.5 s cast + an instant's 1.5 s global cooldown, out of 10 s
  if not (act and math.abs(act - 0.4) < 0.01) then mock.err("duty", "your own casts didn't count toward duty: " .. tostring(act)) end
end)
-- (Update 5) one key in, and back where you were
step("u5: keys and where it opens", function()
  if not (BINDING_NAME_GHCLABS_TOGGLE and GHCLabs_Toggle and GHCLabs_Me) then mock.err("keys", "the key bindings aren't named") end
  local binds, saved = { ["SHIFT-G"] = "", ["CTRL-G"] = "TOGGLEBAG1" }, false
  local sb, gba, gbk, svb = rawget(_G, "SetBinding"), rawget(_G, "GetBindingAction"), rawget(_G, "GetBindingKey"), rawget(_G, "SaveBindings")
  SetBinding = function(k, a) binds[k] = a; return true end
  GetBindingAction = function(k) return binds[k] or "" end
  GetBindingKey = function(a) for k, v in pairs(binds) do if v == a then return k end end end
  SaveBindings = function() saved = true end
  local set, skipped = FT.Keys.Suggest()
  if binds["SHIFT-G"] ~= "GHCLABS_TOGGLE" then mock.err("keys", "a free key wasn't set") end
  if binds["CTRL-G"] ~= "TOGGLEBAG1" then mock.err("keys", "a key already in use was taken over") end
  if not (skipped and skipped[1] == "Ctrl-G" and saved) then mock.err("keys", "the skipped key isn't reported or the keys weren't saved") end
  if FT.Keys.Text() ~= "Shift-G" then mock.err("keys", "keys text: " .. tostring(FT.Keys.Text())) end
  rawset(_G, "SetBinding", sb); rawset(_G, "GetBindingAction", gba); rawset(_G, "GetBindingKey", gbk); rawset(_G, "SaveBindings", svb)
  -- the tab you left comes back; after 30 minutes away, Me
  FT.Show("loot"); GHCLabsFrame:Hide()
  FT.Show()
  if FT.Lab.Current() ~= "loot" then mock.err("open", "didn't reopen on the tab you left: " .. tostring(FT.Lab.Current())) end
  GHCLabsFrame:Hide(); FT.Lab.hiddenAt = FT.Time() - 31 * 60
  FT.Show()
  if FT.Lab.Current() ~= "me" then mock.err("open", "after 30 minutes away it didn't open on Me") end
  if FT.S.lastPage ~= "me" then mock.err("open", "the last tab isn't saved") end
  GHCLabs_Me()
  if GHCLabsFrame:IsShown() then mock.err("keys", "the Me key didn't close Me when it was open") end
end)
-- (Update 6) prep by role and by stat, enchants remembered, Minor Haste in full, the Points you control card
step("u6: prep and enchant rules", function()
  local M, P = FT.Memory, FT.PREP
  local function E(...) local t = {} for _, id in ipairs({ ... }) do t[#t + 1] = { id = id, stats = P.elixirs[id] } end return t end
  local phys = M.UsefulStats("fury-warrior", "WARRIOR")
  local heal = M.UsefulStats("holy-priest", "PRIEST")
  local enh = M.UsefulStats("enhancement-shaman", "SHAMAN")
  if M.CountElixirs(E(12451, 13452), phys) ~= 2 then mock.err("prep", "Juju Power and Mongoose should count as two") end
  if M.CountElixirs(E(12451, 250351), phys) ~= 1 then mock.err("prep", "two Strength elixirs counted twice") end
  if M.CountElixirs(E(13452, 250351), phys) ~= 1 then mock.err("prep", "two 2% crit elixirs counted twice") end
  if M.CountElixirs(E(12451, 12460, 13452), phys) ~= 3 then mock.err("prep", "three different stats should count three") end
  -- (a healer: Juju Power does nothing; Mongoose's 2% crit counts, Wowhead: "any 2% crit elixir that is cheaper")
  if M.CountElixirs(E(12451, 13452), heal) ~= 1 then mock.err("prep", "a healer's Juju Power counted, or Mongoose's crit didn't") end
  if M.CountElixirs(E(250333, 250341), heal) ~= 2 then mock.err("prep", "Cleric's and Mageblood should count for a healer") end
  if M.CountElixirs(E(13454, 12451), enh) ~= 2 then mock.err("prep", "an Enhancement Shaman's Greater Arcane didn't count") end
  -- (Update 15) everyone brings a flask; tanks Flask of the Titans, a spec without a WoWSims flask its role's
  if not (M.Wants("fury-warrior").flask and M.Wants("protection-warrior").flask and M.Wants("holy-priest").flask) then mock.err("prep", "someone isn't asked for a flask") end
  if M.Wants("fury-warrior").elixirs ~= 1 then mock.err("prep", "more than one elixir is asked") end
  local function Flask(slug) for _, c in ipairs(P.ForSpec(slug)) do if c.kind == "flask" then return c.id end end end
  if Flask("fury-warrior") ~= 274274 then mock.err("prep", "a Fury Warrior's flask isn't Natural Aggression: " .. tostring(Flask("fury-warrior"))) end
  if Flask("protection-paladin") ~= 13510 or Flask("feral-tank-druid") ~= 13510 then mock.err("prep", "a tank's flask isn't Flask of the Titans") end
  if Flask("arcane-mage") ~= 13512 or Flask("holy-priest") ~= 13511 then mock.err("prep", "a caster or healer flask is wrong") end
  -- one of each kind, one of each needed
  local kinds = {}
  for _, c in ipairs(P.ForSpec("combat-rogue")) do
    kinds[c.kind] = (kinds[c.kind] or 0) + 1
    -- (Update 19) a 4-hour raid: flasks 2, elixirs 4, stones 8 (by how long they last), food 10, Blasted Lands 1
    local want = ({ flask = 2, elixir = 4, imbue = 8, food = 10, blasted = 1 })[c.kind]
    if want and c.need ~= want then mock.err("prep", "Combat needs " .. c.need .. " of a " .. c.kind .. ", not " .. want) end
  end
  for _, k in ipairs({ "flask", "elixir", "food", "blasted", "imbue" }) do if kinds[k] ~= 1 then mock.err("prep", "Combat's list has " .. tostring(kinds[k]) .. " " .. k) end end
  -- (Update 19, Jay) every hunter is asked for Lesser Mana Oil; Survival (melee weave) too
  if P.ImbueFor("marksmanship-hunter") ~= 20747 or P.ImbueFor("beast-mastery-hunter") ~= 20747 then mock.err("prep", "a ranged hunter isn't asked for Lesser Mana Oil: " .. tostring(P.ImbueFor("marksmanship-hunter"))) end
  if P.Need("flask", 2) ~= 1 or P.Need("elixir", 6) ~= 6 or P.Need("imbue", 4) ~= 8 then mock.err("prep", "the counts don't follow the raid's length") end
  if not P.ImbueFor("survival-hunter") then mock.err("prep", "Survival isn't asked for a stone") end
  -- Flask of Petrification never counts as the flask; any other does
  local ua0 = C_UnitAuras
  local function On(id, name)
    C_UnitAuras = { GetAuraDataByIndex = function(_, i) if i == 1 then return { spellId = id, name = name } end end }
    local f = M.MyBuffs()
    C_UnitAuras = ua0
    return f
  end
  if On(17624, "Flask of Petrification") then mock.err("prep", "Flask of Petrification counted as a flask") end
  if not On(1293741, "Flask of Natural Aggression") then mock.err("prep", "a Natural flask didn't count") end
  if FT.WEAK_ENCHANTS[931] then mock.err("ench", "Minor Haste (931) still counts half") end
  -- an enchant worn this week still counts after swapping to an unenchanted piece; after a week it doesn't
  local F, who = FT.Factors, "Enchtest"
  FT.db.enchSeen = nil
  FT.Advisor.NoteSeen(who, { slots = { [15] = 111 }, ench = { [15] = 1888 } })
  if F.EnchantIn(who, { 15 }, { slots = { [15] = 222 }, ench = {} }) ~= 1 then mock.err("ench", "a swapped-off enchant wasn't remembered") end
  FT.db.enchSeen[who][15].t = FT.Time() - 8 * 86400
  if F.EnchantIn(who, { 15 }, { slots = { [15] = 222 }, ench = {} }) ~= 0 then mock.err("ench", "an enchant from over a week ago still counts") end
  FT.db.enchSeen[who] = nil
  -- the card: four sockets, a status, the gear half, counts in halves
  if FT.Control.HalfText(14.25) ~= "14.5" or FT.Control.HalfText(7) ~= "7" then mock.err("control", "counts aren't in halves: " .. FT.Control.HalfText(14.25)) end
  FT.Show("home")
  local c = FT.Pages.home.bring
  local shown = 0
  for _, s in ipairs(c.left.sockets) do if s:IsShown() then shown = shown + 1 end end
  -- (Update 14) a DPS: two elixirs, food, a Blasted Lands buff, a stone or oil (the flask is optional for them)
  local want = #FT.Control.Prep().sockets
  if shown ~= want or want < 4 then mock.err("control", "Points you control shows " .. shown .. " sockets, not " .. want) end
  if (c.big:GetText() or "") == "" then mock.err("control", "no prep status") end
  if (c.right.head.val:GetText() or "") == "" then mock.err("control", "no gear points") end
  c.refresh.onClick(c.refresh)
  if not (c.when:GetText() or ""):find("just now") then mock.err("control", "Refresh doesn't say when") end
end)
check("u6 me", GHCLabsFrame)
-- v1.6 healer duty: four parts, dispels only where somebody dispelled, deaths shared
step("v16: duty", function()
  local M = FT.Memory
  local a = { t = 1000, boss = "Test Boss", act = 0.9, mana = 0.4, disp = 0, deaths = 0, size = 10 }
  local d, parts = M.Duty(a)
  if not (d and parts.cast and parts.mana and parts.deaths == 10) then mock.err("duty", "a healer alone on a clean kill has no duty grade") end
  if parts.disp then mock.err("duty", "dispels counted on a fight nobody dispelled") end
  local b = { t = 1000, boss = "Test Boss", act = 0.9, mana = 0.4, disp = 4, deaths = 2, size = 10 }
  local _, pb = M.Duty(b)
  if not pb.disp then mock.err("duty", "dispels not counted on a fight with dispels") end
  if not (pb.deaths and pb.deaths < 10) then mock.err("duty", "the raid's deaths didn't cost anything") end
  -- a heard kill carries a healer's duty
  M.Note("Faithe", { t = 5000, boss = "Duty Boss", dps = 50, hps = 900, act = 0.8, mana = 0.5, disp = 3, deaths = 1, size = 10 })
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", table.concat({ "M", "5001", "Barrow Deeps", "Duty Boss", "40", "800", "200", "holy-priest", "0.6", "0.3", "0", "1", "10" }, "\t"), "RAID", "Lightwell-Doomhowl")
  local e
  for _, x in ipairs(FT.db.perf["Lightwell"] or {}) do if x.boss == "Duty Boss" then e = x end end
  if not (e and e.act == 0.6 and e.deaths == 1) then mock.err("duty", "a heard kill lost the healer's duty numbers") end
  local d1 = M.Duty(FT.db.perf["Faithe"][#FT.db.perf["Faithe"]])
  local d2 = e and M.Duty(e)
  if not (d1 and d2 and d1 > d2) then mock.err("duty", "the healer who cast more and spent more isn't ahead") end
end)
step("v15: talents", function()
  role("raider")
  FT.Team.SetMySpec("combat-rogue")
  FT.Pages.talents.spec = nil
  FT.Show("talents")
  local T = FT.Pages.talents
  -- (Update 9) WoWSims' build comes first
  local want = FT.SimData.talents["combat-rogue"].split
  if (T.split:GetText() or "") ~= want then mock.err("talents", "the split isn't the sim's " .. tostring(want) .. ": " .. tostring(T.split:GetText())) end
  if not (T.wants:GetText() or ""):find("Expertise") then mock.err("talents", "it doesn't say what the spec wants") end
  local shown = 0
  for _, c in ipairs(T.trees[1].cells) do if c:IsShown() then shown = shown + 1 end end
  if shown ~= 17 then mock.err("talents", "the first tree shows " .. shown .. " talents, not 17") end
  -- "00530320250001": Malice (the third, row by row) has 5 of 5
  local malice
  for _, c in ipairs(T.trees[1].cells) do if c:IsShown() and c.tal and c.tal.name == "Malice" then malice = c end end
  if not (malice and malice.pts == 5 and (malice.rank:GetText() or ""):find("5/5")) then mock.err("talents", "Malice doesn't show the build's 5 of 5") end
  local cold
  for _, c in ipairs(T.trees[1].cells) do if c:IsShown() and c.tal and c.pts == 0 and not cold then cold = c end end
  if not (cold and (cold.icon.__alpha or 1) < 1) then mock.err("talents", "a talent with no points isn't dim") end
  if (T.note:GetText() or ""):find("doesn't fit") then mock.err("talents", "a fitting build says it doesn't fit") end
end)
check("talents", GHCLabsFrame)
-- v1.6: Forever's talent window is the modern talent system: nodes with places, read into three trees
step("v16: talents from the modern system", function()
  local TREES = {
    { "Improved Gouge", 3 }, { "Remorseless Attacks", 2 }, { "Malice", 5 }, { "Ruthlessness", 3 }, { "Improved Expose Armor", 2 },
    { "Improved Slice and Dice", 3 }, { "Vigor", 2 }, { "Blood Splatter", 1 }, { "Lethality", 2 }, { "Vile Poisons", 5 }, { "Cold Blood", 1 },
    { "Improved Poisons", 5 }, { "Relentless Strikes", 5 }, { "Venom", 1 }, { "Improved Kidney Shot", 2 }, { "Seal Fate", 3 }, { "Mutilate", 1 },
  }
  -- one tree in the game, three clusters across (x 0-180, 400-580, 800-980), nodes handed out shuffled
  local nodes, defs = {}, {}
  local SIZES = { 17, 19, 18 }
  for t = 1, 3 do
    for j = 1, SIZES[t] do
      local x = (t == 1) and TREES[j] or { "Talent " .. j, 5 }
      local id = t * 100 + j
      local k = j - 1
      nodes[#nodes + 1] = { ID = id, posX = (t - 1) * 400 + (k % 4) * 60, posY = 100 + math.floor(k / 4) * 60, maxRanks = x[2], currentRank = 0,
        entryIDs = { id }, isVisible = true }
      defs[id] = { name = (t == 1) and x[1] or ("T" .. t .. " " .. x[1]), spellID = 9000 + id }
    end
  end
  local order = {}
  for i = #nodes, 1, -1 do order[#order + 1] = nodes[i].ID end
  local byID = {}
  for _, n in ipairs(nodes) do byID[n.ID] = n end
  C_ClassTalents = { GetActiveConfigID = function() return 1 end }
  C_Traits = {
    GetConfigInfo = function() return { treeIDs = { 77 } } end,
    GetTreeNodes = function() return order end,
    GetNodeInfo = function(_, id) return byID[id] end,
    GetEntryInfo = function(_, id) return { definitionID = id } end,
    GetDefinitionInfo = function(id) return { spellID = defs[id].spellID, overrideName = defs[id].name } end,
  }
  local T = FT.Pages.talents
  local trees = T.Trees()
  if not (trees and trees.traits and #trees[1].talents == 17 and #trees[2].talents == 19 and #trees[3].talents == 18) then mock.err("talents", "the modern trees weren't read into three") return end
  if trees[1].name ~= "Assassination" then mock.err("talents", "the first tree isn't named Assassination: " .. tostring(trees[1].name)) end
  local pts, fits, how = T.Points("00530320250001-320013220201232115-", trees, { "Malice 5/5" })
  if not fits or how ~= "rows" then mock.err("talents", "the build didn't fit the modern trees row by row: " .. tostring(how)) end
  local malice
  for _, tal in ipairs(trees[1].talents) do if tal.name == "Malice" then malice = tal end end
  if not (malice and pts[1][malice] == 5 and malice.tier == 1 and malice.column == 3) then mock.err("talents", "Malice isn't at row 1, column 3 with 5 points") end
  FT.Pages.talents.spec = "combat-rogue"
  FT.Show("talents")
  local shown = 0
  for _, c in ipairs(T.trees[2].cells) do if c:IsShown() then shown = shown + 1 end end
  if shown ~= 19 then mock.err("talents", "the second modern tree shows " .. shown .. " talents") end
  if (T.note:GetText() or ""):find("doesn't fit") then mock.err("talents", "the modern trees say the build doesn't fit") end
  -- hover: the talent's own tooltip, then the build's points
  local c1
  for _, c in ipairs(T.trees[1].cells) do if c:IsShown() and c.tal.name == "Malice" then c1 = c end end
  if c1 then c1:GetScript("OnEnter")(c1) end
  -- the way Forever does it: each classic tree a sub-tree (at its own height), plus a few nodes of no tree
  for _, n in ipairs(nodes) do
    local t = math.floor(n.ID / 100)
    n.subTreeID = 500 + t
    n.posY = n.posY + t * 37
  end
  for k = 1, 3 do
    local id = 900 + k
    nodes[#nodes + 1] = { ID = id, posX = 1500 + k * 60, posY = 50, maxRanks = 1, currentRank = 0, entryIDs = { id }, isVisible = false }
    defs[id] = { name = "Class node " .. k, spellID = 9900 + k }
    byID[id] = nodes[#nodes]
    order[#order + 1] = id
  end
  C_Traits.GetSubTreeInfo = function(_, id) return { name = ({ [501] = "Assassination", [502] = "Combat", [503] = "Subtlety" })[id] } end
  local t2 = T.Trees()
  if not (t2 and #t2[1].talents == 17 and #t2[2].talents == 19 and #t2[3].talents == 18) then mock.err("talents", "sub-trees weren't read as the three trees") end
  if t2 and t2[2].name ~= "Combat" then mock.err("talents", "a sub-tree's name wasn't used") end
  local _, fits2 = T.Points("00530320250001-320013220201232115-", t2, { "Malice 5/5" })
  if not fits2 then mock.err("talents", "the build doesn't fit the sub-trees") end
  local malice2
  for _, tal in ipairs(t2[1].talents) do if tal.name == "Malice" then malice2 = tal end end
  if not (malice2 and malice2.tier == 1 and malice2.column == 3) then mock.err("talents", "a sub-tree's rows start from its own top") end
  local printed = #mock.prints
  SlashCmdList["GHCLABS"]("talents")
  if #mock.prints == printed then mock.err("talents", "/ghc talents said nothing") end
  C_ClassTalents, C_Traits = nil, nil
end)
check("talents modern", GHCLabsFrame)
step("v17: talents the way Forever hands them over (hunter)", function()
  -- one tree, no sub-trees, 50 named talents plus 2 extras; the three trees sit side by side at the same spacing as
  -- their columns (no gap to split on), each a little lower than the last, with a pixel or two of wobble
  local realClass = UnitClass
  UnitClass = function() return "Hunter", "HUNTER", 3 end
  local L = FT.SimData.layouts.HUNTER
  local nodes, defs, byID, order = {}, {}, {}, {}
  for t = 1, 3 do
    for i, e in ipairs(L[t]) do
      local id = t * 100 + i
      local k = i - 1
      local wob = ((i * 7) % 5) - 2
      local n = { ID = id, posX = (t - 1) * 240 + (k % 4) * 60 + wob, posY = 300 + t * 23 + math.floor(k / 4) * 60 - wob,
        maxRanks = e[2], currentRank = (t == 2 and i <= 3) and 1 or 0, entryIDs = { id }, isVisible = true }
      nodes[#nodes + 1], byID[id] = n, n
      defs[id] = { name = e[1], spellID = 8000 + id }
    end
  end
  for k = 1, 2 do
    local id = 990 + k
    local n = { ID = id, posX = 480 + k * 60, posY = 323 + 4 * 60, maxRanks = 1, currentRank = 0, entryIDs = { id }, isVisible = true }
    nodes[#nodes + 1], byID[id] = n, n
    defs[id] = { name = "Forever Extra " .. k, spellID = 8990 + k }
  end
  -- what Forever does too: a copy of a Marksmanship talent and a stray talent parked far off the trees
  local far = { { 981, "Trueshot Aura", 300, 4000 }, { 982, "Forever Stray", 9000, 330 } }
  for _, f in ipairs(far) do
    local n = { ID = f[1], posX = f[3], posY = f[4], maxRanks = 1, currentRank = 0, entryIDs = { f[1] }, isVisible = true }
    nodes[#nodes + 1], byID[f[1]] = n, n
    defs[f[1]] = { name = f[2], spellID = 8000 + f[1] }
  end
  for i = #nodes, 1, -1 do order[#order + 1] = nodes[i].ID end
  C_ClassTalents = { GetActiveConfigID = function() return 1 end }
  C_Traits = {
    GetConfigInfo = function() return { treeIDs = { 77 } } end,
    GetTreeNodes = function() return order end,
    GetNodeInfo = function(_, id) return byID[id] end,
    GetEntryInfo = function(_, id) return { definitionID = id } end,
    GetDefinitionInfo = function(id) return { spellID = defs[id].spellID, overrideName = defs[id].name } end,
  }
  local T = FT.Pages.talents
  local trees = T.Trees()
  if not (trees and trees.named == 51 and trees.dropped == 1 and #trees[1].talents == 16 and #trees[2].talents == 16 and #trees[3].talents == 21 and #trees[3].shown == 20) then
    mock.err("talents", "hunter trees not read by name: " .. (trees and (tostring(trees.named) .. " " .. #trees[1].talents .. "/" .. #trees[2].talents .. "/" .. #trees[3].talents) or "none"))
    UnitClass, C_ClassTalents, C_Traits = realClass, nil, nil
    return
  end
  if trees[1].name ~= "Beast Mastery" then mock.err("talents", "hunter tree 1 isn't Beast Mastery: " .. tostring(trees[1].name)) end
  local rows = 0
  for t = 1, 3 do for _, tal in ipairs(trees[t].talents) do
    rows = math.max(rows, tal.tier)
    if tal.column > 4 then mock.err("talents", tal.name .. " is in column " .. tal.column) end
  end end
  if rows ~= 5 then mock.err("talents", "hunter trees read as " .. rows .. " rows, not 5") end
  local sure
  for _, tal in ipairs(trees[3].talents) do if tal.name == "Surefooted" then sure = tal end end
  if not (sure and sure.tier == 2 and sure.column == 4) then mock.err("talents", "Surefooted isn't at row 2, column 4") end
  local pts, fits, how = T.Points("5-0053252011501051-50320023", trees, { "Surefooted 3/3" })
  if not (fits and how == "names" and sure and pts[3][sure] == 3) then mock.err("talents", "MM's build didn't land by name: " .. tostring(how)) end
  local split = T.MySplit()
  if split ~= "0/3/0" then mock.err("talents", "your split read as " .. tostring(split)) end
  FT.Pages.talents.spec = "marksmanship-hunter"
  FT.Show("talents")
  local shown, inside = 0, true
  for _, c in ipairs(T.trees[2].cells) do
    if c:IsShown() then
      shown = shown + 1
      local _, _, _, x, y = c:GetPoint(1)
      if -y + c:GetHeight() > T.trees[2]:GetHeight() + 1 then inside = false end
    end
  end
  if shown ~= 16 then mock.err("talents", "Marksmanship shows " .. shown .. " talents") end
  if not inside then mock.err("talents", "a talent is drawn below its tree") end
  if (T.note:GetText() or ""):find("doesn't fit") then mock.err("talents", "MM's build says it doesn't fit") end
  -- the slots look like the game's: a gold rim and a 5/5 badge on a maxed talent, no badge on an untaken one
  local maxedCell, emptyCell
  for _, c in ipairs(T.trees[2].cells) do
    if c:IsShown() and c.pts and c.pts > 0 and c.pts >= c.tal.max then maxedCell = c end
    if c:IsShown() and c.pts == 0 then emptyCell = c end
  end
  if not (maxedCell and maxedCell.badge:IsShown() and (maxedCell.rank:GetText() or ""):find("/")) then mock.err("talents", "a maxed talent has no rank badge") end
  if not (emptyCell and not emptyCell.badge:IsShown()) then mock.err("talents", "an untaken talent shows a badge") end
  -- (Update 14) Survival is weave only: three hunter tabs, and Survival opens WoWSims' weave build
  local tabs = 0
  for _, b in ipairs(T.seg.buttons or {}) do if b:IsShown() then tabs = tabs + 1 end end
  if T.seg.buttons and tabs ~= 3 then mock.err("talents", "hunters see " .. tabs .. " tabs, not 3") end
  FT.Pages.talents.spec = "survival-hunter"
  FT.Show("talents")
  if T.spec ~= "survival-hunter" or not (T.note:GetText() or ""):find("WoWSims") then mock.err("talents", "Survival doesn't open its WoWSims build") end
  if FT.WowSimsData.specs["survival-hunter"].preset ~= "sv_weave" then mock.err("talents", "Survival isn't WoWSims' weave preset") end
  for _, sp in ipairs(FT.BiSData.specs) do if sp[1] == "survival-melee-hunter" then mock.err("talents", "Survival Melee is still a spec") end end
  local printed = #mock.prints
  SlashCmdList["GHCLABS"]("talents")
  if not (mock.prints[#mock.prints] or ""):find("named 51") or not (mock.prints[#mock.prints - 1] or ""):find("Forever Stray") then mock.err("talents", "/ghc talents doesn't say how many it named") end
  UnitClass, C_ClassTalents, C_Traits = realClass, nil, nil
end)
check("talents hunter", GHCLabsFrame)
step("v15: talents, another spec", function()
  local T = FT.Pages.talents
  pick(T.segs.ROGUE, "assassination-rogue")
  if (T.split:GetText() or "") ~= FT.SimData.talents["assassination-rogue"].split then mock.err("talents", "Assassination's split is wrong: " .. tostring(T.split:GetText())) end
  if not (T.mine:GetText() or ""):find("Not your spec") then mock.err("talents", "another spec's build doesn't say it isn't yours") end
  -- (Update 4.1) any class's builds: the mage icon opens a mage build, and says it's another class's
  for _, b in ipairs(T.classBtns) do if b.class == "MAGE" then b:GetScript("OnClick")(b) end end
  if not (T.spec or ""):find("mage") then mock.err("talents", "the mage icon didn't open a mage build: " .. tostring(T.spec)) end
  if not T.segs.MAGE:IsShown() or T.segs.ROGUE:IsShown() then mock.err("talents", "the mage specs should show, not the rogue's") end
  if not (T.mine:GetText() or ""):find("Another class") then mock.err("talents", "a mage build doesn't say it's another class's") end
  local _, fits = T.Points("9-", T.Trees())
  if fits then mock.err("talents", "a build that can't fit the trees says it fits") end
  -- Me's talent card: no string, a button to the builds
  FT.Show("home")
  if not FT.Pages.home.talents.all:IsShown() then mock.err("talents", "Me's talent card has no way to the builds") end
end)
check("talents other spec", GHCLabsFrame)
step("v14: bis, sim pick", function()
  FT.Show("bis")
  local P = FT.Pages.bis
  pick(P.specSegs.HUNTER, "marksmanship-hunter")
  P.SelectSlot("neck")
  local items = P.list.items or {}
  local sim
  -- MythicSim's pick, whatever it is today (the robot refreshes it: a fixed item id broke when MythicSim changed it)
  -- (the page's rule: MythicSim's own list, else its old list only where WoWSims has no pick; hunters got WoWSims
  -- lists on Dec 14, so the old list no longer shows for them)
  local S, spec = FT.SimData, "marksmanship-hunter"
  local ws = FT.WowSims and FT.WowSims.Spec(spec)
  local wsId = ws and ws.gear and ws.gear.neck
  local list = (S.mythic and S.mythic.bis and S.mythic.bis[spec]) or (not wsId and S.bis and S.bis[spec])
  local want = list and list.neck
  for _, r in ipairs(items) do if r.id == want and r.sim then sim = r end end
  if want and not sim then mock.err("bis", "MythicSim's neck pick (" .. tostring(want) .. ") isn't on the list") end
  if not (P.lead:GetText() or ""):find("MythicSim") then mock.err("bis", "the page doesn't say where the lists come from") end
end)
check("bis sim pick", GHCLabsFrame)

-- clicks: the common things are 2 clicks or fewer from opening the window (the tab, then the button in it)
do
  local function Clicks(page)
    for ti, tab in ipairs(FT.LAYOUT.tabs) do
      if tab == page then return ti == 1 and 0 or 1 end
      for si, sub in ipairs(FT.LAYOUT.hosts[tab] or {}) do
        if sub[1] == page then return (ti == 1 and 0 or 1) + (si == 1 and 0 or 1) end
      end
    end
    if page == "roster" then return 2 end
    return 99
  end
  local TASKS = {
    { "where I stand", "home", 0 }, { "what to bring", "home", 0 }, { "my BiS", "bis", 1 },
    { "my loot calls", "mine", 1 }, { "who got what", "history", 2 }, { "the rules", "rules", 2 },
    { "the loot table", "table", 2 }, { "make an officer (officers)", "people", 2 },
  }
  for _, t in ipairs(TASKS) do
    local n = Clicks(t[2])
    print(string.format("CLICKS %-28s %d", t[1], n))
    if n > math.max(2, t[3]) then mock.err("clicks", t[1] .. " takes " .. n .. " clicks") end
  end
end
-- the switchboard: a switch off takes its page off its tab and stops its job
step("v12: switches", function()
  role("officer")
  FT.FEATURES.raidRoles = false
  if FT.RaidRoster.WhoIs("enchanter") then mock.err("switches", "raid roles off, but there's still an enchanter") end
  FT.FEATURES.raidRoles = true
end)
-- v1.3: test mode's full guild, and the loot window's Why
local drops0 = #FT.Loot.AllDrops()
step("v13: test mode, a full guild", function() role("officer"); FT.Test.Start() end)
do
  local n = 0
  for _ in pairs(D.players) do n = n + 1 end
  if n < 25 then mock.err("full", "the made-up guild has " .. n .. " raiders, not 25") end
  if #FT.Loot.Drops() < 10 then mock.err("full", "the last raid has only " .. #FT.Loot.Drops() .. " drops") end
  if not FT.Share.NextRaid() then mock.err("full", "no raid times in test mode") end
  local found
  for _, o in ipairs(FT.Officers.List()) do if o.name == "Hexxa" then found = true end end
  if not found then mock.err("full", "Hexxa isn't a made officer in test mode") end
end
step("v13: me, full", function() FT.Show("home") end)
check("v13 me full", GHCLabsFrame)
step("v13: raid tab, full", function() FT.Show("roster") end)
check("v13 raid full", GHCLabsFrame)
step("v13: back to me", function() FT.Show("home") end)
do
  local P = FT.Pages.home
  if not (P.place.why:GetText() or ""):find("bonus is up 10 since") then mock.err("full", "Me doesn't say your bonus is up: " .. tostring(P.place.why:GetText())) end
  local shown = 0
  for _, r in ipairs(P.last.rows) do if r:IsShown() then shown = shown + 1 end end
  if shown < 3 then mock.err("full", "the last raid card shows " .. shown .. " drops") end
  if not (P.bring.big:GetText() or ""):find("missing") then mock.err("full", "Bring doesn't say what's missing: " .. tostring(P.bring.big:GetText())) end
end
for _, key in ipairs({ "mine", "bis", "table", "history", "rules", "raiders", "people", "advisor" }) do
  step("v13: full " .. key, function() FT.Show(key) end)
  check("v13 full " .. key, GHCLabsFrame)
end
-- v1.5 My loot: your calls from the last raid, and the purples you'd want, with your score
do
  local M = FT.Pages.mine
  if #M.Calls() < 3 then mock.err("mine", "test mode has only " .. #M.Calls() .. " of your calls") end
  local shown = 0
  for _, r in ipairs(M.callRows) do if r:IsShown() then shown = shown + 1 end end
  if shown < 3 then mock.err("mine", "My loot shows " .. shown .. " calls") end
  local sub = M.callRows[1].sub:GetText() or ""
  if not (sub:find("got it") or sub:find("won") or sub:find("out") or sub:find("Officer")) then mock.err("mine", "a call doesn't say how it went: " .. sub) end
  local ch = M.Chances()
  if #ch == 0 then mock.err("mine", "no purples you could want") end
  local cs = M.chanceRows[1].sub:GetText() or ""
  if not (cs:find("You'd roll") or cs:find("Not on the roll") or cs:find("Out") or cs:find("sit out") or cs:find("Officer's call")) then mock.err("mine", "test mode doesn't say where you'd stand: " .. cs) end
  -- People: everyone's spec and whether it's locked; officers unlock
  FT.Show("people")
  local P = FT.Pages.people
  local any, lockedWho
  for _, row in ipairs(P.list.rows or {}) do
    if row:IsShown() and (row.word:GetText() or ""):find("locked") then any = true end
    if row:IsShown() and row.who and select(2, FT.Team.SpecOf(row.who)) == true then lockedWho = lockedWho or row.who end
  end
  if not any then mock.err("people", "People doesn't say whose spec is locked") end
  -- (Update 3) Unlock is in the side panel
  if not lockedWho then mock.err("people", "nobody with a locked spec to unlock")
  else
    P.Select(lockedWho)
    if not P.side.unlock:IsShown() then mock.err("people", "no Unlock spec button for an officer")
    else
      P.side.unlock.onClick(P.side.unlock)
      local _, locked = FT.Team.SpecOf(lockedWho)
      if locked then mock.err("people", "Unlock spec didn't unlock " .. tostring(lockedWho)) end
    end
  end
  -- filters and raid jobs: tag someone main tank, the Tanks filter finds them
  local someone = P.list.rows[1] and P.list.rows[1].who
  if someone then
    P.Select(someone)
    local function click(key) for _, c in ipairs(P.side.jobs) do if c.key == key then c:GetScript("OnClick")(c) end end end
    click("maintank")
    if not FT.RaidRoster.Roles(someone).maintank then mock.err("people", "the Main tank box didn't tag " .. someone) end
    for _, b in ipairs(P.filter.buttons) do if b.value == "tanks" then b.onClick(b) end end
    local found = false
    for _, row in ipairs(P.list.rows or {}) do if row:IsShown() and row.who == someone then found = true end end
    if not found then mock.err("people", "the Tanks filter doesn't show the main tank") end
    P.Select(someone)
    click("maintank")
    for _, b in ipairs(P.filter.buttons) do if b.value == "all" then b.onClick(b) end end
  end
end
step("v13: test off", function() FT.Test.Stop(); mock.run(1) end)
step("v12: officer again", function() role("officer") end)

-- v1.0: the loot window, Now, the roster, raid mats, the bank, classes, gold moves as single steps, the test mode
step("v1: officer", function() role("officer"); mock.run(2) end)
-- who's here: in a raid, only its raiders
step("v1: in the raid", function()
  mock.inRaid = true
  FT.Team.Dirty(); FT.Team.Sync(true)
  local id = 18832
  FT.Share.SetStar(id, "GOLD", "phys", "")
  for _, r in ipairs(FT.Advisor.Rank(id)) do
    local here = false
    for _, n in ipairs(mock.raid) do if n == r.who then here = true end end
    if not here and not r.excluded then mock.err("here", r.who .. " isn't in the raid but is a candidate") end
  end
  mock.inRaid = false
end)
-- (v1.9) the recorder: a red REC while it's on, loud lines, /ghc rec works too, saves with a reload
-- (Update 21) by hand only now: a recording stopped a week ago leaves the saved file; a full one trims its oldest 500
step("u21: recorder slim", function()
  local R = FT.Rec
  if R.On() then R.Stop(true) end
  FT.db.rec.list = { { e = "START", w = mock.now - 9 * 86400 }, { e = "X" } }
  FT.db.rec.on, FT.db.rec.stopped = false, mock.now - 8 * 86400
  R.ClearOld()
  if #FT.db.rec.list ~= 0 then mock.err("recorder", "a recording stopped 8 days ago wasn't cleared") end
  FT.db.rec.list, FT.db.rec.stopped = { { e = "START" }, { e = "X" } }, mock.now - 86400
  R.ClearOld()
  if #FT.db.rec.list ~= 2 then mock.err("recorder", "yesterday's recording was cleared") end
  FT.db.rec.on = true
  FT.db.rec.list = {}
  for i = 1, 3000 do FT.db.rec.list[i] = { e = "X", i = i } end
  R.Note("TEST")
  if #FT.db.rec.list ~= 2501 or FT.db.rec.list[1].i ~= 501 then mock.err("recorder", "a full recording didn't trim its oldest 500: " .. #FT.db.rec.list) end
  FT.db.rec.on, FT.db.rec.list, FT.db.rec.stopped = false, {}, nil
end)
step("v19: record", function()
  local before = #mock.prints
  SlashCmdList["GHCLABS"]("rec")
  if not FT.Rec.On() then mock.err("recorder", "/ghc rec didn't start it") end
  local said
  for i = before + 1, #mock.prints do if mock.prints[i]:find("RECORDING") then said = true end end
  if not said then mock.err("recorder", "no loud line when it starts") end
  if not (GHCLabsMinimapButton and GHCLabsMinimapButton.rec and GHCLabsMinimapButton.rec:IsShown()) then mock.err("recorder", "no REC on the minimap button") end
end)
step("v19: record stop", function()
  -- right-click on the minimap button stops it, and says to /reload
  local before0 = #mock.prints
  local mb = GHCLabsMinimapButton
  mb:GetScript("OnClick")(mb, "RightButton")
  if FT.Rec.On() then mock.err("recorder", "right-clicking the minimap button didn't stop it") end
  local told
  for i = before0 + 1, #mock.prints do if mock.prints[i]:find("/reload") then told = true end end
  if not told then mock.err("recorder", "stopping doesn't say to /reload") end
  if GHCLabsMinimapButton.rec:IsShown() then mock.err("recorder", "REC still on the minimap button") end
  mb:GetScript("OnClick")(mb, "RightButton")
  if not FT.Rec.On() then mock.err("recorder", "right-clicking the minimap button didn't start it") end
  SlashCmdList["GHCLABS"]("record")
  if FT.Rec.On() then mock.err("recorder", "/ghc record didn't stop it") end
  local before = #mock.prints
  SlashCmdList["GHCLABS"]("recordd x")
  local help
  for i = before + 1, #mock.prints do if mock.prints[i]:find("commands:") then help = true end end
  if FT.Rec.On() then mock.err("recorder", "a typo started recording") end
  FT.LootWin.Clear()
end)
step("v1: officer again", function() role("officer") end)
-- the fix line on the Officer tab: only when something went wrong
step("v1: fix line", function() FT.Show("officer") end)
check("officer fix line", GHCLabsFrame)
step("v1: officer 3", function() role("officer") end)
-- the test mode: sealed, every scene, a whole night, everything back
local fakeItem = FT.Item
FT.Item = function(id) local n, q = fakeItem(id); return n, q end
local listsBefore = table.concat(FT.Team.LiveList("phys"), ",")
local logBefore = #FT.LootLog.List()
step("v1: test panel", function() FT.TestPanel.Show() end)
check("test panel", GHCLabsTest)
if not FT.Test.on then mock.err("test", "the test panel didn't start test mode") end
if D.live then mock.err("test", "test mode isn't on the made-up raid") end
local sentTest = #mock.sent
for _, sc in ipairs({ "gold", "three", "group", "pass", "ready", "split", "fix" }) do
  step("v1: test " .. sc, function() FT.Test.Play(sc); mock.run(1) end)
end
-- (Update 20) the officer plays a master-loot drop through the mug: the card, Start roll, made-up /rolls, Give
step("v1: test mug roll", function()
  local ML = FT.ML
  ML.queue = {}
  FT.Test.Play("gold")
  if #ML.Pending() ~= 1 then mock.err("test", "the test drop isn't on the mug: " .. #ML.Pending()) return end
  ML.cardOpen = false
  ML.Toggle()
  local w = ML.Frame()
  if not (w and w:IsShown()) then mock.err("test", "the mug didn't open the card in test mode") return end
  w.btn1.onClick()
  if not ML.session then mock.err("test", "Start roll didn't start in test mode") return end
  mock.run(12)
  local n = 0
  for _ in pairs(ML.session and ML.session.rolls or {}) do n = n + 1 end
  if n == 0 then mock.err("test", "no made-up /rolls came in") end
  if ML.session then ML.Close() end
end)
check("test mug roll", FT.ML.Frame())
step("v1: test mug done", function() FT.ML.Cancel(); for _, e in ipairs(FT.ML.queue) do e.done = true end; FT.ML.Draw() end)
step("v1: test tour", function() FT.Test.Tour(); mock.run(80) end)
check("test tour end", GHCLabsFrame)
for _, key in ipairs({ "home", "people", "oraiders", "table", "mine", "prep", "raiders", "history" }) do
  step("v1: test page " .. key, function() FT.Show(key) end)
  check("test " .. key, GHCLabsFrame)
end
step("v1: test as raider", function() FT.Test.SetView("raider") end)
check("test panel raider", GHCLabsTest)
step("v1: test as officer", function() FT.Test.SetView("officer") end)
step("v1: test night", function() FT.Test.Night(); mock.run(140) end)
check("test night", GHCLabsFrame)
if #mock.sent ~= sentTest then mock.err("test", (#mock.sent - sentTest) .. " messages went out during the test") end
step("v1: test end", function() FT.TestPanel.Frame().stop.onClick(FT.TestPanel.Frame().stop) end)
FT.Item = fakeItem
do
  if FT.Test.on then mock.err("test", "End test didn't end it") end
  if table.concat(FT.Team.LiveList("phys"), ",") ~= listsBefore then mock.err("test", "the lists changed") end
  if FT.db.testSnap then mock.err("test", "the saved copy wasn't cleared") end
  if #FT.LootLog.List() ~= logBefore then mock.err("test", "the test's loot log stayed: " .. logBefore .. " before, " .. #FT.LootLog.List() .. " after") end
  if #FT.ML.Pending() > 0 then mock.err("test", "the test's drops stayed on the mug") end
end
step("v1: /ghc test", function() SlashCmdList["GHCLABS"]("test"); SlashCmdList["GHCLABS"]("test off") end)
if FT.Test.on then mock.err("test", "/ghc test off didn't end it") end
step("v1: settings", function() FT.Show("settings") end)
check("v1 settings", GHCLabsFrame)
step("v1: advisor page", function() FT.Show("advisor") end)
check("v1 advisor", GHCLabsFrame)

-- (v1.11 fix) Forever hides some numbers in combat ("secret values"): a gear change in combat must not touch them,
-- and your record follows once combat ends
step("v111: gear change in combat", function()
  local SECRET = 7.25
  local isv, ghm, gshm, icl = rawget(_G, "issecretvalue"), rawget(_G, "GetHitModifier"), rawget(_G, "GetSpellHitModifier"), rawget(_G, "InCombatLockdown")
  _G.issecretvalue = function(v) return v == SECRET end
  _G.GetHitModifier = function() return SECRET end
  _G.GetSpellHitModifier = function() return SECRET end
  if FT.Advisor.MyHit() ~= nil then mock.err("secret", "a hidden hit value was used") end
  local me = FT.Me()
  local before = FT.db.gear[me] and FT.db.gear[me].ts
  _G.InCombatLockdown = function() return true end
  mock.fire("PLAYER_EQUIPMENT_CHANGED", 1)
  mock.run(8)
  if FT.db.gear[me] and FT.db.gear[me].ts ~= before then mock.err("secret", "gear was re-read in combat") end
  _G.InCombatLockdown = function() return false end
  mock.run(8)
  if not (FT.db.gear[me] and FT.db.gear[me].ts ~= before) then mock.err("secret", "gear wasn't re-read after combat") end
  rawset(_G, "issecretvalue", isv); rawset(_G, "GetHitModifier", ghm); rawset(_G, "GetSpellHitModifier", gshm); rawset(_G, "InCombatLockdown", icl)
end)
-- The millisecond test (as Wolf's): what each click costs once its page is built, the middle of five runs.
-- A click answers within 50 ms (it feels instant); picking an item or switching a list within 25.

step("ms test", function()
  local function T(f) local t0 = os.clock(); f(); return (os.clock() - t0) * 1000 end
  local function Mid(f)
    local t = {}
    for i = 1, 5 do collectgarbage("collect"); t[i] = T(f) end
    table.sort(t)
    return t[3]
  end
  if mock.layout and mock.layout.Live then mock.layout.Live(true) end
  local function Check(name, budget, f)
    local ok, ms = pcall(Mid, f)
    if not ok then slow = slow + 1; print("MS OVER " .. name .. " failed: " .. tostring(ms)); return end
    if ms > budget then slow = slow + 1; print(string.format("MS OVER %s %.1f ms > %d", name, ms, budget)) end
  end
  for _, key in ipairs({ "home", "loot", "raiders", "gear", "officer", "now", "advisor", "oraiders", "bank", "settings" }) do
    Check("open page: " .. key, 50, function() FT.Show(key) end)
  end
  Check("open the loot table", 50, function() FT.Show("table") end)
  Check("open My loot", 50, function() FT.Show("mine") end)
  Check("open page: rules", 50, function() FT.Show("rules") end)
  Check("open prep", 50, function() FT.Show("prep") end)
  Check("open Me", 50, function() FT.Show("home") end)
  Check("open People", 50, function() FT.Show("people") end)
  Check("open your raider card", 50, function() FT.OpenRaider(D.me) end)
  do
    local t = FT.Pages.oraiders.card.prepNote:GetText() or ""
    if not t:find("Hit %d+%% of %d+%%") then mock.err("prep", "no hit line on your prep list: " .. t) end
  end
  Check("switch a raid", 25, function() FT.Show("table"); pick(FT.Pages.table.seg, "hyjal") end)
  Check("officer tools off and on", 50, function() FT.SetView("raider"); FT.SetView("officer") end)
  Check("pick a BiS slot", 25, function() FT.Show("bis"); FT.Pages.bis.SelectSlot("chest") end)
  Check("a new drop while History is open", 25, function()
    FT.Show("history"); pick(FT.Pages.history.seg, "loot"); FT.Fire("FT_LOOT_CHANGED")
  end)
  Check("everyone list", 25, function() FT.Show("raiders"); FT.Pages.raiders.Pick("everyone") end)
  Check("pick a BiS spec", 25, function() FT.Show("bis"); local cb = FT.Pages.bis.classBtns[1]; cb:GetScript("OnClick")(cb) end)
  if mock.layout and mock.layout.Live then mock.layout.Live(mock.layout.LIVE_DEFAULT) end
end)
-- v1.7: epics score the locked spec
step("pipeline: epics score the locked spec", function()
  local unlocked, locked
  for name, p in pairs(D.players) do
    local slug, isLocked = FT.Team.SpecOf(name)
    if slug and p.class then if isLocked then locked = locked or name else unlocked = unlocked or name end end
  end
  if locked and FT.Team.EpicSpec(locked) ~= (FT.Team.SpecOf(locked)) then mock.err("pipeline", "a locked spec wasn't used") end
  if unlocked and FT.Team.EpicSpec(unlocked) ~= FT.PREP.classSpec[D.players[unlocked].class] then mock.err("pipeline", "an unlocked raider wasn't scored on their class's main spec") end
end)
step("pipeline: dry spells on People", function() role("officer"); FT.Show("people") end)
check("people dry spells", GHCLabsFrame)
if not (FT.Pages.people.dry:GetText() or ""):find("Smallest gear bonus") then mock.err("pipeline", "People has no smallest-gear-bonus line") end
step("message check", function()
  local MC = FT.MessageCheck
  local before = #mock.sent
  MC.Show()
  MC.Send("can you see this?")
  mock.run(1)
  local ct
  for i = before + 1, #mock.sent do if mock.sent[i].text:find("^CT\t") and mock.sent[i].channel == "GUILD" then ct = mock.sent[i] end end
  if not (ct and ct.text:find("can you see this%?")) then mock.err("msgcheck", "the line didn't go to the guild (test mode on: " .. tostring(FT.Test and FT.Test.on) .. ")") return end
  local id = ct.text:match("^CT\t([^\t]+)")
  -- someone's copy gets a line: it shows in chat and answers by whisper
  before = #mock.sent
  local printed = #mock.prints
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "CT\tSarge123\thello from Sarge", "GUILD", "Sarge-Doomhowl")
  mock.run(1)
  if not (mock.prints[#mock.prints] or ""):find("hello from Sarge") then mock.err("msgcheck", "a line from Sarge didn't show in chat") end
  local ack
  for i = before + 1, #mock.sent do if mock.sent[i].text == "CA\tSarge123" and mock.sent[i].channel == "WHISPER" and mock.sent[i].target == "Sarge-Doomhowl" then ack = true end end
  if not ack then mock.err("msgcheck", "no 'got it' back to Sarge") end
  -- answers to my line and to "who has it?"
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "CA\t" .. id, "WHISPER", "Jelly-Doomhowl")
  MC.Ping()
  mock.run(1)
  local cp
  for i = before + 1, #mock.sent do if mock.sent[i].text:find("^CP\t") then cp = mock.sent[i].text:match("^CP\t(.+)$") end end
  if not cp then mock.err("msgcheck", "who-has-it didn't go out") return end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "CQ\t" .. cp .. "\t1.4.1", "WHISPER", "Vexx-Doomhowl")
  before = #mock.sent
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "CP\tVexx1", "GUILD", "Vexx-Doomhowl")
  mock.run(1)
  local pong
  for i = before + 1, #mock.sent do if mock.sent[i].text:find("^CQ\tVexx1\t") and mock.sent[i].target == "Vexx-Doomhowl" then pong = true end end
  if not pong then mock.err("msgcheck", "didn't answer Vexx's who-has-it") end
  local all = ""
  for _, fs in ipairs(MC.Frame().lines) do all = all .. (fs:GetText() or "") .. "\n" end
  if not (all:find("Got it") and all:find("Jelly") and all:find("Has it") and all:find("Vexx") and all:find("not your version")) then mock.err("msgcheck", "the window doesn't list the answers:\n" .. all) end
end)
check("message check", GHCLabsFrame)
step("message check closes", function() FT.MessageCheck.Frame():Hide() end)
-- v1.10: a message longer than the game takes goes in parts and comes back whole; nothing over 255 goes out
step("long message in parts", function()
  local sealed = FT.Comm.Send
  FT.Comm.Send = FT.Comm.Raw
  local got
  FT.Comm.On("ZZ", function(f) got = f end)
  local long = "ZZ\t" .. string.rep("abcdefghij", 60) .. "\tend"
  local before = #mock.sent
  FT.Comm.Send(long, "GUILD")
  for _ = 1, 30 do if FT.Comm.Queued() == 0 then break end mock.run(1) end
  local n = 0
  for i = before + 1, #mock.sent do
    local m = mock.sent[i]
    if #m.text > 255 then mock.err("comm", "a message over 255 characters went out: " .. #m.text) end
    if m.text:find("^~\t") then n = n + 1; mock.fire("CHAT_MSG_ADDON", m.prefix, m.text, "GUILD", "Kragg-Doomhowl") end
  end
  if n < 3 then mock.err("comm", "a 600-character message didn't go in parts (" .. n .. ")") end
  if not (got and got[3] == "end" and #got[2] == 600) then mock.err("comm", "the parts didn't come back as one message") end
  FT.Comm.Send = sealed
end)
-- v1.10: gear updates wait until gear settles; known swaps go at most once every 10 minutes; new loot goes soon
step("gear debounce", function()
  local base = GetInventoryItemID
  -- test mode seals what the addon sends: this one needs the real send
  local sealed = FT.Comm.Send
  FT.Comm.Send = FT.Comm.Raw
  local set = 1
  local SETS = { { 20000, 20001 }, { 20002, 20003 } }
  GetInventoryItemID = function(_, slot) if slot == 1 then return SETS[set][1] elseif slot == 16 then return SETS[set][2] end end
  local function Qs(from) local n = 0 for i = from + 1, #mock.sent do if mock.sent[i].text:find("^Q\t[%d%.]+\t1\t") then n = n + 1 end end return n end
  -- learn both sets first (each new once), then swap back and forth every 30 s for 30 minutes
  local before = #mock.sent
  for _ = 1, 2 do set = 3 - set; mock.fire("PLAYER_EQUIPMENT_CHANGED", 1); mock.run(FT.Advisor.GEAR_SETTLE + 2, 1) end
  local learned = Qs(before)
  before = #mock.sent
  for _ = 1, 60 do set = 3 - set; mock.fire("PLAYER_EQUIPMENT_CHANGED", 1); mock.run(30, 1) end
  mock.run(FT.Advisor.GEAR_GAP + 5, 1)
  local swaps = Qs(before)
  if swaps > 4 then mock.err("gear", string.format("swapping known sets for 30 min sent %d gear updates (want 4 or fewer)", swaps)) end
  -- a brand-new item goes out within about a minute, even right after a send
  before = #mock.sent
  SETS[set][1] = 29999
  mock.fire("PLAYER_EQUIPMENT_CHANGED", 1)
  mock.run(FT.Advisor.GEAR_SETTLE + 2, 1)
  if Qs(before) ~= 1 then mock.err("gear", "new loot didn't go out a minute after it was put on (" .. Qs(before) .. " sends, learned " .. learned .. ")") end
  if learned ~= 2 then mock.err("gear", "two new sets should each go out once: " .. learned .. " (held " .. tostring(FT.Comm.Held()) .. ", queued " .. FT.Comm.Queued() .. ", encounter " .. tostring(mock.encounter) .. ")") end
  GetInventoryItemID = base
  FT.Comm.Send = sealed
end)
-- (Update 19, Jay Dec 15) the mug: the game's loot frames stay vanilla; a mug in the corner opens the card
local MUG = FT.Mug
step("u19: the mug, officer", function()
  role("officer")
  InRaid(true)
  Recipe({ 30, 20, 5, -5 }, function()
    ML.queue, ML.pick, ML.cardOpen = {}, nil, false
    if ML.Frame() then ML.Frame():Hide() end
    ML.Queue(55501)
    ML.Queue(55502)
    MUG.Draw()
    local m = MUG.Frame()
    if not (m and m:IsShown()) then mock.err("u19", "two drops in master loot: no mug") return end
    if m.badge.n:GetText() ~= "2" then mock.err("u19", "the mug's badge should say 2, says " .. tostring(m.badge.n:GetText())) end
    if ML.Frame() and ML.Frame():IsShown() then mock.err("u19", "the card opened by itself") end
    m:GetScript("OnClick")(m)
    local w = ML.Frame()
    if not (w and w:IsShown()) then mock.err("u19", "clicking the mug didn't open the card") return end
    if not (w.tabs and w.tabs[2] and w.tabs[2]:IsShown()) then mock.err("u19", "two drops: no tab for each") return end
    w.tabs[2].onClick(w.tabs[2])
    if ML.Current().id ~= 55502 then mock.err("u19", "the second tab didn't pick the second drop") end
    w.tabs[1].onClick(w.tabs[1])
  end, { gear = { Bb = 0.75 }, prep = { Aa = false, Bb = false, Cc = false, Dd = false } })
end)
check("u19 officer card tabs", ML.Frame())
step("u19: the mug, start roll and skip", function()
  local w = ML.Frame()
  local lead0 = UnitIsGroupLeader
  UnitIsGroupLeader = function() return true end
  mock.chat = {}
  w.btn1.onClick()
  mock.run(1.5)
  local rw
  for _, c in ipairs(mock.chat) do if c.msg:find("^ROLL ") then rw = c end end
  if not rw then mock.err("u19", "Start roll sent no roll call") elseif rw.channel ~= "RAID_WARNING" then mock.err("u19", "the roll call should be a raid warning, went to " .. tostring(rw.channel)) end
  if #mock.chat ~= 1 then mock.err("u19", "one roll, one line: " .. #mock.chat .. " went out") end
  UnitIsGroupLeader = lead0
  -- X closes the card; the drops wait on the mug
  w.x:GetScript("OnClick")(w.x)
  if w:IsShown() then mock.err("u19", "X didn't close the card") end
  if #ML.Pending() ~= 2 then mock.err("u19", "closing the card dropped a drop") end
  -- Give to… Skip it: that one's gone
  ML.Cancel()
  ML.cardOpen = true
  ML.Draw()
  ML.GiveMenu()
  local skip
  for _, b in ipairs(w.side.btns) do if b:IsShown() and b.label:GetText() == "Skip it" then skip = b end end
  if not skip then mock.err("u19", "Give to… has no Skip it") else skip.onClick(skip) end
  if #ML.Pending() ~= 1 then mock.err("u19", "Skip it didn't let the drop go") end
  -- handed out some other way: the mug lets it go once the game says who got it
  local e = ML.Pending()[1]
  if e then
    FT.db.drops = FT.db.drops or {}
    table.insert(FT.db.drops, { itemID = e.id, winner = "Aa", time = FT.Time(), kind = "raid" })
    FT.Fire("FT_LOOT_CHANGED")
    if #ML.Pending() ~= 0 then mock.err("u19", "a drop handed out by the game's menu stayed on the mug") end
    table.remove(FT.db.drops)
  end
  MUG.Draw()
  if MUG.Frame():IsShown() then mock.err("u19", "nothing left: the mug should go away") end
  InRaid(false)
end)
step("u19: the mug, raider on the roll", function()
  role("raider")
  mock.inRaid = true
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "MR\t995\t55501\t0\t20\tJay:10,Kragg:5,Shivv:0", "RAID", "Kragg-Doomhowl")
  local m = MUG.Frame()
  if not (m and m:IsShown()) then mock.err("u19", "a roll started: no mug for the raider") return end
  if not m.glow:IsShown() then mock.err("u19", "on the roll: the mug should glow") end
  mock.fire("CHAT_MSG_SYSTEM", "Kragg rolls 73 (1-100)")
  m:GetScript("OnClick")(m)
  if not (MUG.Card() and MUG.Card():IsShown()) then mock.err("u19", "the raider's card didn't open") end
end)
check("u19 raider card", MUG.Card())
step("u19: the mug, raider watching", function()
  MUG.Card():Hide()
  ML.watch = nil
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "MR\t996\t55501\t0\t20\tKragg:5,Shivv:0", "RAID", "Kragg-Doomhowl")
  local m = MUG.Frame()
  if m.glow:IsShown() then mock.err("u19", "not on the roll: no glow") end
  m:GetScript("OnClick")(m)
end)
check("u19 raider watching", MUG.Card())
step("u19: the mug, group loot advice", function()
  MUG.Card():Hide()
  ML.watch = nil
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "MD\t996\t", "RAID", "Kragg-Doomhowl")
  FT.LootWin.Clear()
  local e = FT.LootWin.Add(55501, nil, { rollID = 4242, ends = FT.Time() + 60 })
  if not e then mock.err("u19", "a group-loot epic didn't reach the mug") return end
  local m = MUG.Frame()
  if not (m and m:IsShown()) then mock.err("u19", "group loot: no mug") return end
  m:GetScript("OnClick")(m)
end)
check("u19 group loot advice", MUG.Card())
step("u19: the mug, done", function()
  FT.LootWin.Clear()
  if MUG.Card() then MUG.Card():Hide() end
  MUG.Draw()
  if MUG.Frame():IsShown() then mock.err("u19", "the mug stayed with nothing on it") end
  mock.inRaid = false
end)
step("reset", function() SlashCmdList["GHCLABS"]("reset") end)
step("toggle", function() SlashCmdList["GHCLABS"]("") end)
step("logout", function() mock.fire("PLAYER_LOGOUT") end)
print(string.format("layout: %d overlapping text pairs, %d texts cut short or out of their frame", overlaps, cuts))
print(string.format("time: %d steps over budget", slow))
'''
if os.environ.get('GHC_SHOTS'):
    lua.execute('mock.shotsOn = true; mock.shots = {}')
try:
    lua.execute('return function(...) ' + script + ' end')(ns)
except Exception as ex:
    for e in list(lua.eval('mock.errors').values())[:40]: print('ERR-BEFORE-CRASH', e)
    raise
if os.environ.get('GHC_SHOTS'):
    import json
    def py(v):
        if L51.lua_type(v) == "table":
            keys = list(v.keys())
            if keys and all(isinstance(k, int) for k in keys):
                return [py(v[k]) for k in sorted(keys)]
            return {str(k): py(v[k]) for k in keys}
        return v
    json.dump(py(lua.eval('mock.shots')), open(os.environ['GHC_SHOTS'], 'w'))
errs = list(lua.eval('mock.errors').values())
seen = set()
for e in errs:
    key = e.split('\n')[0]
    if key in seen: continue
    seen.add(key)
    print('ERROR', e[:1500]); print('---')
print(len(errs), 'errors,', len(seen), 'distinct')
for p in list(lua.eval('mock.prints').values())[:10]:
    print('  chat:', re.sub(r'\|c\w{8}|\|r', '', p)[:200])
