"""Our own Forever logs on Warcraft Logs (Jay, Dec 11): where the API answers for Forever, which raids it knows,
and, given a report code (or the guild's name and server), everything one raid night holds: fights, players,
parses, gear, deaths, buffs (prep), damage taken, interrupts, dispels.

Run by .github/workflows/wcl-forever.yml. Guild data never goes into the repo: the workflow keeps the result as a
private run download (artifact) only. The keys come from repository secrets and are never printed or saved.
Usage: python3 tools/wcl/forever.py OUT.json [REPORT_CODE] [GUILD] [SERVER_SLUG] [REGION]"""
import json, os, sys, time, urllib.request, urllib.error, base64

OUT = sys.argv[1] if len(sys.argv) > 1 else "forever.json"
REPORT = (sys.argv[2] if len(sys.argv) > 2 else "").strip()
GUILD = (sys.argv[3] if len(sys.argv) > 3 else "Get Some Help").strip()
SERVER = (sys.argv[4] if len(sys.argv) > 4 else "").strip()
REGION = (sys.argv[5] if len(sys.argv) > 5 else "US").strip() or "US"
CID, SECRET = os.environ.get("WCL_CLIENT_ID", ""), os.environ.get("WCL_CLIENT_SECRET", "")
HOSTS = ["forever", "classic", "fresh", "vanilla", "sod", "www"]


