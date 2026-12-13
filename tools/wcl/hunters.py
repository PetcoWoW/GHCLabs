"""Top hunters study (Jay, Dec 12): for every Barrow Deeps and Hyjal Summit boss on Forever's Warcraft Logs, the top
100 hunter DPS parses, and for each one the damage done broken down by ability, so we can see who weaves (melee
damage: Melee, Raptor Strike, Mongoose Bite, Wing Clip...) and who stays at range, by spec.

Run by .github/workflows/wcl-hunters.yml. Public logs only; the result is kept as a private run download.
Warcraft Logs gives this key ~1000 points an hour, so the robot watches its budget and waits for the next hour when
it runs low. It saves as it goes, so a run cut short still has everything read so far.
Usage: python3 tools/wcl/hunters.py OUT.json [PER_BOSS]"""
import base64, json, os, sys, time, urllib.error, urllib.request

OUT = sys.argv[1] if len(sys.argv) > 1 else "hunters.json"
PER_BOSS = int(sys.argv[2]) if len(sys.argv) > 2 and sys.argv[2].strip() else 100
HOST = "forever"
NOPETS = 'source.type != "Pet"'
CID, SECRET = os.environ.get("WCL_CLIENT_ID", ""), os.environ.get("WCL_CLIENT_SECRET", "")


def post(url, data, headers):
    req = urllib.request.Request(url, data=data, headers={**headers, "User-Agent": "GHCLabs-wcl-robot"})
    with urllib.request.urlopen(req, timeout=90) as r:
        return json.loads(r.read().decode())


