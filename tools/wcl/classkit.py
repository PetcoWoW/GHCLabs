"""Class study (Jay, Dec 12): the top N parses of one class on a sample of bosses, and for each one the spec, gear,
enchants, stats, talents, damage by ability and buffs (consumables). Public logs only; private run download.
Usage: python3 tools/wcl/classkit.py OUT.json CLASS [TOP_N] [BOSSES (names separated by |)]"""
import base64, json, os, sys, time, urllib.error, urllib.request

OUT, CLASS = sys.argv[1], sys.argv[2].strip()
TOP_N = int(sys.argv[3]) if len(sys.argv) > 3 and sys.argv[3].strip() else 10
BOSSES = [b.strip().lower() for b in (sys.argv[4] if len(sys.argv) > 4 else "").split("|") if b.strip()]
EVENTS_N = 3
# parse band mode (Jay, Dec 16): PCT="85-95" samples TOP_N rogues spread evenly over that parse band instead of the top
PCT = [float(x) for x in os.environ.get("PCT", "").split("-")] if os.environ.get("PCT", "").strip() else None
SPEC = os.environ.get("SPEC", "").strip()
if PCT:
    EVENTS_N = 0
# spread mode (Jay, Dec 16): SPREAD="1-100" samples TOP_N spread evenly over those ranks; FIRST=5 takes each raid's
# first 5 bosses in the game's order
# since mode (Jay, Dec 17): SINCE=YYYY-MM-DD keeps only parses from that day on (top TOP_N of those)
import datetime as _dt
SINCE = int(_dt.datetime.strptime(os.environ["SINCE"].strip(), "%Y-%m-%d").replace(tzinfo=_dt.timezone.utc).timestamp() * 1000) if os.environ.get("SINCE", "").strip() else None
# zones to search (Jay, Dec 19): ZONES="dungeon" reaches dungeon bosses such as King Gordok; default the two raids
ZONES = [w.strip().lower() for w in (os.environ.get("ZONES", "") or "barrow,hyjal").split(",") if w.strip()]
SPREAD = [int(x) for x in os.environ.get("SPREAD", "").split("-")] if os.environ.get("SPREAD", "").strip() else None
FIRST = int(os.environ.get("FIRST", "0") or 0)
# rankings-only mode (Jay, Dec 27): just each ranked parse's DPS and fight length, no per-fight reads (a few points a boss)
RANKS_ONLY = os.environ.get("RANKS_ONLY", "").strip().lower() in ("1", "yes", "true")
if SPREAD:
    EVENTS_N = 2
HOST = "forever"
CID, SECRET = os.environ.get("WCL_CLIENT_ID", ""), os.environ.get("WCL_CLIENT_SECRET", "")
TOK = None
SID = [None]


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
    print(f"  points this hour: {r['pointsSpentThisHour']:.0f}/{r['limitPerHour']}", flush=True)
    if r["limitPerHour"] - r["pointsSpentThisHour"] < 40:
        print(f"  budget low: waiting {r['pointsResetIn']}s", flush=True)
        time.sleep(int(r["pointsResetIn"]) + 10)


