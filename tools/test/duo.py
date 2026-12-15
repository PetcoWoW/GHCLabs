#!/usr/bin/env python3
"""Three copies of GHCLabs talking to each other: an officer (Jay) and two raiders (Vexx, Shivv), each its own Lua
world with its own fake game, and every addon message carried from one to the others the way the game would
(guild and raid to everyone, the sender too; whispers to one). A raider without the addon (Brakk) is in the raid.

It plays a loot night end to end and checks what each copy sees: hellos and gear, the message check, a spec lock
and an officer's unlock, a shared roster, a boss fight holding messages, a clear call, the private lines, Not for
me, a wrong winner, an everyone-passed drop, an officer's change of call, and the end-of-night line.

Usage: python3 tools/test/duo.py [addon root]       Exit code 1 if anything failed.
"""
import os
import re
import sys

import lupa.lua51 as L51

ROOT = sys.argv[1] if len(sys.argv) > 1 else '.'
HERE = os.path.dirname(os.path.abspath(__file__))
REALM = 'Doomhowl'
# (v1.10) Forever has no realms: every character has a last name ("Grimbear Deathhoof"), and first names repeat.
# The harness calls each player by a token (their first name, or e.g. "Vexx2" for a second Vexx); FIRST and LAST
# give the name the game shows.
SURNAMES = ['Ironbark', 'Duskmane', 'Ashfall', 'Stormvein', 'Grimhollow', 'Brightwater', 'Thornfield', 'Deathhoof',
            'Gloomhaunt', 'Emberly', 'Frostward', 'Mossback', 'Ravencrest', 'Stonefist', 'Wildmane', 'Coldbrook']
FIRST = {}
LAST = {}


def first(tok):
    return FIRST.get(tok, tok)


def last(tok):
    if tok not in LAST:
        h = sum(ord(ch) * (i + 7) for i, ch in enumerate(tok))
        LAST[tok] = SURNAMES[h % len(SURNAMES)]
    return LAST[tok]


def full(tok):
    """how the game writes them in addon messages and the loot history ("First Last")"""
    return '%s %s' % (first(tok), last(tok))


def whisper(tok):
    """the only spelling a whisper reaches them by: "First-Last" (Gargul)"""
    return '%s-%s' % (first(tok), last(tok))


def tok_of(name):
    """the token for a name the addon gave back ("Vexx", "Vexx Duskmane", "Vexx-Duskmane")"""
    name = str(name or '')
    parts = re.split(r'[ -]', name, maxsplit=1)
    if len(parts) == 2:
        for t in set(list(FIRST) + RAID + [c[0] for c in COPIES]):
            if first(t) == parts[0] and last(t) == parts[1]:
                return t
    return parts[0]
# name, guild rank (0-1 = officers), class name, class token, chest they wear (mail: hunters can use the drops)
COPIES = [
    ('Jay', 1, 'Mage', 'MAGE', 0),
    ('Vexx', 4, 'Hunter', 'HUNTER', 30001),
    ('Shivv', 4, 'Hunter', 'HUNTER', 30002),
]
OUTSIDE = [('Brakk', 4)]       # in the raid and the guild, no addon
RAID = [c[0] for c in COPIES] + [o[0] for o in OUTSIDE]
# items: the two raiders' chests (Vexx's weak, Shivv's better) and the epics that drop
ITEMS = {
    30001: ('Worn Chain Vest', 3, {'ITEM_MOD_AGILITY_SHORT': 5, 'ITEM_MOD_STAMINA_SHORT': 5}),
    30002: ('Scout Chain Vest', 3, {'ITEM_MOD_AGILITY_SHORT': 29, 'ITEM_MOD_STAMINA_SHORT': 14}),
    40001: ('Breastplate of the Hunt', 4, {'ITEM_MOD_AGILITY_SHORT': 30, 'ITEM_MOD_STAMINA_SHORT': 14}),
    40002: ('Chestguard of Ages', 4, {'ITEM_MOD_AGILITY_SHORT': 31, 'ITEM_MOD_STAMINA_SHORT': 14}),
    40003: ('Mail of the Pack', 4, {'ITEM_MOD_AGILITY_SHORT': 29, 'ITEM_MOD_STAMINA_SHORT': 13}),
    40004: ('Ringmail of Dusk', 4, {'ITEM_MOD_AGILITY_SHORT': 33, 'ITEM_MOD_STAMINA_SHORT': 15}),
    40005: ('Hauberk of Thorns', 4, {'ITEM_MOD_AGILITY_SHORT': 32, 'ITEM_MOD_STAMINA_SHORT': 15}),
}

