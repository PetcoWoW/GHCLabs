#!/usr/bin/env python3
"""The guild test report: reads everyone's GHCLabs.lua at once and writes one report.

Usage: python3 tools/test/analyze.py <folder or files...> [-o report.md]
  Point it at a folder of the files people sent (any names: Shivv.lua, GHCLabs (3).lua...) or list them.
  Each file is WTF/Account/<account>/SavedVariables/GHCLabs.lua from someone's game.

What it reads (all saved by the addon on its own, Extra/UI9.lua and UI10.lua):
  testlog.sessions   who, class, version, minutes, look and text size, how ready they were, their rank
  testlog.pages/use  pages opened and features found (Why, How it works, Gear points, Enchants, My picks...)
  testlog.comm       messages sent, failed, retried, dropped, received (by kind)
  testlog.lag        how often our code took longer than a frame, and the 10 slowest moments
  testlog.rolls      seconds from a drop to their Need/Greed/Pass click
  testlog.ench       enchant ids MythicSim doesn't know (Forever's new ones)
  testlog.nostats    items the game knows but gives no stats for
  testlog.ranks      the guild's rank names as Forever gives them
  testlog.feedback   what they typed in Feedback;  myErrors: our errors in their game
  rec                the automatic recording (its size; tools/test/replay.py plays one back)
"""
import argparse
import collections
import os
import statistics
import sys


def lua_runtime():
    try:
        import lupa.lua51 as L51
    except ImportError:
        sys.exit('needs lupa: pip install lupa')
    return L51.LuaRuntime(unpack_returned_tuples=True)


LUA = None


def to_py(v, depth=0):
    """a Lua value as Python: tables with 1..n keys become lists, others dicts"""
    import lupa.lua51 as lupa
    if lupa.lua_type(v) != 'table' or depth > 12:
        return v
    keys = list(v.keys())
    if keys and all(isinstance(k, int) for k in keys) and sorted(keys) == list(range(1, len(keys) + 1)):
        return [to_py(v[k], depth + 1) for k in sorted(keys)]
    return {str(k): to_py(v[k], depth + 1) for k in keys}


def load(path):
    """GHCLabsDB from one saved variables file (None if it isn't one)"""
    global LUA
    LUA = LUA or lua_runtime()
    src = open(path, encoding='utf-8', errors='replace').read()
    db = LUA.eval('function(src) local f = loadstring(src) if not f then return nil end local env = {} setfenv(f, env) '
                  'if not pcall(f) then return nil end return env.GHCLabsDB end')(src)
    if db is None:
        return None
    keep = {}
    for k in ('testlog', 'myErrors', 'errors', 'feedback'):
        if db[k] is not None:
            keep[k] = to_py(db[k])
    rec = db['rec']
    keep['recCount'] = len(rec['list']) if rec is not None and rec['list'] is not None else 0
    keep['recMe'] = rec['me'] if rec is not None else None
    return keep


def files_from(args):
    out = []
    for a in args:
        if os.path.isdir(a):
            for root, _, names in os.walk(a):
                out += [os.path.join(root, n) for n in names if n.lower().endswith('.lua')]
        elif os.path.exists(a):
            out.append(a)
    return sorted(set(out))


