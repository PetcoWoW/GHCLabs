# The Naxxramas test (Update 15): does the fit engine (Extra/Spare14.lua, the very file the addon runs) hand out
# raid loot it has never seen to the right people?
#
# Jay, Dec 10: "simulate it across a 40-man raid and see if our system works there." Classic Naxxramas: every epic,
# real stats (tools/fit/naxx.json). The engine learns each spec only from its AQ (phase 5) BiS gear, like Forever
# today where only pre-raid lists exist; the Naxx (phase 6) BiS lists only grade it.
#   1. Every Naxx BiS piece: is the spec whose list names it one of the engine's main users?
#   2. A 40-man raid, 90% attendance, all 15 bosses and trash for 8 weeks, many seasons, starting in AQ BiS gear:
#      every drop decided by the engine, and by the old way (biggest upgrade among anyone who can wear it).
# Fails (exit 1) when the engine falls under the bars below.
#   python3 tools/fit/naxx.py [--seasons 20] [--quiet]
import argparse, collections, json, os, random, statistics, sys
import lupa

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BARS = {"named": 0.85, "wrong": 0.02, "owner": 0.55, "bis_de": 0.03}
ROSTER = [("protection-warrior", 2), ("warrior-dps", 6), ("rogue", 4), ("hunter", 3), ("mage", 4), ("warlock", 4),
          ("holy-priest", 4), ("shadow-priest", 1), ("holy-paladin", 2), ("retribution-paladin", 1), ("protection-paladin", 1),
          ("restoration-shaman", 2), ("enhancement-shaman", 1), ("elemental-shaman", 1), ("restoration-druid", 2),
          ("feral-druid", 1), ("balance-druid", 1)]
# Classic hit and crit are percents, not ratings: what a point costs there
CLASSIC_COST = {"hit": 10, "crit": 14, "spellhit": 8, "spellcrit": 14, "defense": 1.2, "block": 5, "blockvalue": 0.5,
                "dodge": 12, "parry": 20}

# an independent judge, not the engine: which kind each stat is, and which kinds each role has any use for
FAM = {"str": "phys", "agi": "phys", "ap": "phys", "rap": "phys", "hit": "phys", "crit": "phys", "wdps": "phys",
       "int": "mana", "spi": "mana", "mp5": "mana", "spelldmg": "spell", "spellhit": "spell", "spellcrit": "mana",
       "spellpen": "spell", "healing": "heal", "defense": "tank", "dodge": "tank", "parry": "tank", "block": "tank", "blockvalue": "tank"}
ROLEUSE = {"phys": {"phys"}, "tank": {"phys", "tank"}, "spelltank": {"tank", "mana", "spell"}, "caster": {"mana", "spell"},
           "healer": {"mana", "heal"}, "hybrid": {"phys", "mana", "spell"}}