SETUP = r'''
local ME, MELAST, RANK, CLASSNAME, CLASS, CHEST = "@ME@", "@MELAST@", @RANK@, "@CLASSNAME@", "@CLASS@", @CHEST@
-- the raid by full name ("Vexx Ironbark"): UnitName gives first and last apart, as Forever does
mock.raid = { @RAID@ }
mock.inRaid, mock.encounter = false, false
mock.sent, mock.chat = {}, {}
local function Split(n) if not n then return nil end local f, l = n:match("^(%S+)%s+(.+)$") return f or n, l end
function UnitName(u)
  if u == "player" then return ME, MELAST end
  local i = type(u) == "string" and tonumber(u:match("^raid(%d+)$"))
  if i then return Split(mock.raid[i]) end
  return nil
end
function GetRealmName() return "Doomhowl" end
-- (v1.10) some players' computer clocks are off (by up to two hours here): time() is theirs, GetServerTime() the
-- server's, the same for everyone
local SKEW = @SKEW@
function time(t) if t then return os.time(t) end return math.floor(mock.now) + SKEW end
function GetServerTime() return math.floor(mock.now) end
function UnitClass() return CLASSNAME, CLASS, 3 end
function UnitInRaid(n) if not mock.inRaid then return nil end for i, x in ipairs(mock.raid) do if x == n or Split(x) == n then return i end end end
function IsInGuild() return true end
mock.guild = { @GUILD@ }
function GetGuildInfo(u) if u == "player" then return "Get Some Help", "Rank", RANK end end
function GetNumGuildMembers() return #mock.guild end
function GetGuildRosterInfo(i) local g = mock.guild[i] if g then return g[1], "Rank", g[2], 60, g[3], "", "", "", true, 0, g[4] end end
C_GuildInfo = { GuildRoster = function() end }
mock.gear = mock.gear or {}
function GetInventoryItemID(_, slot) if mock.gear[slot] then return mock.gear[slot] end if slot == 5 and CHEST > 0 then return CHEST end end
function GetInventoryItemLink(_, slot) local id = GetInventoryItemID("player", slot) return id and ("item:" .. id) or nil end
function IsInRaid() return mock.inRaid end
function IsInGroup() return mock.inRaid end
function GetNumGroupMembers() return mock.inRaid and #mock.raid or 0 end
mock.classes = mock.classes or {}
-- the raid list gives the first name only (Gargul resolves first names through the units on Forever): the full name
-- comes from UnitName("raidN")
function GetRaidRosterInfo(i) local c = mock.classes[mock.raid[i] or ""] return (Split(mock.raid[i])), 0, 1, 60, c and c[1] or "Hunter", c and c[2] or "HUNTER" end
function GetInstanceInfo() if mock.inRaid then return "Barrow Deeps", "raid", 9, "10 Player", 10 end return "Stormwind", "none", 0, "", 5 end
function IsEncounterInProgress() return mock.encounter end
function Ambiguate(n) return (n:match("^[^-]+")) end
function InCombatLockdown() return false end
function GetHitModifier() return 6 end
function GetSpellHitModifier() return 9 end
-- (v1.10) the game's rules for addon messages, strictly: 10 per prefix, then 1 a second (refused: 3); over 255
-- characters refused (2); none during a boss fight (11); a whisper needs a target. Sent: 0.
mock.allow, mock.refused = {}, { [2] = 0, [3] = 0, [6] = 0, [11] = 0 }
C_ChatInfo.SendAddonMessage = function(prefix, text, channel, target)
  local function No(code) mock.refused[code] = (mock.refused[code] or 0) + 1 return code end
  if type(text) ~= "string" or #text > 255 then return No(2) end
  if channel == "WHISPER" and not target then return No(6) end
  if mock.encounter then return No(11) end
  local a = mock.allow[prefix] or { n = 10, at = mock.now }
  a.n, a.at = math.min(10, a.n + (mock.now - a.at)), mock.now
  mock.allow[prefix] = a
  if a.n < 1 then return No(3) end
  a.n = a.n - 1
  mock.sent[#mock.sent + 1] = { prefix = prefix, text = text, channel = channel, target = target }
  return 0
end
function SendChatMessage(msg, channel) mock.chat[#mock.chat + 1] = { msg = msg, channel = channel } end
Enum.EncounterLootDropRollState = { NeedMainSpec = 0, NeedOffSpec = 1, Transmog = 2, Greed = 3, NoRoll = 4, Pass = 5 }
Enum.AddOnRestrictionState = { Inactive = 0, Activating = 1, Active = 2, Deactivating = 3 }
mock.rolls = {}
function GetLootRollItemLink(id) local r = mock.rolls[id] return r and r.link end
-- what the game lets you roll (Forever: texture, name, count, quality, bop, canNeed, canGreed, ...)
function GetLootRollItemInfo(id) local r = mock.rolls[id] if not r then return nil end return 134400, "x", 1, 4, true, r.canNeed ~= false, true, false end
mock.myRolls = {}
-- (v1.10) Need or Greed on a bind-on-pickup item asks first (the game's popup); the roll counts once confirmed
mock.confirming, mock.popups = {}, 0
function RollOnLoot(id, kind)
  if not mock.rolls[id] then error("no such roll") end
  if kind and kind > 0 and mock.rolls[id].bop ~= false then
    mock.confirming[id] = kind
    mock.popups = mock.popups + 1
    mock.fire("CONFIRM_LOOT_ROLL", id, kind)
    return
  end
  mock.myRolls[id] = kind; mock.fire("CANCEL_LOOT_ROLL", id)
end
function ConfirmLootRoll(id, kind)
  if mock.confirming[id] == nil then return end
  mock.confirming[id] = nil
  mock.myRolls[id] = kind or 1; mock.fire("CANCEL_LOOT_ROLL", id)
end
function StaticPopup_Hide(which) if which == "CONFIRM_LOOT_ROLL" and mock.popups > 0 then mock.popups = mock.popups - 1 end end
C_LootHistory = {
  GetSortedInfoForDrop = function(enc, list) return mock.lootInfo and mock.lootInfo[list] end,
  GetInfoForEncounter = function(enc) return { encounterName = "Amethrax" } end,
  GetSortedDropsForEncounter = function(enc) local out = {} for k in pairs(mock.lootInfo or {}) do out[#out + 1] = { lootListID = k } end return out end,
}
mock.lootMethod = "group"
C_PartyInfo = { GetLootMethod = function() return mock.lootMethod end }
-- the items
mock.itemData = { @ITEMS@ }
local gi, gii = C_Item.GetItemInfo, C_Item.GetItemInfoInstant
local SUBCLASS = { Cloth = 1, Leather = 2, Mail = 3, Plate = 4 }
local function Id(x) if type(x) == "string" then return tonumber(x:match("item:(%d+)")) or tonumber(x) end return tonumber(x) end
local function Info(x)
  local id = Id(x)
  local it = id and mock.itemData[id]
  if not it then return gi(x) end
  local link = "|cffa335ee|Hitem:" .. id .. "::::::::60:::::|h[" .. it[1] .. "]|h|r"
  return it[1], link, it[2], 60, 60, "Armor", it[4] or "Mail", 1, it[5] or "INVTYPE_CHEST", 134400, 100, 4, SUBCLASS[it[4] or "Mail"]
end
local function Instant(x)
  local id = Id(x)
  local it = id and mock.itemData[id]
  if it then return id, "Armor", it[4] or "Mail", it[5] or "INVTYPE_CHEST", 134400, 4, SUBCLASS[it[4] or "Mail"] end
  return gii(x)
end
C_Item.GetItemInfo, C_Item.GetItemInfoInstant = Info, Instant
GetItemInfo, GetItemInfoInstant = Info, Instant
C_Item.GetItemQualityByID = function(x) local it = mock.itemData[Id(x) or 0] return it and it[2] or 1 end
function GetItemStats(x) local it = mock.itemData[Id(x) or 0] return it and it[3] or {} end
function GetDetailedItemLevelInfo(x) return mock.itemData[Id(x) or 0] and 60 or nil end
C_Item.GetDetailedItemLevelInfo = GetDetailedItemLevelInfo
'''


