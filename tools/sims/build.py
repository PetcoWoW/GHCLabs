# MythicSim (mythicsim.com/wow-forever) into Data/Sims.lua: each spec's sim stat weights, its pre-raid BiS picks and
# the talent build its sims run. tools/sims/mythicsim.json is a snapshot read by hand from the site's pages
# (/stat-priority/<spec> and /bis/<spec>); refresh it, then: python3 tools/sims/build.py
import json, os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "mythicsim.json")
OUT = os.path.join(ROOT, "Data", "Sims.lua")

# our spec (wowtbc.gg's slug) -> MythicSim's page
MAP = {
    "fury-warrior": "warrior", "arms-warrior": "arms-warrior", "protection-warrior": "protection-warrior",
    "protection-paladin": "protection-paladin", "retribution-paladin": "retribution-paladin",
    "shockadin-paladin": "shockadin-paladin", "holy-paladin": "holy-paladin",
    "beast-mastery-hunter": "hunter", "marksmanship-hunter": "marksmanship-hunter",
    "survival-hunter": "survival-hunter", "survival-melee-hunter": "survival-hunter",
    "assassination-rogue": "assassination-rogue", "combat-rogue": "combat-rogue", "subtlety-rogue": "subtlety-rogue",
    "shadow-priest": "shadow-priest", "discipline-priest": "discipline-priest", "holy-priest": "holy-priest",
    "elemental-shaman": "elemental-shaman", "enhancement-shaman": "enhancement-shaman",
    "restoration-shaman": "restoration-shaman",
    "arcane-mage": "arcane-mage", "fire-mage": "fire-mage", "frost-mage": "frost-mage",
    "affliction-warlock": "affliction-warlock", "demonology-warlock": "demonology-warlock",
    "destruction-warlock": "destruction-warlock",
    "balance-druid": "balance-druid", "feral-dps-druid": "feral-druid", "feral-tank-druid": "feral-bear-druid",
    "restoration-druid": "restoration-druid",
}
# the hybrids only MythicSim has: { slug, class, name, prep tags, role list }
HYBRIDS = [
    ("fury-protection-warrior", "WARRIOR", "Fury-prot", ["tanks", "warriors"], "tank"),
    ("ret-protection-paladin", "PALADIN", "Ret-prot", ["tanks"], "tank"),
    ("holy-protection-paladin", "PALADIN", "Holy-prot", ["tanks"], "tank"),
    ("smite-priest", "PRIEST", "Smite", ["casters"], "caster"),
    ("elehance-shaman", "SHAMAN", "Elehance", ["casters"], "caster"),
    ("frostfire-mage", "MAGE", "Frostfire", ["casters"], "caster"),
]
for h in HYBRIDS:
    MAP[h[0]] = h[0]

# the game's stat keys (GetItemStats). Forever merged melee and spell hit, crit and haste into one rating each, so
# a spell rating also counts toward the merged key: a hybrid's merged hit is worth its melee hit plus its spell hit
KEY = {
    "Strength": ["ITEM_MOD_STRENGTH_SHORT"], "Agility": ["ITEM_MOD_AGILITY_SHORT"],
    "Intellect": ["ITEM_MOD_INTELLECT_SHORT"], "Spirit": ["ITEM_MOD_SPIRIT_SHORT"], "Stamina": ["ITEM_MOD_STAMINA_SHORT"],
    "Attack power": ["ITEM_MOD_ATTACK_POWER_SHORT"], "Ranged attack power": ["ITEM_MOD_RANGED_ATTACK_POWER_SHORT"],
    "Feral attack power": ["ITEM_MOD_FERAL_ATTACK_POWER_SHORT"],
    "Crit rating": ["ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_MELEE_RATING_SHORT", "ITEM_MOD_CRIT_RANGED_RATING_SHORT"],
    "Hit rating": ["ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_MELEE_RATING_SHORT", "ITEM_MOD_HIT_RANGED_RATING_SHORT"],
    "Haste rating": ["ITEM_MOD_HASTE_RATING_SHORT", "ITEM_MOD_HASTE_MELEE_RATING_SHORT"],
    "Expertise rating": ["ITEM_MOD_EXPERTISE_RATING_SHORT"],
    "Armor penetration": ["ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT"],
    "Spell damage": ["ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"],
    "Spell hit rating": ["ITEM_MOD_HIT_SPELL_RATING_SHORT", "+ITEM_MOD_HIT_RATING_SHORT"],
    "Spell crit rating": ["ITEM_MOD_CRIT_SPELL_RATING_SHORT", "+ITEM_MOD_CRIT_RATING_SHORT"],
    "Spell haste rating": ["ITEM_MOD_HASTE_SPELL_RATING_SHORT", "+ITEM_MOD_HASTE_RATING_SHORT"],
    "Mana per 5": ["ITEM_MOD_MANA_REGENERATION_SHORT"], "Spell penetration": ["ITEM_MOD_SPELL_PENETRATION_SHORT"],
    "Defense": ["ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"], "Dodge rating": ["ITEM_MOD_DODGE_RATING_SHORT"],
    "Parry rating": ["ITEM_MOD_PARRY_RATING_SHORT"], "Block rating": ["ITEM_MOD_BLOCK_RATING_SHORT"],
    "Block value": ["ITEM_MOD_BLOCK_VALUE_SHORT"],
    # per point of weapon damage; a weapon's DPS times an average speed (2.6) stands in for its damage per swing
    "Weapon damage": ["*ITEM_MOD_DAMAGE_PER_SECOND_SHORT"],
}
SLOT = {"finger1": "finger 1", "finger2": "finger 2", "trinket1": "trinket 1", "trinket2": "trinket 2",
        "mainhand": "weapon", "offhand": "off hand"}


