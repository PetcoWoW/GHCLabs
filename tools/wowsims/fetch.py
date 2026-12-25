"""WoWSims Forever (github.com/wowsims/forever), read into Data/WowSims.lua: for each of our specs, the gear set the
spec's sim loads (item and enchant per slot), its consumables, its talent build and its stat weights (EP). The class
Discords keep these sims, so they come first (Jay, Dec 9): the addon lays them over MythicSim's (Extra/Spare11.lua).

WoWSims writes items by name (black_dragonscale_helm); sim/siml/names.json is its own table from name to id, so
nothing is guessed. The data goes in Extra/Spare11.lua (Extra/Spare12.lua uses it). Usage: python3 tools/wowsims/fetch.py [--repo PATH] (no --repo: a sparse clone from GitHub)."""
import argparse
import datetime
import json
import os
import re
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_JSON = os.path.join(ROOT, "tools", "wowsims", "wowsims.json")
# an empty spare file the .toc already lists (a new file would need a game restart, not a /reload)
OUT_LUA = os.path.join(ROOT, "Extra", "Spare11.lua")
REPO = "https://github.com/wowsims/forever.git"

# our spec -> where WoWSims keeps it. dir: ui/specs/<dir>. gear: a gear file, "defaults" or a build (.siml).
# talents: "defaults", a build file, a presets.ts const, or a builds/*.build.json. consumes: "defaults", a build file
# or a presets.ts const. ep: a presets.ts const.
SPECS = {
    "balance-druid": dict(dir="druid/balance", gear="defaults", talents="defaults", consumes="defaults", ep="DefaultEpWeights"),
    "feral-tank-druid": dict(dir="druid/feralbear", gear="gear_sets/bear.gear.siml", talents="BearTalents", consumes="DefaultConsumables", ep="DefaultEpWeights"),
    "feral-dps-druid": dict(dir="druid/feralcat", gear="gear_sets/cat.gear.siml", talents="CatTalents", consumes="DefaultConsumables", ep="DefaultEpWeights"),
    "restoration-druid": dict(dir="druid/restoration", consumes="DefaultConsumables"),
    "beast-mastery-hunter": dict(dir="hunter/dps", raid="gear_sets/bis_turret.gear.siml", gear="builds/bm.siml", talents="builds/bm.siml", consumes="builds/bm.siml", ep="TurretEpWeights"),
    "marksmanship-hunter": dict(dir="hunter/dps", raid="gear_sets/bis_turret.gear.siml", gear="builds/mm.siml", talents="builds/mm.siml", consumes="builds/mm.siml", ep="TurretEpWeights"),
    "survival-hunter": dict(dir="hunter/dps", raid="gear_sets/bis_weave.gear.siml", gear="builds/sv_weave.siml", talents="builds/sv_weave.siml", consumes="builds/sv_weave.siml", ep="WeaveEpWeights"),
    "arcane-mage": dict(dir="mage/dps", raid="gear_sets/raidArcane.gear.json", gear="gear_sets/preraid.gear.json", talents="ArcaneTalents", consumes="DefaultConsumables"),
    "fire-mage": dict(dir="mage/dps", raid="gear_sets/raidFire.gear.json", gear="gear_sets/preraidFire.gear.json", talents="FireTalents", consumes="DefaultConsumables"),
    "frost-mage": dict(dir="mage/dps", raid="gear_sets/raidFrost.gear.json", gear="gear_sets/preraidFrost.gear.json", talents="FrostMedTalents", consumes="DefaultConsumables"),
    "holy-paladin": dict(dir="paladin/holy", gear="gear_sets/default.gear.json", consumes="DefaultConsumables"),
    "protection-paladin": dict(dir="paladin/protection", gear="gear_sets/balanced_bis.gear.siml", talents="defaults", consumes="defaults"),
    "retribution-paladin": dict(dir="paladin/retribution", raid="gear_sets/p1_unsealed_wrath.gear.siml", gear="builds/unsealed_wrath.siml", talents="builds/unsealed_wrath.siml", consumes="builds/unsealed_wrath.siml", ep="UnsealedWrathEpWeights"),
    "shockadin-paladin": dict(dir="paladin/retribution", gear="builds/holy_shock.siml", talents="builds/holy_shock.siml", consumes="builds/holy_shock.siml", ep="HolyShockEpWeights"),
    "discipline-priest": dict(dir="priest/healer", gear="gear_sets/preraid.gear.json", talents="DiscTalents", consumes="DefaultConsumables", ep="DiscRaidHealingEpWeights"),
    "holy-priest": dict(dir="priest/healer", gear="gear_sets/preraid.gear.json", talents="HolyTalents", consumes="DefaultConsumables", ep="HolyRaidHealingEpWeights"),
    "shadow-priest": dict(dir="priest/dps", gear="defaults", talents="defaults", consumes="defaults", ep="ShadowEpWeights"),
    "assassination-rogue": dict(dir="rogue/dps", raid="gear_sets/muti/muti.gear.json", gear="gear_sets/muti/muti_preraid.gear.json", talents="TALENTS_MUTILATE_ASN", consumes="DefaultConsumables", ep="EP_PRESET_ASSASSINATION"),
    "combat-rogue": dict(dir="rogue/dps", raid="gear_sets/sinister/sinister_ar.gear.json", gear="gear_sets/sinister/sinister_preraid.gear.json", talents="TALENTS_COMBAT_SS", consumes="DefaultConsumables", ep="EP_PRESET_COMBAT_SINISTER"),
    "subtlety-rogue": dict(dir="rogue/dps", raid="gear_sets/hemo/hemo.gear.json", gear="gear_sets/hemo/hemo_preraid.gear.json", talents="TALENTS_SUB_NO_SLICE", consumes="DefaultConsumables", ep="EP_PRESET_SUBTLETY"),
    "elemental-shaman": dict(dir="shaman/elemental", gear="defaults", talents="defaults", consumes="defaults", ep="DefaultEpWeights"),
    "enhancement-shaman": dict(dir="shaman/enhancement", gear="defaults", talents="defaults", consumes="defaults", ep="PreRaidEpWeights"),
    "restoration-shaman": dict(dir="shaman/restoration", consumes="DefaultConsumables"),
    "affliction-warlock": dict(dir="warlock/dps", gear="gear_sets/aff_wrack.gear.json", talents="builds/aff_wrack.build.json", consumes="DefaultConsumables"),
    "demonology-warlock": dict(dir="warlock/dps", gear="gear_sets/demo_shadow_brand.gear.json", talents="builds/demo_shadow_brand.build.json", consumes="DefaultConsumables"),
    "destruction-warlock": dict(dir="warlock/dps", gear="gear_sets/destro.gear.json", talents="builds/destro.build.json", consumes="DefaultConsumables"),
    "arms-warrior": dict(dir="warrior/dps", gear="gear_sets/prebis_arms.gear.json", talents="ArmsTalents", consumes="ArmsConsumables", ep="PreBiSArmsEpWeights"),
    "fury-warrior": dict(dir="warrior/dps", gear="gear_sets/prebis_fury.gear.json", talents="FuryTalents", consumes="DefaultConsumables", ep="PreBiSFuryEpWeights"),
    "protection-warrior": dict(dir="warrior/protection", gear="gear_sets/prebis_balanced.gear.json", talents="BalancedTalents", consumes="DefaultConsumables", ep="PreBiSBalancedEpWeights"),
}