def lua_list(xs):
    return ', '.join('"%s"' % x for x in xs)


def guild_rows():
    # the guild list writes them "First-Last"
    rows = []
    for name, rank, cname, ctok, _ in COPIES:
        rows.append('{ "%s", %d, "%s", "%s" }' % (whisper(name), rank, cname, ctok))
    for name, rank in OUTSIDE:
        rows.append('{ "%s", %d, "Warrior", "WARRIOR" }' % (whisper(name), rank))
    return ', '.join(rows)


def items_lua():
    """ITEMS: id -> (name, quality, stats[, armour subclass, equip slot]); chest mail when not said"""
    out = []
    for i, it in ITEMS.items():
        name, q, stats = it[0], it[1], it[2]
        st = ', '.join('%s = %d' % (k, v) for k, v in stats.items())
        extra = (', "%s", "%s"' % (it[3], it[4])) if len(it) > 3 else ''
        out.append('[%d] = { "%s", %d, { %s }%s }' % (i, name, q, st, extra))
    return ', '.join(out)


class Copy:
    def __init__(self, name, rank, cname, ctok, chest):
        self.name = name
        self.lua = L51.LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute(open(os.path.join(HERE, 'wowmock.lua')).read())
        skew = [0, 0, 3600, -5400, 7200, -2700][sum(map(ord, name)) % 6]
        setup = (SETUP.replace('@SKEW@', str(skew)).replace('@MELAST@', last(name)).replace('@ME@', first(name)).replace('@RANK@', str(rank)).replace('@CLASSNAME@', cname)
                 .replace('@CLASS@', ctok).replace('@CHEST@', str(chest)).replace('@RAID@', lua_list([full(t) for t in RAID]))
                 .replace('@GUILD@', guild_rows()).replace('@ITEMS@', items_lua()))
        self.lua.execute(setup)
        self.lua.execute('GHCLabsDB = { settings = { look = "classic", textSize = 0, cozyOnce = true } }')
        self.ns = self.lua.eval('{}')
        loader = self.lua.eval('''function(src, name, ns)
  local f, e = loadstring(src, "@" .. name)
  if not f then mock.err("load " .. name, e) return end
  mock.call("run " .. name, f, "GHCLabs", ns)
end''')
        toc = [l.strip().replace('\\', '/') for l in open(os.path.join(ROOT, 'GHCLabs.toc'))
               if l.strip() and not l.startswith('#')]
        for f in toc:
            loader(open(os.path.join(ROOT, f), encoding='utf-8').read(), f, self.ns)
        self.sent_seen = 0
        self.lua.execute('mock.fire("ADDON_LOADED", "GHCLabs"); mock.fire("PLAYER_LOGIN"); mock.fire("PLAYER_ENTERING_WORLD", true, false)')
        # (Update 7) raid chat is off unless an officer turns it on; these copies test what it says, so it's on
        self.lua.eval('function(FT) FT.S.raidChat = true end')(self.ns)
        # (Update 19) these copies test the group-loot call flow (the loot window, Not for me, the calls), which the
        # mug turns off: it stays in the code behind FT.FEATURES.mug, so it's tested with the mug off. The mug's own
        # messages between copies have their scene ("The mug") at the end.
        self.lua.eval('function(FT) FT.FEATURES.mug = false end')(self.ns)

    def ev(self, code):
        """run Lua with FT as `FT` and return its result"""
        return self.lua.eval('function(FT) ' + code + ' end')(self.ns)

    def run(self, secs):
        self.lua.eval('function(s) mock.run(s, 0.1) end')(secs)

    def fire(self, *args):
        self.lua.eval('function(...) mock.fire(...) end')(*args)

    def chat(self):
        return [(c['channel'], c['msg']) for c in self.lua.eval('mock.chat').values()]

    def prints(self):
        return [re.sub(r'\|c\w{8}|\|r', '', p) for p in self.lua.eval('mock.prints').values()]

    def errors(self):
        return list(self.lua.eval('mock.errors').values())


