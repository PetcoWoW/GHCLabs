# Update 20: the clean-out, the off-spec rule, a bug sweep (Dec 17, 2026)

Jay: "Let's do number 2 and number 3. We also need to add in another one of just doing a complete bug fix on the
add-on and making sure we have everything figured out."

## Fresh raid BiS (Dec 17, Jay: "make sure we have the most updated RAID bis for this tier")
The data robot had failed every run since Update 19 (an apostrophe in its note to Jay broke the shell step, the
same mistake as Update 15), so the addon's data stopped at Dec 15. Fixed, and tools/test/workflows.py now checks
every robot step parses (it's in the suite). Every source read again on Dec 17:
- **WoWSims raid sets: 12 specs now (7 before).** New: Arms and Fury (Dec 16), and all three rogues (Mutilate,
  Combat Sinister Strike, Hemo: WoWSims moved each rogue build into its own folder with a BiS and a pre-raid set,
  which the robot couldn't find; it's pointed at them now). Mages, hunters and Ret as before.
- **wowtbc.gg T1** (the bar for the other 17 specs): re-tuned since Dec 15. Phases there are still pre-raid,
  pre-raid realistic and T1; nothing newer.
- **MythicSim**: new weights and BiS picks for most specs, now mostly raid gear (healers' picks are still pre-raid).
- **Raid loot tables**: Umbrinoth (Barrow Deeps' last boss) and 50-odd more drops since Dec 15.
- **Fit engine**: stat profiles re-learned for the rogues, hunters and paladins; 306 effect items.
- Our Warcraft Logs parses need the robot's keys: they come with its next run.

## What went (about 5,600 lines of the addon)
Everything below had been parked or switched off; the mug (Update 19) replaced the loot flow they belonged to.
- **The group-loot calls**: the addon naming who gets each epic in raid chat, close-call roll-offs, "Not for me",
  the mistake catcher and trades owed, the officers' Calls page, the advisor's on/off switch and its scorecard.
- **The old loot window**, the wing on the game's roll frame, the star editor and the Why window.
- **Stars** (gold/silver), **class tags**, **wishlists**, **tank-first**, the **fairness nudge** and the learn hint.
- **Role lines** as a loot order (front of the line, move up/down, to the bottom). The lists stay only as "who the
  raiders are" (alts and bank characters stay off); their order counts nowhere.
- **Soft reserves**, the **night pause**, the **Leaderboard** (the Warcraft Logs parses stay: the officers' parse
  line on a raider's card, and the studies).
- **Old pages**: Tonight, Who's next, Bring, My gear profile, Lists, Week. Old links to them open what replaced them.
- The switchboard keeps four switches: disenchant, raid roles, raid mats, the guild bank.
- Their saved data is dropped from the saved file on load (stars, wishlists, the calls' Why, trades owed, soft
  reserves, the pause, list moves, the advisor's on/off, the leaderboard's upgrades).

## What stayed, rehomed
- **Raid › Loot table** (was parked: Update 19's full tables were invisible to raiders): every boss's drops, how
  often each dropped for us, and where you'd stand on each epic today (your place, who's first).
- **Why**: handing an epic out from the roll card sends the ranking to the raid; every copy logs it. Raid › Past
  nights: click the line for everyone's points, to copy for Discord.
- **My loot**: every epic handed out from the roll card you were in line for: who got it, the roll, their points
  and yours.
- **Runner-up night**: everyone in line who lost out on a roll-card epic gets one more night of Waiting (one a night).
- **The night recap** reads the roll card's gives ("roll 88 + 10, Sarge").
- **A raider's card** (officers, click any name): everyone by role, their card, gear and bags.
- Practice mode: turning it off clears its drops (the Tonight page's Clear button went with the page).

## Off spec after main specs (Jay's pick)
- Set a second spec on Me (beside your spec). It goes out in your hello.
- When nobody in play gains a real upgrade (5%+) on their main spec, raiders whose second spec it is a real upgrade
  for come in, scored as that spec (and only that spec's main users, by the fit engine). The shortlist says
  "off spec: Protection".
- It counts 6 hours after you set it, so nobody picks one as an epic drops.
- Hybrids keep equal footing (Jay's pick): Enhancement, Ret, Shockadin and Prot Paladin variants are in on their
  main spec as before; this only adds people.
- Rules and Copy for Discord say so; a raider's card shows their off spec.

## Bugs fixed
- The Update 19 loot tables were on a parked page: raiders couldn't see them (now Raid › Loot table).
- Rules, Settings, tooltips and chat lines still described the old flow (the loot window, calls, stars, lines,
  soft reserves). Rewritten for the mug. On your end: the mug lights up, the shortlist, one raid warning and /roll,
  +5 a night waited, one Grats line. Around the score: sit out after a win, group loot only advises, off spec,
  officers start every roll.
- The group-loot advice could say "too close, they roll off" (there are no roll-offs on group loot): now "neck and
  neck".
- The pug-raid line promised soft reserves; it now says pugs are off the shortlist and roll without a waiting bonus.
- Who an epic went to (and its Why) now jumps the addon's message queue, so it doesn't wait behind gear and roster
  syncs when someone rejoins mid-raid.
- The roll card's tabs shorten long item names with "..." instead of cutting them.
- Test mode could hand out nothing on the mug (its drops went to the old loot window): it now plays master loot.

## Tests
- The lab test drops the deleted features' steps and gains: the loot table for raiders, My loot from the roll card,
  Why from Past nights, the off-spec rule, test mode through the mug (Start roll, made-up /rolls), group-loot advice
  with nothing in raid chat.
- Three copies talking: a master-loot night through the mug (shortlist, one raid warning, Give, every copy logs the
  Why, a winner sits out), then group loot (advice on every mug, nothing in raid chat, the game's winner recorded).
- The raid simulator: 16 copies, master loot through the mug with group-loot drops mixed in; every copy logs the
  give with its Why, only the giving officer says it, the roll clears on every mug, recent winners sit out.
- Test mode plays master-loot drops on the officer's mug; its rolls come in by themselves.
