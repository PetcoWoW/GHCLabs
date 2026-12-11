# A Forever season with the guild's own raiders (Dec 10): Hyjal Summit (20), Barrow Deeps (two 10s) and Onyxia's
# Lair (40, filled with pugs) every week, on the real loot tables (tools/fit/forever_loot.json, from wowtbc.gg plus
# the guild's raid item log) with the real stats (WoWSims' Forever item database), the fit engine (Extra/Spare14.lua)
# and its learned profiles (Extra/Spare15.lua) deciding who each item is for, and four ways of picking among them.
#
# Raiders: from a GHCLabs saved file (specs, and the gear their addons shared; missing slots take the spec's pre-raid
# #1). Not in the repo: it's the guild's data.  Made up where the file can't know: 4 nice passers (pass 60% when
# someone else here wants it too; never on their own soft reserve), one raider joining in week 4, 92% attendance
# for regulars, pugs new every week.
#   python3 tools/fit/forever_sim.py --save path/to/GHCLabs.lua --db path/to/wowsims/db.json [--seasons 200]
import argparse, collections, importlib.util, json, os, random, statistics, sys
import lupa

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools", "bis"))
_s = importlib.util.spec_from_file_location("fitbuild", os.path.join(ROOT, "tools", "fit", "build.py"))
fb = importlib.util.module_from_spec(_s); _s.loader.exec_module(fb)

SYSTEMS = ["Biggest upgrade (now)", "MS +1", "Suicide Kings", "Soft reserve (2)"]
# the raiders come from --raiders (a JSON file outside the repo: {"core": [...], "bench": [...], "extra": {name: spec}});
# guild names never go in the repo
TONIGHT, BENCH, EXTRA = [], [], {}
PUG_COMP = ["protection-warrior", "fury-warrior", "fury-warrior", "combat-rogue", "combat-rogue", "survival-hunter",
            "marksmanship-hunter", "frost-mage", "fire-mage", "destruction-warlock", "affliction-warlock", "holy-priest",
            "holy-paladin", "restoration-druid", "restoration-shaman", "balance-druid", "retribution-paladin", "arms-warrior",
            "shadow-priest", "elemental-shaman"]
INV = {1: 1, 2: 2, 3: 3, 5: 5, 6: 8, 7: 9, 8: 10, 9: 6, 10: 7, 11: 11, 12: 11, 13: 12, 14: 12, 15: 4, 16: 13, 17: 13, 18: 14}
# the independent judge: which stat family each stat is, and who has any use for it (hit, crit, haste: shared ratings)
FAM = {"str": "phys", "agi": "phys", "ap": "phys", "rap": "phys", "wdps": "phys", "antidodge": "phys", "arpen": "phys",
       "feralap": "phys", "int": "mana", "spi": "mana", "mp5": "mana", "spelldmg": "spell", "spellpen": "spell",
       "healing": "heal", "defense": "tank", "dodge": "tank", "parry": "tank", "block": "tank", "blockvalue": "tank",
       "hit": "any", "crit": "any", "haste": "any", "hp5": "any"}
def role(s):
    if s in ("protection-warrior", "feral-tank-druid"): return {"phys", "tank"}
    if s == "protection-paladin": return {"phys", "tank", "mana", "spell"}
    if s in ("enhancement-shaman", "retribution-paladin", "shockadin-paladin"): return {"phys", "mana", "spell"}
    if s.startswith("restoration") or s in ("holy-priest", "holy-paladin", "discipline-priest"): return {"mana", "heal"}
    if any(s.startswith(x) for x in ("arcane", "fire", "frost", "affliction", "demonology", "destruction", "shadow", "balance", "elemental")):
        return {"mana", "spell"}
    if s.endswith("hunter"): return {"phys", "mana"}       # hunters drink mana: Intellect is theirs too
    return {"phys"}


def load_save(path):
    L = lupa.LuaRuntime(unpack_returned_tuples=True)
    L.execute(open(path, encoding="utf-8", errors="replace").read())
    def conv(t):
        if lupa.lua_type(t) == "table":
            return {(int(k) if isinstance(k, float) else k): conv(v) for k, v in t.items()}
        return t
    return conv(L.globals().GHCLabsDB)


