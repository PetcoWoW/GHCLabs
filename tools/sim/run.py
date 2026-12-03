#!/usr/bin/env python3
"""GHCLabs loot simulator: runs many made-up seasons through the addon's own score (Data/Extra4.lua) and prints
how fair it came out, in plain numbers, against the targets.

    python3 tools/sim/run.py [addon folder] [--runs 300] [--weeks 12] [--weights upgrade=30,bis=15,...] [--json out.json]
"""
import argparse, json, os, statistics, sys
import lupa

ap = argparse.ArgumentParser()
ap.add_argument("addon", nargs="?", default=".")
ap.add_argument("--runs", type=int, default=300)
ap.add_argument("--weeks", type=int, default=12)
ap.add_argument("--weights", default="")
ap.add_argument("--json", default="")
ap.add_argument("--quiet", action="store_true")
a = ap.parse_args()

L = lupa.LuaRuntime(unpack_returned_tuples=True)
score_src = open(os.path.join(a.addon, "Data", "Extra4.lua")).read()
S = L.execute(score_src)
world = L.compile(open(os.path.join(a.addon, "tools", "sim", "world.lua")).read())

weights = dict(S.WEIGHTS)
for kv in filter(None, a.weights.split(",")):
    k, v = kv.split("=")
    weights[k.strip()] = float(v)
wt = L.table_from(weights)

