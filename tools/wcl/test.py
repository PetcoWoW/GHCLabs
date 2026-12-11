"""The Warcraft Logs test robot (run by .github/workflows/wcl.yml): reach the v2 API with the client-credentials
flow, list which raids each Warcraft Logs site knows (looking for Forever's), and pull one real guild's raid night
with every player's parse percentile from public logs of an old raid. Writes what it found to a JSON file.
Only public data; the keys come from repository secrets and are never printed."""
import base64, json, os, sys, urllib.request, urllib.error

OUT = sys.argv[1] if len(sys.argv) > 1 else "sample.json"
CID, SECRET = os.environ.get("WCL_CLIENT_ID", ""), os.environ.get("WCL_CLIENT_SECRET", "")
SITES = ["www", "classic", "fresh", "vanilla", "sod", "forever"]
OLD_RAIDS = ["Onyxia", "Molten Core"]
FOREVER = ["forever", "barrow", "hyjal"]


def post(url, data, headers):
    req = urllib.request.Request(url, data=data, headers=headers)
    with urllib.request.urlopen(req, timeout=40) as r:
        return json.loads(r.read().decode())


def token(site):
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    def ask(host):
        return post(f"https://{host}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials",
                    {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"})["access_token"]
    try:
        return ask(site)
    except urllib.error.HTTPError as e:
        # (Update 2) a newer site (Forever) may not hand out its own keys: the main site's key, asked of its API
        if e.code != 404 or site == "www":
            raise
        print(f"{site}: no key of its own (404), trying the main site's key")
        return ask("www")


def gql(site, tok, query, variables=None):
    body = json.dumps({"query": query, "variables": variables or {}}).encode()
    res = post(f"https://{site}.warcraftlogs.com/api/v2/client", body,
               {"Authorization": "Bearer " + tok, "Content-Type": "application/json"})
    if res.get("errors"):
        raise RuntimeError("; ".join(e.get("message", "?") for e in res["errors"])[:300])
    return res["data"]


def main():
    found = {"sites": {}, "forever": [], "night": None}
    if not (CID and SECRET):
        print("No keys yet: add WCL_CLIENT_ID and WCL_CLIENT_SECRET as repository secrets, then run this again.")
        found["error"] = "no keys"
        json.dump(found, open(OUT, "w"), indent=1)
        sys.exit(1)
    toks = {}
    for site in SITES:
        try:
            tok = token(site)
            d = gql(site, tok, "{ rateLimitData { limitPerHour pointsSpentThisHour } worldData { expansions { name zones { id name } } } }")
            zones = [{"id": z["id"], "name": z["name"], "expansion": e["name"]} for e in d["worldData"]["expansions"] for z in e["zones"]]
            toks[site] = tok
            found["sites"][site] = {"ok": True, "zones": len(zones), "limit": d["rateLimitData"]}
            for z in zones:
                if any(w in (z["name"] + " " + z["expansion"]).lower() for w in FOREVER):
                    found["forever"].append({"site": site, **z})
            found["sites"][site]["zoneList"] = zones
            print(f"{site}: reached, {len(zones)} raid zones")
        except urllib.error.HTTPError as e:
            found["sites"][site] = {"ok": False, "why": f"HTTP {e.code}"}
            print(f"{site}: HTTP {e.code}")
        except Exception as e:
            found["sites"][site] = {"ok": False, "why": str(e)[:200]}
            print(f"{site}: {str(e)[:200]}")
    # (Update 2) where the Forever site answers: its pages, its key, its API (with its own key and the main one)
    probe = {}
    def status(url, data=None, headers=None):
        try:
            req = urllib.request.Request(url, data=data, headers=headers or {"User-Agent": "GHCLabs-wcl-robot"})
            with urllib.request.urlopen(req, timeout=30) as r:
                return r.status, r.read(400).decode("utf-8", "replace")
        except urllib.error.HTTPError as e:
            return e.code, e.read(200).decode("utf-8", "replace")
        except Exception as e:  # noqa: BLE001
            return 0, str(e)[:200]
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    form = {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"}
    probe["page"] = status("https://forever.warcraftlogs.com/")
    probe["token"] = status("https://forever.warcraftlogs.com/oauth/token", b"grant_type=client_credentials", form)
    q = json.dumps({"query": "{ worldData { expansions { name zones { id name } } } }"}).encode()
    for label, host in (("api_own_key", "forever"), ("api_main_key", "www")):
        try:
            tok = post(f"https://{host}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials", form)["access_token"]
        except Exception as e:  # noqa: BLE001
            probe[label] = (0, "no key: " + str(e)[:150])
            continue
        probe[label] = status("https://forever.warcraftlogs.com/api/v2/client", q, {"Authorization": "Bearer " + tok, "Content-Type": "application/json"})
    probe["api_v1"] = status("https://forever.warcraftlogs.com/v1/zones")
    # (Dec 11) the key request's body is never kept: only whether a key came back
    if probe.get("token"):
        probe["token"] = (probe["token"][0], "key returned" if "access_token" in probe["token"][1] else probe["token"][1][:120])
    found["foreverProbe"] = {k: {"status": v[0], "body": v[1][:300]} for k, v in probe.items()}
    for k, v in probe.items():
        print(f"forever probe {k}: {v[0]} {v[1][:120]!r}")
    print("Forever raids found:", [f'{f["site"]}: {f["name"]}' for f in found["forever"]] or "none")
    # (Update 2) for real: Forever's own site answers, or a zone is one of Forever's raids (TBC's "BT / Hyjal" isn't)
    found["foreverReady"] = bool(found["sites"].get("forever", {}).get("ok")) or any(
        "barrow" in f["name"].lower() or "forever" in (f["name"] + " " + f.get("expansion", "")).lower() for f in found["forever"])
    print("Forever on Warcraft Logs:", "YES" if found["foreverReady"] else "not yet")

    # one real raid night from an old raid, with parses: the top Onyxia/Molten Core log on the first site that has it
    for site in ["fresh", "vanilla", "classic", "sod", "www"]:
        if site not in toks or found["night"]:
            continue
        zones = found["sites"][site]["zoneList"]
        zone = next((z for raid in OLD_RAIDS for z in zones if raid.lower() in z["name"].lower()), None)
        if not zone:
            continue
        try:
            enc = gql(site, toks[site], "query($z:Int){ worldData { zone(id:$z) { encounters { id name } } } }", {"z": zone["id"]})
            encounters = enc["worldData"]["zone"]["encounters"]
            boss = encounters[-1]
            top = gql(site, toks[site], "query($e:Int){ worldData { encounter(id:$e) { characterRankings(metric: dps) } } }", {"e": boss["id"]})
            ranks = top["worldData"]["encounter"]["characterRankings"].get("rankings", [])
            code = next((r["report"]["code"] for r in ranks if r.get("report")), None)
            if not code:
                continue
            night = {"site": site, "zone": zone["name"], "report": code}
            for metric in ["dps", "hps"]:
                rep = gql(site, toks[site], "query($c:String,$m:ReportRankingMetricType){ reportData { report(code:$c) { title startTime guild { name server { name } } rankings(playerMetric:$m) } } }",
                          {"c": code, "m": metric})["reportData"]["report"]
                night["title"], night["start"] = rep["title"], rep["startTime"]
                night["guild"] = (rep.get("guild") or {}).get("name")
                fights = []
                for f in (rep["rankings"] or {}).get("data", []):
                    players = []
                    for role, group in (f.get("roles") or {}).items():
                        for c in group.get("characters", []):
                            players.append({"name": c.get("name"), "class": c.get("class"), "spec": c.get("spec"), "role": role,
                                            "amount": round(c.get("amount", 0)), "percent": c.get("rankPercent"), "bracket": c.get("bracketPercent")})
                    fights.append({"boss": (f.get("encounter") or {}).get("name"), "seconds": round((f.get("duration") or 0) / 1000), "players": players})
                night[metric] = fights
            found["night"] = night
            print(f"A raid night: {night['zone']} on {site}, report {code} ({night.get('guild')}),",
                  len(night.get("dps", [])), "boss kills with parses")
        except Exception as e:
            print(f"{site} {zone['name']}: {str(e)[:200]}")
    for s in found["sites"].values():
        s.pop("zoneList", None)
    json.dump(found, open(OUT, "w"), indent=1)


if __name__ == "__main__":
    main()