def setup(a):
    db = json.load(open(a.db)); by = {i["id"]: i for i in db["items"]}
    loot = json.load(open(os.path.join(ROOT, "tools", "fit", "forever_loot.json")))
    sv = load_save(a.save)
    L = lupa.LuaRuntime(unpack_returned_tuples=True)
    L.execute("FT = {}")
    for f in ("Extra/Spare14.lua", "Extra/Spare15.lua"):
        L.execute("local f = load(...); f('GHCLabs', FT)", open(os.path.join(ROOT, f), encoding="utf-8").read())
    Fit, prof = L.eval("FT.Fit"), L.eval("FT.FitData.profiles")
    L.execute("FT2 = {}")
    bis = L.execute("local f = load(...); f('GHCLabs', FT2); return FT2.BiSData", open(os.path.join(ROOT, "Data", "BiS.lua"), encoding="utf-8").read())
    items = {}

    def get(i):
        if i not in items:
            x = by.get(i)
            v = fb.item_of(x) if x else None
            items[i] = (L.table_from(v[0]), L.table_from(v[1]), x["name"], v[1]) if v and any(v[0].values()) else None
        return items[i]
    pools = {r: {b: [i for i in ids if get(i)] for b, ids in loot[r].items()} for r in ("hyjal", "barrow", "onyxia")}
    def prebis(slug):
        out = []
        lists = bis.lists[slug]
        ph = lists and (lists["pre-raid-realistic"] or lists["pre-raid"])
        if ph:
            for s in range(1, len(bis.slots) + 1):
                c = ph[bis.slots[s]]
                if c and len(c) >= 1:
                    out.append(c[1][1])
                    if bis.slots[s] in ("finger", "trinket", "ring", "rings", "trinkets") and len(c) >= 2:
                        out.append(c[2][1])
        return [i for i in out if get(i)]
    mcache, vcache = {}, {}
    def mains(i, specs):
        k = (i, specs)
        if k not in mcache:
            m, _ = Fit.Mains(items[i][0], items[i][1], L.table_from(list(specs)), prof)
            mcache[k] = {m[j][1] for j in range(1, len(m) + 1)}
        return mcache[k]
    def value(i, s):
        if (i, s) not in vcache:
            vcache[(i, s)] = Fit.Value(items[i][0], items[i][1], s, prof) if get(i) else 0
        return vcache[(i, s)]
    def wrong(i, s):
        b = dict(Fit.Budget(items[i][0], items[i][1]))
        t = sum(b.values()) or 1
        use = role(s) | {"any"}
        return sum(v for k, v in b.items() if FAM.get(k, "spell" if k.startswith("sp_") else "other") not in use) / t > 0.40
    raiders = {}
    for n in TONIGHT + BENCH:
        r = sv["roster"].get(n) or {}
        slug = r.get("spec") or EXTRA.get(n)
        worn = [i for i in ((sv["gear"].get(n) or {}).get("slots") or {}).values() if get(i)]
        raiders[n] = {"spec": slug, "worn": worn, "fill": prebis(slug)}
    return dict(items=items, get=get, pools=pools, mains=mains, value=value, wrong=wrong, raiders=raiders, prebis=prebis)


def kind_of(S, i):
    info = S["items"][i][3]
    if info["slot"] == 13:
        return "offhand" if info.get("weapon") in (5, 7) or info.get("hand") == 3 else "mainhand"
    return info["slot"]
cap = lambda k: 2 if k in (11, 12) else 1


def person(S, name, spec, worn, fill, kind="regular", att=0.92, join=0, pug=False):
    g = collections.defaultdict(list)
    for i in worn:
        k = kind_of(S, i)
        if len(g[k]) < cap(k): g[k].append(i)
    for i in fill:                                    # empty slots: the spec's pre-raid #1
        k = kind_of(S, i)
        if len(g[k]) < cap(k): g[k].append(i)
    return {"name": name, "spec": spec, "gear": g, "got": [], "kind": kind, "att": att, "join": join, "pug": pug,
            "plus": 0, "dry": 0, "maxdry": 0, "nights": 0, "start": None}


def power(S, p):
    return sum(S["value"](i, p["spec"]) for k, v in p["gear"].items() for i in v)