# (Update 19) raid sets: "raid" names the spec's raid (T1) gear set where WoWSims has one (Dec 15: hunters, mages,
# Ret; Dec 17: rogues, whose sets moved into a folder per build, each with its BiS and pre-raid set). Specs without one are looked for each run (RaidSets): a gear set in the spec's folder that's mostly Hyjal and
# Barrow Deeps drops (Data/BiS.lua's items) and, in a folder several specs share, has the spec's word in its name.
# Its name alone isn't trusted: WoWSims' warrior "p1_" sets are pre-raid gear.
HINTS = {
    "arcane-mage": ["arcane"], "fire-mage": ["fire"], "frost-mage": ["frost"],
    "affliction-warlock": ["aff"], "demonology-warlock": ["demo"], "destruction-warlock": ["destro", "ruin"],
    "assassination-rogue": ["muti", "assa"], "combat-rogue": ["sinister", "combat"], "subtlety-rogue": ["hemo", "sub"],
    "arms-warrior": ["arms"], "fury-warrior": ["fury"], "discipline-priest": ["disc"], "holy-priest": ["holy"],
    "beast-mastery-hunter": ["turret", "bm"], "marksmanship-hunter": ["turret", "mm"], "survival-hunter": ["weave", "sv"],
    "retribution-paladin": ["unsealed", "ret"], "shockadin-paladin": ["holy_shock", "shock"],
    "feral-tank-druid": ["bear"], "feral-dps-druid": ["cat"], "protection-warrior": ["bis", "p1", "raid"],
}
RAID_MIN = 6   # raid drops a set needs to count as a raid set


