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
local setStar = FT.Share.SetStar
FT.Share.SetStar = function(id, star, ...) Purple(id, star == "GOLD"); return setStar(id, star, ...) end
-- (Update 19) the mug replaces the loot window on its own, the roll-frame wing and the Roll / Pass bar. Their code
-- stays (FT.FEATURES.mug = false brings them back), so the tests below keep testing them with the mug off; the mug
-- has its own steps ("u19: the mug").
FT.FEATURES.mug = false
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
FT.Factors.weekOverride = 99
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
  local want = { ["enhancement-shaman"] = "PC", ["retribution-paladin"] = "PC", ["shockadin-paladin"] = "PC", ["protection-paladin"] = "PCT", ["holy-protection-paladin"] = "CT" }
  for slug, w in pairs(want) do
    if FT.SimData.weights[slug] and P(slug) ~= w then mock.err("hybrid", slug .. " enters " .. P(slug) .. ", want " .. w) end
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
  -- parses are out of the score: no weight, and not one of the parts about you
  if (FT.Score.WEIGHTS.parse or 0) ~= 0 or FT.Score.WEIGHTS.wait ~= 30 then mock.err("u16", "parses still weigh in, or Waiting isn't 30") end
  for _, k in ipairs(F.MINE) do if k == "parse" then mock.err("u16", "Parses is still one of your parts") end end
  if (FT.Advisor.ScoreWeights().parse or 0) ~= 0 then mock.err("u16", "the advisor still weighs parses") end
  local sw0 = FT.db.shared.scoreWeights
  FT.db.shared.scoreWeights = { upgrade = 30, bis = 15, wait = 20, parse = 10, att = 10, prep = 10, geared = 5 }
  local w = FT.Advisor.ScoreWeights()
  if (w.parse or 0) ~= 0 then mock.err("u16", "officers' saved weights brought parses back") end
  FT.db.shared.scoreWeights = sw0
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
  local db = { explain = { a = { t = 1 }, b = { t = 2 } }, drops = { { kind = "raid", itemID = 1 }, { kind = "world", practice = true, itemID = 2 } } }
  FT.CleanTestData(db)
  if next(db.explain) or #db.drops ~= 1 or db.drops[1].itemID ~= 1 then mock.err("u12", "testing's calls and practice drops weren't cleared") end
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
    if gl and gl[x] and gl[x].pre then sl, o = x, gl[x]; break end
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
  -- the grade: a trash wearer's big upgrade counts like the one over pre-raid BiS
  local S = FT.Score
  local gTrash = S.Grades({ up = 80, upScore = 2 })
  local gGood = S.Grades({ up = 2 })
  if gTrash.upgrade ~= gGood.upgrade then mock.err("u19floor", "the floored upgrade isn't what's graded") end
  -- the shortlist: someone in trash doesn't push the others off it
  local Rank0 = A.Rank
  A.Rank = function() return { { who = "Tr", up = 90, upScore = 8 }, { who = "Ok", up = 7 }, { who = "Ok2", up = 6 } } end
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
  for _, key in ipairs({ "home", "loot", "next", "tonight", "history", "rules", "raiders", "everyone", "board", "gear", "profile", "bis", "prep",
      "officer", "now", "calls", "olists", "table", "bank", "advisor", "oraiders", "week", "settings", "roster" }) do
    step(view .. " page " .. key, function() FT.Show(key) end)
    check(view .. " " .. key, GHCLabsFrame)
  end
  -- Tonight: every item, every answer
  local T = FT.Pages.tonight
  do
    local mode = "stars"
    step(view .. " tonight", function() FT.Show("tonight") end)
    for _, b in ipairs(D.tonight.bosses) do
      for _, id in ipairs(b[2]) do
        step(view .. " item " .. id, function() T.Select(id) end)
        check(view .. " " .. mode .. " item " .. id, GHCLabsFrame)
        local gold = D.items[id].star == "GOLD"
        local shown = {}
        for k, btn in pairs(T.R.btns) do if btn:IsShown() then shown[#shown + 1] = k end end
        if gold and #shown ~= (FT.Feature("wishlist") and 2 or 0) then mock.err("answers " .. id, "a purple shows " .. #shown .. " buttons") end
        if not gold and #shown ~= 3 then mock.err("answers " .. id, "a roll shows " .. #shown .. " buttons") end
        if T.R.give:IsShown() ~= (view == "officer") then mock.err("give " .. id, "Give button shown to the wrong view") end
        for _, k in ipairs(shown) do step("answer " .. k, function() T.Answer(k) end) end
      end
    end
  end
  -- main spec beats off spec, whatever the number
  local sorted = FT.Lab.SortRolls({ { "a", "OS", 99 }, { "b", "MS", 2 }, { "c", "PASS", 100 } })
  if sorted[1][1] ~= "b" or #sorted ~= 2 then mock.err("rolls", "off spec or a pass beat main spec") end
  -- a gold item goes to the highest marked raider on its list
  local order = FT.Lab.GoldOrder(12590)
  if order[1].who ~= "Shivv" then mock.err("gold order", "Matriarch's Venom Fang should go to Shivv, got " .. tostring(order[1].who)) end
  -- Who's next: every raid and filter; Raiders: both views
  for _, k in ipairs(D.raidOrder) do
    for _, f in ipairs({ "all", "gold", "silver", "mine" }) do
      step(view .. " next " .. k .. " " .. f, function() FT.Show("next"); pick(FT.Pages.next.raid, k); pick(FT.Pages.next.filter, f) end)
      check(view .. " next " .. k .. " " .. f, GHCLabsFrame)
    end
  end
  -- the Officer tab: only officers
  local otab
  for _, b in ipairs(GHCLabsFrame and FT.Pages and {} or {}) do end
  for _, v in ipairs({ "lists", "roster", "board" }) do
    step(view .. " raiders " .. v, function() FT.Show("raiders"); pick(FT.Pages.raiders.seg, v) end)
    check(view .. " raiders " .. v, GHCLabsFrame)
  end
  -- the gold advisor on the sample raid: made-up gear, a ranking with reasons
  local adv = FT.Advisor.Rank(12590)
  if #adv < 1 or adv[1].excluded or #adv[1].reasons < 1 then mock.err("advisor", "the sample ranking for Felstriker is thin: " .. #adv) end
  step(view .. " advisor tonight", function() FT.Show("tonight"); FT.Pages.tonight.Select(12590) end)
  check(view .. " advisor tonight", GHCLabsFrame)
  if (view == "officer") ~= FT.Pages.tonight.R.adviseList:IsShown() then mock.err("advisor", view .. ": the advisor's ranking shows to the wrong view") end
  -- the star tooltip, the rules
  step(view .. " star tip", function() FT.Lab.StarTip(GHCLabsFrame, "GOLD"); FT.Lab.StarTip(GHCLabsFrame, "SILVER") end)
  step(view .. " rules", function() FT.Show("rules") end)
  check(view .. " rules", GHCLabsFrame)
  -- Loot: its three parts
  for _, v in ipairs({ "tonight", "table", "history" }) do
    step(view .. " loot " .. v, function() FT.Show("loot"); pick(FT.Pages.loot.seg, v) end)
    check(view .. " loot " .. v, GHCLabsFrame)
  end
  -- Loot table: every raid
  for _, k in ipairs(D.raidOrder) do
    step(view .. " raid " .. k, function() if view == "officer" then FT.Show("table"); pick(FT.Pages.table.seg, k) end end)
    check(view .. " raid " .. k, GHCLabsFrame)
  end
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
-- officer actions: give, give to someone else, a star change, a BiS change, a history fix
step("officer", function() role("officer") end)
step("give", function() FT.Show("tonight"); FT.Pages.tonight.Select(19325); FT.Pages.tonight.Give() end)
check("given", GHCLabsFrame)
step("give other", function() FT.Pages.tonight.Select(13142); FT.Pages.tonight.GiveOther() end)
check("give other popup", GHCLabsConfirm)
step("give other ok", function() GHCLabsConfirm.ok.onClick(GHCLabsConfirm.ok) end)
check("given other", GHCLabsFrame)
step("raiders move", function()
  FT.Show("oraiders")
  local role = D.roles[2].key
  local who = D.lists[role][2]
  FT.Pages.oraiders.selected = who
  FT.Pages.oraiders.Show()
  FT.Pages.oraiders.moves[1].onClick(FT.Pages.oraiders.moves[1])
  if D.lists[role][1] ~= who then mock.err("move", who .. " didn't move up") end
end)
check("officer raiders", GHCLabsFrame)
step("whos next order", function()
  FT.Show("next"); pick(FT.Pages.next.raid, "bd"); pick(FT.Pages.next.filter, "gold")
  local items = FT.Pages.next.items
  if #items == 0 or D.items[items[1].id].star ~= "GOLD" then mock.err("next", "the gold filter shows " .. #items .. " items") end
end)
step("star editor", function()
  FT.Show("table"); pick(FT.Pages.table.seg, "bd")
  local before = D.items[12590].star
  FT.Pages.table.list.opts.onClick({ id = 12590 })
  if not (GHCLabsStar and GHCLabsStar:IsShown()) then mock.err("star", "an officer's click didn't open the star editor") return end
end)
check("star editor", GHCLabsStar)
step("star editor save", function()
  pick(GHCLabsStar.kind, "SILVER")
  GHCLabsStar.save.onClick(GHCLabsStar.save)
  if D.items[12590].star ~= "SILVER" then mock.err("star", "the star editor didn't change the star: " .. tostring(D.items[12590].star)) end
  FT.Pages.table.list.opts.onClick({ id = 12590 })
  pick(GHCLabsStar.kind, "GOLD")
  GHCLabsStar.cls[1].onClick(GHCLabsStar.cls[1])
  GHCLabsStar.save.onClick(GHCLabsStar.save)
end)
step("export", function() FT.Pages.table.export.onClick(FT.Pages.table.export) end)
check("export box", GHCLabsCopy)
step("import", function() FT.Pages.table.import.onClick(FT.Pages.table.import) end)
check("import popup", GHCLabsConfirm)
step("import ok", function() GHCLabsConfirm.ok.onClick(GHCLabsConfirm.ok) end)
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
step("raider star", function()
  local before = D.items[15063].star
  FT.Pages.table.list.opts.onClick({ id = 15063 })
  if D.items[15063].star ~= before then mock.err("raider", "a raider changed a star") end
end)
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
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "T\t" .. (mock.now + 999) .. "\t19019\tGOLD\tphys", "GUILD", "Shivv-Doomhowl")
  if FT.Share.Star(19019) then mock.err("shared", "a raider starred an item") end
end)
step("shared: from an officer", function()
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "S\t" .. (mock.now + 999) .. "\t1500,4380\tHyjal Summit\t20", "GUILD", "Kragg-Doomhowl")
  if FT.Share.Schedule().raid ~= "Hyjal Summit" then mock.err("shared", "an officer's raid times weren't taken") end
  parked({ "stars" }, function()
    mock.fire("CHAT_MSG_ADDON", "GHCLabs", "T\t" .. (mock.now + 999) .. "\t19019\tGOLD\tphys", "GUILD", "Kragg-Doomhowl")
    if FT.Share.Star(19019) ~= "GOLD" then mock.err("shared", "an officer's star wasn't taken") end
    -- an older change never wins
    mock.fire("CHAT_MSG_ADDON", "GHCLabs", "T\t5\t19019\tSILVER\tphys", "GUILD", "Kragg-Doomhowl")
    if FT.Share.Star(19019) ~= "GOLD" then mock.err("shared", "an older star replaced a newer one") end
  end)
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
step("shared: star a real item", function() parked({ "stars" }, function()
  FT.Show("table"); pick(FT.Pages.table.seg, "live")
  local row
  for _, r in ipairs(FT.Pages.table.list.items) do if r.live and r.itemID == 18832 then row = r end end
  if not row then mock.err("star", "Brutality Blade not in Seen by us") return end
  FT.Pages.table.list.opts.onClick(row, "LeftButton")
  GHCLabsStar.save.onClick(GHCLabsStar.save)
  if FT.Share.Star(18832) ~= "GOLD" then mock.err("star", "an officer's click didn't star it") end
  FT.Pages.table.list.opts.onClick(row, "LeftButton")
  pick(GHCLabsStar.role, "caster")
  GHCLabsStar.save.onClick(GHCLabsStar.save)
  local _, r2 = FT.Share.Star(18832)
  if r2 ~= "caster" then mock.err("star", "the editor didn't move it to Caster DPS: " .. tostring(r2)) end
end) end)
check("starred", GHCLabsFrame)
step("tooltip line", function()
  if mock.tdp then
    GameTooltip:SetOwner(GHCLabsFrame, "ANCHOR_RIGHT")
    mock.tdp(GameTooltip, { id = 18832 })
    mock.tdp(GameTooltip, { id = 22403 })
    mock.tdp(GameTooltip, { id = 1 })
  else
    mock.err("tooltip", "no tooltip hook was added")
  end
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
for _, key in ipairs({ "me", "home", "bring", "next", "raiders", "lists", "board", "loot", "tonight", "history", "rules", "gear", "profile", "prep", "bis",
    "officer", "people", "now", "calls", "olists", "table", "bank", "advisor", "oraiders", "week", "settings", "roster" }) do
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
step("live loot hyjal", function() FT.Show("loot"); pick(FT.Pages.loot.seg, "hyjal") end)
check("live loot hyjal", GHCLabsFrame)
if D.raidInfo.bd.standIn then mock.err("stand-in", "Barrow Deeps has real drops but still shows the stand-in") end
step("team: star a stand-in item", function()
  role("officer"); FT.Show("table"); pick(FT.Pages.table.seg, "bd")
  local row
  for _, r in ipairs(FT.Pages.table.list.items) do if r.id == 18832 then row = r end end
  if not row then mock.err("stand-in", "Barrow Deeps' table is missing 18832") return end
  FT.Share.SetStar(18832, "NONE", "phys")
  FT.Pages.table.list.opts.onClick(row, "LeftButton")
  GHCLabsStar.save.onClick(GHCLabsStar.save)
  if FT.Share.Star(row.id) ~= "GOLD" then mock.err("stand-in", "an officer couldn't star an item") end
end)
check("team stand-in table", GHCLabsFrame)
for _, k in ipairs({ "hyjal" }) do
  step("team: stand-in " .. k, function() FT.Show("table"); pick(FT.Pages.table.seg, k) end)
  check("team stand-in " .. k, GHCLabsFrame)
  step("team: next " .. k, function() FT.Show("next"); pick(FT.Pages.next.raid, k); pick(FT.Pages.next.filter, "all") end)
  check("team next " .. k, GHCLabsFrame)
end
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
step("team: wishlists", function()
  local before = #mock.sent
  FT.Team.ToggleWant(18832)
  mock.run(5)
  local sent
  for i = before + 1, #mock.sent do if mock.sent[i].text:find("^W\t") and mock.sent[i].channel == "GUILD" then sent = true end end
  if not sent then mock.err("wants", "your wishlist wasn't sent") end
  for i, who in ipairs({ "Kragg-Doomhowl", "Shivv-Doomhowl", "Mendi-Doomhowl" }) do
    mock.fire("CHAT_MSG_ADDON", "GHCLabs", "W\t" .. (mock.now + i) .. "\t1\t1\t19019,7078", "GUILD", who)
  end
  if not FT.Team.IsWanted("Kragg", 19019) then mock.err("wants", "Kragg's wishlist wasn't taken") end
end)
parked({ "stars", "wishlist" }, function()
  step("team: who's next live", function() FT.Show("next"); pick(FT.Pages.next.raid, "bd"); pick(FT.Pages.next.filter, "all") end)
  check("team next", GHCLabsFrame)
  if #FT.Pages.next.items == 0 then mock.err("next", "no live cards") end
  local order = FT.Lab.GoldOrder(19019)
  if not (order[1] and order[1].who == "Kragg") then mock.err("next", "19019 should go to Kragg first, got " .. tostring(order[1] and order[1].who)) end
end)
if FT.Lab.BiSTag("Jay", 12590) == nil then mock.err("bis tag", "no tag function") end
step("team: suggestions", function() parked({ "stars", "wishlist" }, function()
  FT.Show("table"); pick(FT.Pages.table.seg, "live")
  if not FT.Pages.table.accept:IsShown() then mock.err("suggest", "no suggested stars for an item three raiders want") end
  FT.Pages.table.accept.onClick(FT.Pages.table.accept)
  if FT.Share.Star(7078) ~= "GOLD" then mock.err("suggest", "the suggested star wasn't set: " .. tostring(FT.Share.Star(7078))) end
end) end)
check("team suggestions", GHCLabsFrame)
-- the advisor off: the front of the line gets it
step("team: advisor off", function() FT.Advisor.Set(false) end)
do
  local front = FT.Advisor.Rank(19019).front
  if not front or FT.Auto.Expect(19019) ~= front then mock.err("advisor", "with the advisor off, the front of the line should get it: " .. tostring(FT.Auto.Expect(19019)) .. " vs " .. tostring(front)) end
end
step("team: advisor on", function() FT.Advisor.Set(true) end)
local advPick = FT.Advisor.Pick(19019)
if not advPick then mock.err("advisor", "no pick for a gold item three raiders want") end
local wrong
for _, n in ipairs({ "Kragg", "Shivv", "Mendi" }) do if n ~= advPick then wrong = wrong or n end end
step("team: a pug joins", function()
  table.insert(mock.raid, "Randompug")
  mock.fire("GROUP_ROSTER_UPDATE")
  if not FT.Modes.Open() then mock.err("modes", "a player from outside the guild didn't put the raid in Open mode") end
  table.remove(mock.raid)
  mock.fire("GROUP_ROSTER_UPDATE")
  if FT.Modes.Open() then mock.err("modes", "the raid stayed in Open mode after the pug left") end
end)
step("team: the loot call", function()
  mock.chat = {}
  local link = "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r"
  mock.rolls[21] = { link = link }
  mock.fire("START_LOOT_ROLL", 21, 60)
  mock.run(2)
  -- a close call waits for an officer: approve the advisor's pick
  local e = FT.Calls.Find(19019)
  if not e then mock.err("loot call", "no call opened (open mode: " .. tostring(FT.Modes.Open()) .. ", lead: " .. tostring(FT.Team.IsLead("raid")) .. ")") end
  if e and e.status == "waiting" then FT.Calls.Approve(19019, advPick); mock.run(2) end
  local said
  for _, c in ipairs(mock.chat) do if c.channel == "RAID" and (c.msg:find("goes to " .. tostring(advPick)) or (c.msg:find("too close to call") and c.msg:find(tostring(advPick), 1, true))) then said = true end end
  if not said then mock.err("loot call", "no raid line naming the advisor's pick " .. tostring(advPick) .. ": " .. tostring(mock.chat[1] and mock.chat[1].msg)) end
  local k
  for _, m in ipairs(mock.sent) do if m.text:find("^K\t") and m.channel == "RAID" then k = true end end
  if not k then mock.err("loot call", "the pick wasn't sent to the raid") end
  -- the wrong raider wins it: the mistake line
  mock.lootInfo = { [5] = { itemHyperlink = link, rollInfos = { { playerName = wrong, playerClass = "WARRIOR", state = 0, roll = 50, isWinner = true } }, winner = { playerName = wrong } } }
  mock.fire("LOOT_HISTORY_UPDATE_DROP", 3002, 5)
  mock.run(2)
  local asked
  for _, c in ipairs(mock.chat) do if c.msg:find("please trade it to " .. tostring(advPick)) then asked = true end end
  if not asked then mock.err("mistake", "no trade line for a gold item that went to the wrong raider") end
end)
step("team: the trade fixes it", function()
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "X\t" .. mock.now .. "\t19019\t" .. tostring(advPick), "RAID", wrong .. "-Doomhowl")
  mock.run(2)
end)
do
  local d
  for _, x in ipairs(FT.Loot.Drops()) do if x.itemID == 19019 and x.key:find("3002") then d = x end end
  if not (d and d.winner == advPick and not d.mistake) then mock.err("trade", "the trade didn't fix the winner: " .. tostring(d and d.winner)) end
  local role, place = FT.Team.RoleOf(advPick)
  -- (a raider without the addon isn't on a list: nothing to move)
  if role and place ~= #FT.Team.LiveList(role) then mock.err("trade", tostring(advPick) .. " didn't drop to the bottom (" .. tostring(place) .. " of " .. #FT.Team.LiveList(role) .. ")") end
end
-- an officer's own call wins over the advisor
step("team: an officer overrules", function() FT.Auto.Give(19019, "Mendi") end)
if FT.Auto.Expect(19019) ~= "Mendi" then mock.err("advisor", "an officer's call didn't stick") end
-- gear from another copy
step("team: gear shared", function()
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "Q\t" .. mock.now .. "\t1\tfury-warrior\t12590,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0", "GUILD", "Kragg-Doomhowl")
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "Q\t" .. mock.now .. "\t2\tfury-warrior\t", "GUILD", "Kragg-Doomhowl")
end)
if not (FT.db.gear.Kragg and FT.db.gear.Kragg.slots[1] == 12590) then mock.err("gear", "Kragg's gear wasn't kept") end
-- the leaderboard: every raid, one boss, the tips
for _, k in ipairs({ "hyjal", "bd" }) do
  step("team: board " .. k, function() FT.Show("board"); pick(FT.Pages.raiders.board.raidSeg, k) end)
  check("team board " .. k, GHCLabsFrame)
