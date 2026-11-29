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
function IsInRaid() return mock.inRaid end
function IsInGroup() return mock.inRaid end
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
''')
look, text = os.environ.get('GHC_LOOK', 'classic'), os.environ.get('GHC_TEXT', '0')
lua.execute('GHCLabsDB = { settings = { look = "%s", textSize = %s } }' % (look, text))
ns = lua.eval('{}')
for f in toc:
    loader(open(os.path.join(root, f), encoding='utf-8').read(), f, ns)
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

step("slash", function() SlashCmdList["GHCLABS"]("") end)
mock.run(1)
local D = FT.Data
for _, view in ipairs({ "raider", "officer" }) do
  step("view " .. view, function() FT.SetView(view) end)
  for _, key in ipairs({ "tonight", "lists", "table", "bis", "history", "settings" }) do
    step(view .. " page " .. key, function() FT.Show(key) end)
    check(view .. " " .. key, GHCLabsFrame)
  end
  -- Tonight: both rules, every item, every answer
  local T = FT.Pages.tonight
  for _, mode in ipairs({ "week1", "stars" }) do
    step(view .. " mode " .. mode, function() FT.Show("tonight"); pick(T.mode, mode) end)
    for _, b in ipairs(D.tonight.bosses) do
      for _, id in ipairs(b[2]) do
        step(view .. " item " .. id, function() T.Select(id) end)
        check(view .. " " .. mode .. " item " .. id, GHCLabsFrame)
        local gold = mode == "stars" and D.items[id].star == "GOLD"
        local shown = {}
        for k, btn in pairs(T.R.btns) do if btn:IsShown() then shown[#shown + 1] = k end end
        if gold and #shown ~= 2 then mock.err("answers " .. id, "a gold item shows " .. #shown .. " buttons") end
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
  local order = FT.Lab.GoldOrder(900101)
  if order[1].who ~= "Shivv" then mock.err("gold order", "Matriarch's Venom Fang should go to Shivv, got " .. tostring(order[1].who)) end
  -- Lists: every role
  for _, r in ipairs(D.roles) do
    step(view .. " list " .. r.key, function() FT.Show("lists"); pick(FT.Pages.lists.seg, r.key) end)
    check(view .. " list " .. r.key, GHCLabsFrame)
  end
  -- Loot table: every raid
  for _, k in ipairs(D.raidOrder) do
    step(view .. " raid " .. k, function() FT.Show("table"); pick(FT.Pages.table.seg, k) end)
    check(view .. " raid " .. k, GHCLabsFrame)
  end
  -- BiS: every spec
  for _, s in ipairs(D.specs) do
    step(view .. " bis " .. s[1], function() FT.Show("bis"); FT.Pages.bis.pick:SetValue(s[1]); FT.Pages.bis.pick.options = D.specs end)
  end
  -- History: both views
  for _, v in ipairs({ "loot", "att" }) do
    step(view .. " history " .. v, function() FT.Show("history"); pick(FT.Pages.history.seg, v) end)
    check(view .. " history " .. v, GHCLabsFrame)
  end
end
-- BiS through its dropdown's own callback, every spec
for _, s in ipairs(D.specs) do
  step("bis pick " .. s[1], function()
    FT.Show("bis")
    local dd = FT.Pages.bis.pick
    dd.onClick(dd)
    for _, it in ipairs(dd.menu.items) do
      if it:IsShown() and it.text:GetText() == s[2] then it:GetScript("OnClick")(it) end
    end
  end)
  check("bis " .. s[1], GHCLabsFrame)
  if #FT.Pages.bis.list.items == 0 then mock.err("bis", s[1] .. " shows no slots") end
end
-- officer actions: give, give to someone else, a star change, a BiS change, a history fix
step("officer", function() FT.SetView("officer") end)
step("give", function() FT.Show("tonight"); FT.Pages.tonight.Select(900302); FT.Pages.tonight.Give() end)
check("given", GHCLabsFrame)
step("give other", function() FT.Pages.tonight.Select(900303); FT.Pages.tonight.GiveOther() end)
check("give other popup", GHCLabsConfirm)
step("give other ok", function() GHCLabsConfirm.ok.onClick(GHCLabsConfirm.ok) end)
check("given other", GHCLabsFrame)
step("star cycle", function()
  FT.Show("table"); pick(FT.Pages.table.seg, "bd")
  local before = D.items[900101].star
  FT.Pages.table.list.opts.onClick({ id = 900101 })
  if D.items[900101].star == before then mock.err("star", "an officer's click didn't change the star") end
end)
step("export", function() FT.Pages.table.export.onClick(FT.Pages.table.export) end)
check("export box", GHCLabsCopy)
step("import", function() FT.Pages.table.import.onClick(FT.Pages.table.import) end)
check("import popup", GHCLabsConfirm)
step("import ok", function() GHCLabsConfirm.ok.onClick(GHCLabsConfirm.ok) end)
step("bis edit", function() FT.Show("bis"); FT.Pages.bis.list.opts.onClick(D.bis[FT.Pages.bis.pick.value][1]) end)
step("bis edit ok", function() GHCLabsConfirm.input:SetText("Helm of the Test"); GHCLabsConfirm.ok.onClick(GHCLabsConfirm.ok) end)
step("history fix", function() FT.Show("history"); pick(FT.Pages.history.seg, "loot"); FT.Pages.history.loot.list.opts.onClick(D.history[1]) end)
step("history fix ok", function() GHCLabsConfirm.input:SetText("Kragg"); GHCLabsConfirm.ok.onClick(GHCLabsConfirm.ok) end)
check("history fixed", GHCLabsFrame)
if not D.history[1].edited then mock.err("history", "the fix wasn't marked") end
-- a raider can't change anything
step("raider", function() FT.SetView("raider") end)
step("raider star", function()
  local before = D.items[900102].star
  FT.Pages.table.list.opts.onClick({ id = 900102 })
  if D.items[900102].star ~= before then mock.err("raider", "a raider changed a star") end
end)
-- tooltips
step("tips", function()
  FT.Lab.ItemTip(GHCLabsFrame, 900101)
  for who in pairs(D.players) do FT.Lab.PlayerTip(GHCLabsFrame, who) end
end)
step("minimap view", function() GHCLabsMinimapButton:GetScript("OnClick")(GHCLabsMinimapButton, "RightButton") end)
if FT.state.view ~= "officer" then mock.err("minimap", "right-click didn't switch the view") end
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
step("live: everyone page", function() FT.Show("lists"); pick(FT.Pages.lists.seg, "everyone") end)
check("everyone", GHCLabsFrame)
if #FT.Pages.lists.every.list.items ~= 4 then mock.err("everyone", "the list shows " .. #FT.Pages.lists.every.list.items) end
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
  step("live view " .. v, function() FT.SetView(v) end)
  step("live history " .. v, function() FT.Show("history"); pick(FT.Pages.history.seg, "loot") end)
  check("live history " .. v, GHCLabsFrame)
  if #FT.Pages.history.loot.list.items ~= 3 then mock.err("history", "live rows: " .. #FT.Pages.history.loot.list.items) end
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
  FT.SetView("officer"); FT.Show("history"); pick(FT.Pages.history.seg, "loot")
  FT.Pages.history.loot.list.opts.onClick(FT.Pages.history.loot.list.items[2])
  GHCLabsConfirm.input:SetText("Vexx"); GHCLabsConfirm.ok.onClick(GHCLabsConfirm.ok)
end)
if FT.Loot.Drops()[2].winner ~= "Vexx" then mock.err("fix", "a live fix didn't take") end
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
  for _, key in ipairs({ "tonight", "lists", "table", "bis", "history", "settings" }) do
    Check("open page: " .. key, 50, function() FT.Show(key) end)
  end
  Check("pick an item tonight", 25, function() FT.Show("tonight"); FT.Pages.tonight.Select(900203) end)
  Check("switch the rules", 25, function() pick(FT.Pages.tonight.mode, "week1"); pick(FT.Pages.tonight.mode, "stars") end)
  Check("switch a role list", 25, function() FT.Show("lists"); pick(FT.Pages.lists.seg, "caster") end)
  Check("switch a raid", 25, function() FT.Show("table"); pick(FT.Pages.table.seg, "hyjal") end)
  Check("view as officer and back", 50, function() FT.SetView("officer"); FT.SetView("raider") end)
  Check("a new drop while History is open", 25, function()
    FT.Show("history"); pick(FT.Pages.history.seg, "loot"); FT.Fire("FT_LOOT_CHANGED")
  end)
  Check("everyone list", 25, function() FT.Show("lists"); pick(FT.Pages.lists.seg, "everyone") end)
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
