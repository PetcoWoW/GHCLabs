"""The intel robot (Jay, Dec 12): runs with the data robot several times a day, no one's approval, and writes down
what changed in WoW Forever's raid gear and consumables so Claude (and Jay) can read it at any time:

  1. WoWSims Forever's item database (the game's own data, updated by WoWSims after every build and hotfix):
     every Barrow Deeps / Hyjal drop we know (tools/fit/forever_loot.json) - stats, item level, weapon damage,
     procs and their rates, zone-only bonuses - and every consumable (flasks, elixirs, food, oils...). Any new epic
     item that appears is listed too (new raid drops, reworked items).
  2. WoWSims' gear presets: a new preset (a raid-phase BiS list) for any spec.
  3. Wowhead's WoW Forever news feed (Wowhead only, Jay): new headlines about raids, items, consumables, hotfixes
     and class tuning, with links. Headlines only, never the articles.

What it saw last time is kept in tools/intel/snapshot.json; what changed goes on top of tools/intel/INTEL.md (newest
first) and into tools/intel/latest.json. Prints "changed: ..." when there's news. Never touches the addon itself.
Usage: python3 tools/intel/scan.py [--db PATH] [--rss PATH]   (paths for testing; it downloads otherwise)"""
import argparse, datetime, hashlib, html, json, os, re, sys, urllib.request
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HERE = os.path.join(ROOT, "tools", "intel")
SNAP, LOG, LATEST = (os.path.join(HERE, f) for f in ("snapshot.json", "INTEL.md", "latest.json"))
DB_URL = "https://raw.githubusercontent.com/wowsims/forever/master/assets/database/db.json"
TREE_URL = "https://api.github.com/repos/wowsims/forever/git/trees/master?recursive=1"
RSS_URL = "https://www.wowhead.com/news/rss/forever"
KEEP_ENTRIES = 80
NEWS_WORDS = re.compile(r"forever", re.I)
NEWS_TOPIC = re.compile(r"raid|hyjal|barrow|onyx|item|loot|drop|gear|consumable|flask|elixir|potion|herb|alchemy|"
                        r"hotfix|tuning|buff|nerf|class|patch|legendary|set bonus|weapon|trinket", re.I)
STAT = {0: "Str", 1: "Agi", 2: "Sta", 3: "Int", 4: "Healing", 5: "Spell dmg", 6: "Arcane", 7: "Fire", 8: "Frost",
        9: "Holy", 10: "Nature", 11: "Shadow", 12: "Spell pen", 13: "Spi", 14: "AP", 15: "RAP", 16: "Feral AP",
        17: "Hit", 18: "Crit", 19: "Haste", 20: "Arm pen", 21: "Anti-dodge", 22: "Def", 23: "Block", 24: "Block value",
        25: "Dodge", 26: "Parry", 27: "Armor", 28: "Bonus armor", 31: "MP5", 39: "HP5"}


def get(url, headers=None):
    req = urllib.request.Request(url, headers={"User-Agent": "GHCLabs-intel-robot", **(headers or {})})
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def stats(d):
    return {STAT.get(int(k), "stat" + str(k)): v for k, v in (d or {}).items() if v}


def item_sig(it):
    so = ((it.get("scalingOptions") or {}).get("0") or {})
    effects = []
    for e in it.get("itemEffects") or []:
        p = e.get("proc") or {}
        effects.append({"name": re.sub(r"\s*\(\d+\)$", "", e.get("buffName") or "?"),
                        "ppm": p.get("ppm"), "chance": p.get("procChance"),
                        "stats": stats(((e.get("scalingOptions") or {}).get("0") or {}).get("stats")),
                        "dur": e.get("effectDurationMs"), "onUse": bool(e.get("onUse"))})
    return {"name": it.get("name"), "q": it.get("quality"), "ilvl": so.get("ilvl"), "stats": stats(so.get("stats")),
            "dmg": [so.get("weaponDamageMin"), so.get("weaponDamageMax")] if so.get("weaponDamageMin") else None,
            "speed": it.get("weaponSpeed"), "effects": effects, "zones": it.get("areaTypes"),
            "set": it.get("setName")}


def cons_sig(c):
    return {"name": c.get("name"), "stats": stats(dict(enumerate(c.get("stats") or [])) if isinstance(c.get("stats"), list) else c.get("stats")),
            "zoneStats": c.get("zoneStats"), "buffs": c.get("buffsMainStat"), "type": c.get("type")}


