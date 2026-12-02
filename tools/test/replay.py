#!/usr/bin/env python3
"""Plays a /ghc record recording back through GHCLabs in the test harness, and says where the real game differs
from what the tests assume.

  1. What the game did: events, the loot rolls and loot history it reported (and their shape), what the game
     answered to each addon message we sent, errors in our code.
  2. Where the tests' fake game differs: the fields our code reads from the loot history and roll APIs, checked
     against what Forever actually returned.
  3. The replay: one copy of the addon (as the recording's player) hears the same events in the same order, with
     the same answers from the game, and must not hit a Lua error.

Usage: python3 tools/test/replay.py <GHCLabs.lua saved variables> [addon root]
  The saved variables file is WTF/Account/<account>/SavedVariables/GHCLabs.lua.     Exit code 1 on any error.
"""
import collections
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
SV = sys.argv[1] if len(sys.argv) > 1 else None
ROOT = sys.argv[2] if len(sys.argv) > 2 else '.'
sys.argv = [sys.argv[0], ROOT]
import duo  # noqa: E402

duo.ROOT = ROOT

# the fields our code reads (Live/Loot.lua, Extra/Logic3.lua): the fake game in the tests gives exactly these
DROP_FIELDS = {'itemHyperlink', 'rollInfos', 'winner', 'allPassed'}
ROLL_FIELDS = {'playerName', 'playerClass', 'state', 'isWinner'}  # roll: only once they've rolled
WINNER_FIELDS = {'playerName'}


def lua_items(t):
    """a Lua table's array part, as a Python list"""
    out, i = [], 1
    while t is not None and t[i] is not None:
        out.append(t[i])
        i += 1
    return out


def keys(t):
    try:
        return set(str(k) for k in t.keys())
    except AttributeError:
        return set()