class Duo:
    def __init__(self):
        self.copies = [Copy(*c) for c in COPIES]
        self.by = {c.name: c for c in self.copies}
        self.delivered = 0
        self.fails = []

    def __getitem__(self, name):
        return self.by[name]

    def deliver(self):
        """carry every new addon message to who would get it in the game"""
        moved = True
        while moved:
            moved = False
            for c in self.copies:
                sent = list(c.lua.eval('mock.sent').values())
                for m in sent[c.sent_seen:]:
                    moved = True
                    self.delivered += 1
                    sender = full(c.name)
                    ch = m['channel']
                    if ch == 'WHISPER':
                        # only "First-Last" reaches anyone (a wrong spelling goes nowhere, as in the game)
                        for o in self.copies:
                            if whisper(o.name) == str(m['target'] or ''):
                                o.fire('CHAT_MSG_ADDON', m['prefix'], m['text'], 'WHISPER', sender)
                            elif first(o.name) == re.split(r'[- ]', str(m['target'] or ''))[0]:
                                self.misspelt = getattr(self, 'misspelt', 0) + 1
                    else:
                        for o in self.copies:
                            if ch in ('RAID', 'PARTY') and not o.lua.eval('mock.inRaid'):
                                continue
                            o.fire('CHAT_MSG_ADDON', m['prefix'], m['text'], ch, sender)
                c.sent_seen = len(sent)

    def tick(self, secs=1.0, step=0.5):
        t = 0.0
        while t < secs:
            for c in self.copies:
                c.run(step)
            self.deliver()
            t += step

    def all(self, code):
        for c in self.copies:
            c.ev(code)

    def check(self, ok, what):
        print(('  ok    ' if ok else '  FAIL  ') + what)
        if not ok:
            self.fails.append(what)

    def scene(self, title):
        print('\n' + title)


def raid_chat(c):
    return [m for ch, m in c.chat() if ch == 'RAID']


