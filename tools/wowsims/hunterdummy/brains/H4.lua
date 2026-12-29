function(allstates, event, ...)
  -- Hunter Next Button v1 (Marksmanship, Lone Wolf turret). Forever hides debuffs, cooldowns and enemy health from
  -- addons in combat, so this keeps its own notes from your casts, mana and bag counts.
  -- Row: [press now] [next] [burst items when due]. Out of combat in dungeons/raids: setup warnings.
  -- Priority from the guide's WoWSims setup, checked against the top 40 MM hunters' logs (Dec 27, 2026):
  -- Hunter's Mark, Serpent Sting up, Arcane Shot on cooldown, Aimed Shot on cooldown, Sniper Shot; Auto Shot always.
  local e = aura_env
  local now = GetTime()
  local secret = issecretvalue or function() return false end
  local function ok(v) return v ~= nil and not secret(v) end
  local function hideAll()
    local changed = false
    for _, st in pairs(allstates) do
      if st.show then st.show = false; st.changed = true; changed = true end
    end
    return changed
  end

  -- hunter only: Forever's engine ignores WeakAuras' plain class load setting
  if UnitClass then
    local _, myClass = UnitClass("player")
    if myClass ~= "HUNTER" then return hideAll() end
  end

  e.s = e.s or { cd = {}, deb = {}, items = {}, glowed = {}, last = 0, snooze = {}, shownSince = {}, until_ = {} }
  local s = e.s
  if event == "FRAME_UPDATE" and now - s.last < 0.1 then return false end
  s.last = now

  local cfg = e.config or {}
  -- WeakAuras' sandbox turns pcall into a do-nothing function, so this stands in for it: same returns, no protection
  local function try(f, ...)
    if type(f) ~= "function" then return nil end
    return true, f(...)
  end
  local trashMode = ({ "auto", "on", "off" })[cfg.trash or 1] or "auto"

  ---------------------------------------------------------------- which build: Lone Wolf only (talent node from Warcraft Logs)
  local LW_NODE, LW_ENTRY = 105007, 129671        -- Lone Wolf
  local IAS_NODE, IAS_ENTRY = 105006, 129670      -- Improved Arcane Shot (-0.3s Arcane Shot cooldown per rank)
  local function nodeRank(nodeId, entryId)
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetNodeInfo) then return nil end
    local g1, configId = try(C_ClassTalents.GetActiveConfigID)
    if not g1 or not configId or secret(configId) then return nil end
    local g2, node = try(C_Traits.GetNodeInfo, configId, nodeId)
    if not g2 or type(node) ~= "table" or not node.ID or node.ID == 0 then return nil end
    local rank = node.activeRank or node.ranksPurchased or 0
    if node.activeEntry and node.activeEntry.entryID and entryId then
      rank = (node.activeEntry.entryID == entryId) and (node.activeEntry.rank or rank) or rank
    end
    if secret(rank) then return nil end
    return rank
  end
  local function decideBuild()
    local mode = cfg.mode or 1
    if mode == 3 then return false, "turned off in Custom Options" end
    if mode == 2 then return true, "set to always on in Custom Options" end
    local slot = cfg.slot or 1
    if slot ~= 1 then
      local GG = GetActiveTalentGroup or (C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup) or GetActiveSpecGroup
      local okg, grp = try(GG)
      if okg and ok(grp) and type(grp) == "number" and grp ~= slot - 1 then
        return false, "you're on talent slot " .. grp .. ", this build is set to slot " .. (slot - 1)
      end
    end
    -- Scatter Shot is talented only in the PvP build (Jay, Dec 27): stay off there
    local sc = nodeRank(105000, 129664)
    if sc == nil then
      local known = (IsPlayerSpell and IsPlayerSpell(19503)) or (C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(19503))
      if ok(known) then sc = known and 1 or 0 end
    end
    if sc and sc > 0 then return false, "Scatter Shot is talented (PvP build)" end
    local r = nodeRank(LW_NODE, LW_ENTRY)
    if r ~= nil then
      if r > 0 then return true, "Lone Wolf is in your active talents" end
      return false, "Lone Wolf is not in your active talents"
    end
    return true, "the game couldn't tell, so it stays on (set Off in Custom Options)"
  end
  local specEvent = event == "SPELLS_CHANGED" or event == "TRAIT_CONFIG_UPDATED" or event == "PLAYER_TALENT_UPDATE"
    or event == "PLAYER_SPECIALIZATION_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED"
  local inCombatNow = InCombatLockdown and InCombatLockdown()
  if specEvent or s.on == nil or (not inCombatNow and now - (s.onAt or 0) > 5) then
    local was = s.on
    s.on, s.onHow = decideBuild()
    s.onAt = now
    local ias = nodeRank(IAS_NODE, IAS_ENTRY)
    s.arcaneCd = 6 - 0.3 * ((ias == nil) and 5 or ias)
    if was ~= s.on and cfg.report ~= false then
      print("|cffffd100Hunter Next Button|r " .. (s.on and "|cff40ff40ON|r" or "|cffff4040OFF|r") .. " - " .. tostring(s.onHow))
    end
  end
  local pvpNow = false
  if (cfg.pvp or 1) == 1 then
    if IsInInstance then
      local _, it = IsInInstance()
      if ok(it) and (it == "pvp" or it == "arena") then pvpNow = true end
    end
    if not pvpNow and UnitIsPlayer and UnitExists("target") then
      local isP = UnitIsPlayer("target")
      local canA = UnitCanAttack and UnitCanAttack("player", "target")
      if ok(isP) and isP and ok(canA) and canA then pvpNow = true end
    end
  end

  ---------------------------------------------------------------- bar glow
  local LCG = LibStub and LibStub("LibCustomGlow-1.0", true)
  local function glowOff()
    if LCG then for f in pairs(s.glowed) do try(LCG.PixelGlow_Stop, f, "HunterNext") end end
    s.glowed = {}
    s.glowSpell = nil
  end
  if not s.on or pvpNow then
    glowOff(); s.sig = nil
    return hideAll()
  end
  local function buttons()
    if s.frames then return s.frames end
    local list, names = {}, {}
    local bars = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
                   "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button" }
    for _, b in ipairs(bars) do for i = 1, 12 do names[#names + 1] = b .. i end end
    for i = 1, 180 do names[#names + 1] = "BT4Button" .. i end
    for i = 1, 168 do names[#names + 1] = "DominosActionButton" .. i end
    for b = 1, 15 do for i = 1, 12 do names[#names + 1] = "ElvUI_Bar" .. b .. "Button" .. i end end
    for _, n in ipairs(names) do local f = _G[n]; if f then list[#list + 1] = f end end
    s.frames = list
    return list
  end
  local function spellOnSlot(slot)
    if not (GetActionInfo and ok(slot)) then return end
    local kind, id = GetActionInfo(slot)
    if not ok(kind) or not ok(id) then return end
    if kind == "macro" and GetMacroSpell then id = GetMacroSpell(id); kind = "spell" end
    if kind ~= "spell" or not ok(id) then return end
    return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id))
  end
  local function glowOn(spell)
    if not LCG or s.glowSpell == spell then return end
    glowOff()
    s.glowSpell = spell
    if not spell then return end
    for _, f in ipairs(buttons()) do
      local okv, vis = try(f.IsVisible, f)
      if okv and vis then
        local slot = f._state_action or f.action or (f.GetAttribute and f:GetAttribute("action"))
        if type(slot) == "number" and spellOnSlot(slot) == spell then
          if try(LCG.PixelGlow_Start, f, { 0.4, 1, 0.4, 1 }, 10, 0.3, nil, 2, 0, 0, true, "HunterNext") then
            s.glowed[f] = true
          end
        end
      end
    end
  end
  if event == "ACTIONBAR_SLOT_CHANGED" or event == "UPDATE_BONUS_ACTIONBAR" or event == "ACTIONBAR_PAGE_CHANGED" then
    s.glowSpell = nil
  end

  ---------------------------------------------------------------- notes from your casts
  local function tkey()
    local g = UnitGUID and UnitGUID("target")
    if ok(g) then return g end
    return "t"
  end
  local function left(name)
    local t = s.deb[tkey()]
    return t and t[name] and math.max(0, t[name] - now) or 0
  end
  local function put(name, dur)
    local k = tkey()
    s.deb[k] = s.deb[k] or {}
    s.deb[k][name] = now + dur
  end
  local realCd = {}
  local function cd(name)
    if realCd[name] == nil then
      realCd[name] = false
      if C_Spell and C_Spell.GetSpellCooldown then
        local okc, info = try(C_Spell.GetSpellCooldown, name)
        if okc and type(info) == "table" and ok(info.duration) and ok(info.startTime) and type(info.duration) == "number" then
          if info.duration > 1.6 and info.startTime > 0 then realCd[name] = math.max(0, info.startTime + info.duration - now)
          else realCd[name] = 0 end
        end
      end
    end
    -- the game's number can only add time, never clear it (it has read "ready" too early before)
    local mine = math.max(0, (s.cd[name] or 0) - now)
    local real = realCd[name]
    if real then
      local inC = UnitAffectingCombat and UnitAffectingCombat("player")
      if ok(inC) and not inC and real > mine + 0.5 then s.cd[name] = now + real; mine = real end
      return math.max(mine, real)
    end
    return mine
  end

  -- cooldowns and durations from WoWSims Forever spell data (Rapid Fire 5 min minus 2 min from Rapid Killing)
  local CD = { ["Arcane Shot"] = s.arcaneCd or 4.5, ["Aimed Shot"] = 6, ["Sniper Shot"] = 15, ["Rapid Fire"] = 180,
               ["Volley"] = 30, ["Multi-Shot"] = 10, ["Elune's Light"] = 180, ["Blood Fury"] = 120, ["Berserking"] = 180 }
  -- on-use trinkets (top 40 MM, Dec 28: 34 pressed Blackhand's Breadth): what's in slots 13/14 and the spell each casts
  s.trink = s.trink or {}
  s.trinkCd = s.trinkCd or {}
  if not s.trinkAt or now - s.trinkAt > 5 or event == "PLAYER_EQUIPMENT_CHANGED" then
    s.trinkAt = now
    for _, slot in ipairs({ 13, 14 }) do
      local okt, id = try(GetInventoryItemID, "player", slot)
      local spell
      if okt and ok(id) and id then
        local gis = (C_Item and C_Item.GetItemSpell) or GetItemSpell
        local oks, sn = try(gis, id)
        if oks and ok(sn) and sn then spell = sn end
      end
      s.trink[slot] = spell and { id = id, spell = spell } or nil
    end
  end
  local CAST = { ["Aimed Shot"] = 2, ["Sniper Shot"] = 4, ["Multi-Shot"] = 0.5 }
  local ITEMCAST = { ["Major Frenzy Potion"] = "frenzy", ["Restore Mana"] = "manapot", ["Goblin Sapper Charge"] = "sapper" }

  if event == "UNIT_SPELLCAST_SUCCEEDED" then
    local unit, _, id = ...
    if unit == "player" and ok(id) then
      local name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id))
      if ok(name) and name == "Auto Shot" and not s.native then  -- fallback only: PLAYER_SWING is the real signal
        -- shot timer: measure your real shot speed from the gap between shots (falls back to the bow's listed speed)
        if s.autoAt and now - s.autoAt > 0.8 and now - s.autoAt < 4 then
          s.autoGap = s.autoGap and (s.autoGap * 0.6 + (now - s.autoAt) * 0.4) or (now - s.autoAt)
        end
        s.autoAt = now
      end
      if ok(name) then
        if CD[name] then s.cd[name] = now + CD[name] end
        if name == "Serpent Sting" then put("Serpent Sting", 15) end
        if name == "Hunter's Mark" then put("Hunter's Mark", 120) end
        if name == "Rapid Fire" then s.rfAt = now end
        for slot, tr in pairs(s.trink) do
          if tr.spell == name then s.cd["trink" .. slot] = now + (s.trinkCd[tr.id] or 180) end
        end
        if name == "Dark Rune" or name == "Demonic Rune" then s.cd["item:rune"] = now + 120 end
        local ik = ITEMCAST[name]
        if ik then
          s.cd["item:" .. ik] = now + ((ik == "sapper") and 300 or 120)
          if ik == "frenzy" or ik == "manapot" then s.cd["item:potion"] = now + 120 end  -- potions share one cooldown
        end
        if not s.t0 and (name == "Sniper Shot" or name == "Serpent Sting" or name == "Arcane Shot" or name == "Aimed Shot") then
          s.t0 = now
        end
      end
    end
  elseif event == "PLAYER_SWING" then
    -- Forever's own shot signal: fires as a shot leaves the bow, with the exact time until the next one
    -- (the event YaHT Forever and Shot Window use). A melee swing restarts the shot's reload on Forever.
    local dur, swingType = ...
    if ok(dur) and type(dur) == "number" and dur > 0 and ok(swingType) then
      local ranged = Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.Ranged
      if ranged == nil or swingType == ranged then
        s.native = true; s.autoAt = now; s.autoDur = dur
      elseif s.autoAt and s.autoSpd then
        s.autoAt = now; s.autoDur = s.autoSpd
      end
    end
  elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_FAILED_QUIET" then
    local unit, _, id = ...
    if unit == "player" and ok(id) then
      local name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id))
      local SIDE = { ["Rapid Fire"] = "rapid", ["Major Frenzy Potion"] = "frenzy", ["Restore Mana"] = "manapot",
                     ["Dark Rune"] = "rune", ["Demonic Rune"] = "rune", ["Goblin Sapper Charge"] = "sapper" }
      local key = ok(name) and SIDE[name]
      if key and s.shownB and s.shownB[key] then s.snooze[key] = now + 30 end
    end
  elseif event == "UI_ERROR_MESSAGE" then
    local _, msg = ...
    if ok(msg) and ERR_ITEM_COOLDOWN and msg == ERR_ITEM_COOLDOWN and s.shownB then
      local only, n = nil, 0
      for k in pairs(s.shownB) do if k == "frenzy" or k == "manapot" or k == "rune" or k == "sapper" then only = k; n = n + 1 end end
      if n == 1 then s.snooze[only] = now + 30 end
    end
  elseif event == "PLAYER_REGEN_DISABLED" then
    if not s.t0 then s.t0 = now end
    s.leftAt = nil
  elseif event == "PLAYER_REGEN_ENABLED" then
    s.leftAt = now
  end

  ---------------------------------------------------------------- items: notice use from bag counts
  local ITEMS = {
    frenzy = { id = 250943, name = "Major Frenzy Potion", cd = 120, label = "FRENZY" },
    manapot = { id = 13444, name = "Major Mana Potion", cd = 120, label = "MANA POT" },
    rune = { id = 20520, name = "Dark Rune", cd = 120, label = "DARK RUNE" },
    demonic = { id = 12662, name = "Demonic Rune", cd = 120, label = "DEMONIC RUNE" },
    sapper = { id = 10646, name = "Goblin Sapper Charge", cd = 300, label = "SAPPER" },
    mongoose = { id = 13452, name = "Elixir of the Mongoose", last = 3600, label = "MONGOOSE" },
    juju = { id = 12460, name = "Juju Might", last = 600, label = "JUJU MIGHT" },
  }
  e.saved = e.saved or {}
  e.saved.drank = e.saved.drank or {}
  local countFn = (C_Item and C_Item.GetItemCount) or GetItemCount
  local function count1(x)
    if not countFn then return nil end
    local okc, n = try(countFn, x)
    if okc and ok(n) then return n end
  end
  local function count(it)
    local a, b2 = count1(it.id), count1(it.name)
    if (a or 0) > 0 then return a end
    return b2 or a
  end
  for key, it in pairs(ITEMS) do
    local n = count(it)
    local was = s.items[key]
    if n and was and n < was then
      local ck = (key == "demonic") and "rune" or key
      if it.cd and it.cd > 0 then s.cd["item:" .. ck] = now + it.cd end
      if key == "frenzy" or key == "manapot" then s.cd["item:potion"] = now + 120 end
      if it.last then s.until_[key] = now + it.last; if time then e.saved.drank[key] = time() end end
    end
    if n then s.items[key] = n end
  end
  -- Is a buff on you? Never reads your buffs by index (Forever's WeakAuras errors on that in raids). Elixirs go by
  -- when you drank one (bag count drop, remembered across reloads) plus the one by-name lookup that's allowed, which
  -- can only say yes: unknown means no nag (same fix as the Rogue button, Dec 28).
  local function buffOn(name, key)
    local okc, a
    if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
      okc, a = try(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
      if okc and a and not secret(a) then return true end
    end
    if not key then   -- Aspect: the by-name lookup's "no" is trusted
      if okc and not secret(a) then return false end
      return nil
    end
    if s.until_[key] and s.until_[key] > now then return true end
    local it, drank = ITEMS[key], e.saved.drank[key]
    local wall = time and time() or 0
    if it and it.last and drank then return wall - drank < it.last end   -- false only once a drink you had ran out
    return nil
  end
  local function have(key) return (s.items[key] or 0) > 0 end
  local itemCdFn = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
  local function itemReady(key, cdKey)
    local it = ITEMS[key]
    cdKey = cdKey or key
    local shared = (key == "frenzy" or key == "manapot") and cd("item:potion") or 0
    if itemCdFn and it then
      local okc, st, du = try(itemCdFn, it.id)
      if okc and ok(st) and ok(du) and type(st) == "number" and type(du) == "number" then
        local realReady = st == 0 or du <= 1.6 or (st + du - now) <= 0
        if not realReady then
          local inC3 = UnitAffectingCombat and UnitAffectingCombat("player")
          local l = st + du - now
          if ok(inC3) and not inC3 and l > cd("item:" .. cdKey) + 0.5 then s.cd["item:" .. cdKey] = now + l end
        end
        return realReady and cd("item:" .. cdKey) == 0 and shared == 0
      end
    end
    return cd("item:" .. cdKey) == 0 and shared == 0
  end
  do -- between fights, pull the game's real cooldowns into the button's timers
    local inC4 = UnitAffectingCombat and UnitAffectingCombat("player")
    if ok(inC4) and not inC4 and now - (s.syncAt or 0) > 2 then
      s.syncAt = now
      for name in pairs(CD) do cd(name) end
      for key in pairs(ITEMS) do if ITEMS[key].cd then itemReady(key, (key == "demonic") and "rune" or key) end end
    end
  end
  local function itemIcon(id)
    return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
  end
  local function tex(n) return (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(n)) or (GetSpellTexture and GetSpellTexture(n)) end

  ---------------------------------------------------------------- where are we?
  local fighting = UnitAffectingCombat and UnitAffectingCombat("player")
  if not ok(fighting) then fighting = true end
  if not fighting and s.leftAt and now - s.leftAt < 3 then fighting = true end -- Feign Death / brief combat drop
  if fighting then s.outSince = nil else s.outSince = s.outSince or now end
  if fighting and not s.t0 then s.t0 = now end
  -- a fight that ended (out of combat since after it began) wipes the notes; a pre-pull Sniper Shot landing before
  -- combat starts doesn't, so a Hunter's Mark from before the pull is kept (target dummy, Dec 28)
  if not fighting and s.t0 and s.outSince and s.outSince >= s.t0 and now - s.outSince > 3 then
    s.deb = {}; s.t0 = nil; s.rfAt = nil; s.snooze = {}; s.shownSince = {}
  end
  local inInst, instType = false, nil
  if IsInInstance then
    local a, b = IsInInstance()
    if ok(a) then inInst = a end
    if ok(b) then instType = b end
  end
  inInst = inInst and (instType == "party" or instType == "raid")

  local function finish(states, sig)
    if s.sig == sig then return false end
    s.sig = sig
    for k, st in pairs(allstates) do
      if not states[k] and st.show then st.show = false; st.changed = true end
    end
    for k, st in pairs(states) do
      st.show = true; st.changed = true; st.autoHide = false
      st.progressType = st.progressType or "static"; st.value = st.value or 0; st.total = st.total or 0
      allstates[k] = st
    end
    return true
  end
  local function warnState(i, label, icon)
    return { index = i, name = label, icon = icon, isWarn = true, isNext = false, isBurst = false, dim = false, tag = "" }
  end
  local petOut = UnitExists and UnitExists("pet")
  petOut = ok(petOut) and petOut or false

  ---------------------------------------------------------------- out of combat: setup check in dungeons/raids
  if not fighting then
    glowOff()
    if inInst then
      local states, sig, i = {}, "warn", 0
      if petOut then i = i + 1; states["w" .. i] = warnState(i, "DISMISS PET\n(Lone Wolf)", tex("Dismiss Pet") or 136095); sig = sig .. "|pet" end
      if buffOn("Aspect of the Hawk") == false then i = i + 1; states["w" .. i] = warnState(i, "ASPECT", tex("Aspect of the Hawk")); sig = sig .. "|asp" end
      for _, key in ipairs({ "mongoose", "juju" }) do
        if have(key) and buffOn(ITEMS[key].name, key) == false then   -- only when it's known to have run out
          i = i + 1; states["w" .. i] = warnState(i, ITEMS[key].label, itemIcon(ITEMS[key].id)); sig = sig .. "|" .. key
        end
      end
      return finish(states, sig)
    end
    return finish({}, "hidden")
  end

  local hasTarget = UnitExists("target")
  local enemy = UnitCanAttack and UnitCanAttack("player", "target")
  if (ok(hasTarget) and not hasTarget) or (ok(enemy) and not enemy) then
    glowOff()
    return finish({}, "hidden")
  end

  ---------------------------------------------------------------- boss fight or trash?
  local bossFight
  if IsEncounterInProgress then
    local okb, v = try(IsEncounterInProgress)
    if okb and ok(v) and v then bossFight = true elseif okb and ok(v) then bossFight = false end
  end
  if not bossFight then
    local okb, v = try(UnitExists, "boss1")
    if okb and ok(v) and v then bossFight = true end
  end
  if not bossFight and UnitClassification then
    local c = UnitClassification("target")
    if ok(c) and c == "worldboss" then bossFight = true end
  end
  if bossFight == nil then bossFight = true end
  local trash = (trashMode == "on") or (trashMode == "auto" and inInst and not bossFight)

  ---------------------------------------------------------------- the priority
  local v = {
    arcane = cd("Arcane Shot"), aimed = cd("Aimed Shot"), sniper = cd("Sniper Shot"), multi = cd("Multi-Shot"),
    serpent = left("Serpent Sting"), mark = left("Hunter's Mark"), trash = trash,
  }
  -- moving? (your own speed isn't hidden) Aimed and Sniper Shot can't be cast on the move: show the instants instead
  do
    local co = GetUnitSpeed and coroutine.create(function() return GetUnitSpeed("player") end)
    local okm, sp
    if co then okm, sp = coroutine.resume(co) end
    v.moving = okm and type(sp) == "number" and sp > 0 or false
  end
  -- casting Aimed or Sniper Shot right now? then show what comes after it
  local casting
  if UnitCastingInfo then
    local okc, cn = try(UnitCastingInfo, "player")
    if okc and ok(cn) and cn then casting = cn end
  end
  -- Sniper Shot is the cheapest shot to delay (least damage per second of cooldown), and its long cast pushes back
  -- whatever comes up during it: hold it when Aimed, Arcane or Serpent is about to come back.
  -- Target dummy (Dec 28): +21 dps on a 3-minute boss, +27 on a short one, +10 with movement and an add.
  local function sniperHeld(v)
    return v.aimed <= 1.5 or v.arcane <= 1.0 or (not v.trash and v.serpent <= 0.7)
  end
  local function decide(v)
    if not v.trash and (cfg.mark or 1) == 1 and v.mark <= 0 then return "Hunter's Mark" end
    if v.trash and (cfg.multi or 1) == 1 and v.multi <= 0 then return "Multi-Shot" end
    if not v.trash and v.serpent <= 0 then return "Serpent Sting" end
    if v.arcane <= 0 then return "Arcane Shot" end
    if v.moving then return nil end
    if v.aimed <= 0 then return "Aimed Shot" end
    if v.sniper <= 0 and not sniperHeld(v) then return "Sniper Shot" end
    return nil
  end
  local function soonest(v)
    -- nothing ready: point at whatever comes off cooldown first (shown dim with a cooldown swipe)
    local best, t = "Arcane Shot", v.arcane
    if v.aimed < t then best, t = "Aimed Shot", v.aimed end
    if v.sniper < t and not (v.sniper <= 0 and sniperHeld(v)) then best, t = "Sniper Shot", v.sniper end
    if not v.trash and v.serpent > 0 and v.serpent < t then best, t = "Serpent Sting", v.serpent end
    return best, t
  end
  local function after(v, pick)
    local n = {}
    for k, x in pairs(v) do n[k] = x end
    local step = math.max(1.5, CAST[pick] or 0)
    if pick == "Arcane Shot" then n.arcane = CD["Arcane Shot"] end
    if pick == "Aimed Shot" then n.aimed = CD["Aimed Shot"] end
    if pick == "Sniper Shot" then n.sniper = CD["Sniper Shot"] end
    if pick == "Multi-Shot" then n.multi = CD["Multi-Shot"] end
    if pick == "Serpent Sting" then n.serpent = 15 end
    if pick == "Hunter's Mark" then n.mark = 120 end
    for _, k in ipairs({ "arcane", "aimed", "sniper", "multi", "serpent", "mark" }) do n[k] = math.max(0, n[k] - step) end
    return n
  end

  local base = v
  if casting and CAST[casting] then base = after(v, casting) end
  local pick = decide(base)
  local waitFor, waitLeft
  if not pick then waitFor, waitLeft = soonest(base) end
  local shown = pick or waitFor
  local nextPick = decide(after(base, shown)) or soonest(after(base, shown))

  -- Auto Shot timing, from the top 12 MM hunters' timelines (Dec 27): the shot winds up for ~18% of the gap between
  -- shots (0.32s fast to 0.43s slow). Starting anything inside that windup delays the shot; anywhere before it costs
  -- nothing (even a 4s Sniper Shot). So: HOLD while the shot winds up, press right after it fires.
  local spdNow = s.autoDur or s.autoSpd or s.autoGap
  local windup = spdNow and math.max(0.3, math.min(0.45, 0.18 * spdNow)) or 0.35
  local toShot = (s.autoAt and spdNow) and (spdNow - (now - s.autoAt)) or nil
  -- Off by default: on Forever casting does NOT delay Auto Shot (the logs, Shot Window and YaHT Forever agree);
  -- only moving does. Kept as an option for anyone who wants it.
  local hold = toShot and toShot <= windup + 0.05 and toShot > -0.3 and (cfg.hold or 2) == 1
  -- your stop has to reach the server before the windup: start STAND earlier by your round trip (as Shot Window does)
  if GetNetStats then
    local okn, _, _, home, world = try(GetNetStats)
    if okn and ok(world) and type(world) == "number" then s.lat = math.min(0.4, world / 1000) end
  end
  s.windup = windup
  local dim = (pick == nil)
  local usableFn = (C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell
  if usableFn and pick then
    local okc, usable, noMana = try(usableFn, pick)
    if okc and ok(noMana) and noMana then dim = true end
  end

  ---------------------------------------------------------------- burst row (only what's due now)
  local t = s.t0 and (now - s.t0) or 0
  local bursts = {}
  local mana = UnitPower and UnitPower("player", 0)
  local manaMax = UnitPowerMax and UnitPowerMax("player", 0)
  local deficit = (ok(mana) and ok(manaMax)) and (manaMax - mana) or 0
  local rfOn = s.rfAt and (now - s.rfAt) < 15
  local function add(key, label, icon)
    if s.snooze[key] and s.snooze[key] > now then return end
    bursts[#bursts + 1] = { key = key, label = label, icon = icon }
  end
  if petOut then add("pet", "DISMISS PET", tex("Dismiss Pet") or 136095) end
  -- Rapid Fire on cooldown: every one of the top 40 used it, about once every 2 minutes of fighting
  if not trash and cd("Rapid Fire") == 0 and t >= 1 then add("rapid", "RAPID FIRE", tex("Rapid Fire")) end
  -- racial and on-use trinkets go with Rapid Fire (or on cooldown when Rapid Fire is far off), like the top logs and the sim
  local withRF = rfOn or cd("Rapid Fire") == 0 or cd("Rapid Fire") > 30
  if not trash and t >= 1 and withRF then
    local race = UnitRace and select(2, UnitRace("player"))
    local racial = ({ NightElf = "Elune's Light", Orc = "Blood Fury", Troll = "Berserking" })[ok(race) and race or ""]
    if racial and cd(racial) == 0 then add("racial", string.upper(racial), tex(racial)) end
    for _, slot in ipairs({ 13, 14 }) do
      local tr = s.trink[slot]
      if tr then
        local ready = cd("trink" .. slot) == 0
        local okc, st, du = try(GetInventoryItemCooldown, "player", slot)
        if okc and ok(st) and ok(du) and type(st) == "number" and type(du) == "number" then
          if du > 1.6 and st > 0 then
            ready = false
            local inC5 = UnitAffectingCombat and UnitAffectingCombat("player")
            if ok(inC5) and not inC5 and du > 10 then s.trinkCd[tr.id] = du end   -- learn its real cooldown
          end
        end
        if ready then add("trink" .. slot, "TRINKET " .. (slot - 12), itemIcon(tr.id)) end
      end
    end
  end
  if not trash and have("frenzy") and itemReady("frenzy") and (rfOn or t < 10) then add("frenzy", "FRENZY", itemIcon(ITEMS.frenzy.id)) end
  if have("sapper") and itemReady("sapper") and t >= 3 and not trash then add("sapper", "SAPPER", itemIcon(ITEMS.sapper.id)) end
  local runeKey = have("rune") and "rune" or (have("demonic") and "demonic") or nil
  if runeKey and itemReady(runeKey, "rune") and deficit >= 1500 then add("rune", ITEMS[runeKey].label, itemIcon(ITEMS[runeKey].id)) end
  if have("manapot") and itemReady("manapot") and deficit >= 2250 and not (have("frenzy") and itemReady("frenzy") and not trash) then
    add("manapot", "MANA POT", itemIcon(ITEMS.manapot.id))
  end
  for _, key in ipairs({ "mongoose", "juju" }) do
    if not trash and have(key) and buffOn(ITEMS[key].name, key) == false then add(key, ITEMS[key].label, itemIcon(ITEMS[key].id)) end
  end

  -- an icon you've ignored for 10s in combat is probably not usable (a cooldown the button couldn't see): rest it 30s
  local shownB, kept = {}, {}
  for _, b in ipairs(bursts) do shownB[b.key] = true end
  for k in pairs(s.shownSince) do if not shownB[k] then s.shownSince[k] = nil end end
  for _, b in ipairs(bursts) do
    local k = b.key
    if not (k == "mongoose" or k == "juju" or k == "pet") then
      s.shownSince[k] = s.shownSince[k] or now
      if now - s.shownSince[k] > 10 then
        s.snooze[k] = now + 30; s.shownSince[k] = nil; shownB[k] = nil
      else kept[#kept + 1] = b end
    else kept[#kept + 1] = b end
  end
  bursts = kept
  s.shownB = shownB

  glowOn(pick)

  -- Shot timer: a bar under the button filling to your next Auto Shot. The last half second is red: that's the
  -- windup, when moving cancels the shot (WoWSims models the same windup). Speed from UnitRangedDamage when the
  -- game gives it, else from the measured gap between your last shots.
  if cfg.shotTimer ~= false and CreateFrame and WeakAuras and WeakAuras.GetRegion then
    local reg = WeakAuras.GetRegion(e.id, "1")
    if reg and not s.bar then
      local co = coroutine.create(function()
        local f = CreateFrame("StatusBar", nil, reg)
        f:SetSize(150, 6)
        f:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        f:SetStatusBarColor(0.95, 0.85, 0.3, 1)
        f:SetMinMaxValues(0, 1)
        local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.6)
        local red = f:CreateTexture(nil, "OVERLAY"); red:SetColorTexture(1, 0.2, 0.2, 0.55)
        red:SetPoint("TOPRIGHT", f, "TOPRIGHT"); red:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT")
        f.red = red
        local txt = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        txt:SetPoint("LEFT", f, "RIGHT", 6, 0)
        f.txt = txt
        f:SetScript("OnUpdate", function(self)
          local st = e.s
          if not st or not st.autoAt then self:SetValue(0); return end
          local spd = st.autoDur or st.autoSpd or st.autoGap or 3
          local w = st.windup or 0.35
          local lead = w + (st.lat or 0.1)
          local since = GetTime() - st.autoAt
          local frac = since / spd
          if frac > 2.5 then frac = 0 end
          self:SetValue(math.min(1, frac))
          self.red:SetWidth(math.max(1, self:GetWidth() * math.min(1, lead / spd)))
          -- moving? (your own speed isn't hidden) - moving through the windup is what makes shots late
          local moving = false
          if GetUnitSpeed then
            local co2 = coroutine.create(function() return GetUnitSpeed("player") end)
            local okm, sp = coroutine.resume(co2)
            moving = okm and type(sp) == "number" and sp > 0
          end
          local toShot = spd - since
          if toShot > lead + 0.3 then
            self:SetStatusBarColor(0.35, 0.9, 0.35, 1); self.txt:SetText("|cff60ff60MOVE OK|r")
          elseif toShot > lead then
            self:SetStatusBarColor(0.95, 0.85, 0.3, 1); self.txt:SetText(moving and "|cffffd040STOP MOVING|r" or "|cffffd040STAND|r")
          elseif toShot > -0.25 then
            self:SetStatusBarColor(1, 0.3, 0.3, 1); self.txt:SetText(moving and "|cffff3030STOP!|r" or "|cffff6060SHOT|r")
          else
            self:SetStatusBarColor(1, 0.3, 0.3, 1); self.txt:SetText(moving and "|cffff3030STOP - SHOT WAITING|r" or "")
          end
        end)
        s.bar = f
      end)
      coroutine.resume(co)
    end
    if s.bar then
      if reg and reg ~= s.barReg then
        local co = coroutine.create(function()
          s.bar:SetParent(reg); s.bar:ClearAllPoints(); s.bar:SetPoint("TOPLEFT", reg, "BOTTOMLEFT", 0, -18)
        end)
        coroutine.resume(co)
        s.barReg = reg
      end
      if UnitRangedDamage then
        local okr, spd = try(UnitRangedDamage, "player")
        if okr and ok(spd) and type(spd) == "number" and spd > 0.5 then s.autoSpd = spd end
      end
      s.bar:Show()
    end
  elseif s.bar then
    s.bar:Hide()
  end

  local tag = trash and "|cffaaaaaaTRASH|r" or ""
  local bsig = {}
  for i, b in ipairs(bursts) do bsig[i] = b.key end
  local label = pick and string.upper(pick) or ""
  if hold and pick then label = "|cffff6060HOLD - SHOT|r\n" .. label end
  local waitEnd = waitLeft and (now + waitLeft) or 0
  local sig = table.concat({ tostring(hold), label, tostring(waitFor), math.floor(waitEnd * 10), tostring(nextPick), tostring(dim),
                             table.concat(bsig, ","), tag }, "|")
  local states = {
    ["1"] = { index = 1, name = label, icon = tex(shown), tag = tag, isNext = false, isBurst = false, isWarn = false, dim = dim,
              progressType = waitLeft and "timed" or "static", duration = waitLeft and (CD[waitFor] or 15) or 0,
              expirationTime = waitLeft and waitEnd or 0 },
    ["2"] = { index = 2, name = "", icon = tex(nextPick), tag = "", isNext = true, isBurst = false, isWarn = false, dim = false },
  }
  for i, b in ipairs(bursts) do
    if i > 3 then break end
    states["b" .. i] = { index = 2 + i, name = b.label, icon = b.icon, tag = "", isNext = false, isBurst = true, isWarn = false, dim = false }
  end
  return finish(states, sig)
end
