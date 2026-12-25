# Update 21: one system, the officer's call, less to keep up (Dec 24, 2026)

Jay, Dec 24: "I think all of those suggestions are good, and we should ship into the next update." And: "if we
don't know where an item should go to... maybe it should just like leave it up to our interpretation... I think that
takes the guessing game out of a lot of stuff." And: "I'll give you executive permission to change any of the rules
that are going against what we're trying to build. I don't want any complications with the actual grading system."

## One system: the roll
The audit found two systems in the addon. Master loot ran the mug's roll (shortlist, /roll + 5 a night), but every
raider screen still showed a 100-point score (upgrade, BiS, waiting, attendance, prep, gear and enchants) that only
ordered lists and never decided who got an item. Now the roll is the whole system, written once in
`Data/Extra4.lua` and run by the addon and the simulator alike:
1. **Who's in line:** the item is for your spec (the fit engine) and an upgrade for you by your sim weights, measured
   from pre-raid BiS when you wear worse; or its worth is an effect. One epic a night while someone else can use it.
2. **Who rolls:** everyone in line at half the biggest upgrade or more. A BiS piece doesn't put you on by itself:
   the upgrade decides. A winner from tonight or last raid night sits out while someone else on the list hasn't
   won. Guild members first (a pug rolls only when no guild member is on the list). One name: theirs.
3. **The roll:** `/roll` + **20 if you came prepared tonight** (ready at the first boss pull, or for half its pulls)
   + **up to 20 for your gear**: half for your recommended enchants, half for your slots at pre-raid BiS or better
   (raid gear counts too; dungeon and crafted pre-raid BiS gets you all of it). 40 at most.
4. **The officer's call** (below).

### No waiting, no attendance (Jay, Dec 24)
"Remove the nights of waiting, especially if we're gonna look at the attendance too and remove that. I feel like the
nights of waiting only works if we're doing like a list system and a BIS list... We're not doing any of that." And:
"I still think gear and prep is good. I think gear and prep should still matter." Raiders who travel (DJs on the
road), alts and roster swaps aren't held back. Gone: the waiting bonus (+5 a night) and everything that fed it (a
win resetting it, a lost roll adding a night, passing halving it), the 75% regulars rule, and the "BiS puts you on
the list" pass. Passes are still noted for officers. Prep used to halve the waiting bonus; now it's its own +20.
The gear part is new (`Factors.GearReady`), read from the same gear meter as BiS.

Every screen says the same thing:
- **Me:** "Your next epic: +34" (your bonus tonight), and what it comes from: Prep (+20 or +0), Pre-BiS (15/16
  slots), Enchants (8/10). The gear rows open your gear on BiS.
- **Rules:** a card per rule (who's in line, who rolls, the roll, come prepared, the officer's call, your gear) with
  where you stand; the worked examples run made-up raiders through the real rules (who rolls: Kael +34 and Brakka
  +28, Vexx's BiS at 3% doesn't; prepared vs not, +30 vs +10; the officer's call).
- **My loot:** each epic you were in line for, and your bonus: Prep, Pre-BiS and Enchants bars.
- **The item tooltip, the profile card, the officers' raider list:** your roll's bonus (prepared, unprepared, no
  check). People shows each raider's roll bonus, and "Smallest gear bonus" (who to nudge about enchants).
- **Why** (Past nights, Discord copy): who rolled, with what ("+34 on the roll (prepared +20, gear +14)"), why the
  rest didn't. "XW" carries each candidate's place, upgrade, BiS, gear part, bonus, prepared; who rolled.
- **The roll card and the raid line:** "GHC: Bb takes [item] (30 + 15 bonus = 45). Grats!"
- **Settings › How the advisor decides:** the rules in seven lines, nothing to set.

### Core raiders, taking someone off, and the healers' line (Jay, Dec 24-25)
Logs can't tell a strong healer from a weak one early ("Healey is a significantly worse healer... we can't really
use parses and logs as early"), and turning parses into points would punish a priest on tank duty. So the judgment
stays with the officers, out in the open:
- **Core raiders first.** On People, an officer ticks "Core raider" (shared with every copy as the "core" list).
  When a core raider is on a roll, raiders who aren't core wait ("core raiders first" in their Why). Tag nobody and
  the rule does nothing. Travel and alts don't decide it: the officers do.
- **Take someone off, with a reason.** The X beside a raider on the advisor's list asks why ("core healer first";
  empty: "officer's call"). They're out of that item ("taken off by an officer: core healer first", in the Why every
  copy gets), the list is drawn again without them, and a tap puts them back.
