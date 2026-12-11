"""Our Warcraft Logs parses, into the addon (Jay, Dec 11): every boss kill the guild logged in its own raids
(Barrow Deeps, Hyjal Summit; never Onyxia, which runs its own loot outside GHCLabs) over the last 5 weeks, with
each player's Warcraft Logs percentile against their own spec (damage; healers healing). Written into
Extra/Spare16.lua (FT.WCLData); Extra/Spare10.lua matches the names and the Parses factor uses them.

Run by the data robot (.github/workflows/bis.yml) twice a day. The keys come from repository secrets and are never
printed or saved. Usage: python3 tools/wcl/parses.py [OUT.lua]  (prints "changed: ..." when the parses moved)"""
import json, os, re, sys, time, urllib.request, base64

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "Extra", "Spare16.lua")
CID, SECRET = os.environ.get("WCL_CLIENT_ID", ""), os.environ.get("WCL_CLIENT_SECRET", "")
HOST = "forever"
GUILD, SERVER, REGION = "Get Some Help", "pvp", "US"
DAYS = 35
KEEP = 30          # kills kept per player (the score reads the last 16)
RAIDS = {"barrow": "bd", "hyjal": "hyjal"}


def post(url, data, headers):
    req = urllib.request.Request(url, data=data, headers={**headers, "User-Agent": "GHCLabs-wcl-robot"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read().decode())


def token():
    auth = base64.b64encode(f"{CID}:{SECRET}".encode()).decode()
    return post(f"https://{HOST}.warcraftlogs.com/oauth/token", b"grant_type=client_credentials",
                {"Authorization": "Basic " + auth, "Content-Type": "application/x-www-form-urlencoded"})["access_token"]


def gql(tok, query, variables=None):
    body = json.dumps({"query": query, "variables": variables or {}}).encode()
    res = post(f"https://{HOST}.warcraftlogs.com/api/v2/client", body, {"Authorization": "Bearer " + tok, "Content-Type": "application/json"})
    if res.get("errors"):
        raise RuntimeError("; ".join(e.get("message", "?") for e in res["errors"])[:300])
    return res["data"]


def raid_key(zone):
    z = (zone or "").lower()
    for word, key in RAIDS.items():
        if word in z:
            return key
    return None


def lua_str(s):
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"') + '"'


def read():
    tok = token()
    since = int((time.time() - DAYS * 86400) * 1000)
    reps = gql(tok, """query($n:String,$s:String,$r:String,$t:Float){ reportData { reports(guildName:$n, guildServerSlug:$s,
        guildServerRegion:$r, startTime:$t, limit:50) { data { code title startTime zone { name } } } } }""",
               {"n": GUILD, "s": SERVER, "r": REGION, "t": since})["reportData"]["reports"]["data"]
    players, seen, used = {}, set(), []
    for rep in sorted(reps, key=lambda r: r["startTime"]):
        key = raid_key((rep.get("zone") or {}).get("name") or rep["title"])
        if not key:
            continue
        used.append(rep["code"])
        day = time.strftime("%Y-%m-%d", time.gmtime(rep["startTime"] / 1000))
        for metric in ("dps", "hps"):
            r = gql(tok, "query($c:String,$m:ReportRankingMetricType){ reportData { report(code:$c) { rankings(playerMetric:$m) } } }",
                    {"c": rep["code"], "m": metric})["reportData"]["report"]["rankings"]
            for f in (r or {}).get("data", []):
                boss = (f.get("encounter") or {}).get("name")
                for role, g in (f.get("roles") or {}).items():
                    # damage parses for tanks and damage dealers, healing parses for healers
                    if (metric == "hps") != (role == "healers"):
                        continue
                    for c in g.get("characters", []):
                        pct = c.get("bracketPercent") if c.get("bracketPercent") is not None else c.get("rankPercent")
                        if pct is None or not c.get("name"):
                            continue
                        # two of us logging the same kill: once
                        k = (c["name"], key, boss, day)
                        if k in seen:
                            continue
                        seen.add(k)
                        p = players.setdefault(c["name"], {"class": c.get("class") or "", "kills": []})
                        # the time: the log's start (Warcraft Logs' rankings carry no time of their own), plus the fight's
                        # number in seconds so a night's kills keep their order
                        p["kills"].append((key, boss, int(rep["startTime"] / 1000) + int((f.get("fightID") or 0)), metric, c.get("spec") or "", int(round(pct))))
    for p in players.values():
        p["kills"] = sorted(p["kills"], key=lambda x: x[2])[-KEEP:]
    return players, used


def write(players, used):
    lines = ["-- GHCLabs: our own Warcraft Logs parses (Get Some Help, Forever PvP): every boss kill the guild logged in",
             "-- Barrow Deeps and Hyjal over the last 5 weeks, each player's percentile against their own spec (healers:",
             "-- healing). Written by tools/wcl/parses.py (the data robot, twice a day). Don't edit by hand.",
             "-- kills: { raid, boss, time, metric, spec, percentile }, oldest first",
             "local ADDON, FT = ...",
             "FT.WCLData = {",
             f"    updated = {lua_str(time.strftime('%Y-%m-%d %H:%M', time.gmtime()))},",
             f"    reports = {{ {', '.join(lua_str(c) for c in used)} }},",
             "    players = {"]
    for name in sorted(players):
        p = players[name]
        ks = ", ".join("{ %s, %s, %d, %s, %s, %d }" % (lua_str(k[0]), lua_str(k[1]), k[2], lua_str(k[3]), lua_str(k[4]), k[5]) for k in p["kills"])
        lines.append(f"        [{lua_str(name)}] = {{ class = {lua_str(p['class'])}, kills = {{ {ks} }} }},")
    lines += ["    },", "}", ""]
    return "\n".join(lines)


def main():
    if not (CID and SECRET):
        print("No keys: WCL_CLIENT_ID and WCL_CLIENT_SECRET repository secrets are missing.")
        sys.exit(1)
    players, used = read()
    text = write(players, used)
    old = open(OUT, encoding="utf-8").read() if os.path.exists(OUT) else ""
    strip = lambda s: re.sub(r'updated = "[^"]*"', "", s)
    n = sum(len(p["kills"]) for p in players.values())
    print(f"Warcraft Logs: {len(used)} raid logs, {len(players)} players, {n} kill parses")
    if strip(old) != strip(text):
        open(OUT, "w", encoding="utf-8").write(text)
        print(f"changed: {len(used)} logs, {len(players)} players, {n} parses")


if __name__ == "__main__":
    main()
