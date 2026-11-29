# GHCLabs

**Get Some Help**'s raid loot addon for WoW Forever, while its look is decided. Everyone in the guild installs it.

Eight tabs: **Home, Who's next, Raiders, Prep, Leaderboard, Loot, BiS, Rules** (plus Settings). Built to run itself: raiders pick
what they want, officers oversee.

- **Home:** the next raid (officers set the weekly times; everyone sees them in their own time) and your prep for
  it, the last raid's loot, your place on your role's list, and what you're going for.
- **Who's next:** every gold and silver item of a raid as a card: who's in line for gold (in list order, with
  each raider's class and a BiS tag when it's on their spec's list), who already has a gold item, who's rolling
  for silver, and who's gone longest without an item. "I want it" on every card: your wishlist.
- **Raiders:** the four role lists side by side, Everyone with GHCLabs, Prep (your list for the next raid,
  ticked off from your bags; officers see everyone's and set the raid's resistance), Leaderboard (the best
  damage and healing parses per raid or boss, Warcraft Logs colours; made-up parses until the real ones come in)
  and, for officers, This
  week (attendance, who's ready, who needs to update, and anything that needs an officer).
- **Loot:** Tonight (live drops as they happen; Practice drop shows a real item with made-up rolls on your
  screen only; practice mode records non-raid drops, marked practice), Loot tables (Seen by us: every raid
  drop, who wants it, and suggested stars officers accept in one click) and History (raid drops by raid week,
  attendance at every boss kill).
- **BiS:** wowtbc.gg's Forever lists (the BiS robot pulls them every day) on a character panel. Pick a class
  icon, then its spec; picking your own class's spec makes it yours. Search one item across every list.
- **Rules:** how loot works, short: gold, silver and no star on three cards, the rest one line each. Hovering any star anywhere says what it means.
- **The gold advisor:** for every gold item the addon picks who gets it: the biggest upgrade over what they wear
  (their spec's BiS list, item level otherwise), attendance, time without an item, gold they already have and
  their place on the list. Officers see its reasons; the loot call names its pick; an officer can give it to
  anyone else, and that's final. Officers can switch it off in Settings (then the list decides). Each copy shares
  its raider's gear for it.
- **What runs by itself:** new raiders join the bottom of their spec's list; when a starred item drops, one
  officer's copy posts the loot call in raid chat; the gold winner drops to the bottom of their list; a gold
  item won by the wrong raider gets a trade request, and History fixes itself when they trade it. A star shows
  on the game's own roll window. Master loot handouts are read too, if Forever has master loot.
- **Officers** are the top two guild ranks, checked against the game's own guild roster. They get "Officer
  tools" in the header; raid times, stars, lists, prep and BiS picks are only taken from them. Wishlists are
  raiders' input; officers have the final say.
- **Stand-in loot tables:** until our first kill in a raid, its loot table holds an old raid's loot, boss by boss
  (Barrow Deeps: Molten Core's; Hyjal Summit: the Ruins of Ahn'Qiraj; Onyxia's Lair: Onyxia's own, from AtlasLoot
  Classic), so officers can star items and raiders mark wants before the raids open. Our own drops replace it.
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
the loot call, a wrong winner and the trade that fixes it, master loot, raid-only recording, practice, prep). It fails on any error, overlapping or cut text, or a
click over its time budget. Every push to main runs it, then publishes a release WowUp picks up.

The raid prep consumables come from Wolf's pre-raid study (26 Nov 2026); the stand-in loot tables' item lists from
[AtlasLoot Classic](https://github.com/Hoizame/AtlasLootClassic) (GPL-2.0). UI code and the test tools come from Wolf Lab / Wolf (Apache-2.0, see NOTICE); the roll reading is adapted from
[WhoRolled](https://github.com/edalongeville/wow_whorolled) (MIT, `licenses/WhoRolled-MIT.txt`); the font is Sofia
Sans Condensed (SIL Open Font License, `media/SofiaSansCondensed-OFL.txt`).