ROLE = {"protection-warrior": "tank", "protection-paladin": "spelltank", "warrior-dps": "phys", "rogue": "phys", "hunter": "phys",
        "feral-druid": "phys", "retribution-paladin": "hybrid", "enhancement-shaman": "hybrid", "mage": "caster", "warlock": "caster",
        "shadow-priest": "caster", "elemental-shaman": "caster", "balance-druid": "caster", "holy-priest": "healer",
        "holy-paladin": "healer", "restoration-shaman": "healer", "restoration-druid": "healer"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seasons", type=int, default=20)
    ap.add_argument("--quiet", action="store_true")
    a = ap.parse_args()
    fx = json.load(open(os.path.join(ROOT, "tools", "fit", "naxx.json")))
    L = lupa.LuaRuntime(unpack_returned_tuples=True)
    Fit = L.execute("local f = load(...); return f('GHCLabs', {})", open(os.path.join(ROOT, "Extra", "Spare14.lua"), encoding="utf-8").read())
    cost = L.table_from({k: v for k, v in dict(Fit.COST).items()})
    for k, v in CLASSIC_COST.items():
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

    def mains(i, specs=None):
        m, _ = Fit.Mains(items[i][0], items[i][1], T(specs) if specs else None, prof, cost)
        return [m[j][1] for j in range(1, len(m) + 1)]
    value_cache = {}

    def value(i, s):
        if (i, s) not in value_cache:
            value_cache[(i, s)] = Fit.Value(items[i][0], items[i][1], s, prof, cost)
        return value_cache[(i, s)]

    def wrong(i, s):
        b = dict(Fit.Budget(items[i][0], items[i][1], cost))
        t = sum(b.values()) or 1
        use = ROLEUSE[ROLE[s]]
        bad = sum(v for k, v in b.items() if FAM.get(k, "spell" if k.startswith("sp_") else "other") not in use)
        return bad / t > 0.40

    listed = collections.defaultdict(set)
    for s, ids in fx["naxx"].items():
        for i in ids:
            listed[i].add(s)
    drops = {b: [i for i in ids if budget(i) > 0] for b, ids in fx["bosses"].items()}
    naxx = sorted({i for ids in drops.values() for i in ids})

    # 1. every Naxx BiS piece
    pairs = named = 0
    misses = []
    for i in naxx:
        if i not in listed:
            continue
        m = set(mains(i))
        for s in listed[i]:
            pairs += 1
            named += s in m
            if s not in m:
                misses.append("%s (%s)" % (items[i][2]["name"], s))

    # 2. the season
    def slot_of(i):
        info = items[i][2]["info"]
        if info["slot"] == 13:
            return "offhand" if info.get("weapon") in (5, 7) or info.get("hand") == 3 else "mainhand"
        return info["slot"]
    cap = lambda sl: 2 if sl in (11, 12) else 1

    def season(seed, weeks, engine):
        rnd = random.Random(seed)
        people = []
        for s, n in ROSTER:
            for k in range(n):
                g = collections.defaultdict(list)
                for i in fx["aq"][s]:
                    g[slot_of(i)].append(i)
                people.append({"spec": s, "gear": g, "got": set()})
        st = collections.Counter()
        for w in range(weeks):
            here = [p for p in people if rnd.random() < 0.9]
            specs = sorted({p["spec"] for p in here})
            for b in sorted(drops):
                pool = drops[b]
                for i in rnd.sample(pool, min(1 if b == "trash" else 2, len(pool))):
                    sl = slot_of(i)
                    f = (lambda x, s: value(x, s)) if engine == "new" else (lambda x, s: budget(x))
                    worst = lambda p: 0 if len(p["gear"][sl]) < cap(sl) else min(f(c, p["spec"]) for c in p["gear"][sl])
                    if engine == "new":
                        ok = set(mains(i, specs))
                        cand = [p for p in here if p["spec"] in ok and i not in p["got"]]
                    else:
                        cand = [p for p in here if i not in p["got"] and value(i, p["spec"]) is not None
                                and Fit.CanEquip(items[i][1], fx["class"][p["spec"]])
                                and not (items[i][2]["info"].get("armor") and items[i][2]["info"]["slot"] != 4
                                         and items[i][2]["info"]["armor"] > dict(Fit.WEAR)[fx["class"][p["spec"]]])]
                    wanted = {p["spec"] for p in here if i not in p["got"]} & listed.get(i, set())
                    st["drops"] += 1
                    st["bisdrops"] += bool(wanted)
                    if not cand:
                        st["de"] += 1
                        st["de_bis"] += bool(wanted)
                        continue
                    p = max(cand, key=lambda p: (f(i, p["spec"]) - worst(p), -len(p["got"]), rnd.random()))
                    if len(p["gear"][sl]) >= cap(sl):
                        p["gear"][sl].remove(min(p["gear"][sl], key=lambda c: f(c, p["spec"])))
                    p["gear"][sl].append(i)
                    p["got"].add(i)
                    st["given"] += 1
                    st["wrong"] += wrong(i, p["spec"])
                    if wanted:
                        st["owner"] += p["spec"] in wanted
                    st["bisgot"] += p["spec"] in listed.get(i, set())
        naxx_bis = sum(len([i for i in set(fx["naxx"][p["spec"]]) if i in set(naxx)]) for p in people)
        return st, [len(p["got"]) for p in people], st["bisgot"] / max(1, naxx_bis)

    res = {}
    for engine in ("old", "new"):
        agg, spread, comp = collections.Counter(), [], []
        for r in range(a.seasons):
            st, loot, c = season(1000 + r, 8, engine)
            agg.update(st); spread.append((min(loot), statistics.median(loot), max(loot))); comp.append(c)
        g = agg["given"] or 1
        res[engine] = {"wrong": agg["wrong"] / g, "owner": agg["owner"] / max(1, agg["bisdrops"] - agg["de_bis"]),
                       "bis_de": agg["de_bis"] / max(1, agg["bisdrops"]), "de": agg["de"] / max(1, agg["drops"]),
                       "fewest": statistics.mean(x[0] for x in spread), "most": statistics.mean(x[2] for x in spread),
                       "bis": statistics.mean(comp)}
    o, n = res["old"], res["new"]
    print("Naxxramas test: the engine learned from AQ gear only, graded by the Naxx BiS lists")
    print("  Naxx BiS pieces whose spec the engine names a main user: %d of %d (%.0f%%)" % (named, pairs, 100 * named / pairs))
    print("  40-man season (%d seasons x 8 weeks)        old way   engine" % a.seasons)
    print("    went to someone with no use for most of it  %5.1f%%   %5.1f%%" % (100 * o["wrong"], 100 * n["wrong"]))
    print("    BiS drop went to a spec whose list names it %5.1f%%   %5.1f%%" % (100 * o["owner"], 100 * n["owner"]))
    print("    BiS drop disenchanted                       %5.1f%%   %5.1f%%" % (100 * o["bis_de"], 100 * n["bis_de"]))
    print("    all drops disenchanted                      %5.1f%%   %5.1f%%" % (100 * o["de"], 100 * n["de"]))
    print("    items per raider: fewest / most         %4.1f / %4.1f  %4.1f / %4.1f" % (o["fewest"], o["most"], n["fewest"], n["most"]))
    print("    Naxx BiS pieces each raider ends with       %5.0f%%   %5.0f%%" % (100 * o["bis"], 100 * n["bis"]))
    if not a.quiet and misses:
        print("  not named: " + "; ".join(misses))
    fails = []
    if named / pairs < BARS["named"]: fails.append("names %.0f%% of BiS owners (bar %d%%)" % (100 * named / pairs, 100 * BARS["named"]))
    if n["wrong"] > BARS["wrong"]: fails.append("%.1f%% went to someone with no use for it (bar %d%%)" % (100 * n["wrong"], 100 * BARS["wrong"]))
    if n["owner"] < BARS["owner"]: fails.append("BiS to its owner %.0f%% (bar %d%%)" % (100 * n["owner"], 100 * BARS["owner"]))
    if n["bis_de"] > BARS["bis_de"]: fails.append("%.1f%% of BiS drops disenchanted (bar %d%%)" % (100 * n["bis_de"], 100 * BARS["bis_de"]))
    if n["wrong"] >= o["wrong"] or n["bis"] <= o["bis"]: fails.append("no better than the old way")
    print("NAXX OK" if not fails else "NAXX FAILED: " + "; ".join(fails))
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