def read(code, fid, name, with_events=False):
    rr = gql("""query($c:String){ reportData { report(code:$c) { fights { id startTime endTime }
        masterData { actors(type:"Player") { id name } abilities { gameID name } } } } }""", {"c": code})["reportData"]["report"]
    r = rr["masterData"]["actors"]
    abil = {a["gameID"]: a["name"] for a in rr["masterData"]["abilities"]}
    fight = next((f for f in rr["fights"] if f["id"] == fid), None)
    sid = next((a["id"] for a in r if a["name"] == name), None)
    if sid is None:
        first = name.split()[0].lower()
        sid = next((a["id"] for a in r if a["name"].lower().startswith(first)), None)
    if sid is None:
        raise RuntimeError("player not in report")
    SID[0] = sid
    v = {"c": code, "f": [fid], "s": sid}
    t = gql("""query($c:String,$f:[Int],$s:Int){ reportData { report(code:$c) {
        damage: table(dataType:DamageDone, fightIDs:$f, sourceID:$s, viewBy:Ability)
        buffs: table(dataType:Buffs, fightIDs:$f, sourceID:$s)
        casts: table(dataType:Casts, fightIDs:$f, sourceID:$s)
        pd: playerDetails(fightIDs:$f, includeCombatantInfo:true) } } }""", v)["reportData"]["report"]
    one = {}
    for k in ("damage", "buffs", "casts"):
        tt = t[k].get("data", t[k])
        if k == "buffs":
            one[k] = {"totalTime": tt.get("totalTime"),
                      "auras": [{"name": a["name"], "uptime": a.get("totalUptime"), "uses": a.get("totalUses")} for a in tt.get("auras", [])]}
        else:
            one[k] = [{"name": e["name"], "total": e.get("total")} for e in tt.get("entries", [])]
    pdd = t["pd"].get("data", t["pd"])
    pdd = pdd.get("playerDetails", pdd)
    one["players"] = sorted(f'{p.get("name")}|{p.get("type")}' for lst in pdd.values() if isinstance(lst, list) for p in lst)
    me = next((p for lst in pdd.values() if isinstance(lst, list) for p in lst if p.get("id") == sid), None)
    if me:
        ci = me.get("combatantInfo") or {}
        one["kit"] = {"stats": ci.get("stats"), "talentTree": ci.get("talentTree"), "gear": ci.get("gear")}
    if with_events and fight:
        # the rotation: every button pressed, in order (first ~3 minutes is plenty)
        ev = gql("""query($c:String,$f:[Int],$s:Int,$st:Float,$en:Float){ reportData { report(code:$c) {
            events(dataType:Casts, fightIDs:$f, sourceID:$s, startTime:$st, endTime:$en, limit:10000) { data } } } }""",
                 {**v, "st": fight["startTime"], "en": min(fight["endTime"], fight["startTime"] + 180000)})["reportData"]["report"]["events"]["data"]
        one["events"] = [{"t": e["timestamp"] - fight["startTime"], "type": e.get("type"),
                          "ability": abil.get(e.get("abilityGameID"), e.get("abilityGameID"))} for e in ev]
    return one


def en_name(eid):
    return str(eid)


