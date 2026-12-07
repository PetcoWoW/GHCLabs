#!/usr/bin/env python3
"""Checks wowtbc.gg's BiS lists (Data/BiS.lua) against the other WoW Forever BiS lists saved by the raw-pages robot
(tools/meta/snapshot.py, on the meta-raw branch): MythicSim, Timesaver, EpicCarry, Kami Labs and RankedBoost.

    python3 tools/meta/crosscheck.py RAWDIR [--json OUT]

For every spec and slot: does each site's #1 sit in wowtbc.gg's list, and where. An item that two or more sites pick
as #1 (or near it) that wowtbc.gg doesn't list at all is a candidate for tools/bis/extra.json (tools/bis/build.py
adds those to the end of the slot's list, so it's a good option, never the #1).
"""
import argparse, html, json, os, re, sys
from collections import defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# our spec slugs (wowtbc.gg's) <- each site's name for it
SPECS = {
    "arms-warrior": ("warrior", "arms"), "fury-warrior": ("warrior", "fury"), "protection-warrior": ("warrior", "protection"),
    "holy-paladin": ("paladin", "holy"), "protection-paladin": ("paladin", "protection"), "retribution-paladin": ("paladin", "retribution"),
    "beast-mastery-hunter": ("hunter", "beast-mastery"), "marksmanship-hunter": ("hunter", "marksmanship"), "survival-hunter": ("hunter", "survival"),
    "assassination-rogue": ("rogue", "assassination"), "combat-rogue": ("rogue", "combat"), "subtlety-rogue": ("rogue", "subtlety"),
    "discipline-priest": ("priest", "discipline"), "holy-priest": ("priest", "holy"), "shadow-priest": ("priest", "shadow"),
    "elemental-shaman": ("shaman", "elemental"), "enhancement-shaman": ("shaman", "enhancement"), "restoration-shaman": ("shaman", "restoration"),
    "arcane-mage": ("mage", "arcane"), "fire-mage": ("mage", "fire"), "frost-mage": ("mage", "frost"),
    "affliction-warlock": ("warlock", "affliction"), "demonology-warlock": ("warlock", "demonology"), "destruction-warlock": ("warlock", "destruction"),
    "balance-druid": ("druid", "balance"), "feral-dps-druid": ("druid", "feral"), "restoration-druid": ("druid", "restoration"),
    "feral-tank-druid": ("druid", "feral-tank"),
}
# MythicSim's slugs where they differ from ours
MS_SLUG = {"fury-warrior": "warrior", "beast-mastery-hunter": "hunter", "feral-dps-druid": "feral-druid",
           "feral-tank-druid": "feral-bear-druid"}
TANKS = {"protection-warrior", "protection-paladin", "feral-tank-druid"}

# every site's slot names -> ours (rings and trinkets are compared as a pair)
SLOT = {"head": "head", "helm": "head", "neck": "neck", "shoulder": "shoulder", "shoulders": "shoulder",
        "back": "back", "cloak": "back", "chest": "chest", "wrist": "wrist", "wrists": "wrist", "bracers": "wrist",
        "hands": "hands", "gloves": "hands", "waist": "waist", "belt": "waist", "legs": "legs", "feet": "feet",
        "boots": "feet", "finger": "finger", "finger 1": "finger", "finger 2": "finger", "ring": "finger",
        "ring 1": "finger", "ring 2": "finger", "trinket": "trinket", "trinket 1": "trinket", "trinket 2": "trinket",
        "main hand": "weapon", "two-hand": "weapon", "two hand": "weapon", "weapon": "weapon", "one-hand": "weapon",
        "mainhand": "weapon", "off hand": "off hand", "offhand": "off hand", "shield": "off hand",
        "held in off-hand": "off hand", "ranged": "ranged", "relic": "ranged", "wand": "ranged", "idol": "ranged",
        "totem": "ranged", "libram": "ranged"}


def slot_of(name):
    n = html.unescape(name).strip().lower()
    return SLOT.get(n) or SLOT.get(re.sub(r"\s*\d$", "", n))


def wowtbc():
    """{spec: {slot: [ids best first]}} from Data/BiS.lua's pre-raid phase (rings/trinkets: both lists merged)"""
    from lupa import LuaRuntime
    lua = LuaRuntime(unpack_returned_tuples=True)
    ft = lua.eval("{}")
    src = open(os.path.join(ROOT, "Data", "BiS.lua"), encoding="utf-8").read()
    lua.execute("return function(...) " + src + " end")(None, ft)
    out = {}
    for spec, phases in ft.BiSData.lists.items():
        pre = phases["pre-raid"]
        if not pre:
            continue
        slots = defaultdict(list)
        for slot, lst in pre.items():
            s = slot_of(slot)
            for k in range(1, len(lst) + 1):
                iid = int(lst[k][1])
                if iid not in slots[s]:
                    slots[s].append(iid)
        out[spec] = dict(slots)
    return out


