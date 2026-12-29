-- Virtual target dummy, hunter (Jay, Dec 28): the WoW API the Hunter Next Button reads, answered from the sim.
-- Go fills SIMV before every update. Like the live game in combat, cooldowns, auras, target IDs and health are not
-- offered at all, so the button runs on its own notes, exactly as it does in a raid.
SIMV = { now = 100, mana = 5000, manaMax = 5000, combat = false, onBoss = true, bags = {}, casting = nil,
         unit = "boss1", tname = "Training Boss", bossName = "Training Boss", ias = 5, rspeed = 3 }
pcall = function() end
Enum = { PlayerSwingType = { Melee = 0, Ranged = 1 } }
GetTime = function() return SIMV.now end
UnitClass = function() return "Hunter", "HUNTER" end
UnitRace = function() return "Night Elf", "NightElf" end
UnitPower = function(u, t) if t == 0 then return SIMV.mana end return 0 end
UnitPowerMax = function(u, t) if t == 0 then return SIMV.manaMax end return 0 end
UnitIsUnit = function(a, b)
  if a == "target" and b == "boss1" then return SIMV.unit == "boss1" end
  return false
end
UnitExists = function(u) return u == "target" or u == "boss1" or u == "player" end   -- Lone Wolf: no pet
UnitIsPlayer = function() return false end
UnitCanAttack = function() return true end
UnitIsDead = function() return false end
UnitName = function(u)
  if u == "target" then return SIMV.tname end
  if u == "boss1" then return SIMV.bossName end
  return "Petco"
end
UnitClassification = function() return SIMV.onBoss and "worldboss" or "elite" end
UnitAffectingCombat = function() return SIMV.combat end
InCombatLockdown = function() return SIMV.combat end
UnitCastingInfo = function(u) if u == "player" then return SIMV.casting end end
UnitRangedDamage = function() return SIMV.rspeed end
GetUnitSpeed = function() return SIMV.moving and 7 or 0 end
IsInInstance = function() return true, "raid" end
IsEncounterInProgress = function() return SIMV.combat end
IsPlayerSpell = function() return false end
GetItemCount = function(x) return SIMV.bags[x] or 0 end
GetItemIcon = function(id) return id end
-- trinkets: the driver puts the on-use ones in SIMV.trinkets[13/14]; their use is cast as "Trinket <id>"
SIMV.trinkets = {}
GetInventoryItemID = function(u, slot) return SIMV.trinkets[slot] end
GetItemSpell = function(id) for _, v in pairs(SIMV.trinkets) do if v == id then return "Trinket " .. id end end end
C_ClassTalents = { GetActiveConfigID = function() return 77 end }
C_Traits = { GetNodeInfo = function(c, n)
  if n == 105007 then return { ID = n, activeRank = 1 } end            -- Lone Wolf
  if n == 105006 then return { ID = n, activeRank = SIMV.ias } end     -- Improved Arcane Shot
  return { ID = 0 }
end }
NAMES = { "Hunter's Mark", "Serpent Sting", "Arcane Shot", "Aimed Shot", "Sniper Shot", "Multi-Shot", "Rapid Fire",
          "Auto Shot", "Major Frenzy Potion", "Restore Mana", "Demonic Rune", "Dark Rune", "Goblin Sapper Charge" }
NAMEID = {}
for k, v in ipairs(NAMES) do NAMEID[v] = k end
GetSpellInfo = function(id) return NAMES[id] end
GetSpellTexture = function(n) return "tex:" .. tostring(n) end
IsUsableSpell = function() return true, false end
print = function() end
aura_env = { id = "Hunter Next - Raid", config = { mode = 1, trash = 1, report = false, pvp = 1, slot = 1, hold = 2 } }
ALLSTATES = {}

function SIM_RESET() ALLSTATES = {}; aura_env.s = nil end
function SIM_CONFIG(k, v) aura_env.config[k] = v end
function SIM_EVENT(ev, a, b, c)
  -- the driver already spaces updates 0.1s apart; this keeps float rounding from skipping one
  if ev == "FRAME_UPDATE" and aura_env.s then aura_env.s.last = (aura_env.s.last or 0) - 0.01 end
  BRAIN(ALLSTATES, ev, a, b, c)
end
function SIM_CAST(name)
  local id = NAMEID[name]
  if not id then NAMES[#NAMES + 1] = name; id = #NAMES; NAMEID[name] = id end
  BRAIN(ALLSTATES, "UNIT_SPELLCAST_SUCCEEDED", "player", "x", id)
end
-- what's on screen: "MAIN|next spell|burst1,burst2,burst3"
function SIM_READ()
  local m = ALLSTATES["1"]
  local main = (m and m.show and m.name) or ""
  main = string.gsub(string.gsub(main, "|c%x%x%x%x%x%x%x%x", ""), "|r", "")
  main = string.match(main, "([^\n]*)$") or main     -- "HOLD - SHOT\nAIMED SHOT" -> the spell
  local n = ALLSTATES["2"]
  local nxt = ""
  if n and n.show and type(n.icon) == "string" then nxt = (string.gsub(n.icon, "^tex:", "")) end
  local b = {}
  for i = 1, 3 do
    local st = ALLSTATES["b" .. i]
    if st and st.show then b[#b + 1] = st.name end
  end
  return main .. "|" .. nxt .. "|" .. table.concat(b, ",")
end