def describe(old, new):
    """plain words for what moved between two signatures"""
    out = []
    if old.get("ilvl") != new.get("ilvl"):
        out.append(f"item level {old.get('ilvl')} -> {new.get('ilvl')}")
    o, n = old.get("stats") or {}, new.get("stats") or {}
    for k in sorted(set(o) | set(n)):
        if o.get(k) != n.get(k):
            out.append(f"{k} {o.get(k, 0)} -> {n.get(k, 0)}")
    if old.get("dmg") != new.get("dmg"):
        out.append(f"damage {old.get('dmg')} -> {new.get('dmg')}")
    if old.get("speed") != new.get("speed"):
        out.append(f"speed {old.get('speed')} -> {new.get('speed')}")
    oe = {e["name"]: e for e in old.get("effects") or []}
    ne = {e["name"]: e for e in new.get("effects") or []}
    for k in sorted(set(oe) | set(ne)):
        a, b = oe.get(k), ne.get(k)
        if not a:
            out.append(f"new effect: {k}")
        elif not b:
            out.append(f"effect gone: {k}")
        else:
            if a.get("ppm") != b.get("ppm"):
                out.append(f"{k} procs per minute {a.get('ppm') or '?'} -> {b.get('ppm') or '?'}")
            if a.get("chance") != b.get("chance"):
                out.append(f"{k} proc chance {a.get('chance')} -> {b.get('chance')}")
            if a.get("stats") != b.get("stats"):
                out.append(f"{k} gives {a.get('stats')} -> {b.get('stats')}")
            if a.get("dur") != b.get("dur"):
                out.append(f"{k} lasts {a.get('dur')}ms -> {b.get('dur')}ms")
    if old.get("zones") != new.get("zones"):
        out.append("now has a zone-only bonus" if new.get("zones") and not old.get("zones") else f"zone bonus {old.get('zones')} -> {new.get('zones')}")
    if old.get("zoneStats") != new.get("zoneStats"):
        out.append("zone bonus changed (where it works or what it gives)")
    if old.get("q") != new.get("q"):
        out.append(f"quality {old.get('q')} -> {new.get('q')}")
    if old.get("set") != new.get("set"):
        out.append(f"set {old.get('set')} -> {new.get('set')}")
    return out or ["changed"]


def scan_db(db, snap, notes):
    loot = json.load(open(os.path.join(ROOT, "tools", "fit", "forever_loot.json")))
    raid_ids = {}
    for raid in ("hyjal", "barrow"):
        for boss, ids in (loot.get(raid) or {}).items():
            for i in ids:
                raid_ids[str(i)] = (raid, boss)
    items = {str(i["id"]): i for i in db["items"]}
    old_items = snap.get("items") or {}
    first = not old_items
    new_items, seen_ids = {}, set(snap.get("epics") or [])
    for sid, (raid, boss) in raid_ids.items():
        if sid in items:
            sig = item_sig(items[sid])
            new_items[sid] = sig
            if not first and sid in old_items and old_items[sid] != sig:
                notes["raid"].append(f"**{sig['name']}** ({'Hyjal' if raid == 'hyjal' else 'Barrow Deeps'}, {boss}): " + "; ".join(describe(old_items[sid], sig)))
    # brand-new epics (a new drop, a reworked item under a new number)
    epics = [sid for sid, it in items.items() if (it.get("quality") or 0) >= 4 and (it.get("reqLvl") or 0) >= 55]
    if seen_ids:
        for sid in epics:
            if sid not in seen_ids:
                sig = item_sig(items[sid])
                notes["new"].append(f"**{sig['name']}** (item {sid}, item level {sig.get('ilvl')}): {', '.join(f'{k} {v}' for k, v in sig['stats'].items())}"
                                    + (f"; effects: {', '.join(e['name'] for e in sig['effects'] if e['name'] not in ('', '?'))}" if any(e['name'] not in ('', '?') for e in sig['effects']) else ""))
    snap["items"], snap["epics"] = new_items, sorted(set(epics))
    cons = {str(c["id"]): cons_sig(c) for c in db.get("consumables") or []}
    old_cons = snap.get("consumables") or {}
    if old_cons:
        for sid, sig in cons.items():
            if sid not in old_cons:
                notes["cons"].append(f"**{sig['name']}** added to WoWSims")
            elif old_cons[sid] != sig:
                notes["cons"].append(f"**{sig['name']}**: " + "; ".join(describe(old_cons[sid], sig)))
        for sid, sig in old_cons.items():
            if sid not in cons:
                notes["cons"].append(f"**{sig['name']}** removed from WoWSims (no longer in the game's raid consumables)")
    snap["consumables"] = cons
    return first