def rsc(text):
    chunks = re.findall(r'self\.__next_f\.push\(\[1,"(.*?)"\]\)', text, re.S)
    return "".join(chunks).encode().decode("unicode_escape", errors="ignore")


NAMES = defaultdict(set)  # item name (lower) -> ids, from every site's item data


def mythicsim(raw):
    out = {}
    for spec in SPECS:
        p = os.path.join(raw, "mythicsim", "bis", MS_SLUG.get(spec, spec) + ".html")
        if not os.path.exists(p):
            continue
        r = rsc(open(p, encoding="utf-8", errors="replace").read())
        labs = list(re.finditer(r'"children":"(Head|Neck|Shoulders|Back|Chest|Wrists|Hands|Waist|Legs|Feet|Ring 1|Ring 2|Trinket 1|Trinket 2|Main hand|Off hand|Ranged|Relic|Two-hand)"', r))
        slots = defaultdict(list)
        for i, m in enumerate(labs):
            end = labs[i + 1].start() if i + 1 < len(labs) else len(r)
            it = re.search(r'"item":\{"id":(\d+)', r[m.end():end])
            if it:
                s = slot_of(m.group(1))
                if int(it.group(1)) not in slots[s]:
                    slots[s].append(int(it.group(1)))
        if slots:
            out[spec] = dict(slots)
    return out


def timesaver(raw):
    out = {}
    for spec, (cls, sp) in SPECS.items():
        p = os.path.join(raw, "timesaver", f"{cls}-{sp}.html")
        if not os.path.exists(p):
            continue
        t = open(p, encoding="utf-8", errors="replace").read()
        r = rsc(t)
        for iid, name in re.findall(r'"(\d{3,6})":\["((?:[^"\\]|\\.)+)",\d,"', r):
            NAMES[html.unescape(name).lower()].add(int(iid))
        for iid, name in re.findall(r'\{"id":(\d+),"name":"((?:[^"\\]|\\.)+)"', r):
            NAMES[html.unescape(name).lower()].add(int(iid))
        # the table: Slot | BiS | Alternatives (rank, name, % of BiS)
        i = t.find("Alternatives: rank")
        j = t.find("</table>", i)
        if i < 0:
            continue
        slots = defaultdict(list)
        for row in re.findall(r"<tr[^>]*>(.*?)</tr>", t[i:j], re.S):
            th = re.search(r"<th[^>]*>(.*?)</th>", row, re.S)
            s = th and slot_of(re.sub(r"<[^>]+>", "", th.group(1)))
            if not s:
                continue
            for name in re.findall(r"<button[^>]*>(?:<img[^>]*>)?([^<]+)</button>", row):
                slots[s].append(("name", html.unescape(name).strip()))
        if slots:
            out[spec] = dict(slots)
    return out


def epiccarry(raw):
    p = os.path.join(raw, "epiccarry", "index.html")
    if not os.path.exists(p):
        return {}
    e = open(p, encoding="utf-8", errors="replace").read()
    i = e.find("var T = ")
    T = json.loads(e[i + 8:e.find("\n", i)].rstrip().rstrip(";"))
    for iid, it in T.get("items", {}).items():
        NAMES[it["n"].lower()].add(int(iid))
    key = {f"{c.title()}/{s.replace('-', ' ').title().replace('Beast Mastery', 'Beast Mastery')}": spec
           for spec, (c, s) in SPECS.items()}
    key["Druid/Feral tank"] = "feral-tank-druid"
    out = {}
    for k, v in T["specs"].items():
        spec = key.get(k)
        if not spec:
            continue
        slots = defaultdict(list)
        for row in v.get("pre", []):
            s = slot_of(row["s"])
            for iid in row["p"]:
                if iid not in slots[s]:
                    slots[s].append(int(iid))
        out[spec] = dict(slots)
    return out


def kamilabs(raw):
    p = os.path.join(raw, "kamilabs", "index.html")
    if not os.path.exists(p):
        return {}
    t = open(p, encoding="utf-8", errors="replace").read()
    names = {f"{c.title()} {s.replace('-', ' ').title()}": spec for spec, (c, s) in SPECS.items()}
    names.update({"Druid Feral (cat)": "feral-dps-druid", "Druid Guardian (bear)": "feral-tank-druid"})
    out = {}
    parts = re.split(r"<summary[^>]*>", t)
    for part in parts[1:]:
        head = re.sub(r"<[^>]+>", "|", part.split("</summary>")[0])
        m = re.search(r"BiS ([A-Za-z]+ [A-Za-z ()-]+?) \|", head)
        spec = m and names.get(m.group(1).strip())
        if not spec:
            continue
        slots = defaultdict(list)
        for s, iid in re.findall(r'wowf-bis-slot">([^<]+)</span>\s*<span[^>]*data-wowf="item_(\d+)"', part):
            ss = slot_of(s)
            if ss and int(iid) not in slots[ss]:
                slots[ss].append(int(iid))
        if slots:
            out[spec] = dict(slots)
    return out