def weights(table):
    out = {}
    for stat, ep in table.items():
        for k in KEY.get(stat, []):
            if k.startswith("+"):
                k = k[1:]
                out[k] = round(out.get(k, 0) + ep, 3)
            elif k.startswith("*"):
                out[k[1:]] = round(ep * 2.6, 3)
            else:
                out[k] = round(out.get(k, 0) + ep, 3) if k in out else ep
    return {k: v for k, v in out.items() if v != 0}


def lua(v, ind=""):
    if isinstance(v, dict):
        items = []
        for k in sorted(v):
            key = k if k.replace("_", "").isalnum() and not k[0].isdigit() and " " not in k else '["%s"]' % k
            items.append("%s = %s" % (key, lua(v[k], ind)))
        return "{ " + ", ".join(items) + " }"
    if isinstance(v, list):
        return "{ " + ", ".join(lua(x, ind) for x in v) + " }"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return ("%g" % v)
    return '"%s"' % str(v).replace("\\", "\\\\").replace('"', '\\"')


def main():
    src = json.load(open(SRC))
    W, B = src["weights"], src["bis"]
    lines = [
        "-- GHCLabs: MythicSim's numbers for each spec (mythicsim.com/wow-forever), written by tools/sims/build.py.",
        "-- Don't edit by hand. weights: the sims' stat weights (EP) in the game's stat keys (dps; threat for tanks);",
        "-- hitCapped: the sim build was already at the melee hit cap, so its hit reads 0. bis: MythicSim's pre-raid pick",
        "-- per slot. talents: the build its sims run. hybrids: specs only MythicSim has, added to the spec lists below.",
        "local ADDON, FT = ...",
        "FT.SimData = {",
        '  updated = "%s",' % src["fetched"],
        '  source = "%s",' % src["source"],
        "  weights = {",
    ]
    for ours in sorted(MAP):
        w = W.get(MAP[ours])
        if not w:
            continue
        e = {"ref": w["ref"], "dps": weights(w["dps"])}
        if "threat" in w:
            e["threat"] = weights(w["threat"])
        if w["dps"].get("Hit") == 0 or ("Hit" in w["dps"] and not w["dps"]["Hit"]):
            e["hitCapped"] = True
        lines.append('    ["%s"] = %s,' % (ours, lua(e)))
    lines.append("  },")
    lines.append("  bis = {")
    for ours in sorted(MAP):
        b = B.get(MAP[ours])
        if not b:
            continue
        lines.append('    ["%s"] = %s,' % (ours, lua({SLOT.get(k, k): v for k, v in b["items"].items() if v})))
    lines.append("  },")
    lines.append("  talents = {")
    for ours in sorted(MAP):
        b = B.get(MAP[ours])
        if not b:
            continue
        t = {"split": b["split"], "race": b["race"], "key": b.get("key") or []}
        if b.get("talents"):
            t["string"] = b["talents"]
        w = W.get(MAP[ours])
        if w:
            # the first five stats by the sims' weight, in plain words (threat for tanks)
            table = w.get("threat") or w["dps"]
            names = [k for k, v in sorted(table.items(), key=lambda kv: -kv[1]) if v > 0 and k not in ("Weapon damage", "Spell penetration", "Hit")]
            t["priority"] = names[:5]
        lines.append('    ["%s"] = %s,' % (ours, lua(t)))
    lines.append("  },")
    # each class's trees in the client's order (tools/sims/layouts.py): a build string's digits, by name
    lay_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "layouts.json")
    if os.path.exists(lay_path):
        lay = json.load(open(lay_path))
        lines.append("  layouts = {")
        for cls in sorted(lay):
            trees = ", ".join("{ " + ", ".join('{ %s, %d }' % (lua(n), m) for n, m in tree) + " }" for tree in lay[cls])
            lines.append("    %s = { %s }," % (cls, trees))
        lines.append("  },")
    lines.append("  hybrids = {")
    for slug, cls, name, tags, role in HYBRIDS:
        lines.append('    { "%s", "%s", "%s", %s, "%s" },' % (slug, cls, name, lua(tags), role))
    lines.append("  },")
    lines.append("}")
    lines += [
        "",
        "-- the hybrids join the spec lists: a BiS list from MythicSim's picks, their raid prep, their role",
        "local S, B, P = FT.SimData, FT.BiSData, FT.PREP",
        "if B and B.specs and B.lists then",
        "    for _, h in ipairs(S.hybrids) do",
        "        local slug, have = h[1], false",
        "        for _, sp in ipairs(B.specs) do if sp[1] == slug then have = true end end",
        "        if not have then",
        "            B.specs[#B.specs + 1] = { slug, h[2], h[3] }",
        "            local list = {}",
        "            for slot, id in pairs(S.bis[slug] or {}) do list[slot] = { { id } } end",
        "            B.lists[slug] = {}",
        "            for _, ph in ipairs(B.phases or {}) do B.lists[slug][ph] = list end",
        "        end",
        "        if P and P.specs and not P.specs[slug] then P.specs[slug] = { h[4], h[5] } end",
        "    end",
        "end",
        "",
    ]
    open(OUT, "w").write("\n".join(lines))
    print("wrote", OUT)


if __name__ == "__main__":
    main()
