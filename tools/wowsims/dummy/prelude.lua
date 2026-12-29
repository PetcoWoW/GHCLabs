-- Virtual target dummy (Jay, Dec 28): the WoW API the Rogue Next Button reads, answered from the sim.
-- Go fills SIMV before every update. Like the live game in combat, cooldowns, auras, target IDs and health are not
-- offered at all, so the button runs on its own notes, exactly as it does in a raid.
SIMV = { now = 100, energy = 100, cp = 0, stealth = false, combat = false, onBoss = true, bags = {},
         unit = "boss1", tname = "Training Boss", bossName = "Training Boss", boss2 = false }
pcall = function() end
GetTime = function() return SIMV.now end
UnitClass = function() return "Rogue", "ROGUE" end
UnitRace = function() return "Gnome", "Gnome" end
UnitPower = function(u, t) if t == 3 then return SIMV.energy end if t == 4 then return SIMV.cp end return 0 end
GetComboPoints = function() return SIMV.cp end
UnitIsUnit = function(a, b)
  if a == "target" and (b == "boss1" or b == "boss2") then return SIMV.unit == b end
  return false
end
UnitExists = function(u) return u == "target" or u == "boss1" or u == "player" or (u == "boss2" and SIMV.boss2) end
UnitIsPlayer = function() return false end
UnitCanAttack = function() return true end
UnitIsDead = function() return false end
UnitName = function(u)
  if u == "target" then return SIMV.tname end
  if u == "boss1" then return SIMV.bossName end
  if u == "boss2" and SIMV.boss2 then return "Kathris" end
  return "Aggrend"
end
UnitClassification = function() return SIMV.onBoss and "worldboss" or "elite" end
UnitAffectingCombat = function() return SIMV.combat end
InCombatLockdown = function() return SIMV.combat end
IsStealthed = function() return SIMV.stealth end
IsInInstance = function() return true, "raid" end
IsEncounterInProgress = function() return SIMV.combat end
GetItemCount = function(x) return SIMV.bags[x] or 0 end
GetItemIcon = function(id) return id end
GetInventoryItemID = function() return 1 end
GetWeaponEnchantInfo = function() return true, 3000000, 1, 1, true, 3000000, 1, 1 end
C_ClassTalents = { GetActiveConfigID = function() return 77 end }
C_Traits = { GetNodeInfo = function(c, n) if n == 110866 or n == 105718 then return { ID = n, activeRank = 1 } end return { ID = 0 } end }
NAMES = { "Death Mark", "Shank", "Rupture", "Garrote", "Ghostly Strike", "Hemorrhage", "Premeditation", "Vanish",
          "Preparation", "Eviscerate", "Eureka!", "Major Frenzy Potion", "Restore Energy", "Goblin Sapper Charge" }
NAMEID = {}
for k, v in ipairs(NAMES) do NAMEID[v] = k end
GetSpellInfo = function(id) return NAMES[id] end
GetSpellTexture = function(n) return "tex:" .. tostring(n) end
-- spells are always usable on the dummy (energy is checked by the press itself)
IsUsableSpell = function() return true, false end
print = function() end
aura_env = { id = "Rogue Next - Raid", config = { mode = 1, trash = 1, report = false, pvp = 1, slot = 1, execOn = false } }
ALLSTATES = {}

function SIM_RESET() ALLSTATES = {}; aura_env.s = nil; aura_env.makeReport = nil end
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
  main = (string.gsub(main, "\n.*", ""))
  local n = ALLSTATES["2"]
  local nxt = ""
  if n and n.show and type(n.icon) == "string" then nxt = (string.gsub(n.icon, "^tex:", "")) end
  local b = {}
  for i = 1, 3 do
    local st = ALLSTATES["b" .. i]
    if st and st.show then b[#b + 1] = st.name end
  end
  -- the button is showing a cooldown it's waiting on (swipe on the main icon): a player waits rather than skipping
  local waiting = (m and m.show and m.progressType == "timed" and (m.expirationTime or 0) > SIMV.now and main == "DEATH MARK") and "1" or ""
  local tag = (m and m.show and m.tag) or ""
  tag = string.gsub(string.gsub(tag, "|c%x%x%x%x%x%x%x%x", ""), "|r", "")
  return main .. "|" .. nxt .. "|" .. table.concat(b, ",") .. "|" .. waiting .. "|" .. tag
end