- **The healers' line.** On the roll card (hover a healer, and Why), officers see each healer against the other
  healers on the same kills, from our Warcraft Logs parses: "below the other healers on 9 of 9 kills (median 9)".
  Officers only, and never part of the roll: healing numbers follow assignments (Tellin reads 24 of 29 below while
  holding half a 10-man's healing with the least waste).
- **No GHCLabs lines in item tooltips** (Jay, Dec 25): no "In line", no your-roll line, no Party BiS.

## The officer's call (Jay's idea)
When GHCLabs can't tell who an item is for, it makes no list and says so: "Officer's call: you pick who rolls ·
best guess Shivv". It's the officers' call when:
- the game won't describe the item yet (unreadable);
- its worth is an effect GHCLabs can't measure (any on-use or equip effect the game names, any trinket, or one the
  sims value) and nobody gets a real upgrade from its stats: Jay's 1.5%-haste trinket with the backwards-speed
  effect. Before, it went to disenchant or to whoever's stats said a sliver;
- nobody gets a real upgrade (5%+) by its stats, even a BiS piece (Legionmaster's Handgrips: WoWSims' BiS for
  Enhancement, 21% worse by Biggay's stats; the officers know the set bonus, GHCLabs doesn't);
- the fit engine finds it isn't clearly for any spec here, but it has an effect (before: disenchant).
The best guess: someone it's a BiS for, else the biggest upgrade, else the biggest bonus (not a recent winner).
The roll card starts empty with the guess first among "tap to add"; Give to... works as always. A real 5% upgrade
for anyone: GHCLabs is sure and makes the list as before. The fairness simulator: about 1 epic in 7 that
someone can use is an officer's call.

## The fairness simulator runs what ships
`tools/sim/world.lua` now calls the same `S.Decide` the addon does and plays every rule: the shortlist, sit-outs,
the bonus with the prep gate, passes halving, lost rolls adding a night, and the officer's call (officers roll it
among everyone it really helps). Two fixes to the made-up guild: upgrades are measured from pre-raid BiS for
raiders in worse gear (as the addon has since Update 19), and a slot's BiS is the same item level for everyone
(before, someone in worse gear "finished their BiS" with weaker drops). Targets: the roll-off and enchant targets
went with the score; new ones are a roll's size (2-4 names) and the officer's call (under a quarter, watch). The
launch-weeks target now asks the fair question: on the epics both want, do pre-raid BiS grinders win their share
(they do: 1.00)? Per night they get fewer because they need fewer (0.57 vs 0.60, a watch line).

With waiting and attendance gone (300 seasons; the full run comes with the suite): 2.6 names a roll, winner's
upgrade 77% of the best on offer (was 71%), officer's call 15%, gaming doesn't pay (-0.51% gear). What changed, by
design: per night attended, raiders who come less now get as much or more (0.58 vs 0.50: they need more, and nothing
holds them back), and a raider who joins in greens gets more than the raiders already there (0.64 vs 0.50). The
longest dry spell grew from 3 to 5 raid nights (95%) for healers and casters, with no waiting to catch them up.
Prep and gear tilt rolls, but only about 1 epic in 5 is rolled: per night, well prepared and well enchanted raiders
end up even with the rest (0.53 vs 0.54), and doubling or tripling the numbers changes nothing. The targets built
on waiting and attendance (coming more pays per night, prepared pays per night, the 4-night dry spell, joiners no
more than raiders) now miss; which to keep is Jay's call.

