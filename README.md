# GHCLabs

**Get Some Help**'s raid loot addon for WoW Forever, while its look is decided. Everyone in the guild installs it.

Five tabs: **Home, Who's next, Raiders, Loot, BiS** (plus Settings).

- **Home:** the next raid (officers set the weekly times; everyone sees them in their own time), the last raid's
  loot, your place on your role's list, and the gold items you're going for.
- **Who's next:** every gold and silver item of a raid as a card: who's in line for gold (in list order, and who
  already has a gold item), who's rolling for silver, and who's gone longest without an item. Filter All / Gold /
  Silver / Mine.
- **Raiders:** the four role lists side by side (officers click a name to move it up, down or to the bottom), and
  everyone with GHCLabs.
- **Loot:** Tonight, Loot tables (officers star real items under Seen by us), and History (every group-loot roll and
  who won it, attendance at every boss kill).
- **BiS:** wowtbc.gg's Forever lists (the BiS robot pulls them every day) on a character panel. Pick a class icon,
  then its spec; or search one item across every list. "Only what I'm missing" dims the slots you already wear.
  Shift-click links an item, Ctrl-click tries it on.
- **Officers** are the top two guild ranks, checked against the game's own guild roster. They get "Officer tools" in
  the header; raid times, stars, list moves and BiS picks are only taken from them.
- **Stars:** a big gold or silver star and a glowing icon wherever an item shows, and a line in the game's own item
  tooltip: who's next in line, and where you'd land if you took it.
- Screens marked **SAMPLE** show the star system with made-up data until the guild's real lists exist.
- **Looks:** Cozy (the default: warm browns and gold), Classic, Dark.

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

## Checks

`bash tools/test/run.sh`: Lua syntax, an audit, and a load test in a fake WoW in all three looks and every text size
that clicks through every page as a raider and as an officer, and plays a fake raid (hellos, a boss fight that holds
messages, a kill, group loot through the loot history and through chat). It fails on any error, overlapping or cut text, or a
click over its time budget. Every push to main runs it, then publishes a release WowUp picks up.

UI code and the test tools come from Wolf Lab / Wolf (Apache-2.0, see NOTICE); the roll reading is adapted from
[WhoRolled](https://github.com/edalongeville/wow_whorolled) (MIT, `licenses/WhoRolled-MIT.txt`); the font is Sofia
Sans Condensed (SIL Open Font License, `media/SofiaSansCondensed-OFL.txt`).
