"""Boss scripts from top kills (Jay, Dec 28): for each kill, the boss's and adds' casts (with their position and
health), one player's casts (position, energy), whom they hit and when, what hit them, enemy buffs, and the raid's
deaths. Feeds the Rogue Next Button's boss cues and the target dummy's boss timelines (tools/wowsims/dummy).
Usage: python3 tools/wcl/bossplan.py OUT.json '[{"boss": "...", "code": "...", "fight": 7, "name": "Player"}]' """
import base64, json, os, sys, time, urllib.error, urllib.request

OUT, KILLS = sys.argv[1], json.loads(sys.argv[2])
HOST = "forever"
CID, SECRET = os.environ.get("WCL_CLIENT_ID", ""), os.environ.get("WCL_CLIENT_SECRET", "")
TOK = None
KEEP = ("timestamp", "type", "sourceID", "sourceInstance", "targetID", "targetInstance", "abilityGameID", "amount",
        "hitType", "x", "y", "facing", "hitPoints", "maxHitPoints", "classResources", "stack", "absorbed", "overkill",
        "killerID", "killingAbilityGameID", "sourceIsFriendly", "unmitigatedAmount", "mitigated")


def post(url, data, headers):
    req = urllib.request.Request(url, data=data, headers={**headers, "User-Agent": "GHCLabs-wcl-robot"})
    with urllib.request.urlopen(req, timeout=120) as r:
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
        if res.get("errors") and not res.get("data"):
            raise RuntimeError("; ".join(x.get("message", "?") for x in res["errors"])[:300])
        return res["data"]
    raise RuntimeError("gave up after retries")


EVQ = """query($c:String,$f:[Int],$s:Float,$e:Float,$dt:EventDataType,$h:HostilityType,$t:Int,$src:Int,$r:Boolean){
  reportData { report(code:$c) { events(fightIDs:$f, startTime:$s, endTime:$e, dataType:$dt, hostilityType:$h,
     targetID:$t, sourceID:$src, includeResources:$r, limit:10000) { data nextPageTimestamp } } } }"""


def events(code, fight, dt, hostility="Friendlies", target=None, source=None, resources=False):
    out, start = [], fight["startTime"]
    while start is not None and start < fight["endTime"]:
        v = {"c": code, "f": [fight["id"]], "s": start, "e": fight["endTime"], "dt": dt, "h": hostility,
             "t": target, "src": source, "r": resources}
        ev = gql(EVQ, v)["reportData"]["report"]["events"]
        for e in ev["data"] or []:
            x = {k: e[k] for k in KEEP if k in e}
            x["t"] = round((e["timestamp"] - fight["startTime"]) / 1000, 2)
            out.append(x)
        start = ev.get("nextPageTimestamp")
    return out


def main():
    global TOK
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    TOK = post(f"https://{HOST}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials",
               {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"})["access_token"]
    out = {"kills": [], "errors": []}
    reports = {}
    for k in KILLS:
        code = k["code"]
        try:
            if code not in reports:
                reports[code] = gql("""query($c:String){ reportData { report(code:$c) { title startTime
                    fights { id name kill encounterID startTime endTime fightPercentage enemyNPCs { id gameID instanceCount } }
                    masterData { actors { id name type subType petOwner gameID } abilities { gameID name type } } } } }""",
                                    {"c": code})["reportData"]["report"]
            rep = reports[code]
            actors = rep["masterData"]["actors"]
            # fight "all" = every boss pull in the report (kills and wipes), e.g. a raid night in progress
            if str(k["fight"]) == "all":
                for x in rep["fights"]:
                    if x.get("encounterID") and x["id"] > int(k.get("after", 0)):   # after = skip pulls already read
                        KILLS.append({**k, "fight": x["id"], "boss": x["name"]})
                continue
            f = next(x for x in rep["fights"] if x["id"] == int(k["fight"]))
            me = next((a for a in actors if a["name"] == k["name"]), None) or next(
                a for a in actors if a["type"] == "Player" and a["name"].lower().startswith(k["name"].lower()))
            enemies = {n["id"] for n in f.get("enemyNPCs") or []}
            r = {"boss": k["boss"], "code": code, "fightID": f["id"], "name": me["name"], "duration": (f["endTime"] - f["startTime"]) / 1000,
                 "kill": f.get("kill"), "fightPercentage": f.get("fightPercentage"), "enemyNPCs": f.get("enemyNPCs"),
                 "actors": [a for a in actors if a["id"] in enemies or a["id"] == me["id"] or a["type"] == "Player"],
                 "abilities": None}
            jobs = {
                "enemyCasts": dict(dt="Casts", hostility="Enemies", resources=True),
                "enemyBuffs": dict(dt="Buffs", hostility="Enemies"),
                "myCasts": dict(dt="Casts", hostility="Friendlies", source=me["id"], resources=True),
                "myDamage": dict(dt="DamageDone", hostility="Friendlies", source=me["id"]),
                "myTaken": dict(dt="DamageTaken", hostility="Friendlies", target=me["id"], resources=True),
                "deaths": dict(dt="Deaths", hostility="Friendlies"),
            }
            used = set()
            for key, kw in jobs.items():
                r[key] = events(code, f, **kw)
                used |= {e.get("abilityGameID") for e in r[key]}
            r["abilities"] = [a for a in rep["masterData"]["abilities"] if a["gameID"] in used]
            out["kills"].append(r)
            print(f"{k['boss']} {k['name']}: " + ", ".join(f"{x} {len(r[x])}" for x in jobs), flush=True)
        except Exception as ex:
            out["errors"].append(f"{k}: {ex}")
            print("error", k, ex, flush=True)
    json.dump(out, open(OUT, "w"))


if __name__ == "__main__":
    main()
