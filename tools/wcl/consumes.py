"""What consumables named raiders use (Jay, Dec 22): for each report, each named player's buffs (uptime) and casts
(potions, runes, food...) over that report's boss fights only. Two small table reads per player per report.
Usage: python3 tools/wcl/consumes.py OUT.json "CODE1,CODE2" "Name One|Name Two" """
import base64, json, os, sys, time, urllib.error, urllib.request

OUT = sys.argv[1]
CODES = [c.strip() for c in sys.argv[2].split(",") if c.strip()]
NAMES = [n.strip() for n in sys.argv[3].split("|") if n.strip()]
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


def main():
    global TOK
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    TOK = post(f"https://{HOST}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials",
               {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"})["access_token"]
    out = {"reports": [], "errors": []}
    for code in CODES:
        rep = gql("""query($c:String){ reportData { report(code:$c) { title startTime
            fights(killType: Encounters) { id name kill startTime endTime size }
            masterData { actors(type:"Player") { id name subType } } } } }""", {"c": code})["reportData"]["report"]
        fights = [f["id"] for f in rep["fights"]]
        r = {"code": code, "title": rep["title"], "startTime": rep["startTime"], "fights": rep["fights"], "players": {}}
        ids = {a["name"]: a for a in rep["masterData"]["actors"]}
        for name in NAMES:
            a = ids.get(name)
            if not a or not fights:
                continue
            try:
                t = gql("""query($c:String,$s:Int,$f:[Int]){ reportData { report(code:$c) {
                    buffs: table(dataType: Buffs, sourceID: $s, fightIDs: $f)
                    casts: table(dataType: Casts, sourceID: $s, fightIDs: $f) } } }""",
                        {"c": code, "s": a["id"], "f": fights})["reportData"]["report"]
                r["players"][name] = {"class": a["subType"], "buffs": t["buffs"], "casts": t["casts"]}
                print(f"{code} {name}: ok", flush=True)
            except Exception as ex:
                out["errors"].append(f"{code} {name}: {ex}")
        out["reports"].append(r)
    json.dump(out, open(OUT, "w"))


if __name__ == "__main__":
    main()
