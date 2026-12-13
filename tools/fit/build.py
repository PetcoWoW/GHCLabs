# The fit robot (Update 15): learns every spec's stat profile from the gear its own lists pick, and writes the
# profiles to Extra/Spare15.lua for the advisor's fit engine (Extra/Spare14.lua).
#
# Jay, Dec 10: the weights come from the gear, never hand-taught; the sims only point at the gear. So for each spec:
# its wowtbc.gg BiS lists (both pre-raid phases, the top 5 per slot, the #1 weighing most) plus WoWSims' gear set;
# every item's real stats from WoWSims' Forever item database; and the engine file itself (run here through lupa,
# so the robot and the game share one piece of code) turns that gear into the profile.
#
#   python3 tools/fit/build.py [--db path/to/db.json]     (no --db: fetches WoWSims' database from GitHub)
import argparse, json, os, subprocess, sys, tempfile
import lupa

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "Extra", "Spare15.lua")
REPO = "https://github.com/wowsims/forever.git"
TOP = 5
sys.path.insert(0, os.path.join(ROOT, "tools", "bis"))
from build import RETIRED  # noqa: E402  (specs we don't carry)

# WoWSims Forever stat numbers (proto/common.proto) -> the engine's words. Stamina (2) and armour (27, 28) are left
# out: every spec takes them, and the game can't tell bonus armour apart.
STAT = {0: "str", 1: "agi", 3: "int", 4: "healing", 5: "spelldmg", 6: "sp_arcane", 7: "sp_fire", 8: "sp_frost",
        9: "sp_holy", 10: "sp_nature", 11: "sp_shadow", 12: "spellpen", 13: "spi", 14: "ap", 15: "rap", 16: "feralap",
        17: "hit", 18: "crit", 19: "haste", 20: "arpen", 21: "antidodge", 22: "defense", 23: "block", 24: "blockvalue",
        25: "dodge", 26: "parry", 31: "mp5", 39: "hp5"}


def item_of(it):
    """A WoWSims item -> (stats, info) in the engine's words, or None."""
    so = list((it.get("scalingOptions") or {}).values())
    if not so:
        return None
    so = so[0]
    stats = {}
    for k, v in (so.get("stats") or {}).items():
        key = STAT.get(int(k))
        if key and v:
            stats[key] = v
    if so.get("unroundedDps"):
        stats["dps"] = so["unroundedDps"]
    info = {"slot": it.get("type"), "ilvl": so.get("ilvl")}
    for a, b in (("armor", "armorType"), ("weapon", "weaponType"), ("hand", "handType"), ("ranged", "rangedWeaponType")):
        if it.get(b):
            info[a] = it[b]
    if info.get("weapon") == 7:
        stats.pop("blockvalue", None)   # every shield's own block value: the game doesn't show it either
    return stats, info


def clone():
    d = tempfile.mkdtemp(prefix="wowsims-db-")
    run = lambda *a: subprocess.run(a, cwd=d, check=True, capture_output=True)
    run("git", "clone", "-q", "--depth", "1", "--filter=blob:none", "--sparse", REPO, ".")
    run("git", "sparse-checkout", "set", "--no-cone", "/assets/database/db.json")
    return os.path.join(d, "assets", "database", "db.json")


def lua_val(v):
    if isinstance(v, dict):
        parts = []
        for k in sorted(v, key=lambda x: (isinstance(x, str), x)):
            key = ("[%d]" % k) if isinstance(k, int) else (k if k.isidentifier() else '["%s"]' % k)
            parts.append("%s = %s" % (key, lua_val(v[k])))
        return "{ " + ", ".join(parts) + " }"
    if isinstance(v, float):
        return "%.4f" % v
    if isinstance(v, int):
        return str(v)
    return '"%s"' % v


def engine(L):
    src = open(os.path.join(ROOT, "Extra", "Spare14.lua"), encoding="utf-8").read()
    return L.execute("local f = load(...); return f('GHCLabs', {})", src)


def to_lua(L, x):
    if isinstance(x, dict):
        return L.table_from({k: to_lua(L, v) for k, v in x.items()})
    if isinstance(x, (list, tuple)):
        return L.table_from([to_lua(L, v) for v in x])
    return x


