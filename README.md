# GHCLabs

**Get Some Help**'s raid loot addon for WoW Forever, while its look is decided. Everyone in the guild installs it.

Built around one thing: Get Some Help's star system, run by itself. Four tabs for everyone, and one more for
officers.

- **Home:** three tiles (your place on your list and your standing; the next raid, your prep and where you're
  rostered; your wishlist) and the last raid's loot. Officers see what needs them.
- **Loot:** Tonight (on a raid night the drops; before it, who's next for every star item, with "I want it"),
  Past nights (by raid week, and attendance), How it works (the rules, short).
- **Raiders:** the four role lists, the roster (who's in Group 1, Group 2 or on the bench), the leaderboard.
- **My gear:** your profile (standing out of 100, your raid prep, raid mats you hold for the guild), your BiS panel.
- **Officer** (officers only): Now (everything that needs an officer, with its buttons on it: close calls,
  unstarred items, new raiders, mats not handed over, the week's flags), Raiders (lists and cards with gear and
  bags; the roster with Suggest groups), Loot table (click an item: its star, its list and the classes it's for),
  Bank (raid mats and the guild bank). The advisor's four sliders are in Settings.
- **The loot window:** a small window above the game's roll window when a starred item drops in a raid.
  Officers: the advisor's pick, why, who's next, Approve and Change (or Gold / Silver / None on an item nobody
  has starred yet). Raiders: who it goes to and their own place. Several drops stack. No sound; Settings can
  switch it off.
- **Classes:** a gold item goes down its role list, but only for the classes it's tagged for (pre-ticked from
  the BiS lists, then the armour, then the role).
- **Raid groups:** two 10-mans share the lists; each group's officer calls its own loot, and only for the
  raiders in that group. Gold won in either sends you to the bottom (sent as a single step, so two groups never
  undo each other's moves).
- **Raid mats:** every crafting material looted in a raid is written down; officers say once where each kind
  goes; a trade (or a guild-bank deposit) marks it handed over.
- **Guild bank:** an officer opening the bank shares what's in it with the other officers.
- **Test mode** (the Test button, or `/ghc test`): a made-up raid on every screen, and buttons that play a gold
  drop, a close call, a new item, three drops at once, a silver drop, a ready check, a boss kill, a new raider,
  two 10-man groups, raid mats, or a whole raid night in about two minutes; officers can see it as a raider.
  Nothing reaches the guild or the raid, and End test puts all your real data back.
- **The gold advisor:** picks who gets each gold item from how big an upgrade it is (item stats weighed for the
  spec; BiS list place and item level as backup), attendance, performance, prep, time waiting for loot and the
  list, minus gold already owned. Never someone it isn't an upgrade for or someone under the attendance minimum.
  A clear winner is called by itself; a close call waits 30 seconds for an officer.
- **The raid's memory:** after every boss kill each copy reads its own DPS/HPS from the game's meter (guild
  parses: 100 = the guild's best on that boss); every ready check notes whether you came prepared.
- **What runs by itself:** new raiders join the bottom of their spec's list; when a starred item drops, one
  officer's copy posts the loot call in raid chat; the gold winner drops to the bottom of their list; a gold
  item won by the wrong raider gets a trade request, and History fixes itself when they trade it. A star shows
  on the game's own roll window. Master loot handouts are read too, if Forever has master loot.
- **Officers** are the top two guild ranks, checked against the game's own guild roster. They get "Officer
  tools" in the header; raid times, stars, lists, the roster, prep, mats and BiS picks are only taken from them. Wishlists are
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
the loot call, a wrong winner and the trade that fixes it, master loot, raid-only recording, practice, prep), then
the loot window, Now, the roster, classes, raid mats, the bank and every test-mode scene (checking nothing is sent
and everything comes back). It fails on any error, overlapping or cut text, or a
click over its time budget. Every push to main runs it, then publishes a release WowUp picks up.

The raid prep consumables come from Wolf's pre-raid study (26 Nov 2026); the stand-in loot tables' item lists from
[AtlasLoot Classic](https://github.com/Hoizame/AtlasLootClassic) (GPL-2.0). UI code and the test tools come from Wolf Lab / Wolf (Apache-2.0, see NOTICE); the roll reading is adapted from
[WhoRolled](https://github.com/edalongeville/wow_whorolled) (MIT, `licenses/WhoRolled-MIT.txt`); the font is Sofia
Sans Condensed (SIL Open Font License, `media/SofiaSansCondensed-OFL.txt`).
