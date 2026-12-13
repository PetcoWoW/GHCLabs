# Update 18: what Jay locked in (Dec 12, 2026)

A first Update 17 (effect pieces stay in, the mug logo) shipped Dec 12. **Update 18 built Dec 12** (Extra/Logic21.lua, UI11.lua, UI12.lua). Everything else Jay locked in that night is
**Update 18** (Jay: "Just push whatever the next update is"), with the version at 18.

The source of truth for building Update 18. Mock-up: https://claude.ai/artifact/V7DMhRPabedWNxCGwJQbUM
(boards: Officer approve the roll, The roll is in, What a raider sees, Raid chat, PvP roll, Call the raid).

## The idea behind it
The advisor is no longer the decider. It is a very smart tool that says, at a glance, who could use a drop and
why. It shortlists who should roll, officers approve or edit, and the raid rolls. Everything that keeps people
accountable stays: consumes, attendance, prep, waiting.

## 1. Effect pieces stay in (shipped in Update 17)
An epic worth it for its proc, on-use, zone bonus or creature-type bonus is never "not an upgrade". The robot
writes the list (FT.FitData.effects); the advisor says "in for its effect".

## 2. Master-loot shortlist roll
Loot is on master loot, so nobody gets a Need/Greed window.
- **The shortlist.** The advisor lists everyone at least half as good as the biggest upgrade, plus anyone it
  is BiS for. Each name shows its waiting bonus and a one-line why.
- **Officers edit it.** An ✕ takes someone off. Tap-to-add chips for everyone else who can use it (with
  their upgrade %), and anyone sitting out.
- **Pugs.** Never auto-listed and never scored. They sit in their own "Pugs in the raid" row, officers tap to
  add them, and they roll with no bonus.
- **Start roll (N).** Posts one raid chat line naming who rolls (20 s). Only people on the list get a Roll /
  Pass bar (addon message), and Roll is a normal /roll 1-100. People with the addon who are not on the list
  get one quiet line saying who is rolling.
- **Reading rolls.** Rolls are read from the system chat "X rolls N (1-100)". Only listed names count, only
  their first roll, and only within the window.
- **The roll is in.** Shows Raider / Roll / Bonus / Total, best first. "Give to <winner>" hands the item over
  with GiveMasterLoot (master looter only) and posts the result line, e.g. "Love takes X (88 + 10 waiting = 98).
  Grats!". "Give to…" is the officer override. Raid chat lines only ever go out on a click.

## 3. Numbers (simulated Dec 12, horizontal-gear world, 300 seasons)
Today: gap 1.69x, dry spell 3, unfair 2.4%, loot-chasers might quit 5%. Shortlist + plain roll: 1.77x / 4 / 3.8% / 3%.
**This (+5): 1.71x / 4 / 3.3% / 3%.** +15: 1.68x / 3 / 2.6% / 3%, but waiting then outweighs the roll. Kept +5, as
one constant (S.ROLL_BONUS) so it's easy to change. Sim: --set ...,SIM_SHORT=0.5,SIM_FRESH=2,SIM_BONUS=5.
- +5 to the roll per night waited.
- Winners sit out 2 nights.
- The shortlist is half the biggest upgrade, or the item is BiS for you.
- Sitting out shows on the card ("Sitting out Grimbear: won the Drape Tuesday"), and officers can still add them.

## 4. PvP roll
- The advisor flags "Looks like a PvP piece" when an item is mostly stamina, has no tank stats, and is nobody's
  real raid upgrade. It suggests only; stamina alone can't tell PvP from tank gear (Ironoak Breastplate, Helm of
  the Unbreakable). Example: Drape of the Black Thorn (18 sta, 14 AP, 14 RAP, 1% crit).
- An officer flips the PvP roll switch. The list fills with every spec that uses the item's stats (for the
  Drape: rogues, hunters, warriors, feral druids). Casters and healers are left off. Officers can still tap
  people off or add pugs.
- It is a plain roll with no waiting bonus. A **win counts like any win**: waiting resets and you sit out 2 nights.
- Raiders see a red "PvP roll" tag. The raid chat line says it's a PvP roll.

## 5. Call the raid
- Officer › Roster gets a "Call the raid" box: type a line and click Send to N.
- It goes to roster people who are online with the addon (guild addon channel; whisper channel for rostered
  people outside the guild). Officers only, once every 5 minutes.
- Raiders get a banner at the top of the screen with Coming / Late / Can't tonight, plus the ready-check
  sound. Each raider can turn the banner or the sound off in Settings. It fades after a minute if ignored and
  never shows in combat.
- Officers see the answers: Coming / Late / Can't tonight / No answer / offline.
- **Only an officer's Send ever brings it up.** The "no pop-ups, no sounds" rule is Wolf's, not GHCLabs'.

## 6. New icon (shipped in Update 17)
Jay picked the game's own mug, INV_Drink_03 (Wowhead icon 132790): beer, friends hanging out, an inviting guild.
It's done the way Wolf does its wolf: brightened, with its dark border trimmed, and shipped as `media/logo.tga`.
It shows on the minimap button, in the window header and in the addon list. `tools/curseforge/banner.py` makes
the CurseForge banner (1200x300) and a square logo (400x400). Jay uploads both to CurseForge himself.

## Shipping
Show Jay the real screens before anything ships. Push to main only on his OK (a push to main releases).
