# Loot systems compared (Dec 10): Suicide Kings, MS +1, soft reserve and the current "biggest upgrade" pick, on the
# same raid, the same drops and the same people. The fit engine (Extra/Spare14.lua) decides who each item is for in
# every system; the systems differ only in who of them gets it.
#
# A 20-man guild raid on Classic Naxxramas items (real stats, tools/fit/naxx.json), everyone starting in AQ gear,
# 8 weeks a season, many seasons. The people:
#   - regulars (92% attendance)
#   - 4 nice passers: when someone else here wants the item too, they pass 60% of the time (in soft reserve they
#     don't pass on what they reserved: they asked for it before the raid, in private)
#   - 1 casual (60% attendance)
#   - 1 new raider who joins in week 4 (bottom of the Suicide Kings list; MS +1 count starts at the raid's lowest)
# A raider wants an item when the engine says it's for their spec and it beats what they wear in that slot.
#   python3 tools/fit/systems.py [--seasons 30] [--size 20]
import argparse, collections, json, os, random, statistics, sys
import lupa

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools", "fit"))
import naxx  # noqa: E402  (the same Classic costs and setup)

R20 = [("protection-warrior", 1), ("protection-paladin", 1), ("warrior-dps", 3), ("rogue", 2), ("hunter", 2), ("mage", 2),
       ("warlock", 2), ("holy-priest", 2), ("restoration-shaman", 1), ("holy-paladin", 1), ("restoration-druid", 1),
       ("enhancement-shaman", 1), ("feral-druid", 1)]
R10 = [("protection-warrior", 1), ("warrior-dps", 2), ("rogue", 1), ("hunter", 1), ("mage", 1), ("warlock", 1),
       ("holy-priest", 1), ("restoration-shaman", 1), ("enhancement-shaman", 1)]
SYSTEMS = ["Biggest upgrade (now)", "MS +1", "Suicide Kings", "Soft reserve (2)"]


def setup():
    fx = json.load(open(os.path.join(ROOT, "tools", "fit", "naxx.json")))
    L = lupa.LuaRuntime(unpack_returned_tuples=True)
    Fit = L.execute("local f = load(...); return f('GHCLabs', {})", open(os.path.join(ROOT, "Extra", "Spare14.lua"), encoding="utf-8").read())
    cost = L.table_from(dict(Fit.COST))
    for k, v in naxx.CLASSIC_COST.items():
        cost[k] = v
    Fit.CASTER_FLOOR = L.table_from(["spellcrit"])

    def T(x):
        if isinstance(x, dict):
            return L.table_from({k: T(v) for k, v in x.items()})
        if isinstance(x, list):
            return L.table_from([T(v) for v in x])
        return x
    items = {int(k): (T(v["stats"]), T(v["info"]), v) for k, v in fx["items"].items()}
    gear = {s: [[items[i][0], items[i][1], 1] for i in ids if i in items] for s, ids in fx["aq"].items()}
    prof = Fit.Learn(T(gear), T(fx["class"]), cost)
    budget = lambda i: sum(dict(Fit.Budget(items[i][0], items[i][1], cost)).values())
    drops = {b: [i for i in ids if budget(i) > 0] for b, ids in fx["bosses"].items()}
    mcache, vcache = {}, {}

    def mains(i, specs):
        k = (i, specs)
        if k not in mcache:
            m, _ = Fit.Mains(items[i][0], items[i][1], T(list(specs)), prof, cost)
            mcache[k] = {m[j][1] for j in range(1, len(m) + 1)}
        return mcache[k]

    def value(i, s):
        if (i, s) not in vcache:
            vcache[(i, s)] = Fit.Value(items[i][0], items[i][1], s, prof, cost)
        return vcache[(i, s)]

    def wrong(i, s):
        b = dict(Fit.Budget(items[i][0], items[i][1], cost))
        t = sum(b.values()) or 1
        use = naxx.ROLEUSE[naxx.ROLE[s]]
        return sum(v for k, v in b.items() if naxx.FAM.get(k, "spell" if k.startswith("sp_") else "other") not in use) / t > 0.40
    listed = collections.defaultdict(set)
    for s, ids in fx["naxx"].items():
        for i in ids:
            listed[i].add(s)
    return fx, items, drops, mains, value, wrong, listed


def slot_of(items, i):
    info = items[i][2]["info"]
    if info["slot"] == 13:
        return "offhand" if info.get("weapon") in (5, 7) or info.get("hand") == 3 else "mainhand"
    return info["slot"]


