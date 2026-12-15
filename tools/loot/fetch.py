# The loot-table robot (Update 19): reads wowtbc.gg's WoW Forever raid loot tables (the JSON each page is built from):
# every boss in order and every item it drops, and writes Data/RaidLoot.lua for the Loot tab. Run by
# .github/workflows/bis.yml every 4 hours. python3 tools/loot/fetch.py [--from-dir DIR] to test with saved pages.
# Writes only when the loot itself changed (not the date), and prints "changed: ..." when it did.
# tools/loot/extra.json: drops the guild has seen that wowtbc.gg doesn't list yet (the Barrow Deeps shards).
import json, os, sys, time, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HERE = os.path.join(ROOT, "tools", "loot")
OUT = os.path.join(ROOT, "Data", "RaidLoot.lua")
PAGE = "https://wowtbc.gg/page-data/warcraftforever/loot-tables/raids/{slug}/page-data.json"
# wowtbc.gg's page for each raid the addon carries (Update 15: the guild's 10- and 20-player raids only)
RAIDS = [("bd", "barrow-deeps"), ("hyjal", "hyjal-summit")]
UA = {"User-Agent": "GHCLabs-loot-robot (github.com/PetcoWoW/GHCLabs)"}
NAMES = {"Unknown": "Boss not known yet"}


def fetch(slug, src_dir=None):
    if src_dir:
        path = os.path.join(src_dir, slug + ".json")
        return json.load(open(path, encoding="utf-8")) if os.path.exists(path) else None
    for attempt in range(3):
        try:
            with urllib.request.urlopen(urllib.request.Request(PAGE.format(slug=slug), headers=UA), timeout=30) as r:
                return json.loads(r.read().decode("utf-8"))
        except Exception as e:  # noqa: BLE001 - one bad page shouldn't stop the rest
            print("  retry", slug, e)
            time.sleep(3 * (attempt + 1))
    return None


def lua(x):
    return '"' + str(x).replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    src_dir = sys.argv[sys.argv.index("--from-dir") + 1] if "--from-dir" in sys.argv else None
    extra = json.load(open(os.path.join(HERE, "extra.json"), encoding="utf-8"))
    old = {}
    old_path = os.path.join(HERE, "raids.json")
    if os.path.exists(old_path):
        old = json.load(open(old_path, encoding="utf-8"))
    raids = {}
    for key, slug in RAIDS:
        data = fetch(slug, src_dir)
        loot = (((data or {}).get("result") or {}).get("pageContext") or {}).get("loot") or []
        bosses = []
        for b in (loot[0].get("bosses") if loot else []) or []:
            ids = []
            for it in b.get("items") or []:
                iid = it.get("id") if isinstance(it, dict) else it
                if isinstance(iid, int) and iid not in ids:
                    ids.append(iid)
            name = NAMES.get(b.get("name"), b.get("name") or "?")
            for iid in extra.get(key, {}).get(b.get("name"), []):
                if iid not in ids:
                    ids.append(iid)
            bosses.append([name, ids])
        if not bosses:
            # a page that didn't load keeps what we had: never empty a raid's table
            print(f"{slug}: nothing read, keeping the last table")
            bosses = old.get(key) or []
        else:
            print(f"{slug}: {len(bosses)} bosses, {sum(len(b[1]) for b in bosses)} items")
        raids[key] = bosses
    # what changed, boss by boss
    changes = []
    for key, _ in RAIDS:
        before = {b[0]: set(b[1]) for b in old.get(key) or []}
        for name, ids in raids[key]:
            add = len(set(ids) - before.get(name, set()))
            if name not in before and ids:
                changes.append(f"{name} ({len(ids)} items, new)")
            elif add:
                changes.append(f"{name} +{add}")
    same = all(old.get(k) == raids[k] for k, _ in RAIDS)
    if same and os.path.exists(OUT):
        print("no change")
        return
    raids["read"] = time.strftime("%Y-%m-%d", time.gmtime())
    raids["from"] = "wowtbc.gg's WoW Forever raid loot tables, plus tools/loot/extra.json (drops wowtbc.gg doesn't list yet)"
    json.dump(raids, open(old_path, "w", encoding="utf-8"), indent=1)
    L = ["-- GHCLabs (Update 19): the full loot table of Forever's raids, every boss in order and every drop, so the Loot tab",
         "-- shows everything, not only what has dropped for us. From " + raids["from"] + ", read " + raids["read"] + ".",
         "-- Written by the loot robot (tools/loot/fetch.py, every 4 hours). Drops we see that aren't here are added by themselves.",
         "local ADDON, FT = ...", "FT.RaidLoot = {", '    read = "' + raids["read"] + '",']
    for key, _ in RAIDS:
        L.append("    " + key + " = {")
        for name, ids in raids[key]:
            L.append("        { " + lua(name) + ", { " + ", ".join(str(i) for i in ids) + " } },")
        L.append("    },")
    L.append("}")
    open(OUT, "w", encoding="utf-8").write("\n".join(L) + "\n")
    if changes:
        print("changed: raid loot tables: " + "; ".join(changes[:12]) + (f" (+{len(changes) - 12} more)" if len(changes) > 12 else ""))


if __name__ == "__main__":
    main()