def scan_presets(tree, snap, notes):
    presets = sorted(p["path"] for p in tree.get("tree", []) if "/gear_sets/" in p["path"] and re.search(r"\.gear\.(json|siml)$", p["path"]))
    old = set(snap.get("presets") or [])
    if old:
        for p in presets:
            if p not in old:
                m = re.match(r"ui/(?:specs/)?([^/]+)/([^/]+)/gear_sets/(.+)\.gear\.(?:json|siml)", p)
                notes["presets"].append(f"{m.group(1)} {m.group(2)}: new gear preset **{m.group(3)}**" if m else p)
    snap["presets"] = presets


def scan_news(rss, snap, notes, first):
    root = ET.fromstring(rss)
    seen = set(snap.get("news") or [])
    keep = []
    now = datetime.datetime.now(datetime.timezone.utc)
    for it in root.iter("item"):
        title = html.unescape(it.findtext("title") or "").strip()
        link = (it.findtext("link") or "").strip()
        cats = " ".join(c.text or "" for c in it.findall("category"))
        guid = it.findtext("guid") or link
        keep.append(guid)
        if guid in seen:
            continue
        if not (NEWS_WORDS.search(title + " " + cats) and NEWS_TOPIC.search(title)):
            continue
        if first:
            try:
                when = datetime.datetime.strptime((it.findtext("pubDate") or "").strip()[:25], "%a, %d %b %Y %H:%M:%S")
                if (now.replace(tzinfo=None) - when).days > 3:
                    continue
            except ValueError:
                pass
        notes["news"].append(f"[{title}]({link})")
    snap["news"] = sorted(set(keep) | seen)[-400:]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--db"); ap.add_argument("--rss"); ap.add_argument("--tree")
    a = ap.parse_args()
    snap = json.load(open(SNAP)) if os.path.exists(SNAP) else {}
    notes = {"raid": [], "new": [], "cons": [], "presets": [], "news": []}
    problems = []
    first = False
    try:
        db = json.load(open(a.db)) if a.db else json.loads(get(DB_URL))
        first = scan_db(db, snap, notes)
    except Exception as e:  # noqa: BLE001 - one source down shouldn't stop the others
        problems.append(f"WoWSims database: {str(e)[:150]}")
    try:
        tok = os.environ.get("GH_TOKEN")
        tree = json.load(open(a.tree)) if a.tree else json.loads(get(TREE_URL, {"Authorization": "Bearer " + tok} if tok else None))
        scan_presets(tree, snap, notes)
    except Exception as e:  # noqa: BLE001
        problems.append(f"WoWSims presets: {str(e)[:150]}")
    try:
        rss = open(a.rss, "rb").read() if a.rss else get(RSS_URL)
        scan_news(rss, snap, notes, first or not snap.get("news"))
    except Exception as e:  # noqa: BLE001
        problems.append(f"Wowhead news: {str(e)[:150]}")
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    heads = [("raid", "Raid gear changed"), ("new", "New epic items"), ("cons", "Consumables"),
             ("presets", "New WoWSims gear presets (BiS lists)"), ("news", "Wowhead WoW Forever news")]
    found = sum(len(v) for v in notes.values())
    latest = {"when": stamp, "found": found, "notes": notes, "problems": problems}
    os.makedirs(HERE, exist_ok=True)
    json.dump(snap, open(SNAP, "w"), indent=0, sort_keys=True)
    json.dump(latest, open(LATEST, "w"), indent=1)
    if found or problems:
        block = [f"## {stamp}", ""]
        for k, h in heads:
            if notes[k]:
                block.append(f"**{h}**")
                block += [f"- {x}" for x in notes[k]]
                block.append("")
        if problems:
            block.append("**Couldn't read:** " + "; ".join(problems))
            block.append("")
        old = open(LOG, encoding="utf-8").read() if os.path.exists(LOG) else ""
        head = "# WoW Forever intel\n\nWritten by the intel robot (tools/intel/scan.py) whenever it finds a change. Newest first.\n\n"
        entries = re.split(r"(?m)^(?=## )", old.replace(head, "", 1)) if old else []
        entries = [e for e in entries if e.strip()][: KEEP_ENTRIES - 1]
        open(LOG, "w", encoding="utf-8").write(head + "\n".join(block) + "\n" + "".join(entries))
    summary = ", ".join(f"{len(notes[k])} {h.lower()}" for k, h in heads if notes[k])
    print(f"Intel: {summary or 'nothing new'}" + (f"; couldn't read: {'; '.join(problems)}" if problems else ""))
    if found:
        print(f"changed: {summary}")


if __name__ == "__main__":
    main()
