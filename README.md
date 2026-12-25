# GHCLabs

**Get Some Help**'s raid loot addon for WoW Forever, while its look is decided. Everyone in the guild installs it.

Built around one idea (Update 21): **one set of rules, the same for everyone: GHCLabs names who rolls, officers start
the roll, raiders see why.** Everything that can be cut or brought back is one line in the switchboard
(`Data/Extra3.lua`: `FT.FEATURES` for the features, `FT.LAYOUT` for the tabs and the pages in them).

- **The rules** (`Data/Extra4.lua`, `FT.Score`, the same code the fairness simulator runs):
  1. **Who's in line:** the item is for your spec (the fit engine) and an upgrade for you by your sim weights, from
     pre-raid BiS when you wear worse; or its worth is an effect (a proc, an on-use, a trinket). One epic a night
     while someone else can use it. No attendance rule (Jay, Dec 24).
  2. **Who rolls:** everyone in line whose upgrade is at least half the biggest one on offer (a BiS piece alone
     doesn't put you on). A winner from tonight or last raid night sits out while someone else on the list hasn't
     won. Guild members before pugs. Core raiders first: officers tick "Core raider" on People, and someone not
     core rolls only when no core raider is on the list. An officer can take someone off a roll with a reason
     everyone sees in the Why. One name: theirs.
  3. **The roll:** `/roll` + 20 if you came prepared tonight (ready at the first boss pull, or for half the pulls) +
     up to 20 for your gear (half your recommended enchants, half your slots at pre-raid BiS or better). No nights
     of waiting.
  4. **The officer's call:** when GHCLabs can't tell who it's for (the game won't describe it; its worth is an effect
     it can't measure and nobody gets a real 5% upgrade; nobody gets 5% by its stats, even a BiS piece; or it isn't clearly
     any spec's), it makes no list: it names its best guess and the officers tap who rolls.
  Group loot gets the same list as advice ("Should Need: ..."). Parses don't decide loot (Update 21: the old
  100-point score is gone; it only ordered lists and said something different from what the roll did).
