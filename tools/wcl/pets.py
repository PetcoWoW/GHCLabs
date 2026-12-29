"""Hunter pets study (Jay, Dec 28): for the top hunter parses on a few bosses, how their pet and Summon Hawk held up -
Lone Wolf or not, each pet's damage and active time, the pet's deaths, and how often the hunter cast Mend Pet,
Revive Pet, Call Pet and Summon Hawk. To see why WoWSims puts the pet and hawk builds above Lone Wolf while most top
hunters take Lone Wolf, and whether some fights are just worse for pets.

Run by .github/workflows/wcl-pets.yml. Public logs only; the result is a private run download.
Usage: python3 tools/wcl/pets.py OUT.json [TOP_N] [BOSSES (names separated by |)]"""
import base64, json, os, sys, time, urllib.error, urllib.request

OUT = sys.argv[1]
TOP_N = int(sys.argv[2]) if len(sys.argv) > 2 and sys.argv[2].strip() else 12
BOSSES = [b.strip() for b in (sys.argv[3] if len(sys.argv) > 3 else "").split("|") if b.strip()]
HOST = "forever"
CID, SECRET = os.environ.get("WCL_CLIENT_ID", ""), os.environ.get("WCL_CLIENT_SECRET", "")
TOK = None
LONE_WOLF_NODE = 105007
WATCH = ("Mend Pet", "Revive Pet", "Call Pet", "Summon Hawk", "Feed Pet", "Dismiss Pet", "Intimidation", "Bestial Wrath")


def post(url, data, headers):
    req = urllib.request.Request(url, data=data, headers={**headers, "User-Agent": "GHCLabs-wcl-robot"})
    with urllib.request.urlopen(req, timeout=90) as r:
        return json.loads(r.read().decode())


def gql(query, variables=None, tries=4):
    body = json.dumps({"query": query, "variables": variables or {}}).encode()
    for i in range(tries):
        try:
            res = post(f"https://{HOST}.warcraftlogs.com/api/v2/client", body,
                       {"Authorization": "Bearer " + TOK, "Content-Type": "application/json"})
        except urllib.error.HTTPError as e:
            if e.code == 429:
                print("  rate limited: waiting 5 minutes", flush=True)
                time.sleep(300)
                continue
            if i == tries - 1:
                raise
            time.sleep(5 * (i + 1))
            continue
        if res.get("errors"):
            raise RuntimeError("; ".join(x.get("message", "?") for x in res["errors"])[:300])
        return res["data"]
    raise RuntimeError("gave up after retries")


def budget():
    r = gql("{ rateLimitData { limitPerHour pointsSpentThisHour pointsResetIn } }")["rateLimitData"]
    print(f"  points this hour: {r['pointsSpentThisHour']:.0f}/{r['limitPerHour']}", flush=True)
    if r["limitPerHour"] - r["pointsSpentThisHour"] < 40:
        print(f"  budget low: waiting {r['pointsResetIn']}s", flush=True)
        time.sleep(int(r["pointsResetIn"]) + 10)


def base(name):
    return name.split(" (Rank")[0]


