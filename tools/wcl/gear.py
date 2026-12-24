"""What our raiders wear (Dec 24, for Jay's loot simulation): for each report, the last boss kill's combatant info
(every player's gear with item ids and enchants). One small query per report; the newest record per player wins.
Usage: python3 tools/wcl/gear.py OUT.json CODE[,CODE...]"""
import base64, json, os, sys, time, urllib.error, urllib.request

OUT, CODES = sys.argv[1], [c.strip() for c in sys.argv[2].split(",") if c.strip()]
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
                time.sleep(120)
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
    out = {"players": {}, "reports": [], "errors": []}
    for code in CODES:
        try:
            rep = gql("""query($c:String){ reportData { report(code:$c) { title startTime zone { name }
                fights(killType: Kills) { id name endTime } } } }""", {"c": code})["reportData"]["report"]
            kills = [f for f in rep["fights"] if f.get("name")]
            if not kills:
                out["errors"].append(f"{code}: no kills")
                continue
            last = max(kills, key=lambda f: f["endTime"])
            pd = gql("""query($c:String,$f:[Int]){ reportData { report(code:$c) {
                playerDetails(fightIDs:$f, includeCombatantInfo:true) } } }""", {"c": code, "f": [last["id"]]})["reportData"]["report"]["playerDetails"]
            pd = pd.get("data", pd); pd = pd.get("playerDetails", pd)
            zone = (rep.get("zone") or {}).get("name")
            t = (rep["startTime"] + last["endTime"]) / 1000
            out["reports"].append({"code": code, "title": rep["title"], "zone": zone, "boss": last["name"], "t": t})
            for role, lst in pd.items():
                if not isinstance(lst, list):
                    continue
                for p in lst:
                    ci = p.get("combatantInfo") or {}
                    gear = [{"slot": g.get("slot"), "id": g.get("id"), "name": g.get("name"), "ench": g.get("permanentEnchant"),
                             "enchName": g.get("permanentEnchantName"), "ilvl": g.get("itemLevel")} for g in (ci.get("gear") or []) if g.get("id")]
                    if not gear:
                        continue
                    name = p.get("name")
                    had = out["players"].get(name)
                    if had and had["t"] >= t:
                        continue
                    out["players"][name] = {"class": p.get("type"), "spec": (p.get("specs") or [{}])[0].get("spec") if p.get("specs") else None,
                                            "role": role, "zone": zone, "report": code, "t": t, "gear": gear}
            print(f"{code} {zone} {rep['title']}: {len(out['players'])} players so far", flush=True)
        except Exception as ex:  # noqa: BLE001
            out["errors"].append(f"{code}: {ex}")
    json.dump(out, open(OUT, "w"), indent=1)
    print("Done.", out["errors"], flush=True)


if __name__ == "__main__":
    main()
