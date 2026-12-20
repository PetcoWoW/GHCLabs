"""One boss inside ranked dungeon runs (Jay, Dec 19): Warcraft Logs ranks Forever dungeons as whole runs (e.g. Dire Maul -
North), not single bosses. This takes a class's ranked runs of one dungeon, opens each report and pulls out the fights
whose name holds BOSS (e.g. King Gordok): who was there, how long it took, and for the class's player the casts,
damage by ability and buffs. Public logs only; private run download.
Usage: python3 tools/wcl/dungeonboss.py OUT.json DUNGEON_ENCOUNTER_ID CLASS BOSS [RUNS]"""
import base64, json, os, sys, time, urllib.error, urllib.request

OUT, ENC, CLASS, BOSS = sys.argv[1], int(sys.argv[2]), sys.argv[3].strip(), sys.argv[4].strip().lower()
RUNS = int(sys.argv[5]) if len(sys.argv) > 5 and sys.argv[5].strip() else 40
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


def budget(need=200):
    """Wait for the next hour when this hour's points are nearly spent."""
    try:
        r = gql("{ rateLimitData { limitPerHour pointsSpentThisHour pointsResetIn } }", tries=1)["rateLimitData"]
    except Exception:  # noqa: BLE001
        print("  rate limited: waiting 10 minutes", flush=True)
        time.sleep(600)
        return
    print(f"  points this hour: {r['pointsSpentThisHour']:.0f}/{r['limitPerHour']}", flush=True)
    if r["limitPerHour"] - r["pointsSpentThisHour"] < need:
        print(f"  waiting {r['pointsResetIn']}s for the next hour", flush=True)
        time.sleep(int(r["pointsResetIn"]) + 15)


