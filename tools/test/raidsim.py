#!/usr/bin/env python3
"""A whole raid of GHCLabs copies over whole raid nights, with the mess a real night has.

Sixteen copies of the addon (two officers, Jay and Sarge, and fourteen raiders across every armour type) plus four
raiders without it, each copy its own Lua world with its own fake game. Every addon message is carried to whoever
would get it, late: most within a second, some after a few. Each night: log in, lock specs, Jay pastes the
Raid-Helper sign-ups, then boss after boss with an epic or two each. (Update 20) Most drops go out by master loot
through the mug: an officer's shortlist, one raid warning, the listed raiders /roll (now and then one forgets), Give.
One in five is on group loot: the mug only advises and the game's roll decides. A raider drops for a boss now and then.

Checked on every drop, on every copy that was there for it:
  - master loot: every copy logs who it went to, with its Why; only the giving officer says so in raid chat;
    who's rolling reaches every mug and the listed raider's glows; a recent winner sits out while others haven't won;
    the roll clears on every mug
  - group loot: every copy has the mug's advice, and nothing goes to raid chat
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
    stats = {'group loot': 0, 'nobody listed': 0, 'nobody rolled': 0, 'raider dropped': 0}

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
                there = r.here()
                # (Update 20) one drop in five on group loot: the mug only advises, the game's own roll decides
                if RNG.random() < 0.2:
                    stats['group loot'] += 1
                    for c in there:
                        c.lua.execute('mock.chat = {}')
                        c.ev('mock.rolls[%d] = { link = "%s" }' % (roll_id[0], link_of(it).replace('"', '\\"')))
                        s = wall.perf_counter()
                        c.fire('START_LOOT_ROLL', roll_id[0], 60000)
                        max_ms = max(max_ms, (wall.perf_counter() - s) * 1000)
                    r.tick(2)
                    advised = [c.name for c in there if c.online and c.lua.eval('mock.inRaid')
                               and not c.ev('for _, e in ipairs(FT.LootWin.list) do if e.id == %d then return true end end return false' % it)]
                    r.check(not advised or PUGS, 'drop %d (group loot): every copy has the mug\'s advice (missing: %s)' % (it, ', '.join(advised)))
                    said = [c.name for c in r.copies if any(ch in ('RAID', 'RAID_WARNING') for ch, m in c.chat())]
                    r.check(not said, 'drop %d (group loot): nothing in raid chat (%s)' % (it, ', '.join(said)))
                    winner = RNG.choice([n for n in everyone if ARMOUR[n] == ITEMS[it][3]] or [None])
                    list_id[0] += 1
                    infos = ', '.join('{ playerName = "%s", playerClass = "%s", state = %d, roll = %d, isWinner = %s }'
                                      % (duo.full(n), CLASSES[n][1], 0 if n == winner else 5, 90 if n == winner else 10, 'true' if n == winner else 'false')
                                      for n in everyone)
                    w = ('winner = { playerName = "%s" }' % duo.full(winner)) if winner else 'allPassed = true'
                    for c in r.here():
                        c.lua.execute('mock.lootInfo = { [%d] = { itemHyperlink = "%s", rollInfos = { %s }%s } }'
                                      % (list_id[0], link_of(it).replace('"', '\\"'), infos, ', ' + w))
                        c.fire('LOOT_HISTORY_UPDATE_DROP', 3000 + list_id[0], list_id[0])
                        c.fire('CANCEL_LOOT_ROLL', roll_id[0])
                    r.tick(2)
                    if winner:
                        won_tonight[winner] = True
                    continue
                # master loot: an officer in the raid runs it from the mug (Sarge when Jay's away)
                ml = next((c for c in (r.by['Jay'], r.by['Sarge']) if c.online and c.lua.eval('mock.inRaid')), None)
                if ml is None:
                    r.check(False, 'drop %d: no officer in the raid to hand it out' % it)
                    continue
                for c in there:
                    c.lua.execute('mock.chat = {}')
                s = wall.perf_counter()
                ml.ev('FT.ML.queue = {}; FT.ML.Queue(%d, "%s")' % (it, link_of(it).replace('"', '\\"')))
                listed = ml.ev('local sl = FT.ML.Shortlist(%d) local t, w = {}, {} '
                               'for _, c in ipairs(sl.list) do t[#t + 1] = { who = c.who, bonus = FT.ML.Bonus(c) }; w[#w + 1] = c.who end '
                               'if #t > 0 then FT.ML.Start(%d, nil, t, false) end return table.concat(w, ",")' % (it, it)) or ''
                max_ms = max(max_ms, (wall.perf_counter() - s) * 1000)
                names = [n for n in listed.split(',') if n]
                if not names:
                    stats['nobody listed'] += 1
                    ml.ev('for _, e in ipairs(FT.ML.queue) do e.done = true end')
                    continue
                # a recent winner sits out while someone else on the shortlist hasn't won
                sat = ml.ev('local any, all = false, true for _, n in ipairs({ %s }) do if FT.ML.RecentWin(n) then any = true else all = false end end return (not any) or all'
                            % ', '.join('"%s"' % n for n in names))
                r.check(sat, 'drop %d: a recent winner is on the shortlist beside someone who hasn\'t won (%s)' % (it, ','.join(names)))
                # who's rolling reaches every copy's mug
                waited = 0.0
                while waited < 12:
                    r.tick(0.5)
                    waited += 0.5
                    if all(c.ev('return FT.ML.watch ~= nil') for c in there if c.online and c.lua.eval('mock.inRaid') and c is not ml):
                        break
                reach.append(waited)
                for n in names:
                    t = duo.tok_of(n)
                    if t in r.by and r.by[t].online and r.by[t].lua.eval('mock.inRaid'):
                        r.check(r.by[t].ev('return FT.ML.watch ~= nil and FT.ML.watch.mine == true') is True, "drop %d: %s's mug knows they're on the roll" % (it, n))
                # the rolls: most roll, now and then someone forgets (or passes)
                rolled = []
                for n in names:
                    if RNG.random() < 0.9:
                        v = RNG.randint(1, 100)
                        rolled.append(n)
                        for c in r.here():
                            c.fire('CHAT_MSG_SYSTEM', '%s rolls %d (1-100)' % (n, v))
                if not rolled:
                    stats['nobody rolled'] += 1
                r.tick(1)
                ml.ev('FT.ML.Close()')
                top = ml.ev('local r = FT.ML.session and FT.ML.Results(FT.ML.session)[1] return r and r.roll and r.who or ""')
                rw = [m for ch, m in ml.chat() if ch == 'RAID_WARNING' or m.startswith('ROLL ')]
                r.check(len(rw) == 1, 'drop %d: one roll call (%d)' % (it, len(rw)))
                if not top:
                    ml.ev('FT.ML.Cancel(); for _, e in ipairs(FT.ML.queue) do e.done = true end')
                    r.tick(1)
                    continue
                if os.environ.get('RS_DEBUG'):
                    print('give', it, top, 'pack', ml.ev('local ok, rank = pcall(FT.Advisor.Rank, %d) return ok and #FT.Why.Pack({ id = %d, who = "%s", rank = rank }) or -1' % (it, it, top)),
                          'queued', r.queued())
                ml.ev('FT.ML.Give("%s")' % top)
                r.settle(30)
                if os.environ.get('RS_DEBUG'):
                    print('   after settle queued', r.queued(), 'pending', len(r.pending))
                # the game hands it over: every copy reads the master looter's line
                for c in r.here():
                    c.lua.execute('mock.lootMethod = "master"')
                    c.fire('CHAT_MSG_LOOT', '%s receives loot: %s.' % (duo.full(duo.tok_of(top)), link_of(it)))
                    c.lua.execute('mock.lootMethod = "group"')
                r.tick(2)
                won_tonight[top] = True
                wins[top] = wins.get(top, 0) + 1
                # every copy that was there agrees who it went to, and has the Why
                views = {}
                for c in there:
                    if c.online and c.lua.eval('mock.inRaid'):
                        views[c.name] = c.ev('local g for _, e in ipairs(FT.LootLog.List()) do if e.kind == "give" and e.id == %d then g = e end end '
                                             'return g and (tostring(g.who) .. (g.pack and "" or " (no Why)")) or "none"' % it)
                agree = len(set(views.values())) == 1 and top in list(views.values())[0] and 'no Why' not in list(views.values())[0]
                r.check(agree, 'drop %d (%s): every copy logs the give with its Why%s' % (it, top, '' if agree else ': ' + str(views)))
                takes = [c.name for c in r.copies if any('takes' in m and ITEMS[it][0] in m for ch, m in c.chat() if ch == 'RAID')]
                r.check(takes == [ml.name], 'drop %d: only the officer who gave it says so (%s)' % (it, ', '.join(takes) or 'none'))
                # the mugs let it go
                stuck = [c.name for c in r.here() if c.ev('return FT.ML.watch ~= nil')]
                r.check(not stuck, 'drop %d: the roll cleared on every mug (%s)' % (it, ', '.join(stuck)))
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
        r.check(p95 <= 6.0 and worst <= 8.0, 'who rolls reaches every mug fast: %.1f s typical, %.1f s at 95%%, %.1f s at worst' % (reach[len(reach) // 2], p95, worst))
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
