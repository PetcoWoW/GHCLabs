"""Button by button (Jay, Dec 12): one hunter's casts on each boss kill of a report, next to the top Marksmanship
hunters on the same bosses: what they pressed in order (cast events), how often (casts table) and what they kept up
(buffs and debuffs uptime). Public logs only; the result is kept as a private run download.
Usage: python3 tools/wcl/casts.py OUT.json REPORT_CODE PLAYER_NAME [TOP_N] [SPEC] [EVENTS_N]"""
import base64, json, os, sys, time, urllib.error, urllib.request

OUT, CODE, PLAYER = sys.argv[1], sys.argv[2].strip(), sys.argv[3].strip()
TOP_N = int(sys.argv[4]) if len(sys.argv) > 4 and sys.argv[4].strip() else 15
SPEC = sys.argv[5].strip() if len(sys.argv) > 5 and sys.argv[5].strip() else "Marksmanship"
EVENTS_N = int(sys.argv[6]) if len(sys.argv) > 6 and sys.argv[6].strip() else 3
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
    if r["limitPerHour"] - r["pointsSpentThisHour"] < 40:
        print(f"  budget low: waiting {r['pointsResetIn']}s", flush=True)
        time.sleep(int(r["pointsResetIn"]) + 10)
    return r


REPORTS = {}


def report(code):
    """Fights, players and ability names of a report (cached)."""
    if code not in REPORTS:
        r = gql("""query($c:String){ reportData { report(code:$c) {
            fights { id encounterID name kill startTime endTime }
            masterData { actors(type:"Player") { id name } abilities { gameID name } } } } }""", {"c": code})
        rep = r["reportData"]["report"]
        REPORTS[code] = {"fights": {f["id"]: f for f in rep["fights"]},
                         "players": {a["name"]: a["id"] for a in rep["masterData"]["actors"]},
                         "abilities": {a["gameID"]: a["name"] for a in rep["masterData"]["abilities"]}}
    return REPORTS[code]


def find(players, name):
    if name in players:
        return players[name]
    first = name.split()[0].lower()
    for n, i in players.items():
        if n.lower().startswith(first):
            return i
    return None


def read(code, fid, name, with_events):
    """Everything one hunter did on one fight."""
    rep = report(code)
    f = rep["fights"].get(fid)
    sid = find(rep["players"], name)
    if not f or sid is None:
        return {"error": f"not found: {name} in {code}#{fid}"}
    v = {"c": code, "f": [fid], "s": sid}
    one = {"code": code, "fightID": fid, "name": name, "duration": f["endTime"] - f["startTime"], "encounter": f["name"]}
    t = gql("""query($c:String,$f:[Int],$s:Int){ reportData { report(code:$c) {
        casts: table(dataType:Casts, fightIDs:$f, sourceID:$s)
        buffs: table(dataType:Buffs, fightIDs:$f, sourceID:$s)
        debuffs: table(dataType:Debuffs, fightIDs:$f, sourceID:$s, hostilityType:Enemies)
        damage: table(dataType:DamageDone, fightIDs:$f, sourceID:$s, viewBy:Ability)
        pd: playerDetails(fightIDs:$f, includeCombatantInfo:true) } } }""", v)["reportData"]["report"]
    pdd = t["pd"].get("data", t["pd"]) if isinstance(t["pd"], dict) else {}
    pdd = pdd.get("playerDetails", pdd)
    me = next((p for lst in pdd.values() if isinstance(lst, list) for p in lst if p.get("id") == sid), None)
    if me:
        ci = me.get("combatantInfo") or {}
        one["kit"] = {"specs": me.get("specs"), "stats": ci.get("stats"), "talentTree": ci.get("talentTree"),
                      "talents": ci.get("talents"), "gear": ci.get("gear")}
    for k in ("casts", "buffs", "debuffs", "damage"):
        tt = t[k].get("data", t[k]) if isinstance(t[k], dict) else t[k]
        one[k] = tt
    if with_events:
        ev, start = [], f["startTime"]
        while start is not None and len(ev) < 3000:
            r = gql("""query($c:String,$f:[Int],$s:Int,$st:Float,$en:Float){ reportData { report(code:$c) {
                events(dataType:Casts, fightIDs:$f, sourceID:$s, startTime:$st, endTime:$en, limit:10000, includeResources:true) {
                    data nextPageTimestamp } } } }""", {**v, "st": start, "en": f["endTime"]})["reportData"]["report"]["events"]
            for e in r["data"]:
                ev.append({"t": e["timestamp"] - f["startTime"], "type": e.get("type"),
                           "ability": rep["abilities"].get(e.get("abilityGameID"), e.get("abilityGameID")),
                           "mana": next(([c.get("amount"), c.get("max")] for c in e.get("classResources") or []
                                         if c.get("type") == 0), None)})
            start = r.get("nextPageTimestamp")
        one["events"] = ev
    return one


def main():
    global TOK
    if not (CID and SECRET):
        sys.exit("No keys.")
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    TOK = post(f"https://{HOST}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials",
               {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"})["access_token"]
    out = {"player": PLAYER, "code": CODE, "spec": SPEC, "mine": [], "top": [], "errors": []}
    rep = report(CODE)
    kills = [f for f in rep["fights"].values() if f["kill"] and f["encounterID"]]
    print(f"{PLAYER} in {CODE}: {len(kills)} kills", flush=True)
    for f in kills:
        budget()
        try:
            out["mine"].append(read(CODE, f["id"], PLAYER, True))
        except Exception as ex:  # noqa: BLE001
            out["errors"].append(f"mine {f['name']}: {ex}")
        try:
            rk = gql("""query($e:Int,$s:String){ worldData { encounter(id:$e) {
                characterRankings(className:"Hunter", specName:$s, metric:dps) } } }""",
                     {"e": f["encounterID"], "s": SPEC})["worldData"]["encounter"]["characterRankings"]["rankings"][:TOP_N]
        except Exception as ex:  # noqa: BLE001
            out["errors"].append(f"rankings {f['name']}: {ex}")
            continue
        for i, r in enumerate(rk, 1):
            if i % 5 == 1:
                budget()
            try:
                one = read(r["report"]["code"], r["report"]["fightID"], r["name"], i <= EVENTS_N)
                one.update({"boss": f["name"], "pos": i, "dps": r.get("amount"), "guild": (r.get("guild") or {}).get("name")})
                out["top"].append(one)
            except Exception as ex:  # noqa: BLE001
                out["errors"].append(f"top {f['name']} #{i} {r.get('name')}: {ex}")
        print(f"  {f['name']}: mine + {len(rk)} top {SPEC}", flush=True)
        json.dump(out, open(OUT, "w"))
    out["rate"] = gql("{ rateLimitData { limitPerHour pointsSpentThisHour } }")["rateLimitData"]
    json.dump(out, open(OUT, "w"))
    print("Done.", len(out["errors"]), "errors", out["errors"][:10], out["rate"], flush=True)


if __name__ == "__main__":
    main()