end
do
  local f = FT.Pages.raiders.board
  for _, b in ipairs({ f.dps, f.tank, f.hps }) do
    if not (b.podium[1]:IsShown() and b.podium[1].r) then mock.err("board", b.title:GetText() .. " has nobody on the podium") end
  end
  if #f.dps.list.items == 0 then mock.err("board", "nobody past the damage podium") end
  -- healers by duty, with its parts on hover; tanks only against tanks
  local h = f.hps.podium[1].r
  if not (h and h.parts and h.parts.cast and h.parts.deaths) then mock.err("board", "a healer's duty has no parts to show") end
  for _, r in ipairs(FT.Board.Rows("bd", "tank")) do if (D.players[r.name] or {}).role ~= "tank" then mock.err("board", r.name .. " is on the tank board") end end
  for _, r in ipairs(FT.Board.Rows("bd", "dps")) do if (D.players[r.name] or {}).role == "tank" then mock.err("board", r.name .. ", a tank, is on the damage board") end end
  f.hps.podium[1]:GetScript("OnEnter")(f.hps.podium[1])
  step("team: board one boss", function() f.boss = D.raidInfo.bd.bosses[1][1]; FT.RaidersBoard.Show(f, FT.Pages.raiders.lead) end)
  check("team board boss", GHCLabsFrame)
  step("team: board tips", function() for _, r in ipairs(f.dps.list.items) do f.dps.list.opts.onEnter(GHCLabsFrame, r) end end)
  local a, b = FT.Board.Rows("bd", "dps")[1], FT.Board.Rows("bd", "dps")[1]
  if not (a and b and a.parse == b.parse) then mock.err("board", "the made-up parses change between looks") end
end
step("team: the week", function() FT.Show("week") end)
check("team week", GHCLabsFrame)
step("team: tonight live", function() FT.Show("tonight") end)
check("team tonight", GHCLabsFrame)
step("team: give live", function() mock.chat = {}; FT.Pages.tonight.Select(19019); FT.Pages.tonight.Give() end)
-- the star on the game's roll window
step("team: roll window star", function()
  GroupLootFrame1 = CreateFrame("Frame", "GroupLootFrame1", UIParent)
  GroupLootFrame1:SetSize(243, 62); GroupLootFrame1:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 200)
  GroupLootFrame1.IconFrame = CreateFrame("Frame", nil, GroupLootFrame1)
  GroupLootFrame1.rollID = 22
  mock.rolls[22] = { link = "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r" }
  mock.fire("START_LOOT_ROLL", 22, 60)
  mock.run(1)
  if not (GroupLootFrame1.ghcStar and GroupLootFrame1.ghcStar:IsShown()) then mock.err("roll star", "no star on the roll window") end
end)
-- (Update 5) the answer on the game's roll frame; our window stays shut until it's clicked
step("u5: the wing on the roll frame", function()
  local w = GroupLootFrame1.ghcWing
  if not (w and w:IsShown()) then mock.err("wing", "no panel on the game's roll frame") return end
  if (w.l1:GetText() or "") == "" then mock.err("wing", "the panel on the roll frame is empty") end
  local lw = FT.LootWindow.Frame()
  local e
  for _, x in ipairs(FT.LootWin.list) do if x.rollID == 22 then e = x end end
  if lw and lw:IsShown() and FT.LootWin.Shown() == e then mock.err("wing", "our window opened by itself on a roll with a game frame") end
  w:GetScript("OnEnter")(w); w:GetScript("OnLeave")(w)
  w:GetScript("OnClick")(w)
  lw = FT.LootWindow.Frame()
  if not (lw and lw:IsShown()) then mock.err("wing", "clicking the panel didn't open the full window") end
  -- (5.4) it opens right above the roll frame, in the game's loot style; the real frame was measured
  local _, rel = lw:GetPoint(1)
  if rel ~= GroupLootFrame1 then mock.err("wing", "the full window didn't open above the roll frame") end
  if lw.skinned ~= "game" then mock.err("wing", "the full window isn't in the game's loot style") end
  local shape = FT.db.rollShape
  if not (shape and shape.frame and shape.frame.w == 243) then mock.err("wing", "the real roll frame wasn't measured") end
  lw.x:GetScript("OnClick")(lw.x)
  if lw:IsShown() then mock.err("wing", "the window didn't close") end
  if not w:IsShown() then mock.err("wing", "closing the window took the answer off the roll frame") end
end)
check("u5 wing", GroupLootFrame1)
-- (5.2) a roll frame the game names differently: found by the roll it carries
step("u52: a roll frame by another name", function()
  local f = CreateFrame("Frame", "ForeverLootRollFrame3", UIParent)
  f:SetSize(243, 62); f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 300); f.rollID = 23; f:Show()
  mock.rolls[23] = { link = "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r" }
  mock.fire("START_LOOT_ROLL", 23, 60)
  mock.run(1)
  if not (f.ghcWing and f.ghcWing:IsShown()) then mock.err("wing", "a roll frame with another name got no panel") end
  local d = FT.db.rollDiag and FT.db.rollDiag[1]
  if not (d and d.how:find("ForeverLootRollFrame3")) then mock.err("wing", "what was found isn't kept for checking: " .. tostring(d and d.how)) end
  f:Hide()
end)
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
  FT.Practice.Set(false)
end)
step("team: practice drop", function()
  local n = #FT.Loot.Drops()
  local d = FT.Practice.Drop()
  if not (d and d.practice) then mock.err("practice", "no practice drop") end
  if #FT.Loot.Drops() ~= n then mock.err("practice", "a practice drop counted as real") end
end)
check("practice night", GHCLabsFrame)
step("team: clear practice", function() FT.Pages.tonight.clear.onClick(FT.Pages.tonight.clear) end)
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
  for _, key in ipairs({ "home", "next", "lists", "prep", "tonight", "table", "history" }) do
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
  if not (st.score > 0 and #st.parts == 3) then mock.err("memory", "no standing for Kragg") end  -- (Update 16) attendance, prep, waiting (no performance)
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
  -- a shield priest: absorbs count as healing on the board
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "M\t" .. t .. "\tBarrow Deeps\tGrave Warden\t20\t500\t100\tdiscipline-priest\t0.8\t0.5\t0\t0\t10\t\t\t\t\t20000", "RAID", "Shieldy-Doomhowl")
  local found
  for _, r in ipairs(FT.Memory.BoardRows(nil, "hps")) do if r.name == "Shieldy" then found = r end end
  if not (found and found.amount == 700) then mock.err("healer", "shields didn't count as healing: " .. tostring(found and found.amount)) end
  -- kicks show on the board
  local tank
  for _, r in ipairs(FT.Memory.BoardRows(nil, "tank", "Grave Warden")) do if r.name == "Tanka" then tank = r end end
  if not (tank and tank.kicks == 4 and tank.parts and tank.parts.avoid) then mock.err("tank", "the tank board has no kicks or grade parts: " .. tostring(tank and tank.kicks)) end