def main():
    global TOK
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    TOK = post(f"https://{HOST}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials",
               {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"})["access_token"]
    d = gql("{ worldData { expansions { zones { id name encounters { id name } } } } }")
    encs = {}
    for e in d["worldData"]["expansions"]:
        for z in e["zones"]:
            n = z["name"].lower()
            if any(w in n for w in ZONES) and "complete" not in n:
                for k, en in enumerate(z["encounters"]):
                    if FIRST and k >= FIRST:
                        break
                    if FIRST or not BOSSES or en["name"].lower() in BOSSES:
                        encs.setdefault(en["name"], []).append((en["id"], z["name"]))
    for e in d["worldData"]["expansions"]:
        for z in e["zones"]:
            if any(w in z["name"].lower() for w in ZONES):
                print(f"zone {z['id']} {z['name']}: " + ", ".join(f"{en['id']}:{en['name']}" for en in z["encounters"]), flush=True)
    out = {"class": CLASS, "top": [], "errors": []}
    for boss, copies in encs.items():
        budget()
        # each raid is listed more than once on Warcraft Logs; only one copy holds the rankings
        rk, zone, why = None, None, []
        for eid, zname in copies:
            spec = (', specName:"%s"' % SPEC) if SPEC else ""
            q = """query($e:Int,$p:Int){ worldData { encounter(id:$e) {
                    characterRankings(className:"%s"%s, metric:dps, page:$p) } } }""" % (CLASS.replace('"', ''), spec)
            try:
                cr = gql(q, {"e": eid, "p": 1})["worldData"]["encounter"]["characterRankings"]
            except Exception as ex:  # noqa: BLE001
                why.append(str(ex)[:120])
                continue
            if isinstance(cr, dict) and cr.get("rankings"):
                if SPREAD:
                    lo_r, hi_r = SPREAD
                    want = sorted({lo_r + round(k * (hi_r - lo_r) / max(1, TOP_N - 1)) for k in range(TOP_N)})
                    rk = []
                    for r_ in want:
                        pg = (r_ - 1) // 100 + 1
                        lst = cr["rankings"] if pg == 1 else gql(q, {"e": eid, "p": pg})["worldData"]["encounter"]["characterRankings"].get("rankings", [])
                        if (r_ - 1) % 100 < len(lst):
                            x = dict(lst[(r_ - 1) % 100]); x["_rank"] = r_
                            rk.append(x)
                    zone = zname
                    break
                if SINCE and not PCT:
                    rk, pg, lst = [], 1, cr["rankings"]
                    while len(rk) < TOP_N and lst and pg <= 5:
                        rk += [dict(x, _rank=(pg - 1) * 100 + i + 1) for i, x in enumerate(lst) if (x.get("startTime") or 0) >= SINCE]
                        pg += 1
                        if len(rk) < TOP_N:
                            lst = gql(q, {"e": eid, "p": pg})["worldData"]["encounter"]["characterRankings"].get("rankings", [])
                    rk, zone = rk[:TOP_N], zname
                    print(f"  {len(rk)} parses since the cutoff in the first {pg if len(rk) < TOP_N else pg - 1} pages", flush=True)
                    break
                if not PCT:
                    rk, zone = cr["rankings"][:TOP_N], zname
                    break
                # rank r of n is roughly parse 100*(1-(r-1)/n): the band's ranks, then TOP_N spread evenly through it
                # how many are ranked: find the last page (doubling, then halving), 100 per page
                def page(pg):
                    if pg not in pages:
                        pages[pg] = gql(q, {"e": eid, "p": pg})["worldData"]["encounter"]["characterRankings"].get("rankings", []) or []
                    return pages[pg]
                pages = {1: cr["rankings"]}
                lo, hi = 1, 2
                while page(hi) and hi < 512:
                    lo, hi = hi, hi * 2
                while hi - lo > 1:
                    mid = (lo + hi) // 2
                    if page(mid):
                        lo = mid
                    else:
                        hi = mid
                n = (lo - 1) * 100 + len(page(lo))
                lo_r = max(1, int(n * (1 - PCT[1] / 100)) + 1)
                hi_r = max(lo_r, int(n * (1 - PCT[0] / 100)) + 1)
                want = sorted({lo_r + round(k * (hi_r - lo_r) / max(1, TOP_N - 1)) for k in range(TOP_N)})
                rk = []
                for r_ in want:
                    pg = (r_ - 1) // 100 + 1
                    lst = page(pg)
                    if (r_ - 1) % 100 < len(lst):
                        x = dict(lst[(r_ - 1) % 100]); x["_rank"] = r_; x["_count"] = n; x["_parse"] = round(100 * (1 - (r_ - 1) / n), 1)
                        rk.append(x)
                print(f"  {en_name(eid)}: {n} ranked, band {PCT} = ranks {lo_r}-{hi_r}", flush=True)
                zone = zname
                break
            why.append(str(cr)[:120])
        if rk is None:
            out["errors"].append(f"rankings {boss}: {why}")
            continue
        for i, r in enumerate(rk, 1):
            base = {"boss": boss, "zone": zone, "pos": i, "name": r.get("name"), "spec": r.get("spec"), "dps": r.get("amount"),
                    "duration": r.get("duration"), "guild": (r.get("guild") or {}).get("name"),
                    "code": (r.get("report") or {}).get("code"), "fightID": (r.get("report") or {}).get("fightID"),
                    "server": (r.get("server") or {}).get("name"), "region": (r.get("server") or {}).get("region"),
                    "rank": r.get("_rank"), "count": r.get("_count"), "parse": r.get("_parse")}
            if RANKS_ONLY:
                base["startTime"] = r.get("startTime")
                out["top"].append(base)
                continue
            try:
                base.update(read(r["report"]["code"], r["report"]["fightID"], r["name"], i <= EVENTS_N))
                base["sourceID"] = SID[0]
            except Exception as ex:  # noqa: BLE001
                out["errors"].append(f"{boss} #{i} {r.get('name')}: {ex}")
            out["top"].append(base)
        print(f"{zone} / {boss}: {len(rk)} {CLASS}s", flush=True)
        json.dump(out, open(OUT, "w"))
    json.dump(out, open(OUT, "w"))
    print("Done.", len(out["top"]), "parses,", len(out["errors"]), "errors", out["errors"][:8], flush=True)


if __name__ == "__main__":
    main()
