# GHCLabs

How **Get Some Help**'s raid loot addon for WoW Forever could look, with **sample raiders and items only**.
Click through the screens in game and pick the look before the real addon is built.

- **Install:** WowUp → Get Addons → Install from URL → `https://github.com/PetcoWoW/GHCLabs`
- **Open:** the minimap button (the treasure chest) or `/ghc` (`/ghc reset` puts the window back in the middle)
- **Safe:** its own folder and saved data (`GHCLabsDB`). It reads nothing from the game's loot, your bags, the raid
  or other addons, and sends nothing. Delete it any time.

## What's in it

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
that clicks through every page as a raider and as an officer. It fails on any error, overlapping or cut text, or a
click over its time budget. Every push to main runs it, then publishes a release WowUp picks up.

UI code and the test tools come from Wolf Lab / Wolf (Apache-2.0, see NOTICE); the font is Sofia Sans Condensed
(SIL Open Font License, `media/SofiaSansCondensed-OFL.txt`).