def from_lua(t):
    if lupa.lua_type(t) == "table":
        return {(k if not isinstance(k, float) else int(k)): from_lua(v) for k, v in t.items()}
    return t


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", default="")
    a = ap.parse_args()
    db = json.load(open(a.db or clone()))
    items = {i["id"]: i for i in db["items"]}
    L = lupa.LuaRuntime(unpack_returned_tuples=True)
    L.execute("FT = {}")
    bis_src = open(os.path.join(ROOT, "Data", "BiS.lua"), encoding="utf-8").read()
    bis = L.execute("local f = load(...); f('GHCLabs', FT); return FT.BiSData", bis_src)
    ws = json.load(open(os.path.join(ROOT, "tools", "wowsims", "wowsims.json")))["specs"]
    gear, cls, counts = {}, {}, {}
    for i in range(1, len(bis.specs) + 1):
        slug, klass = bis.specs[i][1], bis.specs[i][2]
        if slug in RETIRED:
            continue
        lists = bis.lists[slug]
        g = []
        if lists:
            for phase in ("pre-raid", "pre-raid-realistic"):
                ph = lists[phase]
                if not ph:
                    continue
                for s in range(1, len(bis.slots) + 1):
                    cands = ph[bis.slots[s]]
                    if not cands:
                        continue
                    for rank in range(1, min(TOP, len(cands)) + 1):
                        x = items.get(cands[rank][1])
                        if x and item_of(x):
                            g.append(list(item_of(x)) + [1.0 / rank])
        for iid in ((ws.get(slug) or {}).get("gear") or {}).values():
            x = items.get(iid)
            if x and item_of(x):
                g.append(list(item_of(x)) + [1.0])
        if g:
            gear[slug], cls[slug], counts[slug] = g, klass, len(g)
    F = engine(L)
    prof = from_lua(F.Learn(to_lua(L, gear), to_lua(L, cls)))
    old = {}
    if os.path.exists(OUT):
        Lo = lupa.LuaRuntime(unpack_returned_tuples=True)
        Lo.execute("FT = {}")
        t = Lo.execute("local f = load(...); f('GHCLabs', FT); return FT.FitData", open(OUT, encoding="utf-8").read())
        old = from_lua(t.profiles) if t and t.profiles else {}
    # a spec "changed" when any stat's share moved by 2 points or more
    changed = sorted(s for s in prof if s not in old or any(
        abs(prof[s]["stats"].get(k, 0) - old[s]["stats"].get(k, 0)) >= 0.02 for k in set(prof[s]["stats"]) | set(old[s]["stats"])))
    out = ["-- GHCLabs (Update 15): every spec's stat profile, learned from the gear its BiS lists and WoWSims pick, by",
           "-- tools/fit/build.py with the fit engine (Extra/Spare14.lua). Don't edit by hand: the robot rewrites it.",
           "-- stats: the share of that gear's stat budget in each stat; kinds: the same for its weapons and ranged slot;",
           "-- armor: how often it wears each armour type (1 cloth .. 4 plate); own: how well its own gear matches it.",
           "local ADDON, FT = ...",
           "FT.FitData = {",
           '  updated = "%s",' % bis.updated,
           "  profiles = {"]
    for s in sorted(prof):
        p = dict(prof[s])
        p["stats"] = {k: v for k, v in p["stats"].items() if v >= 0.0005}
        p["kinds"] = {kd: {k: v for k, v in t.items() if v >= 0.0005} for kd, t in (p.get("kinds") or {}).items()}
        out.append('    ["%s"] = %s,' % (s, lua_val(p)))
    out += ["  },"]
    # (Update 17) epics whose worth is an effect the stat math can't see, added up: 1 a proc or on-use, 2 a bonus only
    # inside the raid's zone, 4 a bonus against one kind of creature (undead, demons...). Forever's gear (Jay, Dec 11) puts much of its value there; the advisor doesn't call
    # these "not an upgrade" on stats alone.
    effects = {}
    for iid, x in items.items():
        if (x.get("quality") or 0) < 4 or ((x.get("scalingOptions") or {}).get("0") or {}).get("ilvl", 0) < 55:
            continue
        v = (1 if any(e.get("proc") or e.get("onUse") or e.get("buffName") for e in (x.get("itemEffects") or [])) else 0) \
            + (2 if x.get("areaTypes") else 0) + (4 if x.get("mobTypes") else 0)
        if v:
            effects[iid] = v
    out.append("  -- epics with an effect (Update 17), added up: 1 a proc or on-use, 2 a bonus only in the raid's zone, 4 against a creature type")
    out.append("  effects = { " + ", ".join("[%d] = %d" % (k, effects[k]) for k in sorted(effects)) + " },")
    out += ["}", ""]
    old_eff = {}
    if os.path.exists(OUT):
        import re as _re
        m = _re.search(r"effects = \{([^}]*)\}", open(OUT, encoding="utf-8").read())
        if m:
            old_eff = {int(a): int(b) for a, b in _re.findall(r"\[(\d+)\] = (\d+)", m.group(1))}
    if old_eff != effects and old:
        changed = changed + ["effect items (%d now)" % len(effects)]
    open(OUT, "w", encoding="utf-8").write("\n".join(out))
    print("effect epics: %d" % len(effects))
    print("profiles for %d specs (%s items of gear learned from)" % (len(prof), sum(counts.values())))
    for s in sorted(prof):
        top = sorted(prof[s]["stats"].items(), key=lambda kv: -kv[1])[:5]
        print("  %-24s %s" % (s, ", ".join("%s %d%%" % (k, round(100 * v)) for k, v in top)))
    prof_changed = [c for c in changed if not c.startswith("effect items")]
    parts = (["stat profiles of " + ", ".join(prof_changed)] if prof_changed else []) + [c for c in changed if c.startswith("effect items")]
    if parts and old:
        print("changed: " + "; ".join(parts))


if __name__ == "__main__":
    main()
