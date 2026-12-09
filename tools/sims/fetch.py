#!/usr/bin/env python3
"""MythicSim's numbers, read from its pages (the daily data robot, .github/workflows/bis.yml): each spec's stat weights
(/wow-forever/stat-priority/<spec>: DPS, and threat for tanks), its pre-raid BiS pick per slot and the talent build
its sims run (/wow-forever/bis/<spec>). Writes tools/sims/mythicsim.json; tools/sims/build.py turns that into
Data/Sims.lua.

    python3 tools/sims/fetch.py              fetch the pages (GitHub's runners can reach the site)
    python3 tools/sims/fetch.py --from DIR   read pages saved by tools/meta/snapshot.py (DIR/mythicsim/...)

Safe by design: a spec whose page doesn't read cleanly keeps yesterday's numbers, and if fewer than 80% of the specs
read cleanly (the site changed its layout), nothing is written and the run fails, so it shows red instead of
shipping junk.
"""
import argparse, datetime, html, json, os, re, sys, time, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "mythicsim.json")
SITE = "https://mythicsim.com/wow-forever"
UA = {"User-Agent": "GHCLabs-data-robot (github.com/PetcoWoW/GHCLabs)"}
SLOTS = {"Head": "head", "Neck": "neck", "Shoulders": "shoulder", "Back": "back", "Chest": "chest", "Wrists": "wrist",
         "Hands": "hands", "Waist": "waist", "Legs": "legs", "Feet": "feet", "Ring 1": "finger1", "Ring 2": "finger2",
         "Trinket 1": "trinket1", "Trinket 2": "trinket2", "Main hand": "mainhand", "Off hand": "offhand",
         "Ranged": "ranged", "Relic": "ranged", "Two-hand": "mainhand"}
LAB = r'"children":"(' + "|".join(re.escape(k) for k in SLOTS) + r')"'


def page(kind, slug, src_dir):
    if src_dir:
        p = os.path.join(src_dir, "mythicsim", kind, slug + ".html")
        return open(p, encoding="utf-8", errors="replace").read() if os.path.exists(p) else ""
    for attempt in range(3):
        try:
            req = urllib.request.Request(f"{SITE}/{kind}/{slug}", headers=UA)
            with urllib.request.urlopen(req, timeout=30) as r:
                return r.read().decode("utf-8", "replace")
        except Exception as e:  # noqa: BLE001
            if getattr(e, "code", None) == 404:
                return ""
            time.sleep(3 * (attempt + 1))
    return ""


def cells(row):
    return [re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", " ", c))).strip()
            for c in re.findall(r"<t[dh][^>]*>(.*?)</t[dh]>", row, re.S)]


def weights(text):
    """{"ref", "dps": {stat: ep}, "threat": {...}} from a stat-priority page; None when it doesn't read cleanly"""
    out = {}
    i = 0
    while True:
        i = text.find("<table", i)
        if i < 0:
            break
        j = text.find("</table>", i)
        rows = re.findall(r"<tr[^>]*>(.*?)</tr>", text[i:j], re.S)
        i = j
        if not rows:
            continue
        head = " ".join(cells(rows[0])).lower()
        kind = "threat" if "threat" in head else "dps"
        table = {}
        for r in rows[1:]:
            c = cells(r)
            if len(c) < 3:
                continue
            name = re.split(r"\s{2,}| 1% | reference", c[1])[0].strip()
            if "reference" in c[1]:
                out["ref"] = name
            try:
                table[name] = float(c[2])
            except ValueError:
                pass
        if table:
            out[kind] = table
    if "dps" not in out or len(out["dps"]) < 4 or "ref" not in out or abs(out["dps"].get(out["ref"], 0) - 1) > 0.01:
        return None
    # "No effect on this build (measured at exactly zero): Armor, Bonus armor, Hit ." -> the sim was at the hit cap
    m = re.search(r"No effect on this build[^:]*:([^<]*)", html.unescape(re.sub(r"<[^>]+>", "", text)))
    out["hitZero"] = bool(m and re.search(r"\bHit\b", m.group(1)))
    return out


def rsc(text):
    chunks = re.findall(r'self\.__next_f\.push\(\[1,"(.*?)"\]\)', text, re.S)
    return "".join(chunks).encode().decode("unicode_escape", errors="ignore")


