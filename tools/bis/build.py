# The BiS robot: reads wowtbc.gg's WoW Forever BiS lists (the JSON each page is built from) and writes
# Data/BiS.lua. Run by .github/workflows/bis.yml every day; python3 tools/bis/build.py [--from-dir DIR] to test with
# saved pages. Every phase wowtbc.gg publishes is kept (pre-raid now; raid phases as they arrive), except the
# levelling caps.
import json, os, re, sys, time, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "Data", "BiS.lua")
BASE = "https://wowtbc.gg"
INDEX = BASE + "/page-data/warcraftforever/bis-list/page-data.json"
PAGE = BASE + "/page-data/warcraftforever/bis-list/{slug}/page-data.json"
# the 30 spec pages wowtbc.gg had on Nov 28, 2026 (the index is read first; this is the fallback)
KNOWN = [
    "balance-druid", "feral-tank-druid", "feral-dps-druid", "restoration-druid",
    "beast-mastery-hunter", "marksmanship-hunter", "survival-hunter", "survival-melee-hunter",
    "arcane-mage", "fire-mage", "frost-mage",
    "holy-paladin", "protection-paladin", "retribution-paladin", "shockadin-paladin",
    "discipline-priest", "holy-priest", "shadow-priest",
    "assassination-rogue", "combat-rogue", "subtlety-rogue",
    "elemental-shaman", "enhancement-shaman", "restoration-shaman",
    "affliction-warlock", "demonology-warlock", "destruction-warlock",
    "arms-warrior", "fury-warrior", "protection-warrior",
]
SLOTS = ["head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet",
         "finger 1", "finger 2", "trinket 1", "trinket 2", "weapon", "off hand", "ranged"]
ENCHANTS = {}
RARITY = {"poor": 0, "common": 1, "uncommon": 2, "rare": 3, "epic": 4, "legendary": 5, "artifact": 6}
UA = {"User-Agent": "GHCLabs-BiS-robot (github.com/PetcoWoW/GHCLabs)"}


def fetch(url, src_dir=None):
    if src_dir:
        name = url.rstrip("/").split("/bis-list/")[-1].replace("/page-data.json", "") or "index"
        path = os.path.join(src_dir, name.replace("page-data.json", "index") + ".json")
        if not os.path.exists(path):
            return None
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    for attempt in range(3):
        try:
            req = urllib.request.Request(url, headers=UA)
            with urllib.request.urlopen(req, timeout=30) as r:
                return json.loads(r.read().decode("utf-8"))
        except Exception as e:  # noqa: BLE001 - one bad page shouldn't stop the rest
            print("  retry", url, e)
            time.sleep(3 * (attempt + 1))
    return None


def slugs(src_dir):
    data = fetch(INDEX, src_dir)
    found = []
    if data:
        for s in re.findall(r"/warcraftforever/bis-list/([a-z0-9-]+)/", json.dumps(data)):
            if s not in found:
                found.append(s)
    return found or KNOWN


def lua_str(s):
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


def build(src_dir=None):
    specs, lists, items, phases = [], {}, {}, []
    global ENCHANTS
    ENCHANTS = {}
    for slug in slugs(src_dir):
        data = fetch(PAGE.format(slug=slug), src_dir)
        if not data:
            print("missing", slug)
            continue
        ctx = (data.get("result") or {}).get("pageContext") or {}
        bis = ctx.get("bisList") or {}
        cls = str(bis.get("class") or slug.split("-")[-1]).upper()
        spec = str(bis.get("spec") or slug.rsplit("-", 1)[0]).replace("-", " ").title().replace("Dps", "DPS")
        lists[slug] = {}
        for phase, body in bis.items():
            if not isinstance(body, dict) or "gear" not in body or phase == "caps":
                continue
            gear = body["gear"]
            out = {}
            for slot in SLOTS:
                rows = []
                for e in gear.get(slot) or []:
                    if isinstance(e, dict) and e.get("id"):
                        rows.append((int(e["id"]), e.get("delta"), e.get("name")))
                if rows:
                    out[slot] = rows
            if out:
                lists[slug][phase] = out
                if phase not in phases:
                    phases.append(phase)
            # (v1.10) the enchant wowtbc.gg recommends per slot: { slot: { id, name } } (an item or spell id)
            ench = {}
            for slot, e in (body.get("enchants") or {}).items():
                if isinstance(e, dict) and e.get("name"):
                    ench[str(slot)] = (int(e.get("id") or 0), str(e["name"]))
            if ench:
                ENCHANTS.setdefault(slug, {})[phase] = ench
        for g in ctx.get("gearData") or []:
            if isinstance(g, dict) and g.get("id"):
                items[int(g["id"])] = {
                    "n": g.get("name") or "", "q": RARITY.get(str(g.get("rarity")).lower(), 4),
                    "s": g.get("source") or "", "t": g.get("source_type") or "", "i": g.get("icon") or "",
                }
        if lists[slug]:
            specs.append((slug, cls, spec))
        print(f"{slug}: {', '.join(lists[slug]) or 'nothing'}")
    # names for picks that gearData didn't carry
    for slug in lists:
        for phase in lists[slug]:
            for slot, rows in lists[slug][phase].items():
                for iid, _, name in rows:
                    if iid not in items:
                        items[iid] = {"n": name or "", "q": 4, "s": "", "t": "", "i": ""}
    return specs, lists, items, phases


