#!/usr/bin/env python3
"""A whole raid of GHCLabs copies over whole raid nights, with the mess a real night has.

Sixteen copies of the addon (two officers, Jay and Sarge, and fourteen raiders across every armour type) plus four
raiders without it, each copy its own Lua world with its own fake game. Every addon message is carried to whoever
would get it, late: most within a second, some after a few. Each night: log in, lock specs, Jay pastes the
Raid-Helper sign-ups, then boss after boss with an epic or two each. Raiders behave like raiders: the named one
mostly clicks Need, sometimes says Not for me, sometimes someone else needs by mistake (and trades it after), a
raider drops for a boss, an officer leaves mid-roll and comes back, now and then nobody needs at all.

Checked on every drop, on every copy that was there for it:
  - every copy agrees who it went to (the same call everywhere)
  - one copy runs it: no two copies announce the same call in raid chat
  - the named raider's window says it's theirs; everyone else's names them
  - nobody gets a second epic in a night while someone else could use it
And every night: no Lua errors anywhere, and no copy spends too long on a drop (the lag budget).

Usage: python3 tools/test/raidsim.py [addon root] [--nights 2] [--seed 7] [--lost 0.0] [--quiet]
  --lost: a share of messages that never arrive (0 by default; the game doesn't lose them, but try it).
Exit code 1 if anything failed.
"""
import argparse
import os
import random
import re
import sys
import time as wall

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ap = argparse.ArgumentParser()
ap.add_argument('root', nargs='?', default='.')
ap.add_argument('--nights', type=int, default=2)
ap.add_argument('--seed', type=int, default=7)
ap.add_argument('--lost', type=float, default=0.0)
ap.add_argument('--quiet', action='store_true')
ap.add_argument('--forty', action='store_true', help="Onyxia's size: 24 copies, 4 guildies without it, 12 pugs")
A = ap.parse_args()
sys.argv = [sys.argv[0], A.root]
import duo  # noqa: E402

duo.ROOT = A.root
RNG = random.Random(A.seed)
LAG_MS = 60          # the most one copy may spend on one drop's roll window opening
REALM = duo.REALM

# name, guild rank, class name, class token, spec, armour
PEOPLE = [
    ('Jay', 1, 'Hunter', 'HUNTER', 'marksmanship-hunter', 'Mail'),
    ('Sarge', 0, 'Paladin', 'PALADIN', 'protection-paladin', 'Plate'),
    ('Vexx', 4, 'Hunter', 'HUNTER', 'marksmanship-hunter', 'Mail'),
    ('Shivv', 4, 'Rogue', 'ROGUE', 'combat-rogue', 'Leather'),
    ('Kragg', 4, 'Warrior', 'WARRIOR', 'fury-warrior', 'Plate'),
    ('Ironhide', 4, 'Warrior', 'WARRIOR', 'protection-warrior', 'Plate'),
    ('Mendi', 4, 'Priest', 'PRIEST', 'holy-priest', 'Cloth'),
    ('Hexxa', 4, 'Warlock', 'WARLOCK', 'destruction-warlock', 'Cloth'),
    ('Frostbyte', 4, 'Mage', 'MAGE', 'frost-mage', 'Cloth'),
    ('Totemz', 4, 'Shaman', 'SHAMAN', 'restoration-shaman', 'Mail'),
    ('Stormfist', 4, 'Shaman', 'SHAMAN', 'enhancement-shaman', 'Mail'),
    ('Bloomz', 4, 'Druid', 'DRUID', 'restoration-druid', 'Leather'),
    ('Nightshiv', 4, 'Rogue', 'ROGUE', 'combat-rogue', 'Leather'),
    ('Lightwell', 4, 'Paladin', 'PALADIN', 'holy-paladin', 'Plate'),
    ('Gloomz', 4, 'Warlock', 'WARLOCK', 'affliction-warlock', 'Cloth'),
    ('Arrowyn', 4, 'Hunter', 'HUNTER', 'marksmanship-hunter', 'Mail'),
]
duo.FIRST['Vexx2'] = 'Vexx'
NO_ADDON = [('Vexx2', 'Hunter', 'HUNTER', 'Mail'), ('Faithe', 'Priest', 'PRIEST', 'Cloth'),
            ('Barkhide', 'Druid', 'DRUID', 'Leather'), ('Gutsnare', 'Hunter', 'HUNTER', 'Mail')]
