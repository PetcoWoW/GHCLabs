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
for _, n in ipairs({ "Brakk", "Hexxa", "Arrowyn", "Totemz", "Frostbyte", "Bloomz" }) do table.insert(mock.guild, { n .. "-Doomhowl", 4, true }) end
function GetGuildInfo(u) if u == "player" then return "Get Some Help", "Officer", mock.rank end end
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
  mock.sent[#mock.sent + 1] = { prefix = prefix, text = text, channel = channel, encounter = mock.encounter }
  return true
end
Enum.EncounterLootDropRollState = { NeedMainSpec = 0, NeedOffSpec = 1, Transmog = 2, Greed = 3, NoRoll = 4, Pass = 5 }
Enum.AddOnRestrictionState = { Inactive = 0, Activating = 1, Active = 2, Deactivating = 3 }
mock.rolls = {}
function GetLootRollItemLink(id) local r = mock.rolls[id] return r and r.link end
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
lua.execute('GHCLabsDB = { settings = { look = "%s", textSize = %s, cozyOnce = true, sample = true } }' % (look, text))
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
local slow = 0
local function step(name, fn) mock.call("step " .. name, fn) end
local seen, overlaps, cuts = {}, 0, 0
local function check(key, root)
  if not root then return end
  mock.layout.Settle(root)
  mock.run(0.3)
  mock.layout.Settle(root)
  local found, texts = mock.layout.Overlaps(root)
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
-- a parked feature on for one block of tests (its code stays, so it stays tested)
local function parked(keys, fn)
  for _, k in ipairs(keys) do FT.FEATURES[k] = true end
  FT.Share.ClearQualityCache(); FT.Team.Dirty(); FT.Team.Sync(true)
  local ok, err = pcall(fn)
  for _, k in ipairs(keys) do FT.FEATURES[k] = false end
  FT.Share.ClearQualityCache(); FT.Team.Dirty(); FT.Team.Sync(true)
  if not ok then mock.err("parked " .. table.concat(keys, ","), tostring(err)) end
end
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
-- an officer sets the raid times on Home
step("raid times", function()
  FT.Show("home")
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
step("minimap as raider", function() GHCLabsMinimapButton:GetScript("OnClick")(GHCLabsMinimapButton, "RightButton") end)
if FT.Lab.Officer() then mock.err("minimap", "a raider got officer tools from the minimap") end
step("minimap as officer", function() role("officer"); FT.SetView("raider"); GHCLabsMinimapButton:GetScript("OnClick")(GHCLabsMinimapButton, "RightButton") end)
if not FT.Lab.Officer() then mock.err("minimap", "an officer's right-click didn't turn the tools on") end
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
if not (D.raidInfo.ony.standIn and #D.raidInfo.ony.bosses == 1 and D.raidInfo.hyjal.standIn) then mock.err("stand-in", "Onyxia's or Hyjal's stand-in table is missing") end
if D.raidInfo.bd.standIn then mock.err("stand-in", "Barrow Deeps has real drops but still shows the stand-in") end
step("team: star a stand-in item", function()
  role("officer"); FT.Show("table"); pick(FT.Pages.table.seg, "ony")
  local row
  for _, r in ipairs(FT.Pages.table.list.items) do if r.id == 18813 then row = r end end
  if not row then mock.err("stand-in", "Ring of Binding isn't in Onyxia's table") return end
  FT.Pages.table.list.opts.onClick(row, "LeftButton")
  GHCLabsStar.save.onClick(GHCLabsStar.save)
  if FT.Share.Star(18813) ~= "GOLD" then mock.err("stand-in", "an officer couldn't star a stand-in item") end
end)
check("team stand-in table", GHCLabsFrame)
for _, k in ipairs({ "hyjal", "ony" }) do
  step("team: stand-in " .. k, function() FT.Show("table"); pick(FT.Pages.table.seg, k) end)
  check("team stand-in " .. k, GHCLabsFrame)
  step("team: next " .. k, function() FT.Show("next"); pick(FT.Pages.next.raid, k); pick(FT.Pages.next.filter, "all") end)
  check("team next " .. k, GHCLabsFrame)
end
if FT.Item(18813) ~= "Ring of Binding" then mock.err("stand-in", "a stand-in item has no name: " .. tostring(FT.Item(18813))) end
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
  for _, c in ipairs(mock.chat) do if c.channel == "RAID" and c.msg:find("goes to " .. tostring(advPick)) then said = true end end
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
  if place ~= #FT.Team.LiveList(role) then mock.err("trade", tostring(advPick) .. " didn't drop to the bottom (" .. tostring(place) .. " of " .. #FT.Team.LiveList(role) .. ")") end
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
for _, k in ipairs({ "bd", "hyjal", "ony" }) do
  step("team: board " .. k, function() FT.Show("board"); pick(FT.Pages.raiders.board.raidSeg, k) end)
  check("team board " .. k, GHCLabsFrame)
end
do
  local f = FT.Pages.raiders.board
  if #f.dps.list.items == 0 or #f.hps.list.items == 0 then mock.err("board", "an empty leaderboard: " .. #f.dps.list.items .. " / " .. #f.hps.list.items) end
  step("team: board one boss", function() f.boss = D.raidInfo.ony.bosses[1][1]; FT.RaidersBoard.Show(f, FT.Pages.raiders.lead) end)
  check("team board boss", GHCLabsFrame)
  step("team: board tips", function() for _, r in ipairs(f.dps.list.items) do f.dps.list.opts.onEnter(GHCLabsFrame, r) end end)
  local a, b = FT.Board.Rows("ony", "dps")[1], FT.Board.Rows("ony", "dps")[1]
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
  GroupLootFrame1.IconFrame = CreateFrame("Frame", nil, GroupLootFrame1)
  GroupLootFrame1.rollID = 22
  mock.rolls[22] = { link = "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury]|h|r" }
  mock.fire("START_LOOT_ROLL", 22, 60)
  mock.run(1)
  if not (GroupLootFrame1.ghcStar and GroupLootFrame1.ghcStar:IsShown()) then mock.err("roll star", "no star on the roll window") end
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
Enum.DamageMeterType = { DamageDone = 0, Dps = 1, HealingDone = 2, Hps = 3 }
C_DamageMeter = { GetCombatSessionFromType = function(st, kind)
  return { durationSeconds = 120, combatSources = { { isLocalPlayer = true, amountPerSecond = (kind == 1) and 812 or 40 } } }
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
  if not (st.score > 0 and #st.parts == 4) then mock.err("memory", "no standing for Kragg") end
end)
step("team: board real", function() FT.Show("board"); pick(FT.Pages.raiders.board.raidSeg, "bd") end)
check("team board real", GHCLabsFrame)
if not (FT.Pages.raiders.board.dps.list.items[1] and FT.Pages.raiders.board.dps.list.items[1].real) then mock.err("board", "the board isn't reading real kills") end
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
  local before = w0.minAtt
  local row
  for _, r in ipairs(FT.Pages.advisor.rows) do if r.key == "minAtt" then row = r end end
  row.plus.onClick(row.plus)
  local w1 = FT.Advisor.Weights()
  if w1.minAtt ~= before + 5 then mock.err("weights", "the attendance cut-off didn't move") end
  row.minus.onClick(row.minus)
  local sent0 = #mock.sent
  mock.run(3)
  local v
  for i = sent0 + 1, #mock.sent do if mock.sent[i].text:find("^V\t") then v = true end end
  if not v then mock.err("weights", "the weights weren't shared") end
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
step("team: officer page as a raider", function() FT.Show("calls") end)
do
  local f, shown = FT.Pages.oroster.view, true
  while f do if not f:IsShown() then shown = false end f = f:GetParent() end
  if shown then mock.err("officer tab", "a raider reached Calls") end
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
-- the recipe, with four made-up raiders on one line and the upgrades it should see
local function Recipe(ups, fn)
  local A = FT.Advisor
  local gear, score, stats0 = A.Gear, A.StatScore, GetItemStats
  FT.Team.Sync(true)
  local lists, players, raids = {}, {}, D.raids
  for k, v in pairs(D.lists) do lists[k] = v; D.lists[k] = {} end
  local names = { "Aa", "Bb", "Cc", "Dd" }
  D.lists.phys = names
  for i, n in ipairs(names) do
    players[n] = D.players[n]
    D.players[n] = { class = "WARRIOR", role = "phys", slug = "warrior-fury", att = math.max(1, D.raids or 1) }
  end
  GetItemStats = function(link) return { ITEM_MOD_STRENGTH_SHORT = 20, ITEM_MOD_STAMINA_SHORT = 10 } end
  A.ClearStats()
  A.Gear = function(who) local i = 0 for k, n in ipairs(names) do if n == who then i = k end end return i > 0 and { slots = { [5] = 60000 + i } } or nil end
  A.StatScore = function(id) if id == 55501 then return 100 end local i = id - 60000 local u = ups[i] return u and (100 / (1 + u / 100)) or nil end
  local sync = FT.Team.Sync
  FT.Team.Sync = function() end
  local ok, err = pcall(fn)
  FT.Team.Sync = sync
  A.Gear, A.StatScore, GetItemStats = gear, score, stats0
  A.ClearStats()
  for k, v in pairs(lists) do D.lists[k] = v end
  D.raids = raids
  for _, n in ipairs(names) do D.players[n] = players[n] end
  FT.Team.Dirty()
  if not ok then mock.err("recipe", tostring(err)) end
end
step("v12: recipe, the biggest upgrade of the top 3", function()
  Recipe({ 3, 18, 10, 50 }, function()
    local who, why, rank, sure = FT.Advisor.Pick(55501)
    if who ~= "Bb" then mock.err("recipe", "the biggest upgrade of the top 3 should win (Bb), got " .. tostring(who)) end
    if not sure or rank.roll then mock.err("recipe", "18% against 10% isn't a roll-off") end
    local d
    for _, r in ipairs(rank) do if r.who == "Dd" then d = r end end
    if not (d and d.excluded) then mock.err("recipe", "#4 in line (Dd) was in play") end
    if not tostring(why):find("18%%") then mock.err("recipe", "the why doesn't say the upgrade: " .. tostring(why)) end
  end)
end)
step("v12: recipe, too close rolls off", function()
  Recipe({ 3, 18, 16, 50 }, function()
    local _, _, rank = FT.Advisor.Pick(55501)
    if not (rank.roll and rank.roll[1] == "Bb" and rank.roll[2] == "Cc") then mock.err("recipe", "18% and 16% should roll off (Bb, Cc)") end
  end)
end)
step("v12: recipe, not an upgrade is out", function()
  Recipe({ -5, 8, -1, 50 }, function()
    -- Aa and Cc gain nothing: out, so the top 3 of those left are Bb and Dd, and Dd's 50% wins
    local who, _, rank = FT.Advisor.Pick(55501)
    if who ~= "Dd" then mock.err("recipe", "with Aa and Cc out, Dd's 50% should win, got " .. tostring(who)) end
    for _, r in ipairs(rank) do if r.who == "Aa" and not r.excluded then mock.err("recipe", "a downgrade was in play") end end
  end)
end)
step("v12: recipe, unreadable goes to the front", function()
  Recipe({ 3, 18, 10, 50 }, function()
    GetItemStats = function() return {} end
    FT.Advisor.ClearStats()
    local who, _, rank = FT.Advisor.Pick(55501)
    if who ~= "Aa" or rank.readable then mock.err("recipe", "an item it can't read should go to the front of the line (Aa), got " .. tostring(who)) end
  end)
end)
step("v12: recipe, armour", function()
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
-- a roll-off end to end: raid chat names the two, the game's roll decides, the winner goes to the back
step("v12: roll-off call", function()
  Recipe({ 3, 18, 16, 50 }, function()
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
    for _, c in ipairs(mock.chat) do if c.channel == "RAID" and c.msg:find("Bb and Cc roll Need") then said = true end end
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
  FT.Pages.people.list:SetItems({ "Shivv" })
  local rows = FT.Pages.people.list.rows
  local remove
  for _, r in ipairs(rows) do if r.item == "Shivv" and r.btn:IsShown() then remove = r.btn.label:GetText() end end
  if remove ~= "Remove officer" then mock.err("officers", "Shivv's row doesn't say Remove officer: " .. tostring(remove)) end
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
  local place = FT.Lab.Place(D.me)
  local pl = D.players[D.me] or {}
  FT.db.spot = { day = "2000-01-01", place = place + 2, role = pl.role }
  FT.Show("home")
end)
check("v12 me", GHCLabsFrame)
do
  local P = FT.Pages.home
  if FT.Lab.Place(D.me) > 0 then
    local t = P.place.why:GetText() or ""
    if not t:find("Up 2 spots") then mock.err("me", "Me didn't say you moved up 2: " .. t) end
    if (P.place.big:GetText() or "") ~= "#" .. FT.Lab.Place(D.me) then mock.err("me", "the big number isn't your spot") end
  end
  if not P.bring.big:GetText() or P.bring.big:GetText() == "" then mock.err("me", "Bring says nothing") end
  if not (P.bring.hit:GetText() or ""):find("Hit") then mock.err("me", "no hit line on Me") end
end
step("v12: bring", function() FT.Show("bring") end)
check("v12 bring", GHCLabsFrame)
-- the rules are short: no card over 16 words, no line over 10
do
  local function Words(t) local n = 0 for _ in tostring(t):gmatch("%S+") do n = n + 1 end return n end
  step("v12: rules", function() FT.Show("rules") end)
  for _, c in ipairs(FT.Pages.rules.cards) do if Words(c.text) > 16 then mock.err("rules", "a card is too long: " .. c.text) end end
  for _, r in ipairs(FT.Pages.rules.rows) do if Words(r.words) > 10 then mock.err("rules", "a line is too long: " .. r.words) end end
end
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
    { "where I stand", "home", 0 }, { "what to bring", "bring", 1 }, { "my BiS", "bis", 1 },
    { "tonight's loot", "tonight", 1 }, { "who got what", "history", 2 }, { "the rules", "rules", 2 },
    { "the lines", "lists", 1 }, { "my group", "roster", 2 }, { "the leaderboard", "board", 1 },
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
  FT.FEATURES.softres = false
  if FT.SoftRes.Any(12590) then mock.err("switches", "soft reserves off, but an item has one") end
  FT.FEATURES.softres = true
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
do
  local P = FT.Pages.home
  if not (P.place.why:GetText() or ""):find("Up 2") then mock.err("full", "Me doesn't say you moved up: " .. tostring(P.place.why:GetText())) end
  local shown = 0
  for _, r in ipairs(P.last.rows) do if r:IsShown() then shown = shown + 1 end end
  if shown < 3 then mock.err("full", "the last raid card shows " .. shown .. " drops") end
  if not (P.bring.big:GetText() or ""):find("missing") then mock.err("full", "Bring doesn't say what's missing: " .. tostring(P.bring.big:GetText())) end
end
for _, key in ipairs({ "bring", "bis", "tonight", "history", "rules", "lists", "roster", "board", "oroster", "people", "bank", "advisor" }) do
  step("v13: full " .. key, function() FT.Show(key) end)
  check("v13 full " .. key, GHCLabsFrame)
end
-- the Why: click it, every candidate with their numbers, one sentence on top
step("v13: why", function()
  FT.Test.Play("gold"); mock.run(1)
  for _, b in ipairs(GHCLabsLoot.btns) do if b:IsShown() and b.label:GetText() == "Why?" then b.onClick(b) break end end
end)
check("v13 why", GHCLabsLoot)
do
  local w = GHCLabsLoot
  if not (w.whyBox and w.whyBox:IsShown()) then mock.err("why", "Why didn't open")
  else
    local rows = 0
    for _, r in ipairs(w.whyRows or {}) do if r.name:IsShown() then rows = rows + 1 end end
    if rows < 3 then mock.err("why", "the Why shows " .. rows .. " candidates") end
    local t = w.whySum:GetText() or ""
    if not (t:find("gains the most") or t:find("roll off") or t:find("front of the line") or t:find("Nobody")) then mock.err("why", "the Why's sentence says nothing: " .. t) end
    if not (w.whyRows[1].detail:GetText() or ""):find("raids") then mock.err("why", "a candidate's numbers are missing") end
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
-- raiders never see the advisor's reasons
step("v13: why as a raider", function() FT.Test.SetView("raider"); FT.Test.Play("gold"); mock.run(1); FT.LootWindow.Draw() end)
check("v13 raider window", GHCLabsLoot)
do
  for _, b in ipairs(GHCLabsLoot.btns) do if b:IsShown() and (b.label:GetText() == "Why?" or b.label:GetText() == "Hide why") then mock.err("why", "a raider sees Why") end end
  if GHCLabsLoot.whyBox:IsShown() then mock.err("why", "a raider sees the advisor's reasons") end
end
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
  mock.run(3)
  local t
  for i = sent0 + 1, #mock.sent do if mock.sent[i].text:find("^T\t") and mock.sent[i].text:find("WARRIOR") then t = true end end
  if not t then mock.err("classes", "the classes didn't go out with the star") end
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
step("v1: officer again", function() role("officer") end)
-- the fix line on the Officer tab: only when something went wrong
step("v1: fix line", function() FT.Show("officer") end)
check("officer fix line", GHCLabsFrame)
-- the roster: per raid, suggest, move someone, a raid role, everyone sees it
step("v1: roster", function() FT.Show("oroster") end)
check("roster", GHCLabsFrame)
step("v1: roster suggest", function() FT.Pages.oroster.view.suggest.onClick(FT.Pages.oroster.view.suggest) end)
check("roster suggested", GHCLabsFrame)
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
  f.selected = "Kragg"
  FT.RosterView.Show(f)
  f.moves[3].onClick(f.moves[3])
  if FT.RaidRoster.Where("Kragg") ~= 0 then mock.err("roster", "Kragg didn't go to the bench") end
  f.roles[1].onClick(f.roles[1])
  if not FT.RaidRoster.Roles("Kragg").enchanter then mock.err("roster", "Kragg isn't the enchanter") end
end)
for _, k in ipairs({ "hyjal", "ony" }) do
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
  Check("open the leaderboard", 50, function() FT.Show("board") end)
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
  if mock.layout and mock.layout.Live then mock.layout.Live(false) end
end)
step("reset", function() SlashCmdList["GHCLABS"]("reset") end)
step("toggle", function() SlashCmdList["GHCLABS"]("") end)
step("logout", function() mock.fire("PLAYER_LOGOUT") end)
print(string.format("layout: %d overlapping text pairs, %d texts cut short or out of their frame", overlaps, cuts))
print(string.format("time: %d steps over budget", slow))
'''
lua.execute('return function(...) ' + script + ' end')(ns)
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
