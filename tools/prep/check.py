# The consumables check (Update 19, Jay Dec 15): once a day, every spec's raid list (Data/Extra1.lua, run as the
# addon runs it) next to that spec's Wowhead Forever consumables guide and WoWSims' own picks. Anything on our list
# that the guide doesn't mention, or a WoWSims pick we don't ask for, is written to tools/prep/CHECK.md; what's NEW
# since the last check is printed as "changed: ..." for the robot to post on the "Forever intel" issue.
# Nothing in the addon changes by itself: a person decides (Jay's rule for consumables: Wowhead is the source).
# python3 tools/prep/check.py [--offline]  (--offline: skip Wowhead, check WoWSims only)
import json, os, re, sys, time, urllib.request
import lupa.lua51 as lupa

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HERE = os.path.join(ROOT, "tools", "prep")
UA = {"User-Agent": "Mozilla/5.0 (GHCLabs consumables check; github.com/PetcoWoW/GHCLabs)"}
GUIDE = "https://www.wowhead.com/forever/guide/classes/{}/enchants-consumables-pve-{}"
# our spec -> Wowhead's guide (class/spec, role); specs Wowhead has no guide for are checked against WoWSims only
WOWHEAD = {
    "balance-druid": ("druid/balance", "dps"), "feral-tank-druid": ("druid/feral", "tank"), "feral-dps-druid": ("druid/feral", "dps"),
    "restoration-druid": ("druid/restoration", "healer"), "beast-mastery-hunter": ("hunter/beast-mastery", "dps"),
    "marksmanship-hunter": ("hunter/marksmanship", "dps"), "survival-hunter": ("hunter/survival", "dps"),
    "arcane-mage": ("mage/arcane", "dps"), "fire-mage": ("mage/fire", "dps"), "frost-mage": ("mage/frost", "dps"),
    "holy-paladin": ("paladin/holy", "healer"), "protection-paladin": ("paladin/protection", "tank"),
    "retribution-paladin": ("paladin/retribution", "dps"), "discipline-priest": ("priest/discipline", "healer"),
    "holy-priest": ("priest/holy", "healer"), "shadow-priest": ("priest/shadow", "dps"),
    "assassination-rogue": ("rogue/assassination", "dps"), "combat-rogue": ("rogue/combat", "dps"), "subtlety-rogue": ("rogue/subtlety", "dps"),
    "elemental-shaman": ("shaman/elemental", "dps"), "enhancement-shaman": ("shaman/enhancement", "dps"),
    "restoration-shaman": ("shaman/restoration", "healer"), "affliction-warlock": ("warlock/affliction", "dps"),
    "demonology-warlock": ("warlock/demonology", "dps"), "destruction-warlock": ("warlock/destruction", "dps"),
    "arms-warrior": ("warrior/arms", "dps"), "fury-warrior": ("warrior/fury", "dps"), "protection-warrior": ("warrior/protection", "tank"),
}
RETIRED = {"survival-melee-hunter"}
STONES = {12404, 12643}


def lists():
    """Every spec's list as the addon builds it (Data/Extra1.lua), with WoWSims' data as the addon has it."""
    ws = json.load(open(os.path.join(ROOT, "tools", "wowsims", "wowsims.json"), encoding="utf-8"))["specs"]
    L = lupa.LuaRuntime(unpack_returned_tuples=True)
    def tbl(x):
        if isinstance(x, dict): return L.table_from({k: tbl(v) for k, v in x.items()})
        if isinstance(x, list): return L.table_from([tbl(v) for v in x])
        return x
    FT = L.eval("{}")
    data = tbl({k: {"consumes": v.get("consumes") or {}} for k, v in ws.items()})
    L.globals().WSDATA = data
    L.execute("""
        local FT = ...
        FT.WowSims = {
            Spec = function(slug) return WSDATA[slug] end,
            Consumes = function(slug)
                local s = WSDATA[slug]
                if not s then return nil end
                local c = s.consumes
                return { flask = c.flask or {}, elixir = c.elixir or {}, food = c.food or {} }
            end,
        }
        FT.Share = { RaidHours = function() return 4 end }
    """, FT)
    src = open(os.path.join(ROOT, "Data", "Extra1.lua"), encoding="utf-8").read()
    L.execute(src, "GHCLabs", FT)
    P = FT.PREP
    out = {}
    for slug in P.specs.keys():
        if slug in RETIRED:
            continue
        items = {}
        for c in P.ForSpec(slug).values():
            items[c.kind] = int(c.id)
        out[slug] = items
    return out, ws


def page_text(url):
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=30) as r:
            html = r.read().decode("utf-8", "replace")
    except Exception as e:  # noqa: BLE001 - a guide that won't load is skipped, not a disagreement
        print("  can't read", url, e)
        return None
    return re.sub(r"\s+", " ", re.sub(r"<[^>]+>", " ", html)).lower()


def main():
    offline = "--offline" in sys.argv
    names = json.load(open(os.path.join(HERE, "names.json"), encoding="utf-8"))
    name = lambda i: names.get(str(i), f"item {i}")
    ours, ws = lists()
    found = []
    for slug, items in sorted(ours.items()):
        cons = (ws.get(slug) or {}).get("consumes") or {}
        # WoWSims: its flask, first food, and whether it uses our elixir at all
        for kind, key in (("flask", "flask"), ("food", "food")):
            theirs = cons.get(key) or []
            if theirs and items.get(kind) and items[kind] not in theirs and kind != "flask":
                found.append(f"{slug}: we ask for {name(items[kind])} ({kind}); WoWSims uses {name(theirs[0])}")
        if items.get("elixir") and cons.get("elixir") and items["elixir"] not in cons["elixir"]:
            found.append(f"{slug}: WoWSims doesn't use our elixir {name(items['elixir'])}")
        # Wowhead: does the spec's guide mention what we ask for?
        if offline or slug not in WOWHEAD:
            continue
        path, role = WOWHEAD[slug]
        text = page_text(GUIDE.format(path, role))
        if not text:
            continue
        for kind in ("flask", "elixir", "food", "imbue"):
            iid = items.get(kind)
            if not iid:
                continue
            want = [name(iid)] + ([name(x) for x in STONES] if iid in STONES else [])
            if not any(w.lower() in text for w in want):
                found.append(f"{slug}: Wowhead's guide doesn't mention our {kind}, {name(iid)}")
        time.sleep(2)
    state_path = os.path.join(HERE, "check.json")
    old = json.load(open(state_path, encoding="utf-8")).get("found", []) if os.path.exists(state_path) else None
    new = [f for f in found if old is not None and f not in old]
    gone = [f for f in (old or []) if f not in found]
    with open(os.path.join(HERE, "CHECK.md"), "w", encoding="utf-8") as f:
        f.write("# Consumables check\n\nEvery spec's raid list (Data/Extra1.lua) next to its Wowhead Forever guide and WoWSims. "
                "Written by tools/prep/check.py once a day. A line here is for a person to look at, not a change.\n\n")
        f.write(f"Checked {time.strftime('%Y-%m-%d', time.gmtime())}: {len(found)} to look at.\n\n")
        f.writelines(f"- {x}\n" for x in found)
    json.dump({"found": found}, open(state_path, "w", encoding="utf-8"), indent=1)
    print(f"{len(ours)} specs checked, {len(found)} to look at")
    if new or gone:
        bits = [f"new: {x}" for x in new] + [f"settled: {x}" for x in gone]
        print("changed: consumables check: " + "; ".join(bits[:15]) + (f" (+{len(bits) - 15} more)" if len(bits) > 15 else ""))


if __name__ == "__main__":
    main()