# (v1.10) Onyxia: forty in the raid, a dozen of them pugs from outside the guild
PUGS = []
RKEY = 'ony' if A.forty else 'hyjal'
if A.forty:
    PEOPLE += [
        ('Grimbear', 4, 'Druid', 'DRUID', 'restoration-druid', 'Leather'),
        ('Jolly', 4, 'Rogue', 'ROGUE', 'combat-rogue', 'Leather'),
        ('Kwoolwhip', 4, 'Warrior', 'WARRIOR', 'protection-warrior', 'Plate'),
        ('Love', 4, 'Druid', 'DRUID', 'restoration-druid', 'Leather'),
        ('Nykon', 4, 'Mage', 'MAGE', 'frost-mage', 'Cloth'),
        ('Jelly', 1, 'Rogue', 'ROGUE', 'combat-rogue', 'Leather'),
        ('Bladeguard', 4, 'Paladin', 'PALADIN', 'protection-paladin', 'Plate'),
        ('Zhanshi', 4, 'Priest', 'PRIEST', 'holy-priest', 'Cloth'),
    ]
    NO_ADDON += [('Chud', 'Shaman', 'SHAMAN', 'Mail'), ('Pingu', 'Paladin', 'PALADIN', 'Plate'),
                 ('Kolox', 'Warrior', 'WARRIOR', 'Plate'), ('Pandinha', 'Hunter', 'HUNTER', 'Mail')]
    for i, (cn, ct, ar) in enumerate([('Mage', 'MAGE', 'Cloth'), ('Warlock', 'WARLOCK', 'Cloth'), ('Rogue', 'ROGUE', 'Leather'),
                                      ('Warrior', 'WARRIOR', 'Plate'), ('Hunter', 'HUNTER', 'Mail'), ('Priest', 'PRIEST', 'Cloth'),
                                      ('Druid', 'DRUID', 'Leather'), ('Shaman', 'SHAMAN', 'Mail'), ('Paladin', 'PALADIN', 'Plate'),
                                      ('Mage', 'MAGE', 'Cloth'), ('Warrior', 'WARRIOR', 'Plate'), ('Rogue', 'ROGUE', 'Leather')]):
        PUGS.append(('Pug%s' % 'abcdefghijkl'[i], cn, ct, ar))
    # a pug who shares a first name with a guildie
    duo.FIRST['Kragg2'] = 'Kragg'
    PUGS[3] = ('Kragg2', 'Warrior', 'WARRIOR', 'Plate')
MAIN = {'Plate': 'ITEM_MOD_STRENGTH_SHORT', 'Mail': 'ITEM_MOD_AGILITY_SHORT', 'Leather': 'ITEM_MOD_AGILITY_SHORT',
        'Cloth': 'ITEM_MOD_INTELLECT_SHORT'}
HEALERS = {'holy-priest', 'restoration-shaman', 'restoration-druid', 'holy-paladin'}
SLOTS = [(5, 'INVTYPE_CHEST', 'chest'), (7, 'INVTYPE_LEGS', 'legs')]

# the items: what everyone wears now (chest and legs), and the night's drops
ITEMS = {}
WORN = {}
nid = [30000]