def main():
    if not SV or not os.path.exists(SV):
        print(__doc__)
        return 2
    # who recorded it: the replay plays as them (an officer, so the copy runs the calls as theirs would)
    import lupa.lua51 as L51
    pre = L51.LuaRuntime()
    src = open(SV, encoding='utf-8', errors='replace').read()
    me = pre.eval('function(src) local f = loadstring(src) if not f then return nil end local env = {} setfenv(f, env) '
                  'if not pcall(f) then return nil end return env.GHCLabsDB and env.GHCLabsDB.rec and env.GHCLabsDB.rec.me end')(src)
    me = str(me or 'Jay').split('-')[0]
    # (v1.10) their real last name, from what the game called them in the recording ("Nykon Cannon")
    full = pre.eval('''function(src, me) local f = loadstring(src) local env = {} setfenv(f, env) pcall(f)
      local r = env.GHCLabsDB and env.GHCLabsDB.rec
      for _, e in ipairs(r and r.list or {}) do
        local x = e.x and e.x.drop and e.x.drop[1]
        for _, ri in ipairs(x and x.rollInfos or {}) do
          if ri.isSelf and type(ri.playerName) == "string" then return ri.playerName end
        end
        if e.e == "CHAT_MSG_ADDON" and e.a and type(e.a[4]) == "string" and e.a[4]:match("^" .. me .. "[ %-]") then return e.a[4] end
      end end''')(src, me)
    if full and ' ' in str(full):
        duo.LAST[me] = str(full).split(' ', 1)[1]
    duo.COPIES = [(me, 1, 'Mage', 'MAGE', 0)] + [x for x in duo.COPIES if x[0] != me]
    duo.RAID = [x[0] for x in duo.COPIES] + [o[0] for o in duo.OUTSIDE]
    c = duo.Copy(me, 1, 'Mage', 'MAGE', 0)
    load = c.lua.eval('''function(src)
  local f, e = loadstring(src, "@recording")
  if not f then return nil, e end
  local env = {}
  setfenv(f, env)
  local ok, err = pcall(f)
  if not ok then return nil, err end
  local db = env.GHCLabsDB
  return db and db.rec, db and "no recording in this file (type /ghc record in the game first)"
end''')
    rec, err = load(src)
    if rec is None:
        print('could not read the recording: %s' % err)
        return 2
    lst = lua_items(rec['list'])
    if not lst:
        print('the recording is empty')
        return 2
    st = rec['start']['x'] if rec['start'] is not None else (lst[0]['x'] if lst[0]['e'] == 'START' else None)
    if st is not None and st['meterTypes'] is not None:
        mt = st['meterTypes']
        print('The game\'s meter can report: %s' % ', '.join(sorted(str(k) for k in mt.keys())))
    print('Recording by %s, GHCLabs %s, %d events over %.0f minutes' % (
        rec['me'], rec['version'], len(lst), (lst[-1]['t'] - lst[0]['t']) / 60.0))

    # 1. what the game did
    counts = collections.Counter(e['e'] for e in lst)
    print('\nEvents:')
    for ev, n in counts.most_common():
        print('  %5d  %s' % (n, ev))
    sends = [e for e in lst if e['e'] == 'SENT']
    if sends:
        res = collections.Counter(str(e['a'][4]) for e in sends)
        print('\nWhat the game answered our %d addon messages: %s' % (len(sends), ', '.join('%s x%d' % kv for kv in res.most_common())))
    errs = [e for e in lst if e['e'] == 'ERROR']
    problems = []
    for e in errs:
        problems.append('Lua error in the game during %s: %s' % (e['a'][1], e['a'][2]))

    # 2. the fake game against the real one
    gaps = set()
    rolls = [e for e in lst if e['e'] == 'START_LOOT_ROLL']
    for e in rolls:
        x = e['x']
        link = x and x['link'] and x['link'][1]
        if not link:
            gaps.add('START_LOOT_ROLL: GetLootRollItemLink gave nothing (the tests assume a link)')
    drops = [e for e in lst if e['e'] == 'LOOT_HISTORY_UPDATE_DROP']
    timing = []
    for e in drops:
        x = e['x']
        d = x and x['drop'] and x['drop'][1]
        if d is None:
            gaps.add('LOOT_HISTORY_UPDATE_DROP: GetSortedInfoForDrop gave nothing')
            continue
        k = keys(d)
        for f in DROP_FIELDS - k - {'winner', 'allPassed'}:
            gaps.add('a loot history drop has no "%s" (our code reads it); it has: %s' % (f, ', '.join(sorted(k))))
        for r in lua_items(d['rollInfos']):
            rk = keys(r)
            for f in ROLL_FIELDS - rk:
                gaps.add('a roll in the loot history has no "%s"; it has: %s' % (f, ', '.join(sorted(rk))))
        if d['winner'] is not None:
            for f in WINNER_FIELDS - keys(d['winner']):
                gaps.add('the loot history winner has no "%s"; it has: %s' % (f, ', '.join(sorted(keys(d['winner'])))))
    for i, e in enumerate(lst):
        if e['e'] == 'START_LOOT_ROLL':
            for f in lst[i + 1:]:
                if f['e'] == 'LOOT_HISTORY_UPDATE_DROP':
                    timing.append(f['t'] - e['t'])
                    break
    print('\nLoot: %d rolls started, %d loot history updates' % (len(rolls), len(drops)))
    # (v1.10) our Need / Greed / Pass buttons: did the game take the roll?
    clicks = [e for e in lst if e['e'] == 'GHC_CLICK_RESULT']
    if clicks:
        took = sum(1 for e in clicks if str(e['a'][3]) == 'took')
        print('  rolls from our buttons: %d, the game took %d' % (len(clicks), took))
        if took < len(clicks):
            problems.append('the game ignored %d of %d rolls from our buttons' % (len(clicks) - took, len(clicks)))
    for e in lst:
        if e['e'] == 'GHC_BLOCKED':
            problems.append('the game blocked something of ours: %s %s' % (e['a'][1], e['a'][2]))
    groups = [e for e in lst if e['e'] == 'GHC_GROUP']
    if groups:
        g = groups[-1]
        names = [x.split(':')[0] for x in str(g['a'][1] or '').split(',') if x]
        has = [x for x in str(g['a'][2] or '').split(',') if x]
        print('  group: %s (heard GHCLabs from: %s)' % (', '.join(names) or 'solo', ', '.join(has) or 'nobody'))
    if timing:
        timing.sort()
        print('  a roll starting to its loot history update: %.1f s typical, %.1f s at most' % (timing[len(timing) // 2], timing[-1]))
    if gaps:
        print('\nWhere the real game differs from the tests:')
        for g in sorted(gaps):
            print('  - ' + g)
            problems.append(g)
    else:
        print('\nThe loot APIs returned what the tests assume.')

    # 3. the replay
    play = c.lua.eval('''function(rec)
  local list = rec.list
  local t0 = list[1].t
  local prev = t0
  for _, e in ipairs(list) do
    local gap = math.min(30, math.max(0, (e.t or prev) - prev))
    if gap > 0 then mock.run(gap, 0.5) end
    prev = e.t or prev
    local x, a = e.x or {}, e.a or {}
    if e.e == "START" or e.e == "PLAYER_ENTERING_WORLD" or e.e == "ZONE_CHANGED_NEW_AREA" then
      local inst = x.inst
      if inst and inst[1] then
        local i = inst
        GetInstanceInfo = function() return i[1], i[2], i[3], i[4], i[5] end
      end
    end
    if e.e == "GROUP_ROSTER_UPDATE" and x.raid then mock.inRaid = x.raid[1] and true or false end
    if e.e == "START_LOOT_ROLL" and x.link then mock.rolls[a[1]] = { link = x.link[1] } end
    if e.e == "LOOT_HISTORY_UPDATE_DROP" and x.drop and x.drop[1] then
      mock.lootInfo = mock.lootInfo or {}
      mock.lootInfo[a[2]] = x.drop[1]
    end
    if e.e == "ENCOUNTER_START" then mock.encounter = true end
    if e.e == "ENCOUNTER_END" then mock.encounter = false end
    if e.e ~= "START" and e.e ~= "STOP" and e.e ~= "SENT" and e.e ~= "ERROR" and not e.e:find("^GHC_") then
      mock.fire(e.e, unpack(a, 1, a.n or #a))
    end
  end
  mock.run(5, 0.5)
end''')
    play(rec)
    replay_errs = c.errors()
    # (v1.9) Forever's "Name Realm": every saved name must be the short one, or one raider counts as two
    longs = c.ev('''local out = {}
      for k in pairs(FT.db.roster or {}) do if tostring(k):find(" ") then out[#out + 1] = k end end
      for _, d in ipairs(FT.db.drops or {}) do if d.winner and d.winner:find(" ") then out[#out + 1] = d.winner end end
      return table.concat(out, ", ")''')
    if longs:
        problems.append('names kept the long way (realm after a space): %s' % longs[:200])
    print('Names: %s' % ('all short' if not longs else 'long ones kept: ' + longs[:200]))
    print('\nReplay through GHCLabs: %s' % ('no Lua errors' if not replay_errs else '%d Lua errors' % len(replay_errs)))
    for e in replay_errs[:20]:
        print('  - %s' % e)
        problems.append('replay: %s' % e)
    print('\n%s' % ('ALL GOOD' if not problems else '%d PROBLEMS' % len(problems)))
    return 1 if problems else 0


if __name__ == '__main__':
    sys.exit(main())