def main():
    d = Duo()
    jay, vexx, shivv = d['Jay'], d['Vexx'], d['Shivv']
    # Jay records the whole night (/ghc record): tools/test/replay.py plays it back afterwards
    jay.ev('FT.Rec.Start()')

    d.scene('Logging in: hellos and gear')
    d.tick(25)
    for c in d.copies:
        n = c.ev('return FT.Roster.Count()')
        d.check(n == 3, '%s hears all three copies (%d)' % (c.name, n))
    d.check(jay.ev('return FT.db.gear.Vexx ~= nil and FT.db.gear.Vexx.slots[5] == 30001'), "Jay has Vexx's gear (the chest he wears)")
    d.check(jay.ev('return FT.Officers.IsMe()') and not vexx.ev('return FT.Officers.IsMe()'), 'Jay is an officer, Vexx is not')
    d.check(jay.ev('FT.Team.Dirty(); FT.Team.Sync(true); return FT.Data.live'), "Jay's copy runs on the live guild, not the sample")

    d.scene('Message check')
    jay.ev('FT.MessageCheck.Show()')
    jay.ev('FT.MessageCheck.Ping()')
    d.tick(3)
    log = jay.ev('local t = {} for _, fs in ipairs(FT.MessageCheck.Frame().lines) do t[#t + 1] = fs:GetText() or "" end return table.concat(t, "\\n")')
    d.check('Vexx' in log and 'Shivv' in log and 'Has it' in log, 'Who has GHCLabs? lists Vexx and Shivv')
    jay.ev('FT.MessageCheck.Send("can you all see this")')
    d.tick(3)
    d.check(any('can you all see this' in p for p in vexx.prints()), 'Vexx sees the line in chat')
    log = jay.ev('local t = {} for _, fs in ipairs(FT.MessageCheck.Frame().lines) do t[#t + 1] = fs:GetText() or "" end return table.concat(t, "\\n")')
    d.check(log.count('Got it') >= 2, "Jay's window lists \"Got it\" from both raiders")

    d.scene('Specs: lock and unlock')
    vexx.ev('FT.Team.SetMySpec("marksmanship-hunter"); FT.Team.LockSpec()')
    shivv.ev('FT.Team.SetMySpec("marksmanship-hunter"); FT.Team.LockSpec()')
    d.tick(3)
    d.check(jay.ev('local s, l = FT.Team.SpecOf("Vexx") return s == "marksmanship-hunter" and l'), "Jay sees Vexx's spec, locked")
    jay.ev('FT.Team.UnlockSpec("Vexx")')
    d.tick(3)
    d.check(vexx.ev('return FT.Team.MyLock() == nil'), "Jay's unlock reaches Vexx")
    vexx.ev('FT.Team.LockSpec()')
    d.tick(3)

    d.scene('Into the raid: the roster')
    for c in d.copies:
        c.lua.execute('mock.inRaid = true')
        c.fire('GROUP_ROSTER_UPDATE')
    d.tick(5)
    d.check(jay.ev('return FT.Team.IsLead("raid")'), "Jay's copy runs the raid")
    jay.ev('''local R = FT.RaidRoster
      local key = R.Key()
      R.AddFirst("Vexx", key); R.AddFirst("Shivv", key); R.AddFirst("Jay", key)
      local r = R.Get(key)
      R.SetAll(r and r.g or {}, key)''')
    d.tick(4)
    where = vexx.ev('local w = FT.RaidRoster.Where("Vexx", FT.RaidRoster.Key()) return tostring(w)')
    d.check(where not in ('nil', '0', 'false'), 'Vexx sees where he is on the shared roster (%s)' % where)

    d.scene('A boss fight holds messages')
    for c in d.copies:
        c.lua.execute('mock.encounter = true')
        c.fire('ENCOUNTER_START', 1, 'Amethrax', 9, 10)
    jay.ev('FT.MessageCheck.Send("during the fight")')
    d.tick(3)
    d.check(not any('during the fight' in p for p in vexx.prints()), 'nothing arrives during the fight')
    for c in d.copies:
        c.lua.execute('mock.encounter = false')
        c.fire('ENCOUNTER_END', 1, 'Amethrax', 9, 10, 1)
    d.tick(4)
    d.check(any('during the fight' in p for p in vexx.prints()), 'it arrives after the kill')

    roll_id = [100]
    list_id = [5]

    def drop(item, approve=None):
        roll_id[0] += 1
        link = '|cnIQ4:|Hitem:%d::::::::60:::::|h[%s]|h|r' % (item, ITEMS[item][0])
        for c in d.copies:
            c.ev('mock.rolls[%d] = { link = "%s" }' % (roll_id[0], link.replace('"', '\\"')))
            c.fire('START_LOOT_ROLL', roll_id[0], 60000)
        d.tick(3)
        # a close call waits for an officer: Jay takes the advisor's pick
        if jay.ev('local e = FT.Calls.Find(%d) return e and e.status == "waiting"' % item):
            if approve:
                jay.ev('FT.Calls.Approve(%d, "%s")' % (item, approve))
            else:
                jay.ev('local e = FT.Calls.Find(%d) FT.Calls.Approve(%d, FT.Calls.Choice(e))' % (item, item))
            d.tick(3)
        return link

    def won(item, winner, rolls):
        """the game's loot history: rolls = [(name, state)] (state 0 Need, 5 Pass); winner may be None"""
        list_id[0] += 1
        link = '|cnIQ4:|Hitem:%d::::::::60:::::|h[%s]|h|r' % (item, ITEMS[item][0])
        infos = ', '.join('{ playerName = "%s", playerClass = "HUNTER", state = %d, roll = %d, isWinner = %s }'
                          % (n, s, 60 if n == winner else 20, 'true' if n == winner else 'false') for n, s in rolls)
        w = ('winner = { playerName = "%s" }' % full(winner)) if winner else 'allPassed = true'
        for c in d.copies:
            c.lua.execute('mock.lootInfo = { [%d] = { itemHyperlink = "%s", rollInfos = { %s }, %s } }'
                          % (list_id[0], link.replace('"', '\\"'), infos, w))
            c.fire('LOOT_HISTORY_UPDATE_DROP', 3000 + list_id[0], list_id[0])
        d.tick(3)

    d.scene('Epic 1: a clear call')
    drop(40001)
    if os.environ.get('DUO_DEBUG'):
        print(jay.ev('''local e = FT.Calls.Find(40001) if not e then return "no call" end
          local t = { e.status .. " who=" .. tostring(e.who) .. " pick=" .. tostring(e.pick) .. " roll=" .. tostring(e.roll and table.concat(e.roll, "+")) }
          for _, r in ipairs(e.rank or {}) do t[#t + 1] = r.who .. " " .. tostring(r.total or r.excluded) .. " up=" .. tostring(r.up) end
          return table.concat(t, " | ")'''))
        print(raid_chat(jay))
    rc = raid_chat(jay)
    d.check(any('hold your roll' in m for m in rc), 'raid chat: the first-epic reminder')
    d.check(any('goes to Vexx' in m and 'Grats' in m for m in rc), 'raid chat: "goes to Vexx. Grats" (Vexx has the weak chest)')
    v = vexx.ev('local e = FT.LootWin.Shown() return e and FT.LootWin.RaiderView(e).mine or ""')
    d.check('yours' in (v or ''), "Vexx's window: \"It's yours: click Need\"")
    s = shivv.ev('local e = FT.LootWin.Shown() local v = e and FT.LootWin.RaiderView(e) return v and (v.state .. " " .. tostring(v.who)) or ""')
    d.check(s == 'going Vexx', "Shivv's window: going to Vexx (%s)" % s)
    d.check(any('you got' in p and 'Grats' in p for p in vexx.prints()), "Vexx's private line: you got it, grats")
    d.check(any('You were #' in p and 'went to Vexx' in p for p in shivv.prints()), "Shivv's private line: his place, and why")
    d.check(jay.ev('local e = FT.Calls.Find(40001) local r = e and FT.Advisor.Explain(40001, e.rank) or {rows={}} for _, x in ipairs(r.rows) do if x.who == "Brakk" then return table.concat(x.detail, " "):find("no addon") ~= nil end end return false'),
            "Jay's Why marks Brakk \"no addon\"")
    won(40001, 'Vexx', [('Vexx', 0), ('Shivv', 5), ('Jay', 5)])
    d.check(jay.ev('return FT.Factors.Wait("Vexx")') == 0, "Vexx's wait starts over after his win")

    d.scene('Epic 2: the named raider clicks Pass')
    drop(40002, approve='Shivv')
    rc = raid_chat(jay)
    first = [m for m in rc if 'Chestguard' in m]
    d.check(any('goes to Shivv' in m for m in first), 'raid chat names Shivv for epic 2 (%s)' % (first[-1] if first else '-'))
    # Shivv's window: Pass (he's the one named, so it says he doesn't want it)
    shivv.ev('local e = FT.LootWin.Shown() FT.LootWindow.Draw() FT.LootWin.Roll(e, "pass")')
    d.tick(3)
    rc = raid_chat(jay)
    d.check(any('Shivv said not for me' in m for m in rc), 'raid chat: "Shivv said not for me."')
    after = [m for m in rc if 'Chestguard' in m][-1:]
    d.check(bool(after) and 'Shivv' not in after[0] and ('goes to' in after[0] or 'roll Need' in after[0]), 'raid chat: it goes to someone else (%s)' % (after[0] if after else '-'))
    v = shivv.ev('local e = FT.LootWin.Shown() return e and FT.LootWin.RaiderView(e).mine or ""')
    d.check('not for me' in (v or '').lower(), "Shivv's window: \"You said not for me: click Pass\"")
    nxt = 'Vexx' if after and 'Vexx' in after[0] else 'Brakk'
    won(40002, nxt, [(nxt, 0), ('Shivv', 5)])
    d.check(jay.ev('local p = FT.db.passes and FT.db.passes.Shivv return p ~= nil and #p > 0'), "Shivv's Not for me is noted as a pass")

    d.scene('Epic 3: the wrong raider wins')
    drop(40003)
    rc = raid_chat(jay)
    call = [m for m in rc if 'Mail of the Pack' in m and 'goes to' in m]
    target = 'Vexx' if call and 'goes to Vexx' in call[-1] else 'Shivv'
    wrong = 'Shivv' if target == 'Vexx' else 'Vexx'
    won(40003, wrong, [(wrong, 0), (target, 5)])
    d.check(any('please trade it' in m for m in raid_chat(jay)) or any('please trade it' in p for p in jay.prints()),
            '%s won it instead of %s: the trade line' % (wrong, target))
    d.check(jay.ev('return FT.Factors.Owes("%s") ~= nil' % wrong), '%s owes a trade until it\'s done' % wrong)
    d[wrong].ev('FT.Comm.Send(table.concat({ "X", tostring(FT.Time()), "40003", "%s" }, "\\t"), "RAID")' % target)
    d.tick(3)
    d.check(jay.ev('return FT.Factors.Owes("%s") == nil' % wrong), 'the trade clears it')

    d.scene('Epic 4: everyone passes')
    drop(40004)
    rc = raid_chat(jay)
    call = [m for m in rc if 'Ringmail' in m and 'goes to' in m]
    pick = 'Vexx' if call and 'goes to Vexx' in call[-1] else ('Shivv' if call else None)
    d.check(pick is not None, 'epic 4 is called (%s)' % (call[-1] if call else '-'))
    if pick:
        won(40004, None, [('Vexx', 5), ('Shivv', 5), ('Jay', 5)])
        rc = raid_chat(jay)
        if os.environ.get('DUO_DEBUG'): print(jay.ev('''local _, _, rank = FT.Advisor.Pick(40004) local t = {} for _, r in ipairs(rank) do t[#t + 1] = r.who .. " " .. tostring(r.total or r.excluded) end return table.concat(t, " | ")'''))
        if os.environ.get('DUO_DEBUG'): print(rc[-3:], jay.prints()[-3:], jay.ev('for _, x in ipairs(FT.Loot.AllDrops()) do if x.itemID == 40004 then return tostring(x.allPassed) .. " expect=" .. tostring(x.expect) .. " next=" .. tostring(x.nextUp) .. " said=" .. tostring(x.nextSaid) end end return "no drop"'))
        d.check(any('passed on' in m and 'loot it from the boss' in m for m in rc), 'raid chat: the next in line loots it')
        d.check(not any('disenchant' in m for m in rc), 'nobody is asked to disenchant it')

    d.scene('Epic 5: an officer changes the call')
    drop(40005)
    rc = raid_chat(jay)
    call = [m for m in rc if 'Hauberk' in m and 'goes to' in m]
    pick = 'Vexx' if call and 'goes to Vexx' in call[-1] else 'Shivv'
    other = 'Shivv' if pick == 'Vexx' else 'Vexx'
    jay.ev('FT.Calls.Approve(40005, "%s")' % other)
    d.tick(3)
    rc = raid_chat(jay)
    d.check(any('change of call' in m and other in m for m in rc), 'raid chat: "change of call" to %s' % other)
    v = d[other].ev('local e = FT.LootWin.Shown() local x = e and FT.LootWin.RaiderView(e) return x and x.state .. " " .. tostring(x.who) or ""')
    d.check(v == 'going %s' % other, "%s's window shows the new call (%s)" % (other, v))

    d.scene('The end of the night')
    for c in d.copies:
        c.lua.execute('mock.inRaid = false')
        c.fire('GROUP_ROSTER_UPDATE')
    d.tick(2)
    d.check(any('tonight' in p and 'went out' in p for p in shivv.prints()), "Shivv's end-of-night line")

    d.scene("Raid-Helper: a pasted event becomes everyone's roster")
    start = int(jay.ev('return FT.Time()')) + 2 * 86400
    ups = ','.join('{"className":"%s","specName":"%s","roleName":"%s","name":"%s","userId":"%d","position":%d,"status":"primary"}' % x
                   for x in [('Mage', 'Arcane', 'Ranged', 'jay', 901, 1), ('Hunter', 'Marksmanship', 'Ranged', 'Vexx', 902, 2),
                             ('Hunter', 'Marksmanship', 'Ranged', 'shivv', 903, 3), ('Bench', 'Bench', 'Bench', 'Brakk', 904, 4)])
    ev_json = '{"signUps":[%s],"id":"1576407736436924448","startTime":%d}' % (ups, start)
    jay.lua.globals().RHJSON = ev_json
    jay.ev('FT.RHWin.Show("hyjal"); FT.RHWin.Paste(RHJSON)')
    d.check(jay.ev('return FT.RHWin.ev ~= nil'), 'the first paste asks Jay to look over the names')
    jay.ev('FT.RHWin.Build()')
    d.tick(6)
    for c in (vexx, shivv):
        w = c.ev('return tostring(FT.RaidRoster.Where("%s", "hyjal"))' % c.name)
        d.check(w not in ('nil', '0'), "%s sees he's in a group for Hyjal (%s)" % (c.name, w))
        d.check(c.ev('local e = FT.db.shared.event return e and e.start == %d and e.key == "hyjal"' % start), "%s's copy has the raid's start" % c.name)
    d.check(vexx.ev('return tostring(FT.RaidRoster.Where("Brakk", "hyjal"))') == '0', "Raid-Helper's bench (Brakk, no addon) is on the bench")
    d.check(shivv.ev('local l = FT.db.shared.dlinks return l and l["903"] and l["903"].n == "Shivv"'), "the names Jay matched reach the other copies")
    d.check(any('roster is up' in m for ch, m in jay.chat() if ch == 'GUILD'), 'guild chat: the roster is up')
    jay.ev('FT.RHWin.Show("hyjal"); FT.RHWin.Paste(RHJSON)')
    d.check(jay.ev('return FT.RHWin.ev == nil and not FT.RHWin.Frame():IsShown()'), 'the next paste builds it in one step')
    d.check(sum(1 for ch, m in jay.chat() if ch == 'GUILD' and 'roster is up' in m) == 1, 'and guild chat hears it once')

    d.scene('The launch reset')
    before = vexx.ev('return #FT.db.drops')
    d.check(before > 0, 'Vexx has drops from tonight (%d)' % before)
    d.check(jay.ev('return FT.LaunchReset.Run()'), 'Jay (a guild leader) runs the launch reset')
    d.tick(3)
    for c in d.copies:
        d.check(c.ev('return #FT.db.drops == 0 and #FT.db.kills == 0'), "%s's loot history is cleared" % c.name)
    d.check(vexx.ev('return FT.Team.MyLock() ~= nil'), "Vexx's spec lock stays")
    d.check(vexx.ev('return tostring(FT.RaidRoster.Where("Vexx", "hyjal"))') not in ('nil', '0'), 'the rosters stay')
    d.check(not vexx.ev('return FT.LaunchReset.Run()'), "a raider can't run it")
    # a copy that was offline catches it when it logs in
    ts = jay.ev('return FT.db.shared.launch.ts')
    shivv.ev('FT.db.shared.launch = nil; FT.db.launchDone = nil; FT.db.shared.stamp = %d; FT.db.drops = { { itemID = 1, time = %d } }' % (ts - 50, ts - 100))
    shivv.ev('FT.Roster.Hello("GUILD", true)')
    d.tick(12)
    if os.environ.get('DUO_DEBUG'): print(shivv.ev('return #FT.db.drops .. " done=" .. tostring(FT.db.launchDone) .. " stamp=" .. tostring(FT.Share.Stamp())'), [m['text'][:40] for m in list(jay.lua.eval('mock.sent').values())[-8:]])
    d.check(shivv.ev('return #FT.db.drops == 0 and (FT.db.launchDone or 0) >= %d' % (ts - 1)), 'a copy that was offline clears when it logs in')

    d.scene('The recorder')
    counts = jay.ev('''local n = {} for _, e in ipairs(FT.db.rec.list) do n[e.e] = (n[e.e] or 0) + 1 end
      return (n.START_LOOT_ROLL or 0) .. "," .. (n.SENT or 0) .. "," .. (n.LOOT_HISTORY_UPDATE_DROP or 0) .. "," .. (n.CHAT_MSG_ADDON or 0)''')
    r, s_, h, a = [int(x) for x in counts.split(',')]
    d.check(r > 0 and s_ > 0 and h > 0 and a > 0, 'Jay\'s recording has the rolls, the loot history, what he sent and heard (%s)' % counts)
    out = os.environ.get('GHC_REC_OUT', '/tmp/ghclabs-recording.lua')
    src = jay.ev('''local function S(v)
        local t = type(v)
        if t == "string" then return string.format("%q", v) end
        if t == "number" or t == "boolean" then return tostring(v) end
        if t ~= "table" then return "nil" end
        local out = {}
        for k, x in pairs(v) do
          local key = type(k) == "number" and ("[" .. k .. "]") or ("[" .. string.format("%q", tostring(k)) .. "]")
          out[#out + 1] = key .. " = " .. S(x)
        end
        return "{ " .. table.concat(out, ", ") .. " }"
      end
      FT.Rec.Stop()
      return "GHCLabsDB = { [\\"rec\\"] = " .. S(FT.db.rec) .. " }"''')
    open(out, 'w').write(src)
    d.check(os.path.getsize(out) > 1000, 'the recording saved like the game saves it (%s)' % out)

    # (Update 19) the mug: an officer starts a master-loot roll; every copy learns who's rolling, the listed one's mug
    # glows; the roll's end clears them
    d.scene('The mug')
    for c in d.copies:
        c.ev('FT.FEATURES.mug = true; FT.Calls.list = {}; FT.LootWin.Clear(); mock.inRaid = true')
    jay, vexx, shivv = d['Jay'], d['Vexx'], d['Shivv']
    jay.ev('FT.ML.Start(40002, nil, { { who = "Vexx", bonus = 10 } }, false)')
    d.tick(2)
    d.check(vexx.ev('local w = FT.ML.watch return w and w.mine and w.myBonus == 10') is True, "Vexx's copy knows he's on the roll, +10")
    d.check(shivv.ev('local w = FT.ML.watch return w and not w.mine and w.names[1] == "Vexx"') is True, "Shivv's copy knows Vexx is rolling")
    d.check(vexx.ev('local m = FT.Mug.Frame() return m and m:IsShown() and m.glow:IsShown()') is True, "Vexx's mug is up and glowing")
    d.check(shivv.ev('local m = FT.Mug.Frame() return m and m:IsShown() and not m.glow:IsShown()') is True, "Shivv's mug is up, not glowing")
    rw = [m for ch, m in jay.chat() if m.startswith('ROLL ')]
    d.check(len(rw) == 1, 'one roll call went out (%d)' % len(rw))
    for c in d.copies:
        c.fire('CHAT_MSG_SYSTEM', 'Vexx rolls 64 (1-100)')
    d.check(vexx.ev('return FT.ML.watch and FT.ML.watch.rolls.Vexx') == 64, "Vexx's card counted his roll")
    jay.ev('FT.ML.Give("Vexx")')
    d.tick(2)
    d.check(vexx.ev('return FT.ML.watch == nil') is True and shivv.ev('return FT.ML.watch == nil') is True, 'Give cleared the roll on every copy')
    d.check(vexx.ev('local m = FT.Mug.Frame() return not (m and m:IsShown())') is True, "Vexx's mug went away")
    for c in d.copies:
        c.ev('FT.FEATURES.mug = false; mock.inRaid = false')

    d.scene('Errors')
    for c in d.copies:
        errs = c.errors()
        d.check(not errs, '%s: no Lua errors' % c.name)
        for e in errs[:5]:
            print('        ' + e.split('\n')[0][:300])

    print('\n%d messages carried between copies. %s' % (d.delivered, 'ALL GOOD' if not d.fails else '%d FAILED' % len(d.fails)))
    sys.exit(1 if d.fails else 0)


if __name__ == '__main__':
    main()