def main():
    global TOK
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    TOK = post(f"https://{HOST}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials",
               {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"})["access_token"]
    out = {"encounter": ENC, "class": CLASS, "boss": BOSS, "runs": [], "errors": []}
    budget()
    ranks, page = [], 1
    while len(ranks) < RUNS and page <= 5:
        cr = gql("""query($e:Int,$p:Int){ worldData { encounter(id:$e) { name
            characterRankings(className:"%s", page:$p) } } }""" % CLASS, {"e": ENC, "p": page})["worldData"]["encounter"]
        lst = (cr.get("characterRankings") or {}).get("rankings") or []
        if page == 1:
            print("dungeon:", cr.get("name"), "| first ranking keys:", sorted(lst[0].keys()) if lst else None, flush=True)
        ranks += lst
        if not (cr.get("characterRankings") or {}).get("hasMorePages"):
            break
        page += 1
    ranks = ranks[:RUNS]
    print(f"{len(ranks)} ranked {CLASS} runs", flush=True)
    if not ranks:
        # dungeons may be unranked: scan the newest reports of the Dungeons zone (3000) for the boss instead
        zone = int(os.environ.get("ZONE", "3000"))
        page, scanned = 1, 0
        while len(ranks) < RUNS and page <= int(os.environ.get("PAGES", "10")):
            try:
                budget()
                rr = gql("""query($z:Int,$p:Int){ reportData { reports(zoneID:$z, limit:50, page:$p) { has_more_pages data {
                    code title startTime fights { id name friendlyPlayers } } } } }""", {"z": zone, "p": page})["reportData"]["reports"]
                for rep in rr["data"]:
                    if any(BOSS in (f.get("name") or "").lower() for f in rep.get("fights") or []):
                        rep["masterData"] = gql("""query($c:String){ reportData { report(code:$c) {
                            masterData { actors(type:"Player") { id name subType } } } } }""", {"c": rep["code"]})["reportData"]["report"]["masterData"]
            except Exception as ex:  # noqa: BLE001
                out["errors"].append(f"scan page {page}: {ex}")
                print(f"  page {page} failed ({ex}); reading what was found", flush=True)
                break
            for rep in rr["data"]:
                scanned += 1
                acts = {a["id"]: a for a in (rep.get("masterData") or {}).get("actors") or []}
                for f in rep.get("fights") or []:
                    if BOSS in (f.get("name") or "").lower():
                        cls = [acts[p] for p in (f.get("friendlyPlayers") or []) if p in acts and acts[p]["subType"] == CLASS]
                        if cls:
                            ranks.append({"name": cls[0]["name"], "report": {"code": rep["code"]}, "startTime": rep.get("startTime")})
                            break
            print(f"  page {page}: {scanned} reports scanned, {len(ranks)} with a {CLASS} at {BOSS}", flush=True)
            if not rr.get("has_more_pages"):
                break
            page += 1
        ranks = ranks[:RUNS]
    seen = set()
    for i, r in enumerate(ranks, 1):
        code = (r.get("report") or {}).get("code")
        if not code or code in seen:
            continue
        seen.add(code)
        budget(60)
        try:
            rep = gql("""query($c:String){ reportData { report(code:$c) { title startTime
                fights { id name kill startTime endTime friendlyPlayers encounterID }
                masterData { actors(type:"Player") { id name subType } abilities { gameID name } } } } }""", {"c": code})["reportData"]["report"]
        except Exception as ex:  # noqa: BLE001
            out["errors"].append(f"{code}: {ex}")
            continue
        actors = {a["id"]: a for a in rep["masterData"]["actors"]}
        abil = {a["gameID"]: a["name"] for a in rep["masterData"]["abilities"]}
        me = next((a for a in actors.values() if a["name"] == r.get("name")), None)
        if me is None:
            first = (r.get("name") or "").split()[0].lower()
            me = next((a for a in actors.values() if a["name"].lower().startswith(first) and a["subType"] == CLASS), None)
        boss = [f for f in rep["fights"] if BOSS in (f.get("name") or "").lower()]
        run = {"rank": i, "name": r.get("name"), "amount": r.get("amount"), "duration": r.get("duration"),
               "startTime": r.get("startTime"), "code": code, "title": rep.get("title"), "fights": []}
        for f in boss:
            party = [f"{actors[p]['name']}|{actors[p]['subType']}" for p in (f.get("friendlyPlayers") or []) if p in actors]
            one = {"id": f["id"], "name": f["name"], "kill": f.get("kill"), "seconds": (f["endTime"] - f["startTime"]) / 1000, "party": party}
            if me and me["id"] in (f.get("friendlyPlayers") or []):
                try:
                    v = {"c": code, "f": [f["id"]], "s": me["id"]}
                    t = gql("""query($c:String,$f:[Int],$s:Int){ reportData { report(code:$c) {
                        casts: table(dataType:Casts, fightIDs:$f, sourceID:$s)
                        damage: table(dataType:DamageDone, fightIDs:$f, sourceID:$s, viewBy:Ability)
                        buffs: table(dataType:Buffs, fightIDs:$f, sourceID:$s)
                        taken: table(dataType:DamageTaken, fightIDs:$f, sourceID:$s, viewBy:Ability) } } }""", v)["reportData"]["report"]
                    for k in ("casts", "damage", "taken"):
                        tt = t[k].get("data", t[k])
                        one[k] = [{"name": e["name"], "total": e.get("total")} for e in tt.get("entries", [])]
                    tb = t["buffs"].get("data", t["buffs"])
                    one["buffs"] = [{"name": a["name"], "uptime": a.get("totalUptime"), "uses": a.get("totalUses")} for a in tb.get("auras", [])]
                    ev = gql("""query($c:String,$f:[Int],$s:Int,$st:Float,$en:Float){ reportData { report(code:$c) {
                        events(dataType:Casts, fightIDs:$f, sourceID:$s, startTime:$st, endTime:$en, limit:2000) { data } } } }""",
                             {**v, "st": f["startTime"], "en": f["endTime"]})["reportData"]["report"]["events"]["data"]
                    one["order"] = [[round((e["timestamp"] - f["startTime"]) / 1000, 1), abil.get(e.get("abilityGameID"), e.get("abilityGameID"))]
                                    for e in ev if e.get("type") == "cast"]
                except Exception as ex:  # noqa: BLE001
                    out["errors"].append(f"{code}#{f['id']}: {ex}")
            run["fights"].append(one)
        out["runs"].append(run)
        print(f"#{i} {r.get('name')}: {len(boss)} {BOSS} fights", flush=True)
        json.dump(out, open(OUT, "w"))
    json.dump(out, open(OUT, "w"))
    print("Done.", len(out["runs"]), "reports,", out["errors"][:5], flush=True)


if __name__ == "__main__":
    main()
