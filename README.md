# GHCLabs

**Get Some Help**'s raid loot addon for WoW Forever, while its look is decided. Everyone in the guild installs it.

- **Home:** the next raid (officers set the weekly times; everyone sees them in their own time), who has GHCLabs and
  who's online, you (raid nights, items won, last item), and the last raid's loot.
- **Officers** are the top two guild ranks, checked against the game's own guild roster. They get "Officer tools" in
  the header; raid times, stars and BiS picks are only taken from them.
- **Stars:** a big gold or silver star and a glowing icon wherever an item shows, and a line in the game's own item
  tooltip. Officers star real items under Loot table → Seen by us.
- **BiS:** wowtbc.gg's Forever lists (the BiS robot pulls them every day) on a character panel: your character, the
  slots around it, a tick for what you wear, "Try it on". Shift-click links an item, Ctrl-click tries it on.
- **Everyone, Seen by us, History:** every raider with GHCLabs, every group-loot roll and who won it, attendance at
  every boss kill.
- Screens marked **SAMPLE** (Tonight, the role lists, the sample raids) show the star system with made-up data.

- **Install:** WowUp → Get Addons → Install from URL → `https://github.com/PetcoWoW/GHCLabs`
- **Open:** the minimap button (the treasure chest) or `/ghc` (`/ghc reset` puts the window back in the middle)
- **What it sends:** a hidden hello (name, class, level, version) to the guild when you log in and to the raid when
  you join one; officers also send the raid times, stars and BiS picks. Never in chat, never during a boss fight (Forever blocks addon messages then; they wait). Loot needs
  nothing sent: every copy sees the rolls in its own group.
- **Saved data:** `GHCLabsDB` (the raider list, the drops, the kills, the window).

## The robots

- **Release** (`.github/workflows/release.yml`): every push to main is checked, then published for WowUp.
- **BiS lists** (`.github/workflows/bis.yml`): every day, wowtbc.gg's Forever BiS lists into `Data/BiS.lua`
  (`tools/bis/build.py`); when they change, a commit and a release.

## What was in the mock-up

- **View as Raider / Officer** (top right, or right-click the minimap button): the same screens as each sees them.
- **Tonight:** tonight's drops by boss. Pick one: its rule in one line, your answer, and who's in line.
  Two rules to compare: **Week 1** (main spec over off spec for everything) and **Gold and silver** (a gold item
  goes to the highest raider on its role's list who marked it, and they drop to the bottom; silver and the rest
  are rolls). Officers get **Give to …** and **Give to someone else** (asks why; it's logged).
- **Lists:** Tank, Physical DPS, Caster DPS, Healer. Each raider's place, the gold items they already have
  (from anywhere), what they're going for, their last item and their raids. Officers move people up, down or to
  the bottom.
- **Loot table:** every raid's bosses and items with their stars, how often each has dropped and where we know it
  from (our raids or another guild's export). Import / Export. Officers click an item to change its star.
- **BiS:** per spec, the best item for each slot, the next best and where it's from (wowtbc.gg, or marked when an
  officer changed it). Officers click a slot to change it.
- **History:** every item given out and how; attendance from every boss kill. Officers click an item to fix who
  got it.
- **Settings:** look (Classic / Dark), text size.

## Checks

`bash tools/test/run.sh`: Lua syntax, an audit, and a load test in a fake WoW in both looks and every text size
that clicks through every page as a raider and as an officer, and plays a fake raid (hellos, a boss fight that holds
messages, a kill, group loot through the loot history and through chat). It fails on any error, overlapping or cut text, or a
click over its time budget. Every push to main runs it, then publishes a release WowUp picks up.

UI code and the test tools come from Wolf Lab / Wolf (Apache-2.0, see NOTICE); the roll reading is adapted from
[WhoRolled](https://github.com/edalongeville/wow_whorolled) (MIT, `licenses/WhoRolled-MIT.txt`); the font is Sofia
Sans Condensed (SIL Open Font License, `media/SofiaSansCondensed-OFL.txt`).