def bis(text):
    """{"race", "split", "talents", "key", "items": {slot: id}} from a BiS page; None when it doesn't read cleanly"""
    r = rsc(text)
    if not r:
        return None
    items = {}
    ms = list(re.finditer(LAB, r))
    for i, m in enumerate(ms):
        end = ms[i + 1].start() if i + 1 < len(ms) else len(r)
        it = re.search(r'"item":\{"id":(\d+)', r[m.end():end])
        slot = SLOTS[m.group(1)]
        if it and slot not in items:
            items[slot] = int(it.group(1))
    if len(items) < 12:
        return None
    out = {"items": items}
    t = re.search(r'"build":\{"talents":"([0-9-]+)"', r)
    if t:
        out["talents"] = t.group(1)
    tr = None
    k = r.find('"trees":[')
    if k >= 0:
        # the trees' array, to its matching bracket
        depth, start = 0, k + len('"trees":')
        for idx in range(start, min(len(r), start + 20000)):
            ch = r[idx]
            if ch == "[":
                depth += 1
            elif ch == "]":
                depth -= 1
                if depth == 0:
                    try:
                        tr = json.loads(r[start:idx + 1])
                    except ValueError:
                        tr = None
                    break
    if tr:
        out["split"] = "/".join(str(x.get("points", 0)) for x in tr)
        # the build's key talents: maxed 5-pointers, deepest first, from the trees it spends most in
        maxed = []
        for x in sorted(tr, key=lambda x: -x.get("points", 0)):
            for n in reversed(x.get("nodes", [])):
                if n.get("rank") == n.get("maxRank") and n.get("maxRank", 0) >= 5:
                    maxed.append(n)
        out["key"] = ["%s %d/%d" % (n["name"], n["rank"], n["maxRank"]) for n in maxed[:5]]
    plain = html.unescape(re.sub(r"<[^>]+>", "|", text))
    m = re.search(r"\|Race\|+([A-Z][a-z]+(?: [A-Z][a-z]+)?)\|", plain)
    if m:
        out["race"] = m.group(1)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--from", dest="src", default="")
    a = ap.parse_args()
    old = json.load(open(SRC))
    specs = sorted(set(old["weights"]) | set(old["bis"]))
    W, B = dict(old["weights"]), dict(old["bis"])
    okW = okB = 0
    changed = []
    engine = None
    for slug in specs:
        sp = page("stat-priority", slug, a.src)
        w = weights(sp) if sp else None
        if not w and os.environ.get("SIMS_DEBUG") and not globals().get("_dbg"):
            globals()["_dbg"] = True
            t = sp or ""
            print("DEBUG", slug, "len", len(t), "tables", t.count("<table"), "EP" in t, "DPS / pt" in t)
            k = t.find("<table")
            print("DEBUG table:", t[k:k + 1500] if k >= 0 else "none")
            k = t.find("Strength")
            print("DEBUG near Strength:", t[max(0, k - 600):k + 900] if k >= 0 else "none")
        if w:
            okW += 1
            prev = old["weights"].get(slug, {})
            w["split"] = prev.get("split")
            # melee hit at the cap reads zero (build.py: hitCapped); only for specs that had melee hit at all
            if w.pop("hitZero", False) and "Hit" in prev.get("dps", {}):
                for k in ("dps", "threat"):
                    if k in w:
                        w[k]["Hit"] = 0
            if any(abs(w["dps"].get(k, 0) - v) >= 0.05 for k, v in prev.get("dps", {}).items()):
                changed.append(slug + " weights")
            W[slug] = {k: v for k, v in w.items() if v is not None}
            m = re.search(r"MythicSim Rust engine ([0-9a-f]+)[^\"]*?updated ([0-9]{1,2} [A-Z][a-z]{2} 20[0-9]{2})", sp)
            if m:
                engine = engine or (m.group(1), m.group(2))
        else:
            print("kept yesterday's weights:", slug)
        bp = page("bis", slug, a.src) if slug in old["bis"] else ""
        b = bis(bp) if bp else None
        if b:
            okB += 1
            prev = old["bis"].get(slug, {})
            merged = dict(prev)
            # the key talents were picked by hand: they stay unless the build itself changed
            if prev.get("key") and prev.get("talents") == b.get("talents"):
                b.pop("key", None)
            merged.update({k: v for k, v in b.items() if v})
            if prev.get("items") != merged.get("items"):
                changed.append(slug + " BiS")
            if prev.get("talents") != merged.get("talents"):
                changed.append(slug + " talents")
            B[slug] = merged
            if slug in W and merged.get("split"):
                W[slug]["split"] = merged["split"]
        elif slug in old["bis"]:
            print("kept yesterday's BiS and talents:", slug)
        if not a.src:
            time.sleep(0.5)
    nW, nB = len(old["weights"]), len(old["bis"])
    print(f"read {okW}/{nW} weights, {okB}/{nB} BiS pages")
    if okW < 0.8 * nW or okB < 0.8 * nB:
        print("too few pages read cleanly: MythicSim may have changed its layout. Nothing written.")
        sys.exit(1)
    out = dict(old)
    out["weights"], out["bis"] = W, B
    out["fetched"] = datetime.date.today().isoformat()
    out["source"] = SITE
    if engine:
        out["engine"] = "MythicSim engine %s, updated %s" % engine
    out["note"] = "Read by tools/sims/fetch.py (the daily data robot) from MythicSim's stat-priority and BiS pages."
    json.dump(out, open(SRC, "w"), indent=1, sort_keys=True)
    print("changed:", ", ".join(changed) if changed else "nothing")


if __name__ == "__main__":
    main()