def raid_items():
    """The item ids of Hyjal Summit and Barrow Deeps drops (Data/BiS.lua's items, from wowtbc.gg)"""
    p = os.path.join(ROOT, "Data", "BiS.lua")
    if not os.path.exists(p):
        return set()
    txt = open(p, encoding="utf-8").read()
    return {int(i) for i, z in re.findall(r'\[(\d+)\] = \{ "(?:[^"\\]|\\.)*", \d+, "(?:[^"\\]|\\.)*", "((?:Hyjal Summit|Barrow Deeps))"', txt)}


def raid_sets(repo, raid):
    """{our spec: gear set file} for specs with no raid set named in SPECS, found by what the sets hold"""
    found = {}
    dirs = {}
    for slug, s in SPECS.items():
        dirs.setdefault(s["dir"], []).append(slug)
    for slug, s in SPECS.items():
        if s.get("raid"):
            continue
        folder = os.path.join(repo.path, "ui/specs", s["dir"], "gear_sets")
        if not os.path.isdir(folder):
            continue
        shared = len(dirs[s["dir"]]) > 1
        best = None
        for f in sorted(os.listdir(folder)):
            low = f.lower()
            if "pre" in low or not (low.endswith(".gear.json") or low.endswith(".gear.siml")):
                continue
            if shared and not any(h in low for h in HINTS.get(slug, [])):
                continue
            rel = "gear_sets/" + f
            base = os.path.join("ui/specs", s["dir"])
            g = json_gear(repo, base, rel) if f.endswith(".json") else siml_gear(repo, base, rel)
            n = sum(1 for v in (g or {}).values() if v[0] in raid)
            if n >= RAID_MIN and (not best or n > best[1]):
                best = (rel, n)
        if best:
            found[slug] = best[0]
    return found


SLOTS = ["head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet", "finger1", "finger2",
         "trinket1", "trinket2", "main_hand", "off_hand", "ranged"]
# our slot names (Data/BiS.lua and Data/Sims.lua)
OURS = {"finger1": "finger 1", "finger2": "finger 2", "trinket1": "trinket 1", "trinket2": "trinket 2",
        "main_hand": "weapon", "off_hand": "off hand"}

