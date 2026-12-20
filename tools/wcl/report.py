"""Whole report, start to finish (Jay, Dec 19): every fight in a report in order, and for the named players every cast
(with the fight it was in), damage by ability and by target, buffs, damage taken and deaths - to see how a run or farm
route is done. Public logs only; private run download.
Usage: python3 tools/wcl/report.py OUT.json CODE "Name One|Name Two" """
import base64, json, os, sys, time, urllib.error, urllib.request

OUT, CODE = sys.argv[1], sys.argv[2].strip()
NAMES = [n.strip() for n in (sys.argv[3] if len(sys.argv) > 3 else "").split("|") if n.strip()]
HOST = "forever"
CID, SECRET = os.environ.get("WCL_CLIENT_ID", ""), os.environ.get("WCL_CLIENT_SECRET", "")
TOK = None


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


def events(code, sid, kind, start, end):
    out, st = [], start
    while st is not None and len(out) < 20000:
        r = gql("""query($c:String,$s:Int,$st:Float,$en:Float){ reportData { report(code:$c) {
            events(dataType:%s, sourceID:$s, startTime:$st, endTime:$en, limit:10000) { data nextPageTimestamp } } } }""" % kind,
                {"c": code, "s": sid, "st": st, "en": end})["reportData"]["report"]["events"]
        out += r["data"]
        st = r.get("nextPageTimestamp")
    return out


def main():
    global TOK
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    TOK = post(f"https://{HOST}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials",
               {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"})["access_token"]
    rep = gql("""query($c:String){ reportData { report(code:$c) { title startTime endTime zone { name }
        fights { id name kill startTime endTime friendlyPlayers enemyNPCs { gameID id } }
        masterData { actors { id name type subType petOwner gameID } abilities { gameID name } } } } }""", {"c": CODE})["reportData"]["report"]
    actors = {a["id"]: a for a in rep["masterData"]["actors"]}
    abil = {a["gameID"]: a["name"] for a in rep["masterData"]["abilities"]}
    out = {"code": CODE, "title": rep["title"], "start": rep["startTime"], "end": rep["endTime"], "zone": (rep.get("zone") or {}).get("name"),
           "fights": [{"id": f["id"], "name": f["name"], "kill": f.get("kill"), "t0": (f["startTime"] - rep["startTime"]) / 1000,
                       "seconds": (f["endTime"] - f["startTime"]) / 1000,
                       "players": [actors[p]["name"] for p in (f.get("friendlyPlayers") or []) if p in actors],
                       "enemies": len(f.get("enemyNPCs") or [])} for f in rep["fights"]],
           "players": {}, "errors": []}
    fights = rep["fights"]
    def fight_at(ts):
        for f in fights:
            if f["startTime"] <= ts <= f["endTime"]:
                return f["name"]
        return ""
    start, end = 0, rep["endTime"] - rep["startTime"]
    for name in NAMES:
        p = next((a for a in actors.values() if a["name"] == name and a["type"] == "Player"), None)
        if not p:
            out["errors"].append(f"{name} not in report")
            continue
        sid = p["id"]
        one = {"class": p.get("subType")}
        try:
            ids = [f["id"] for f in fights]
            t = gql("""query($c:String,$f:[Int],$s:Int){ reportData { report(code:$c) {
                casts: table(dataType:Casts, fightIDs:$f, sourceID:$s)
                damage: table(dataType:DamageDone, fightIDs:$f, sourceID:$s, viewBy:Ability)
                targets: table(dataType:DamageDone, fightIDs:$f, sourceID:$s, viewBy:Target)
                taken: table(dataType:DamageTaken, fightIDs:$f, sourceID:$s, viewBy:Ability)
                buffs: table(dataType:Buffs, fightIDs:$f, sourceID:$s)
                deaths: table(dataType:Deaths, fightIDs:$f, sourceID:$s)
                pd: playerDetails(fightIDs:$f, includeCombatantInfo:true) } } }""", {"c": CODE, "f": ids, "s": sid})["reportData"]["report"]
            for k in ("casts", "damage", "targets", "taken"):
                tt = t[k].get("data", t[k])
                one[k] = [{"name": e.get("name"), "total": e.get("total")} for e in tt.get("entries", [])]
            tb = t["buffs"].get("data", t["buffs"])
            one["buffs"] = [{"name": a["name"], "uptime": a.get("totalUptime"), "uses": a.get("totalUses")} for a in tb.get("auras", [])]
            td = t["deaths"].get("data", t["deaths"])
            one["deaths"] = [{"t": (e.get("timestamp", 0)) / 1000, "killedBy": (e.get("killingBlow") or {}).get("name"), "fight": e.get("fight")} for e in td.get("entries", [])]
            pdd = t["pd"].get("data", t["pd"]); pdd = pdd.get("playerDetails", pdd)
            me = next((x for lst in pdd.values() if isinstance(lst, list) for x in lst if x.get("id") == sid), None)
            if me:
                ci = me.get("combatantInfo") or {}
                one["gear"] = [{"slot": g.get("slot"), "name": g.get("name"), "ench": g.get("permanentEnchantName")} for g in (ci.get("gear") or []) if g.get("id")]
                one["talentTree"] = ci.get("talentTree")
        except Exception as ex:  # noqa: BLE001
            out["errors"].append(f"{name} tables: {ex}")
        try:
            ev = events(CODE, sid, "Casts", rep["startTime"], rep["endTime"])
            one["order"] = [[round((e["timestamp"] - rep["startTime"]) / 1000, 1), abil.get(e.get("abilityGameID"), e.get("abilityGameID")),
                             (actors.get(e.get("targetID")) or {}).get("name"), fight_at(e["timestamp"])]
                            for e in ev if e.get("type") == "cast"]
        except Exception as ex:  # noqa: BLE001
            out["errors"].append(f"{name} casts: {ex}")
        out["players"][name] = one
        print(f"{name}: {len(one.get('order', []))} casts", flush=True)
    json.dump(out, open(OUT, "w"))
    print("Done.", out["errors"], flush=True)


if __name__ == "__main__":
    main()