def season(seed, system, S, roster, weeks=8):
    fx, items, drops, mains, value, wrong, listed = S
    rnd = random.Random(seed)
    people = []
    for s, n in roster:
        for k in range(n):
            g = collections.defaultdict(list)
            for i in fx["aq"][s]:
                g[slot_of(items, i)].append(i)
            people.append({"name": "%s%d" % (s, k), "spec": s, "gear": g, "got": [], "kind": "regular", "att": 0.92,
                           "join": 0, "dry": 0, "maxdry": 0, "nights": 0})
    order = list(range(len(people)))
    rnd.shuffle(order)
    passers = order[:4]
    for j in passers:
        people[j]["kind"] = "passer"
    people[order[4]].update(kind="casual", att=0.60)
    people[order[5]].update(kind="new", join=3)
    sk = [p for p in people if p["kind"] != "new"]
    rnd.shuffle(sk)                    # Suicide Kings starts in a random order
    cap = lambda sl: 2 if sl in (11, 12) else 1
    st = collections.Counter()
    pool_all = [i for ids in drops.values() for i in ids]
    for w in range(weeks):
        for p in people:
            if p["kind"] == "new" and w == p["join"]:
                sk.append(p)                                     # a new raider starts at the bottom
                live = [q["plus"] for q in people if q is not p and q["join"] <= w and "plus" in q]
                p["plus"] = min(live) if live else 0
        for p in people:
            p.setdefault("plus", 0)
        here = [p for p in people if p["join"] <= w and rnd.random() < p["att"]]
        specs = tuple(sorted({p["spec"] for p in here}))
        for p in here:
            p["nights"] += 1
            p["gotnight"] = False

        def up(p, i):
            sl = slot_of(items, i)
            cur = p["gear"][sl]
            worst = 0 if len(cur) < cap(sl) else min(value(c, p["spec"]) for c in cur)
            return value(i, p["spec"]) - worst
        # soft reserve: before the raid, each raider reserves the 2 items they'd gain most from (that are for them)
        if system == "Soft reserve (2)":
            for p in here:
                cand = sorted({i for i in pool_all if p["spec"] in mains(i, specs) and i not in p["got"]},
                              key=lambda i: -up(p, i))
                p["res"] = set([i for i in cand if up(p, i) > 0][:2])
        for b in sorted(drops):
            pool = drops[b]
            n = 1 if b == "trash" else (2 if rnd.random() < 0.5 else 1)
            for i in rnd.sample(pool, min(n, len(pool))):
                ok = mains(i, specs)
                want = [p for p in here if p["spec"] in ok and i not in p["got"] and up(p, i) > 0]
                st["drops"] += 1
                reserved = [p for p in want if i in p.get("res", ())] if system == "Soft reserve (2)" else []
                # the nice ones step back when someone else here wants it too (never on their own reserve)
                if len(want) > 1:
                    keep = [p for p in want if p["kind"] != "passer" or p in reserved or rnd.random() >= 0.6]
                    st["passes"] += len(want) - len(keep)
                    want = keep or want
                if not want:
                    st["de"] += 1
                    continue
                if system == "Biggest upgrade (now)":
                    p = max(want, key=lambda p: (up(p, i), rnd.random()))
                elif system == "MS +1":
                    low = min(p["plus"] for p in want)
                    p = rnd.choice([q for q in want if q["plus"] == low])
                elif system == "Suicide Kings":
                    p = min(want, key=lambda p: sk.index(p))
                    sk.remove(p); sk.append(p)
                else:
                    if reserved:
                        p = rnd.choice(reserved)
                        st["by_reserve"] += 1
                    else:
                        low = min(q["plus"] for q in want)
                        p = rnd.choice([q for q in want if q["plus"] == low])
                sl = slot_of(items, i)
                cur = p["gear"][sl]
                if len(cur) >= cap(sl):
                    cur.remove(min(cur, key=lambda c: value(c, p["spec"])))
                cur.append(i)
                p["got"].append(i)
                p["plus"] += 1
                p["gotnight"] = True
                st["given"] += 1
                st["wrong"] += wrong(i, p["spec"])
        for p in here:
            p["dry"] = 0 if p["gotnight"] else p["dry"] + 1
            p["maxdry"] = max(p["maxdry"], p["dry"])
    naxx_ids = {i for ids in drops.values() for i in ids}
    for p in people:
        mine = [i for i in set(fx["naxx"][p["spec"]]) if i in naxx_ids]
        p["bis"] = len([i for i in p["got"] if i in mine]) / max(1, len(mine))
    return st, people


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seasons", type=int, default=30)
    ap.add_argument("--size", type=int, default=20)
    a = ap.parse_args()
    S = setup()
    roster = R20 if a.size == 20 else R10
    rows = {}
    for system in SYSTEMS:
        agg = collections.Counter(); by = collections.defaultdict(list); spread, dry, per = [], [], collections.defaultdict(list)
        for r in range(a.seasons):
            st, people = season(500 + r, system, S, roster)
            agg.update(st)
            loot = [len(p["got"]) for p in people if p["kind"] in ("regular", "passer")]
            spread.append((min(loot), max(loot)))
            dry.append(max(p["maxdry"] for p in people if p["kind"] != "new"))
            for p in people:
                by[p["kind"]].append(len(p["got"]) / max(1, p["nights"]))
                per[p["kind"]].append(p["bis"])
        rows[system] = {
            "items a night (regular)": statistics.mean(by["regular"]),
            "items a night (nice passer)": statistics.mean(by["passer"]),
            "items a night (casual)": statistics.mean(by["casual"]),
            "items a night (new, from wk 4)": statistics.mean(by["new"]),
            "fewest / most items (regulars)": "%.1f / %.1f" % (statistics.mean(x[0] for x in spread), statistics.mean(x[1] for x in spread)),
            "longest dry streak (nights)": statistics.mean(dry),
            "Naxx BiS by season end": statistics.mean([v for k in per for v in per[k]]),
            "went to someone it isn't for": agg["wrong"] / max(1, agg["given"]),
        }
    keys = list(rows[SYSTEMS[0]])
    print("%d-man, %d seasons x 8 weeks" % (a.size, a.seasons))
    print("%-34s" % "" + "".join("%-24s" % s for s in SYSTEMS))
    for k in keys:
        cells = []
        for s in SYSTEMS:
            v = rows[s][k]
            cells.append(v if isinstance(v, str) else ("%.0f%%" % (100 * v) if ("BiS" in k or "isn't" in k) else "%.2f" % v))
        print("%-34s" % k + "".join("%-24s" % c for c in cells))


if __name__ == "__main__":
    main()