# WoWSims stats -> the game's stat keys (as tools/sims/build.py: Forever merged melee and spell ratings)
STAT = {
    "Strength": ["ITEM_MOD_STRENGTH_SHORT"], "Agility": ["ITEM_MOD_AGILITY_SHORT"], "Stamina": ["ITEM_MOD_STAMINA_SHORT"],
    "Intellect": ["ITEM_MOD_INTELLECT_SHORT"], "Spirit": ["ITEM_MOD_SPIRIT_SHORT"],
    "AttackPower": ["ITEM_MOD_ATTACK_POWER_SHORT"], "RangedAttackPower": ["ITEM_MOD_RANGED_ATTACK_POWER_SHORT"],
    "FeralAttackPower": ["ITEM_MOD_FERAL_ATTACK_POWER_SHORT"],
    "HitRating": ["ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_MELEE_RATING_SHORT", "ITEM_MOD_HIT_RANGED_RATING_SHORT"],
    "CritRating": ["ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_MELEE_RATING_SHORT", "ITEM_MOD_CRIT_RANGED_RATING_SHORT"],
    "HasteRating": ["ITEM_MOD_HASTE_RATING_SHORT", "ITEM_MOD_HASTE_MELEE_RATING_SHORT"],
    "SpellHitRating": ["ITEM_MOD_HIT_SPELL_RATING_SHORT", "+ITEM_MOD_HIT_RATING_SHORT"],
    "SpellCritRating": ["ITEM_MOD_CRIT_SPELL_RATING_SHORT", "+ITEM_MOD_CRIT_RATING_SHORT"],
    "SpellHasteRating": ["ITEM_MOD_HASTE_SPELL_RATING_SHORT", "+ITEM_MOD_HASTE_RATING_SHORT"],
    "ExpertiseRating": ["ITEM_MOD_EXPERTISE_RATING_SHORT"], "ArmorPenetration": ["ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT"],
    "SpellDamage": ["ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"],
    "SpellPower": ["ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"],
    "HealingPower": ["ITEM_MOD_SPELL_HEALING_DONE_SHORT"],
    "MP5": ["ITEM_MOD_MANA_REGENERATION_SHORT"], "ManaPer5": ["ITEM_MOD_MANA_REGENERATION_SHORT"],
    "SpellPiercing": ["ITEM_MOD_SPELL_PENETRATION_SHORT"], "SpellPenetration": ["ITEM_MOD_SPELL_PENETRATION_SHORT"],
    "Defense": ["ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"], "DefenseRating": ["ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"],
    "DodgeRating": ["ITEM_MOD_DODGE_RATING_SHORT"], "ParryRating": ["ITEM_MOD_PARRY_RATING_SHORT"],
    "BlockRating": ["ITEM_MOD_BLOCK_RATING_SHORT"], "BlockValue": ["ITEM_MOD_BLOCK_VALUE_SHORT"],
    "MainHandDps": ["*ITEM_MOD_DAMAGE_PER_SECOND_SHORT"], "RangedDps": ["*ITEM_MOD_DAMAGE_PER_SECOND_SHORT"],
}
# the consumable kinds that matter for Prep and the bag list (siml keys and ConsumesSpec fields)
# (Update 14) every kind WoWSims lists: runes and tea (conjured), explosives, weapon stones, oils and poisons (imbue),
# and all three potions, not just flask, food, elixirs and extras
CKIND = {"flask": "flask", "flaskId": "flask", "food": "food", "foodId": "food", "elixir": "elixir",
         "elixirIds": "elixir", "extra": "extra", "extraIds": "extra", "resource_pot": "potion", "resourcePotId": "potion",
         "offensive_pot": "potion", "offensivePotId": "potion", "battle_elixir": "elixir", "guardian_elixir": "elixir",
         "defensive_pot": "potion", "defensivePotId": "potion",
         "conjured": "conjured", "conjuredId": "conjured", "explosive": "explosive", "explosiveId": "explosive",
         "mh_imbue": "imbue", "oh_imbue": "imbue", "swap_mh_imbue": "imbue", "mhImbueId": "imbue", "ohImbueId": "imbue",
         "mhWeaponImbueId": "imbue", "ohWeaponImbueId": "imbue"}
# names in a consumables list that matched no item (printed by main: nothing is skipped quietly)
UNMATCHED = []
# siml keys and ConsumesSpec fields that aren't consumables
# ("potions" and "conjured_items": Enhancement's pools of everything the sim may try, not what it recommends)
NOT_CONSUMES = {"greater_blessing_of_wisdom", "greater_blessing_of_might", "potions", "conjured_items"}


def norm(s):
    return re.sub(r"[^a-z0-9]", "", s.lower())


