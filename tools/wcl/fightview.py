"""Full picture of a few boss fights (Jay, Dec 22): enemy casts, enemy buffs/debuffs, one player's debuffs and damage
taken, every death, the whole group's damage events (who hit which enemy when), and positions (x,y) from the
player's and the enemies' events. Pages through each event stream.
Usage: python3 tools/wcl/fightview.py OUT.json CODE "17,55" "Player Name" """
import base64, json, os, sys, time, urllib.error, urllib.request

OUT, CODE = sys.argv[1], sys.argv[2].strip()
FIGHTS = [int(x) for x in sys.argv[3].split(",") if x.strip()]
NAME = sys.argv[4].strip()
HOST = "forever"
CID, SECRET = os.environ.get("WCL_CLIENT_ID", ""), os.environ.get("WCL_CLIENT_SECRET", "")
TOK = None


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


def events(fight, dt, hostility="Friendlies", target=None, source=None, resources=False):
    out, start = [], fight["startTime"]
    while start is not None and start < fight["endTime"]:
        v = {"c": CODE, "f": [fight["id"]], "s": start, "e": fight["endTime"], "dt": dt, "h": hostility,
             "t": target, "src": source, "r": resources}
        ev = gql(EVQ, v)["reportData"]["report"]["events"]
        out += ev["data"] or []
        start = ev.get("nextPageTimestamp")
    return out


def main():
    global TOK
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    TOK = post(f"https://{HOST}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials",
               {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"})["access_token"]
    rep = gql("""query($c:String){ reportData { report(code:$c) { title startTime
        fights { id name kill startTime endTime enemyNPCs { id gameID } }
        masterData { actors { id name type subType petOwner gameID } abilities { gameID name type } } } } }""",
              {"c": CODE})["reportData"]["report"]
    actors = rep["masterData"]["actors"]
    me = next(a for a in actors if a["name"] == NAME)
    out = {"code": CODE, "title": rep["title"], "actors": actors, "abilities": rep["masterData"]["abilities"],
           "me": me, "fights": {}, "errors": []}
    for fid in FIGHTS:
        f = next(x for x in rep["fights"] if x["id"] == fid)
        r = {"fight": f}
        jobs = {
            "enemyCasts": dict(dt="Casts", hostility="Enemies", resources=True),
            "enemyBuffs": dict(dt="Buffs", hostility="Enemies"),
            "enemyDebuffs": dict(dt="Debuffs", hostility="Enemies"),
            "myDebuffs": dict(dt="Debuffs", hostility="Friendlies", target=me["id"]),
            "myTaken": dict(dt="DamageTaken", hostility="Friendlies", target=me["id"], resources=True),
            "myCasts": dict(dt="Casts", hostility="Friendlies", source=me["id"], resources=True),
            "groupDamage": dict(dt="DamageDone", hostility="Friendlies"),
            "deaths": dict(dt="Deaths", hostility="Friendlies"),
            "friendlyDebuffs": dict(dt="Debuffs", hostility="Friendlies"),
            "enemyDamage": dict(dt="DamageDone", hostility="Enemies"),
        }
        only = [x for x in os.environ.get("ONLY", "").split(",") if x]
        if only:
            jobs = {k: v for k, v in jobs.items() if k in only}
        for k, kw in jobs.items():
            try:
                r[k] = events(f, **kw)
                print(f"fight {fid} {f['name']}: {k} {len(r[k])}", flush=True)
            except Exception as ex:
                out["errors"].append(f"{fid} {k}: {ex}")
        out["fights"][str(fid)] = r
    json.dump(out, open(OUT, "w"))


if __name__ == "__main__":
    main()