def rankedboost(raw):
    out = {}
    for spec, (cls, sp) in SPECS.items():
        p = os.path.join(raw, "rankedboost", f"{cls}-{sp}.html")
        if not os.path.exists(p):
            continue
        t = open(p, encoding="utf-8", errors="replace").read()
        t = re.sub(r"<script.*?</script>|<style.*?</style>", "", t, flags=re.S)
        txt = re.sub(r"(\| ?)+", "|", re.sub(r"\s+", " ", re.sub(r"<[^>]+>", "|", t)))
        i = txt.find("Armor and jewelry|")
        if i < 0:
            continue
        slots = defaultdict(list)
        # "|Helm|<best> |ilvl 62|...|N more options|<alt> |ilvl 63|98%|..."
        for m in re.finditer(r"\|(Helm|Neck|Shoulders|Back|Cloak|Chest|Wrist|Bracers|Hands|Gloves|Waist|Belt|Legs|Feet|Boots|Ring|Finger|Trinket|Main Hand|Two-Hand|Off Hand|Shield|Ranged|Relic|Wand|Idol|Totem|Libram)\|([^|]+?) \|ilvl", txt[i:]):
            s = slot_of(m.group(1))
            if s:
                slots[s].append(("name", html.unescape(m.group(2)).strip()))
                # its alternatives, up to the score line
                rest = txt[i + m.end():i + m.end() + 1500].split("|Score|")[0]
                for a in re.findall(r"\|([^|]+?) \|ilvl \d+\|\d+%", rest):
                    slots[s].append(("name", html.unescape(a).strip()))
        if slots:
            out[spec] = dict(slots)
    return out


def resolve(lst, known):
    """names -> ids (a name with several ids: the one wowtbc.gg or another site already uses)"""
    out = []
    for x in lst:
        if isinstance(x, tuple):
            ids = NAMES.get(x[1].lower(), set())
            if not ids:
                continue
            pick = next((i for i in ids if i in known), None) or max(ids)
            x = pick
        if x not in out:
            out.append(x)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("raw")
    ap.add_argument("--json", default="")
    a = ap.parse_args()
    base = wowtbc()
    sites = {"MythicSim": mythicsim(a.raw), "Timesaver": timesaver(a.raw), "EpicCarry": epiccarry(a.raw),
             "Kami Labs": kamilabs(a.raw), "RankedBoost": rankedboost(a.raw)}
    known = {i for s in base.values() for l in s.values() for i in l}
    for site in sites.values():
        for spec in site:
            for slot in site[spec]:
                site[spec][slot] = resolve(site[spec][slot], known)
    report = {"sites": {}, "specs": {}, "candidates": []}
    for name, site in sites.items():
        top1 = top3 = listed = n = 0
        for spec, slots in site.items():
            for slot, lst in slots.items():
                ours = base.get(spec, {}).get(slot)
                if not ours or not lst:
                    continue
                pair = slot in ("finger", "trinket")
                theirs = lst[:2] if pair else lst[:1]
                for pick in theirs:
                    n += 1
                    if pick in ours:
                        listed += 1
                        k = ours.index(pick)
                        top1 += k < (2 if pair else 1)
                        top3 += k < (4 if pair else 3)
        report["sites"][name] = {"specs": len(site), "picks": n, "same #1": top1, "in wowtbc top 3": top3,
                                 "on wowtbc's list": listed}
    # candidates: items 2+ sites pick (their #1, or #1-2 for rings/trinkets) that wowtbc.gg doesn't list at all
    for spec in sorted(base):
        for slot, ours in base[spec].items():
            votes = defaultdict(list)
            for name, site in sites.items():
                lst = site.get(spec, {}).get(slot, [])
                for pick in lst[:(2 if slot in ("finger", "trinket") else 1)]:
                    votes[pick].append(name)
            for iid, who in votes.items():
                indep = [w for w in who if w != "Kami Labs"]  # Kami Labs follows MythicSim
                if len(indep) >= 2 and iid not in ours:
                    report["candidates"].append({"spec": spec, "slot": slot, "item": iid, "sites": who,
                                                 "tank": spec in TANKS})
    for name, s in report["sites"].items():
        print(f"{name:12s} specs {s['specs']:2d}  picks {s['picks']:3d}  same #1 {s['same #1']:3d}  "
              "wowtbc top 3 %3d  on wowtbc's list %3d" % (s["in wowtbc top 3"], s["on wowtbc's list"]))
    print(len(report["candidates"]), "items 2+ sites pick that wowtbc.gg doesn't list")
    if a.json:
        json.dump({"report": report, "sites": sites}, open(a.json, "w"), indent=1, default=list)


if __name__ == "__main__":
    main()