class Repo:
    def __init__(self, path):
        self.path = path
        self.names = json.load(open(os.path.join(path, "sim/siml/names.json")))
        self.items = self.names["items"]
        self.enchants = self.names["enchants"]
        self.enchName = {}
        # (Update 12) each enchant's recipe spell and its scroll or kit item: what the BiS tab's tooltips show
        self.enchTips = {}
        dbp = os.path.join(path, "assets/database/db.json")
        if os.path.exists(dbp):
            for e in json.load(open(dbp)).get("enchants", []):
                self.enchName.setdefault(e.get("effectId"), e.get("name"))
                if e.get("name") and (e.get("spellId") or e.get("itemId")):
                    self.enchTips.setdefault(e["name"], [e.get("spellId") or 0, e.get("itemId") or 0])
        self.byNorm = {}
        for k, v in self.items.items():
            self.byNorm.setdefault(norm(k), v)

    def read(self, rel):
        p = os.path.join(self.path, rel)
        return open(p, encoding="utf-8").read() if os.path.exists(p) else None

    def item(self, name):
        if name in self.items:
            return self.items[name]
        v = self.byNorm.get(norm(name))
        if v:
            return v
        # (Update 14) a name with the item's id at the end (MajorHealthstone9421): the id
        m = re.search(r"[A-Za-z_](\d{3,6})$", name)
        return int(m.group(1)) if m else None

    def enchant(self, name):
        e = self.enchants.get(name)
        if e:
            return e["effectId"]
        m = re.search(r"_(\d+)$", name)
        if m:
            base = self.enchants.get(name[: m.start()])
            if base:
                return int(m.group(1))
        return None


def siml_sections(text):
    """{section: [lines]}: top-level lines go in "", a 'name:' line opens a section; continuation lines are joined"""
    out, cur, last = {"": []}, "", None
    for raw in text.splitlines():
        line = raw.split("//")[0].rstrip()
        if not line.strip():
            continue
        if re.match(r"^[a-z_]+:$", line):
            cur = line[:-1]
            out.setdefault(cur, [])
            last = None
            continue
        if not line.startswith(" ") and cur and not re.match(r"^\s", raw):
            cur = ""
        if last is not None and out[cur] and out[cur][-1].rstrip().endswith(","):
            out[cur][-1] = out[cur][-1].rstrip() + " " + line.strip()
            continue
        out[cur].append(line.strip())
        last = line
    return out


def siml_gear(repo, base, rel, seen=None):
    """{slot: [itemID, enchantEffectID]} from a .siml (its gear: section, or top-level slot lines, or a used file)"""
    text = repo.read(os.path.join(base, rel))
    if text is None:
        return None
    seen = seen or set()
    secs = siml_sections(text)
    lines = secs.get("gear") or []
    if not lines:
        lines = [l for l in secs.get("", []) if l.split(" ")[0] in SLOTS]
    gear = {}
    for l in lines:
        parts = re.split(r"\s+", l, maxsplit=1)
        if len(parts) < 2 or parts[0] not in SLOTS:
            continue
        name, _, ench = parts[1].partition("+")
        iid = repo.item(name.strip())
        if iid:
            gear[parts[0]] = [iid, repo.enchant(ench.strip()) if ench.strip() else None]
    if not gear:
        for l in secs.get("", []):
            m = re.match(r'use "([^"]+\.gear\.siml)"', l)
            if m and m.group(1) not in seen:
                seen.add(m.group(1))
                return siml_gear(repo, os.path.normpath(os.path.join(base, os.path.dirname(rel))), m.group(1), seen)
    return gear or None


def json_gear(repo, base, rel):
    text = repo.read(os.path.join(base, rel))
    if text is None:
        return None
    d = json.loads(text)
    gear = {}
    for slot, it in zip(SLOTS, d.get("items", [])):
        if it and it.get("id"):
            gear[slot] = [it["id"], it.get("enchant")]
    return gear or None


def siml_talents(repo, base, rel):
    text = repo.read(os.path.join(base, rel))
    m = text and re.search(r'^talents "([^"]+)"', text, re.M)
    return m.group(1) if m else None


