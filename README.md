# GHCLabs

**Get Some Help**'s raid loot addon for WoW Forever, while its look is decided. Everyone in the guild installs it.

Built around one idea: **the advisor decides, officers can change it, raiders see the result.** Five tabs for
everyone, one more for officers. Everything that can be cut or brought back is one line in the switchboard
(`Data/Extra3.lua`: `FT.FEATURES` for the features, `FT.LAYOUT` for the tabs and the pages in them).

- **The rule:** every purple is in line. Whoever near the front of their line gains most from it gets it, then
  goes to the back. Too close: those two roll Need, everyone else passes. Everything else: main spec roll.
- **Me:** your spot ("#2 in the Caster line") and what changed since last raid, the next raid and your group, what
  to bring (with your hit against the cap), the last raid. **Bring** and **BiS** sit beside it.
- **Loot:** Tonight (the drops on a raid night), Past nights (every drop and the loot log), Rules (three cards,
  five lines).
- **Raid:** the lines (front first) and the roster for each raid.
- **Leaderboard:** this week's highlights (most prepared, most raids, biggest upgrade) and the best parses.
- **Officer** (officers only): Roster (per raid: Barrow Deeps two 10s, Hyjal a 20, Onyxia a 40 with pugs; Suggest
  groups, missing buffs, raid roles, soft reserves for Onyxia), People (who the officers are; **Make officer**),
  Bank. A fix line shows at the top only when something went wrong.
- **The advisor's recipe**, the same every time:
  1. Who can use it: the item's own stats (spell power: casters, tanks first; healing: healers; strength, agility,
     attack power: physical and tanks; defense: tanks), then class and armour.
  2. Who it's an upgrade for, against what they wear in that slot now, with their spec's weights. Hit counts extra
     under the cap (8% melee and ranged, 17% spells). Not an upgrade, or under the attendance cut-off: out.
  3. Only the top 3 in line of those left are in play.
  4. The biggest upgrade wins; two within 3 points roll off.
  5. An item it can't read (a token, a trinket that's only an effect): the front of the line.
- **Why** (officers, on the loot window): click **Why?** or the pick itself and the window widens to show one
  sentence on the call ("Bb gains the most (+18%) of the top 3 in line. Next: Cc (+10%).", or why two roll off)
  and every candidate: their line and spot, how it ended for them (gets it, roll-off, in play, or out and why),
  their upgrade, what they wear in that slot now, hit against the cap, raids attended, days since an item.
  Raiders never see it.
- **The loot window:** officers see "Going out in 20 s: Kragg" and **Change**; nobody clicks, it goes out 10 seconds
  before the roll ends. Raiders see "Wait a moment", then "Going to Kragg" or "Roll-off". Raid chat: one line,
  `GHC: [item] goes to Kragg.` or `GHC: [item]: Kragg and Shivv roll Need, everyone else pass.` Someone else wins
  it: they're asked to trade it (to the higher roller of a roll-off).
- **Officers:** the guild's top two ranks always; they make anyone else an officer on People (shared, and only
  taken from a leader).
- **Core and Open:** with anyone from outside the guild in the raid it's Open by itself: no calls, everything
  tracked, soft reserves (softres.it paste) and hard reserves.
- **Parked** (in the code, switched off): stars and silver, the star editor and Loot table, class and spec chips,
  wishlists, the advisor's fairness questions and learning hint, the profile card, Who's next.
- **Raid mats, the guild bank, disenchant on all-pass, raid roles:** each a switch, on.
- **Test mode** (the Test button, or `/ghc test`): a made-up guild on every screen: 25 raiders on four lines over
  8 raid nights, their gear, hit, prep, parses and attendance, raid times, the last raid's drops, all three
  rosters, raid roles, raid mats, two made officers and the advisor's scorecard; and buttons that play a purple,
  a roll-off, three drops at once, a blue, an all-pass disenchant, a ready check, a boss kill, two 10-man groups,
  a pug raid with soft reserves, a fix line, raid mats, or a whole raid night; **Show me every screen** walks
  through every page by itself. Nothing reaches the guild or the raid; End test puts your real data back.
- **The raid's memory:** after every boss kill each copy reads its own DPS/HPS from the game's meter (guild
  parses: 100 = the guild's best on that boss); every ready check notes whether you came prepared.
- Until the first real list or star exists (or with "Show the sample raid" in Settings), the screens show a
  made-up raid marked **SAMPLE**, with real pre-raid items standing in for raid loot.
- **Looks:** Cozy (the default: warm browns and gold), Classic, Dark.

- **Install:** WowUp → Get Addons → Install from URL → `https://github.com/PetcoWoW/GHCLabs`
- **Open:** the minimap button (the treasure chest) or `/ghc` (`/ghc reset` puts the window back in the middle)
- **What it sends:** a hidden hello (name, class, level, spec, version) to the guild when you log in and to the
  raid when you join one, your wishlist, and how ready you are for the next raid; officers' copies also send the
  raid times, stars, lists, prep and BiS picks. Never during a boss fight (Forever blocks addon messages then;
  they wait). The only chat lines are the loot calls on a raid night. Loot needs nothing sent: every copy sees
  the rolls in its own group.
- **Saved data:** `GHCLabsDB` (the raider list, the drops, the kills, the shared settings, wishlists, the window).

## The robots

- **Release** (`.github/workflows/release.yml`): every push to main is checked, then published for WowUp.
- **BiS lists** (`.github/workflows/bis.yml`): every day, wowtbc.gg's Forever BiS lists into `Data/BiS.lua`
  (`tools/bis/build.py`); when they change, a commit and a release.

## Checks

`bash tools/test/run.sh`: Lua syntax, an audit, and a load test in a fake WoW in all three looks and every text size
that clicks through every page as a raider and as an officer, plays a fake raid (hellos, a boss fight that holds
messages, a kill, group loot through the loot history and through chat), and then the live team (lists, wishlists,
the loot call, a wrong winner and the trade that fixes it, master loot, raid-only recording, practice, prep), then
the loot window, Open mode with a pug, the fix line, the roster for each raid, soft reserves, raid mats, the bank,
every test-mode scene and the screen tour; then v1.2: the purple rule, the advisor's recipe (biggest upgrade of the
top 3, too close rolls off, not an upgrade is out, unreadable goes to the front, armour), a roll-off end to end
with the trade line, Make officer (and that only a leader's list is taken), Me, Bring, that the rules stay short,
the clicks to every common task (printed as CLICKS lines), and the switches; then v1.3: test mode's full guild
(25 raiders, the last raid, raid times, officers, and that End test puts it all back) and the Why (it opens and
shuts, every candidate has numbers, a roll-off says so, raiders never see it). Parked features keep their tests,
run with their switch on. It fails on any error, overlapping or cut text, or a
click over its time budget. Every push to main runs it, then publishes a release WowUp picks up.

The raid prep consumables come from Wolf's pre-raid study (26 Nov 2026); the stand-in loot tables' item lists from
[AtlasLoot Classic](https://github.com/Hoizame/AtlasLootClassic) (GPL-2.0). UI code and the test tools come from Wolf Lab / Wolf (Apache-2.0, see NOTICE); the roll reading is adapted from
[WhoRolled](https://github.com/edalongeville/wow_whorolled) (MIT, `licenses/WhoRolled-MIT.txt`); the font is Sofia
Sans Condensed (SIL Open Font License, `media/SofiaSansCondensed-OFL.txt`).