The guild-week simulation (tools/sim/guildweek.py: Warcraft Logs gear, enchants and consumables, Jay's and Sarge's
Barrow Deeps tens and the Hyjal 20, 47 drops): 22 to the only one on the list, 7 rolls, 7 officer's calls (up from
5: Legionmaster's Handgrips), 11 disenchants; most epics to one raider 4 (Jimdog, was 6).

## Data: once a week, after Jay's OK
The data robot used to release whenever anything changed (five CurseForge uploads on Dec 19, some for parses alone),
and MythicSim or wowtbc.gg reordering a list moved hybrid pools and gear credit in the middle of a raid week.
- The robot still reads everything every 4 hours, but what changed waits on the `data-next` branch. Its note on the
  "Data robot: what changed" issue lists it and says how to OK it.
- **Jay comments `/ship`** on that issue (`data-ok.yml`; only the repo's owner): the OK is for exactly what's waiting.
- **Data ship** (`data-ship.yml`) sends the OK'd data out **Tuesday at 8:43 AM Pacific**, before the week's first raid
  night, in one release. Nothing OK'd, nothing goes out. The rest of the raid week the numbers don't move. Run Data
  ship by hand to send an OK'd batch early.
- Parses alone never start a release or a note: they wait with the rest.
- A release its checks stop says so on the same issue (since Dec 20 every data release had failed its checks, and
  the robot's note still said "new data went out"). Fixed: WoWSims renamed Enhancement's weights preset (Dec 19),
  holy-protection paladin's pool test now checks the letters it must have, and the raid simulator found a real bug
  (a roll's end arriving before its start left a raider's mug stuck on it).

## What went (Jay: delete what nobody uses)
From the saved files: the guild bank and Raid mats were empty, one roster had been set (5 names), presets none.
- **The guild bank** (Raid › Guild bank, the ledger, donations, projects, BoEs the guild sells).
- **Raid mats** (who looted what, where it goes, Mark it given).
- **Raid-Helper** (paste an event, Discord-to-character links, the roster from sign-ups) and the **launch reset**.
- **The Roster page and comp planner** (groups of five, raid buffs, presets). Raid › Raiders shows everyone with
  GHCLabs and the next and last raid. Call the raid moved to Officer › People. The bench came from the roster, so it's
  gone with it: a kill counts who was in the raid.
- **The guild test's leftovers**: the test summary and its report tool, Feedback (the button and /ghc feedback),
  dungeon practice (it stopped Dec 17), the stand-in loot tables, the v1.9 name migration.
- **The recorder** is by hand only (/ghc record): the automatic recording went, it keeps the last 3000 events (was
  6000), stops by itself after 4 hours, and a recording stopped a week ago leaves the saved file.
- **Kept:** Officer › People's "needs an update / spec / lock / enchants" and error reports (they run on the guild
  test's Ready file, which turned out to be in daily use).
The emptied files stay in the TOC as spare slots. About 5,900 lines out, 1,400 in.

## Small fixes
- **Feral druids** get WoWSims' own stat weights (the robot couldn't follow `makePresetEpWeights('Cat', DefaultEp)`
  to `CatEp` in another file; bear and cat had none). It follows const references and imports now.
- Enhancement's weights read again (WoWSims renamed the preset `PreRaidEpWeights`).
- The Rules worked examples taught "highest score gets it", which hasn't been true since Update 18: rewritten.

## Checks
Lab test (classic look, text size 0): 0 errors. Raid simulator: all good. Three copies: all good. Fairness
simulator (1000 seasons): every target met. The full suite hasn't been run (Jay runs it when he says so).