full_min, full_med, full_max, ratios, droughts, worst = [], [], [], [], [], []
rolls = decisions = nobody = doubles = 0
eff = effn = 0.0
band = {"90%+": [0, 0], "70-90%": [0, 0], "under 70%": [0, 0]}
skillq = {"top quarter": [0, 0], "bottom quarter": [0, 0]}
prepq = {"well prepared": [0, 0], "poorly prepared": [0, 0]}
earlyq = {"ground pre-raid BiS": [0, 0], "didn't": [0, 0]}
lateq = {"ground pre-raid BiS": [0, 0], "didn't": [0, 0]}
joinq = {"joined in greens": [0, 0], "already raiding": [0, 0]}
for seed in range(1, a.runs + 1):
    o = world(S, seed, a.weeks, wt)
    st = o["stats"]
    rolls += st["rolls"]; decisions += st["decisions"]; nobody += st["nobody"]; doubles += st["doubles"]
    eff += st["eff"]; effn += st["effN"]
    allrs = [dict(o["raiders"][i]) for i in range(1, len(o["raiders"]) + 1)]
    # (v1.10) the two who join in week 6 in greens: compared on their own over the four weeks after they join
    for r in allrs:
        k = "joined in greens" if r.get("join") else "already raiding"
        joinq[k][0] += r.get("winLoot", 0); joinq[k][1] += max(0, r.get("winNights", 0))
    rs = [r for r in allrs if not r.get("join")]
    full = [r for r in rs if r["attP"] >= 0.9]
    if full:
        loots = sorted(r["loot"] for r in full)
        full_min.append(loots[0]); full_med.append(statistics.median(loots)); full_max.append(loots[-1])
    # fairness between raiders after the same items (same stats and armour), who both come 90%+ of the time
    kinds = {}
    for r in full: kinds.setdefault(r["kind"], []).append(r["loot"])
    for k, v in kinds.items():
        if len(v) >= 2: ratios.append(max(v) / max(1, min(v)))
    for r in rs:
        if r["attP"] >= 0.9:
            droughts.append(r["drought"])
        b = "90%+" if r["attP"] >= 0.9 else ("70-90%" if r["attP"] >= 0.7 else "under 70%")
        band[b][0] += r["loot"]; band[b][1] += max(1, r["nights"])
        g = "ground pre-raid BiS" if r["ground"] else "didn't"
        earlyq[g][0] += r["early"]; earlyq[g][1] += max(1, r["earlyNights"])
        lateq[g][0] += r["loot"] - r["early"]; lateq[g][1] += max(1, r["nights"] - r["earlyNights"])
        if r["prepP"] >= 0.85: prepq["well prepared"][0] += r["loot"]; prepq["well prepared"][1] += max(1, r["nights"])
        if r["prepP"] <= 0.55: prepq["poorly prepared"][0] += r["loot"]; prepq["poorly prepared"][1] += max(1, r["nights"])
    srt = sorted(rs, key=lambda r: r["skill"])
    q = max(1, len(srt) // 4)
    for r in srt[:q]: skillq["bottom quarter"][0] += r["loot"]; skillq["bottom quarter"][1] += max(1, r["nights"])
    for r in srt[-q:]: skillq["top quarter"][0] += r["loot"]; skillq["top quarter"][1] += max(1, r["nights"])

def pct(xs, p):
    xs = sorted(xs); return xs[min(len(xs) - 1, int(len(xs) * p))]

res = {
    "joined_per_night": {k: v[0] / max(1, v[1]) for k, v in joinq.items()},
    "weights": weights, "runs": a.runs, "weeks": a.weeks,
    "full_attender_purples": {"fewest": statistics.mean(full_min), "middle": statistics.mean(full_med), "most": statistics.mean(full_max)},
    "most_to_fewest_ratio": statistics.mean(ratios),
    "drought_p95": pct(droughts, 0.95), "drought_worst": max(droughts),
    "rolloff_share": rolls / max(1, decisions), "nobody_share": nobody / max(1, decisions),
    "double_wins": doubles, "efficiency": eff / max(1, effn),
    "per_night_by_attendance": {k: v[0] / max(1, v[1]) for k, v in band.items()},
    "per_night_by_skill": {k: v[0] / max(1, v[1]) for k, v in skillq.items()},
    "per_night_by_prep": {k: v[0] / max(1, v[1]) for k, v in prepq.items()},
    "launch_weeks_per_night": {k: v[0] / max(1, v[1]) for k, v in earlyq.items()},
    "after_launch_per_night": {k: v[0] / max(1, v[1]) for k, v in lateq.items()},
}
TARGETS = [
    ("Nobody who comes every week goes more than 4 raid nights without a purple while one of theirs dropped (95% of the time)", res["drought_p95"] <= 4, "%d nights" % res["drought_p95"]),
    ("Between full attenders after the same items, the best-looted gets no more than 1.5x the least, on average", res["most_to_fewest_ratio"] <= 1.5, "%.2fx" % res["most_to_fewest_ratio"]),
    ("Roll-offs are under 15% of calls", res["rolloff_share"] <= 0.15, "%.0f%%" % (100 * res["rolloff_share"])),
    ("Nobody wins two purples in a night while someone else could use one", res["double_wins"] == 0, "%d" % res["double_wins"]),
    ("The winner's upgrade is at least 75% of the biggest one on offer, on average", res["efficiency"] >= 0.75, "%.0f%%" % (100 * res["efficiency"])),
    ("Coming more gets you more per night than coming less", res["per_night_by_attendance"]["90%+"] > res["per_night_by_attendance"]["under 70%"], "%.2f vs %.2f" % (res["per_night_by_attendance"]["90%+"], res["per_night_by_attendance"]["under 70%"])),
    ("Coming prepared gets you more per night than not", res["per_night_by_prep"]["well prepared"] > res["per_night_by_prep"]["poorly prepared"], "%.2f vs %.2f" % (res["per_night_by_prep"]["well prepared"], res["per_night_by_prep"]["poorly prepared"])),
    ("Launch weeks (1-2): raiders who ground their pre-raid BiS get at least as much per night as those who didn't", res["launch_weeks_per_night"]["ground pre-raid BiS"] >= res["launch_weeks_per_night"]["didn't"], "%.2f vs %.2f" % (res["launch_weeks_per_night"]["ground pre-raid BiS"], res["launch_weeks_per_night"]["didn't"])),
    ("A raider who joins mid-season in greens gets no more per night than the raiders already there, in their first 4 weeks", res["joined_per_night"]["joined in greens"] <= res["joined_per_night"]["already raiding"], "%.2f vs %.2f" % (res["joined_per_night"]["joined in greens"], res["joined_per_night"]["already raiding"])),
    ("After launch, those who came undergeared catch up: they get more per night than the pre-geared", res["after_launch_per_night"]["didn't"] > res["after_launch_per_night"]["ground pre-raid BiS"], "%.2f vs %.2f" % (res["after_launch_per_night"]["didn't"], res["after_launch_per_night"]["ground pre-raid BiS"])),
    ("Playing well helps, but the best players get no more than 1.3x the weakest per night", 1.0 <= res["per_night_by_skill"]["top quarter"] / max(1e-9, res["per_night_by_skill"]["bottom quarter"]) <= 1.3, "%.2fx" % (res["per_night_by_skill"]["top quarter"] / max(1e-9, res["per_night_by_skill"]["bottom quarter"]))),
]
res["targets"] = [{"target": t, "met": bool(m), "result": v} for t, m, v in TARGETS]
if not a.quiet:
    print("GHCLabs loot simulator: %d seasons of %d weeks, 25 raiders" % (a.runs, a.weeks))
    print("weights: " + ", ".join("%s %g" % (k, weights[k]) for k in ["upgrade", "bis", "wait", "parse", "att", "prep", "geared"]))
    f = res["full_attender_purples"]
    print("purples a season, raiders who come 90%%+: fewest %.1f, middle %.1f, most %.1f" % (f["fewest"], f["middle"], f["most"]))
    print("roll-offs %.0f%% of calls, nobody could use it %.0f%%" % (100 * res["rolloff_share"], 100 * res["nobody_share"]))
    print("purples per night attended: " + ", ".join("%s %.2f" % kv for kv in res["per_night_by_attendance"].items()))
    print("joined mid-season in greens, first 4 weeks, per night: " + ", ".join("%s %.2f" % kv for kv in res["joined_per_night"].items()))
    print("launch weeks per night: " + ", ".join("%s %.2f" % kv for kv in res["launch_weeks_per_night"].items()) + "; after: " + ", ".join("%s %.2f" % kv for kv in res["after_launch_per_night"].items()))
    print("by skill: " + ", ".join("%s %.2f" % kv for kv in res["per_night_by_skill"].items()) + "; by prep: " + ", ".join("%s %.2f" % kv for kv in res["per_night_by_prep"].items()))
    for t in res["targets"]:
        print("%s %s: %s" % ("MET " if t["met"] else "MISS", t["target"], t["result"]))
if a.json:
    json.dump(res, open(a.json, "w"), indent=1)
sys.exit(0 if all(t["met"] for t in res["targets"]) else 1)