def siml_consumes(repo, base, rel):
    text = repo.read(os.path.join(base, rel))
    if text is None:
        return None
    secs = siml_sections(text)
    out = {}
    for l in secs.get("consumables", []):
        key, _, rest = l.partition(" ")
        kind = CKIND.get(key)
        if not kind:
            if key and key not in NOT_CONSUMES:
                UNMATCHED.append("%s: unknown kind %s" % (rel, key))
            continue
        for name in [x.strip() for x in rest.split(",") if x.strip()]:
            iid = repo.item(name)
            if iid:
                if iid not in out.get(kind, []):
                    out.setdefault(kind, []).append(iid)
            else:
                UNMATCHED.append("%s: %s %s" % (rel, key, name))
    return out


def ts_block(ts, const):
    m = re.search(r"export const %s\b" % re.escape(const), ts)
    if not m:
        return None
    nxt = re.search(r"\nexport const ", ts[m.end():])
    return ts[m.start(): m.end() + (nxt.start() if nxt else len(ts))]


def ts_talents(ts, const):
    if const.startswith("build:"):
        name = const[6:]
        m = re.search(r"makePresetBuild\('%s'[^\n]*" % re.escape(name), ts)
        if not m:
            return None
        blk = ts[m.start(): m.start() + 1500]
        t = re.search(r"talentsString: '([^']+)'", blk)
        if t:
            return t.group(1)
        ref = re.search(r"talents: ([A-Za-z0-9_]+)", blk)
        return ts_talents(ts, ref.group(1)) if ref else None
    b = ts_block(ts, const)
    t = b and re.search(r"talentsString: '([^']+)'", b)
    return t.group(1) if t else None


def ts_consumes(repo, ts, const, depth=0):
    b = ts_block(ts, const)
    if not b or depth > 3:
        return None
    out = {}
    spread = re.search(r"\.\.\.([A-Za-z0-9_]+)", b)
    if spread:
        out = ts_consumes(repo, ts, spread.group(1), depth + 1) or {}
        out = {k: list(v) for k, v in out.items()}
    # (Update 14) fields of one kind add up (the main hand's and the off hand's imbue), a spread's fields are replaced
    mine = {}
    for field, body in re.findall(r"(\w+Ids?):\s*(\[[^\]]*\]|[^,\n]+)", b):
        kind = CKIND.get(field)
        if not kind:
            continue
        names = re.findall(r"Consumables\.([A-Za-z0-9_]+)\.id", body)
        ids = []
        for n in names:
            iid = repo.item(n)
            if iid:
                ids.append(iid)
            else:
                UNMATCHED.append("%s: %s %s" % (const, field, n))
        if ids or body.strip() in ("0", "[]"):
            lst = mine.setdefault(kind, [])
            for i in ids:
                if i not in lst:
                    lst.append(i)
    out.update(mine)
    return out


def ep_block(ts, const):
    """a const's text, exported or not, up to the next top-level const (so a map never runs into the next one)"""
    m = re.search(r"(?m)^(?:export )?const %s\b" % re.escape(const), ts)
    if not m:
        return None
    nxt = re.search(r"(?m)^(?:export )?const ", ts[m.end():])
    return ts[m.start(): m.end() + (nxt.start() if nxt else len(ts))]


def ts_ep(ts, const, repo=None, base=None, depth=0):
    b = ep_block(ts, const)
    if not b or depth > 4:
        return None
    w = {}
    for stat, val in re.findall(r"\[(?:Stat|PseudoStat)\.(?:Stat|PseudoStat)?([A-Za-z0-9]+)\]:\s*(-?[0-9.]+)", b):
        for k in STAT.get(stat, []):
            v = float(val)
            if k.startswith("+"):
                k = k[1:]
                w[k] = round(w.get(k, 0) + v, 3)
            elif k.startswith("*"):
                w[k[1:]] = round(v * 2.6, 3)
            else:
                w[k] = round(w.get(k, 0) + v, 3) if k in w else v
    w = {k: v for k, v in w.items() if v}
    if w:
        return w
    # (Update 21) a preset that points at another const: makePresetEpWeights('Cat', DefaultEp), DefaultEp = CatEp,
    # and CatEp imported from another file (the ferals' feral_ep.ts and ep.ts)
    ref = re.search(r"makePresetEpWeights\(\s*'[^']*'\s*,\s*([A-Za-z0-9_]+)\s*\)", b) or re.search(r"=\s*([A-Za-z0-9_]+)\s*;", b)
    if not ref:
        return None
    name = ref.group(1)
    if ep_block(ts, name):
        return ts_ep(ts, name, repo, base, depth + 1)
    imp = re.search(r"import\s*\{[^}]*\b%s\b[^}]*\}\s*from\s*'([^']+)'" % re.escape(name), ts)
    if imp and repo is not None and base is not None and imp.group(1).startswith("."):
        rel = os.path.normpath(os.path.join(base, imp.group(1)))
        other = repo.read(rel + ".ts") or repo.read(os.path.join(rel, "index.ts")) or ""
        if other:
            return ts_ep(other, name, repo, os.path.dirname(rel), depth + 1)
    return None