def read(code, fid, name):
    rr = gql("""query($c:String){ reportData { report(code:$c) { fights { id startTime endTime }
        masterData { actors { id name type subType petOwner gameID } } } } }""", {"c": code})["reportData"]["report"]
    actors = rr["masterData"]["actors"]
    fight = next(f for f in rr["fights"] if f["id"] == fid)
    me = next((a for a in actors if a["type"] == "Player" and a["name"] == name), None)
    if me is None:
        first = name.split()[0].lower()
        me = next((a for a in actors if a["type"] == "Player" and a["name"].lower().startswith(first)), None)
    if me is None:
        raise RuntimeError("player not in report")
    sid = me["id"]
    pets = [a for a in actors if a["type"] == "Pet" and a.get("petOwner") == sid]
    v = {"c": code, "f": [fid], "s": sid}
    t = gql("""query($c:String,$f:[Int],$s:Int){ reportData { report(code:$c) {
        damage: table(dataType:DamageDone, fightIDs:$f, sourceID:$s, viewBy:Ability)
        casts: table(dataType:Casts, fightIDs:$f, sourceID:$s)
        deaths: events(dataType:Deaths, fightIDs:$f, limit:2000) { data }
        pd: playerDetails(fightIDs:$f, includeCombatantInfo:true) } } }""", v)["reportData"]["report"]
    one = {"fightMs": fight["endTime"] - fight["startTime"]}
    dmg = t["damage"].get("data", t["damage"])
    one["damage"] = [{"name": e["name"], "total": e.get("total"), "type": e.get("type")} for e in dmg.get("entries", [])]
    one["damageTotal"] = sum(e.get("total") or 0 for e in dmg.get("entries", []))
    cs = t["casts"].get("data", t["casts"])
    casts = {}
    for e in cs.get("entries", []):
        casts[base(e["name"])] = casts.get(base(e["name"]), 0) + (e.get("total") or 0)
    one["casts"] = {k: v_ for k, v_ in casts.items() if any(k.startswith(w) for w in WATCH)}
    one["castsAll"] = casts
    # talents: Lone Wolf or not
    pdd = t["pd"].get("data", t["pd"])
    pdd = pdd.get("playerDetails", pdd)
    mine = next((p for lst in pdd.values() if isinstance(lst, list) for p in lst if p.get("id") == sid), None)
    tree = ((mine or {}).get("combatantInfo") or {}).get("talentTree") or []
    one["loneWolf"] = any(x.get("nodeID") == LONE_WOLF_NODE and (x.get("rank") or 0) > 0 for x in tree) if tree else None
    one["specInfo"] = (mine or {}).get("specs")
    # deaths in the fight: the hunter's and their pets'
    pid = {p["id"] for p in pets}
    dd = t["deaths"]["data"]
    one["petDeaths"] = [{"t": (e["timestamp"] - fight["startTime"]) / 1000, "pet": next((p["name"] for p in pets if p["id"] == e.get("targetID")), "?")}
                        for e in dd if e.get("targetID") in pid]
    one["hunterDied"] = next(((e["timestamp"] - fight["startTime"]) / 1000 for e in dd if e.get("targetID") == sid), None)
    # each pet's damage and how long it was attacking (one query, an alias per pet)
    one["pets"] = []
    if pets:
        parts = " ".join(f'p{p["id"]}: table(dataType:DamageDone, fightIDs:$f, sourceID:{p["id"]})' for p in pets[:12])
        pt = gql("query($c:String,$f:[Int]){ reportData { report(code:$c) { %s } } }" % parts,
                 {"c": code, "f": [fid]})["reportData"]["report"]
        for p in pets[:12]:
            tt = pt.get(f'p{p["id"]}') or {}
            tt = tt.get("data", tt)
            ent = tt.get("entries", []) or []
            total = sum(e.get("total") or 0 for e in ent)
            active = max([e.get("activeTime") or 0 for e in ent] or [0])
            if total or active:
                one["pets"].append({"name": p["name"], "gameID": p.get("gameID"), "subType": p.get("subType"), "damage": total,
                                    "activeMs": active})
    return one


def main():
    global TOK
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    TOK = post(f"https://{HOST}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials",
               {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"})["access_token"]
    d = gql("{ worldData { expansions { zones { id name encounters { id name } } } } }")
    encs = {}
    for e in d["worldData"]["expansions"]:
        for z in e["zones"]:
            n = z["name"].lower()
            if ("barrow" in n or "hyjal" in n) and "complete" not in n:
                for en in z["encounters"]:
                    if not BOSSES or en["name"].lower() in [b.lower() for b in BOSSES]:
                        encs.setdefault(en["name"], []).append(en["id"])
    out = {"top": [], "errors": []}

    def save():
        with open(OUT, "w") as f:
            json.dump(out, f)
    for boss, ids in encs.items():
        budget()
        rk = None
        for eid in ids:
            try:
                cr = gql("""query($e:Int){ worldData { encounter(id:$e) {
                    characterRankings(className:"Hunter", metric:dps, page:1) } } }""", {"e": eid})["worldData"]["encounter"]["characterRankings"]
            except Exception as ex:  # noqa: BLE001
                out["errors"].append(f"{boss}: {str(ex)[:120]}")
                continue
            if isinstance(cr, dict) and cr.get("rankings"):
                rk = cr["rankings"][:TOP_N]
                break
        if not rk:
            out["errors"].append(f"{boss}: no rankings")
            continue
        print(f"{boss}: {len(rk)} parses", flush=True)
        for i, x in enumerate(rk):
            code, fid = x["report"]["code"], x["report"]["fightID"]
            row = {"boss": boss, "pos": i + 1, "name": x["name"], "spec": x.get("spec"), "dps": x.get("amount"),
                   "duration": x.get("duration"), "code": code, "fightID": fid}
            try:
                row.update(read(code, fid, x["name"]))
            except Exception as ex:  # noqa: BLE001
                out["errors"].append(f"{boss} #{i + 1} {x['name']}: {str(ex)[:150]}")
                print("  error", str(ex)[:150], flush=True)
                continue
            out["top"].append(row)
            pets = ", ".join(f'{p["name"]} {p["damage"] / max(1, row["damageTotal"]) * 100:.0f}%/{p["activeMs"] / max(1, row["fightMs"]) * 100:.0f}%up'
                             for p in row["pets"])
            print(f"  #{i + 1} {x['name']} {row['spec']} {row['dps']:.0f} LW={row['loneWolf']} casts={row['casts']} "
                  f"petDeaths={len(row['petDeaths'])} pets: {pets}", flush=True)
            save()
    save()
    print("Done.", len(out["top"]), "parses,", len(out["errors"]), "errors", out["errors"][:8], flush=True)


if __name__ == "__main__":
    main()
