# Update 19: what Jay locked in (Dec 15, 2026)

Mock-up: https://claude.ai/artifact/V7DMhRPabedWNxCGwJQbUM (page "Mug flow"). Jay: "everything is fine the way it is".

## The mug (Extra/UI13.lua, FT.FEATURES.mug)
The game's own loot frames stay vanilla: no wing on the roll frame, no loot window opening by itself, no Roll / Pass
bar. A mug (the logo) sits in a corner, draggable, with a count.
- **Officers:** a raid epic in their master loot puts the mug up. Its click opens the roll card (Extra/UI11.lua),
  with a tab per drop waiting. Only officers see the shortlist before the roll. X just closes the card; Give to… has
  "Skip it". A drop handed out some other way leaves the mug once the game says who got it.
- **Start roll:** one raid warning (the leader's or an assist's, else raid chat): "ROLL [item]: A, B, C. /roll".
  People type /roll; the addon reads the game's roll lines, listed names only, and adds +5 a night waited. Give
  hands it over and posts one result line. That's all the raid sees for a drop.
- **Raiders:** no mug until a roll starts. Then it shows for everyone, glowing for those on the roll. Its card shows
  who's rolling and why; for those on it, their bonus and the rolls as they come in.
- **Group loot:** the mug gives advice only (who it's best for, top 3); the game's Need / Greed works as normal.
- The old pieces stay in the code: FT.FEATURES.mug = false brings them back (the tests run them that way).

## Loot tables
wowtbc.gg's full Hyjal Summit and Barrow Deeps loot tables (every boss, every drop), read by the robot
(tools/loot/fetch.py -> Data/RaidLoot.lua), in the Loot tab.

## Consumables
Checked spec by spec against WoWSims and Wowhead (tools/prep/check.py, daily on the robot). Titans for every tank;
Lesser Mana Oil for BM/MM hunters; Gizzard Gum for healers; per-spec picks (Greater Cleric's for priests, Mongoose
for Enhancement and bears, Sage's Tea for Holy Paladin and Resto Druid, Lung Juice for Prot Warriors). Amounts follow
a 4-hour raid: 2 flasks, 4 elixirs, 8 stones or oils (sharpening for blades, weightstones for maces and staves),
10 food, 1 Blasted Lands buff. Each raid night is checked on its own (one stock can't count for both nights).
Raid times: a raid per day (Barrow / Hyjal) and the raid's length.

## BiS and the score
- The robot reads WoWSims' raid gear sets (hunters, mages, Ret today; new ones found as WoWSims adds them).
- The score's BiS is the raid's: WoWSims' raid set, else wowtbc.gg's T1 list (MythicSim's pick counts too).
- Gear and enchants measures against raid BiS; pre-raid BiS counts half, further down a pre-raid list a quarter.
- The floor: wearing worse than the spec's pre-raid #1 in a slot, Upgrade and BiS count from that pre-raid #1, so
  coming in trash gear doesn't win more. The master-loot shortlist uses it too.
- BiS tab: three tabs, Raid / Pre-BiS / Pre-BiS realistic, Raid first.

## Performance pass (tools/test/perf.py replays a raider's saved file)
- An officer's loot window re-ranked the drop every second during a call (83 of 96 rankings a night): it uses the
  call's ranking now. A ranking is shared within one game event, kept until something changes.
- Parses (out of the score since Update 16) aren't worked out any more: half of every ranking.
- Gear and enchants is kept per raider until their gear, the lists or the weights change.
- One ranking on a real night's data: 6-7 ms -> 2-3 ms.
- Recording: only inside a dungeon or raid; trims in batches; automatic recordings are cleared from the saved file
  from Dec 20 (hand-made ones stay until sent).

## Fixes
- "Drops to the bottom of the list" lines (the old role lines, off since November) are gone.
- The robot's intel posts work again (GH_TOKEN).
- The card's roll columns no longer stay up when it goes back to picking.
