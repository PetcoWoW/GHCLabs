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
  testFrom           (Update 2) an officer's file: every raider's summary, sent to officers by itself. So one officer's
                     file is enough; someone who also sent their own file is read from that (it has more).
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
    for k in ('testlog', 'myErrors', 'errors', 'feedback', 'testFrom'):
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


def kv(text):
    out = {}
    for part in str(text or '').split(';'):
        if '=' in part:
            k, v = part.split('=', 1)
            out[k] = v
    return out


def counts(text):
    out = {}
    for x in str(text or '').split(','):
        if ':' in x:
            k, v = x.rsplit(':', 1)
            try:
                out[k] = int(float(v))
            except ValueError:
                pass
    return out


def from_file(d):
    """one person, from their own file"""
    t = d['testlog']
    ss = lst(t.get('sessions'))
    last = ss[-1] if ss else {}
    r = last.get('ready') or {}
    ready = ' '.join(k for k in ('spec', 'locked', 'gear', 'current') if r.get(k)) or '-'
    if r.get('ench') is not None:
        ready += f" ench {r.get('ench')}/{r.get('enchOf') or '?'}"
    cm = t.get('comm') or {}
    lg = t.get('lag') or {}
    rolls = [r for r in lst(t.get('rolls')) if not r.get('practice')]
    return {
        'who': ', '.join(sorted({s.get('me') for s in ss if s.get('me')})) or d['file'], 'how': 'own file',
        'sessions': len(ss), 'minutes': sum(int(s.get('min') or 0) for s in ss), 'ver': str(last.get('ver')),
        'versions': [str(s.get('ver')) for s in ss], 'rank': last.get('rank') or '?', 'look': last.get('look') or '?',
        'text': last.get('text'), 'ready': ready,
        'errors': [(e.get('msg'), e.get('ver')) for e in lst(d.get('myErrors'))],
        'comm': {k: int(cm.get(k) or 0) for k in ('sent', 'failed', 'retried', 'dropped', 'got')},
        'kinds': {k: int(v) for k, v in (cm.get('kinds') or {}).items()}, 'lastFail': cm.get('lastFail'),
        'slow': int(lg.get('slow') or 0),
        'worst': [(float(x.get('ms') or 0), x.get('e'), bool(x.get('combat'))) for x in lst(lg.get('worst'))],
        'pages': {k: int(v) for k, v in (t.get('pages') or {}).items()},
        'use': {k: int((u or {}).get('n') or 0) for k, u in (t.get('use') or {}).items()},
        'secs': [float(r['s']) for r in rolls if r.get('s') is not None],
        'rollKinds': collections.Counter(r.get('what') for r in rolls),
        'ench': {k: (e or {}).get('slot') for k, e in (t.get('ench') or {}).items()},
        'nostats': set((t.get('nostats') or {}).keys()),
        'ranks': ' > '.join(lst(t.get('ranks'))) if t.get('ranks') else None,
        'feedback': [(f.get('t') or 0, f.get('page'), f.get('ver'), f.get('text')) for f in lst(t.get('feedback'))],
        'recCount': d['recCount'], 'recMe': d['recMe'], 'file': d['file'],
    }