def post(url, data, headers):
    req = urllib.request.Request(url, data=data, headers={**headers, "User-Agent": "GHCLabs-wcl-robot"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read().decode())


def token(host):
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    return post(f"https://{host}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials",
                {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"})["access_token"]


def gql(host, tok, query, variables=None):
    body = json.dumps({"query": query, "variables": variables or {}}).encode()
    res = post(f"https://{host}.warcraftlogs.com/api/v2/client", body,
               {"Authorization": "Bearer " + tok, "Content-Type": "application/json"})
    if res.get("errors"):
        raise RuntimeError("; ".join(e.get("message", "?") for e in res["errors"])[:400])
    return res["data"]


def safe(out, label, fn):
    try:
        return fn()
    except urllib.error.HTTPError as e:
        out.setdefault("errors", []).append(f"{label}: HTTP {e.code}")
    except Exception as e:  # noqa: BLE001 - one missing piece shouldn't stop the rest
        out.setdefault("errors", []).append(f"{label}: {str(e)[:300]}")
    return None


def main():
    out = {"hosts": {}, "foreverZones": [], "asked": {"report": REPORT, "guild": GUILD, "server": SERVER, "region": REGION}}
    if not (CID and SECRET):
        print("No keys: WCL_CLIENT_ID and WCL_CLIENT_SECRET repository secrets are missing.")
        sys.exit(1)
    # 1. which host answers, with whose key, and which raids it knows
    toks, live = {}, []
    for host in HOSTS:
        info = {}
        for keyhost in (host, "www"):
            tok = safe(info, f"key from {keyhost}", lambda: token(keyhost))
            if not tok:
                continue
            d = safe(info, f"api with {keyhost} key", lambda: gql(host, tok, "{ worldData { expansions { id name zones { id name } } } }"))
            if d:
                toks[host] = tok
                info["ok"], info["key"] = True, keyhost
                exps = d["worldData"]["expansions"]
                info["expansions"] = [e["name"] for e in exps]
                for e in exps:
                    for z in e["zones"]:
                        n = (z["name"] + " " + e["name"]).lower()
                        if "barrow" in n or "forever" in n or ("hyjal" in n and "burning" not in n):
                            out["foreverZones"].append({"host": host, "expansion": e["name"], "id": z["id"], "zone": z["name"]})
                live.append(host)
                break
        out["hosts"][host] = info
        print(f"{host}: {'answers (key from ' + info['key'] + ')' if info.get('ok') else 'no'}; {', '.join(info.get('errors', []))[:200]}")
    print("Forever raids:", [f"{z['host']}: {z['zone']} ({z['expansion']})" for z in out["foreverZones"]] or "none")
    hosts = [z["host"] for z in out["foreverZones"]] or live
    hosts = list(dict.fromkeys(hosts))

    # 2. the report: given, or the guild's newest on the host that knows Forever
    code, host = REPORT, None
    if code:
        for h in hosts + [x for x in live if x not in hosts]:
            r = safe(out, f"report on {h}", lambda: gql(h, toks[h], "query($c:String){ reportData { report(code:$c) { title } } }", {"c": code}))
            if r and r["reportData"]["report"]:
                host = h
                break
    elif SERVER:
        for h in hosts:
            r = safe(out, f"guild on {h}", lambda: gql(h, toks[h], """query($n:String,$s:String,$r:String){ reportData {
                reports(guildName:$n, guildServerSlug:$s, guildServerRegion:$r, limit:10) { data { code title startTime zone { name } } } } }""",
                {"n": GUILD, "s": SERVER, "r": REGION}))
            data = r and r["reportData"]["reports"]["data"]
            if data:
                out["guildReports"] = data
                code, host = data[0]["code"], h
                break
    if not (code and host):
        # no report yet: list the region's servers on the Forever host so the right slug can be picked
        for h in hosts[:1]:
            servers = []
            page = 1
            while page < 8:
                r = safe(out, f"servers on {h}", lambda: gql(h, toks[h], """query($p:Int){ worldData { regions { slug servers(limit:100, page:$p) {
                    has_more_pages data { slug name } } } } }""", {"p": page}))
                if not r:
                    break
                more = False
                for reg in r["worldData"]["regions"]:
                    if reg["slug"].upper() == REGION.upper():
                        servers += [s["slug"] for s in reg["servers"]["data"]]
                        more = reg["servers"]["has_more_pages"]
                if not more:
                    break
                page += 1
            out["servers"] = {"host": h, "region": REGION, "slugs": servers}
            print(f"{h} {REGION} servers ({len(servers)}):", ", ".join(servers[:80]))
        json.dump(out, open(OUT, "w"), indent=1)
        print("No report to read yet: run again with the report code (the letters after /reports/ in its link).")
        return

    # 3. one night, everything the API gives
    print(f"Reading report {code} on {host}")
    tok = toks[host]
    base = safe(out, "report", lambda: gql(host, tok, """query($c:String){ reportData { report(code:$c) {
        title startTime endTime zone { id name } region { slug } guild { name server { name slug } } owner { name }
        fights(killType: Encounters) { id encounterID name kill bossPercentage fightPercentage startTime endTime size difficulty }
        masterData { actors(type:"Player") { id name type subType server petOwner } }
      } } }""", {"c": code}))
    if not base:
        json.dump(out, open(OUT, "w"), indent=1)
        return
    rep = base["reportData"]["report"]
    out["report"] = {k: rep[k] for k in ("title", "startTime", "endTime", "zone", "region", "guild", "owner")}
    out["report"]["code"], out["report"]["host"] = code, host
    out["fights"] = rep["fights"]
    out["players"] = rep["masterData"]["actors"]
    fights = [f["id"] for f in rep["fights"]]
    kills = [f["id"] for f in rep["fights"] if f["kill"]]
    print(f"{rep['title']}: {len(rep['fights'])} boss pulls, {len(kills)} kills, {len(out['players'])} players")

    def table(kind, ids, extra=""):
        return gql(host, tok, "query($c:String,$f:[Int]){ reportData { report(code:$c) { table(dataType:%s, fightIDs:$f%s) } } }" % (kind, extra),
                   {"c": code, "f": ids})["reportData"]["report"]["table"]
    # parses: Warcraft Logs' own percentiles per player per boss kill
    for metric in ("dps", "hps"):
        out["rankings_" + metric] = safe(out, "rankings " + metric, lambda: gql(host, tok,
            "query($c:String,$m:ReportRankingMetricType){ reportData { report(code:$c) { rankings(playerMetric:$m) } } }",
            {"c": code, "m": metric})["reportData"]["report"]["rankings"])
    # who was there and what they wore (gear, talents as the log saw them, item level)
    out["playerDetails"] = safe(out, "playerDetails", lambda: gql(host, tok,
        "query($c:String,$f:[Int]){ reportData { report(code:$c) { playerDetails(fightIDs:$f, includeCombatantInfo:true) } } }",
        {"c": code, "f": kills or fights})["reportData"]["report"]["playerDetails"])
    for kind in ("DamageDone", "Healing", "DamageTaken", "Deaths", "Interrupts", "Dispels", "Buffs", "Casts", "Resources", "Summary"):
        out["table_" + kind] = safe(out, "table " + kind, lambda: table(kind, fights))
        time.sleep(0.3)
    # the night as a whole, wipes included, for prep: which buffs were up at each pull (flasks, elixirs, food)
    out["buffsPerFight"] = {}
    for f in rep["fights"]:
        out["buffsPerFight"][str(f["id"])] = safe(out, f"buffs fight {f['id']}", lambda: table("Buffs", [f["id"]]))
    out["rate"] = safe(out, "rate", lambda: gql(host, tok, "{ rateLimitData { limitPerHour pointsSpentThisHour } }")["rateLimitData"])
    json.dump(out, open(OUT, "w"), indent=1)
    print("Saved", OUT, "errors:", len(out.get("errors", [])))
    for e in out.get("errors", [])[:20]:
        print("  ", e)


if __name__ == "__main__":
    main()
