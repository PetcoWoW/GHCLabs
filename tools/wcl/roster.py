"""Jay's characters and the raiders with them (Jay, Dec 22): recent reports for his characters, then for the newest
raid nights every player present with class/spec and per-boss parse (from the report's own rankings). Kept small.
Usage: python3 tools/wcl/roster.py OUT.json SEED_CODE "Petco|Aggrend" [NIGHTS]"""
import base64, json, os, sys, time, urllib.error, urllib.request

OUT, SEED = sys.argv[1], sys.argv[2].strip()
CHARS = [n.strip() for n in sys.argv[3].split("|") if n.strip()]
NIGHTS = int(sys.argv[4]) if len(sys.argv) > 4 else 3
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
        if res.get("errors") and not res.get("data"):
            raise RuntimeError("; ".join(x.get("message", "?") for x in res["errors"])[:300])
        return res["data"]
    raise RuntimeError("gave up after retries")


def slug(s):
    return (s or "").strip().lower().replace("'", "").replace(" ", "-")


def main():
    global TOK
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    TOK = post(f"https://{HOST}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials",
               {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"})["access_token"]
    out = {"seed": SEED, "chars": {}, "nights": [], "errors": []}

    # 1. find servers from the seed report
    seed = gql("""query($c:String){ reportData { report(code:$c) { title guild { name server { slug region { slug } } }
        masterData { actors(type:"Player") { name server } } } } }""", {"c": SEED})["reportData"]["report"]
    out["seedTitle"] = seed["title"]
    out["guild"] = seed.get("guild")
    servers = {a["name"]: a.get("server") for a in seed["masterData"]["actors"]}
    out["seedActors"] = seed["masterData"]["actors"][:40]
    gsrv = (seed.get("guild") or {}).get("server") or {}
    region = (gsrv.get("region") or {}).get("slug") or "us"

    # 2. each of Jay's characters: recent reports + rankings summary
    codes = []
    for name in CHARS:
        tries = [gsrv.get("slug"), servers.get(name)] + [v for v in set(servers.values()) if v != servers.get(name)]
        found = None
        for srv in [t for t in tries if t][:4]:
            for reg in [region, "us", "eu"]:
                try:
                    c = gql("""query($n:String,$s:String,$r:String){ characterData { character(name:$n, serverSlug:$s, serverRegion:$r) {
                        name classID level server { name slug } guilds { name }
                        recentReports(limit: 12) { data { code title startTime endTime zone { id name } } }
                        zoneRankings } } }""", {"n": name, "s": slug(srv), "r": reg})["characterData"]["character"]
                except Exception as ex:
                    out["errors"].append(f"{name}@{srv}/{reg}: {ex}")
                    c = None
                if c:
                    found = c
                    break
            if found:
                break
        if not found:  # not on the seed's servers: try every server in the region (Jay, Dec 23)
            try:
                regs = gql("""{ worldData { regions { slug servers(limit: 100) { data { slug } } } } }""")["worldData"]["regions"]
                allsrv = [(r["slug"], x["slug"]) for r in regs if r["slug"] in (region, "us") for x in r["servers"]["data"]]
                out["triedServers"] = [x for _, x in allsrv]
            except Exception as ex:
                out["errors"].append(f"regions: {ex}")
                allsrv = []
            for reg, srv in allsrv:
                if srv in [slug(t) for t in tries if t]:
                    continue
                try:
                    c = gql("""query($n:String,$s:String,$r:String){ characterData { character(name:$n, serverSlug:$s, serverRegion:$r) {
                        name classID level server { name slug } guilds { name }
                        recentReports(limit: 12) { data { code title startTime endTime zone { id name } } }
                        zoneRankings } } }""", {"n": name, "s": srv, "r": reg})["characterData"]["character"]
                except Exception as ex:
                    out["errors"].append(f"{name}@{srv}/{reg}: {ex}")
                    c = None
                if c:
                    found = c
                    break
        out["chars"][name] = found
        if found:
            for r in found["recentReports"]["data"]:
                codes.append(r)
        print(f"{name}: {'found' if found else 'NOT found'}", flush=True)

    # 2b. the guild's own reports (newest first)
    g = seed.get("guild") or {}
    if g:
        try:
            gr = gql("""query($g:String,$s:String,$r:String){ reportData { reports(guildName:$g, guildServerSlug:$s, guildServerRegion:$r, limit: 15) {
                data { code title startTime endTime zone { id name } owner { name } } } } }""",
                     {"g": g["name"], "s": gsrv.get("slug"), "r": region})["reportData"]["reports"]["data"]
            out["guildReports"] = gr
            codes += gr
        except Exception as ex:
            out["errors"].append(f"guild reports: {ex}")

    # 3. newest raid nights (any of Jay's characters present), everyone there with per-boss parse
    seen, raids = set(), []
    for r in sorted(codes, key=lambda r: -r["startTime"]):
        if r["code"] in seen:
            continue
        seen.add(r["code"])
        zn = ((r.get("zone") or {}).get("name") or "").lower()
        if zn and "dungeon" not in zn:
            raids.append(r)
    forced = [c.strip() for c in os.environ.get("NIGHTCODES", "").split(",") if c.strip()]
    if forced:
        raids = [{"code": c} for c in forced]
    for r in raids[:NIGHTS]:
        try:
            rep = gql("""query($c:String){ reportData { report(code:$c) { code title startTime endTime zone { name }
                owner { name } fights(killType: Encounters) { id encounterID name kill fightPercentage startTime endTime size }
                masterData { actors(type:"Player") { id name server subType } }
                rankings(compare: Parses) } } }""", {"c": r["code"]})["reportData"]["report"]
            out["nights"].append(rep)
            print(f"night {r['code']}: {rep['title']} ({len(rep['fights'])} boss pulls)", flush=True)
        except Exception as ex:
            out["errors"].append(f"night {r['code']}: {ex}")

    json.dump(out, open(OUT, "w"), indent=1)


if __name__ == "__main__":
    main()