def item(name, armour, equip, main, power, quality):
    nid[0] += 1
    stats = {main: power, 'ITEM_MOD_STAMINA_SHORT': power // 2}
    if main == 'ITEM_MOD_INTELLECT_SHORT':
        stats['ITEM_MOD_SPIRIT_SHORT'] = power // 3
    ITEMS[nid[0]] = (name, quality, stats, armour, equip)
    return nid[0]


for p in PEOPLE:
    main = 'ITEM_MOD_INTELLECT_SHORT' if p[4] in HEALERS else MAIN[p[5]]
    WORN[p[0]] = {slot: item('%s %s' % (p[0], word), p[5], equip, main, RNG.randint(14, 30), 3) for slot, equip, word in SLOTS}

DROPS = []
for n in range(A.nights * 12):
    armour = RNG.choice(['Plate', 'Mail', 'Leather', 'Cloth'])
    slot, equip, word = RNG.choice(SLOTS)
    main = RNG.choice([MAIN[armour], 'ITEM_MOD_INTELLECT_SHORT']) if armour != 'Cloth' else 'ITEM_MOD_INTELLECT_SHORT'
    DROPS.append(item('Epic %s %d' % (word, n + 1), armour, equip, main, RNG.randint(30, 40), 4))

duo.ITEMS = ITEMS
duo.COPIES = [(p[0], p[1], p[2], p[3], 0) for p in PEOPLE]
duo.OUTSIDE = [(o[0], 4) for o in NO_ADDON]
duo.RAID = [p[0] for p in PEOPLE] + [o[0] for o in NO_ADDON] + [g[0] for g in PUGS]
SPEC = {p[0]: p[4] for p in PEOPLE}
CLASSES = {p[0]: (p[2], p[3]) for p in PEOPLE}
CLASSES.update({o[0]: (o[1], o[2]) for o in NO_ADDON})
CLASSES.update({g[0]: (g[1], g[2]) for g in PUGS})
ARMOUR = {p[0]: p[5] for p in PEOPLE}
ARMOUR.update({o[0]: o[3] for o in NO_ADDON})
ARMOUR.update({g[0]: g[3] for g in PUGS})


class Raid:
    def __init__(self):
        self.copies = []
        for p in PEOPLE:
            c = duo.Copy(p[0], p[1], p[2], p[3], 0)
            c.lua.execute('mock.gear = { [5] = %d, [7] = %d }' % (WORN[p[0]][5], WORN[p[0]][7]))
            cls = ', '.join('["%s"] = { "%s", "%s" }' % (n, v[0], v[1]) for n, v in CLASSES.items())
            c.lua.execute('mock.classes = { %s }' % cls)
            c.online = True
            c.sent_seen = 0
            self.copies.append(c)
        self.by = {c.name: c for c in self.copies}
        self.pending = []      # (deliver at, sender, message)
        self.clock = 0.0
        self.delivered = 0
        self.lost = 0
        self.fails = []
        self.checks = 0
        self.misspelt = 0

    def check(self, ok, what):
        self.checks += 1
        if not ok:
            self.fails.append(what)
            print('  FAIL  ' + what)
        elif not A.quiet:
            print('  ok    ' + what)

    def collect(self):
        for c in self.copies:
            sent = list(c.lua.eval('mock.sent').values())
            for m in sent[c.sent_seen:]:
                if not c.online:
                    continue
                r = RNG.random()
                delay = 0.1 + RNG.random() * 0.8 if r < 0.85 else (1.0 + RNG.random() * 2 if r < 0.98 else 3 + RNG.random() * 3)
                self.pending.append((self.clock + delay, c.name, dict(m)))
            c.sent_seen = len(sent)

    def deliver(self):
        due = [p for p in self.pending if p[0] <= self.clock]
        self.pending = [p for p in self.pending if p[0] > self.clock]
        due.sort(key=lambda p: p[0])
        for _, sender_name, m in due:
            sender = duo.full(sender_name)
            ch = m['channel']
            targets = []
            if ch == 'WHISPER':
                # only "First-Last" reaches anyone, as in the game (Gargul whispers that way on Forever)
                targets = [o for o in self.copies if duo.whisper(o.name) == str(m['target'] or '')]
                # spelt right but to a raider without the addon: nobody to get it, as in the game (not a fault)
                known = [t for t in duo.RAID if duo.whisper(t) == str(m['target'] or '')]
                if not targets and not known:
                    self.misspelt += 1
                    if os.environ.get('RS_WHISPER'):
                        print('   whisper nowhere: %s -> %r: %s' % (sender_name, m['target'], m['text'][:40]))
            else:
                for o in self.copies:
                    if ch in ('RAID', 'PARTY') and not o.lua.eval('mock.inRaid'):
                        continue
                    targets.append(o)
            for o in targets:
                if not o.online:
                    continue
                if A.lost and RNG.random() < A.lost:
                    self.lost += 1
                    continue
                self.delivered += 1
                o.fire('CHAT_MSG_ADDON', m['prefix'], m['text'], ch, sender)

    def tick(self, secs=1.0, step=0.5):
        t = 0.0
        while t < secs:
            for c in self.copies:
                if c.online:
                    c.run(step)
            self.clock += step
            self.collect()
            self.deliver()
            t += step

    def settle(self, most=15.0):
        """until every message on its way has arrived (and what they set off too)"""
        t = 0.0
        while t < most:
            self.tick(0.5)
            t += 0.5
            if not self.pending and not self.queued():
                self.tick(0.5)
                if not self.pending and not self.queued():
                    return

    def queued(self):
        return sum(c.ev('return FT.Comm.Queued()') for c in self.copies if c.online)

    def here(self):
        return [c for c in self.copies if c.online and c.lua.eval('mock.inRaid')]

    def lead(self):
        for c in self.here():
            if c.ev('return FT.Team.IsLead("raid")'):
                return c
        return None

    def set_raid(self, names):
        lst = ', '.join('"%s"' % duo.full(n) for n in names)
        for c in self.copies:
            c.lua.execute('mock.raid = { %s }; mock.inRaid = %s' % (lst, 'true' if c.name in names else 'false'))
            if c.online:
                c.fire('GROUP_ROSTER_UPDATE')


def link_of(i):
    return '|cnIQ4:|Hitem:%d::::::::60:::::|h[%s]|h|r' % (i, ITEMS[i][0])


def main():
    t0 = wall.time()
    r = Raid()
    everyone = duo.RAID
    roll_id = [1000]
    list_id = [100]
    drops = list(DROPS)
    calls = 0
    max_ms = 0.0
    reach = []
    stats = {'not for me': 0, 'wrong winner': 0, 'all passed': 0, 'officer left': 0, 'raider dropped': 0, 'roll-offs': 0}

    print('Logging in: %d copies with GHCLabs, %d without%s' % (len(r.copies), len(NO_ADDON), (', %d pugs' % len(PUGS)) if PUGS else ''))
    r.tick(25)
    for c in r.copies:
        c.ev('FT.Team.SetMySpec("%s"); FT.Team.LockSpec()' % SPEC[c.name])
    r.tick(6)
    jay = r.by['Jay']
    heard = jay.ev('return FT.Roster.Count()')
    r.check(heard == len(r.copies), 'Jay hears every copy (%d of %d)' % (heard, len(r.copies)))

    for night in range(1, A.nights + 1):
        if night > 1:
            # two days later
            for c in r.copies:
                c.lua.execute('local d = 172800; mock.now = mock.now + d; for _, t in ipairs(mock.timers) do t.at = t.at + d end')
            r.clock += 172800
            r.pending = [(at + 172800, s_, m) for at, s_, m in r.pending]
        print('\nNight %d' % night)
        for c in r.copies:
            c.online = True
        r.set_raid(everyone)
        r.tick(5)
        if PUGS:
            # pugs in the raid: Open mode by itself (tracking only); the officers switch it to Core for the calls
            for c in r.copies:
                c.ev('FT.S.raidMode = nil')
            r.tick(6)
            opened = jay.ev('return FT.Modes.Open()')
            r.check(opened, 'night %d: pugs in the raid put GHCLabs in Open mode by itself' % night)
            for c in r.copies:
                c.ev('FT.S.raidMode = "core"')
        # the roster from Raid-Helper's sign-ups
        ups = ','.join('{"className":"%s","specName":"%s","roleName":"x","name":"%s","userId":"%d","position":%d}'
                       % (CLASSES[n][0], (SPEC.get(n, 'x').split('-')[0].capitalize()), n.lower(), 7000 + i, i)
                       for i, n in enumerate(everyone))
        jay.lua.globals().RHJSON = '{"signUps":[%s],"id":"55%d","startTime":%d}' % (ups, night, 99999999999)
        jay.ev('FT.RHWin.Show("%s"); FT.RHWin.Paste(RHJSON); if FT.RHWin.ev then FT.RHWin.Build() end' % RKEY)
        r.settle(30)
        placed = r.by['Kragg'].ev('return tostring(FT.RaidRoster.Where("Kragg", "%s"))' % RKEY)
        r.check(placed not in ('nil', 'false'), 'night %d: the Raid-Helper roster reaches the raiders (Kragg: %s)' % (night, placed))
        won_tonight = {}
        wins = {}
        for boss in range(1, 7):
            # a raider drops for this boss now and then
            gone = None
            if RNG.random() < 0.15:
                gone = RNG.choice([c for c in r.copies if c.name not in ('Jay', 'Sarge')])
                gone.online = False
                stats['raider dropped'] += 1
            for c in r.here():
                c.lua.execute('mock.encounter = true')
                c.fire('ENCOUNTER_START', boss, 'Boss %d' % boss, 9, 20)
                c.fire('ADDON_RESTRICTION_STATE_CHANGED', 1, 2)
            r.tick(4)
            for c in r.here():
                c.lua.execute('mock.encounter = false')
                c.fire('ADDON_RESTRICTION_STATE_CHANGED', 1, 0)
                c.fire('ENCOUNTER_END', boss, 'Boss %d' % boss, 9, 20, 1)
            r.tick(3)
            for _ in range(RNG.choice([1, 1, 2])):
                if not drops:
                    break
                it = drops.pop(0)
                calls += 1
                roll_id[0] += 1
                # an officer leaves mid-roll now and then (back after the drop)
                left = None
                there = r.here()
                for c in there:
                    c.ev('mock.rolls[%d] = { link = "%s" }' % (roll_id[0], link_of(it).replace('"', '\\"')))
                    s = wall.perf_counter()
                    c.fire('START_LOOT_ROLL', roll_id[0], 60000)
                    max_ms = max(max_ms, (wall.perf_counter() - s) * 1000)
                if RNG.random() < 0.12:
                    left = r.by[RNG.choice(['Jay', 'Sarge'])]
                    r.set_raid([n for n in everyone if n != left.name])
                    stats['officer left'] += 1
                # how long until every copy there has the call (or the close one waiting)
                waited = 0.0
                while waited < 12:
                    r.tick(0.5)
                    waited += 0.5
                    if all(c.ev('return FT.Calls.Find(%d) ~= nil' % it) for c in there if c.online and c.lua.eval('mock.inRaid')):
                        break
                r.settle()
                lead = r.lead()
                if lead is None:
                    r.check(False, 'drop %d: no copy is running the raid' % it)
                    continue
                clocked = False
                e = lead.ev('local e = FT.Calls.Find(%d) return e and e.status or "none"' % it)
                if e == 'waiting':
                    stats['roll-offs'] += 1
                    if RNG.random() < 0.25:
                        # nobody clicks: the advisor's pick goes out just before the roll ends
                        stats['left to the clock'] = stats.get('left to the clock', 0) + 1
                        r.tick(60)
                        clocked = True
                    else:
                        lead.ev('local e = FT.Calls.Find(%d) FT.Calls.Approve(%d, FT.Calls.Choice(e))' % (it, it))
                    r.settle()
                    st = lead.ev('local e = FT.Calls.Find(%d) return e and e.status or "none"' % it)
                    r.check(st == 'called', 'drop %d: the close call is settled (%s)' % (it, st))
                who = lead.ev('local e = FT.Calls.Find(%d) return e and e.who' % it)
                if who and '+' in str(who):
                    who = str(who).split('+')[0]
                whoName = who
                who = duo.tok_of(who) if who else who
                # (a drop nobody can use has no call to send: raid chat says main spec roll)
                if who and not left:
                    reach.append(waited)
                # Not for me, sometimes
                if who and who in r.by and r.by[who].online and RNG.random() < 0.07:
                    # Pass on the GHCLabs window (named, so it gives it to the next in line)
                    r.by[who].ev('for i, e in ipairs(FT.LootWin.list) do if e.id == %d then FT.LootWin.current = i FT.LootWindow.Draw() FT.LootWin.Roll(e, "pass") end end' % it)
                    stats['not for me'] += 1
                    r.settle()
                    who = lead.ev('local e = FT.Calls.Find(%d) return e and e.who' % it)
                    if who and '+' in str(who):
                        who = str(who).split('+')[0]
                    whoName = who
                    who = duo.tok_of(who) if who else who
                if os.environ.get('RS_DEBUG'):
                    print('   drop %d %s lead=%s left=%s' % (it, ITEMS[it][3:], lead.name, left and left.name))
                    for c in there:
                        print('     %s: %s' % (c.name, c.ev('local e = FT.Calls.Find(%d) if not e then return "no call" end return tostring(e.status) .. " who=" .. tostring(e.who) .. " pick=" .. tostring(e.pick)' % it)))
                    print('     chat:', [m for ch, m in lead.chat() if ch == 'RAID'][-3:])
                # every copy that was there agrees on the call
                views = {}
                for c in there:
                    if c.online and c.lua.eval('mock.inRaid'):
                        views[c.name] = c.ev('local e = FT.Calls.Find(%d) return tostring(e and e.who)' % it)
                if os.environ.get('RS_DEBUG3') and len(set(views.values())) > 1:
                    print('SENT by lead', [m['text'][:50] for m in list(lead.lua.eval('mock.sent').values()) if str(it) in m['text']])
                    print('queued', lead.ev('return FT.Comm.Queued()'), 'held', lead.ev('return tostring(FT.Comm.Held())'), 'pending', len(r.pending))
                agree = len(set(views.values())) <= 1
                r.check(agree, 'drop %d (%s): every copy agrees%s' % (it, who, '' if agree else ': ' + str(views)))
                # one copy announces it
                sayers = [c.name for c in r.copies if any(ITEMS[it][0] in m and ('goes to' in m or 'roll Need' in m or 'main spec roll' in m)
                                                       for ch, m in c.chat() if ch == 'RAID')]
                r.check(len(sayers) <= 1 or left is not None, 'drop %d: one copy announces it (%s)' % (it, ', '.join(sayers) or 'none'))
                # the named raider's window
                if who and not clocked and who in r.by and r.by[who].online and r.by[who].lua.eval('mock.inRaid'):
                    mine = r.by[who].ev('local e = FT.LootWin.Shown() return e and FT.LootWin.RaiderView(e).mine or ""') or ''
                    r.check('yours' in mine.lower() or 'roll' in mine.lower(), "drop %d: %s's window says it's theirs (%s)" % (it, who, mine[:40]))
                # a second epic tonight while someone else could use it
                if who and who in won_tonight:
                    # (the addon's own "tonight": wins in the last 6 hours; others who won tonight don't count)
                    others = lead.ev('''local e = FT.Calls.Find(%d) local won = FT.Factors.WonTonight() local n = 0
                      for _, x in ipairs(e and e.rank or {}) do if not x.excluded and x.who ~= "%s" and not won[x.who] then n = n + 1 end end return n''' % (it, whoName))
                    if others and os.environ.get('RS_DEBUG2'):
                        print(lead.name, lead.ev('''local e = FT.Calls.Find(%d) local t = {}
                          for _, x in ipairs(e and e.rank or {}) do t[#t + 1] = x.who .. "=" .. tostring(x.total or x.excluded) end
                          local w = {} for n in pairs(FT.Factors.WonTonight()) do w[#w + 1] = n end
                          local d = {} for _, x in ipairs(FT.Loot.Drops()) do d[#d + 1] = tostring(x.itemID) .. ">" .. tostring(x.winner) .. "@" .. tostring(time() - (x.time or 0)) end
                          return table.concat(t, " ") .. " || won: " .. table.concat(w, ",") .. " || drops: " .. table.concat(d, " ")''' % it))
                    r.check(others == 0, 'drop %d: %s got a second epic tonight while %d others could use it' % (it, who, others))
                # the rolls: the named one needs (mostly), someone else by mistake now and then
                needers = []
                if who and RNG.random() < 0.9:
                    needers.append(who)
                    if who in r.by and r.by[who].online:
                        r.by[who].ev('for i, e in ipairs(FT.LootWin.list) do if e.id == %d and not e.rolled then FT.LootWin.Roll(e, "need") end end' % it)
                if RNG.random() < 0.05:
                    wrong = RNG.choice([n for n in everyone if n != who and ARMOUR[n] == ITEMS[it][3]] or [None])
                    if wrong:
                        needers.append(wrong)
                if not needers:
                    stats['all passed'] += 1
                winner = max(needers, key=lambda n: RNG.random()) if needers else None
                if winner and winner != who:
                    stats['wrong winner'] += 1
                if winner:
                    won_tonight[winner] = True
                    wins[winner] = wins.get(winner, 0) + 1
                list_id[0] += 1
                infos = ', '.join('{ playerName = "%s", playerClass = "%s", state = %d, roll = %d, isWinner = %s }'
                                  % (duo.full(n), CLASSES[n][1], 0 if n in needers else 5, 90 if n == winner else 10, 'true' if n == winner else 'false')
                                  for n in everyone)
                w = ('winner = { playerName = "%s" }' % duo.full(winner)) if winner else 'allPassed = true'
                # as Forever fills it in (recordings: several updates a drop): nobody has rolled, then the rolls
                # without a winner, then the winner
                pending = ', '.join('{ playerName = "%s", playerClass = "%s", state = 4, isWinner = false }' % (duo.full(n), CLASSES[n][1]) for n in everyone)
                rolled = ', '.join('{ playerName = "%s", playerClass = "%s", state = %d, roll = %d, isWinner = false }'
                                   % (duo.full(n), CLASSES[n][1], 0 if n in needers else 5, 90 if n == winner else 10) for n in everyone)
                for stage in (('{ %s }' % pending, ''), ('{ %s }' % rolled, ''), ('{ %s }' % infos, ', ' + w)):
                    for c in r.here():
                        c.lua.execute('mock.lootInfo = { [%d] = { itemHyperlink = "%s", rollInfos = %s%s } }'
                                      % (list_id[0], link_of(it).replace('"', '\\"'), stage[0], stage[1]))
                        c.fire('LOOT_HISTORY_UPDATE_DROP', 3000 + list_id[0], list_id[0])
                    r.tick(1)
                r.tick(2)
                # the bind popup never stays up on anyone who rolled from our window
                stuck = [c.name for c in r.here() if c.lua.eval('mock.popups') > 0]
                r.check(not stuck, 'drop %d: no bind popup left on screen (%s)' % (it, ', '.join(stuck) or 'none'))
                if winner and who and winner != who and winner in r.by and RNG.random() < 0.8:
                    r.by[winner].ev('FT.Comm.Send(table.concat({ "X", tostring(FT.Time()), "%d", "%s" }, "\\t"), "RAID")' % (it, whoName))
                    r.tick(2)
                    # traded: it's the named raider's epic now, not the one who rolled it
                    wins[winner] -= 1
                    wins[who] = wins.get(who, 0) + 1
                    won_tonight.clear()
                    won_tonight.update({n: True for n, k in wins.items() if k > 0})
                if left:
                    r.set_raid(everyone)
                    r.tick(2)
                    r.settle()
                    if os.environ.get('RS_DEBUG4'):
                        print('   back:', left.name, 'H sent?', [m['text'][:30] for m in list(left.lua.eval('mock.sent').values())[-6:]],
                              'drops', left.ev('local t = {} for _, x in ipairs(FT.Loot.Drops()) do t[#t + 1] = x.itemID .. ">" .. tostring(x.winner) end return table.concat(t, " ")'))
            if gone:
                gone.online = True
                gone.fire('GROUP_ROSTER_UPDATE')
                r.tick(3)
        # the night ends
        r.set_raid([])
        r.tick(4)
        for c in r.copies:
            errs = c.errors()
            r.check(not errs, 'night %d: %s has no Lua errors%s' % (night, c.name, '' if not errs else ': ' + str(errs[:2])))

    if reach:
        reach.sort()
        p95, worst = reach[int(len(reach) * 0.95) - 1 if len(reach) > 1 else 0], reach[-1]
        r.check(p95 <= 6.0 and worst <= 8.0, 'calls reach every copy fast: %.1f s typical, %.1f s at 95%%, %.1f s at worst' % (reach[len(reach) // 2], p95, worst))
    r.check(r.misspelt == 0, 'every whisper is addressed "First-Last" (%d went nowhere)' % r.misspelt)
    too_long = sum(c.lua.eval('mock.refused[2]') for c in r.copies)
    r.check(too_long == 0, 'no message over 255 characters (%d refused)' % too_long)
    throttled = sum(c.lua.eval('mock.refused[3]') for c in r.copies)
    print('  (the game refused %d sends for the message limit: they must have been sent again)' % throttled)
    r.check(max_ms <= LAG_MS, 'no copy spent over %d ms opening a drop (slowest %.1f ms)' % (LAG_MS, max_ms))
    print('\n%d nights, %d drops, %d messages carried%s, %d checks; %s' % (
        A.nights, calls, r.delivered, (' (%d lost on purpose)' % r.lost) if r.lost else '', r.checks,
        ', '.join('%s %d' % kv for kv in stats.items())))
    print('%.0f s' % (wall.time() - t0))
    print('ALL GOOD' if not r.fails else '%d FAILED' % len(r.fails))
    return 1 if r.fails else 0


if __name__ == '__main__':
    sys.exit(main())