def token():
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    return post(f"https://{HOST}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials",
                {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"})["access_token"]


TOK = None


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
    """Wait for the next hour when this hour's points are nearly spent."""
    r = gql("{ rateLimitData { limitPerHour pointsSpentThisHour pointsResetIn } }")["rateLimitData"]
    left = r["limitPerHour"] - r["pointsSpentThisHour"]
    if left < 40:
        wait = int(r["pointsResetIn"]) + 10
        print(f"  budget low ({left:.0f} points left): waiting {wait}s for the next hour", flush=True)
        time.sleep(wait)
    return r


def main():
    global TOK
    if not (CID and SECRET):
        sys.exit("No keys: WCL_CLIENT_ID and WCL_CLIENT_SECRET repository secrets are missing.")
    TOK = token()
    out = {"bosses": [], "hunters": [], "fights": {}, "errors": [], "perBoss": PER_BOSS}

    def save():
        json.dump(out, open(OUT, "w"))

    # 1. the raids and their bosses
    d = gql("{ worldData { expansions { name zones { id name frozen encounters { id name } } } } }")
    zones = {}
    for e in d["worldData"]["expansions"]:
        for z in e["zones"]:
            n = z["name"].lower()
            if ("barrow" in n or "hyjal" in n) and "complete" not in n and z["encounters"]:
                zones.setdefault(z["id"], z)
    print("Raids:", [(z["id"], z["name"], len(z["encounters"])) for z in zones.values()], flush=True)

    # 2. top hunter parses per boss
    for z in zones.values():
        for enc in z["encounters"]:
            got, page = [], 1
            while len(got) < PER_BOSS and page <= 5:
                try:
                    r = gql("""query($e:Int,$p:Int){ worldData { encounter(id:$e) {
                        characterRankings(className:"Hunter", metric:dps, page:$p) } } }""", {"e": enc["id"], "p": page})
                except Exception as ex:  # noqa: BLE001
                    out["errors"].append(f"rankings {enc['name']} p{page}: {ex}")
                    break
                cr = r["worldData"]["encounter"]["characterRankings"] or {}
                got += cr.get("rankings", [])
                if not cr.get("hasMorePages"):
                    break
                page += 1
            got = got[:PER_BOSS]
            out["bosses"].append({"zone": z["name"], "zoneID": z["id"], "encounter": enc["name"], "encounterID": enc["id"],
                                  "count": len(got)})
            for i, rk in enumerate(got, 1):
                rep = rk.get("report") or {}
                out["hunters"].append({
                    "zone": z["name"], "encounter": enc["name"], "pos": i, "name": rk.get("name"),
                    "server": (rk.get("server") or {}).get("name"), "region": (rk.get("server") or {}).get("region"),
                    "guild": (rk.get("guild") or {}).get("name"), "spec": rk.get("spec"), "dps": rk.get("amount"),
                    "duration": rk.get("duration"), "code": rep.get("code"), "fightID": rep.get("fightID"),
                    "startTime": rk.get("startTime"), "size": rk.get("size")})
            print(f"{z['name']} / {enc['name']}: {len(got)} hunters", flush=True)
            save()

    # 3. each fight's damage done, by player and ability (one read covers every hunter in that fight)
    todo = list(dict.fromkeys((h["code"], h["fightID"]) for h in out["hunters"] if h["code"] and h["fightID"]))
    print(f"Reading {len(todo)} fights", flush=True)
    for n, (code, fid) in enumerate(todo, 1):
        if n % 20 == 1:
            r = budget()
            print(f"  {n}/{len(todo)}  points spent this hour: {r['pointsSpentThisHour']:.0f}/{r['limitPerHour']}", flush=True)
        # pets' damage is merged into their hunter's (their auto attack is also called "Melee"), so pets are
        # filtered out: what's left is the hunter's own damage
        q = """query($c:String,$f:[Int],$x:String){ reportData { report(code:$c) {
                table(dataType:DamageDone, fightIDs:$f, filterExpression:$x) } } }"""
        try:
            t = gql(q, {"c": code, "f": [fid], "x": NOPETS})["reportData"]["report"]["table"]
        except Exception as ex:  # noqa: BLE001
            out["errors"].append(f"table {code}#{fid}: {ex}")
            continue
        t = t.get("data", t)
        if n <= 4:  # check: the same fight with pets left in, melee side by side
            try:
                u = gql(q, {"c": code, "f": [fid], "x": ""})["reportData"]["report"]["table"]
                u = u.get("data", u)
                def melee(tt):
                    return {e["name"]: sum(a.get("total") or 0 for a in e.get("abilities", []) if a.get("guid") == 1)
                            for e in tt.get("entries", []) if e.get("type") == "Hunter"}
                def claw(tt):
                    return {e["name"]: [a.get("name") for a in e.get("abilities", []) if a.get("name") in ("Claw", "Bite")]
                            for e in tt.get("entries", []) if e.get("type") == "Hunter"}
                print(f"  check {code}#{fid}: melee no pets {melee(t)} | with pets {melee(u)} | pet moves left {claw(t)}", flush=True)
            except Exception as ex:  # noqa: BLE001
                print("  check failed:", ex, flush=True)
        hunters = []
        for e in t.get("entries", []):
            if e.get("type") == "Hunter":
                hunters.append({"name": e.get("name"), "icon": e.get("icon"), "total": e.get("total"),
                                "activeTime": e.get("activeTime"), "itemLevel": e.get("itemLevel"),
                                "abilities": [{"guid": a.get("guid"), "name": a.get("name"), "total": a.get("total"),
                                               "type": a.get("type")} for a in e.get("abilities", [])],
                                "pets": [{"name": p.get("name"), "total": p.get("total")} for p in e.get("pets", []) or []],
                                "talents": e.get("talents"), "gear": [{"id": g.get("id"), "slot": g.get("slot"),
                                                                       "name": g.get("name")} for g in e.get("gear", []) or []]})
        out["fights"][f"{code}#{fid}"] = {"totalTime": t.get("totalTime"), "hunters": hunters}
        if n % 10 == 0:
            save()
    # our own night(s), read the same way, to compare against (report codes in MINE, comma separated)
    out["mine"] = []
    for code in [c.strip() for c in os.environ.get("MINE", "").split(",") if c.strip()]:
        try:
            fs = gql("""query($c:String){ reportData { report(code:$c) { fights(killType:Kills) { id name } } } }""",
                     {"c": code})["reportData"]["report"]["fights"]
        except Exception as ex:  # noqa: BLE001
            out["errors"].append(f"mine {code}: {ex}")
            continue
        for f in fs:
            try:
                t = gql("""query($c:String,$f:[Int],$x:String){ reportData { report(code:$c) {
                    table(dataType:DamageDone, fightIDs:$f, filterExpression:$x) } } }""",
                        {"c": code, "f": [f["id"]], "x": NOPETS})["reportData"]["report"]["table"]
            except Exception as ex:  # noqa: BLE001
                out["errors"].append(f"mine {code}#{f['id']}: {ex}")
                continue
            t = t.get("data", t)
            for e in t.get("entries", []):
                if e.get("type") == "Hunter":
                    out["mine"].append({"code": code, "fightID": f["id"], "encounter": f["name"], "name": e.get("name"),
                                        "icon": e.get("icon"), "total": e.get("total"), "totalTime": t.get("totalTime"),
                                        "activeTime": e.get("activeTime"), "itemLevel": e.get("itemLevel"),
                                        "abilities": [{"name": a.get("name"), "total": a.get("total")} for a in e.get("abilities", [])]})
        print(f"Our report {code}: {len(fs)} kills read", flush=True)
    out["rate"] = gql("{ rateLimitData { limitPerHour pointsSpentThisHour } }")["rateLimitData"]
    save()
    print(f"Done: {len(out['hunters'])} parses, {len(out['fights'])} fights read, {len(out['errors'])} errors", flush=True)
    for e in out["errors"][:15]:
        print("  ", e)


if __name__ == "__main__":
    main()