def extras(lists, items):
    """(Update 3) tools/bis/extra.json: items 2+ other BiS lists agree on that wowtbc.gg doesn't list, added to the
    end of the slot's list (worst listed delta: a good option, never the #1). Read by tools/meta/crosscheck.py."""
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "extra.json")
    if not os.path.exists(path):
        return
    with open(path, encoding="utf-8") as f:
        extra = json.load(f)
    slot_map = {"finger": ["finger 1", "finger 2"], "trinket": ["trinket 1", "trinket 2"]}
    for e in extra.get("items", []):
        spec, iid = e["spec"], int(e["id"])
        if spec not in lists:
            continue
        for phase, slots in lists[spec].items():
            for slot in slot_map.get(e["slot"], [e["slot"]]):
                rows = slots.get(slot)
                if rows is None or any(r[0] == iid for r in rows):
                    continue
                deltas = [r[1] for r in rows if isinstance(r[1], (int, float))]
                rows.append((iid, min(deltas) if deltas else -1.0, (e.get("item") or {}).get("n")))
        if iid not in items:
            it = e.get("item") or {}
            items[iid] = {"n": it.get("n", ""), "q": it.get("q", 3), "s": it.get("s", ""), "t": it.get("t", ""), "i": it.get("i", "")}


def write(specs, lists, items, phases):
    order = {p: i for i, p in enumerate(["pre-raid", "pre-raid-realistic"])}
    phases = sorted(phases, key=lambda p: (order.get(p, 9), p))
    L = ["-- GHCLabs: BiS lists for WoW Forever from wowtbc.gg (plus tools/bis/extra.json: items other BiS lists agree",
         "-- on), written by the BiS robot (tools/bis/build.py).",
         "-- Don't edit by hand: the robot rewrites it. Officers change a pick in game (Live/Share.lua).",
         "local ADDON, FT = ...",
         "FT.BiSData = {",
         "  updated = " + lua_str(time.strftime("%Y-%m-%d", time.gmtime())) + ",",
         "  phases = { " + ", ".join(lua_str(p) for p in phases) + " },",
         "  slots = { " + ", ".join(lua_str(s) for s in SLOTS) + " },",
         "  specs = {"]
    for slug, cls, spec in specs:
        L.append(f"    {{ {lua_str(slug)}, {lua_str(cls)}, {lua_str(spec)} }},")
    L.append("  },")
    L.append("  -- lists[spec][phase][slot] = { { itemID, sim delta (nil for the pick) }, ... } best first")
    L.append("  lists = {")
    for slug, _, _ in specs:
        L.append(f"    [{lua_str(slug)}] = {{")
        for phase, slots in lists[slug].items():
            L.append(f"      [{lua_str(phase)}] = {{")
            for slot in SLOTS:
                if slot in slots:
                    rows = ", ".join(("{ %d, %s }" % (iid, round(float(d), 2))) if isinstance(d, (int, float)) else ("{ %d }" % iid) for iid, d, _ in slots[slot])
                    L.append(f"        [{lua_str(slot)}] = {{ {rows} }},")
            L.append("      },")
        L.append("    },")
    L.append("  },")
    L.append("  -- (v1.10) enchants[spec][phase][slot] = { id, name }: the enchant wowtbc.gg recommends")
    L.append("  enchants = {")
    for slug, _, _ in specs:
        if slug not in ENCHANTS:
            continue
        L.append(f"    [{lua_str(slug)}] = {{")
        for phase, ench in ENCHANTS[slug].items():
            rows = ", ".join(f"[{lua_str(sl)}] = {{ {iid}, {lua_str(nm)} }}" for sl, (iid, nm) in sorted(ench.items()))
            L.append(f"      [{lua_str(phase)}] = {{ {rows} }},")
        L.append("    },")
    L.append("  },")
    L.append("  -- items[id] = { name, quality, source, source type, icon }")
    L.append("  items = {")
    for iid in sorted(items):
        it = items[iid]
        L.append(f"    [{iid}] = {{ {lua_str(it['n'])}, {it['q']}, {lua_str(it['s'])}, {lua_str(it['t'])}, {lua_str(it['i'])} }},")
    L.append("  },")
    L.append("}")
    text = "\n".join(L) + "\n"
    # the same lists as last time: leave the file alone (only the date would change)
    def body(t): return re.sub(r'(?m)^  updated = .*$', '', t)
    if os.path.exists(OUT):
        with open(OUT, encoding="utf-8") as f:
            if body(f.read()) == body(text):
                print("no change")
                return False
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print(f"wrote {OUT}: {len(specs)} specs, {len(items)} items, phases {phases}")
    return True


if __name__ == "__main__":
    src = None
    if "--from-dir" in sys.argv:
        src = sys.argv[sys.argv.index("--from-dir") + 1]
    specs, lists, items, phases = build(src)
    extras(lists, items)
    if not specs:
        print("no lists read: Data/BiS.lua left as it is")
        sys.exit(1)
    write(specs, lists, items, phases)
