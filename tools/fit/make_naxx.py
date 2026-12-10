# Builds tools/fit/naxx.json, the offline fixture for the Naxxramas season test (tools/fit/naxx.py). Run once;
# needs GitHub (WoWSims' Classic item database). The BiS lists are wowforever.be's Classic phase 5 (AQ) and phase 6
# (Naxxramas) lists, built from Icy Veins, read Dec 10, 2026.
#   python3 tools/fit/make_naxx.py [--db path/to/classic/db.json]
import argparse, json, os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from naxx_lists import P5, P6, CLASS

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
# WoWSims Classic stat numbers -> the engine's words (Classic hit and crit are percents: their own costs, below)
STAT = {0: "str", 1: "agi", 3: "int", 4: "spi", 6: "sp_arcane", 7: "sp_fire", 8: "sp_frost", 9: "sp_holy", 10: "sp_nature",
        11: "sp_shadow", 12: "mp5", 13: "spellhit", 14: "spellcrit", 16: "spellpen", 17: "ap", 18: "hit", 19: "crit",
        27: "rap", 28: "defense", 29: "block", 30: "blockvalue", 31: "dodge", 32: "parry"}
RANGED = {1: 1, 2: 2, 3: 3, 6: 4, 8: 5, 4: 6, 5: 7, 7: 8}   # Classic's ranged numbering -> Forever's


def item_of(it):
    s = {k: v for k, v in enumerate(it.get("stats") or []) if v}
    st = {STAT[k]: v for k, v in s.items() if k in STAT}
    dmg, heal = s.get(5, 0) + s.get(42, 0), s.get(5, 0) + s.get(41, 0)
    if dmg or heal:
        st["spelldmg"], st["healing"] = dmg, heal
    if it.get("weaponDamageMax"):
        st["dps"] = (it["weaponDamageMin"] + it["weaponDamageMax"]) / 2 / it["weaponSpeed"]
    info = {"slot": it.get("type"), "ilvl": it.get("ilvl")}
    if it.get("armorType"): info["armor"] = it["armorType"]
    if it.get("weaponType"): info["weapon"] = it["weaponType"]
    if it.get("handType"): info["hand"] = it["handType"]
    if it.get("rangedWeaponType"): info["ranged"] = RANGED.get(it["rangedWeaponType"])
    if info.get("weapon") == 7:
        st.pop("blockvalue", None)   # a shield's own block value: the game doesn't show it, so neither does this
    return {"name": it["name"], "stats": st, "info": info}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", default="")
    a = ap.parse_args()
    path = a.db
    if not path:
        d = tempfile.mkdtemp()
        run = lambda *x: subprocess.run(x, cwd=d, check=True, capture_output=True)
        run("git", "clone", "-q", "--depth", "1", "--filter=blob:none", "--sparse", "https://github.com/wowsims/classic.git", ".")
        run("git", "sparse-checkout", "set", "--no-cone", "/assets/database/db.json")
        path = os.path.join(d, "assets", "database", "db.json")
    db = json.load(open(path))
    by = {i["id"]: i for i in db["items"]}
    items, bosses = {}, {}
    for lists in (P5, P6):
        for ids in lists.values():
            for i in ids:
                items[i] = item_of(by[i])
    for it in db["items"]:
        src = [x.get("drop") or {} for x in it.get("sources") or []]
        if it.get("quality") == 4 and any(s.get("zoneId") == 3456 for s in src):
            npc = next((s.get("npcId") for s in src if s.get("zoneId") == 3456), None) or "trash"
            items[it["id"]] = item_of(it)
            bosses.setdefault(str(npc), []).append(it["id"])
    out = {"source": "WoWSims Classic item database (github.com/wowsims/classic); BiS lists: wowforever.be (Icy Veins), Classic phases 5 and 6",
           "aq": P5, "naxx": P6, "class": CLASS, "bosses": bosses, "items": {str(k): v for k, v in sorted(items.items())}}
    json.dump(out, open(os.path.join(ROOT, "tools", "fit", "naxx.json"), "w"), indent=0, sort_keys=True)
    print("fixture: %d items, %d bosses" % (len(items), len(bosses)))


if __name__ == "__main__":
    main()