def build_json_talents(repo, base, rel):
    text = repo.read(os.path.join(base, rel))
    if not text:
        return None
    m = re.search(r'"talentsString"\s*:\s*"([^"]+)"', text)
    return m.group(1) if m else None


def spec_entry(repo, slug, s):
    base = os.path.join("ui/specs", s["dir"])
    ts = repo.read(os.path.join(base, "presets.ts")) or ""
    e = {}
    g = s.get("gear")
    if g:
        rel = "defaults.siml" if g == "defaults" else g
        gear = json_gear(repo, base, rel) if rel.endswith(".json") else siml_gear(repo, base, rel)
        if gear:
            e["gear"] = {OURS.get(k, k): v[0] for k, v in gear.items()}
            ench = {OURS.get(k, k): [v[1], repo.enchName.get(v[1]) or ""] for k, v in gear.items() if v[1]}
            if ench:
                e["enchants"] = ench
    # (Update 19) the raid (T1) set, where WoWSims has one: the loot score's BiS
    r = s.get("raid")
    if r:
        raidg = json_gear(repo, base, r) if r.endswith(".json") else siml_gear(repo, base, r)
        if raidg:
            e["raid"] = {OURS.get(k, k): v[0] for k, v in raidg.items()}
            e["raidPreset"] = r.replace("gear_sets/", "").replace(".gear", "").replace(".siml", "").replace(".json", "")
    t = s.get("talents")
    if t:
        if t == "defaults":
            e["talents"] = siml_talents(repo, base, "defaults.siml")
        elif t.endswith(".siml"):
            e["talents"] = siml_talents(repo, base, t)
        elif t.endswith(".json"):
            e["talents"] = build_json_talents(repo, base, t)
        else:
            e["talents"] = ts_talents(ts, t)
    c = s.get("consumes")
    if c:
        if c == "defaults":
            e["consumes"] = siml_consumes(repo, base, "defaults.siml")
        elif c.endswith(".siml"):
            e["consumes"] = siml_consumes(repo, base, c) or siml_consumes(repo, base, "defaults.siml")
        else:
            e["consumes"] = ts_consumes(repo, ts, c)
    if s.get("ep"):
        e["weights"] = ts_ep(ts, s["ep"], repo, base)
    # where to see it: the sim's page, and the preset the addon read
    cls, sp = s["dir"].split("/")
    e["link"] = "https://www.wowsims.com/forever/%s/%s/" % (cls, sp)
    e["preset"] = (g or s.get("consumes") or "").replace("gear_sets/", "").replace("builds/", "").replace(".gear", "").replace(".siml", "").replace(".json", "")
    return {k: v for k, v in e.items() if v}


def lua(v):
    if isinstance(v, dict):
        items = []
        for k in sorted(v, key=str):
            key = k if re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", str(k)) else '["%s"]' % k
            items.append("%s = %s" % (key, lua(v[k])))
        return "{ " + ", ".join(items) + " }"
    if isinstance(v, list):
        return "{ " + ", ".join(lua(x) for x in v) + " }"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return "%g" % v
    return '"%s"' % str(v).replace("\\", "\\\\").replace('"', '\\"')