- **Stat weights:** MythicSim's sim weights for every DPS spec (`Data/Sims.lua`); tanks half the sims' threat
  weights, half survival (the sims don't score staying alive); healers the guide weights. Hit is worth nothing
  past the cap.
- **Me:** your spec at the top (pick it, then **Lock in**; locked, it stays until an officer unlocks it), the
  "your next epic" meter (your roll's bonus: prep, pre-raid BiS slots and enchants, each with a bar and what it's
  made of, and what changed since last raid), what to bring (every consumable with what you have), your last calls, the next raid and your group, your talents against MythicSim's build
  (split, key talents, what the spec wants), and the last raid. **BiS** (wowtbc.gg's lists with MythicSim's pick
  marked) and **Talents** sit beside it: every spec of your class with a sim build, drawn as the game's own talent
  trees (read from Forever's talent system and matched by name to MythicSim's tree lists: each tree's art behind,
  every talent in a slot with a gold rim when maxed, green when started, greyed when not taken, and a rank badge;
  hover any for the game's own tooltip), its key talents, what it wants from loot, and your hit against the cap.
  Specs MythicSim sims as one build (Survival and Survival Melee) share a tab. `/ghc talents` prints what the game
  handed over.
- **Loot:** **My loot** (the raider's own corner: every call you were in, with your score and the winner's and
  your six parts against theirs; the epics our raids drop that you could use, with your score on each; what you
  bring to every epic), **Past nights** (every drop and the loot log), **How it works** ("On your end": five steps from the drop to your private line; then (v1.10) a card per part of
  the score with its points, exactly what earns them and where you stand on it ("You: 3 nights · 7.5 of 25
  points"), the rules around the score (close calls, chase items, officer changes, one a night, pugs) and a worked
  example; the questions are gone).
- **Close calls, chase items, edge cases** (v1.10): two within 3 points roll off at once (raid chat shows both
  scores; officers get both scores and why in their own chat). An officer who changes a call is asked why (optional);
  raid chat shows it, and says so plainly if they gave it to themselves. Officers mark **chase items** in the star
  editor: those are scored with parses 30, attendance 15, upgrade 20, waiting 15, BiS 10, prep 10. Two of the same
  epic from one boss: #1 and #2 one each. A winner who hasn't rolled gets one nudge with 45 seconds left and the
  item moves to the next one with 20 left. After a /reload mid-roll the loot window comes back and the call is
  asked for again. Officers are told at the first pull if the loot method or threshold means epics won't roll.
  Practice mode switches off in a raid. Recipes: anyone with the profession rolls Need. **Trial** is a raid job
  officers can give (shown on the roster and in the Why; no penalty). Pugs are never in line on a Core call. Every
  clock is the game server's.
- **Enchants** (v1.10): the BiS robot also reads wowtbc.gg's recommended enchant per slot; Me › BiS shows it
  and whether yours is enchanted, and Gear and enchants counts each recommended enchant (v1.11: as a full slot;
  leveling enchants such as Minor and Lesser count half).
- **The loot window** (v1.10): small, with Need / Greed / Pass on it; everyone sees the top 3 with their scores
  and what put #1 ahead; once you've rolled it shrinks to one line; officers' Why opens beside it. Settings: Small,
  Normal or Large.
- **Raid:** a lobby: "You're in: Raid 1 · Group 2", "You're not on this roster" or "No roster yet", then the
  groups everyone sees, and what the raid brings.
- **Leaderboard:** this week's highlights (most prepared, most raids, biggest upgrade), then three boards: Damage,
  Tanks (against tanks) and Healers (by duty). Each has a podium for the top three and a bar for everyone else,
  ranked by their average over the bosses; hover anyone for each boss (and a healer's four duty parts, a tank's
  grade parts, and anyone's kicks).
- **Tank grade, kicks, shields** (v1.10, from the game's meter, which the first recordings showed Forever has):
  tanks are graded against the other tanks on the same kill on how little of the damage they took was avoidable
  (only where the meter counted some), staying alive, kicks (only on kills where a tank kicked) and damage at half
  weight; kills from older copies keep the damage parse. Everyone's kicks and dispels are kept and shown on the
  leaderboard (not in the loot score). A healer's absorbs count as healing on the board.
- **Officer** (officers only): **Roster**, the comp planner, as wowtbc.gg's: the guild's raiders by class along the
  top, groups of five below (Barrow Deeps two raids of two groups, Hyjal four, Onyxia eight), each group's buffs
  under it, and the raid's buffs and debuffs at the side (wowtbc.gg's list: lit if someone brings it, hover for
  who). Click a name to put it in the first open slot, click it in a group to take it out, drag it onto any slot
  (whoever's there swaps); click a spec to change it for this comp. Save (presets by name, shared with officers),
  Share, Reset, Suggest; soft reserves for Onyxia. **People** (everyone's spec and whether it's locked, with
  **Unlock spec**; their raid job; who the officers are and **Make officer**). A fix line shows at the
  top only when something went wrong.
- **Guild bank** (v1.10, Loot › Guild bank, everyone sees it; officers get the buttons): the gold over time, top
  donors (items at the auction price from Wolf's hook, Auctionator or TSM, else the vendor's), projects
  ("Sulfuras for Kragg: 500g, 8x Sulfuron Ingot": deposits of those count), BoEs the guild sells (dropped, banked,
  sold for X), what was taken out and why, the whole ledger kept for good (the game keeps only 25 per tab; every
  copy that opens the bank reads the log, shares what's new, late copies catch up), what's in the bank, raid mats
  (officers), and exports for a spreadsheet or Discord. **BoE drops**: the guild sells them by default: the call
  names the banker (officers name one, else the officer running the raid) and isn't anyone's win; officers can give
  one item, or every BoE, to raiders instead.
- **Why** (officers, on the loot window): click **Why?** and the window widens: one line on the call, a colour key,
  and every candidate with their total, how it ended for them (gets it, roll-off, or out and why), a bar of their
  six factors and each grade.
- **After every call** each raider gets one private chat line: "You got it. Grats! It came down to the upgrade and
  your wait.", "You were #2: one night closer next time. Vexx had the bigger upgrade.", or "Too close to call: you
  and Shivv roll Need." Numbers stay on Loot › My loot. Leaving the raid, one more line: how many epics went out
  tonight, and yours (or how long you've waited).
- **The loot night** (v1.7): an epic drops and the window opens over the game's roll. A clear pick goes out at
  once, so raiders have the whole roll to click; officers can still **Change** it until the roll ends ("change of
  call"). A close one waits for an officer, with no clock of ours; only if the game's roll is about to run out does
  the advisor's pick go out, so the item isn't lost. Raiders see "Hold your roll" with the roll's clock, and **Not for
  me** (the addon picks again). Raid chat: the first epic of the night `GHC: epics tonight: hold your roll until GHC
  calls it.`, then `GHC: [item] goes to Kragg. Grats, waited 6 nights.` or `GHC: [item]: too close to call. Kragg and
  Shivv roll Need, everyone else pass.` The pick passes and everyone passes: the next in line is told to loot it from
  the boss (not the enchanter); someone else wins it: they're asked to trade it, and until they do they're out of
  every epic. No officer with GHCLabs in the raid: one copy says epics are main spec rolls tonight. Officers' Why
  marks raiders with no addon; People lists the longest dry spells.
- **Raid-Helper** (v1.8, Officer › Roster › **Raid-Helper**, or `/ghc rh`): paste the event's web link and the
  window hands back its data link (`raid-helper.xyz/api/v4/events/<id>`); open it, select all, copy, paste. Each
  sign-up's Discord account is matched to a character once (a saved link, the same name, a likely one of the same
  class, or the officer's pick) and the links are shared with the officers, so from the next week a paste builds the
  roster in one step. Officers, tanks and healers are spread out, the rest go by standing, whoever doesn't fit (or
  Raid-Helper benched) is on the bench; it's shared at once, the raid's start shows in everyone's own time, and
  guild chat gets one line (`GHC: the Hyjal Summit roster is up...`).
- **Gear and enchants** (v1.8 as Came geared; v1.11 all season): 5 points all season, plus 15, 15 and 5 taken from
  Waiting in the first three raid weeks (nobody has waited yet). Each gear slot and each raid enchant counts. A slot's
  credit goes by how close your piece really is to your spec's #1 realistic pre-raid pick, not its place on a list:
  within 3% (by the lists, or by its stats: raid gear that beats it included) a full slot, within 8% three quarters,
  anything else on the lists half. Leveling enchants count half. Home shows it in Waiting's place in the launch weeks,
  and in Prep's place after them when it's what you're short on.
- **The clarity batch** (v1.11): How it works says what every part gives with this week's exact numbers, shows three
  worked examples (a newcomer and a veteran; 2nd vs 1st BiS; their BiS vs a big upgrade) run through the real score,
  says plainly that it's fixed math, not AI, and copies the rules for Discord. After every call **everyone** can press
  Why on the loot window: the raid lead's copy sends every candidate's points (`XR`), so raiders see what officers see:
  who beat whom by how much and the biggest difference, every candidate's points (which add up to their score), and
  Copy for Discord for answering a dispute. My loot says what decided each call. **My picks**: on the BiS tab, click
  the piece you really use (a tank's mitigation piece, a hit-cap piece); within 8% of the #1 it counts in full, else
  once an officer OKs it (Officer › Advisor lists them). **Tier**: the piece that gives you your 2-piece bonus counts
  as at least a 2.5% upgrade. **Healers** each have their own stat weights (Forever guides), **bears** value armour
  and defense and never block or parry. A raid epic nobody can use: main spec roll, and if everyone passes it's
  disenchanted for the guild bank (tier crafting needs Malleable Essence from Barrow Deeps and Hyjal items).
  On the BiS tab, another spec's list says whose it is with **Back to my spec**, **Enchants** lists every slot's
  recommended enchant on one screen (on your own spec: which you have and what each is worth), and the doll marks
  your slots that are missing their enchant. **Gear points** (your own spec; Me's Gear row opens it) lists every slot
  and enchant with what it adds to Gear and enchants and why (the #1, within 3% on the list, by its stats...), when
  your gear was last sent, and **Share my gear now**. Your own copy now follows a gear change in 3 seconds (it used to
  wait until the gear was sent: a minute, up to 10).
- **Tonight's wins, shared** (v1.8): the lead's copy tells the raid each win; a copy that joins or comes back asks for
  tonight's wins, so an officer who stepped out can't hand someone a second epic. Loot calls go ahead of other
  addon messages (a roster or a batch of names can't hold up a call).
- **The recorder** (v1.8, right-click the minimap button since v1.9, or `/ghc record`; a red REC on the minimap
  button and the loot window while it's on; stopping says to /reload to save it): play as usual; what the game does with loot rolls, loot history, our
  messages and errors goes into the saved data. `python3 tools/test/replay.py GHCLabs.lua` says where Forever
  differs from the tests and plays it back through the addon. (v1.10) It also keeps who's in the group and who of
  them runs GHCLabs, the guild's names, every number the meter gave after each boss, and every click on our Need /
  Greed / Pass with whether the game took it (no word from the game in 3 seconds: a chat line says to use the
  game's roll window, and the buttons come back). Healer duty runs on dungeon bosses in practice mode.
  **Automatic until Dec 17** (v1.10): it records by itself in a group inside a dungeon or raid, or in any raid
  group, and pauses when that's over (never solo); stopping it by hand keeps it off until the group's over;
  `/ghc record never` turns the automatic one off.
- **Gear updates** (v1.10): the guild hears your gear once it's sat still for a minute out of combat; new loot goes
  then, swaps between gear it's already told about at most once every 10 minutes (recordings showed 30+ an hour).
- **The raid simulator** (v1.8, `tools/test/raidsim.py`): 16 copies and 4 raiders without the addon over whole
  nights, messages arriving late, raiders dropping, officers leaving mid-roll, Not for me, wrong winners: every copy
  must agree on every call, one copy announces it, nobody gets a second epic while others could use one, no errors,
  no lag. `--nights 20 --seed N` for a long run; `--forty` (v1.10) for Onyxia: 24 copies, 8 guildies without
  it and 12 pugs (Open mode by itself, then Core as an officer would switch it). (v1.10) Its fake game follows
  Forever's rules strictly: 10 messages a prefix then 1 a second (refused past that), nothing over 255 characters,
  nothing during a boss, whispers reach only "First-Last", everyone has a last name and two players share a first
  name, `time()` in whole seconds, the bind popup on Need, and the loot history filling in over several updates.
- **From other addons' code** (v1.10, Gargul, DBM, BigWigs, the game's docs): Forever names are first + last and
  first names repeat (we key by first name unless two share it, then both by full name); whispers go to
  "First-Last"; the game's message limit (10 a prefix, then 1 a second) with refused messages sent again and loot
  calls on their own prefix (`GHCLabsC`); messages over 255 characters go in parts; Need from our window answers the
  bind popup and hides it; officers' copies turn the combat log on in raids for Warcraft Logs (with Forever's
  retry; `/ghc combatlog off`).
- **From the first real recordings** (v1.9): Forever writes names as "Name Realm" (a space), even our own in the
  loot history and addon messages, so a copy counted "Grimbear" and "Grimbear Deathhoof" as two people; every name
  is the first word now, saved names are fixed once at login, and whispers use the full name the game gave. Item
  links are coloured `|cnIQ4:` (quality number), not `|cffa335ee`. A roll lasts 3 minutes, `roll` is only in the
  loot history once someone has rolled, and `CANCEL_LOOT_ROLL` comes the moment you roll.
- **The loot window** (v1.9): GHCLabs in its title; Need / Greed / Pass under the call (the game's roll from there;
  Pass when it's yours, or before the call, gives it to the next in line: "Not for me" is gone). In a group or
  with no officer it says who's #1 by the score and the next two. The one to press glows.
- **Looks**: Cozy, Classic, Dark under Settings, or `/ghc look dark`; the first time the window opens, one chat line
  says so.
- **Launch reset** (v1.8, a guild leader: People › **Launch reset**, or `/ghc launchreset`): clears loot history,
  waits, passes, second-place nights and everything from test sessions on every copy; copies that are offline clear
  when they next log in. Specs, rosters, officers, stars, wishlists and settings stay.
- **Officers:** the guild's top two ranks always; they make anyone else an officer on People (shared, and only
  taken from a leader).
- **Core and Open:** with anyone from outside the guild in the raid it's Open by itself: no calls, everything
  tracked, soft reserves (softres.it paste) and hard reserves.
- **Parked** (in the code, switched off): Tonight (the loot window does raid night), the Bring page (on Me now), the old role lines (a spot in line), stars and silver, the star editor and
  Loot table, class and spec chips, wishlists, the advisor's fairness questions and learning hint, the profile
  card, Who's next.
- **Raid mats, the guild bank, disenchant on all-pass, raid roles:** each a switch, on.
- **Hybrid specs:** Fury-prot, Ret-prot, Holy-prot, Smite, Elehance and Frostfire, with MythicSim's BiS and weights.
- **Practice mode** (`/ghc practice`, for test sessions): drops anywhere are recorded (marked practice) and greens and
  blues count as epics, so a raid group on open-world mobs can play a whole loot night.
- **Test mode** (the Test button, or `/ghc test`): a made-up guild of 25 raiders on every screen over 8 raid nights,
  their gear, hit, prep, parses and attendance, raid times, the last raid's drops, all three rosters, raid roles,
  raid mats, two made officers; and buttons that play an epic, a close call, a roll-off, three drops at once, a
  blue, an all-pass disenchant, a ready check, a boss kill, two 10-man groups, a pug raid with soft reserves, a fix
  line, raid mats, or a whole raid night; **Show me every screen** walks through every page by itself. Nothing
  reaches the guild or the raid; End test puts your real data back. One button there does reach people: **Message
  check** (also `/ghc comms`): type a line and every GHCLabs copy in the guild shows it in chat and answers "got
  it"; **Who has GHCLabs?** gets every copy to answer with its version.
- **Officer tab open to everyone, for now** (the `officerForAll` switch): raiders can look at it, marked VIEW ONLY;
  only officers' buttons do anything, and other copies only take officers' changes anyway.
- **The raid's memory:** after every boss kill each copy reads its own DPS/HPS from the game's meter (guild
  parses); at every boss pull each copy notes whether you came prepared.
- **Looks:** Cozy (the default: warm browns and gold), Classic, Dark.

- **Install:** WowUp → Get Addons → Install from URL → `https://github.com/PetcoWoW/GHCLabs`, or the CurseForge
  app from the project's link (an unlisted project: it updates like any addon once CurseForge's review passes)
- **Open:** the minimap button (the treasure chest) or `/ghc` (`/ghc reset` puts the window back in the middle)
- **What it sends:** a hidden hello (name, class, level, spec, version) to the guild when you log in and to the
  raid when you join one, your wishlist, and how ready you are for the next raid; officers' copies also send the
  raid times, stars, lists, prep and BiS picks. Never during a boss fight (Forever blocks addon messages then;
  they wait). The only chat lines are the loot calls on a raid night. Loot needs nothing sent: every copy sees
  the rolls in its own group.
- **Saved data:** `GHCLabsDB` (the raider list, the drops, the kills, the shared settings, wishlists, the window).

## The robots

- **Release** (`.github/workflows/release.yml`): every push to main is checked, then published for WowUp and
  uploaded to CurseForge (the `CF_API_TOKEN` secret and the `CF_PROJECT_ID` variable; skipped without them).
- **BiS lists** (`.github/workflows/bis.yml`): every 4 hours, wowtbc.gg's Forever BiS lists into `Data/BiS.lua`
  (`tools/bis/build.py`), with MythicSim, WoWSims, the fit profiles, the raid loot tables and our parses. (Update 21)
  It no longer releases: what changed waits on the `data-next` branch and the note on issue #1 lists it. Jay
  comments **/ship** to OK it (`data-ok.yml`, the repo owner only); **Data ship** (`data-ship.yml`) sends the OK'd
  data out Tuesday at 8:43 AM Pacific, before the week's first raid night, in one release. The numbers don't move
  the rest of the raid week, and parses alone never start one. A release its checks stop says so on issue #1. Items in `tools/bis/extra.json` (ones 2+ other
  BiS lists agree on that wowtbc.gg doesn't list) go on the end of their slot's list: a good option, never the #1.
- **PvP gear and the rank ceiling** (Update 4.1): Forever raises the highest reachable PvP rank week by week (rank
  14 from about week 10). The robot leaves titled PvP gear above this week's ceiling off the lists (`tools/bis/
  extra.json` "pvp": season start and ceiling by week; set "cap" to pin it) and each slot counts from the best item
  left. It comes back by itself as the ceiling rises. The untitled Premier pieces (the Honor set, no rank) stay.
- **BiS cross-check** (by hand): `python3 tools/meta/crosscheck.py <meta-raw folder>` compares wowtbc.gg with
  MythicSim, Timesaver, EpicCarry, Kami Labs and RankedBoost (saved by the raw-pages robot; Mobalytics blocks
  robots, Icy Veins and Skill Capped have no Forever lists yet). Dec 7: MythicSim's picks were on wowtbc.gg's list
  87% of the time, the other sites 43 to 63% (they disagree with each other just as much); most of the items they
  added are the crafted Tier 1 sets and item level 65 crafts, which need raid materials and aren't pre-raid.
- **MythicSim** (the same daily robot, Update 3): `tools/sims/fetch.py` reads mythicsim.com/wow-forever's stat
  weights, pre-raid BiS and talent builds into `tools/sims/mythicsim.json` (`--from DIR` reads saved pages), and
  `tools/sims/build.py` writes `Data/Sims.lua` from it. A spec whose page doesn't read keeps yesterday's numbers;
  under 80% read cleanly and nothing is written, the run goes red and wowtbc.gg's lists still ship.

## The simulator

`python3 tools/sim/run.py . --runs 1000`: plays a season of raids (25 raiders, Barrow Deeps and Hyjal every week)
through the real rules and checks it against its fairness targets. `--set SHORT=0.4,BONUS=4,REAL=4` tries other
numbers. (Update 21) It runs exactly what ships: the shortlist, sit-outs, the bonus with the prep gate, named-and-passed
halving, lost rolls adding a night, and the officer's call (officers roll it among everyone it really helps). The
roll-off and enchant targets went with the score; new ones: a roll has 2-4 names, the officer's call stays under a
quarter of epics (watch), and in the launch weeks grinders win their fair share of the epics both want.

(v1.11) **The audit.** What drops now follows Classic's 603 boss epics (36% wanted by nobody, the rest by their line
of work and as often shared between lines as Classic's items were); late joiners' nights before they joined no
longer count as missed; the runner-up's extra night is in; seasons are repeatable. Raiders have personalities
(loot-motivated, parse-focused, new players who get better each week, casual) and a frustration level from the loot
psychology study (a lost upgrade stings, more when the winner came less and waited less, half when it was a fair
roll-off). New targets: nobody starved (a late joiner gets at least half their role's rate), every role's droughts,
enchanting pays but no more than 1.15x, gaming doesn't pay (the same season with one raider passing on small
upgrades to keep their wait ends no better geared), and every loss that looks unfair has an answer. The frustration
lines are *watch* items until real raid nights can calibrate them. Two old targets were set on the old, even drop
mix and are re-based with the reason in `run.py`: efficiency 75% to 70%, and the launch weeks "at least as much" to
"within 5%".

## The guild test (v1.11, Dec 4)

- **Guild ranks** are read by name: a rank with "Officer" in it makes officers (the top two ranks always are);
  "Raider" and "Trial" are core and go on the raid lists by themselves ("Trial" also tags Trial); other ranks
  only when an officer places them; "Alt" or "Bank", and anyone under max level, never by themselves. With no
  Raider or Trial rank in the guild, everyone at max level who isn't an alt counts.
- **Ready:** Me's Next raid card shows what's left for you (spec locked, gear seen, raid enchants, up to date).
  Officer › People has the guild's count and **Copy for Discord**: who still needs to install, update, lock their
  spec, log in for their gear, or enchant.
- **Error reports:** a GHCLabs error on anyone's game reaches the officers (each once per session, ten at most),
  listed on Officer › People and in the Discord copy.
- No made-up loot for raiders: Barrow Deeps and Hyjal fill in from our own kills (the old stand-in tables only in
  test mode); Onyxia keeps its real table. The Officer tab is officers-only again; test mode stays open to everyone.
- **The test summary** (Extra/UI9.lua, until Dec 17, nothing to switch on): saved in everyone's own GHCLabs.lua
  and never rolls over. Sessions and minutes, version, look and text size, how ready they were, their rank;
  message health (sent, failed, waited on the game, received by kind); lag (any moment our code held a frame
  past 16 ms, the 10 slowest kept); pages opened and features found (Why, How it works, Gear points, Enchants,
  My picks, Copy for Discord); seconds from a drop to a Need/Greed/Pass click; AFK nudges; enchant ids MythicSim
  doesn't know; items with no readable stats; the guild's ranks as Forever names them.
- **Feedback:** a button at the top of the window (or `/ghc feedback`, or `/ghc feedback the text`): one line,
  Send. Kept in their file and sent to officers online with the version and page, on Officer › People and in its
  Copy for Discord.
- **Sending the file:** `/ghc file` shows where it is and saves it now (a reload). Raiders can't stop, wipe or
  turn off the test's recording by accident (officers still can).
- **The report:** `python3 tools/test/analyze.py <folder of everyone's files>` reads them all at once.
- Eight empty spare files in the .toc, so later fixes don't need a game restart.

## Update 2 (Dec 5)

- **Version numbers:** one plain number. 2, then 2.1, 2.2 for hotfixes; 3 for the next feature update. The daily
  data robots keep the number ("2 (data Dec 7)" on CurseForge); a hidden build stamp (`## X-Build`, written by the
  release) still tells who's out of date. Anyone on an older number gets one short chat line per login: update in
  CurseForge, remove GHCLabs from WowUp, feedback to the Discord or Petco.
- **No files needed:** everyone's test summary (Extra/UI9.lua) whispers itself to the officers online, at most every
  15 minutes and never in a fight; an officer's own GHCLabs.lua then holds the guild's (`testFrom`), and
  `tools/test/analyze.py` reads it. Error reports carry the last events before the error.
- **Dungeon practice** (Extra/Spare1.lua, until Dec 17): in a 5-man dungeon, blues and epics show in the loot window
  as practice: the score's top 3 and Why, "roll as your group agrees", nobody told it's theirs. Off again on leaving
  (the test recording stops then too).
- **Main users first** (Extra/Logic8.lua, Advisor.Tiers): tank gear (defense, dodge, parry, block) goes to tanks:
  main tanks, then off-tanks, then other tanks (officers tag them as raid jobs on Officer › People); spell items to
  casters and healers, with paladin tanks in that pool (no more tanks-first); physical items to physical specs;
  melee weapons to melee before hunters' stat sticks. A later group only gets it when nobody earlier gains 5%+.
- **Healer parses:** healing done against the guild's healers, like damage for everyone else (tanks keep half the
  spread). The old duty grade stays as the hover's detail.
- **Officers edit the BiS lists** (Extra/Spare2.lua, Edit on the BiS tab): make BiS, move, remove, add by item ID,
  change a slot's enchant. Edits sit on top of the robot's list, go to everyone, and feed the loot score, Gear and
  enchants and the tooltips. A slot the robot changed since shows it; Back to the robot's list takes theirs.
- **Party tooltip:** in a party, gear tooltips say whose top 5 BiS it is (2.1: only on real gear, and only when it's
  someone's; nothing on quest items, junk or anyone else's gear).
- **Robots:** Warcraft Logs checks weekly for Forever and opens an issue when it's there; the raw-pages robot
  (tools/meta/snapshot.py) saves wowtbc.gg's and MythicSim's pages on the meta-raw branch for the data readers.
- Fix: opening the window mid-fight no longer raises ADDON_ACTION_BLOCKED (the stars' click pass-through).

## Update 21 (Dec 24): one system, the officer's call, less to keep up

The full list is `docs/UPDATE21.md`. In short: the 100-point score went and the roll is the whole system (above); no
nights of waiting and no attendance rule, and the roll's bonus is prep (+20) and gear (up to +20);
the officer's call for items GHCLabs can't place; data goes out once a week, Tuesday morning, after Jay's OK; the
guild bank, Raid mats, Raid-Helper, the Roster page and comp planner, and the guild test's leftovers went; the
recorder is by hand only and slimmer. Some sections below describe features that have since gone: the update notes
say when.

## Update 18 (Dec 12): the master-loot roll, the PvP roll, and Call the raid

Jay, Dec 12: the advisor isn't the decider any more, it's "a very smart tool" that says at a glance who could use a
drop and why. Loot is on master loot, so nobody gets a Need/Greed window: the advisor suggests who rolls, officers
approve or edit, only those people roll, and the raid hears the result. Plan: docs/UPDATE18.md.

- **The officer's card** (master looter, on opening a corpse with an epic; any officer: `/ghc roll` + the item):
  the advisor's shortlist (everyone at least half as good as the biggest upgrade, or BiS), each with their waiting
  bonus and why, an X to take them off; who sits out (won a purple tonight or last raid night); everyone else who
  can use it and the pugs, a tap to add. Pugs are never listed or scored and roll with no bonus.
- **Start roll** posts one raid chat line naming who rolls (20 seconds). The listed raiders with GHCLabs get a
  Roll / Pass bar. Rolls are read from the game's "/roll" lines: listed names only, first roll only.
  **+5 per night waited** goes on each roll (the fairness simulator: about as fair as before, fewer loot-chasers
  fed up than a plain roll). A tie rolls off.
- **Give to the winner** hands it over through master loot and posts "Love takes X (88 + 10 waiting = 98).
  Grats!". Give to… is the officers' override. Raid chat lines only ever go out on an officer's click.
- **The PvP roll:** an item that's mostly stamina, has no tank stats and is nobody's real upgrade is flagged; an
  officer flips it to a PvP roll, open to every spec that uses its stats, no bonus. A PvP win counts like any win.
- **Call the raid** (Officer › Roster): a line to everyone online with GHCLabs, as a banner at the top with the
  ready-check sound and Coming / Late / Can't tonight; the answers come back to the officers. Officers only, once
  every 5 minutes, never in combat, gone after a minute. Settings: Raid call banner, Its sound.
- The roll's and the call's messages ride the urgent lane, so a 20-second roll never waits behind roster updates.

## Update 17 (Dec 12): pieces worth it for their effect, and the mug

Forever's raid gear is mostly small stat steps (Jay, Dec 11: "the gearing is really bad"); a third of the raid drops
earn their keep with a proc, an on-use, a bonus only inside the raid, or a bonus against one kind of creature. The
advisor judged on stats alone, so it called those "not an upgrade" and sent them to disenchant. The fairness
simulator's horizontal-gear world: letting them stay in was the only change that helped (gap between full
attenders 1.89x -> 1.71x, epics used per night 0.49 -> 0.53).

- **The robot lists them** (tools/fit/build.py, in the data run): every epic with an effect in WoWSims' item data,
  as FT.FitData.effects in Extra/Spare15.lua (1 a proc or on-use, 2 a bonus in the raid's zone, 4 against a creature
  type). 284 epics; 66 of the 208 Barrow Deeps and Hyjal drops. New ones are picked up by themselves.
- **The advisor keeps them in** (Advisor.HasEffect): a raider the item fits stays in line even when its stats aren't
  an upgrade for them; the upgrade part gives it nothing, so Waiting and the rest decide. Why says "in for its
  effect", and the summary says when the pick got it for its effect.
- **A new logo: the mug.** The game's own INV_Drink_03, brightened and its dark border trimmed (as Wolf does its
  wolf), in media/logo. It shows on the minimap button, in the window's header and in the addon list, replacing the
  plain brown box. tools/curseforge/banner.py makes the CurseForge banner and square logo.

## Update 16 (Dec 11): parses out of the score, Warcraft Logs for officers, no leaderboard

Warcraft Logs opened WoW Forever (forever.warcraftlogs.com) and the guild's first logs went up. Reading them, Jay
(Dec 11): logs can't judge healers, can't see who the raid leader told to kick or CC, and one bad week drags for a
month; in a 10- and 20-man friend guild, loot should follow what raiders control. The robot may write the logs
into the repo ("just a project for guild members").

- **Parses are out of the score.** Its 10 points went to Waiting (now 30). The fairness simulator, 600 seasons:
  every target met (the old weights missed one: the best-looted regular got 1.50x the least, now 1.41x), the longest
  dry spell for an every-week raider 3 nights instead of 4, unfair-looking losses 1.6% instead of 2.6%. Weights an
  officer saved with Parses in them give those points to Waiting. "parse" stays in the list at 0 so older copies
  still read the calls this one shares.
- **Chase items** (a legendary's parts, the best trinkets) now go by the nights put in: Waiting 30, Attendance 30,
  Upgrade 20, BiS 10, Prep 10 (were Parses 30, Attendance 15).
- **The Leaderboard is parked** (off the tabs; Data/Extra3.lua brings it back): rare specs and hard bosses skew it,
  and it ranks friends against each other.
- **Warcraft Logs, officers only.** The data robot (tools/wcl/parses.py, twice a day) reads every kill the guild
  logged in Barrow Deeps and Hyjal over 5 weeks (never Onyxia) into Extra/Spare16.lua: each player's percentile
  against their own spec (healers: healing). An officer opening a raider's card sees their last kills, and an orange
  line when a damage dealer averages under 10 for their spec over 8+ kills. Tanks and healers are never flagged.
  Names: Warcraft Logs writes "First Last"; a first name matches only when one logged player has it.
- **Reading one night** (tools/wcl/forever.py, the "Warcraft Logs (our logs)" action, by hand): fights, parses, gear,
  deaths, buffs, damage taken, as a private run download.

## Update 15 (Dec 10): who an item is for, learned from the gear

After the first Barrow Deeps night the advisor gave a plate healing item to a warrior, a tank shield to Enhancement
and a spell power item to a hunter: it judged by upgrade size, and its idea of "who uses which stats" was too loose.
Jay, Dec 10: much stricter, by the stats each spec actually uses; the weights come from the gear its BiS lists and
sims pick, never hand-taught; armour type isn't a rule (Resto Shamans wear cloth, warriors leather).

- **The fit engine** (Extra/Spare14.lua). Every spec has a profile: the share of its gear's stat budget in each stat,
  what it looks for in a weapon, and how often it wears each armour type. A drop's fit for a spec = how much of the
  item's budget that spec uses (stats its gear never carries are wasted), with how closely the item matches its
  gear's shape breaking ties and armour type a light tiebreak. Wasting more than 40%: not for them.
- **Main users first:** the best fit in the raid (50 or more) and every spec within 85% of it. Only they're scored;
  everyone else is out with how much of it their spec would use. **Nobody here it's for: disenchant** ("it's a Holy
  Paladin item and nobody here plays one"); anyone can still roll. Main tanks still come first on tank gear.
- **Only game facts are written by hand:** what each class can equip (a mage can't wear mail), which spell schools a
  spec casts, that only tanks use block value, that every avoidance stat does a tank's job, that crit and haste help
  every heal and spell, that not being dodged helps every melee attacker.
- **The fit robot** (tools/fit/build.py, in the twice-daily data run): reads each spec's wowtbc.gg lists (both
  pre-raid phases, top 5 per slot) and WoWSims gear, takes every item's stats from WoWSims' Forever item database,
  and runs the engine file itself to learn the profiles (Extra/Spare15.lua). When raid-phase lists arrive, the
  profiles follow on their own. It leaves out what the game can't show (a shield's own block value, bonus armour).
- **Tested:** last night's five drops go where Jay said (Love, disenchant, Skitty, Biggay Wolf, Biggay Wolf), locked
  in the lab test. And a 40-man Naxxramas season (tools/fit/naxx.py, in the checks): the engine learns each spec only
  from its AQ gear and never sees a Naxx item; 88% of Naxx BiS pieces name their spec a main user; under 1% of drops
  go to someone with no use for most of it (the old way: 48%); raiders end with 23% of their Naxx BiS (old way: 9%).
  What it can't see: items worth their proc or on-use effect (Ashbringer, Kiss of the Spider), which need the raid
  BiS lists or an officer.
- **Onyxia is gone from the addon** (Jay, Dec 10): a 40 always runs its own loot system outside GHCLabs, and pugs
  would throw the numbers off. GHCLabs is for the guild's steady 10- and 20-player groups: Barrow Deeps and Hyjal.
  In any 40-player raid it records nothing and makes no calls (FT.Instance in Core.lua treats it as outside a raid).
  Onyxia's loot table, the roster's eight-group layout and soft reserves (only Onyxia used them) are off.
  Older notes below still mention Onyxia; that's history.
- **Prep: one of each, for everyone** (Jay, Dec 11). A pull counts when you have on a flask, a raid elixir that
  helps you, food, a Blasted Lands buff and a stone or oil; one of each is the minimum and more never adds points.
  Each pick is the spec's own from its WoWSims settings; tanks are asked for Flask of the Titans; a spec WoWSims gives
  no flask gets its role's (healers Distilled Wisdom, casters Supreme Power, physical DPS Forever's Flask of Natural
  Aggression). Ranged hunters aren't asked for a stone or oil. Flask of Petrification never counts as the flask.
  Food is 10 a night (in your bags; any Well Fed counts at the pull). The numbers live in one table (FT.PREP.need in
  Data/Extra1.lua). A pick nobody sells gets its closest variant that is sold (FT.PREP.offMarket: Soaring Pamplona ->
  Bat Hachee, Brilliant Wizard Oil -> Wizard Oil, Brilliant Mana Oil -> Lesser Mana Oil). At this morning's prices
  (Wolf, Alliance PvP; the Blasted Lands buffs priced as their quest parts) every spec's list costs 42-57g, the
  flask 37-41g of it (was 4-65g).

## Update 14 (Dec 9): consumables that count, both BiS lists, clearer slots, a real launch

- **Consumables, required and optional** (Jay, Dec 9). Required for your prep points: a flask for tanks and healers
  (1 in your bags), two elixirs that stack (2 of each), food (2), one Blasted Lands buff (Ground Scorpok, R.O.I.D.S.,
  Cerebral Cortex or Lung Juice: a category of its own in Forever, one at a time, stacks with elixirs) and a weapon
  stone or oil (2). At a pull, the Blasted Lands buff and a stone or oil on your main hand count with the rest.
  Optional, shown under them and lit when it's in your bags: a DPS flask, every Juju, sappers and explosives,
  potions, Demonic and Dark Runes, and the rest of your spec's WoWSims list. No points either way.
- **The WoWSims robot reads everything:** runes and tea, explosives, weapon stones, oils and poisons, and all three
  potions (it skipped those before), and says when a name matches no item. Survival Melee is gone: Survival is
  WoWSims' weave preset, and anyone on Survival Melee moves to Survival.
- **Gear counts by either list:** a piece's best place on Pre-raid or Pre-raid realistic decides it (top 3 on either
  is a full slot), and a slot says where it sits on each ("#3 Pre-raid, #2 Realistic: counts in full"). WoWSims' pick
  no longer pushes the others down a place.
- **BiS slots in plain words:** Full, 3/4, Half or None on each slot of your gear, BiS at the top when it's the #1,
  a red X for a missing enchant, and what each word is worth in points under the character. How it counts left the
  tab (Rules says it).
- **Officer tab:** names to nudge instead of counts ("Update: ... · Lock spec: ... · No GHCLabs: ..."); error reports
  only as a count to copy when there are some.
- **A real launch:** no Launch reset button. Each copy clears its test weeks once by itself, only if it has no raid
  kill recorded (a raid night before the update is never touched). Show the sample raid is gone from Settings, and
  each row's controls line up from one column.
- **Test for everyone:** raiders get the Test button too, with a few loot drops to watch the roll frame, the GHC line
  and the call; officers keep the whole suite.

## Update 13 (Dec 9): the raid item log

- **Every raid drop, kept:** each copy writes down every item that drops in a raid (Onyxia, Barrow Deeps, any raid):
  what it is (name, quality, slot, item level, stats) and which boss dropped it, kill by kill. It hears the game's
  roll window, the "X receives loot" lines (with who got it) and any corpse you loot yourself; a drop seen three ways
  counts once. Raids only: no practice, nothing in test mode, nothing sent to anyone, nothing trimmed.
- **Copy it out:** officers get a Raid item log button in Settings (top right), or type /ghc items. It's the list of
  items and each boss's drops, ready to send over and build into the addon as our own loot tables.

## Update 12 (Dec 9): real data only, WoWSims on top, less on screen

- **No made-up raiders or items:** everyone sees the real guild from the start (the made-up raid is only in test
  mode, or if you tick Show the sample raid in Settings). The calls and practice drops left from testing are cleared
  once, so the first real raid night starts clean; rosters, specs, gear, stars and lists stay.
- **BiS: WoWSims' pick is the BiS** in every slot (it was added at the bottom where it differed from wowtbc.gg's #1:
  173 slots), marked "WoWSims' pick", with wowtbc.gg's list under it. The #2 and #3 you see count in full.
- **BiS, simpler:** Show BiS now dresses your character in the BiS set (Try it on, Your gear and Only what I'm
  missing are gone). The strips under each slot, the ticks and the missing-enchant marks show (the icon hid them),
  "you wear" counts the BiS pieces, and a slot's compare text wraps instead of being cut.
- **Enchant tooltips:** hover an enchant on BiS for the game's tooltip of its scroll or kit (or its recipe).
- **Me:** Your last calls is gone (every call is on Raid > My loot); Your gear is there instead: every slot's icon and
  strip, the biggest gain left, and the enchants still missing. Click a slot to open it on BiS. Consumables' names
  get the whole width (the count moved up beside the kind), and "Up 4 points since last raid" has its own line.

## Update 11 (Dec 9): one job per tab, your gear slot by slot, and no #1 needed

- **Tabs:** Me (your score) · Raid (the raiders, next and last raid, My loot, Past nights, Guild bank: everything
  that was on Loot) · Leaderboard · **Rules** (how loot works and where you stand on each part: its own tab now, one
  click away) · Officer.
- **Me:** Your points shows all five parts (Waiting, Attendance, Prep, Gear, Parses), each with its bar and what it's
  made of; click Gear for your gear on BiS. Consumables is only what you bring (with the raid's reminder), the whole
  width. The Gear and enchants card moved to BiS.
- **BiS, slot by slot:** your own spec's character wears your gear, with a strip under each slot (green: counts in
  full, gold: part, red: nothing yet). Tick **Show BiS** to see the BiS pieces in every slot. Click a slot: what you
  have, the BiS piece, your points now out of the slot's, what the BiS piece and its enchant would add, and the
  enchant you're missing.
- **A #2 or #3 costs nothing:** the top 3 of your spec's list count in full, however far behind the #1. Within 8%
  of the #1 is three quarters, further down half, as before.
- **Bags count:** a listed piece in your bags counts like one you wear, so swapping to an odd piece for its effect
  doesn't cost you. WoWSims' picks are looked for in bags too.

## Update 10 (Dec 9): one honest online count

- **"Online with GHCLabs" is the same for everyone.** Raiders (top) and Me (bottom left) now count the copies
  running right now: yours plus every one heard from this session that's still online. Before, each copy counted
  everyone it had ever seen, so one raider could see more "have it" than "don't" and the next the reverse.
- **Data robot:** reporting after a data release no longer marks the run as failed.

## Update 9 (Dec 9): WoWSims first, and Me easier to read

- **WoWSims comes first** (github.com/wowsims/forever, the sims the class Discords keep; the data robot reads it
  twice a day with the others). For every spec WoWSims has: its gear set is the #1 each slot is measured against in
  Gear and enchants (and counts as BiS), its enchants are the ones recommended per slot, its stat weights score
  upgrades (MythicSim's where WoWSims has none: Feral, Mage, Warlock, Holy Paladin and the Resto healers), its talent
  build is the Talents page's (MythicSim's split is shown beside it when they differ, and every hunter spec has its
  own build now), and its consumables are your prep list: its first two elixirs that stack, its food and potion, and
  its flask for tanks and healers. An elixir WoWSims has your spec drink always counts for you at a pull.
  wowtbc.gg's lists stay as the reference for second and third picks.
- **WoWSims links:** BiS (top) and Talents (bottom right) have a WoWSims button: the link to that spec's sim, to
  copy and check it yourself.
- **BiS opens on your gear:** your own spec opens on what each of your slots is worth now; click a slot for its list.
- Fix: three elixirs' stats (Elixir of Cunning is Agility and Intellect; Sages and the Whale are Spirit), from
  WoWSims' item database.
- **Me:** Consumables (your Prep points) and Gear and enchants are two wide cards across the bottom. Consumables: four sockets two by two with each
  item's whole name, its icon, and where it stands (on you, in your bags, none, optional for you), then what the next
  pull does. Gear and enchants: the two strips with a legend (full, 3/4, 1/2), the easiest wins and the swap promise.
  Refresh sits next to Prep's title. On a short window the least important lines step aside instead of overlapping.
- **Next raid and Last raid moved to the Raid tab,** beside the roster.
- **Icons:** an item the game hasn't loaded yet shows its real icon (the game knows it before the rest), not a
  question mark.
- **BiS opens on your own spec** (the one you picked or locked in on Me) every time the addon loads, and follows it
  when you change it. Browsing another spec lasts until then.
- Fix: the Me page could redraw while it was still being built (an error the shot recorder caught).

## Update 8 (Dec 9): hybrids, and a bug check

- **Hybrids enter the loot pools their own stats say.** For Enhancement Shaman, Retribution, Shockadin, Protection,
  Ret-Prot and Holy-Prot Paladins, the top 3 "pool stats" in MythicSim's weights (each worth at least half the best
  one) decide the pools: Strength, Agility, attack power (physical); spell power, Intellect (caster); healing, mp5,
  Spirit (healer); block, defense, dodge, parry (tank). Enhancement and Ret: physical and caster. Protection:
  tank, caster and physical. They're no longer "not for their spec" on those items, and they stand with the main
  users. Hunters stay physical. The pools follow the weights as the data robot updates them. Armour type still
  applies (plate for paladins, mail for shamans).
- **Bug check fixes:** an elixir or flask the game hadn't loaded yet at login never counted that session (it's asked
  for again now, until it answers). The Points you control panel listened to all 40 raiders' buffs (now only yours).
  A raid zone named a little differently ("Mount Hyjal") would have gone unrecorded (one word each matches now).
  Roster changes while the test recording runs take one snapshot, not one each.

## Update 7 (Dec 9): raid night

- **Raid chat is off unless an officer turns it on** (Settings, Loot call). The calls, grats lines and "no officer
  here" line read as the addon typing at random when the raid isn't all on GHCLabs. Turn it on for nights when
  everyone has it and the guild is using it for loot.
- **Test mode: officers keep all of it.** Raiders get "Try a loot drop" (Settings, Try it out): an epic, a blue, three
  at once and a roll-off, on the game's roll frame with what GHCLabs says about it. Nothing reaches anyone.

## Update 6 (Dec 9): points you control

From here on every update is a whole number.

- **Points you control (Me):** the Bring card is now a panel for the two parts of your points that are only about what
  you bring. Prep shows four sockets (flask, two elixirs, food), lit when it's on you or in your bags, and what the
  next pull does to your Prep. Gear and enchants shows two strips (gear, enchants, counted in halves) and the easiest
  wins, each with the points it adds. Refresh (top right) reads your bags, buffs and gear again; it also happens by
  itself when they change. The numbers are the loot score's own: nothing is scored differently, only shown.
- **Prep by role (Wowhead's Forever guides):** a flask is needed only by tanks and healers. Everyone else's is
  optional and counts the same either way (the Natural flasks can't be made yet). A pull counts with two raid elixirs
  that help your spec and food (any Well Fed).
- **Elixirs counted by stat (Forever's stacking rule):** two elixirs only count as two when they give different stats;
  two Strength elixirs count once, and only one 2% crit counts. Juju Power, Juju Might, Firewater, Greater
  Strength, Greater Agility, Cunning and the other Wowhead alternatives all count, not only the Best pick.
- **The raid's "bring this too":** a reminder in the panel's title row (Onyxia: 2 Greater Fire Protection Potions),
  never points.
- **Enchants:** Minor Haste (931) counts in full (it was on the half list by its name). The best enchant you've had in
  a slot this past week still counts, so wearing an unenchanted fire resistance piece for one fight costs nothing. The
  BiS tab says any raid enchant counts in full, a cheaper one too.

## Update 5.7 (Dec 9)

- Fix: test drops showed nothing in 5.6. The stand-in is made from Forever's roll frame template, which brings
  Blizzard's own roll scripts; they reached for a real roll's buttons and errored. They're switched off on our copies
  (they're for real rolls only), and the button box they expect is there.
- If a stand-in or the answer panel ever can't be drawn, it falls back (the 5.5 build, then the full window), so a test
  always shows something, and one chat line says what couldn't be drawn and why.
- Long item names on Tonight's list end in "..." to fit, instead of running out of their row.

## Update 5.6 (Dec 9)

- **Built from WoW Forever's own roll frame:** Forever uses the modern loot-toast roll frame (Blizzard's
  GroupLootFrameBaseTemplate, 277x67; Forever's interface code: github.com/Gethe/wow-ui-source, branch forever), not
  the classic one. The test drop's stand-in and the answer panel are now made from that template itself, so the art is
  the game's: the toast background and edge tinted by quality, the 34x34 icon in its quality border, and Need / Pass /
  Greed with the toast's own icons where the game puts them. (If the template were ever missing, the 5.5 build stays as
  the fallback.)

## Update 5.5 (Dec 9)

- **Test drops look exactly like the game's roll frame:** rebuilt to Blizzard's own GroupLootFrameTemplate (243x84;
  the empty slot ring and 34x34 icon; the name on the merchant label plate; Need dice and Greed coin at 32x32; Pass as
  the red X in the corner; the yellow timer in the skills bar frame; the gold border and dragon for bind-on-pickup).
- The answer panel sits inside the roll frame's thick gold edge (its words padded to it), as tall as the frame.

## Update 5.4 (Dec 9)

- **The full loot window in the game's loot style:** the roll frame's dark see-through box and gold edge, in every look.
- **It opens where you clicked:** right above the roll frame its answer sits on, not at the top of the screen (a spot
  you dragged it to is for when there's no roll frame).
- **The real roll frame, measured:** the first real roll each session saves the game frame's size and every piece on
  it (icons, buttons, name, timer: size, place, texture, font size) to the saved file (rollShape), so the stand-in and
  the panel can be matched to it exactly.

## Update 5.3 (Dec 9)

- **Test mode looks like a real drop:** a test drop comes up as a stand-in for the game's roll frame (icon, name, Need /
  Greed / Pass, the timer, marked TEST) with the answer on its edge, the same as a real roll. Click the answer for the
  full window. (Before, test drops had no roll frame to sit on, so they still opened the full window.)

## Update 5.2 (Dec 9)

- **Quiet in pug raids too:** a raid with anyone from outside the guild shows nothing at drops (the game's roll frame
  is left alone), as a 5-man with anyone not running GHC Labs already did. Practice drops in a pug group are quiet too.
  An officer who sets the raid's mode by hand (Officer tab) turns it back on for that raid.
- **The game's roll frame, whatever it's called:** the panel finds the frame the game shows for the roll by the roll it
  carries (and hooks the game's own roll frame as it opens), not only by the classic frame names. What it found for
  the last 10 rolls is kept in the saved file (rollDiag) to check against.

## Update 5.1 (Dec 9): clean-up

- **Less lag in a raid:** a burst of messages (40 hellos at the start, a roster share) redraws the window once instead
  of once per message.
- **Lighter:** about 550 lines of code nothing used anymore are gone (old widgets, the bottom tabs, old How it works
  tables). How it works says the answer now shows on the game's roll window.
- **Faster checks:** the full suite runs in about 2 minutes (was about 27): the test world remembers sizes like the
  game does, its clock only walks frames that animate, and the checks run side by side on every core. A push that only
  changes the tests no longer makes a release.

## Update 5 (Dec 9): out of the way

- **The answer sits on the game's own roll frame:** a small panel on its edge, in the frame's own border, says who
  it's going to and where you are ("#1 Sarge · You're 4th", "It's yours · Click Need", "Hold your roll"). Hover it
  for the top three; click it for the full window. The full window no longer opens by itself on a roll (officers
  still get it when a close call is theirs to make; Settings › Loot rolls › "Full window on every roll too" brings it
  back for everyone who wants it). Closing the full window leaves the answer on the roll frame.
- **Quiet in pugs:** in a 5-man with anyone who isn't running GHC Labs, nothing shows at drops and the game's roll
  frame is left alone. With only GHC Labs users it's all on. Raids keep their rules (guild raid on; anyone from
  outside the guild: Open mode). Joining a party says hello to it, so other users (guild or not) are known.
- **One key in:** Key Bindings › AddOns › GHC Labs: open or close it, and "Where do I stand (Me)". Settings › Window ›
  "Set suggested keys" sets Shift-G and Ctrl-G where nothing else uses them.
- **Back where you were:** it reopens on the tab you left (across reloads too); after 30 minutes away, on Me.
- **No hitch on the first open:** the window builds quietly a few seconds after login (never in a fight).

## Update 4.1 (Dec 8)

- **Cozy is the default again** (the paper was too harsh against the dark box): whoever Update 4 moved goes back once.
  Cozy classic stays in Settings, softer (dimmed paper on a warm dark grey), with its tabs back on top.
- **Why, shorter:** one line per candidate (name, a bar of the parts, the score), the top three; Everyone shows the
  rest. Hover a line for its points, how it ended for them and their notes. The key is real colour squares (the
  game's font has no "■": it drew a random shape).
- **Talents for any class:** the BiS page's class icons and specs, so officers can check anyone's build.
- **Roster:** Barrow Deeps and Hyjal only. Onyxia is a pug raid set up in Discord's Raid-Helper.
- **Festive touches from Dec 1** (were Dec 15).
- **Updates without a restart:** the game reads new files and the .toc only when it starts, but a /reload reads
  files it already knows. So this update adds room to grow, after which an update needs a /reload, not a restart:
  `Version.lua` (the release writes the number and build there; the .toc's are only read at game start),
  `Extra/Spare9-16.lua` (empty code files) and `media/Spare1-8.tga` (empty pictures for later art). The
  out-of-date line says to /reload after updating.

## Update 4 (Dec 8): Cozy classic

- **A new look, and the default:** the game's plain tooltip box (see-through black, a thin grey edge, white and gold
  text, plain buttons), with parchment for what you read. Everyone on Cozy moves to it once; Classic and Dark stay for
  whoever picked them. Settings › Look (or `/ghc look parchment`) switches.
- **Main window:** the guild crest breaks out of the top left corner, and the tabs hang off the bottom edge like the
  character sheet's (more room in the header). Your next epic is written on parchment: ink, red-brown headings,
  pen-hatched bars.
- **Loot window:** the call is a parchment note with a wax seal; Need, Greed and Pass carry the game's dice, coin and
  X; Why opens as a parchment sheet with hatched bars. Names and coloured words keep their hue, darkened to read on
  paper.
- The festive touches carry on (the hat sits on the crest).
- New files in media/: the parchment and its torn edges, the seal and the hatching (drawn for GHCLabs), and Alegreya
  (SIL Open Font License, media/Alegreya-OFL.txt) for ink. New files show after the game restarts; until then the
  paper is plain parchment colour and ink uses the normal font.

## Update 3 (Dec 7)

- **Pause** (Extra/Spare3.lua): Officer › Roster, "Pause: plain rolls tonight" (or `/ghc pause`, `/ghc resume`).
  No loot calls until 6am, one raid line ("plain rolls for the rest of tonight, main spec over off spec"), and every
  raider's loot window says who paused it. Only officers' pauses count.
- **Test panel for officers only:** raiders no longer see the Test button (they still do while test mode runs).
- **Launch reset** moved to Settings (officers, until it's been pressed), with a reminder on Officer › People.
- **Passes show:** Not for me or Pass on a real upgrade (10%+) warns first: "Passing this resets your Waiting, like
  winning it." Each raider's passes (last 30 days, real ones and small ones) are on People and in Why, so officers
  can spot the nice guy and the absent raider.
- **BiS › How it counts:** a small card on how the lists and gear choices weigh: the order, what counts in full or
  in part, your own pick, and the BiS part of the loot score.
- **How it works:** no more "..." on long lines (the wrap count was off for every wrapped text); attendance's line is
  shorter.
- **Night recap** (Extra/Spare4.lua): who got what tonight and why, passes, and who's due next; officers get one
  chat line when they leave the raid, `/ghc recap` any time, and Copy for Discord on People.
- **People, redesigned:** counts on top (ready, old version, errors, feedback), filters (all, needs something, tanks,
  officers), the list on the left, and the picked raider on the right: spec, unlock, raid jobs (main tank,
  off-tank), attendance, waiting, passes, enchants, version.
- **Festive** (Extra/Spare5.lua, Dec 15 to Jan 2, Settings: auto, on or off, snow on or off): a candy-cane stripe
  under the header, a few slow snowflakes, a present and "Merry loot!" on your wins. Nothing pops up and nothing plays
  a sound.
- **MythicSim daily** (see The robots): today's read changed most specs' BiS picks and the weights of warriors, prot
  paladins, hunters, subtlety rogues and two warlock specs. wowtbc.gg's talent builds wait: its pages don't read yet.
- Fix: the stars' click pass-through is now set without the call Forever blocks in a fight (the real cause of the
  ADDON_ACTION_BLOCKED reports).

## The cheaters' test (Dec 7)

`python3 tools/sim/exploits.py` plays each season twice through the addon's own score, one raider honest and then
playing a trick all season, and compares (300 seasons each). Passing on small upgrades, hoarding, handing items to a
friend and only coming to the bigger raid all leave the cheater worse geared. Hiding gear on an alt wins more purples
but worse ones (and the addon already remembers anything ever worn or bagged). Standing AFK for attendance comes out
even. Two pay a little: padding the meter (about one extra purple a season) and claiming a second spec (about two,
which the spec lock stops).

## Checks

`bash tools/test/run.sh`: Lua syntax, an audit, the fairness simulator, a dead-space check (every main screen,
filled with test mode's guild, at most 35% empty: `tools/test/shots.py` measures it and draws wireframes of any
screen), three copies talking to each other (`tools/test/duo.py`: an officer and two raiders, each in its own fake
game, every addon message carried between them the way the game would, plus a raider without the addon; it plays
hellos and gear, the message check, a spec lock and unlock, a shared roster, a boss fight holding messages, then five
epics: a clear call with every private line, Not for me, a wrong winner and the trade, everyone passing, an
officer's change of call, and the end-of-night line), and a load test in a fake WoW in all three looks and every text size
that clicks through every page as a raider and as an officer, plays a fake raid (hellos, a boss fight that holds
messages, a kill, group loot through the loot history and through chat), and then the live team (lists, wishlists,
the loot call, a wrong winner and the trade that fixes it, master loot, raid-only recording, practice, prep), then
the loot window, Open mode with a pug, the fix line, the roster for each raid, soft reserves, raid mats, the bank,
every test-mode scene and the screen tour; then v1.2: the purple rule, the advisor's recipe (biggest upgrade of the
top 3, too close rolls off, not an upgrade is out, unreadable goes to the front, armour), a roll-off end to end
with the trade line, Make officer (and that only a leader's list is taken), Me, Bring, that the rules stay short,
the clicks to every common task (printed as CLICKS lines), and the switches; then v1.3: test mode's full guild
(25 raiders, the last raid, raid times, officers, and that End test puts it all back) and the Why (it opens and
shuts, every candidate has numbers, a roll-off says so, raiders never see it); then v1.4: the score, a roll-off
call, the trade lock, each raider's private line, prep at the pull, the weights, Me's points, the short rules, the
comp planner and presets, MythicSim's weights, BiS picks, hybrids and the Talents page, and the simulator's
fairness targets. Parked features keep their tests,
run with their switch on. It fails on any error, overlapping or cut text, or a
click over its time budget. Every push to main runs it, then publishes a release WowUp picks up.

The raid prep consumables come from Wolf's pre-raid study (26 Nov 2026); the stand-in loot tables' item lists from
[AtlasLoot Classic](https://github.com/Hoizame/AtlasLootClassic) (GPL-2.0). Stat weights, the second BiS pick and talent builds come from [MythicSim](https://mythicsim.com/wow-forever) (its engine is MIT). UI code and the test tools come from Wolf Lab / Wolf (Apache-2.0, see NOTICE); the roll reading is adapted from
[WhoRolled](https://github.com/edalongeville/wow_whorolled) (MIT, `licenses/WhoRolled-MIT.txt`); the font is Sofia
Sans Condensed (SIL Open Font License, `media/SofiaSansCondensed-OFL.txt`).