def season(seed, system, S):
    rnd = random.Random(seed)
    core = [person(S, n, r["spec"], r["worn"], r["fill"]) for n, r in S["raiders"].items()]
    order = list(range(len(TONIGHT))); rnd.shuffle(order)
    for j in order[:4]: core[j]["kind"] = "passer"
    core[order[4]]["kind"], core[order[4]]["join"] = "new", 3
    for p in core[len(TONIGHT):]: p["att"] = 0.5                 # the bench fills seats
    for p in core: p["start"] = power(S, p)
    sk = [p for p in core if p["kind"] != "new"]; rnd.shuffle(sk)
    st = collections.Counter()

    def up(p, i):
        k = kind_of(S, i); cur = p["gear"][k]
        worst = 0 if len(cur) < cap(k) else min(S["value"](c, p["spec"]) for c in cur)
        return S["value"](i, p["spec"]) - worst

    def night(raid, here, w):
        specs = tuple(sorted({p["spec"] for p in here}))
        for p in here:
            p["nights"] += 1; p["gotnight"] = False
        pool_all = [i for ids in S["pools"][raid].values() for i in ids]
        if system == "Soft reserve (2)":
            for p in here:
                c = sorted({i for i in pool_all if p["spec"] in S["mains"](i, specs) and i not in p["got"]}, key=lambda i: -up(p, i))
                p["res"] = set([i for i in c if up(p, i) > 0][:2])
        for b, pool in S["pools"][raid].items():
            if raid == "hyjal": n = 2
            elif raid == "onyxia": n = 4
            else: n = 1 if b != "Trash" else (1 if rnd.random() < 0.3 else 0)
            weights = [0.25 if S["items"][i][3].get("ilvl", 65) >= 75 else 1 for i in pool]
            picked = set()
            while len(picked) < min(n, len(pool)):
                picked.add(rnd.choices(pool, weights)[0])
            for i in picked:
                ok = S["mains"](i, specs)
                want = [p for p in here if p["spec"] in ok and i not in p["got"] and up(p, i) > 0]
                st[raid + " drops"] += 1
                st["drops early" if w < 2 else ("drops late" if w >= 6 else "drops mid")] += 1
                reserved = [p for p in want if i in p.get("res", ())] if system == "Soft reserve (2)" else []
                if len(want) > 1:
                    keep = [p for p in want if p["kind"] != "passer" or p in reserved or rnd.random() >= 0.6]
                    want = keep or want
                if not want:
                    st[raid + " de"] += 1
                    st["de early" if w < 2 else ("de late" if w >= 6 else "de mid")] += 1
                    continue
                if system == "Biggest upgrade (now)":
                    p = max(want, key=lambda p: (up(p, i), rnd.random()))
                elif system == "Suicide Kings":
                    core_w = [p for p in want if p in sk]
                    if core_w:
                        p = min(core_w, key=lambda p: sk.index(p)); sk.remove(p); sk.append(p)
                    else:
                        p = rnd.choice(want)
                elif system == "Soft reserve (2)" and reserved:
                    p = rnd.choice(reserved)
                else:
                    low = min(q["plus"] for q in want)
                    p = rnd.choice([q for q in want if q["plus"] == low])
                k = kind_of(S, i); cur = p["gear"][k]
                if len(cur) >= cap(k): cur.remove(min(cur, key=lambda c: S["value"](c, p["spec"])))
                cur.append(i); p["got"].append(i); p["plus"] += 1; p["gotnight"] = True
                st["given"] += 1; st["wrong"] += S["wrong"](i, p["spec"])
                if p["pug"]: st["to pugs"] += 1
                if raid == "onyxia": st["ony given"] += 1
        for p in here:
            if not p["pug"]:
                p["dry"] = 0 if p["gotnight"] else p["dry"] + 1
                p["maxdry"] = max(p["maxdry"], p["dry"])

    for w in range(8):
        live = [p for p in core if p["join"] <= w]
        regs = [p for p in live if p["att"] > 0.9 and rnd.random() < p["att"]]
        bench = [p for p in live if p["att"] <= 0.9 and rnd.random() < p["att"]]
        hy = (regs + bench)[:20]
        night("hyjal", hy, w)
        # Barrow Deeps: the same people in two 10s, tanks and healers spread across both
        pr = lambda p: 0 if role(p["spec"]) & {"tank"} else (1 if "heal" in role(p["spec"]) else 2)
        g = sorted(hy, key=pr)
        night("barrow", g[0::2], w); night("barrow", g[1::2], w)
        # Onyxia: whoever comes, pugs to 40
        ony = list(hy)
        k = 0
        while len(ony) < 40:
            s = PUG_COMP[k % len(PUG_COMP)]; k += 1
            ony.append(person(S, "pug", s, [], S["prebis"](s), pug=True))
        night("onyxia", ony, w)
    return st, core


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--save", required=True)
    ap.add_argument("--db", required=True)
    ap.add_argument("--raiders", required=True, help="JSON outside the repo: core, bench, extra")
    ap.add_argument("--seasons", type=int, default=200)
    a = ap.parse_args()
    r = json.load(open(a.raiders))
    TONIGHT[:] = r["core"]; BENCH[:] = r.get("bench", []); EXTRA.update(r.get("extra", {}))
    S = setup(a)
    print("raiders: " + ", ".join("%s (%s, %d worn)" % (n, r["spec"], len(r["worn"])) for n, r in S["raiders"].items()))
    print("judgeable items: " + ", ".join("%s %d" % (r, sum(len(v) for v in S["pools"][r].values())) for r in S["pools"]))
    rows = {}
    for system in SYSTEMS:
        agg = collections.Counter(); kinds = collections.defaultdict(list); spread, dry, gain = [], [], []
        for r in range(a.seasons):
            st, core = season(900 + r, system, S)
            agg.update(st)
            reg = [p for p in core if p["kind"] in ("regular", "passer") and p["att"] > 0.9]
            spread.append((min(len(p["got"]) for p in reg), max(len(p["got"]) for p in reg)))
            dry.append(max(p["maxdry"] for p in core if p["kind"] != "new"))
            for p in core:
                kinds[p["kind"] if p["att"] > 0.9 or p["kind"] == "new" else "bench"].append(len(p["got"]) / max(1, p["nights"]))
                gain.append(power(S, p) / p["start"] - 1 if p["start"] else 0)
        rows[system] = [
            ("items a raid night, regulars", "%.2f" % statistics.mean(kinds["regular"])),
            ("items a raid night, nice passers", "%.2f" % statistics.mean(kinds["passer"])),
            ("items a raid night, bench", "%.2f" % statistics.mean(kinds["bench"])),
            ("items a raid night, new (week 4)", "%.2f" % statistics.mean(kinds["new"])),
            ("fewest / most items, regulars", "%.1f / %.1f" % (statistics.mean(x[0] for x in spread), statistics.mean(x[1] for x in spread))),
            ("longest dry streak (raid nights)", "%.1f" % statistics.mean(dry)),
            ("useful gear gained by season end", "+%.0f%%" % (100 * statistics.mean(gain))),
            ("Onyxia loot going to pugs", "%.0f%%" % (100 * agg["to pugs"] / max(1, agg["ony given"]))),
            ("went to someone with no use for most of it", "%.1f%%" % (100 * agg["wrong"] / max(1, agg["given"]))),
            ("disenchanted: weeks 1-2 / weeks 7-8", "%.0f%% / %.0f%%" % (100 * agg["de early"] / max(1, agg["drops early"]), 100 * agg["de late"] / max(1, agg["drops late"]))),
            ("disenchanted: Hyjal / Barrow / Onyxia", "%.0f%% / %.0f%% / %.0f%%" % tuple(100 * agg[r + " de"] / max(1, agg[r + " drops"]) for r in ("hyjal", "barrow", "onyxia"))),
        ]
    print("%d seasons x 8 weeks: Hyjal 20 + Barrow Deeps 2x10 + Onyxia 40 every week" % a.seasons)
    print("%-44s" % "" + "".join("%-24s" % s for s in SYSTEMS))
    for j in range(len(rows[SYSTEMS[0]])):
        print("%-44s" % rows[SYSTEMS[0]][j][0] + "".join("%-24s" % rows[s][j][1] for s in SYSTEMS))


if __name__ == "__main__":
    main()