def from_summary(who, entry, file):
    """one person, from the summary an officer's copy kept"""
    s = kv(entry.get('text'))
    comm = (s.get('comm') or '').split(',')
    comm = [int(float(x)) if x.strip().lstrip('-').replace('.', '', 1).isdigit() else 0 for x in comm] + [0] * 5
    worst = []
    if s.get('worst') and ':' in s['worst']:
        e, ms = s['worst'].rsplit(':', 1)
        try:
            worst = [(float(ms), e, False)]
        except ValueError:
            pass
    secs = []
    if s.get('rolls'):
        parts = s['rolls'].split(':')
        if len(parts) == 3:
            secs = [float(parts[1])] * max(1, int(parts[0]) - 1) + [float(parts[2])]
    return {
        'who': who, 'how': f'via {file}', 'sessions': int(s.get('ses') or 0), 'minutes': int(s.get('min') or 0),
        'ver': s.get('v', '?'), 'versions': [s.get('v', '?')], 'rank': s.get('rank') or '?', 'look': s.get('look') or '?',
        'text': s.get('text'), 'ready': (s.get('ready') or '').replace(',', ' ').strip() or '-',
        'errors': [(m, s.get('v')) for m in (s.get('errs') or '').split(',') if m] or ([('(count only)', s.get('v'))] * int(s.get('nerr') or 0)),
        'comm': dict(zip(('sent', 'failed', 'retried', 'dropped', 'got'), comm[:5])), 'kinds': {}, 'lastFail': None,
        'slow': int(s.get('slow') or 0), 'worst': worst, 'pages': counts(s.get('pages')), 'use': counts(s.get('use')),
        'secs': secs, 'rollKinds': collections.Counter(), 'ench': {k: None for k in (s.get('ench') or '').split(',') if k},
        'nostats': {k for k in (s.get('nostats') or '').split(',') if k}, 'ranks': None,
        'feedback': [(entry.get('t') or 0, '?', s.get('v'), x) for x in (s.get('fb') or '').split(',') if x],
        'recCount': 0, 'recMe': None, 'file': None, 'at': entry.get('t') or 0,
    }


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('paths', nargs='+')
    ap.add_argument('-o', '--out')
    a = ap.parse_args()
    paths = files_from(a.paths)
    own, relayed, bad = {}, {}, []
    for p in paths:
        try:
            d = load(p)
        except Exception:  # a broken file shouldn't stop the report
            d = None
        if not d or not ('testlog' in d or 'testFrom' in d):
            bad.append(os.path.basename(p))
            continue
        d['file'] = os.path.basename(p)
        if 'testlog' in d:
            rec = from_file(d)
            own[rec['who']] = rec
        for who, entry in (d.get('testFrom') or {}).items():
            rec = from_summary(who, entry, d['file'])
            if who not in relayed or rec['at'] > relayed[who]['at']:
                relayed[who] = rec
    owners = set()
    for rec in own.values():
        owners |= {x.strip() for x in rec['who'].split(',')}
    people = list(own.values()) + [r for w, r in relayed.items() if w not in owners]

    out = []
    w = out.append
    w('# GHCLabs guild test report')
    w('')
    w(f'{len(people)} people: {len(own)} from their own files, {len(people) - len(own)} from what officers\' copies received'
      + (f'; skipped {", ".join(bad)} (no test data)' if bad else ''))
    w('')
    versions = collections.Counter()
    w('## Who tested')
    w('')
    w('| who | how | sessions | minutes | version | rank | look | text | ready |')
    w('|---|---|---|---|---|---|---|---|---|')
    for r in sorted(people, key=lambda r: -r['minutes']):
        for v in r['versions']:
            versions[v] += 1
        w('| ' + ' | '.join(str(x) for x in (r['who'], r['how'], r['sessions'], r['minutes'], r['ver'], r['rank'], r['look'], r['text'], r['ready'])) + ' |')
    w('')
    w('Versions seen: ' + ', '.join(f'{v} x{n}' for v, n in versions.most_common()))
    w('')

    errs = collections.Counter()
    for r in people:
        for m, v in r['errors']:
            errs[(m, v)] += 1
    w('## Errors in our code')
    w('')
    for (m, v), n in errs.most_common():
        w(f'- {n} people · {v} · `{m}`')
    if not errs:
        w('None.')
    w('')

    c, kinds = collections.Counter(), collections.Counter()
    w('## Message health')
    w('')
    for r in people:
        c.update(r['comm'])
        kinds.update(r['kinds'])
    total = c['sent'] + c['failed']
    rate = (100.0 * c['failed'] / total) if total else 0
    w(f"Sent {c['sent']}, failed {c['failed']} ({rate:.1f}%), waited for the game's allowance {c['retried']} times, "
      f"given up after 30 tries {c['dropped']}, received {c['got']}.")
    if kinds:
        w('')
        w('Received by kind: ' + ', '.join(f'{k} {n}' for k, n in kinds.most_common(20)))
    for r in people:
        if r['lastFail']:
            w(f"- last failure, {r['who']}: code {r['lastFail'].get('code')} on {r['lastFail'].get('kind')}")
    w('')

    w('## Lag (our code taking longer than one frame, 16 ms)')
    w('')
    worst = []
    for r in people:
        if r['slow'] or r['worst']:
            top = max(r['worst']) if r['worst'] else None
            w(f"- {r['who']}: {r['slow']} slow moments in {r['minutes'] or '?'} min, worst {top[0] if top else '?'} ms ({top[1] if top else '?'})")
        worst += r['worst']
    if worst:
        by = collections.defaultdict(list)
        for ms, e, _ in worst:
            by[e].append(ms)
        w('')
        w('Slowest events overall: ' + ', '.join(f'{e} max {max(v):.0f} ms (x{len(v)})' for e, v in sorted(by.items(), key=lambda kv: -max(kv[1]))[:10]))
    else:
        w('Nothing slower than a frame.')
    w('')

    pages, feats, found = collections.Counter(), collections.Counter(), collections.defaultdict(set)
    for r in people:
        for k, n in r['pages'].items():
            pages[k] += n
            found['page: ' + k].add(r['who'])
        for k, n in r['use'].items():
            feats[k] += n
            found[k].add(r['who'])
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

    secs, rk = [], collections.Counter()
    for r in people:
        secs += r['secs']
        rk.update(r['rollKinds'])
    w('## Rolls from our window')
    w('')
    if secs:
        w(f"{len(secs)} clicks" + (f" ({', '.join(f'{k} {v}' for k, v in rk.most_common())})" if rk else '') +
          f"; seconds from drop to click: median {statistics.median(secs):.0f}, slowest {max(secs):.0f}, over 30 s: {sum(1 for s in secs if s > 30)}")
    else:
        w('No real rolls clicked yet.')
    w(f"AFK: nudged {feats['afk: nudged']}, moved on to the next {feats['afk: moved to the next']}")
    w('')

    ench, nostats, ranks = collections.Counter(), collections.Counter(), collections.Counter()
    for r in people:
        ench.update(r['ench'].keys())
        nostats.update(r['nostats'])
        if r['ranks']:
            ranks[r['ranks']] += 1
    w('## Forever unknowns')
    w('')
    w('Enchant ids MythicSim lacks (people who had them): ' + (', '.join(f'{k} x{v}' for k, v in ench.most_common()) or 'none'))
    w('')
    w('Items with no readable stats: ' + (', '.join(f'{k} x{v}' for k, v in nostats.most_common()) or 'none'))
    w('')
    w('Guild ranks as Forever gives them: ' + ('; '.join(f'{k} ({v} files)' for k, v in ranks.most_common()) or 'not seen'))
    w('')

    fb = []
    for r in people:
        for t, page, ver, text in r['feedback']:
            fb.append((t, r['who'], page, ver, text))
    w(f'## Feedback ({len(fb)})')
    w('')
    for _, who, page, ver, text in sorted(set(fb)):
        w(f'- **{who}** ({page}, {ver}): {text}')
    if not fb:
        w('None.')
    w('')

    w('## Recordings')
    w('')
    for r in sorted(people, key=lambda r: -r['recCount']):
        if r['recCount']:
            w(f"- {r['file']}: {r['recCount']} events (as {r['recMe']}) · python3 tools/test/replay.py \"{r['file']}\"")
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
