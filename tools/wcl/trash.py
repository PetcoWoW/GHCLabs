"""Trash study (Jay, Dec 13): what given players do on trash pulls (not bosses) in their raid logs - casts, damage by
ability and buffs over all trash in the report, plus the button order on a few of the biggest trash pulls.
Public logs only; the result is kept as a private run download.
Usage: python3 tools/wcl/trash.py OUT.json "CODE:SOURCEID:NAME|CODE:SOURCEID:NAME|..." """
import base64, json, os, sys, time, urllib.error, urllib.request

OUT = sys.argv[1]
PLAYERS = [p.split(":", 2) for p in sys.argv[2].split("|") if p.strip()]
HOST = "forever"
CID, SECRET = os.environ.get("WCL_CLIENT_ID", ""), os.environ.get("WCL_CLIENT_SECRET", "")
TOK = None
PULLS = 3  # trash pulls per player to read button by button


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


def main():
    global TOK
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    TOK = post(f"https://{HOST}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials",
               {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"})["access_token"]
    out = {"players": [], "errors": []}
    for code, sid, name in PLAYERS:
        sid = int(sid)
        try:
            rep = gql("""query($c:String){ reportData { report(code:$c) {
                fights { id encounterID name startTime endTime friendlyPlayers enemyNPCs { id } }
                masterData { abilities { gameID name } } } } }""", {"c": code})["reportData"]["report"]
            abil = {a["gameID"]: a["name"] for a in rep["masterData"]["abilities"]}
            trash = [f for f in rep["fights"] if not f["encounterID"] and sid in (f.get("friendlyPlayers") or [])]
            if not trash:
                out["errors"].append(f"{name}: no trash fights in {code}")
                continue
            ids = [f["id"] for f in trash]
            v = {"c": code, "f": ids, "s": sid}
            t = gql("""query($c:String,$f:[Int],$s:Int){ reportData { report(code:$c) {
                casts: table(dataType:Casts, fightIDs:$f, sourceID:$s)
                damage: table(dataType:DamageDone, fightIDs:$f, sourceID:$s, viewBy:Ability)
                buffs: table(dataType:Buffs, fightIDs:$f, sourceID:$s) } } }""", v)["reportData"]["report"]
            one = {"name": name, "code": code, "trashPulls": len(trash),
                   "trashSeconds": sum(f["endTime"] - f["startTime"] for f in trash) / 1000}
            for k in ("casts", "damage"):
                tt = t[k].get("data", t[k])
                one[k] = [{"name": e["name"], "total": e.get("total"), "hits": e.get("hitCount")} for e in tt.get("entries", [])]
            tb = t["buffs"].get("data", t["buffs"])
            one["buffs"] = {"totalTime": tb.get("totalTime"),
                            "auras": [{"name": a["name"], "uptime": a.get("totalUptime"), "uses": a.get("totalUses")} for a in tb.get("auras", [])]}
            # button order on the biggest pulls (most enemies)
            big = sorted(trash, key=lambda f: -len(f.get("enemyNPCs") or []))[:PULLS]
            one["pulls"] = []
            for f in big:
                ev = gql("""query($c:String,$f:[Int],$s:Int,$st:Float,$en:Float){ reportData { report(code:$c) {
                    events(dataType:Casts, fightIDs:$f, sourceID:$s, startTime:$st, endTime:$en, limit:10000) { data } } } }""",
                         {"c": code, "f": [f["id"]], "s": sid, "st": f["startTime"], "en": f["endTime"]})["reportData"]["report"]["events"]["data"]
                one["pulls"].append({"name": f["name"], "enemies": len(f.get("enemyNPCs") or []),
                                     "seconds": (f["endTime"] - f["startTime"]) / 1000,
                                     "casts": [{"t": e["timestamp"] - f["startTime"], "ability": abil.get(e.get("abilityGameID"), e.get("abilityGameID"))}
                                               for e in ev if e.get("type") == "cast"]})
            out["players"].append(one)
            print(f"{name}: {len(trash)} trash pulls read", flush=True)
        except Exception as ex:  # noqa: BLE001
            out["errors"].append(f"{name}: {ex}")
        json.dump(out, open(OUT, "w"))
    out["rate"] = gql("{ rateLimitData { limitPerHour pointsSpentThisHour } }")["rateLimitData"]
    json.dump(out, open(OUT, "w"))
    print("Done.", len(out["players"]), "players,", out["errors"], out["rate"], flush=True)


if __name__ == "__main__":
    main()
