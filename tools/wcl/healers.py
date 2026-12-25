"""Healers, kill by kill (Jay, Dec 24: "look up the performance for the healers... tell me if that changes your mind"):
for every boss kill in the given reports, each healer's effective healing, healing per second while active, overheal,
active time, share of the raid's healing, dispels, deaths, and Warcraft Logs' own HPS percentile for that kill (how they
compare with every Forever healer of their spec on that boss). Public logs only; private run download.
Usage: python3 tools/wcl/healers.py OUT.json "CODE1,CODE2" ["Name One|Name Two"]  (no names: every healer)"""
import base64, json, os, sys, time, urllib.error, urllib.request

OUT, CODES = sys.argv[1], [c.strip() for c in sys.argv[2].split(",") if c.strip()]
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


HEAL_SPECS = {"Restoration", "Holy", "Discipline"}


def table(code, fid, kind):
    t = gql("""query($c:String,$f:[Int]){ reportData { report(code:$c) {
        table(dataType:%s, fightIDs:$f) } } }""" % kind, {"c": code, "f": [fid]})["reportData"]["report"]["table"]
    return (t or {}).get("data") or {}


def main():
    global TOK
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    TOK = post(f"https://{HOST}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials",
               {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"})["access_token"]
    out = {"reports": [], "kills": [], "errors": []}
    for code in CODES:
        try:
            rep = gql("""query($c:String){ reportData { report(code:$c) { title startTime zone { name }
                fights(killType: Kills) { id name encounterID startTime endTime }
                rankings(playerMetric: hps) } } }""", {"c": code})["reportData"]["report"]
        except Exception as e:
            out["errors"].append(f"{code}: {e}")
            continue
        out["reports"].append({"code": code, "title": rep["title"], "start": rep["startTime"] / 1000,
                               "zone": (rep.get("zone") or {}).get("name")})
        ranks = {}
        for f in ((rep.get("rankings") or {}).get("data") or []):
            for ch in (((f.get("roles") or {}).get("healers") or {}).get("characters") or []):
                ranks[(f.get("fightID"), ch.get("name"))] = {"rank": ch.get("rankPercent"), "bracket": ch.get("bracketPercent"),
                                                             "spec": ch.get("spec"), "hps": ch.get("amount")}
        for f in rep["fights"]:
            if not f.get("encounterID"):
                continue
            secs = (f["endTime"] - f["startTime"]) / 1000
            try:
                heal = table(code, f["id"], "Healing")
                deaths = table(code, f["id"], "Deaths")
                disp = table(code, f["id"], "Dispels")
            except Exception as e:
                out["errors"].append(f"{code} {f['name']}: {e}")
                continue
            entries = heal.get("entries") or []
            total = sum(e.get("total", 0) for e in entries if e.get("type") not in ("Pet", "NPC"))
            dead = {}
            for d in (deaths.get("entries") or []):
                dead[d.get("name")] = dead.get(d.get("name"), 0) + 1
            dsp = {}
            CLASSES = {"Priest", "Druid", "Shaman", "Paladin", "Mage", "Warlock", "Warrior", "Rogue", "Hunter"}
            def walk(x):
                if isinstance(x, dict):
                    if x.get("type") in CLASSES and x.get("name") and isinstance(x.get("total"), (int, float)):
                        dsp[x["name"]] = dsp.get(x["name"], 0) + x["total"]
                        return
                    for v in x.values():
                        walk(v)
                elif isinstance(x, list):
                    for v in x:
                        walk(v)
            walk(disp)
            healers = []
            for e in entries:
                n = e.get("name")
                spec = e.get("icon", "").split("-")[-1] if e.get("icon") else ""
                rk = ranks.get((f["id"], n))
                if not ((rk and rk.get("spec")) or spec in HEAL_SPECS):
                    continue
                if NAMES and n not in NAMES:
                    continue
                act = (e.get("activeTime") or 0) / 1000
                eff, over = e.get("total", 0), e.get("overheal", 0)
                healers.append({"name": n, "class": e.get("type"), "spec": (rk or {}).get("spec") or spec,
                                "healing": eff, "overheal": round(over / max(1, eff + over), 3),
                                "hps": round(eff / max(1, secs)), "hpsActive": round(eff / max(1, act)),
                                "active": round(act / max(1, secs), 3), "share": round(eff / max(1, total), 3),
                                "rank": (rk or {}).get("rank"), "bracket": (rk or {}).get("bracket"),
                                "deaths": dead.get(n, 0), "dispels": dsp.get(n, 0)})
            out["kills"].append({"code": code, "date": time.strftime("%Y-%m-%d", time.gmtime((rep["startTime"] + f["startTime"]) / 1000 - 8 * 3600)),
                                 "zone": (rep.get("zone") or {}).get("name"), "boss": f["name"], "seconds": round(secs),
                                 "raidHealing": total, "healers": healers})
            print(code, f["name"], len(healers), "healers", flush=True)
    json.dump(out, open(OUT, "w"), indent=1)
    print("kills:", len(out["kills"]), "errors:", len(out["errors"]))


if __name__ == "__main__":
    main()
