#!/usr/bin/env python3
"""A raid week for Get Some Help through the real addon (Jay, Dec 24): our raiders as Warcraft Logs shows them (their
gear and enchants, who came which night, the consumables they had on the bosses), the real loot tables, and every
epic decided by GHCLabs' own code (Update 21: Advisor.Rank -> Score.Decide, the mug's shortlist, the roll's bonus,
the officer's call). Nothing here decides anything: it only feeds the addon and writes down what it said.

    python3 tools/sim/guildweek.py GEAR.json CONSUMES.json DB.json OUT.json [--seed 21]

GEAR.json: tools/wcl/gear.py; CONSUMES.json: tools/wcl/consumes.py; DB.json: WoWSims' assets/database/db.json.
"""
import argparse, json, os, random, re, sys, datetime, collections
import lupa.lua51 as L51

ap = argparse.ArgumentParser()
ap.add_argument("gear"); ap.add_argument("consumes"); ap.add_argument("db"); ap.add_argument("out")
ap.add_argument("--seed", type=int, default=21)
ap.add_argument("--picks", help="instead of the week: rank every epic nobody wears, attendance off, everyone here")
ap.add_argument("--root", default=os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
A = ap.parse_args()
ROOT = A.root
RNG = random.Random(A.seed)

GEAR = json.load(open(A.gear))["players"]
CONS = json.load(open(A.consumes))
DB = {i["id"]: i for i in json.load(open(A.db))["items"]}

# ---------------------------------------------------------------------------------------------------------------
# the groups: Jay's 10 (who Warcraft Logs shows in Barrow Deeps on Dec 22), Sarge's 10 (not logged: the raiders left,
# by role), and the 20 that cleared Hyjal on Dec 17
# ---------------------------------------------------------------------------------------------------------------
BD1 = ["Aggrend Greenfield", "Big Jakey", "Biggay Wolf", "Butane Soup", "Dos Bro", "Love Sik", "Maldiva Maldiva",
       "Pretty Strvnge", "Skitty Sweeney", "Tellin Xo"]
BD2 = ["Bladeguard Metaurus", "Kwoolwhip Il", "Odinsblade Ragnarok", "Bigcrit Janxins", "Grimbear Deathhoof",
       "Jimdog Slice", "Cro Kathos", "Og Jellybeans", "Xcessive Sp", "Annihilus Praetorian"]
HYJAL = ["Annihilus Praetorian", "Big Jakey", "Bigcrit Janxins", "Biggay Wolf", "Bladeguard Metaurus", "Butane Soup",
         "Cro Kathos", "Grimbear Deathhoof", "Healey Bieber", "Jimdog Slice", "Kwoolwhip Il", "Love Sik",
         "Maldiva Maldiva", "Nykon Cannon", "Odinsblade Ragnarok", "Og Jellybeans", "Tellin Xo",
         "Wanna Borrowsumdam", "Wooli Music", "Xcessive Sp"]
SPEC = {("Rogue", "Subtlety"): "subtlety-rogue", ("Rogue", "Combat"): "combat-rogue", ("Mage", "Arcane"): "arcane-mage",
        ("Warlock", "Affliction"): "affliction-warlock", ("Warlock", "Demonology"): "demonology-warlock",
        ("Warlock", "Destruction"): "destruction-warlock", ("Shaman", "Restoration"): "restoration-shaman",
        ("Shaman", "Enhancement"): "enhancement-shaman", ("Shaman", "Elemental"): "elemental-shaman",
        ("Paladin", "Protection"): "protection-paladin", ("Hunter", "Marksmanship"): "marksmanship-hunter",
        ("Hunter", "Survival"): "survival-hunter", ("Warrior", "Arms"): "arms-warrior", ("Warrior", "Fury"): "fury-warrior",
        ("Warrior", "Protection"): "protection-warrior", ("Druid", "Guardian"): "feral-tank-druid",
        ("Druid", "Restoration"): "restoration-druid", ("Priest", "Holy"): "holy-priest", ("Priest", "Shadow"): "shadow-priest"}

# ---------------------------------------------------------------------------------------------------------------
# items as the game would describe them (from WoWSims' item database)
# ---------------------------------------------------------------------------------------------------------------
STATKEY = {0: "ITEM_MOD_STRENGTH_SHORT", 1: "ITEM_MOD_AGILITY_SHORT", 2: "ITEM_MOD_STAMINA_SHORT", 3: "ITEM_MOD_INTELLECT_SHORT",
           13: "ITEM_MOD_SPIRIT_SHORT", 12: "ITEM_MOD_SPELL_PENETRATION_SHORT", 16: "ITEM_MOD_FERAL_ATTACK_POWER_SHORT",
           17: "ITEM_MOD_HIT_RATING_SHORT", 18: "ITEM_MOD_CRIT_RATING_SHORT", 19: "ITEM_MOD_HASTE_RATING_SHORT",
           20: "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT", 21: "ITEM_MOD_EXPERTISE_RATING_SHORT", 22: "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT",
           23: "ITEM_MOD_BLOCK_RATING_SHORT", 24: "ITEM_MOD_BLOCK_VALUE_SHORT", 25: "ITEM_MOD_DODGE_RATING_SHORT",
           26: "ITEM_MOD_PARRY_RATING_SHORT", 27: "RESISTANCE0_NAME", 31: "ITEM_MOD_MANA_REGENERATION_SHORT", 39: "ITEM_MOD_HEALTH_REGEN_SHORT"}
SLOT = {1: "INVTYPE_HEAD", 2: "INVTYPE_NECK", 3: "INVTYPE_SHOULDER", 4: "INVTYPE_CLOAK", 5: "INVTYPE_CHEST", 6: "INVTYPE_WRIST",
        7: "INVTYPE_HAND", 8: "INVTYPE_WAIST", 9: "INVTYPE_LEGS", 10: "INVTYPE_FEET", 11: "INVTYPE_FINGER", 12: "INVTYPE_TRINKET"}
WSUB = {(1, False): 0, (1, True): 1, 2: 15, 3: 13, (4, False): 4, (4, True): 5, 6: 6, 8: 10, (9, False): 7, (9, True): 8}
# WoWSims Forever's ranged numbers: 1 bow, 2 crossbow, 3 gun, 4 thrown, 5 wand, 6 idol, 7 libram, 8 totem
RSUB = {1: (2, "INVTYPE_RANGED"), 2: (18, "INVTYPE_RANGEDRIGHT"), 3: (3, "INVTYPE_RANGEDRIGHT"), 4: (16, "INVTYPE_THROWN"),
        5: (19, "INVTYPE_RANGEDRIGHT")}
RELIC = {6: 8, 7: 7, 8: 9}


def describe(iid):
    it = DB.get(iid)
    if not it:
        return None
    so = list((it.get("scalingOptions") or {}).values())
    so = so[0] if so else {}
    raw = {int(k): v for k, v in (so.get("stats") or {}).items() if v}
    st = {}
    for k, v in raw.items():
        if k in STATKEY:
            st[STATKEY[k]] = v
    heal, dmg = raw.get(4, 0), raw.get(5, 0)
    if heal and dmg and heal == dmg:
        st["ITEM_MOD_SPELL_POWER_SHORT"] = dmg
    else:
        if heal: st["ITEM_MOD_SPELL_HEALING_DONE_SHORT"] = heal
        if dmg: st["ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"] = dmg
    ap_, rap = raw.get(14, 0), raw.get(15, 0)
    if ap_: st["ITEM_MOD_ATTACK_POWER_SHORT"] = ap_
    if rap and rap != ap_: st["ITEM_MOD_RANGED_ATTACK_POWER_SHORT"] = rap
    if so.get("unroundedDps"): st["ITEM_MOD_DAMAGE_PER_SECOND_SHORT"] = round(so["unroundedDps"], 1)
    t = it.get("type")
    cls, sub, equip = 4, 0, SLOT.get(t)
    if t in (1, 3, 5, 6, 7, 8, 9, 10):
        sub = it.get("armorType") or 0
    elif t == 4:
        sub = 1
    elif t == 13:
        wt, ht = it.get("weaponType"), it.get("handType")
        two = ht == 4
        equip = {1: "INVTYPE_WEAPONMAINHAND", 2: "INVTYPE_WEAPON", 3: "INVTYPE_WEAPONOFFHAND", 4: "INVTYPE_2HWEAPON"}.get(ht, "INVTYPE_WEAPON")
        if wt == 7: cls, sub, equip = 4, 6, "INVTYPE_SHIELD"
        elif wt == 5: cls, sub, equip = 4, 0, "INVTYPE_HOLDABLE"
        else: cls, sub = 2, WSUB.get((wt, two), WSUB.get(wt, 0))
    elif t == 14:
        rt = it.get("rangedWeaponType")
        if rt in RELIC: cls, sub, equip = 4, RELIC[rt], "INVTYPE_RELIC"
        else:
            sub, equip = RSUB.get(rt, (2, "INVTYPE_RANGED")); cls = 2
    if not equip:
        return None
    return {"id": iid, "name": it.get("name"), "q": it.get("quality", 1), "ilvl": so.get("ilvl") or 0, "stats": st,
            "equip": equip, "cls": cls, "sub": sub}


# ---------------------------------------------------------------------------------------------------------------
# the logs: who came which night, the consumables on the bosses, epics they wear
# ---------------------------------------------------------------------------------------------------------------
spare16 = open(os.path.join(ROOT, "Extra", "Spare16.lua")).read()
nights = collections.defaultdict(set)      # (day, raid) -> names
for name, cls, kills in re.findall(r'\["([^"]+)"\] = \{ class = "(\w+)", kills = \{(.*?)\} \} \}', spare16):
    for raid, boss, t, m, spec, pct in re.findall(r'\{ "(\w+)", "([^"]+)", (\d+), "(\w+)", "([^"]+)", (\d+) \}', kills):
        day = datetime.datetime.fromtimestamp(int(t) - 14 * 3600, datetime.UTC).strftime("%m-%d")
        nights[(day, raid)].add(name)
BD_NIGHTS = sorted(d for d, r in nights if r == "bd")
HY_NIGHTS = sorted(d for d, r in nights if r == "hyjal")
ALL_NIGHTS = sorted(set(BD_NIGHTS) | set(HY_NIGHTS))
# Sarge's 10 isn't on Warcraft Logs: its raiders are counted at the Barrow Deeps nights the logged 10 raided in the
# same weeks (12-15, 12-22), an assumption the write-up says out loud
BD2_ASSUMED = ["12-15", "12-22"]


def came(name):
    out = set()
    for (d, r), ns in nights.items():
        if name in ns: out.add(d)
    if name in BD2:
        out |= set(BD2_ASSUMED)
    return out


FLASKS = ("Supreme Power", "Flask of", "Distilled Wisdom")
def elixirish(n):
    return "Elixir" in n or n in ("Greater Agility", "Greater Strength", "Shadow Power", "Greater Firepower", "Frost Power")


def prep_of(name):
    """the newest report they're in: (prepared?, what they had) by the addon's list (a flask, an elixir, food, at half
    the boss time or more). Blasted Lands buffs and weapon oils don't show on Warcraft Logs: not checked."""
    best = None
    for r in CONS["reports"]:
        p = r["players"].get(name)
        au = ((p or {}).get("buffs") or {}).get("data", {}).get("auras", [])
        if not au:
            continue
        boss = sum((f["endTime"] - f["startTime"]) for f in r["fights"]) / 1000
        if best is None or r["startTime"] > best[0]:
            best = (r["startTime"], au, boss, r["title"])
    if not best:
        return None, "no consumables data"
    _, au, boss, title = best
    up = {}
    for a in au:
        up[a["name"]] = max(up.get(a["name"], 0), (a.get("totalUptime") or 0) / 1000 / boss)
    flask = max([v for k, v in up.items() if any(f in k for f in FLASKS)] or [0])
    elix = max([v for k, v in up.items() if elixirish(k)] or [0])
    food = up.get("Well Fed", 0)
    ok = flask >= 0.5 and elix >= 0.5 and food >= 0.5
    miss = [w for w, v in (("flask", flask), ("elixir", elix), ("food", food)) if v < 0.5]
    return ok, ("ready" if ok else "short: " + ", ".join(miss)) + " (%s)" % title


RAIDITEMS = {}
# ---------------------------------------------------------------------------------------------------------------
# the addon
# ---------------------------------------------------------------------------------------------------------------
here = os.path.join(ROOT, "tools", "test")
lua = L51.LuaRuntime(unpack_returned_tuples=True)
lua.execute(open(os.path.join(here, "wowmock.lua")).read())
lua.execute(open(os.path.join(here, "layout.lua")).read())
lua.execute('GHCLabsDB = { settings = { look = "classic", textSize = 0, cozyOnce = true, parchOnce = true, cozyAgain = true } }')
lua.execute('''function IsInGuild() return true end
function GetGuildInfo(u) if u == "player" then return "Get Some Help", "Guild Master", 0 end end''')
toc = [l.strip().replace("\\", "/") for l in open(os.path.join(ROOT, "GHCLabs.toc")) if l.strip() and not l.startswith("#")]
ns = lua.eval("{}")
loader = lua.eval('''function(src, name, ns)
  local f, e = loadstring(src, "@" .. name)
  if not f then error(e) end
  f("GHCLabs", ns)
end''')
for f in toc:
    loader(open(os.path.join(ROOT, f), encoding="utf-8").read(), f, ns)
lua.execute('mock.fire("ADDON_LOADED", "GHCLabs"); mock.fire("PLAYER_LOGIN"); mock.fire("PLAYER_ENTERING_WORLD", true, false); mock.run(2)')

# every item the week can touch
items = {}
for p in GEAR.values():
    for g in p["gear"]:
        d = describe(g["id"])
        if d: items[g["id"]] = d
raid = lua.eval("function(ns) return ns.RaidLoot end")(ns)
TABLES = {}
for key in ("bd", "hyjal"):
    t = raid[key]
    bosses = []
    for i in range(1, len(t) + 1):
        boss, ids = t[i][1], t[i][2]
        if boss == "Trash":
            continue
        epics = []
        for j in range(1, len(ids) + 1):
            d = describe(ids[j])
            if d:
                items[ids[j]] = d
                RAIDITEMS[ids[j]] = key
                if d["q"] >= 4:
                    epics.append(ids[j])
        bosses.append((boss, epics))
    TABLES[key] = bosses

lua.globals().SIM_ITEMS = lua.table_from({k: lua.table_from({"name": v["name"], "q": v["q"], "ilvl": v["ilvl"], "equip": v["equip"],
                                                           "cls": v["cls"], "sub": v["sub"], "stats": lua.table_from(v["stats"])})
                                        for k, v in items.items()})
lua.execute(r'''
local I = SIM_ITEMS
local function id(x) return tonumber(x) or tonumber(tostring(x):match("item:(%d+)")) end
function GetItemStats(link) local it = I[id(link)] if not it then return nil end local t = {} for k, v in pairs(it.stats) do t[k] = v end return t end
function GetItemInfoInstant(x) local i = id(x) local it = I[i] if not it then return nil end return i, "", "", it.equip, 134400, it.cls, it.sub end
function GetItemInfo(x) local i = id(x) local it = I[i] if not it then return nil end
  return it.name, "|cffa335ee|Hitem:" .. i .. "::::::::60:::::|h[" .. it.name .. "]|h|r", it.q, it.ilvl, 60, "", "", 1, it.equip, 134400 end
function GetDetailedItemLevelInfo(x) local it = I[id(x)] return it and it.ilvl end
function GetItemSpell(x) return nil end
C_Item.GetItemStats, C_Item.GetItemInfoInstant, C_Item.GetItemInfo = GetItemStats, GetItemInfoInstant, GetItemInfo
C_Item.GetDetailedItemLevelInfo, C_Item.GetItemSpell = GetDetailedItemLevelInfo, GetItemSpell
''')

# the raiders
people = {}
for n, p in GEAR.items():
    slug = SPEC.get((p["class"], p["spec"]))
    if not slug:
        continue
    slots = {}
    ench = {}
    for g in p["gear"]:
        s = g["slot"]
        inv = s + 1   # Warcraft Logs counts slots from 0
        slots[inv] = g["id"]
        if g.get("ench"): ench[inv] = g["ench"]
    people[n] = {"class": p["class"].upper(), "slug": slug, "slots": slots, "ench": ench, "gearFrom": p["zone"], "gear": p["gear"]}

roster = BD1 + BD2 + [n for n in HYJAL if n not in BD1 + BD2]
miss = [n for n in roster if n not in people]
if miss:
    sys.exit("no gear for: " + ", ".join(miss))

# loot history: the GHCLabs saved file goes to Dec 15; after that, an epic from our raids someone wears counts as won
# on their latest night in that raid
state = {}
for n in roster:
    p = people[n]
    nts = sorted(came(n))
    last_win = None
    for g in p["gear"]:
        k = RAIDITEMS.get(g["id"])
        if k and items.get(g["id"], {}).get("q", 0) >= 4:
            ns_ = [d for d in nts if d in (BD_NIGHTS + BD2_ASSUMED if k == "bd" else HY_NIGHTS)]
            if ns_ and (last_win is None or ns_[-1] > last_win):
                last_win = ns_[-1]
    wait = len([d for d in nts if last_win is None or d > last_win])
    first = nts[0] if nts else ALL_NIGHTS[-1]
    window = [d for d in ALL_NIGHTS if d >= first][-8:]
    att = len([d for d in window if d in nts])
    ok, what = prep_of(n)
    ench_have = len(p["ench"])
    state[n] = {"wait": min(wait, 10), "wait0": wait, "lastWin": last_win, "nights": nts, "attended": att, "of": len(window),
                "prepped": ok, "prepWhy": what, "ench": ench_have, "wins": [], "recent": False, "tonight": False}

lua.globals().SIM_P = lua.table_from({n: lua.table_from({"class": people[n]["class"], "slug": people[n]["slug"]}) for n in roster})
lua.globals().SIM_G = lua.table_from({n: lua.table_from({"slots": lua.table_from(people[n]["slots"]), "ench": lua.table_from(people[n]["ench"]), "bag": lua.table_from({})}) for n in roster})
lua.execute(r'''
local FT = ...
''')
setup = lua.eval(r'''function(ns, P, G)
  local FT = ns
  local D, F, A, Team = FT.Data, FT.Factors, FT.Advisor, FT.Team
  FT.SAMPLE_WHEN_EMPTY = nil
  Team.Sync = function() end
  D.live = true
  for k in pairs(D.players) do D.players[k] = nil end
  for k in pairs(D.lists) do D.lists[k] = {} end
  for n, p in pairs(P) do
    D.players[n] = { class = p.class, slug = p.slug, role = Team.SpecRole(p.slug) or "phys", spec = Team.SpecName(p.slug) }
    FT.db.roster[n] = { how = "addon", class = p.class, spec = p.slug, lock = true }
    FT.db.gear[n] = G[n]
  end
  Team.EpicSpec = function(n) return D.players[n] and D.players[n].slug end
  Team.SpecOf = function(n) return D.players[n] and D.players[n].slug, true end
  Team.FlexOf = function() return nil end
  FT.Officers.InGuild = function() return true end
  SIM = { wait = {}, att = {}, prepped = {}, recent = {}, tonight = {} }
  F.Wait = function(n) return SIM.wait[n] or 0 end
  F.Attendance = function(n) local a = SIM.att[n] if a then return a[1], a[2] end return 0, 0 end
  F.PrepTonight = function(n) return SIM.prepped[n] end
  F.RecentWins = function() return SIM.recent end
  F.WonTonight = function() return SIM.tonight end
  return true
end''')
setup(ns, lua.globals().SIM_P, lua.globals().SIM_G)

push = lua.eval(r'''function(ns, here, wait, att, prepped, recent, tonight)
  local FT = ns
  FT.Here.test = here
  SIM.wait, SIM.att, SIM.prepped, SIM.recent, SIM.tonight = wait, att, prepped, recent, tonight
  FT.Advisor.ClearStats()
  if FT.Factors.Forget then FT.Factors.Forget() end
  FT.Team.Dirty()
end''')
rank_of = lua.eval(r'''function(ns, id)
  local FT = ns
  local r = FT.Advisor.Rank(id)
  local out = { officer = r.officer, guess = r.guess, fit = r.fit, forWhom = r.forWhom, top = r.top, rows = {} }
  for _, c in ipairs(r) do
    out.rows[#out.rows + 1] = { who = c.who, out = c.excluded, up = c.up, upScore = c.upScore, bis = c.bis, wait = c.wait,
      bonus = c.bonus, gear = c.gear, onList = c.onList, sitting = c.sitting, prepped = c.prepped, effect = c.effect, wears = c.wears,
      worse = c.worse, floored = c.floored, why = FT.Advisor.Why(c) }
  end
  local ex = FT.Advisor.Explain(id, r)
  out.summary = ex.summary
  return out
end''')
equip = lua.eval(r'''function(ns, who, id)
  local FT = ns
  local g = FT.db.gear[who]
  local _, inv = FT.Advisor.InvFor(id)
  if type(inv) ~= "table" then return nil end
  local slug = FT.Data.players[who].slug
  local best, bestScore
  for _, s in ipairs(inv) do
    local cur = g.slots[s]
    local sc = cur and (FT.Advisor.StatScore(cur, slug) or 0) or -1
    if not best or sc < bestScore then best, bestScore = s, sc end
  end
  local old = g.slots[best]
  g.slots[best] = id
  return old
end''')


def lt(d): return lua.table_from(d)


def L2P(t):
    if t is None: return None
    if lua.eval("type")(t) != "table": return t
    keys = list(t.keys())
    if keys and all(isinstance(k, int) for k in keys):
        return [L2P(t[k]) for k in sorted(keys)]
    return {k: L2P(t[k]) for k in keys}


def run_raid(label, key, group, per_boss, last_extra, night_no):
    out = {"label": label, "raid": key, "group": group, "bosses": []}
    tonight = {}
    for boss, epics in TABLES[key]:
        bo = {"boss": boss, "drops": []}
        n = per_boss + (last_extra if boss == TABLES[key][-1][0] else 0)
        pool = [e for e in epics]
        RNG.shuffle(pool)
        for iid in pool[:n]:
            here = {g: True for g in group}
            push(ns, lt(here), lt({g: state[g]["wait"] for g in group}),
                 lt({g: lt({1: state[g]["attended"], 2: state[g]["of"]}) for g in group}),
                 lt({g: state[g]["prepped"] for g in group if state[g]["prepped"] is not None}),
                 lt({g: True for g in group if state[g]["recent"]}), lt({g: True for g in tonight}))
            r = L2P(rank_of(ns, iid))
            rows = r["rows"]
            lst = [x["who"] for x in rows if x.get("onList")]
            drop = {"id": iid, "name": items[iid]["name"], "ilvl": items[iid]["ilvl"], "equip": items[iid]["equip"],
                    "officer": r.get("officer"), "guess": r.get("guess"), "summary": r.get("summary"), "list": lst,
                    "rows": [x for x in rows if x.get("out") not in ("not in this raid",)], "rolls": []}
            winner = None
            if r.get("officer"):
                # the officers' call: left to Jay and Sarge (not given in the sim, so it changes nobody's waiting)
                winner = None
                drop["how"] = "officer's call"
            elif len(lst) == 1:
                winner = lst[0]
                drop["how"] = "only one on the list"
            elif len(lst) > 1:
                for x in rows:
                    if x.get("onList"):
                        roll = RNG.randint(1, 100)
                        drop["rolls"].append({"who": x["who"], "roll": roll, "bonus": x.get("bonus") or 0, "total": roll + (x.get("bonus") or 0)})
                drop["rolls"].sort(key=lambda z: -z["total"])
                # a tie: the tied roll again (the roll card's Roll off), no bonus
                tied = [z for z in drop["rolls"] if z["total"] == drop["rolls"][0]["total"]]
                while len(tied) > 1:
                    for z in tied:
                        z["rolloff"] = RNG.randint(1, 100)
                    top = max(z["rolloff"] for z in tied)
                    tied = [z for z in tied if z["rolloff"] == top]
                winner = tied[0]["who"]
                drop["how"] = "roll"
                for z in drop["rolls"]:
                    if z["who"] != winner:
                        state[z["who"]]["lostTonight"] = True
            else:
                drop["how"] = "disenchant" if r.get("fit") else "nobody can use it"
            drop["winner"] = winner
            if winner:
                wrow = next((x for x in rows if x["who"] == winner), {})
                up = wrow.get("up")
                old = equip(ns, winner, iid)
                drop["replaces"] = items.get(old, {}).get("name") if old else None
                w0 = state[winner]["wait"]
                state[winner]["wait"] = (w0 // 2) if (up and 0 < up < 10) else 0
                state[winner]["wins"].append((label, items[iid]["name"]))
                state[winner]["wonNight"] = night_no
                tonight[winner] = True
            bo["drops"].append(drop)
        out["bosses"].append(bo)
    return out


def end_night(group, night_no):
    for g in group:
        s = state[g]
        if s.get("wonNight") != night_no:
            s["wait"] = min(10, s["wait"] + 1 + (1 if s.get("lostTonight") else 0))
            s["attended"] = min(8, s["attended"] + 1)
            s["of"] = min(8, s["of"] + 1)
        else:
            s["attended"] = min(8, s["attended"] + 1)
            s["of"] = min(8, s["of"] + 1)
        s["lostTonight"] = False


if A.picks:
    # attendance off; the whole roster in one room; nobody has won this week
    worn = {g["id"] for p in people.values() for g in p["gear"]}
    res = []
    for key in ("bd", "hyjal"):
        for boss, epics in TABLES[key]:
            for iid in epics:
                if iid in worn:
                    continue
                push(ns, lt({g: True for g in roster}), lt({g: state[g]["wait"] for g in roster}),
                     lt({g: lt({1: state[g]["attended"], 2: state[g]["of"]}) for g in roster}),
                     lt({g: state[g]["prepped"] for g in roster if state[g]["prepped"] is not None}), lt({}), lt({}))
                r = L2P(rank_of(ns, iid))
                res.append({"raid": key, "boss": boss, "id": iid, "name": items[iid]["name"], "equip": items[iid]["equip"],
                            "ilvl": items[iid]["ilvl"], "officer": r.get("officer"), "guess": r.get("guess"),
                            "list": [x["who"] for x in r["rows"] if x.get("onList")], "rows": r["rows"]})
    geared = lua.eval(r"""function(ns, who)
      local F = ns.Factors
      local share, have, of, det = F.Geared(who, true)
      if not det then return nil end
      local raid, pre, below = 0, 0, 0
      for sl in pairs(F.GearLists(ns.Data.players[who].slug) or {}) do
        local c = det.slots[sl] or 0
        if c >= 1 then raid = raid + 1 elseif c > 0 then pre = pre + 1 else below = below + 1 end
      end
      return { share = share, raid = raid, pre = pre, below = below, ench = det.ench, enchOf = det.enchOf }
    end""")
    gear = {n: L2P(geared(ns, n)) for n in roster}
    json.dump({"start": {n: {k: state[n][k] for k in ("wait", "prepped", "prepWhy")} for n in roster}, "gear": gear, "items": res},
              open(A.picks, "w"), indent=1, default=str)
    print("ranked", len(res))
    sys.exit(0)

start = {n: dict(v) for n, v in state.items()}
week = []
# Tuesday: both Barrow Deeps tens; a purple a boss (two on Umbrinoth)
week.append(run_raid("Tuesday: Barrow Deeps, Jay's 10", "bd", BD1, 1, 1, 1))
week.append(run_raid("Tuesday: Barrow Deeps, Sarge's 10", "bd", BD2, 1, 1, 1))
end_night(sorted(set(BD1 + BD2)), 1)
# Thursday: a Tuesday winner won "last raid night": sits out while someone else on a list hasn't won
for n in roster:
    state[n]["recent"] = state[n].get("wonNight") == 1
week.append(run_raid("Thursday: Hyjal Summit, the 20", "hyjal", HYJAL, 2, 1, 2))
end_night(HYJAL, 2)

out = {"seed": A.seed, "nights": {"bd": BD_NIGHTS, "hyjal": HY_NIGHTS, "bd2Assumed": BD2_ASSUMED},
       "people": {n: {"class": people[n]["class"], "slug": people[n]["slug"], "gearFrom": people[n]["gearFrom"],
                      "ench": len(people[n]["ench"]), "start": {k: start[n][k] for k in ("wait", "wait0", "lastWin", "attended", "of", "prepped", "prepWhy")},
                      "nights": start[n]["nights"], "wins": state[n]["wins"], "end": {"wait": state[n]["wait"]}} for n in roster},
       "raids": week}
json.dump(out, open(A.out, "w"), indent=1, default=str)
tot = sum(len(b["drops"]) for r in week for b in r["bosses"])
print("drops:", tot, "officer's calls:", sum(1 for r in week for b in r["bosses"] for d in b["drops"] if d["officer"]))