def lst(x):
    return x if isinstance(x, list) else list((x or {}).values()) if isinstance(x, dict) else []


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('paths', nargs='+')
    ap.add_argument('-o', '--out')
    a = ap.parse_args()
    paths = files_from(a.paths)
    people, bad = [], []
    for p in paths:
        try:
            d = load(p)
        except Exception as e:  # a broken file shouldn't stop the report
            d, err = None, e
        if not d or 'testlog' not in d:
            bad.append(os.path.basename(p))
            continue
        d['file'] = os.path.basename(p)
        people.append(d)

    out = []
    w = out.append
    w('# GHCLabs guild test report')
    w('')
    w(f'{len(people)} files read' + (f', {len(bad)} skipped (not a GHCLabs file with test data: {", ".join(bad)})' if bad else ''))
    w('')

    # who: sessions, minutes, versions
    versions = collections.Counter()
    rows = []
    for d in people:
        t = d['testlog']
        ss = lst(t.get('sessions'))
        chars = sorted({s.get('me') for s in ss if s.get('me')})
        mins = sum(int(s.get('min') or 0) for s in ss)
        last = ss[-1] if ss else {}
        for s in ss:
            versions[str(s.get('ver'))] += 1
        r = last.get('ready') or {}
        ready = ' '.join(k for k in ('spec', 'locked', 'gear', 'current') if r.get(k)) or '-'
        if r.get('ench') is not None:
            ready += f" ench {r.get('ench')}/{r.get('enchOf') or '?'}"
        rows.append((', '.join(chars) or d['file'], len(ss), mins, str(last.get('ver')), last.get('rank') or '?',
                     last.get('look') or '?', last.get('text'), ready))
        d['chars'] = chars
    w('## Who tested')
    w('')
    w('| who | sessions | minutes | last version | rank | look | text | ready |')
    w('|---|---|---|---|---|---|---|---|')
    for r in sorted(rows, key=lambda r: -r[2]):
        w('| ' + ' | '.join(str(x) for x in r) + ' |')
    w('')
    w('Versions seen (sessions): ' + ', '.join(f'{v} x{n}' for v, n in versions.most_common()))
    w('')

    # errors
    errs = collections.Counter()
    for d in people:
        for e in lst(d.get('myErrors')):
            errs[(e.get('msg'), e.get('ver'))] += 1
    w('## Errors in our code')
    w('')
    if errs:
        for (m, v), n in errs.most_common():
            w(f'- {n} people · {v} · `{m}`')
    else:
        w('None.')
    w('')

    # messages
    c = collections.Counter()
    kinds = collections.Counter()
    fails = []
    for d in people:
        cm = d['testlog'].get('comm') or {}
        for k in ('sent', 'failed', 'retried', 'dropped', 'got'):
            c[k] += int(cm.get(k) or 0)
        for k, n in (cm.get('kinds') or {}).items():
            kinds[k] += int(n)
        if cm.get('lastFail'):
            fails.append((', '.join(d['chars']), cm['lastFail']))
    w('## Message health')
    w('')
    total = c['sent'] + c['failed']
    rate = (100.0 * c['failed'] / total) if total else 0
    w(f"Sent {c['sent']}, failed {c['failed']} ({rate:.1f}%), waited for the game's allowance {c['retried']} times, "
      f"given up after 30 tries {c['dropped']}, received {c['got']}.")
    w('')
    w('Received by kind: ' + ', '.join(f'{k} {n}' for k, n in kinds.most_common(20)))
    for who, f in fails:
        w(f"- last failure, {who}: code {f.get('code')} on {f.get('kind')}")
    w('')

    # lag
    worst = []
    w('## Lag (our code taking longer than one frame, 16 ms)')
    w('')
    for d in people:
        lg = d['testlog'].get('lag') or {}
        mins = sum(int(s.get('min') or 0) for s in lst(d['testlog'].get('sessions'))) or 1
        top = lst(lg.get('worst'))
        if top or lg.get('slow'):
            w(f"- {', '.join(d['chars'])}: {lg.get('slow') or 0} slow moments in {mins} min, worst "
              f"{top[0].get('ms') if top else '?'} ms ({top[0].get('e') if top else '?'})")
        for x in top:
            worst.append((float(x.get('ms') or 0), x.get('e'), bool(x.get('combat'))))
    if worst:
        by = collections.defaultdict(list)
        for ms, e, cb in worst:
            by[e].append(ms)
        w('')
        w('Slowest events overall: ' + ', '.join(f'{e} max {max(v):.0f} ms (x{len(v)})' for e, v in
                                                 sorted(by.items(), key=lambda kv: -max(kv[1]))[:10]))
        w(f'In combat: {sum(1 for x in worst if x[2])} of {len(worst)} kept')
    else:
        w('Nothing slower than a frame.')
    w('')

    # usage
    pages, feats = collections.Counter(), collections.Counter()
    found = collections.defaultdict(set)
    for d in people:
        who = ', '.join(d['chars']) or d['file']
        for k, n in (d['testlog'].get('pages') or {}).items():
            pages[k] += int(n)
            found['page: ' + k].add(who)
        for k, u in (d['testlog'].get('use') or {}).items():
            feats[k] += int(u.get('n') or 0)
            found[k].add(who)
    n = len(people) or 1
    w('## What people found')
    w('')
    w('| page or feature | people | of | times |')
    w('|---|---|---|---|')
    for k in sorted(found, key=lambda k: -len(found[k])):
        times = pages[k[6:]] if k.startswith('page: ') else feats[k]
        w(f'| {k} | {len(found[k])} | {n} | {times} |')
    must = ['why (raider)', 'why (one line)', 'how it works', 'gear points', 'enchants view', 'my pick set', 'feedback opened']
    missing = [k for k in must if k not in found]
    if missing:
        w('')
        w('Nobody used: ' + ', '.join(missing))
    w('')

    # rolls
    secs, kinds = [], collections.Counter()
    for d in people:
        for r in lst(d['testlog'].get('rolls')):
            if r.get('practice'):
                continue
            kinds[r.get('what')] += 1
            if r.get('s') is not None:
                secs.append(float(r['s']))
    w('## Rolls from our window')
    w('')
    if secs:
        w(f"{len(secs)} clicks ({', '.join(f'{k} {v}' for k, v in kinds.most_common())}); seconds from drop to click: "
          f"median {statistics.median(secs):.0f}, slowest {max(secs):.0f}, over 30 s: {sum(1 for s in secs if s > 30)}")
    else:
        w('No real rolls clicked yet.')
    w(f"AFK: nudged {feats['afk: nudged']}, moved on to the next {feats['afk: moved to the next']}")
    w('')

    # Forever unknowns
    ench, nostats, ranks = collections.Counter(), collections.Counter(), collections.Counter()
    eslot = {}
    for d in people:
        t = d['testlog']
        for k, e in (t.get('ench') or {}).items():
            ench[k] += 1
            eslot[k] = e.get('slot')
        for k in (t.get('nostats') or {}):
            nostats[k] += 1
        if t.get('ranks'):
            ranks[' > '.join(lst(t['ranks']))] += 1
    w('## Forever unknowns')
    w('')
    w('Enchant ids MythicSim lacks (people who had them): ' + (', '.join(f'{k} x{v}' for k, v in ench.most_common()) or 'none'))
    w('')
    w('Items with no readable stats: ' + (', '.join(f'{k} x{v}' for k, v in nostats.most_common()) or 'none'))
    w('')
    w('Guild ranks as Forever gives them: ' + ('; '.join(f'{k} ({v} files)' for k, v in ranks.most_common()) or 'not seen'))
    w('')

    # feedback
    seen, fb = set(), []
    for d in people:
        who = ', '.join(d['chars']) or d['file']
        for f in lst(d['testlog'].get('feedback')):
            key = (who, f.get('text'))
            if key not in seen:
                seen.add(key)
                fb.append((f.get('t') or 0, who, f.get('page'), f.get('ver'), f.get('text')))
    w(f'## Feedback ({len(fb)})')
    w('')
    for _, who, page, ver, text in sorted(fb):
        w(f'- **{who}** ({page}, {ver}): {text}')
    if not fb:
        w('None.')
    w('')

    # recordings
    w('## Recordings')
    w('')
    for d in sorted(people, key=lambda d: -d['recCount']):
        if d['recCount']:
            w(f"- {d['file']}: {d['recCount']} events (as {d['recMe']}) · python3 tools/test/replay.py \"{d['file']}\"")
    w('')

    text = '\n'.join(out)
    if a.out:
        open(a.out, 'w').write(text)
        print('wrote', a.out)
    else:
        print(text)
    return 0


if __name__ == '__main__':
    sys.exit(main())
