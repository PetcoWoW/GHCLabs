"""What Warcraft Logs can tell us, from real public logs of old raids (Onyxia, Molten Core, Blackwing Lair) on the
Fresh/Classic sites: a top guild's night and an average guild's night per raid, and for each:
  parses (dps, hps) per player per boss; the fights (kills, wipes, length); each player's gear, item level and
  talents as the log saw them; deaths (what killed them); interrupts and dispels; damage taken (avoidable damage);
  buffs (flasks, elixirs, food: prep); and a few players' character pages (best and median parse over the raid,
  the leaderboard numbers). Run by .github/workflows/wcl.yml after test.py; writes tools/wcl/explore.json.
Only public data; the keys come from repository secrets and are never printed."""
import json, os, sys, time
import importlib.util
_spec = importlib.util.spec_from_file_location("wcltest", os.path.join(os.path.dirname(os.path.abspath(__file__)), "test.py"))
_t = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_t)
token, gql, CID, SECRET = _t.token, _t.gql, _t.CID, _t.SECRET

OUT = sys.argv[1] if len(sys.argv) > 1 else "explore.json"
RAIDS = ["Onyxia", "Molten Core", "Blackwing Lair"]
SITES = ["fresh", "classic", "vanilla"]
PAGES = {"top": 1, "average": 8}   # rankings page 1 = the best guilds; page 8 = a typical guild


def trim(x, n=8):
    """keep the shape, not every row"""
    if isinstance(x, list):
        return [trim(v, n) for v in x[:n]] + ([f"... {len(x) - n} more"] if len(x) > n else [])
    if isinstance(x, dict):
        return {k: trim(v, n) for k, v in x.items()}
    return x


def safe(label, fn, errors):
    try:
        return fn()
    except Exception as e:  # noqa: BLE001 - one missing field shouldn't stop the rest
        errors.append(f"{label}: {str(e)[:200]}")
        return None


def report(site, tok, code, errors):
    q = """query($c:String){ reportData { report(code:$c) {
      title startTime endTime zone { name } region { slug } guild { name server { name slug } }
      fights { id encounterID name kill size startTime endTime fightPercentage difficulty }
      masterData { actors(type:"Player") { id name server subType } } } } }"""
    rep = gql(site, tok, q, {"c": code})["reportData"]["report"]
    fights = rep["fights"] or []
    kills = [f for f in fights if f.get("kill") and f.get("encounterID")]
    wipes = [f for f in fights if f.get("encounterID") and not f.get("kill")]
    ids = [f["id"] for f in kills]
    out = {
        "title": rep["title"], "zone": (rep.get("zone") or {}).get("name"),
        "guild": (rep.get("guild") or {}).get("name"),
        "hours": round((rep["endTime"] - rep["startTime"]) / 3600000, 2),
        "kills": [{"boss": f["name"], "seconds": round((f["endTime"] - f["startTime"]) / 1000), "size": f.get("size")} for f in kills],
        "wipes": [{"boss": f["name"], "bossHealthLeft": f.get("fightPercentage")} for f in wipes],
        "players": len((rep.get("masterData") or {}).get("actors") or []),
    }
    region = (rep.get("region") or {}).get("slug")
    actors = (rep.get("masterData") or {}).get("actors") or []
    tables = {}
    for kind in ["Deaths", "Interrupts", "Dispels", "DamageTaken", "Buffs"]:
        t = safe(kind, lambda k=kind: gql(site, tok, "query($c:String,$f:[Int]){ reportData { report(code:$c) { table(dataType:" + k + ", fightIDs:$f) } } }",
                                          {"c": code, "f": ids})["reportData"]["report"]["table"], errors)
        tables[kind] = trim(t, 6) if t else None
        time.sleep(0.3)
    out["tables"] = tables
    pd = safe("playerDetails", lambda: gql(site, tok, "query($c:String,$f:[Int]){ reportData { report(code:$c) { playerDetails(fightIDs:$f, includeCombatantInfo:true) } } }",
                                          {"c": code, "f": ids[:1]})["reportData"]["report"]["playerDetails"], errors)
    out["playerDetails"] = trim(pd, 3) if pd else None
    for metric in ["dps", "hps"]:
        r = safe("rankings " + metric, lambda m=metric: gql(site, tok, "query($c:String,$m:ReportRankingMetricType){ reportData { report(code:$c) { rankings(playerMetric:$m) } } }",
                                                             {"c": code, "m": m})["reportData"]["report"]["rankings"], errors)
        out["rankings_" + metric] = trim(r, 3) if r else None
    # three players' character pages: best and median parse over the whole raid (what a leaderboard shows)
    chars = []
    for a in actors[:3]:
        c = safe("character " + str(a.get("name")), lambda a=a: gql(site, tok,
                 "query($n:String,$s:String,$r:String){ characterData { character(name:$n, serverSlug:$s, serverRegion:$r) { name classID level zoneRankings } } }",
                 {"n": a["name"], "s": str(a.get("server") or "").lower().replace(" ", "-").replace("'", ""), "r": region or "us"})["characterData"]["character"], errors)
        if c:
            chars.append(trim(c, 4))
    out["characters"] = chars
    return out


def main():
    found = {"reports": [], "errors": []}
    if not (CID and SECRET):
        print("No keys.")
        sys.exit(1)
    for site in SITES:
        try:
            tok = token(site)
            zones = gql(site, tok, "{ worldData { expansions { zones { id name } } } }")["worldData"]["expansions"]
        except Exception as e:  # noqa: BLE001
            found["errors"].append(f"{site}: {str(e)[:200]}")
            continue
        zones = [z for e in zones for z in e["zones"]]
        for raid in RAIDS:
            zone = next((z for z in zones if raid.lower() in z["name"].lower()), None)
            if not zone or any(r["raid"] == raid for r in found["reports"]):
                continue
            enc = gql(site, tok, "query($z:Int){ worldData { zone(id:$z) { encounters { id name } } } }", {"z": zone["id"]})
            boss = enc["worldData"]["zone"]["encounters"][-1]
            for kind, page in PAGES.items():
                errors = []
                try:
                    top = gql(site, tok, "query($e:Int,$p:Int){ worldData { encounter(id:$e) { characterRankings(metric: dps, page:$p) } } }",
                              {"e": boss["id"], "p": page})
                    ranks = top["worldData"]["encounter"]["characterRankings"].get("rankings", [])
                    code = next((r["report"]["code"] for r in ranks if r.get("report")), None)
                    if not code:
                        continue
                    r = report(site, tok, code, errors)
                    r.update({"site": site, "raid": raid, "kind": kind, "report": code, "errors": errors})
                    found["reports"].append(r)
                    print(f"{site} {raid} ({kind}): {code}, {len(r['kills'])} kills, {len(errors)} missing pieces")
                except Exception as e:  # noqa: BLE001
                    found["errors"].append(f"{site} {raid} {kind}: {str(e)[:200]}")
        try:
            found["limit_" + site] = gql(site, tok, "{ rateLimitData { limitPerHour pointsSpentThisHour } }")["rateLimitData"]
        except Exception:  # noqa: BLE001
            pass
    json.dump(found, open(OUT, "w"), indent=1, default=str)
    print("done:", len(found["reports"]), "nights,", len(found["errors"]), "errors")


main()