def clone():
    d = tempfile.mkdtemp(prefix="wowsims-")
    run = lambda *a: subprocess.run(a, cwd=d, check=True, capture_output=True)
    run("git", "clone", "-q", "--depth", "1", "--filter=blob:none", "--sparse", REPO, ".")
    run("git", "sparse-checkout", "set", "--no-cone", "/ui/specs/**", "/sim/siml/names.json", "/assets/database/db.json")
    head = subprocess.run(["git", "rev-parse", "HEAD"], cwd=d, capture_output=True, text=True).stdout.strip()
    return d, head


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", default="")
    a = ap.parse_args()
    path, head = (a.repo, "") if a.repo else clone()
    repo = Repo(path)
    specs, missing = {}, []
    # (Update 19) raid sets WoWSims added since: picked up by what they hold
    auto = raid_sets(repo, raid_items())
    for slug, rel in auto.items():
        SPECS[slug] = dict(SPECS[slug], raid=rel)
        print(f"raid set found: {slug} uses {rel}")
    for slug, s in SPECS.items():
        e = spec_entry(repo, slug, s)
        for part in ("gear", "talents", "consumes", "weights"):
            want = {"gear": "gear", "talents": "talents", "consumes": "consumes", "weights": "ep"}[part]
            if s.get(want) and not e.get(part):
                missing.append(f"{slug} {part}")
        if e:
            specs[slug] = e
    old = json.load(open(OUT_JSON)) if os.path.exists(OUT_JSON) else {"specs": {}}
    if len(specs) < 0.8 * len(SPECS):
        print(f"only {len(specs)}/{len(SPECS)} specs read: WoWSims may have changed. Nothing written.")
        sys.exit(1)
    changed = sorted(s for s in set(specs) | set(old.get("specs", {})) if specs.get(s) != old.get("specs", {}).get(s))
    out = {"source": "https://github.com/wowsims/forever", "commit": head or old.get("commit", ""),
           "fetched": datetime.date.today().isoformat(), "specs": specs}
    L = ["-- GHCLabs: WoWSims Forever (the class Discords' sims, github.com/wowsims/forever), written by",
         "-- tools/wowsims/fetch.py, into this spare file (no game restart needed). Don't edit by hand. For each spec: gear (the item per slot of the set its sim loads),",
         "-- enchants (the enchant effect per slot), consumes (flask, food, elixir, extra, potion item ids), talents (the",
         "-- build), weights (EP in the game's stat keys). Extra/Spare12.lua puts them ahead of MythicSim's.",
         "local ADDON, FT = ...",
         "FT.WowSimsData = {",
         '  updated = "%s",' % out["fetched"],
         '  commit = "%s",' % out["commit"],
         "  specs = {"]
    for slug in sorted(specs):
        L.append('    ["%s"] = %s,' % (slug, lua(specs[slug])))
    L += ["  },", "  -- every enchant's name: { recipe spell, scroll or kit item } (0: none), for tooltips", "  enchantTips = {"]
    for name in sorted(repo.enchTips):
        sp, it = repo.enchTips[name]
        L.append("    [%s] = { %d, %d }," % (lua(name), sp, it))
    L += ["  },", "}", ""]
    # (Dec 12) only write when something a raider would see changed: a new WoWSims commit or date alone isn't a
    # change, and writing it started a release every 4 hours
    text = "\n".join(L)
    strip = lambda s: re.sub(r'(?m)^  (updated|commit) = "[^"]*",$', "", s)
    oldtext = open(OUT_LUA).read() if os.path.exists(OUT_LUA) else ""
    if strip(oldtext) != strip(text):
        json.dump(out, open(OUT_JSON, "w"), indent=1, sort_keys=True)
        open(OUT_LUA, "w").write(text)
    print(f"read {len(specs)}/{len(SPECS)} specs")
    if missing:
        print("not found:", ", ".join(missing))
    if UNMATCHED:
        print("consumables not matched to an item:", "; ".join(sorted(set(UNMATCHED))))
    print("changed:", ", ".join(changed) if changed else "nothing")


if __name__ == "__main__":
    main()
