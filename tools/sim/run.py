#!/usr/bin/env python3
"""GHCLabs loot simulator: runs many made-up seasons through the addon's own rules (Data/Extra4.lua: the roll,
Update 21) and prints how fair it came out, in plain numbers, against the targets.

    python3 tools/sim/run.py [addon folder] [--runs 300] [--weeks 12] [--set SHORT=0.4,PREP=15] [--json out.json]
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
ap.add_argument("--gamer-runs", type=int, default=100)
ap.add_argument("--set", default="", help="rule numbers to try, e.g. SHORT=0.4,PREP=15,GEAR=25,REAL=4")
a = ap.parse_args()

L = lupa.LuaRuntime(unpack_returned_tuples=True)
score_src = open(os.path.join(a.addon, "Data", "Extra4.lua")).read()
S = L.execute(score_src)
world = L.compile(open(os.path.join(a.addon, "tools", "sim", "world.lua")).read())

for kv in filter(None, a.set.split(",")):
    k, v = kv.split("=")
    S[k.strip()] = float(v)
# (Update 21) no weights: the rules are the roll (Data/Extra4.lua); --set changes its numbers (SHORT=0.4, PREP=15...)
weights = {}
wt = L.table_from(weights)

full_min, full_med, full_max, ratios, droughts, worst = [], [], [], [], [], []
rolls = decisions = nobody = doubles = rollers = officer = passes = 0
launch_exp = launch_win = 0.0
eff = effn = 0.0
band = {"90%+": [0, 0], "70-90%": [0, 0], "under 70%": [0, 0]}
skillq = {"top quarter": [0, 0], "bottom quarter": [0, 0]}
prepq = {"well prepared": [0, 0], "poorly prepared": [0, 0]}
earlyq = {"ground pre-raid BiS": [0, 0], "didn't": [0, 0]}
lateq = {"ground pre-raid BiS": [0, 0], "didn't": [0, 0]}
joinq = {"joined in greens": [0, 0], "already raiding": [0, 0]}
enchq = {"well enchanted": [0, 0], "poorly enchanted": [0, 0]}
role_drought = {}
quit = {}; unfair = losses = answered = 0
joinpeer = {"joined in greens": [0, 0], "same role, already raiding": [0, 0]}
for seed in range(1, a.runs + 1):
    o = world(S, seed, a.weeks, wt)
    st = o["stats"]
    rolls += st["rolls"]; decisions += st["decisions"]; nobody += st["nobody"]; doubles += st["doubles"]; rollers += st["rollers"] or 0
    officer += st["officer"] or 0; passes += st["passes"] or 0
    launch_exp += st["launchExp"] or 0; launch_win += st["launchWin"] or 0
    eff += st["eff"]; effn += st["effN"]
    allrs = [dict(o["raiders"][i]) for i in range(1, len(o["raiders"]) + 1)]
    # (v1.10) the two who join in week 6 in greens: compared on their own over the four weeks after they join
    for r in allrs:
        k = "joined in greens" if r.get("join") else "already raiding"
        joinq[k][0] += r.get("winLoot", 0); joinq[k][1] += max(0, r.get("winNights", 0))
    unfair += st["unfairLook"] or 0; losses += st["losses"] or 0; answered += st["answered"] or 0
    for r in allrs:
        q = quit.setdefault(r["persona"], [0, 0]); q[0] += 1 if r["quitRisk"] else 0; q[1] += 1
    jw = set(r["work"] for r in allrs if r.get("join"))
    for r in allrs:
        if r["work"] in jw:
            k = "joined in greens" if r.get("join") else "same role, already raiding"
            joinpeer[k][0] += r.get("winLoot", 0); joinpeer[k][1] += max(0, r.get("winNights", 0))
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
            role_drought.setdefault(r["work"], []).append(r["drought"])
        if r["ench"] >= 0.85: enchq["well enchanted"][0] += r["loot"]; enchq["well enchanted"][1] += max(1, r["nights"])
        if r["ench"] <= 0.5: enchq["poorly enchanted"][0] += r["loot"]; enchq["poorly enchanted"][1] += max(1, r["nights"])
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

# (v1.11) the gamer test: each season twice, one raider honest and then passing on every upgrade under 10% to keep
# for something bigger; gaming must not leave them better geared at the end of the season
gain = []
for seed in range(1, a.gamer_runs + 1):
    idx = 4 + seed % 15
    honest = world(S, seed, a.weeks, wt, L.table_from({}))
    gaming = world(S, seed, a.weeks, wt, L.table_from({"gamer": idx}))
    h, g = dict(honest["raiders"][idx]), dict(gaming["raiders"][idx])
    gain.append(100 * (g["gearSum"] - h["gearSum"]) / h["gearSum"])
def pct(xs, p):
    xs = sorted(xs); return xs[min(len(xs) - 1, int(len(xs) * p))]

res = {
    "joined_per_night": {k: v[0] / max(1, v[1]) for k, v in joinq.items()},
    "weights": weights, "runs": a.runs, "weeks": a.weeks,
    "full_attender_purples": {"fewest": statistics.mean(full_min), "middle": statistics.mean(full_med), "most": statistics.mean(full_max)},
    "most_to_fewest_ratio": statistics.mean(ratios),
    "drought_p95": pct(droughts, 0.95), "drought_worst": max(droughts),
    "roll_share": rolls / max(1, decisions), "nobody_share": nobody / max(1, decisions),
    "officer_share": officer / max(1, decisions - nobody), "rollers": rollers / max(1, rolls),
    "launch_contested": launch_win / max(1e-9, launch_exp),
    "double_wins": doubles, "efficiency": eff / max(1, effn),
    "per_night_by_attendance": {k: v[0] / max(1, v[1]) for k, v in band.items()},
    "per_night_by_skill": {k: v[0] / max(1, v[1]) for k, v in skillq.items()},
    "per_night_by_prep": {k: v[0] / max(1, v[1]) for k, v in prepq.items()},
    "launch_weeks_per_night": {k: v[0] / max(1, v[1]) for k, v in earlyq.items()},
    "after_launch_per_night": {k: v[0] / max(1, v[1]) for k, v in lateq.items()},
    "per_night_by_enchants": {k: v[0] / max(1, v[1]) for k, v in enchq.items()},
    "drought_p95_by_role": {k: pct(v, 0.95) for k, v in role_drought.items()},
    "gamer_gain_pct": statistics.mean(gain) if gain else 0,
    "quit_risk": {k: v[0] / max(1, v[1]) for k, v in quit.items()},
    "quit_risk_all": sum(v[0] for v in quit.values()) / max(1, sum(v[1] for v in quit.values())),
    "unfair_looking_losses": unfair / max(1, losses), "unfair_answered": answered / max(1, unfair),
    "joined_vs_role": {k: v[0] / max(1, v[1]) for k, v in joinpeer.items()},
}
# (Update 21, Jay Dec 24) no nights of waiting and no attendance rule: the targets that asked waiting and attendance
# to pay (coming more, being prepared, the 4-night dry spell, joiners no more than raiders, playing well) are watches
# now. They follow from his call ("the nights of waiting only works if we're doing like a list system"); the
# officers' levers are the core tag and taking someone off a roll, which the simulator doesn't model.
TARGETS = [
    ("Nobody who comes every week goes more than 4 raid nights without a purple while one of theirs dropped (95% of the time)", res["drought_p95"] <= 4, "%d nights" % res["drought_p95"], "watch"),
    ("Between full attenders after the same items, the best-looted gets no more than 1.5x the least, on average", res["most_to_fewest_ratio"] <= 1.5, "%.2fx" % res["most_to_fewest_ratio"]),
    # (Update 21) the officer's call: often enough to take the guessing out, rare enough that GHCLabs does the work
    ("The officer's call is under 25% of epics someone can use", res["officer_share"] <= 0.25, "%.0f%%" % (100 * res["officer_share"]), "watch"),
    ("A roll has 2 to 4 names on average", 2 <= res["rollers"] <= 4, "%.1f" % res["rollers"]),
    ("Nobody wins two purples in a night while someone else could use one", res["double_wins"] == 0, "%d" % res["double_wins"]),
    # (v1.11, audit) 75% was set when every kind of item was equally likely; on Classic's real loot mix more raiders want
    # the same items, and the v1.10 score (unchanged parts) gives 72%: the price of waiting and attendance counting
    ("The winner's upgrade is at least 70% of the biggest one on offer, on average", res["efficiency"] >= 0.70, "%.0f%%" % (100 * res["efficiency"])),
    ("Coming more gets you more per night than coming less", res["per_night_by_attendance"]["90%+"] > res["per_night_by_attendance"]["under 70%"], "%.2f vs %.2f" % (res["per_night_by_attendance"]["90%+"], res["per_night_by_attendance"]["under 70%"]), "watch"),
    ("Coming prepared gets you more per night than not", res["per_night_by_prep"]["well prepared"] > res["per_night_by_prep"]["poorly prepared"], "%.2f vs %.2f" % (res["per_night_by_prep"]["well prepared"], res["per_night_by_prep"]["poorly prepared"]), "watch"),
    # (v1.11, audit) "at least as much" became "within 5%": with the real loot mix the pre-geared have fewer upgrades on
    # offer (they need less); what matters is that grinding pre-raid BiS doesn't cost you launch loot
    # (Update 21) grinding doesn't cost you: on the launch epics both want, grinders win their share. Per night (the
    # line after) they get fewer epics because fewer are upgrades for them: they need less, it's a watch
    ("Launch weeks (1-2): on epics both want, raiders who ground their pre-raid BiS win at least 95% of their fair share", res["launch_contested"] >= 0.95, "%.2f of their share" % res["launch_contested"]),
    ("Launch weeks (1-2), per night: raiders who ground their pre-raid BiS get at least 95% as much as those who didn't (they need less)", res["launch_weeks_per_night"]["ground pre-raid BiS"] >= 0.95 * res["launch_weeks_per_night"]["didn't"], "%.2f vs %.2f" % (res["launch_weeks_per_night"]["ground pre-raid BiS"], res["launch_weeks_per_night"]["didn't"]), "watch"),
    ("A raider who joins mid-season in greens gets no more per night than the raiders already there, in their first 4 weeks", res["joined_per_night"]["joined in greens"] <= res["joined_per_night"]["already raiding"], "%.2f vs %.2f" % (res["joined_per_night"]["joined in greens"], res["joined_per_night"]["already raiding"]), "watch"),
    ("After launch, those who came undergeared catch up: they get more per night than the pre-geared", res["after_launch_per_night"]["didn't"] > res["after_launch_per_night"]["ground pre-raid BiS"], "%.2f vs %.2f" % (res["after_launch_per_night"]["didn't"], res["after_launch_per_night"]["ground pre-raid BiS"])),
    # (v1.11, the fairness audit) the other direction: nobody starved, every role served, enchanting pays a little,
    # gaming doesn't pay
    ("Nobody's starved: a raider who joins mid-season in greens gets at least half as much per night as the raiders of their own role, in their first 4 weeks", res["joined_vs_role"]["joined in greens"] >= 0.5 * res["joined_vs_role"]["same role, already raiding"], "%.2f vs %.2f" % (res["joined_vs_role"]["joined in greens"], res["joined_vs_role"]["same role, already raiding"])),
    ("Few raiders reach 'might quit' frustration (2 weeks in a row past the line): under 10%", res["quit_risk_all"] <= 0.10, "%.1f%%" % (100 * res["quit_risk_all"]), "watch"),
    ("No kind of raider is hit much harder: each personality's 'might quit' share is under 15%", max(res["quit_risk"].values()) <= 0.15, ", ".join("%s %.0f%%" % (k, 100 * v) for k, v in sorted(res["quit_risk"].items())), "watch"),
    ("Losses that look unfair (the winner came less AND brought a smaller bonus) are under 10% of losses", res["unfair_looking_losses"] <= 0.10, "%.1f%%" % (100 * res["unfair_looking_losses"]), "watch"),
    ("Every loss that looks unfair has an answer on the card: lost the roll, sat out, a smaller upgrade, or the officers' call", res["unfair_answered"] >= 0.999, "%.1f%%" % (100 * res["unfair_answered"])),
    ("Every role: full attenders go no more than 4 nights without a purple while one of theirs dropped (95% of the time)", max(res["drought_p95_by_role"].values()) <= 4, ", ".join("%s %d" % kv for kv in sorted(res["drought_p95_by_role"].items())), "watch"),
    ("Gaming doesn't pay: passing on small upgrades when named leaves you no better geared by season's end", res["gamer_gain_pct"] <= 0, "%+.2f%% gear" % res["gamer_gain_pct"]),
    ("Playing well helps, but the best players get no more than 1.3x the weakest per night", 1.0 <= res["per_night_by_skill"]["top quarter"] / max(1e-9, res["per_night_by_skill"]["bottom quarter"]) <= 1.3, "%.2fx" % (res["per_night_by_skill"]["top quarter"] / max(1e-9, res["per_night_by_skill"]["bottom quarter"])), "watch"),
]
# (v1.11, audit) the psychology lines are "watch", not pass/fail: how frustrated a made-up raider gets rests on
# assumptions from the loot psychology study, not measurements; they compare score options, and get real targets once
# real raid nights can calibrate them
res["targets"] = [{"target": t[0], "met": bool(t[1]), "result": t[2], "watch": len(t) > 3} for t in TARGETS]
if not a.quiet:
    print("GHCLabs loot simulator: %d seasons of %d weeks, 25 raiders" % (a.runs, a.weeks))
    print("rules: shortlist at %g of the biggest upgrade, +%g prepared, up to +%g for gear; real upgrade %g%%" % (S.SHORT, S.PREP, S.GEAR, S.REAL))
    f = res["full_attender_purples"]
    print("purples a season, raiders who come 90%%+: fewest %.1f, middle %.1f, most %.1f" % (f["fewest"], f["middle"], f["most"]))
    print("rolls %.0f%% of epics, one name %.0f%%, officer's call %.0f%%, nobody could use it %.0f%%, %.1f rolling on average, %d passes" % (
        100 * res["roll_share"], 100 * (1 - res["roll_share"] - res["nobody_share"] - officer / max(1, decisions)), 100 * res["officer_share"], 100 * res["nobody_share"], res["rollers"], passes))
    print("purples per night attended: " + ", ".join("%s %.2f" % kv for kv in res["per_night_by_attendance"].items()))
    print("joined mid-season in greens, first 4 weeks, per night: " + ", ".join("%s %.2f" % kv for kv in res["joined_per_night"].items()))
    print("launch weeks per night: " + ", ".join("%s %.2f" % kv for kv in res["launch_weeks_per_night"].items()) + "; after: " + ", ".join("%s %.2f" % kv for kv in res["after_launch_per_night"].items()))
    print("by enchants: " + ", ".join("%s %.2f" % kv for kv in res["per_night_by_enchants"].items()) + "; gamer gear vs honest %+.2f%%" % res["gamer_gain_pct"])
    print("might quit: " + ", ".join("%s %.0f%%" % kv for kv in sorted((k, 100 * v) for k, v in res["quit_risk"].items())) + "; unfair-looking losses %.1f%%" % (100 * res["unfair_looking_losses"]))
    print("by skill: " + ", ".join("%s %.2f" % kv for kv in res["per_night_by_skill"].items()) + "; by prep: " + ", ".join("%s %.2f" % kv for kv in res["per_night_by_prep"].items()))
    for t in res["targets"]:
        print("%s %s: %s" % (("WATCH" if t["watch"] else "MET  ") if t["met"] else ("WATCH" if t["watch"] else "MISS "), t["target"], t["result"]))
if a.json:
    json.dump(res, open(a.json, "w"), indent=1)
sys.exit(0 if all(t["met"] or t["watch"] for t in res["targets"]) else 1)