end)
step("team: board real", function() FT.Show("board"); pick(FT.Pages.raiders.board.raidSeg, "bd") end)
check("team board real", GHCLabsFrame)
if not (FT.Pages.raiders.board.dps.podium[1].r and FT.Pages.raiders.board.dps.podium[1].r.real) then mock.err("board", "the board isn't reading real kills") end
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
-- the calls: a gold practice drop lands on Calls; approve, change, the scorecard
step("team: calls", function()
  FT.Show("calls")
  local e = FT.Calls.Open(19019, nil, true)
  if not e then mock.err("calls", "no call for a gold item") return end
  FT.Show("calls")
  local agree0, total0 = FT.Calls.Scorecard()
  e.status, e.deadline = "waiting", mock.now + 30
  FT.Calls.Approve(19019, "Newbie", "testing")
  local agree1, total1 = FT.Calls.Scorecard()
  if total1 ~= total0 + 1 or agree1 ~= agree0 then mock.err("calls", "a change didn't land on the scorecard") end
  if e.status ~= "called" or e.who ~= "Newbie" then mock.err("calls", "the officer's change didn't make the call") end
end)
check("team calls", GHCLabsFrame)
step("team: pick menu", function() FT.Pages.calls.PickMenu(GHCLabsFrame, 19019) end)
check("team pick menu", GHCLabsPick)
step("team: close menu", function() GHCLabsPick:Hide() end)
-- a close call waits, then goes out by itself
step("team: the wait", function()
  local e = FT.Calls.Open(18832, nil, true)
  if e then e.status, e.deadline, e.pick = "waiting", mock.now + 2, e.pick or "Jay" end
  mock.run(4)
  if e and e.status ~= "called" then mock.err("calls", "a close call didn't go out after the wait") end
end)
-- lists: click a raider, click a list
step("team: officer lists", function()
  FT.Show("oraiders")
  FT.Pages.oraiders.selected = "Mendi"
  FT.Pages.oraiders.Show()
  FT.Pages.oraiders.PickList("healer")
end)
check("team officer lists", GHCLabsFrame)
if FT.Team.RoleOf("Mendi") ~= "healer" then mock.err("officer lists", "Mendi didn't move to Healer: " .. tostring(FT.Team.RoleOf("Mendi"))) end
-- the advisor's weights
step("team: weights", function()
  FT.Show("advisor")
  local w0 = FT.Advisor.Weights()
  local before = FT.Advisor.ScoreWeights().upgrade
  local row
  for _, r in ipairs(FT.Pages.advisor.rows) do if r.key == "upgrade" then row = r end end
  row.plus.onClick(row.plus)
  if FT.Advisor.EditWeights().upgrade ~= before + 5 then mock.err("weights", "the Upgrade weight didn't move") end
  mock.run(3)
  local sw
  for _, m in ipairs(mock.sent) do if m.text:find("^SW\t") then sw = true end end
  if not sw then mock.err("weights", "the weights weren't shared") end
  row.minus.onClick(row.minus)
  local sent0 = #mock.sent
  mock.run(3)
  local v
  for i = sent0 + 1, #mock.sent do if mock.sent[i].text:find("^SW\t") then v = true end end
  if not v then mock.err("weights", "the weights weren't shared") end
  -- (v1.7) after this week's first kill, a change waits for the weekly reset: the call still uses the old weights
  local kills = FT.db.kills
  FT.db.kills = { { time = time() - 60, names = { "Kragg" } } }
  local inForce = FT.Advisor.ScoreWeights().wait
  local said = #mock.chat
  local wrow
  for _, r in ipairs(FT.Pages.advisor.rows) do if r.key == "wait" then wrow = r end end
  wrow.minus.onClick(wrow.minus)
  if FT.Advisor.ScoreWeights().wait ~= inForce then mock.err("weights", "a mid-week change moved the weights in force") end
  if FT.Advisor.EditWeights().wait ~= inForce - 5 then mock.err("weights", "the waiting change wasn't kept for next week") end
  mock.run(3)
  local told
  for i = said + 1, #mock.chat do if (mock.chat[i].msg or ""):find("weekly reset") and mock.chat[i].channel == "GUILD" then told = true end end
  if not told then mock.err("weights", "guild chat wasn't told the weights change at the weekly reset") end
  wrow.plus.onClick(wrow.plus)
  mock.run(3)
  FT.db.kills = kills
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
step("team: officer page as a raider", function() FT.FEATURES.officerForAll = false; FT.Show("calls") end)
do
  local f, shown = FT.Pages.oroster.view, true
  while f do if not f:IsShown() then shown = false end f = f:GetParent() end
  if shown then mock.err("officer tab", "a raider reached Calls") end
  FT.FEATURES.officerForAll = true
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
-- changes it (their wait, attendance, a win tonight)
local function Recipe(ups, fn, extra)
  local A, Fa = FT.Advisor, FT.Factors
  local gear, score, stats0 = A.Gear, A.StatScore, GetItemStats
  local wait0, att0, won0 = Fa.Wait, Fa.Attendance, Fa.WonTonight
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
  Fa.Wait = function(who) return extra.wait and extra.wait[who] or 0 end
  Fa.Attendance = function(who) return extra.att and extra.att[who] or 8, 8 end
  Fa.WonTonight = function() return extra.won or {} end
  local sync = FT.Team.Sync
  FT.Team.Sync = function() end
  local ok, err = pcall(fn)
  FT.Team.Sync = sync
  A.Gear, A.StatScore, GetItemStats = gear, score, stats0
  Fa.Wait, Fa.Attendance, Fa.WonTonight = wait0, att0, won0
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
    if not tostring(why):find(tostring(rank[1].total), 1, true) then mock.err("score", "the why doesn't give the score: " .. tostring(why)) end
    if not (rank[1].grades and rank[1].points) then mock.err("score", "no grades or points on the winner") end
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
-- (v1.8) the launch weeks: Came geared takes Waiting's points, and grinding pre-raid BiS pays
step("v18: launch weeks, Came geared", function()
  local S = FT.Score
  local w1 = S.Launch(S.WEIGHTS, 1)
  -- (Update 16) Waiting is 30 now: 15 left in week 1
  if w1.geared ~= 20 or w1.wait ~= 15 then mock.err("launch", "week 1 weights: geared " .. tostring(w1.geared) .. ", wait " .. tostring(w1.wait)) end
  -- (v1.11) week 3: 10; after: 5 all season (Gear and enchants)
  if S.Launch(S.WEIGHTS, 3).geared ~= 10 or S.Launch(S.WEIGHTS, 4) ~= S.WEIGHTS or S.WEIGHTS.geared ~= 5 then mock.err("launch", "week 3 is 10, then 5 all season") end
  Recipe({ 30, 60, -5, -5 }, function()
    local g0 = FT.Factors.Geared
    FT.Factors.Geared = function(who) if who == "Aa" then return 0.9, 14, 16 elseif who == "Bb" then return 0.2, 3, 16 end end
    FT.Factors.weekOverride = 1
    local who, _, rank = FT.Advisor.Pick(55501)
    if who ~= "Aa" then mock.err("launch", "week 1: the raider who came geared (Aa) should beat the bigger upgrade, got " .. tostring(who)) end
    local ex = FT.Advisor.Explain(55501, rank)
    local shown
    for _, r in ipairs(ex.rows) do if table.concat(r.detail or {}, " "):find("Gear and enchants") then shown = true end end
    if not shown then mock.err("launch", "the officers' Why doesn't show Gear and enchants in week 1") end
    FT.Factors.weekOverride = 99
    _, _, rank = FT.Advisor.Pick(55501)
    -- (v1.11) after the launch weeks it still counts, 5 points: 0.7 of a grade apart is 3.5 points
    local d = Row(rank, "Aa").total - Row(rank, "Bb").total
    if math.abs(d - 3.5) > 0.11 then mock.err("launch", "Gear and enchants after the launch weeks should be 3.5 points apart, got " .. tostring(d)) end
    FT.Factors.Geared = g0
  end)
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
    local got = Count({ [1] = t1.head[1][1], [16] = t1.weapon[1][1], [11] = r1, [5] = 1 }, { Gz = { [12] = { list = { { id = r2, t = time() } } } } })
    local want = 2 + math.max(gl["finger 1"].credit[r1] or 0, 0.5) + math.max(gl["finger 2"].credit[r2] or 0, 0.5)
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
-- (v1.11) the guild test's own summary: pages, features, messages, slow moments, rolls, feedback, the file screen
step("v111: test summary", function()
  local T = FT.TestLog
  if FT.Time() >= T.UNTIL then return end
  local t = T.DB()
  FT.Show("bis"); FT.Show("me")
  if not ((t.pages.loot or 0) > 0 and (t.pages.me or 0) > 0) then
    local b = {}; for k, v in pairs(t.pages) do b[#b + 1] = k .. "=" .. v end
    mock.err("testlog", "page opens weren't counted: " .. table.concat(b, " ")) end
  FT.Lab.ShowCopy("x", "y"); GHCLabsCopy:Hide()
  if not t.use["copy: x"] then mock.err("testlog", "Copy for Discord wasn't counted") end
  T.Time("BAG_UPDATE", 40); T.Time("BAG_UPDATE", 3)
  if not (t.lag.slow >= 1 and t.lag.worst[1].ms >= 40) then mock.err("testlog", "a slow moment wasn't kept") end
  local sent0, got0 = t.comm.sent, t.comm.got
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "H\t1", "GUILD", "Shivv-Doomhowl")
  if t.comm.got ~= got0 + 1 then mock.err("testlog", "a message in wasn't counted") end
  T.Sent(0); T.Sent(9); T.Sent(5, { text = "XR\t1" })
  if not (t.comm.sent == sent0 + 1 and t.comm.lastFail and t.comm.lastFail.kind == "XR") then mock.err("testlog", "message results weren't counted") end
  T.Roll("need", { t = FT.Time() - 4 })
  if not (t.rolls[#t.rolls].s == 4) then mock.err("testlog", "the time to roll wasn't kept") end
  FT.Factors.EnchantWorth(2583); FT.Factors.EnchantWorth(424242)
  if t.ench["2583"] or not t.ench["424242"] then mock.err("testlog", "unknown enchants: known ones kept or new ones missed") end
  -- feedback: the box, Send, kept in your file; an officer gets someone else's
  FT.Feedback.Ask()
  GHCLabsConfirm.input:SetText("the Why button | is hard to find")
  GHCLabsConfirm.ok.onClick(GHCLabsConfirm.ok)
  local f = t.feedback[#t.feedback]
  if not (f and f.text == "the Why button   is hard to find" and f.ver) then mock.err("feedback", "your feedback wasn't kept cleanly") end
  local isMe = FT.Officers.IsMe
  FT.Officers.IsMe = function() return true end
  FT.db.feedback = {}
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "FB\t1.5.1\tbis\tenchants view is great", "GUILD", "Shivv-Doomhowl")
  if not (#FT.Feedback.List() == 1 and FT.Feedback.List()[1].who == "Shivv") then mock.err("feedback", "an officer didn't keep a raider's feedback") end
  if not FT.Ready.Discord():find("enchants view is great") then mock.err("feedback", "the Discord copy misses feedback") end
  FT.Show("people")
  FT.Officers.IsMe = isMe
  SlashCmdList["GHCLABS"]("feedback slash works too")
  if t.feedback[#t.feedback].text ~= "slash works too" then mock.err("feedback", "/ghc feedback text wasn't sent") end
  SlashCmdList["GHCLABS"]("file")
  if not GHCLabsConfirm:IsShown() then mock.err("feedback", "/ghc file shows nothing") end
  GHCLabsConfirm.cancel.onClick(GHCLabsConfirm.cancel)
  -- raiders can't switch the test's recording off or wipe it; officers can
  FT.Officers.IsMe = function() return false end
  if not FT.Rec.Locked(true) then mock.err("testlog", "a raider could wipe the test recording") end
  FT.Officers.IsMe = function() return true end
  if FT.Rec.Locked(true) then mock.err("testlog", "an officer can't manage the recording") end
  FT.Officers.IsMe = isMe
  FT.db.feedback = {}
  FT.Show("me")
end)
-- (v1.12) in a party: the tooltip says whose top 5 BiS a piece of gear is
step("v112: party bis tooltip", function()
  local mate, slug
  for who in pairs(FT.Data.players) do
    local sl = who ~= FT.Me() and FT.Team.SpecOf(who)
    if sl and FT.BiSData.lists[sl] then mate, slug = who, sl break end
  end
  if not mate then mock.err("partybis", "no party member with a spec to test with") return end
  local lists = FT.BiSData.lists[slug]
  local id
  for _, slots in pairs(lists or {}) do for _, g in pairs(slots) do if g[1] then id = g[1][1] break end end if id then break end end
  if not id then mock.err("partybis", "no BiS item for " .. tostring(slug)) return end
  local g0, r0, n0, ii0 = IsInGroup, IsInRaid, UnitName, C_Item.GetItemInfoInstant
  IsInGroup = function() return true end
  IsInRaid = function() return false end
  UnitName = function(u) if u == "party1" then return mate end return n0(u) end
  C_Item.GetItemInfoInstant = function(x) local a, b, c = ii0(x) return a, b, c, "INVTYPE_CHEST", 134400, 4, 4 end
  local q0 = C_Item.GetItemQualityByID
  C_Item.GetItemQualityByID = function() return 4 end
  local lines = {}
  local tt = { AddLine = function(_, t) lines[#lines + 1] = t end }
  local hits = FT.Lab.PartyBiS(id)
  local found = false
  for _, h in ipairs(hits or {}) do if h.who == mate and h.r == 1 then found = true end end
  if not found then mock.err("partybis", mate .. "'s BiS piece doesn't show for them") end
  if FT.Lab.PartyBiS(1) ~= nil and #FT.Lab.PartyBiS(1) > 0 then mock.err("partybis", "a random item shows as party BiS") end
  -- (2.1) no line at all on an item that's nobody's, or on quest items and junk
  local lines = {}
  local tt = { AddLine = function(_, t) lines[#lines + 1] = t end }
  FT.Lab.PartyBiS(1)
  C_Item.GetItemInfoInstant = function(x) local a, b, c = ii0(x) return a, b, c, "", 134400, 12, 0 end
  if FT.Lab.PartyBiS(id) ~= nil then mock.err("partybis", "a quest item gets the party line") end
  C_Item.GetItemInfoInstant = function(x) local a, b, c = ii0(x) return a, b, c, "INVTYPE_CHEST", 134400, 4, 4 end
  IsInRaid = function() return true end
  if FT.Lab.PartyBiS(id + 0) ~= nil then mock.err("partybis", "it shows in a raid") end
  IsInGroup, IsInRaid, UnitName, C_Item.GetItemInfoInstant = g0, r0, n0, ii0
  C_Item.GetItemQualityByID = q0
  if FT.Lab.PartyBiS(id) ~= nil then mock.err("partybis", "it shows solo") end
end)
-- (v1.12) the window opened mid-fight: nothing the game blocks in combat
step("v112: open in combat", function()
  mock.combat = true
  FT.Lab.Star(UIParent, 16)
  FT.Show("me"); FT.Show("loot")
  mock.combat = false
end)
-- (Update 2) no files: everyone's summary reaches officers by itself; errors carry what led up to them
step("u2: summaries to officers", function()
  local T = FT.TestLog
  if FT.Time() >= T.UNTIL then return end
  local text = T.Summary()
  if not (text and text:find("v=") and text:find("comm=")) then mock.err("u2", "the summary is missing parts: " .. tostring(text)) return end
  local back = T.Parse(text)
  if back.v ~= tostring(FT.VERSION) then mock.err("u2", "the summary doesn't read back") end
  local isMe = FT.Officers.IsMe
  FT.Officers.IsMe = function() return true end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "TS\t" .. text, "WHISPER", "Shivv-Doomhowl")
  if not (FT.db.testFrom and FT.db.testFrom.Shivv and FT.db.testFrom.Shivv.text == text) then mock.err("u2", "an officer didn't keep a raider's summary") end
  FT.db.errors = {}
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "ER\t2\tGHCLabs/Extra/Logic9.lua:88: oops\tLOOT_OPENED>START_LOOT_ROLL", "GUILD", "Kragg-Doomhowl")
  local e = FT.Ready.Errors()[1]
  if not (e and e.ctx == "LOOT_OPENED>START_LOOT_ROLL") then mock.err("u2", "an error report lost what led up to it") end
  if not FT.Ready.Discord():find("after: LOOT_OPENED") then mock.err("u2", "the Discord copy misses what led up to an error") end
  FT.Ready.ClearErrors()
  FT.Officers.IsMe = isMe
  if #FT.RecentEvents(3) == 0 then mock.err("u2", "no recent events kept") end
  -- versions: a plain number beats the old long ones; the same number with a newer build is newer too
  local NC = FT.Roster.NewerCopy
  if not (NC("2", 0, "1.5.202612052042", 0) and NC("2.1", 0, "2", 9) and NC("2", 5, "2", 4) and not NC("2", 4, "2.1", 0) and not NC("1.5.202612052042", 0, "2", 0)) then
    mock.err("u2", "version order is wrong") end
end)
-- (Update 2) practice in 5-man dungeons during the test: by itself, blues up, top 3 and Why, never "it's yours"
step("u2: dungeon practice", function()
  local DP, P = FT.DungeonPractice, FT.Practice
  if FT.Time() >= DP.UNTIL then return end
  local ii0, g0, r0 = IsInInstance, IsInGroup, IsInRaid
  IsInInstance = function() return true, "party" end
  IsInGroup = function() return true end
  IsInRaid = function() return false end
  P.on = false
  DP.active, DP.skipped = nil, nil
  DP.Check()
  if not (P.on and P.minQ == 3 and DP.active) then mock.err("dungeon", "practice didn't turn on in a dungeon") end
  local id = 19019
  FT.Auto.decided[id] = nil
  for i = #FT.Calls.list, 1, -1 do if FT.Calls.list[i].id == id then table.remove(FT.Calls.list, i) end end
  local e = FT.LootWin.Add(id, "|cffa335ee|Hitem:19019|h[Thunderfury]|h|r", { rollID = 4242, ends = FT.Time() + 60 })
  if not (e and e.practice) then mock.err("dungeon", "a dungeon roll isn't marked practice") end
  if e then
    local v = FT.LootWin.RaiderView(e)
    if not (v.state == "party" and tostring(v.line):find("Practice")) then mock.err("dungeon", "the window doesn't say practice: " .. tostring(v.state) .. " " .. tostring(v.line)) end
    if not FT.LootWindow.Decided(e) then mock.err("dungeon", "raiders can't open Why on a dungeon practice drop") end
    FT.LootWindow.Draw()
    FT.LootWin.Remove(e)
  end
  P.Set(false)
  DP.Check()
  if P.on then mock.err("dungeon", "turned off by hand, it came back on") end
  IsInInstance = function() return false end
  DP.Check()
  if DP.skipped or DP.active then mock.err("dungeon", "leaving didn't reset it") end
  IsInInstance = function() return true, "party" end
  DP.Check()
  IsInInstance = function() return false end
  DP.Check()
  if P.on then mock.err("dungeon", "leaving the dungeon didn't turn practice off") end
  -- the test recording: on inside a dungeon group, off once you leave
  if FT.Time() < FT.Rec.AUTO_UNTIL then
    local rec = FT.db.rec
    local never0 = rec.autoNever
    rec.autoNever = nil
    if FT.Rec.On() then FT.Rec.Stop() end
    FT.Rec.skipAuto = nil
    local gi0 = GetInstanceInfo
    IsInInstance = function() return true, "party" end
    GetInstanceInfo = function() return "Deadmines", "party" end
    FT.Rec.AutoCheck()
    if not FT.Rec.On() then mock.err("dungeon", "recording didn't start in a dungeon group") end
    IsInInstance = function() return false end
    GetInstanceInfo = function() return "Westfall", "none" end
    FT.Rec.AutoCheck()
    if FT.Rec.On() then mock.err("dungeon", "recording kept running after leaving the dungeon") end
    GetInstanceInfo = gi0
    rec.autoNever = never0
  end
  IsInInstance, IsInGroup, IsInRaid = ii0, g0, r0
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
step("u3: pause and test button", function()
  local PZ = FT.Pause
  local isMe = FT.Officers.IsMe
  FT.Officers.IsMe = function() return true end
  role("officer")
  FT.Show("oroster")
  local RO = FT.Pages.oroster
  RO.pause.onClick(RO.pause)
  if not PZ.On() then mock.err("pause", "Pause didn't pause") end
  local e = FT.LootWin.Add(19019, "|cffa335ee|Hitem:19019|h[Thunderfury]|h|r", { rollID = 777, ends = FT.Time() + 60 })
  if e then
    local v = FT.LootWin.RaiderView(e)
    if v.state ~= "paused" then mock.err("pause", "the loot window doesn't say plain rolls: " .. tostring(v.state)) end
    FT.LootWindow.Draw()
    FT.LootWin.Remove(e)
  end
  RO.pause.onClick(RO.pause)
  if PZ.On() then mock.err("pause", "Resume didn't resume") end
  -- another officer's pause reaches a raider's copy; a raider's can't
  local is0 = FT.Officers.Is
  FT.Officers.Is = function(n) return tostring(n):find("Sarge") ~= nil end
  FT.Officers.IsMe = function() return false end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "PZ\t" .. (FT.Time() + 3600) .. "\tKragg", "RAID", "Kragg-Doomhowl")
  if PZ.On() then mock.err("pause", "a raider paused everyone") end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "PZ\t" .. (FT.Time() + 3600) .. "\tSarge", "RAID", "Sarge-Doomhowl")
  if not PZ.On() then mock.err("pause", "an officer's pause didn't arrive") end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "PZ\t0\tSarge", "RAID", "Sarge-Doomhowl")
  if PZ.On() then mock.err("pause", "an officer's resume didn't arrive") end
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
-- (Update 3) passing a real upgrade says what it costs; officers can count passes
step("u3: passes", function()
  local LW = FT.LootWin
  local up0 = LW.MyUp
  local id = 19019
  FT.Auto.decided[id] = nil
  for i = #FT.Calls.list, 1, -1 do if FT.Calls.list[i].id == id then table.remove(FT.Calls.list, i) end end
  local g0, r0 = IsInGroup, IsInRaid
  IsInGroup, IsInRaid = function() return true end, function() return true end
  local wear0 = FT.Advisor.CanWear
  FT.Advisor.CanWear = function() return true end
  local e = LW.Add(id, "|cffa335ee|Hitem:19019|h[Thunderfury]|h|r", { rollID = 4343, ends = FT.Time() + 60 })
  if e then
    LW.MyUp = function() return 15 end
    local v = LW.RaiderView(e)
    if v.canDecline and not tostring(v.mine):find("resets your Waiting") then mock.err("passes", "no warning before passing a real upgrade (" .. tostring(v.state) .. ")") end
    LW.MyUp = function() return 4 end
    v = LW.RaiderView(e)
    if tostring(v.mine):find("resets your Waiting") then mock.err("passes", "a small upgrade warns about Waiting") end
    FT.LootWindow.Draw()
    LW.Remove(e)
  end
  LW.MyUp, FT.Advisor.CanWear, IsInGroup, IsInRaid = up0, wear0, g0, r0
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
-- (Update 3) the night recap
step("u3: night recap", function()
  local drops0, calls0 = FT.db.drops, FT.Calls.list
  local now = FT.Time()
  local inLine0, roles0 = FT.InLine, FT.Advisor.RolesFor
  FT.InLine = function() return true end
  FT.Advisor.RolesFor = function(id) if id == 30002 then return nil end return { phys = true } end
  FT.db.drops = {
    { key = "a", itemID = 30001, link = "|cffa335ee|Hitem:30001|h[Barrow Girdle]|h|r", time = now - 600, winner = "Kragg", boss = "Barrow-Lord", kind = "raid" },
    { key = "b", itemID = 30002, link = "|cffa335ee|Hitem:30002|h[Mystery Ring]|h|r", time = now - 300, winner = "Shivv", kind = "raid" },
    { key = "c", itemID = 30003, link = "|cffa335ee|Hitem:30003|h[Old Drop]|h|r", time = now - 30 * 3600, winner = "Vexx", kind = "raid" },
  }
  FT.Calls.list = {
    { id = 30001, t = now - 600, status = "called", who = "Kragg", how = "roll" },
    { id = 30002, t = now - 300, status = "called", who = "Hexxa", how = "officer", by = "Sarge" },
  }
  if FT.Loot.Rebuild then pcall(FT.Loot.Rebuild) end
  local text = FT.Recap.Text(12)
  local function has(x) if not text:find(x, 1, true) then mock.err("recap", "missing: " .. x .. "\n" .. text) end end
  has("Barrow Girdle: Kragg (roll-off)")
  has("Mystery Ring: Shivv (officers' call, Sarge)")
  has("(the call was Hexxa)")
  has("1 roll-offs")
  has("Stats not readable yet")
  if text:find("Old Drop", 1, true) then mock.err("recap", "an old night's drop is in tonight's recap") end
  FT.Show("people")
  FT.Pages.people.recap.onClick(FT.Pages.people.recap)
  if GHCLabsCopy then GHCLabsCopy:Hide() end
  FT.db.drops, FT.Calls.list, FT.InLine, FT.Advisor.RolesFor = drops0, calls0, inLine0, roles0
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
    if r.total and not r.excluded then
      n = n + 1
      local b
      for _, x in ipairs(back) do if x.who == r.who then b = x end end
      if not (b and math.abs((b.total or 0) - r.total) < 0.06) then mock.err("v111", "the Why's message changed " .. r.who .. "'s score") break end
      local sum = 0
      for _, k in ipairs(FT.Score.FACTORS) do sum = sum + (b.points[k] or 0) end
      if math.abs(sum - r.total) > 0.2 then mock.err("v111", r.who .. "'s parts don't add up to the score: " .. sum .. " vs " .. r.total) break end
    end
  end
  if n == 0 then mock.err("v111", "nobody in play to check the Why's message with") end
  if #packed > 255 * 8 then mock.err("v111", "the Why's message is too long: " .. #packed) end
  -- lost out: everyone in line who didn't get it gets an extra night, at most one a night
  local b0 = FT.db.bonus
  FT.db.bonus = {}
  FT.Calls.LostOut({ { who = "Qa", total = 70 }, { who = "Qb", total = 60 }, { who = "Qc", excluded = "can't use it" } }, "Qa", 555)
  if not (FT.db.bonus.Qb and #FT.db.bonus.Qb == 1) or FT.db.bonus.Qa or FT.db.bonus.Qc then mock.err("v111", "the lost-out night went to the wrong people") end
  local t0 = FT.Time()
  FT.db.bonus.Qd = { { t = t0, id = 1 }, { t = t0 + 60, id = 2 }, { t = t0 + 86400, id = 3 } }
  local w = FT.Factors.Wait("Qd")
  if w ~= 2 then mock.err("v111", "lost-out nights should count once a night: " .. tostring(w)) end
  FT.db.bonus = b0
  -- nobody can use it: the line says it's disenchanted for the bank
  if not FT.Auto.DecisionText(19019, nil, nil):find("disenchanted for the guild bank") then mock.err("v111", "the nobody line doesn't say where it goes") end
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
step("v14: within 3 points rolls off", function()
  Recipe({ 3, 18, 16, -5 }, function()
    local _, _, rank = FT.Advisor.Pick(55501)
    if not (rank.roll and rank.roll[1] == "Bb" and rank.roll[2] == "Cc") then mock.err("score", "18% and 16% (2.4 points apart) should roll off (Bb, Cc)") end
  end)
end)
step("v14: not an upgrade is out", function()
  Recipe({ -5, 3, -1, 50 }, function()
    local who, _, rank = FT.Advisor.Pick(55501)
    if who ~= "Dd" then mock.err("score", "Dd should win, got " .. tostring(who)) end
    if not (Row(rank, "Aa").excluded and Row(rank, "Cc").excluded) then mock.err("score", "a downgrade was in play") end
  end)
end)
-- (Update 17) an epic whose worth is an effect: stats saying "not an upgrade" don't put anyone out; Waiting decides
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
  -- nobody's stats say upgrade: the one who waited longest gets it, not the disenchant
  Recipe({ -5, -3, -1, -8 }, function()
    local who, _, rank = FT.Advisor.Pick(55501)
    if who ~= "Cc" then mock.err("u17", "with no stat upgrade, the longest wait (Cc) should get the effect piece, got " .. tostring(who)) end
    local why = FT.Advisor.Explain(55501, rank)
    if not (why and why.summary or ""):find("effect") then mock.err("u17", "Why doesn't say it went for its effect") end
  end, { wait = { Cc = 6 } })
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
    for _, c in ipairs(sl.list) do if c.who == "Bb" and ML.Bonus(c) ~= 15 then mock.err("u18", "3 nights waited should be +15, got " .. ML.Bonus(c)) end end
    if sl.pvp then mock.err("u18", "a strength piece was called a PvP piece") end
  end, { wait = { Bb = 3 } })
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
    if r[1].who ~= "Bb" or r[1].total ~= 45 then mock.err("u18", "Bb 30 + 15 waiting = 45 should lead, got " .. tostring(r[1].who) .. " " .. tostring(r[1].total)) end
    mock.loot = { { id = 55501 } }
    mock.mlCands = { "Kragg", "Bb", "Aa" }
    mock.mlGiven = {}
    ML.Give("Bb")
    mock.run(1.5)
    if not (mock.mlGiven[1] and mock.mlGiven[1].slot == 1 and mock.mlGiven[1].i == 2) then mock.err("u18", "Give didn't hand it to Bb through master loot") end
    if not Said("Bb takes .*30 %+ 15 waiting = 45") then mock.err("u18", "the result line is wrong: " .. tostring(mock.chat[#mock.chat] and mock.chat[#mock.chat].msg)) end
    if ML.session then mock.err("u18", "the roll didn't end after Give") end
    mock.loot, mock.mlCands = {}, nil
  end, { wait = { Bb = 3 } })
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
    if not (ML.Frame() and ML.Frame():IsShown()) then mock.err("u18", "the officer's card didn't open") end
  end, { wait = { Bb = 3 } })
end)
check("u18 officer card", ML.Frame())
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
step("v14: waiting beats a slightly bigger upgrade", function()
  -- Aa +20% waited 0, Bb +12% waited 8: 24 vs 14.4 on upgrade, 0 vs 20 on waiting
  Recipe({ 20, 12, -5, -5 }, function()
    local who = FT.Advisor.Pick(55501)
    if who ~= "Bb" then mock.err("score", "8 nights of waiting should beat a slightly bigger upgrade (Bb), got " .. tostring(who)) end
  end, { wait = { Bb = 8 } })
end)
step("v14: regulars first", function()
  -- Aa came 2 of 8 with the biggest upgrade; Bb came every night
  Recipe({ 50, 8, -5, -5 }, function()
    local who, _, rank = FT.Advisor.Pick(55501)
    if who ~= "Bb" then mock.err("score", "a regular (Bb) should come before someone at 2 of 8, got " .. tostring(who)) end
    if not (Row(rank, "Aa").excluded or ""):find("attendance") then mock.err("score", "Aa's reason isn't attendance: " .. tostring(Row(rank, "Aa").excluded)) end
  end, { att = { Aa = 2 } })
  -- nobody else can use it: the irregular one still gets it
  Recipe({ 50, -5, -5, -5 }, function()
    local who = FT.Advisor.Pick(55501)
    if who ~= "Aa" then mock.err("score", "with no regular who can use it, Aa should get it, got " .. tostring(who)) end
  end, { att = { Aa = 2 } })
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
step("v14: owes a trade", function()
  FT.db.owes = { Dd = { id = 1, to = "Aa", t = mock.now } }
  Recipe({ 3, 18, 10, 50 }, function()
    local who, _, rank = FT.Advisor.Pick(55501)
    if who == "Dd" or not (Row(rank, "Dd").excluded or ""):find("owes") then mock.err("score", "someone who owes a trade was in play") end
  end)
  FT.db.owes = nil
end)
step("v14: unreadable: everyone gets Upgrade 5", function()
  Recipe({ 3, 18, 10, 50 }, function()
    GetItemStats = function() return {} end
    FT.Advisor.ClearStats()
    local _, _, rank = FT.Advisor.Pick(55501)
    if rank.readable then mock.err("score", "it read an item with no stats") end
    for _, r in ipairs(rank) do if r.grades and r.grades.upgrade ~= 5 then mock.err("score", r.who .. " got Upgrade " .. r.grades.upgrade .. " on an unreadable item") end end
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
-- the score itself: the same answers the simulator relies on
do
  local S = FT.Score
  local g = S.Grades({ up = 2.5, bis = 0.5, wait = 6, parse = 70, kills = 5, attended = 6, nights = 8, prep = 0.75 })
  local want = { upgrade = 5, bis = 5, wait = 6, parse = 7, att = 7.5, prep = 7.5 }
  for k, v in pairs(want) do if g[k] ~= v then mock.err("score", k .. " graded " .. tostring(g[k]) .. ", not " .. v) end end
  local _, total = S.Points(g)
  -- (v1.11) Gear and enchants 5 (no gear seen: half); (Update 16) Waiting 30, Parses 0
  if total ~= 58 then mock.err("score", "the total is " .. tostring(total) .. ", not 58") end
  local n = S.Grades({ up = nil, tank = true, nights = 1, attended = 1 })
  if n.upgrade ~= 2 or n.parse ~= 5 or n.att ~= 2.5 or n.prep ~= 5 or n.bis ~= 5 then mock.err("score", "the fallbacks are wrong") end
  if S.WaitAfterWin(8, 6) ~= 4 or S.WaitAfterWin(8, 20) ~= 0 then mock.err("score", "a small win should halve the wait, a big one reset it") end
end
-- (v1.9) Forever's names: "Name Realm" (a space) is the character Name; saved long names go short once
do
  local S = FT.Roster.Short
  for _, t in ipairs({ { "Grimbear Deathhoof", "Grimbear" }, { "Jolly-Forever", "Jolly" }, { "Kragg", "Kragg" }, { "Ð\195\169ath Wrath", "Ð\195\169ath" } }) do
    if S(t[1]) ~= t[2] then mock.err("names", t[1] .. " should be " .. t[2] .. ", got " .. tostring(S(t[1]))) end
  end
  local db = { roster = { ["Grimbear Deathhoof"] = { t = 5, class = "DRUID" }, Grimbear = { t = 3 } },
    drops = { { winner = "Jolly Forever", rolls = { { name = "Jolly Forever" }, { name = "Kolox Wrath" } } } },
    shared = { rosters = { bd = { g = { ["Cro Kathos"] = 11 }, by = "Jay Doomhowl" } }, lists = { phys = { names = { "Kolox Wrath" } } } } }
  FT.FixNames(db)
  if db.roster.Grimbear.class ~= "DRUID" or db.roster["Grimbear Deathhoof"] then mock.err("names", "the newer long roster entry didn't win") end
  if db.drops[1].winner ~= "Jolly" or db.drops[1].rolls[2].name ~= "Kolox" then mock.err("names", "drop names not shortened") end
  if db.shared.rosters.bd.g.Cro ~= 11 or db.shared.rosters.bd.by ~= "Jay" or db.shared.lists.phys.names[1] ~= "Kolox" then mock.err("names", "shared names not shortened") end
  FT.Comm.Heard("Jolly Forever")
  -- (v1.10) whispers go to "First-Last" (Forever: Gargul whispers that way)
  if FT.Comm.Full("Jolly") ~= "Jolly-Forever" then mock.err("names", "a whisper to Jolly wouldn't use First-Last: " .. tostring(FT.Comm.Full("Jolly"))) end
  -- two people with one first name: both go by their full name, and a whisper finds the right one
  FT.Comm.Heard("Cline Gloomhaunt"); FT.Comm.Heard("Cline Brightwater")
  if S("Cline Gloomhaunt") ~= "Cline Gloomhaunt" or S("Cline-Brightwater") ~= "Cline Brightwater" then mock.err("names", "two Clines became one: " .. tostring(S("Cline Gloomhaunt"))) end
  if FT.Comm.Full("Cline Brightwater") ~= "Cline-Brightwater" then mock.err("names", "a whisper to Cline Brightwater: " .. tostring(FT.Comm.Full("Cline Brightwater"))) end
  if S("Jolly Forever") ~= "Jolly" then mock.err("names", "a first name nobody shares should stay short") end
end
-- (v1.8) parses: tanks and healers count half the spread; damage dealers against their own class
do
  local S = FT.Score
  local h = S.Grades({ parse = 90, kills = 5, healer = true })
  if h.parse ~= 7 then mock.err("parse", "a healer's 90 should grade 7 (half the spread), got " .. tostring(h.parse)) end
  local d = S.Grades({ parse = 90, kills = 5 })
  if d.parse ~= 9 then mock.err("parse", "a damage dealer's 90 should grade 9, got " .. tostring(d.parse)) end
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
-- a roll-off end to end: raid chat names the two, the game's roll decides, the winner goes to the back
step("v12: roll-off call", function()
  Recipe({ 3, 18, 16, -5 }, function()
    mock.inRaid = true
    for _, n in ipairs({ "Aa", "Bb", "Cc", "Dd" }) do table.insert(mock.raid, n) end
    FT.Here.test = { Aa = true, Bb = true, Cc = true, Dd = true }
    FT.S.raidMode = "core"
    mock.chat = {}
    local link = "|cffa335ee|Hitem:55501::::::::60:::::|h[Test Breastplate]|h|r"
    mock.rolls[31] = { link = link }
    mock.fire("START_LOOT_ROLL", 31, 60)
    mock.run(2)
    local e = FT.Calls.Find(55501)
    if not (e and e.roll) then mock.err("roll-off", "the call isn't a roll-off (" .. tostring(FT.Loot.Recording()) .. ", lead " .. tostring(FT.Team.IsLead("raid")) .. ", call " .. tostring(e and e.status) .. ", pick " .. tostring(e and e.pick) .. ")") return end
    mock.run(70)
    local said
    for _, c in ipairs(mock.chat) do if c.channel == "RAID" and (c.msg:find("Bb and Cc roll Need") or c.msg:find("Bb %([%d%.]+%) and Cc %([%d%.]+%) roll Need")) then said = true end end
    if not said then mock.err("roll-off", "raid chat didn't name the two who roll: " .. tostring(mock.chat[1] and mock.chat[1].msg)) end
    -- someone else wins it: trade it to the higher roller of the two
    mock.chat = {}
    mock.lootInfo = { [7] = { itemHyperlink = link, rollInfos = {
      { playerName = "Dd", playerClass = "WARRIOR", state = 0, roll = 90, isWinner = true },
      { playerName = "Cc", playerClass = "WARRIOR", state = 0, roll = 70 },
      { playerName = "Bb", playerClass = "WARRIOR", state = 0, roll = 40 } }, winner = { playerName = "Dd" } } }
    mock.fire("LOOT_HISTORY_UPDATE_DROP", 3007, 7)
    mock.run(2)
    local asked
    for _, c in ipairs(mock.chat) do if c.msg:find("please trade it to Cc") then asked = true end end
    if not asked then mock.err("roll-off", "no trade line to the higher roller (Cc)") end
    for _ = 1, 4 do table.remove(mock.raid) end
    FT.Here.test = nil
    FT.S.raidMode = nil
    mock.inRaid = false
  end)
end)
check("v12 roll-off window", GHCLabsLoot)
-- the one who kept it owes a trade: on the fix line, out of every purple, until they trade it
do
  local rows = FT.Now.Rows()
  local owes
  for _, r in ipairs(rows) do if tostring(r.text):find("Dd still has") then owes = true end end
  if not owes then mock.err("owes", "the fix line doesn't say Dd owes a trade") end
  if not FT.Factors.Owes("Dd") then mock.err("owes", "Dd isn't marked as owing a trade") end
  FT.Auto.Traded("Dd", 55501, "Cc")
  if FT.Factors.Owes("Dd") then mock.err("owes", "trading it didn't clear what Dd owed") end
end
-- why it wasn't you: each raider in the running gets their own result, privately
step("v14: explanations", function()
  local me = D.me or UnitName("player")
  local P = function(u, b, w, p, a, r) return { upgrade = u, bis = b, wait = w, parse = p, att = a, prep = r } end
  local e = { id = 55501, link = "[Test Breastplate]", who = "Bb", rank = {
    { who = "Bb", total = 70, points = P(21, 15, 15, 6, 8, 5) },
    { who = me, total = 60, points = P(24, 7.5, 5, 6, 10, 7.5) },
    { who = "Cc", excluded = "won an epic tonight" } } }
  local sent0 = #mock.sent
  FT.Calls.SendExplain(e)
  mock.run(3)
  local x, words = FT.Calls.MyExplain(55501)
  if not (words and words.line:find("You were #2") and words.line:find("Bb had waited longer")) then
    mock.err("explain", "the loser's line is wrong: " .. tostring(words and words.line)) end
  local toBb, toCc
  for i = sent0 + 1, #mock.sent do
    local m = mock.sent[i]
    if m.text:find("^XB\t") and m.target == "Bb" then toBb = true end
    if m.text:find("^XB\t") and m.target == "Cc" and m.text:find("won an epic tonight") then toCc = true end
  end
  if not toBb then mock.err("explain", "the winner wasn't told privately") end
  if not toCc then mock.err("explain", "Cc wasn't told why they were out") end
  local won = FT.Calls.ExplainText({ id = 1, winner = me, winTotal = 70, myTotal = 70, myPoints = P(21, 15, 15, 6, 8, 5), winPoints = P(21, 15, 15, 6, 8, 5) })
  if not won.line:find("You got it. Grats") then mock.err("explain", "the winner's line is wrong: " .. won.line) end
  local roll = FT.Calls.ExplainText({ id = 1, winner = me .. "+Bb", winTotal = 70, myTotal = 68, myPoints = P(1, 1, 1, 1, 1, 1), winPoints = P(1, 1, 1, 1, 1, 1) })
  if not roll.line:find("you and Bb roll Need") then mock.err("explain", "the roll-off line is wrong: " .. roll.line) end
end)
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
step("v12: people as a raider", function() role("raider"); FT.FEATURES.officerForAll = false; FT.Show("people") end)
do
  local f, shown = FT.Pages.people.list, true
  while f do if not f:IsShown() then shown = false end f = f:GetParent() end
  if shown then mock.err("officers", "a raider reached People") end
  FT.FEATURES.officerForAll = true
end
-- Me: your spot, what changed, the next raid, what to bring
step("v12: me", function()
  role("raider")
  FT.Team.Sync(true)
  local m = FT.Factors.Mine(D.me)
  FT.db.spot = { day = "2000-01-01", place = m.total - 2, role = "points" }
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
  if not t:find("Up 2 points since") then mock.err("me", "Me didn't say you're up 2: " .. t) end
  for i, w in ipairs({ "Waiting", "Attendance", "Prep", "Gear" }) do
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
  for _, m2 in ipairs(mock.sent) do if m2.text:find("^H\t") and m2.text:find("\t[%d%.]+$") then sent = true end end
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
  if (P.place.big:GetText() or "") ~= (math.floor(100 * m.total / m.max + 0.5) .. "%") then mock.err("me", "the meter isn't your points out of 55: " .. tostring(P.place.big:GetText())) end
  if not P.place.meter:IsShown() then mock.err("me", "no meter toward your next epic") end
  if m.max ~= 55 then mock.err("me", "the points before the item should be out of 55, not " .. m.max) end
  if (P.place.of:GetText() or ""):find(" line") then mock.err("me", "Me still talks about a line") end
  if not P.bring.big:GetText() or P.bring.big:GetText() == "" then mock.err("me", "Bring says nothing") end
  if (P.bring.hit:GetText() or ""):find("Hit") then mock.err("me", "Bring still shows hit (it's on Talents now)") end
end
step("v18: home in a launch week", function()
  FT.Factors.weekOverride = 1
  FT.Show("home")
  -- (Update 11) all five parts, every week: Gear is the fourth row
  local r = FT.Pages.home.place.rows[4]
  if not (r:IsShown() and (r.name:GetText() or "") == "Gear") then mock.err("launch", "Home has no Gear row in week 1: " .. tostring(r.name:GetText())) end
end)
check("v18 home launch week", GHCLabsFrame)
step("v18: home after", function()
  FT.Factors.weekOverride = 99
  FT.Show("home")
  if (FT.Pages.home.place.rows[1].name:GetText() or "") ~= "Waiting" then mock.err("launch", "Home's first row isn't Waiting after launch") end
end)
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
  local want = { upgrade = "30", bis = "15", wait = "30", att = "10", prep = "10", geared = "5" }
  for _, r in ipairs(R.partRows) do if r.key == "parse" then mock.err("rules", "Parses still has a card") end end
  for _, r in ipairs(R.partRows) do if not (r.pts:GetText() or ""):find(want[r.key], 1, true) then mock.err("rules", r.key .. " doesn't show its weight: " .. tostring(r.pts:GetText())) end end
  for _, r in ipairs(R.partRows) do
    if Words(r.words) > 40 then mock.err("rules", "a part's card is too long: " .. r.words) end
    if r.key ~= "upgrade" and r.key ~= "bis" and not (r.you:GetText() or ""):find("You") then mock.err("rules", r.key .. "'s card doesn't say where you stand") end
  end
  for _, r in ipairs(R.ruleRows) do if Words(r.words) > 20 then mock.err("rules", "a rule is too long: " .. r.words) end end
  -- (v1.11) three worked examples, one at a time; each ends in the call, the third in a roll-off
  if not (R.exFoot:GetText() or ""):find("gets it") then mock.err("rules", "the first example doesn't end in the call: " .. tostring(R.exFoot:GetText())) end
  if not (R.lead:GetText() or ""):find("not AI") then mock.err("rules", "How it works doesn't say it's fixed math, not AI") end
  for i = 1, #FT.RulesText.EXAMPLES do
    local ex = FT.RulesText.Example(i)
    if i == 2 and not ex.close then mock.err("rules", "example 2 (2nd vs 1st BiS) should be too close to call") end
    if i ~= 2 and ex.close then mock.err("rules", "example " .. i .. " should have a clear winner") end
  end
  if FT.RulesText.Example(1).rows[1].who ~= "Brakka" then mock.err("rules", "example 1: the veteran should win") end
  local e2 = FT.RulesText.Example(2)
  if e2.rows[1].total - e2.rows[2].total > 0.5 then mock.err("rules", "example 2: 2nd BiS should cost under half a point") end
  if FT.RulesText.Example(3).rows[1].who ~= "Shivv" then mock.err("rules", "example 3: BiS and attendance should win") end
  local dtxt = FT.RulesText.Discord()
  for _, k in ipairs({ "Upgrade, up to 30", "Waiting, up to 30", "Gear and enchants, up to 5", "not AI" }) do if not dtxt:find(k, 1, true) then mock.err("rules", "the Discord rules miss: " .. k) end end
  check("rules with the six parts", GHCLabsFrame)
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

-- the old lines, parked: Me shows your spot again, the Raid tab its lines
step("v14: lines parked", function() parked({ "lines" }, function()
  FT.Show("home")
  local P = FT.Pages.home
  if FT.Lab.Place(D.me) > 0 and not (P.place.big:GetText() or ""):find("#") then mock.err("lines", "with lines on, Me doesn't show a spot") end
  FT.Show("raiders"); pick(FT.Pages.raiders.seg, "lists")
  if not FT.Pages.raiders.cols:IsShown() then mock.err("lines", "with lines on, the Raid tab doesn't show them") end
end) end)
step("v14: lines off", function()
  FT.Show("raiders")
  if FT.Pages.raiders.cols:IsShown() then mock.err("lines", "lines parked, but the Raid tab still shows them") end
  if FT.Pages.raiders.seg:IsShown() then mock.err("lines", "lines parked, but the Raid tab still has its switch") end
end)
check("raid tab, lines parked", GHCLabsFrame)
-- clicks: the common things are 2 clicks or fewer from opening the window (the tab, then the button in it)
do
  local function Clicks(page)
    for ti, tab in ipairs(FT.LAYOUT.tabs) do
      if tab == page then return ti == 1 and 0 or 1 end
      for si, sub in ipairs(FT.LAYOUT.hosts[tab] or {}) do
        if sub[1] == page then return (ti == 1 and 0 or 1) + (si == 1 and 0 or 1) end
      end
    end
    if page == "lists" then return 1 end
    if page == "roster" then return 2 end
    return 99
  end
  local TASKS = {
    { "where I stand", "home", 0 }, { "what to bring", "home", 0 }, { "my BiS", "bis", 1 },
    { "my loot calls", "mine", 1 }, { "who got what", "history", 2 }, { "the rules", "rules", 2 },
    { "the lines", "lists", 1 }, { "my group", "roster", 2 },
    { "set the roster (officers)", "oroster", 1 }, { "make an officer (officers)", "people", 2 },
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
  local sr0 = FT.FEATURES.softres
  FT.FEATURES.softres = false
  if FT.SoftRes.Any(12590) then mock.err("switches", "soft reserves off, but an item has one") end
  FT.FEATURES.softres = sr0
  FT.FEATURES.mats = false
  if FT.Mats.Is(12345) then mock.err("switches", "mats off, but a mat is tracked") end
  FT.FEATURES.mats = true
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
  if not (P.place.why:GetText() or ""):find("Up 4 points since") then mock.err("full", "Me doesn't say you moved up: " .. tostring(P.place.why:GetText())) end
  local shown = 0
  for _, r in ipairs(P.last.rows) do if r:IsShown() then shown = shown + 1 end end
  if shown < 3 then mock.err("full", "the last raid card shows " .. shown .. " drops") end
  if not (P.bring.big:GetText() or ""):find("missing") then mock.err("full", "Bring doesn't say what's missing: " .. tostring(P.bring.big:GetText())) end
end
for _, key in ipairs({ "mine", "bring", "bis", "tonight", "history", "rules", "lists", "roster", "board", "oroster", "people", "bank", "advisor" }) do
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
  if not (sub:find("got it") or sub:find("out") or sub:find("Roll%-off")) then mock.err("mine", "a call doesn't say how it went: " .. sub) end
  local ch = M.Chances()
  if #ch == 0 then mock.err("mine", "no purples you could want") end
  if not (M.chanceRows[1].sub:GetText() or ""):find("#%d of %d") and not (M.chanceRows[1].sub:GetText() or ""):find("Out") then mock.err("mine", "test mode doesn't say where you'd stand: " .. tostring(M.chanceRows[1].sub:GetText())) end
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
-- the Why: click it, every candidate with their numbers, one sentence on top
step("v13: why", function()
  FT.Test.Play("gold"); mock.run(1)
  -- (5.3) a test drop comes as a stand-in roll frame with the answer on its edge: clicking that opens the window
  local e = FT.LootWin.list[#FT.LootWin.list]
  local opened = false
  for _, f in pairs(FT.RollWing.TestFrames) do
    if f:IsShown() and f.e == e and f.ghcWing then f.ghcWing:GetScript("OnClick")(f.ghcWing); opened = true end
  end
  if not opened then mock.err("test roll", "a test drop has no stand-in roll frame with the answer on it") end
  -- (5.6) made from Forever's own roll frame (the modern loot toast), with Need / Pass / Greed where the game puts them
  local tf = GHCLabsTestRoll1
  if not (tf and tf.forever and tf.rolls and tf.rolls.need and tf.rolls.greed and tf.rolls.pass) then mock.err("test roll", "the stand-in isn't Forever's roll frame") end
  for _, b in ipairs(GHCLabsLoot.btns) do if b:IsShown() and b.label:GetText() == "Why?" then b.onClick(b) break end end
end)
check("v13 why", GHCLabsLoot)
check("u53 test roll frame", GHCLabsTestRoll1)
-- (5.7) the stand-in can't be drawn (as in 5.6 in game): the full window shows instead, and chat says why
step("u57: a test drop always shows something", function()
  local st = FT.RollWing.ShowTest
  FT.RollWing.ShowTest = function() error("Interface/AddOns/x.lua:1: made-up failure") end
  local printed = #mock.prints
  FT.Test.Play("gold"); mock.run(1)
  FT.RollWing.ShowTest = st
  local e = FT.LootWin.list[#FT.LootWin.list]
  if not (GHCLabsLoot and GHCLabsLoot:IsShown() and FT.LootWin.Shown() == e) then mock.err("test roll", "a stand-in that failed left nothing on screen") end
  local said = false
  for i = printed + 1, #mock.prints do if mock.prints[i]:find("couldn't draw") and mock.prints[i]:find("made%-up failure") then said = true end end
  if not said then mock.err("test roll", "chat didn't say what couldn't be drawn") end
  -- leave nothing behind for the screens checked later (its call, its drop, its window)
  for i = #FT.Calls.list, 1, -1 do if FT.Calls.list[i].id == e.id then table.remove(FT.Calls.list, i) end end
  local drops = FT.Loot.Drops()
  for i = #drops, 1, -1 do if drops[i].itemID == e.id and drops[i].test then table.remove(drops, i) end end
  FT.LootWin.Remove(e)
  FT.Fire("FT_CALLS_CHANGED"); FT.Fire("FT_LOOT_CHANGED")
end)

do
  local w = GHCLabsLoot
  if not (w.whyBox and w.whyBox:IsShown()) then mock.err("why", "Why didn't open")
  else
    local rows = 0
    for _, r in ipairs(w.whyRows or {}) do if r.name:IsShown() then rows = rows + 1 end end
    if rows < 3 then mock.err("why", "the Why shows " .. rows .. " candidates") end
    local t = w.whySum:GetText() or ""
    -- (v1.11) who beat whom, by how much, and the biggest difference
    if not (t:find(" beat ") and t:find("Biggest difference") or t:find("rolled off") or t:find("Nobody") or t:find("only one")) then mock.err("why", "the Why's sentence says nothing: " .. t) end
    if not w.whyCopy:IsShown() then mock.err("why", "no Copy for Discord on the Why") end
    local txt = FT.Why.Discord((FT.LootWin.Shown()))
    if not (txt:find("```") and txt:find(" = ") and txt:find("not AI")) then mock.err("why", "the Discord copy of the Why is wrong: " .. txt:sub(1, 200)) end
    if not (w.whyRows[1].detail:GetText() or ""):find("Upgrade") then mock.err("why", "a candidate's grades are missing: " .. tostring(w.whyRows[1].detail:GetText())) end
    local shown = 0
    for _, seg in pairs(w.whyRows[1].segs) do if seg:IsShown() then shown = shown + 1 end end
    if shown < 3 then mock.err("why", "the winner's bar has " .. shown .. " parts") end
    -- (Update 4.1) one line each, the top three; Everyone shows the rest; the numbers on hover
    if w.whyRows[1].detail:IsShown() then mock.err("why", "the points line should be on hover, not on the panel") end
    local n = w.whyCount or 0
    if rows ~= math.min(3, n) then mock.err("why", "the Why should show the top three, not " .. rows) end
    if n > 3 then
      if not w.whyAllBtn:IsShown() then mock.err("why", "no Everyone button with " .. n .. " in line") end
      w.whyAllBtn.onClick(w.whyAllBtn)
      local all = 0
      for _, r in ipairs(w.whyRows) do if r.name:IsShown() then all = all + 1 end end
      if all ~= n then mock.err("why", "Everyone shows " .. all .. " of " .. n) end
      w.whyAllBtn.onClick(w.whyAllBtn)
    end
    w.whyRows[1].hit:GetScript("OnEnter")(w.whyRows[1].hit)
    w.whyRows[1].hit:GetScript("OnLeave")(w.whyRows[1].hit)
  end
end
step("v13: why shut", function() FT.LootWindow.Draw(); for _, b in ipairs(GHCLabsLoot.btns) do if b:IsShown() and b.label:GetText() == "Hide why" then b.onClick(b) break end end end)
if GHCLabsLoot.whyBox:IsShown() then mock.err("why", "Hide why didn't close it") end
-- a roll-off's Why says so
do
  local id = 12590
  FT.Advisor.testRoll = true
  local ex = FT.Advisor.Explain(id)
  FT.Advisor.testRoll = nil
  if not ex.summary:find("roll off") then mock.err("why", "a roll-off's Why doesn't say they roll off: " .. ex.summary) end
  local rolls = 0
  for _, r in ipairs(ex.rows) do if r.status == "Roll-off" then rolls = rolls + 1 end end
  if rolls ~= 2 then mock.err("why", "a roll-off shows " .. rolls .. " rolling, not 2") end
end
-- (v1.11) raiders see the same Why once the call is out (Jay: nobody left answerless)
step("v13: why as a raider", function() FT.Test.SetView("raider"); FT.Test.Play("gold"); mock.run(1); FT.LootWindow.Draw() end)
check("v13 raider window", GHCLabsLoot)
do
  local e = FT.LootWin.Shown()
  local decided = e and FT.LootWindow.Decided(e)
  local btn
  for _, b in ipairs(GHCLabsLoot.btns) do if b:IsShown() and (b.label:GetText() == "Why?" or b.label:GetText() == "Hide why") then btn = b end end
  if decided and not btn then mock.err("why", "a raider has no Why after the call") end
  if not decided and btn then mock.err("why", "a raider sees Why before the call is out") end
  if btn and btn.label:GetText() == "Why?" then btn.onClick(btn) end
end
if FT.LootWindow.Decided(FT.LootWin.Shown()) then
  check("v13 raider why", GHCLabsLoot)
  local rows = 0
  for _, r in ipairs(GHCLabsLoot.whyRows or {}) do if r.name:IsShown() then rows = rows + 1 end end
  if rows < 2 then mock.err("why", "the raider's Why shows " .. rows .. " candidates") end
end
step("v13: raider why shut", function() GHCLabsLoot.whyOpen = false; FT.LootWindow.Draw() end)
step("v13: test off", function() FT.Test.SetView("officer"); FT.Test.Stop(); mock.run(1) end)
if #FT.Loot.AllDrops() ~= drops0 then mock.err("full", "the made-up drops stayed after End test (" .. #FT.Loot.AllDrops() .. " vs " .. drops0 .. ")") end

step("v12: officer again", function() role("officer") end)

-- v1.0: the loot window, Now, the roster, raid mats, the bank, classes, gold moves as single steps, the test mode
step("v1: officer", function() role("officer"); mock.run(2) end)
-- classes (parked: the advisor reads the item): pre-ticked from the BiS lists, and only those classes are candidates
parked({ "stars", "classTags" }, function()
  local any
  for id in pairs(D.items) do if FT.Classes.Suggest(id, "phys") then any = true break end end
  if not any then mock.err("classes", "no item got suggested classes") end
  local id = 18832
  FT.Share.SetStar(id, "GOLD", "phys", "WARRIOR")
  FT.Team.Dirty(); FT.Team.Sync(true)
  for _, r in ipairs(FT.Advisor.Rank(id)) do
    local p = D.players[r.who]
    if p and p.class and p.class ~= "WARRIOR" and not r.excluded then mock.err("classes", r.who .. " (" .. p.class .. ") is a candidate for a warriors-only item") end
  end
  local sent0 = #mock.sent
  -- (v1.10) messages go at the game's pace (10, then 1 a second): wait for the queue to empty
  mock.run(3)
  for _ = 1, 120 do if FT.Comm.Queued() == 0 then break end mock.run(1) end
  local t
  -- (v1.10) a long one goes in parts ("~"): put them back together first
  local joined = ""
  for i = sent0 + 1, #mock.sent do
    local x = mock.sent[i].text
    if x:find("^~\t") then joined = joined .. (x:match("^~\t[^\t]*\t[^\t]*\t[^\t]*\t(.*)$") or "") else joined = joined .. "\n" .. x end
  end
  for line in (joined .. "\n"):gmatch("([^\n]*)\n") do if line:find("^T\t") and line:find("WARRIOR") then t = true end end
  if not t and joined:find("T\t%d+\t18832\tGOLD\tphys\tWARRIOR") then t = true end
  if not t then
    local kinds = {}
    for i = sent0 + 1, #mock.sent do kinds[#kinds + 1] = mock.sent[i].text:sub(1, 12) end
    mock.err("classes", "the classes didn't go out with the star (officer " .. tostring(FT.Officers.IsMe()) .. ", me " .. tostring(FT.Me()) .. ", queued " .. FT.Comm.Queued() .. ", sent: " .. table.concat(kinds, " | ") .. ")")
  end
end)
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
-- a gold move as one step: another group's whole list doesn't undo it
step("v1: gold move", function()
  local list = FT.Team.LiveList("phys")
  local who = list[1]
  if not who or #list < 2 then return end
  FT.Team.Bottom(who, "phys")
  local l = FT.Team.LiveList("phys")
  if l[#l] ~= who then mock.err("ops", who .. " didn't go to the bottom") end
  -- another officer's list from just before, without the move
  local old = {}
  for i, n in ipairs(list) do old[i] = n end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", table.concat({ "L", tostring(mock.now + 5), "phys", "1", "1", table.concat(old, ",") }, "\t"), "GUILD", "Sarge-Doomhowl")
  local l2 = FT.Team.LiveList("phys")
  if l2[#l2] ~= who then mock.err("ops", "another officer's list undid " .. who .. "'s gold move") end
end)
-- the loot window: officer view, approve, a raider's view
step("v1: loot window", function()
  FT.LootWin.Clear()
  FT.Calls.Open(18832, nil, true, { close = true })
  FT.LootWin.Add(18832, nil, { practice = true, ends = mock.now + 60 })
end)
check("loot window officer", GHCLabsLoot)
if not (GHCLabsLoot and GHCLabsLoot:IsShown()) then mock.err("loot window", "it didn't show for a starred drop") end
step("v1: loot window approve", function()
  -- Change, then the advisor's own pick (the first in the menu) is an approve
  for _, b in ipairs(GHCLabsLoot.btns) do if b:IsShown() and b.label:GetText() == "Change" then b.onClick(b) break end end
  if GHCLabsPick and GHCLabsPick:IsShown() then GHCLabsPick.btns[1].onClick(GHCLabsPick.btns[1]) end
  local e = FT.Calls.Find(18832)
  if e and e.status ~= "called" then mock.err("loot window", "Change didn't make the call") end
end)
check("loot window called", GHCLabsLoot)
step("v1: loot window stack", function()
  FT.LootWin.Add(19019, nil, { practice = true, ends = mock.now + 60 })
  FT.LootWin.Add(18813, nil, { practice = true, ends = mock.now + 60 })
  FT.LootWin.Step(-1)
end)
check("loot window stacked", GHCLabsLoot)
step("v1: loot window raider", function() role("raider"); FT.LootWindow.Draw() end)
check("loot window raider", GHCLabsLoot)
step("v1: loot window goes", function() mock.run(70) end)
if GHCLabsLoot and GHCLabsLoot:IsShown() then mock.err("loot window", "it didn't go when the roll ended") end
-- (v1.9) Need / Greed / Pass on the window, who's #1 in a group, and whose window it is
local inRaid0 = IsInRaid
step("v19: loot window in a group", function()
  FT.S.lootFull = true  -- (Update 5) these test our full window on a roll
  role("raider")
  FT.LootWin.Clear()
  -- a fresh drop of it: no earlier call
  if FT.Auto and FT.Auto.decided then FT.Auto.decided[18832] = nil end
  for i = #FT.Calls.list, 1, -1 do if FT.Calls.list[i].id == 18832 then table.remove(FT.Calls.list, i) end end
  IsInRaid = function() return false end
  mock.rolls[501] = { link = "|cnIQ4:|Hitem:18832::::::::60:::::|h[Brutality Blade]|h|r" }
  mock.fire("START_LOOT_ROLL", 501, 180000)
  if not FT.LootWin.Shown() then FT.LootWin.Add(18832, mock.rolls[501].link, { rollID = 501, ends = mock.now + 180, practice = true }) end
  FT.LootWindow.Draw()
  local w = GHCLabsLoot
  if (w.brand:GetText() or "") ~= "GHCLabs" then mock.err("loot window", "no GHCLabs on the window") end
  if not w.rolls[1]:IsShown() then mock.err("loot window", "no Need / Greed / Pass") end
  local e = FT.LootWin.Shown()
  local v = FT.LootWin.RaiderView(e)
  if v.state ~= "party" or not (v.top and v.top[1]) then mock.err("loot window", "in a group it doesn't say who's #1 (" .. tostring(v.state) .. ")") end
  if not (w.label:GetText() or ""):find("#1") then mock.err("loot window", "the window doesn't show #1: " .. tostring(w.label:GetText())) end
end)
check("loot window group", GHCLabsLoot)
step("v19: roll from the window", function()
  GHCLabsLoot.rolls[1].onClick(GHCLabsLoot.rolls[1])
  if mock.myRolls[501] ~= 1 then mock.err("loot window", "Need on the window didn't roll Need: " .. tostring(mock.myRolls[501])) end
  FT.LootWindow.Draw()
  if GHCLabsLoot.rolls[1]:IsShown() then mock.err("loot window", "the roll buttons stayed after rolling") end
  if not ((GHCLabsLoot.rolledLine:GetText() or "") .. (GHCLabsLoot.sub and GHCLabsLoot.sub:GetText() or "")):find("Need") then mock.err("loot window", "it doesn't say what you rolled") end
  IsInRaid = inRaid0
end)
check("loot window rolled", GHCLabsLoot)
-- v1.10: the game ignores the roll (Forever could block it): after 3 s a chat line, and the buttons come back
step("v110: roll the game ignores", function()
  local base = RollOnLoot
  RollOnLoot = function() end
  FT.LootWin.Clear()
  mock.rolls[503] = { link = "|cnIQ4:|Hitem:18832::::::::60:::::|h[Brutality Blade]|h|r" }
  local e = FT.LootWin.Add(18832, mock.rolls[503].link, { rollID = 503, ends = mock.now + 180 })
  FT.LootWindow.Draw()
  local printed = #mock.prints
  GHCLabsLoot.rolls[2].onClick(GHCLabsLoot.rolls[2])
  mock.run(4, 0.5)
  FT.LootWindow.Draw()
  local said = false
  for i = printed + 1, #mock.prints do if mock.prints[i]:find("didn't take that roll") then said = true end end
  if not said then mock.err("loot window", "no chat line when the game ignored the roll") end
  if not GHCLabsLoot.rolls[2]:IsShown() then mock.err("loot window", "the roll buttons didn't come back after the game ignored the roll") end
  -- and a roll the game takes says nothing
  RollOnLoot = base
  printed = #mock.prints
  GHCLabsLoot.rolls[2].onClick(GHCLabsLoot.rolls[2])
  mock.run(4, 0.5)
  for i = printed + 1, #mock.prints do if mock.prints[i]:find("didn't take that roll") then mock.err("loot window", "said the game didn't take a roll it took") end end
  IsInRaid = inRaid0
end)
step("v19: officer roll row", function()
  role("officer")
  IsInRaid = inRaid0
  FT.LootWin.Clear()
  FT.Calls.Open(19019, nil, true, { close = true })
  mock.rolls[502] = { link = "|cnIQ4:|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r" }
  FT.LootWin.Add(19019, mock.rolls[502].link, { rollID = 502, practice = true, ends = mock.now + 180 })
  FT.LootWindow.Draw()
  if not GHCLabsLoot.rolls[3]:IsShown() then mock.err("loot window", "officers have no Need / Greed / Pass") end
end)
check("loot window officer rolls", GHCLabsLoot)
step("v19: clear", function() FT.LootWin.Clear() end)
-- (v1.9) the recorder: a red REC while it's on, loud lines, /ghc rec works too, saves with a reload
-- v1.10: it records by itself in a group in a dungeon or a raid group (until Dec 17), pauses after, never solo
step("v110: auto record", function()
  local inRaid, inGroup, inst = IsInRaid, IsInGroup, GetInstanceInfo
  local R = FT.Rec
  if R.On() then R.Stop(true) end
  FT.db.rec.autoNever = nil
  R.skipAuto = nil
  local function Where(group, raid, kind)
    IsInGroup = function() return group end
    IsInRaid = function() return raid end
    GetInstanceInfo = function() return kind == "none" and "Kalimdor" or "Blackmaw Hold", kind, 1, "Normal", 5 end
    mock.fire("PLAYER_ENTERING_WORLD", false, false)
    mock.run(4, 0.5)
  end
  Where(false, false, "party")
  if R.On() then mock.err("auto record", "it recorded someone solo in a dungeon") end
  Where(true, false, "none")
  if R.On() then mock.err("auto record", "it recorded a party out in the world") end
  local printed = #mock.prints
  Where(true, false, "party")
  if not (R.On() and FT.db.rec.auto) then mock.err("auto record", "a group in a dungeon wasn't recorded") end
  for i = printed + 1, #mock.prints do if mock.prints[i]:find("RECORDING") then mock.err("auto record", "the automatic start shouted") end end
  Where(false, false, "none")
  if R.On() then mock.err("auto record", "it didn't pause after the dungeon") end
  -- (Update 19) a raid group in town isn't recorded; in the raid it is
  Where(true, true, "none")
  if R.On() then mock.err("auto record", "a raid group out in town was recorded") end
  Where(true, true, "raid")
  if not R.On() then mock.err("auto record", "a raid group in the raid wasn't recorded") end
  -- stopped by hand: not again until the group is over
  SlashCmdList["GHCLABS"]("record")
  mock.fire("GROUP_ROSTER_UPDATE")
  mock.run(4, 0.5)
  if R.On() then mock.err("auto record", "it started again right after being stopped by hand") end
  Where(false, false, "none")
  Where(true, false, "party")
  if not R.On() then mock.err("auto record", "it didn't start in the next dungeon") end
  -- never: off for good
  SlashCmdList["GHCLABS"]("record never")
  Where(false, false, "none")
  Where(true, true, "raid")
  if R.On() then mock.err("auto record", "it recorded after /ghc record never") end
  -- after Dec 17: not by itself
  FT.db.rec.autoNever = nil
  local now = mock.now
  mock.now = R.AUTO_UNTIL + 10
  Where(false, false, "none")
  Where(true, true, "raid")
  if R.On() then mock.err("auto record", "it recorded by itself after the launch weeks") end
  -- (Update 19) back to now, with the timers booked during the jump (a stranded send-queue tick stopped all sending)
  local jump = mock.now - now
  for _, t in ipairs(mock.timers) do if t.at > now + jump / 2 then t.at = t.at - jump end end
  -- (Update 19) three days after the test: an automatic recording is cleared at login; a hand-made one stays
  mock.now = R.CLEAR_AFTER + 10
  FT.db.rec.list = { { e = "START", x = { auto = true } }, { e = "X" } }
  FT.db.rec.on, FT.db.rec.toSend = false, nil
  R.ClearOld()
  if #FT.db.rec.list ~= 0 then mock.err("auto record", "an old automatic recording wasn't cleared") end
  FT.db.rec.list = { { e = "START", x = {} }, { e = "X" } }
  R.ClearOld()
  if #FT.db.rec.list ~= 2 then mock.err("auto record", "a hand-made recording was cleared") end
  -- full: the oldest 500 go at once
  FT.db.rec.on = true
  FT.db.rec.list = {}
  for i = 1, 6000 do FT.db.rec.list[i] = { e = "X", i = i } end
  R.Note("TEST")
  if #FT.db.rec.list ~= 5501 or FT.db.rec.list[1].i ~= 501 then mock.err("auto record", "a full recording didn't trim its oldest 500: " .. #FT.db.rec.list) end
  FT.db.rec.on, FT.db.rec.list = false, {}
  mock.now = now
  if R.On() then R.Stop(true) end
  FT.db.rec.autoNever = true
  IsInRaid, IsInGroup, GetInstanceInfo = inRaid, inGroup, inst
end)
step("v19: record", function()
  local before = #mock.prints
  SlashCmdList["GHCLABS"]("rec")
  if not FT.Rec.On() then mock.err("recorder", "/ghc rec didn't start it") end
  local said
  for i = before + 1, #mock.prints do if mock.prints[i]:find("RECORDING") then said = true end end
  if not said then mock.err("recorder", "no loud line when it starts") end
  if not (GHCLabsMinimapButton and GHCLabsMinimapButton.rec and GHCLabsMinimapButton.rec:IsShown()) then mock.err("recorder", "no REC on the minimap button") end
  mock.rolls[503] = { link = "|cnIQ4:|Hitem:18832::::::::60:::::|h[Brutality Blade]|h|r" }
  FT.LootWin.Add(18832, mock.rolls[503].link, { rollID = 503, practice = true, ends = mock.now + 180 })
  FT.LootWindow.Draw()
  if not (GHCLabsLoot.brand:GetText() or ""):find("REC") then mock.err("recorder", "no REC on the loot window") end
end)
check("loot window recording", GHCLabsLoot)
step("u5: full window off again", function() FT.S.lootFull = nil end)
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
-- the roster: per raid, suggest, move someone, a raid role, everyone sees it
step("v1: roster", function() FT.Show("oroster") end)
check("roster", GHCLabsFrame)
step("v1: roster suggest", function() FT.Pages.oroster.view.suggest.onClick(FT.Pages.oroster.view.suggest) end)
check("roster suggested", GHCLabsFrame)
-- every spec in a slot shows whole: its full name if it fits, else its short one (no "...")
step("roster: specs fit their slots", function()
  local f = FT.Pages.oroster.view
  local realName = FT.Team.SpecName
  local was = FT.RaidRoster.Key()
  for _, long in ipairs({ false, true }) do
    if long then FT.Team.SpecName = function(slug) local n = realName(slug); return n and (n .. " Extra Long Name") end end
    for _, key in ipairs({ "bd", "hyjal" }) do
      pick(f.raid, key)
      local seen = 0
      for _, cell in ipairs(f.cells) do
        if cell:IsShown() then
          for _, b in ipairs(cell.slots) do
            if b:IsShown() and b.name and b.spec:IsShown() then
              seen = seen + 1
              local tw, bw = b.spec.text:GetStringWidth() or 0, b.spec:GetWidth() or 0
              if tw > bw + 0.5 then mock.err("roster", key .. ": " .. tostring(b.spec.text:GetText()) .. " is cut in its slot") end
              if bw > (b:GetWidth() or 0) * 0.5 then mock.err("roster", key .. ": a spec takes over half the slot") end
            end
          end
        end
      end
      if seen == 0 and key == was then mock.err("roster", key .. ": no specs shown to check") end
    end
  end
  FT.Team.SpecName = realName
  pick(f.raid, was)
end)
do
  local r = FT.RaidRoster.Get()
  local n = 0
  for _ in pairs(r and r.g or {}) do n = n + 1 end
  if n == 0 then mock.err("roster", "Suggest groups put nobody anywhere") end
  local sent0 = #mock.sent
  mock.run(3)
  local g
  for i = sent0 + 1, #mock.sent do if mock.sent[i].text:find("^G\t") then g = true end end
  if not g then mock.err("roster", "the roster wasn't shared") end
end
step("v1: roster move", function()
  local f = FT.Pages.oroster.view
  local R = FT.RaidRoster
  pick(f.raid, "bd")
  if not next((R.Get("bd") or {}).g or {}) then R.SetAll(R.Suggest("bd"), "bd") end
  FT.RosterView.Show(f)
  -- click Kragg in his group: he's out; click him in the class list: back in the first open slot
  local btn
  for _, cell in ipairs(f.cells) do for _, b in ipairs(cell.slots) do if b.name == "Kragg" then btn = b end end end
  if not btn then mock.err("roster", "Kragg isn't in a group after Suggest") return end
  btn:GetScript("OnClick")(btn)
  if R.Where("Kragg") ~= nil then mock.err("roster", "clicking Kragg in his group didn't take him out") end
  local pal
  for _, c in ipairs(f.cols) do for _, b in ipairs(c.btns) do if b.name == "Kragg" and b:IsShown() then pal = b end end end
  if not pal then mock.err("roster", "Kragg isn't in the class list once he's out") return end
  pal:GetScript("OnClick")(pal)
  if not R.Where("Kragg") then mock.err("roster", "clicking Kragg in the class list didn't add him") end
  -- drag him onto Raid 1, Group 1, slot 1: whoever was there swaps to his place
  local cells = R.Cells()
  local was = cells[1][1]
  local _, at0 = R.Cells()
  local from = at0["Kragg"]
  FT.RosterView.Drop(f, "Kragg", 1, 1)
  local _, at = R.Cells()
  if at["Kragg"] ~= 11 then mock.err("roster", "dragging Kragg to the first slot didn't put him there") end
  if was and was ~= "Kragg" and at[was] ~= from then mock.err("roster", "whoever was in that slot didn't swap to Kragg's place") end
  -- his spec in this comp
  local s0 = R.SpecIn("Kragg")
  f.cells[1].slots[1].spec:GetScript("OnClick")()
  local s1, picked = R.SpecIn("Kragg")
  if s1 == s0 or not picked then mock.err("roster", "clicking Kragg's spec didn't change it for this comp") end
  -- raid jobs moved to People
  R.SetRole("Kragg", "enchanter", true)
  if not R.Roles("Kragg").enchanter then mock.err("roster", "Kragg isn't the enchanter") end
  -- an older roster (raid numbers only) lays into the groups
  local g = R.Get().g
  local old = {}
  for n, x in pairs(g) do old[n] = x end
  R.SetAll({ Kragg = 1, Shivv = 2, Bloomz = 0 })
  local _, at2 = R.Cells()
  if not (at2.Kragg and at2.Kragg < 30 and at2.Shivv and at2.Shivv > 30) then mock.err("roster", "an older roster didn't lay into Raid 1 and Raid 2") end
  if at2.Bloomz then mock.err("roster", "the bench landed in a group") end
  R.SetAll(old)
end)
-- v1.5: drag and drop (the game doesn't always tell the button the drag ended: the label watches the mouse)
step("v15: drag", function()
  local f = FT.Pages.oroster.view
  local R = FT.RaidRoster
  FT.RosterView.Show(f)
  local from = f.cells[1].slots[2]
  local who = from.name
  local target = f.cells[2].slots[3]
  local was = target.name
  if not who then mock.err("drag", "nobody in Raid 1 Group 1, slot 2") return end
  from:GetScript("OnDragStart")(from)
  local gc, down = GetCursorPosition, IsMouseButtonDown
  GetCursorPosition = function() return -999, -999 end
  IsMouseButtonDown = function() return false end
  target.IsMouseOver = function() return true end
  local lbl
  for _, k in ipairs({ UIParent.__kids or {} }) do end
  -- the label's OnUpdate sees the button up and drops it on the slot under the cursor
  local d
  for _, k in ipairs(UIParent.__kids or {}) do if k.view == f then d = k end end
  if not d then mock.err("drag", "no drag label") else d:GetScript("OnUpdate")(d, 0.02) end
  target.IsMouseOver = nil
  GetCursorPosition, IsMouseButtonDown = gc, down
  local _, at = R.Cells()
  if at[who] ~= 23 then mock.err("drag", who .. " wasn't dropped in Raid 1 Group 2, slot 3 (at " .. tostring(at[who]) .. ")") end
  if was and at[was] ~= 12 then mock.err("drag", tostring(was) .. " didn't swap into the slot " .. who .. " left") end
end)
-- v1.5: the planner's numbers go out and come back (two-digit places, a spec for the comp)
step("v15: roster message", function()
  local R = FT.RaidRoster
  local before = #mock.sent
  R.SetAll({ Kragg = 23, Shivv = 11 }, "hyjal")
  mock.run(3)
  local msg
  for i = before + 1, #mock.sent do if mock.sent[i].text:find("^G\t") then msg = mock.sent[i].text end end
  if not (msg and msg:find("Kragg:23")) then mock.err("roster", "the roster message lost the slot: " .. tostring(msg)) end
  FT.db.shared.rosters.hyjal = nil
  local off
  for _, n in ipairs({ "Shivv", "Kragg", "Mendi", "Brakk", "Hexxa", "Ironhide" }) do if not off and FT.Officers.Is(n) and n ~= D.me then off = n end end
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", table.concat({ "G", tostring(time() + 50), "20", "1", "1", "hyjal", "Kragg:23:arms-warrior,Shivv:11" }, "\t"), "GUILD", (off or "Shivv") .. "-Doomhowl")
  local r = FT.db.shared.rosters.hyjal
  if not (r and r.g.Kragg == 23 and r.specs and r.specs.Kragg == "arms-warrior") then mock.err("roster", "a heard roster lost its slot or spec") end
end)
-- v1.4 comp planner: raid buffs, counts, presets shared with officers
step("v14: comp", function()
  local f = FT.Pages.oroster.view
  pick(f.raid, "bd")
  FT.RosterView.Show(f)
  local t, h, d = FT.RaidRoster.Counts()
  if t + h + d == 0 then mock.err("comp", "the counts are empty") end
  if #FT.RaidRoster.CompOf({}, "bd") ~= #FT.RaidRoster.COMP then mock.err("comp", "the buff list is short") end
  if not (f.buffs:GetText() or ""):find("tanks") then mock.err("comp", "the comp line is missing: " .. tostring(f.buffs:GetText())) end
  if not (f.sideHeads[1]:GetText() or ""):find("BUFFS") then mock.err("comp", "no buffs list at the side") end
  if not (f.sideRows[1].tip and f.sideRows[1].tip[1] == "Power Word: Fortitude") then mock.err("comp", "a buff has no full name to hover") end
  local any
  for _, c in ipairs(f.cells) do if c:IsShown() and (c.brings:GetText() or ""):find("%a") then any = true end end
  if not any then mock.err("comp", "no group says what it brings") end
  local shown = 0
  for _, c in ipairs(f.cells) do if c:IsShown() then shown = shown + 1 end end
  if shown ~= 4 then mock.err("comp", "Barrow Deeps should show four groups (two raids of two), not " .. shown) end
end)
check("roster comp", GHCLabsFrame)
step("v14: preset", function()
  local f = FT.Pages.oroster.view
  f.save.onClick(f.save)
  if not f.nameBox:IsShown() then mock.err("preset", "no name box") end
  f.nameBox:SetText("Week 1")
  local sent0 = #mock.sent
  f.save.onClick(f.save)
  local names = FT.RaidRoster.Presets()
  if names[1] ~= "Week 1" then mock.err("preset", "Week 1 wasn't saved") end
  mock.run(3)
  local ps
  for i = sent0 + 1, #mock.sent do if mock.sent[i].text:find("^PS\t") then ps = true end end
  if not ps then mock.err("preset", "the preset wasn't shared") end
  local before = FT.RaidRoster.Where("Kragg")
  FT.RaidRoster.Clear()
  local gone = FT.RaidRoster.ApplyPreset("Week 1")
  if not gone then mock.err("preset", "Apply did nothing") end
  if FT.RaidRoster.Where("Kragg") ~= before then mock.err("preset", "Apply didn't put Kragg back") end
  FT.RosterView.Show(f)
  if not (f.presets.label:GetText() or ""):find("1") then mock.err("preset", "the menu doesn't count the preset") end
  -- the roster offers Barrow Deeps and Hyjal only, and any other night opens on Barrow Deeps
  for _, b in ipairs(f.raid.buttons or {}) do
    if b.value ~= "bd" and b.value ~= "hyjal" then mock.err("roster", "the roster offers " .. tostring(b.value)) end
  end
  FT.RaidRoster.key = "elsewhere"
  FT.RosterView.Show(f)
  if FT.RaidRoster.Key() ~= "bd" then mock.err("roster", "an unknown night should open the roster on Barrow Deeps") end
  pick(f.raid, "bd")
end)
check("roster preset", GHCLabsFrame)
step("v14: preset delete", function()
  FT.RaidRoster.DeletePreset("Week 1")
  if #FT.RaidRoster.Presets() ~= 0 then mock.err("preset", "Week 1 wasn't deleted") end
  FT.RosterView.Show(FT.Pages.oroster.view)
end)
check("roster no presets", GHCLabsFrame)
for _, k in ipairs({ "hyjal" }) do
  step("v1: roster " .. k, function() pick(FT.Pages.oroster.view.raid, k); FT.Pages.oroster.Show() end)
  check("roster " .. k, GHCLabsFrame)
end
step("v1: soft reserves", function()
  FT.OpenSoftRes()
  GHCLabsSoftRes.edit:SetText("ItemId,Name,Class\n18832,Kragg,Warrior\n18813,Shivv,Rogue\n18832,Bladewyn,Warrior")
  GHCLabsSoftRes.save.onClick(GHCLabsSoftRes.save)
  local n = FT.SoftRes.Names(18832)
  if not (n and #n == 2) then mock.err("softres", "the paste didn't read two reserves on 18832") end
end)
check("soft reserves", GHCLabsFrame)
step("v1: roster raider", function() pick(FT.Pages.oroster.view.raid, "bd"); role("raider"); FT.Show("raiders"); pick(FT.Pages.raiders.seg, "roster") end)
check("roster raider", GHCLabsFrame)
step("v15: lobby", function()
  local f = FT.Pages.raiders.roster
  local _, at = FT.RaidRoster.Cells("bd")
  local t = f.lobbyBig:GetText() or ""
  if at[D.me] and not t:find("You're in") then mock.err("lobby", "you're on the roster and the Raid tab doesn't say where: " .. t) end
  if not at[D.me] and not t:find("not on this roster") and not t:find("No roster") then mock.err("lobby", "the lobby line is wrong: " .. t) end
  if f.palette then mock.err("lobby", "raiders got the class list") end
end)
step("v1: home with a roster", function() FT.Show("home") end)
check("home roster", GHCLabsFrame)
step("v1: officer 3", function() role("officer") end)
-- raid mats: a loot line, where it goes, a trade
step("v1: mats", function()
  mock.inRaid = true
  mock.fire("CHAT_MSG_LOOT", "Kragg receives loot: |cff1eff00|Hitem:17011::::::::60:::::|h[Lava Core]|h|r.")
  mock.inRaid = false
  local held = FT.Mats.Rows("Kragg")
  if #held == 0 then mock.err("mats", "a raid mat wasn't written down") end
  FT.Mats.SetTo(17011, "Sarge")
  FT.Auto.Traded("Kragg", 17011, "Sarge")
  for _, r in ipairs(FT.Mats.Rows("Kragg")) do if r.id == 17011 and r.owed > 0 then mock.err("mats", "the trade didn't mark it given") end end
end)
for _, v in ipairs({ "mats", "bank" }) do
  step("v1: bank " .. v, function() FT.Show("bank"); pick(FT.Pages.bank.seg, v) end)
  check("bank " .. v, GHCLabsFrame)
end
-- the test mode: sealed, every scene, a whole night, everything back
local fakeItem = FT.Item
FT.Item = function(id) local n, q = fakeItem(id); if FT.OLDLOOT.names[id] then q = 4 end return n, q end
local starsBefore, listsBefore = 0, table.concat(FT.Team.LiveList("phys"), ",")
for _ in pairs(FT.db.shared.stars) do starsBefore = starsBefore + 1 end
step("v1: test panel", function() FT.TestPanel.Show() end)
check("test panel", GHCLabsTest)
if not FT.Test.on then mock.err("test", "the test panel didn't start test mode") end
if D.live then mock.err("test", "test mode isn't on the made-up raid") end
local sentTest = #mock.sent
for _, sc in ipairs({ "gold", "three", "silver", "pass", "ready", "boss", "split", "pugs", "fix", "mats" }) do
  step("v1: test " .. sc, function() FT.Test.Play(sc); mock.run(1) end)
  if sc == "gold" or sc == "three" or sc == "split" or sc == "pugs" then check("test window " .. sc, GHCLabsLoot) end
end
step("v1: test approve", function()
  FT.Test.Play("gold")
  for _, b in ipairs(GHCLabsLoot.btns) do if b:IsShown() and b.label:GetText() == "Approve" then b.onClick(b) break end end
end)
check("test approved", GHCLabsLoot)
step("v1: test tour", function() FT.Test.Tour(); mock.run(80) end)
check("test tour end", GHCLabsFrame)
for _, key in ipairs({ "home", "tonight", "oroster", "oraiders", "table", "bank", "profile", "prep", "raiders", "board", "history" }) do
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
  local n = 0
  for _ in pairs(FT.db.shared.stars) do n = n + 1 end
  if FT.Test.on then mock.err("test", "End test didn't end it") end
  if n ~= starsBefore then mock.err("test", "the stars changed: " .. starsBefore .. " before, " .. n .. " after") end
  if table.concat(FT.Team.LiveList("phys"), ",") ~= listsBefore then mock.err("test", "the lists changed") end
  if FT.db.testSnap then mock.err("test", "the saved copy wasn't cleared") end
  if FT.db.softres and FT.db.softres.list and FT.db.softres.list[12590] then mock.err("test", "the test's soft reserves stayed") end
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
  Check("pick an item tonight", 25, function() FT.Show("tonight"); FT.Pages.tonight.Select(272438) end)
  Check("open page: rules", 50, function() FT.Show("rules") end)
  Check("open prep", 50, function() FT.Show("prep") end)
  Check("open the week", 50, function() FT.Show("week") end)
  Check("open Me", 50, function() FT.Show("home") end)
  Check("open Bring", 50, function() FT.Show("bring") end)
  Check("open People", 50, function() FT.Show("people") end)
  Check("open your profile", 50, function() FT.Show("profile") end)
  do
    local t = FT.Pages.profile.card.prepNote:GetText() or ""
    if not t:find("Hit %d+%% of %d+%%") then mock.err("prep", "no hit line on your prep list: " .. t) end
  end
  Check("switch Who's next to gold", 25, function() FT.Show("next"); pick(FT.Pages.next.filter, "gold"); pick(FT.Pages.next.filter, "all") end)
  Check("switch a raid", 25, function() FT.Show("table"); pick(FT.Pages.table.seg, "hyjal") end)
  Check("officer tools off and on", 50, function() FT.SetView("raider"); FT.SetView("officer") end)
  Check("pick a BiS slot", 25, function() FT.Show("bis"); FT.Pages.bis.SelectSlot("chest") end)
  Check("a new drop while History is open", 25, function()
    FT.Show("history"); pick(FT.Pages.history.seg, "loot"); FT.Fire("FT_LOOT_CHANGED")
  end)
  Check("everyone list", 25, function() FT.Show("raiders"); pick(FT.Pages.raiders.seg, "everyone") end)
  Check("pick a BiS spec", 25, function() FT.Show("bis"); local cb = FT.Pages.bis.classBtns[1]; cb:GetScript("OnClick")(cb) end)
  if mock.layout and mock.layout.Live then mock.layout.Live(mock.layout.LIVE_DEFAULT) end
end)
-- v1.7: the loot night pipeline
local function Fresh(id) FT.Auto.decided[id] = nil; FT.Factors.declined[id] = nil; FT.Factors.current = nil; FT.Calls.list = {}; FT.db.owes = {}
  for i = #FT.db.drops, 1, -1 do if FT.db.drops[i].itemID == id then table.remove(FT.db.drops, i) end end
  FT.Loot.dirty = true
end
step("pipeline: a clear pick goes out at once, with the win line", function()
  Recipe({ 3, 4, 2, 50 }, function()
    Fresh(55501)
    local p0 = #mock.prints
    local e = FT.Calls.Open(55501, "[Test Breastplate]", true)
    if not (e and e.status == "called" and e.who == "Dd") then mock.err("pipeline", "a clear pick didn't go out at once: " .. tostring(e and e.status) .. " " .. tostring(e and e.who)) end
    local said
    for i = p0 + 1, #mock.prints do if mock.prints[i]:find("goes to Dd%. Grats") then said = true end end
    if not said then mock.err("pipeline", "no win line (goes to Dd. Grats...)") end
    if e and e.runner ~= "Bb" then mock.err("pipeline", "the runner-up isn't Bb: " .. tostring(e and e.runner)) end
  end)
end)
-- (v1.10) Jay: "it needs to be a roll off ... the add-on should just do it": a close call rolls off at once, and an
-- officer can still change it on the loot window
step("pipeline: a close call rolls off at once, an officer can change it", function()
  Recipe({ 3, 18, 16, -5 }, function()
    Fresh(55501)
    local p0 = #mock.prints
    local e = FT.Calls.Open(55501, "[Test Breastplate]", true)
    if not (e and e.status == "called" and e.roll and e.how == "roll") then
      local t = {}
      for _, r in ipairs(e and e.rank or {}) do t[#t + 1] = r.who .. "=" .. tostring(r.total or r.excluded) end
      mock.err("pipeline", "a close call didn't roll off at once: " .. tostring(e and e.status) .. " " .. tostring(e and e.who) .. " " .. table.concat(t, " ")) return end
    local brief
    for i = p0 + 1, #mock.prints do if mock.prints[i]:find("Roll%-off on") and mock.prints[i]:find("apart") then brief = true end end
    if not brief then mock.err("pipeline", "officers didn't get the roll-off brief (who, scores, how far apart)") end
    FT.Calls.Approve(55501, "Bb")
    if not (e.status == "called" and e.who == "Bb") then mock.err("pipeline", "an officer's pick on a close call didn't stick") end
  end)
end)
-- (v1.10) the edge cases: a winner who doesn't roll, recipes, loot settings, practice in a raid, a reload mid-roll
step("v110: a winner who doesn't roll", function()
  Recipe({ 3, 4, 2, 50 }, function()
    Fresh(55501)
    local e = FT.Calls.Open(55501, "[Test Breastplate]", true)
    if not (e and e.who == "Dd") then mock.err("afk", "setup: Dd should have it, got " .. tostring(e and e.who)) return end
    e.practice = nil
    -- (the raid lead's copy, in a raid)
    local lead0, raid0 = FT.Team.IsLead, IsInRaid
    FT.Team.IsLead = function() return true end
    IsInRaid = function() return true end
    mock.chat = {}
    e.ends = FT.Time() + 58
    FT.Edge.Watch()
    e.ends = FT.Time() + 40
    FT.Edge.Watch(); mock.run(2)
    local nudged
    for _, c in ipairs(mock.chat) do if c.msg:find("Dd, ") and c.msg:find("roll Need") then nudged = true end end
    if not nudged then mock.err("afk", "no nudge with 40 seconds left: " .. tostring(mock.chat[1] and mock.chat[1].msg)) end
    e.ends = FT.Time() + 15
    FT.Edge.Watch(); mock.run(2)
    if e.who ~= "Bb" then mock.err("afk", "with 15 seconds left and no roll, it didn't move to the runner-up Bb: " .. tostring(e.who)) end
    local moved
    for _, c in ipairs(mock.chat) do if c.msg:find("Dd didn't roll") and c.msg:find("goes to Bb instead") then moved = true end end
    if not moved then mock.err("afk", "raid chat wasn't told it moved") end
    -- one who did roll stays
    Fresh(55501)
    local e2 = FT.Calls.Open(55501, "[Test Breastplate]", true)
    e2.practice = nil
    local w2 = e2.who
    FT.Edge.clicked = { ["55501:" .. tostring(w2)] = FT.Time() }
    e2.ends = FT.Time() + 58
    FT.Edge.Watch()
    e2.ends = FT.Time() + 15
    FT.Edge.Watch()
    if e2.who ~= w2 then mock.err("afk", "it moved from " .. tostring(w2) .. " though they rolled Need") end
    -- a call that went out with little time left (the clock ran out on a close one) is never moved
    Fresh(55501)
    local e3 = FT.Calls.Open(55501, "[Test Breastplate]", true)
    e3.practice = nil
    local w3 = e3.who
    e3.ends = FT.Time() + 12
    FT.Edge.Watch()
    if e3.who ~= w3 then mock.err("afk", "a call made with 12 seconds left was moved") end
    FT.Edge.clicked = nil
    FT.Team.IsLead, IsInRaid = lead0, raid0
    Fresh(55501)
  end)
end)
step("v110: recipes, loot settings, practice in a raid", function()
  local inst0, gii0, cgii = GetItemInfoInstant, GetItemInfoInstant, C_Item and C_Item.GetItemInfoInstant
  local function Fake(id) if id == 55777 then return 55777, "Recipe", "Tailoring", "", 134939, 9, 2 end return gii0(id) end
  GetItemInfoInstant = Fake
  if C_Item then C_Item.GetItemInfoInstant = Fake end
  local p0 = #mock.prints
  local c = FT.Calls.Open(55777, "[Pattern: Test Robe]", true)
  local said
  for i = p0 + 1, #mock.prints do if mock.prints[i]:find("is a recipe") and mock.prints[i]:find("profession rolls Need") then said = true end end
  if c or not said then mock.err("recipes", "a recipe wasn't called as 'anyone with the profession rolls Need'") end
  GetItemInfoInstant = gii0
  if C_Item then C_Item.GetItemInfoInstant = cgii end
  local m0 = mock.lootMethod
  mock.lootMethod = "freeforall"
  if not FT.Edge.LootProblem() then mock.err("loot settings", "free for all wasn't flagged") end
  mock.lootMethod = "group"
  if FT.Edge.LootProblem() then mock.err("loot settings", "group loot was flagged") end
  mock.lootMethod = m0
  local test0, ii0 = FT.Test.on, IsInInstance
  FT.Test.on = false
  FT.Practice.on = true
  IsInInstance = function() return true, "raid" end
  FT.Edge.CheckPractice()
  if FT.Practice.on then mock.err("practice", "practice mode stayed on in a raid") end
  IsInInstance, FT.Test.on = ii0, test0
end)
step("v110: a reload mid-roll", function()
  FT.LootWin.Clear()
  local link = "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r"
  mock.rolls[77] = { link = link }
  FT.db.openRolls = { [77] = { link = link, ends = FT.Time() + 50 }, [78] = { link = link, ends = FT.Time() - 5 } }
  local n = FT.Edge.AfterReload()
  if n ~= 1 then mock.err("reload", "rolls brought back after a reload: " .. tostring(n) .. ", not 1") end
  local e = FT.LootWin.Shown()
  if not (e and e.rollID == 77) then mock.err("reload", "the loot window didn't come back for the open roll") end
  if FT.db.openRolls[78] then mock.err("reload", "a finished roll was kept") end
  FT.LootWin.Clear()
  mock.rolls[77] = nil
  FT.db.openRolls = {}
end)
step("pipeline: Not for me picks again", function()
  Recipe({ 3, 4, 2, 50 }, function()
    Fresh(55501)
    FT.db.passes = {}
    local e = FT.Calls.Open(55501, "[Test Breastplate]", true)
    local p0 = #mock.prints
    mock.fire("CHAT_MSG_ADDON", "GHCLabs", "NF\t55501", "RAID", "Dd-Doomhowl")
    if not (e.status == "called" and e.who == "Bb") then mock.err("pipeline", "Not for me from Dd didn't move the call to Bb: " .. tostring(e.who)) end
    local said
    for i = p0 + 1, #mock.prints do if mock.prints[i]:find("Dd said not for me") then said = true end end
    if not said then mock.err("pipeline", "raid chat wasn't told Dd said not for me") end
    local pass = FT.db.passes.Dd and FT.db.passes.Dd[1]
    if not (pass and not pass.small) then mock.err("pipeline", "Not for me on a 50% upgrade didn't count as a pass") end
  end)
end)
step("pipeline: the pick passes and everyone passes: next in line loots it", function()
  Recipe({ 3, 4, 2, 50 }, function()
    Fresh(55501)
    mock.quality[55501] = mock.quality[55501] or 4
    FT.Calls.Open(55501, "[Test Breastplate]", true)
    local p0 = #mock.prints
    local d = FT.Loot.Add({ practice = true, itemID = 55501, link = "[Test Breastplate]", time = time(), kind = "raid", rolls = {}, allPassed = true })
    mock.run(1)
    local said
    for i = p0 + 1, #mock.prints do if mock.prints[i]:find("Dd passed on") and mock.prints[i]:find("Bb, please loot it") then said = true end end
    if not said then mock.err("pipeline", "nobody was told to loot it after Dd passed: " .. tostring(mock.prints[#mock.prints])) end
    if d.deSaid then mock.err("pipeline", "an epic the next in line should loot went to the enchanter") end
    FT.Loot.ClearPractice()
  end)
end)
step("pipeline: small passes keep the wait, second place adds a night", function()
  local kills, passes, bonus = FT.db.kills, FT.db.passes, FT.db.bonus
  local t0 = time() - 3 * 86400
  FT.db.kills = { { time = t0, names = { "Zz" } }, { time = t0 + 86400, names = { "Zz" } }, { time = t0 + 2 * 86400, names = { "Zz" } } }
  FT.Fire("FT_LOOT_CHANGED")
  FT.db.passes = { Zz = { { t = t0 + 86400 + 60, small = true } } }
  FT.db.bonus = {}
  if FT.Factors.Wait("Zz") ~= 3 then mock.err("pipeline", "a small pass reset the wait: " .. FT.Factors.Wait("Zz")) end
  FT.db.passes = { Zz = { { t = t0 + 86400 + 60 } } }
  if FT.Factors.Wait("Zz") ~= 1 then mock.err("pipeline", "a real pass didn't reset the wait: " .. FT.Factors.Wait("Zz")) end
  FT.db.passes = {}
  FT.Calls.Bonus("Zz", 777)
  FT.Calls.Bonus("Zz", 777)
  if FT.Factors.Wait("Zz") ~= 4 then mock.err("pipeline", "second place didn't add exactly one night: " .. FT.Factors.Wait("Zz")) end
  if FT.Calls.RecordPass("Zz", 778, { { who = "Zz", up = 4 } }) ~= true then mock.err("pipeline", "a 4% pass wasn't small") end
  FT.db.kills, FT.db.passes, FT.db.bonus = kills, passes, bonus
  FT.Fire("FT_LOOT_CHANGED")
end)
step("pipeline: no officer in the raid", function()
  local lead, first = FT.Team.Lead, FT.Team.FirstCopy
  FT.Team.Lead = function() return nil end
  FT.Team.FirstCopy = function() return UnitName("player") end
  local inRaid = IsInRaid
  IsInRaid = function() return true end
  mock.quality[55509] = 4
  local v = FT.LootWin.RaiderView({ id = 55509, ends = time() + 30 })
  if mock.inRaid ~= false and v.state ~= "noofficer" then mock.err("pipeline", "with no officer, the window says " .. tostring(v.state)) end
  mock.chat = {}
  FT.db.noOfficerSaid = nil
  FT.Auto.Call(55509, "[Test Epic]", "roll:nooff", time() + 60)
  local said
  for _, c in ipairs(mock.chat) do if c.channel == "RAID" and c.msg:find("no officer") then said = true end end
  if not said then mock.err("pipeline", "raid chat wasn't told there's no officer: star " .. tostring(FT.Lab.StarOf(55509)) .. " raid " .. tostring(IsInRaid()) .. " chat " .. #mock.chat) end
  FT.Team.Lead, FT.Team.FirstCopy = lead, first
  IsInRaid = inRaid
  mock.quality[55509] = nil
end)
step("pipeline: epics score the locked spec", function()
  local unlocked, locked
  for name, p in pairs(D.players) do
    local slug, isLocked = FT.Team.SpecOf(name)
    if slug and p.class then if isLocked then locked = locked or name else unlocked = unlocked or name end end
  end
  if locked and FT.Team.EpicSpec(locked) ~= (FT.Team.SpecOf(locked)) then mock.err("pipeline", "a locked spec wasn't used") end
  if unlocked and FT.Team.EpicSpec(unlocked) ~= FT.PREP.classSpec[D.players[unlocked].class] then mock.err("pipeline", "an unlocked raider wasn't scored on their class's main spec") end
end)
step("pipeline: the end of the night", function()
  local text = FT.Calls.NightLine(true)
  if not (text and text:find("went out")) then mock.err("pipeline", "no end-of-night line: " .. tostring(text)) end
end)
step("pipeline: dry spells on People", function() role("officer"); FT.Show("people") end)
check("people dry spells", GHCLabsFrame)
if not (FT.Pages.people.dry:GetText() or ""):find("Longest without an epic") then mock.err("pipeline", "People has no dry-spell line") end
step("officer tab open to everyone, view only", function()
  -- (v1.11) officers only by default for the guild test; this checks the switch still works
  FT.FEATURES.officerForAll = true
  role("raider")
  if not FT.Lab.SeeOfficer() then mock.err("officer", "a raider can't see the Officer tab") end
  FT.Show("oroster")
  local p = FT.Pages.oroster
  local function Up(f) while f do if not f:IsShown() then return false end f = f:GetParent() end return true end
  if not (p.view and Up(p.view)) then mock.err("officer", "a raider can't open the roster planner while it's open to all") end
  if FT.Lab and FT.Lab.Officer and FT.Lab.Officer() then mock.err("officer", "a raider got the officer's buttons") end
  if not (FT.Lab.statusLeft:GetText() or ""):find("VIEW ONLY") then mock.err("officer", "no VIEW ONLY note for a raider on the Officer tab") end
  FT.FEATURES.officerForAll = false
  FT.Show("oroster")
  if p.view and Up(p.view) then mock.err("officer", "switch off: a raider still sees the roster planner") end
  role("officer")
end)
check("officer view only", GHCLabsFrame)
-- Raid-Helper (v1.8): an event's data pasted into a raid's roster
local rhStart = math.floor(time()) + 3 * 86400
local RHJSON = '{"date":"09-12-2026","signUps":['
  .. '{"className":"Tank","specName":"Protection1","roleName":"Tanks","name":"Sarge","userId":"111","position":2,"status":"primary"},'
  .. '{"className":"Warrior","specName":"Arms","roleName":"Melee","name":"\240\157\149\189\240\157\150\142o","userId":"222","position":3,"status":"primary"},'
  .. '{"className":"Priest","specName":"Holy","roleName":"Healers","name":"Niksy \\u22c6\\u02d9\\u27e1","userId":"333","position":4,"status":"primary"},'
  .. '{"className":"Shaman","specName":"Enhancement","roleName":"Melee","name":"Vetting","userId":"444","position":5,"status":"primary","note":"big \\"pumper\\""},'
  .. '{"className":"Paladin","specName":"Holy1","roleName":"Healers","name":"Jb","userId":"555","position":6,"status":"primary"},'
  .. '{"className":"Bench","specName":"Bench","roleName":"Bench","name":"Cromagg","userId":"666","position":7,"status":"primary"},'
  .. '{"className":"Absence","specName":"Absence","roleName":"Absence","name":"Gone","userId":"777","position":8,"status":"primary"},'
  .. '{"className":"Hunter","specName":"Survival","roleName":"Melee","name":"petco","userId":"888","position":1,"status":"primary"}'
  .. '],"id":"1576407736436924448","startTime":' .. rhStart .. ',"title":"SIGN UP","classes":[{"specs":[{"name":"Protection","limit":999}],"name":"Tank"}],"advancedSettings":{"x":null,"y":true,"z":-1.5e2}}'
local RHGUILD = { { "Sarge", "PALADIN" }, { "Rio", "WARRIOR" }, { "Niksy", "PRIEST" }, { "Vettingx", "SHAMAN" }, { "Jbholy", "PALADIN" },
  { "Cromagg", "WARRIOR" }, { "Petcohunt", "HUNTER" }, { "Jaysham", "SHAMAN" } }
local gN, gI = GetNumGuildMembers, GetGuildRosterInfo
local function RHGuild(on)
  if on then
    GetNumGuildMembers = function() return #RHGUILD end
    GetGuildRosterInfo = function(i) local g = RHGUILD[i] if g then return g[1] .. "-Doomhowl", "Raider", 4, 60, "x", "", "", "", true, 0, g[2] end end
  else GetNumGuildMembers, GetGuildRosterInfo = gN, gI end
end
step("raid-helper: names and classes", function()
  local RH = FT.RaidHelper
  local f = { { "\240\157\149\189\240\157\150\142o", "rio" }, { "Niksy \226\139\134\203\153\226\159\161", "niksy" }, { "praE84", "prae" }, { "Ð\195\169ath", "death" } }
  for _, t in ipairs(f) do if RH.Fold(t[1]) ~= t[2] then mock.err("raidhelper", "fold " .. t[1] .. " gave " .. RH.Fold(t[1])) end end
  local cs = { { "Tank", "Protection1", "Tanks", "PALADIN", "protection-paladin" }, { "Tank", "Protection", "Tanks", "WARRIOR", "protection-warrior" },
    { "Shaman", "Restoration1", "Healers", "SHAMAN", "restoration-shaman" }, { "Paladin", "Holy1", "Healers", "PALADIN", "holy-paladin" },
    { "Hunter", "Survival", "Melee", "HUNTER", "survival-hunter" }, { "Druid", "Feral", "Melee", "DRUID", "feral-dps-druid" },
    { "Hunter", "Beastmastery", "Ranged", "HUNTER", "beast-mastery-hunter" } }
  for _, c in ipairs(cs) do
    local class, slug = RH.ClassSpec(c[1], c[2], c[3])
    if class ~= c[4] or slug ~= c[5] then mock.err("raidhelper", c[1] .. " " .. c[2] .. " read as " .. tostring(class) .. " " .. tostring(slug)) end
  end
  local ev, why, id = RH.Parse("https://raid-helper.xyz/event/1576407736436924448")
  if ev or why ~= "link" or id ~= "1576407736436924448" then mock.err("raidhelper", "the event's link wasn't read: " .. tostring(why)) end
  if select(2, RH.Parse("hello there")) ~= "notjson" then mock.err("raidhelper", "junk wasn't turned away") end
  ev = RH.Parse("  " .. RHJSON .. "\n")
  if not ev then mock.err("raidhelper", "the event didn't parse: " .. tostring(select(2, RH.Parse(RHJSON)))) return end
  if #ev.signups ~= 7 then mock.err("raidhelper", "absences not left out / duplicates: " .. #ev.signups) end
  if ev.signups[1].name ~= "petco" or ev.start ~= rhStart then mock.err("raidhelper", "order or start wrong") end
  local bench
  for _, s in ipairs(ev.signups) do if s.name == "Cromagg" then bench = s.status end end
  if bench ~= "bench" then mock.err("raidhelper", "Raid-Helper's bench wasn't kept: " .. tostring(bench)) end
  RHGuild(true)
  FT.db.shared.dlinks = {}
  local rows = RH.Match(ev)
  local got = {}
  for _, r in ipairs(rows) do got[r.s.name] = (r.pick or "-") .. "/" .. (r.how or "-") end
  local want = { Sarge = "Sarge/name", Vetting = "Vettingx/guess", Jb = "-/-", petco = "Petcohunt/guess", Cromagg = "Cromagg/name" }
  want["\240\157\149\189\240\157\150\142o"] = "Rio/name"
  for k, v in pairs(want) do if got[k] ~= v then mock.err("raidhelper", "match " .. k .. ": " .. tostring(got[k]) .. ", wanted " .. v) end end
  RHGuild(false)
end)
local rhKey = "hyjal"
step("raid-helper: the window, a link first", function()
  role("officer")
  RHGuild(true)
  FT.db.shared.dlinks = {}
  FT.db.rhSaid = nil
  FT.Show("oroster")
  local v = FT.Pages.oroster.view
  pick(v.raid, rhKey)
  v.rh.onClick(v.rh)
  local W = FT.RHWin
  if not (W.Frame() and W.Frame():IsShown()) then mock.err("raidhelper", "the window didn't open") return end
  W.Paste("https://raid-helper.xyz/event/1576407736436924448")
  if not (W.Frame().link:IsShown() and W.Frame().link:GetText():find("api/v4/events/1576407736436924448", 1, true)) then mock.err("raidhelper", "no data link handed back") end
end)
check("raid-helper link", FT.RHWin.Frame())
step("raid-helper: the names", function()
  local W = FT.RHWin
  W.Paste(RHJSON)
  if not W.ev then mock.err("raidhelper", "the names weren't asked for the first time") return end
  local shown = 0
  for _, r in ipairs(W.Frame().rows) do if r:IsShown() then shown = shown + 1 end end
  if shown ~= 7 then mock.err("raidhelper", "rows shown: " .. shown) end
end)
check("raid-helper names", FT.RHWin.Frame())
step("raid-helper: build the roster", function()
  local W = FT.RHWin
  for _, row in ipairs(W.rows) do if row.s.name == "Jb" then row.pick, row.how = "Jbholy", "pick" end end
  mock.chat = {}
  local before = #mock.prints
  W.Build()
  if W.Frame():IsShown() then mock.err("raidhelper", "the window stayed open") end
  local r = FT.RaidRoster.Get(rhKey)
  local g = r and r.g or {}
  for _, n in ipairs({ "Sarge", "Rio", "Niksy", "Vettingx", "Jbholy", "Petcohunt" }) do
    if not (g[n] and g[n] ~= 0) then mock.err("raidhelper", n .. " isn't in a group: " .. tostring(g[n])) end
  end
  if g.Cromagg ~= 0 then mock.err("raidhelper", "Raid-Helper's bench isn't on the bench: " .. tostring(g.Cromagg)) end
  if not (r.specs and r.specs.Rio == "arms-warrior" and r.specs.Sarge == "protection-paladin") then mock.err("raidhelper", "sign-up specs not kept for raiders without GHCLabs") end
  if FT.RaidRoster.ClassOf("Sarge") ~= "PALADIN" then mock.err("raidhelper", "a raider without GHCLabs has no class in the comp") end
  local L2 = FT.RaidHelper.Links()
  if not (L2["555"] and L2["555"].n == "Jbholy" and L2["222"] and L2["222"].n == "Rio") then mock.err("raidhelper", "the names weren't remembered") end
  local sched = FT.db.shared.schedule
  FT.db.shared.schedule = nil
  local t, raid = FT.Share.NextRaid()
  FT.db.shared.schedule = sched
  if t ~= rhStart or not (raid or ""):find("Hyjal") then mock.err("raidhelper", "the next raid isn't the event: " .. tostring(t) .. " " .. tostring(raid)) end
  local said
  for i = before + 1, #mock.prints do if mock.prints[i]:find("roster is up") or mock.prints[i]:find("roster built") then said = (said or 0) + 1 end end
  for _, c in ipairs(mock.chat) do if c.channel == "GUILD" and c.msg:find("roster is up") then said = (said or 0) + 1 end end
  if (said or 0) < 2 then mock.err("raidhelper", "no summary or guild line") end
end)
check("raid-helper roster", GHCLabsFrame)
step("raid-helper: next week, one step", function()
  local W = FT.RHWin
  W.Show(rhKey)
  mock.chat = {}
  local before = #mock.prints
  W.Paste(RHJSON)
  if W.Frame():IsShown() then mock.err("raidhelper", "known names still asked for") end
  for _, c in ipairs(mock.chat) do if c.msg:find("roster is up") then mock.err("raidhelper", "the same event said twice in guild chat") end end
  for i = before + 1, #mock.prints do if mock.prints[i]:find("guild chat would say") then mock.err("raidhelper", "the same event said twice") end end
  RHGuild(false)
end)
step("launch reset", function()
  local LR = FT.LaunchReset
  local t0 = time() - 86400
  local drops, kills, passes, bonus = FT.db.drops, FT.db.kills, FT.db.passes, FT.db.bonus
  FT.db.drops = { { itemID = 1, time = t0, winner = "Zz" } }
  FT.db.kills = { { time = t0, boss = "Old" } }
  FT.db.passes = { Zz = { { t = t0 } } }
  FT.db.bonus = { Zz = { { t = t0 } } }
  FT.db.owes = { Zz = { id = 1 } }
  FT.db.launchDone = nil
  local stamp = FT.db.shared.stamp
  LR.Ask()
  local d = _G["GHCLabsConfirm"]
  if not (d and d:IsShown()) then mock.err("launch", "no question before the reset") end
  check("launch reset question", d)
  mock.run(2.5)
  d.ok.onClick(d.ok)
  if #FT.db.drops ~= 0 or #FT.db.kills ~= 0 or next(FT.db.passes) or next(FT.db.bonus) or next(FT.db.owes) then mock.err("launch", "something from before the reset is still there") end
  if not (FT.db.shared.launch and FT.db.shared.stamp >= FT.db.shared.launch.ts and FT.db.shared.stamp >= stamp) then mock.err("launch", "the reset wasn't kept to pass on") end
  -- a drop after it stays; the same reset twice changes nothing
  FT.db.drops = { { itemID = 2, time = time() + 5 } }
  if LR.Apply(FT.db.shared.launch.ts) then mock.err("launch", "the reset ran twice") end
  if #FT.db.drops ~= 1 then mock.err("launch", "a drop after the reset went") end
  -- from a raider's copy: an officer's LR message
  FT.db.launchDone = nil
  FT.db.drops = { { itemID = 3, time = t0 } }
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "LR\t" .. FT.db.shared.launch.ts .. "\tJay", "GUILD", "Kragg-Doomhowl")
  mock.run(0.5)
  if #FT.db.drops ~= 0 then mock.err("launch", "an officer's reset message didn't clear an old drop") end
  FT.db.drops, FT.db.kills, FT.db.passes, FT.db.bonus = drops, kills, passes, bonus
  FT.Fire("FT_LOOT_CHANGED")
end)
-- (Update 3) the launch reset lives in Settings until it's done
local launch0
step("settings: the launch reset button", function()
  role("officer")
  launch0 = FT.db.shared.launch
  FT.db.shared.launch = nil
  FT.Show("settings")
end)
check("settings launch reset", GHCLabsFrame)
-- (Update 14) no Launch reset button: each copy does it once by itself
if FT.Pages.settings.launch:IsShown() then mock.err("launch", "Settings still has a Launch reset button") end
FT.db.shared.launch = launch0
FT.Pages.settings.Show()
if FT.Pages.settings.launch:IsShown() then mock.err("launch", "the Launch reset button stays after it's done") end
if FT.Pages.people.reset and FT.Pages.people.reset:IsShown() then mock.err("launch", "People still has the Launch reset button") end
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
-- v1.10: Need on a bind-on-pickup item from our window: the game's popup is answered and hidden
step("bind confirm", function()
  local base, conf, hide = RollOnLoot, ConfirmLootRoll, StaticPopup_Hide
  local confirmed, hidden
  RollOnLoot = function(id, kind) mock.fire("CONFIRM_LOOT_ROLL", id, kind) end
  ConfirmLootRoll = function(id, kind) confirmed = kind; mock.fire("CANCEL_LOOT_ROLL", id) end
  StaticPopup_Hide = function(which) if which == "CONFIRM_LOOT_ROLL" then hidden = true end end
  FT.LootWin.Clear()
  mock.rolls[504] = { link = "|cnIQ4:|Hitem:18832::::::::60:::::|h[Brutality Blade]|h|r" }
  local e = FT.LootWin.Add(18832, mock.rolls[504].link, { rollID = 504, ends = mock.now + 180 })
  local printed = #mock.prints
  FT.LootWin.Roll(e, "need")
  mock.run(4, 0.5)
  if confirmed ~= 1 then mock.err("bind", "the bind popup wasn't confirmed for a Need from our window") end
  if not hidden then mock.err("bind", "the bind popup stayed on screen") end
  for i = printed + 1, #mock.prints do if mock.prints[i]:find("didn't take that roll") then mock.err("bind", "said the game didn't take a confirmed roll") end end
  -- a popup for a roll made in the game's own window is left alone
  confirmed, hidden = nil, nil
  mock.fire("CONFIRM_LOOT_ROLL", 999, 1)
  if confirmed or hidden then mock.err("bind", "answered a popup for a roll we didn't make") end
  RollOnLoot, ConfirmLootRoll, StaticPopup_Hide = base, conf, hide
  FT.LootWin.Clear()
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
-- v1.10: the guild bank, for everyone: the ledger kept and shared, donations, a project, a BoE the guild sells
step("guild bank", function()
  local B = FT.Bank
  local now = time()
  local sealed = FT.Comm.Send
  FT.Comm.Send = FT.Comm.Raw
  -- two copies read the same deposits an hour apart: kept once
  B.Merge({ { t = now - 7200, who = "Kragg", kind = "deposit", id = 12360, n = 4, tab = 1, value = 1800000 },
            { t = now - 3600, who = "Shivv", kind = "deposit", gold = 2500000, tab = 9 },
            { t = now - 600, who = "Jay", kind = "withdraw", gold = 1000000, tab = 9 } })
  B.Merge({ { t = now - 3700, who = "Kragg", kind = "deposit", id = 12360, n = 4, tab = 1, value = 1800000 } })
  local n = 0
  for _, e in ipairs(B.DB().bankLog) do if e.who == "Kragg" and e.id == 12360 then n = n + 1 end end
  if n ~= 1 then mock.err("bank", "one deposit read twice was kept " .. n .. " times") end
  local d = B.Donors(30)
  if not (d[1] and d[1].who == "Shivv" and d[1].total == 2500000) then mock.err("bank", "top donor wrong: " .. tostring(d[1] and d[1].who)) end
  -- a project counts deposits of what it needs
  local p = B.SaveProject({ name = "Sulfuras", who = "Kragg", gold = 5000000, items = { [12360] = 8 }, start = now - 10000 })
  local pr = B.Progress(p)
  if not (pr.items[12360] == 4 and pr.gold == 2500000 and pr.share > 0.45 and pr.share < 0.55) then mock.err("bank", "project progress wrong: " .. tostring(pr.share)) end
  -- an officer's reason on a withdrawal; the ledger shared with the guild
  local w
  for _, e in ipairs(B.DB().bankLog) do if e.kind == "withdraw" then w = e end end
  B.SetNote(w, "potions for Hyjal")
  if B.NoteOf(w) ~= "potions for Hyjal" then mock.err("bank", "the reason wasn't kept") end
  local before = #mock.sent
  B.ShareEntries(B.DB().bankLog)
  for _ = 1, 30 do if FT.Comm.Queued() == 0 then break end mock.run(1) end
  local bl
  for i = before + 1, #mock.sent do if mock.sent[i].text:find("^BL\t") then bl = mock.sent[i].text end end
  if not bl then mock.err("bank", "the ledger wasn't shared") end
  -- what another copy shares arrives, once
  local count0 = #B.DB().bankLog
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "BL\t" .. (now - 300) .. ",Mendi,deposit,13444,20,0,1,900000", "GUILD", "Mendi-Doomhowl")
  mock.fire("CHAT_MSG_ADDON", "GHCLabs", "BL\t" .. (now - 300) .. ",Mendi,deposit,13444,20,0,1,900000", "GUILD", "Kragg-Doomhowl")
  if #B.DB().bankLog ~= count0 + 1 then mock.err("bank", "a shared deposit wasn't kept once: " .. (#B.DB().bankLog - count0)) end
  -- a BoE the guild sells: the banker's named, it's not their win, and it's on the sales list
  local isBoE = B.IsBoE
  B.IsBoE = function(id) return id == 18832 end
  FT.Auto.decided[18832] = nil
  for i = #FT.Calls.list, 1, -1 do if FT.Calls.list[i].id == 18832 then table.remove(FT.Calls.list, i) end end
  local e = FT.Calls.Open(18832, nil, true)
  if not (e and e.how == "guild" and e.who == B.Banker()) then mock.err("bank", "a BoE didn't go to the banker: " .. tostring(e and e.how)) end
  local said
  for i = #mock.prints, math.max(1, #mock.prints - 5), -1 do if mock.prints[i]:find("the guild sells it") then said = true end end
  if not said then mock.err("bank", "the call didn't say the guild sells it") end
  B.SaleDropped(18832, nil, false)
  local sale
  for _, x in ipairs(B.DB().bankSales) do if x.id == 18832 then sale = x end end
  if not sale then mock.err("bank", "the BoE isn't on the sales list") else B.MarkSold(sale, 185 * 10000) end
  if not (sale and sale.state == "sold" and sale.gold == 1850000) then mock.err("bank", "the sale wasn't marked sold") end
  -- an officer gives this BoE to raiders instead
  B.SetPolicy(18832, "raid")
  if B.GuildItem(18832) then mock.err("bank", "giving a BoE to raiders didn't stick") end
  B.SetPolicy(18832, "guild")
  if not B.ExportCSV():find("potions for Hyjal") then mock.err("bank", "the export lacks the reason") end
  if not B.ExportDiscord():find("Top donors") then mock.err("bank", "the Discord summary lacks donors") end
  B.IsBoE = isBoE
  FT.Comm.Send = sealed
end)
for _, v in ipairs({ "raider", "officer" }) do
  for _, sub in ipairs({ "overview", "ledger", "items", "projects", "mats" }) do
    step("guild bank " .. v .. " " .. sub, function() role(v); FT.Show("bank"); pick(FT.Pages.bank.seg, sub) end)
    check("guild bank " .. v .. " " .. sub, GHCLabsFrame)
  end
end
-- (Update 19, Jay Dec 15) the mug: the game's loot frames stay vanilla; a mug in the corner opens the card
local MUG = FT.Mug
step("u19: the mug, officer", function()
  FT.FEATURES.mug = true
  role("officer")
  InRaid(true)
  if FT.LootWindow and FT.LootWindow.Frame() then FT.LootWindow.Frame():Hide() end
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
  end, { wait = { Bb = 3 } })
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
  if FT.LootWindow.Frame() and FT.LootWindow.Frame():IsShown() then mock.err("u19", "the old loot window opened by itself") end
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
  FT.FEATURES.mug = false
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
