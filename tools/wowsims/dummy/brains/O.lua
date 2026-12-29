function(allstates, event, ...)
  -- Rogue Next Button v3. Forever hides debuffs, cooldowns and enemy health from addons in combat, so this keeps
  -- its own notes from your casts, combo points, energy and bag counts.
  -- Row: [press now] [next] [burst items when due]. Out of combat in dungeons/raids: poison warning.
  -- /rnb trash  cycles trash mode: auto (skip Rupture on dungeon/raid trash) -> always on -> off.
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

  -- rogue only: Forever's engine ignores WeakAuras' plain class load setting
  if UnitClass then
    local _, myClass = UnitClass("player")
    if myClass ~= "ROGUE" then return hideAll() end
  end

  local s = e.s
  if s and not e.makeReport then
    local SHORT = { ["Hemorrhage"] = "Hemo", ["Shank"] = "Shank", ["Death Mark"] = "DM", ["Rupture"] = "Rup", ["Garrote"] = "Gar",
      ["Ghostly Strike"] = "GS", ["Eviscerate"] = "Evis", ["Vanish"] = "Van", ["Preparation"] = "Prep", ["Premeditation"] = "Premed",
      ["Eureka!"] = "Eureka", ["Cold Blood"] = "CB", ["Slice and Dice"] = "SnD", ["Kick"] = "Kick", ["Kidney Shot"] = "Kidney",
      ["Restore Energy"] = "Tea", ["Thistle Tea"] = "Tea", ["Major Frenzy Potion"] = "Frenzy", ["Goblin Sapper Charge"] = "Sapper",
      ["Dense Dynamite"] = "Dynamite" }
    local IGNORE = { ["Auto Attack"] = 1, ["Attack"] = 1, ["Stealth"] = 1 }
    local ROT = { ["Hemorrhage"] = 1, ["Shank"] = 1, ["Death Mark"] = 1, ["Rupture"] = 1, ["Garrote"] = 1, ["Ghostly Strike"] = 1,
      ["Eviscerate"] = 1, ["Premeditation"] = 1 }
    e.makeReport = function(now)
      local st = e.s
      if not st.t0 or not st.log then return end
      local len = (st.outSince or now) - st.t0
      local cfg2 = e.config or {}
      if len < 20 then return end
      if (cfg2.report2 or 1) == 1 and not st.boss then return end
      local m = len / 60
      local cnt, dm4, dm5, rot, followed, first = {}, 0, 0, 0, 0, {}
      for _, x in ipairs(st.log) do
        if not IGNORE[x.n] then
          cnt[x.n] = (cnt[x.n] or 0) + 1
          if x.n == "Death Mark" then if (x.cp or 0) >= 5 then dm5 = dm5 + 1 else dm4 = dm4 + 1 end end
          if ROT[x.n] then rot = rot + 1; if x.sug == x.n then followed = followed + 1 end end
          if #first < 18 then first[#first + 1] = SHORT[x.n] or x.n end
        end
      end
      local order = { "Hemorrhage", "Shank", "Death Mark", "Rupture", "Garrote", "Ghostly Strike", "Eviscerate", "Vanish", "Preparation", "Eureka!", "Premeditation" }
      local cpm = {}
      for _, k in ipairs(order) do
        if cnt[k] then cpm[#cpm + 1] = (SHORT[k] or k) .. " " .. string.format("%.1f", cnt[k] / m) end
      end
      for k, c in pairs(cnt) do
        local listed = false
        for _, o in ipairs(order) do if o == k then listed = true end end
        if not listed then cpm[#cpm + 1] = (SHORT[k] or k) .. " x" .. c end
      end
      local burst = {}
      for _, x in ipairs(st.log) do
        local sh = SHORT[x.n]
        if sh == "Tea" or sh == "Frenzy" or sh == "Sapper" or sh == "Dynamite" or sh == "Eureka" or sh == "Van" or sh == "Prep" then
          burst[#burst + 1] = sh .. "@" .. math.floor(x.t + 0.5)
        end
      end
      for _, x in ipairs(st.items_used or {}) do burst[#burst + 1] = x.k .. "(bag)@" .. math.floor(x.t + 0.5) end
      local acc = st.acc or { t = 1, gar = 0, rup = 0 }
      local tt = math.max(1, acc.t)
      local lines = {
        string.format("RNB report | %s | %s | %ds | %s", date and date("%Y-%m-%d %H:%M") or "?", tostring(st.enc or st.who or "?"), math.floor(len + 0.5), st.boss and "boss" or "trash"),
        string.format("followed button: %d/%d rotation presses (%d%%) | dodged finishers: %d", followed, rot, rot > 0 and math.floor(followed / rot * 100 + 0.5) or 0, st.dodges or 0),
        "per min: " .. table.concat(cpm, ", "),
        string.format("Death Mark: %d at 5 pts, %d at 4 or less", dm5, dm4),
        string.format("bleeds (button's timers): Garrote up %d%%, Rupture up %d%%", math.floor(acc.gar / tt * 100 + 0.5), math.floor(acc.rup / tt * 100 + 0.5)),
        "burst/items (sec): " .. (#burst > 0 and table.concat(burst, " ") or "none"),
        "first presses: " .. table.concat(first, " > "),
      }
      -- presses that didn't match the button
      local miss = {}
      for _, x in ipairs(st.log) do
        if ROT[x.n] and x.sug and x.sug ~= x.n and #miss < 12 then
          miss[#miss + 1] = "@" .. math.floor(x.t + 0.5) .. " " .. (SHORT[x.n] or x.n) .. " (said " .. (SHORT[x.sug] or x.sug) .. ")"
        end
      end
      lines[#lines + 1] = "misses: " .. (#miss > 0 and table.concat(miss, ", ") or "none")
      local R = st.rd or {}
      lines[#lines + 1] = string.format("readouts: game cooldowns in combat %s, game said ready too early %dx, failed presses %d, snoozed icons %d",
        R.cdLive and "readable" or "hidden", st.rdWrong or 0, st.fails or 0, st.snoozes or 0)
      e.lastReport = table.concat(lines, "\n")
      for _, ln in ipairs(lines) do print(ln) end
    end
  end
  if not s then
    s = { cd = {}, deb = {}, cp = 0, prevCp = 0, cpAt = 0, last = 0, gsMiss = 0, gWin = 0, noteUntil = 0,
          redoGS = 0, glowed = {}, items = {} }
    e.s = s
  end
  if event == "FRAME_UPDATE" and now - s.last < 0.1 then return false end
  s.last = now

  -- settings live in the aura's Custom Options tab (WeakAuras blocks chat commands and pcall in custom code)
  local cfg = e.config or {}
  -- WeakAuras' sandbox turns pcall into a do-nothing function, so this stands in for it: same returns, no protection
  local function try(f, ...)
    if type(f) ~= "function" then return nil end
    return true, f(...)
  end
  local trashMode = ({ "auto", "on", "off" })[cfg.trash or 1] or "auto"

  -- Death Mark build only: hide in any other spec (Jay, Dec 23). Rechecked when spells change and every 5 sec out of combat.
  -- which spec: run only in the Death Mark build (Jay, Dec 23). Manual override: /rnb off, /rnb on, /rnb auto (saved).
  local DM_IDS = { 1316709, 1325756, 1325757, 1325758 }   -- Death Mark ranks (WoWSims Forever spell data)
  local MUT_IDS = { 399956, 1241582, 1241584 }             -- Mutilate ranks
  local HEMO_IDS = { 16511 }                               -- Hemorrhage
  local function learned(list)
    -- true / false when the game answers, nil when it can't tell; also returns what each check said
    local said, yes, no = {}, false, false
    local tests = {}
    if IsPlayerSpell then tests[#tests + 1] = { IsPlayerSpell, "IsPlayerSpell" } end
    if C_SpellBook and C_SpellBook.IsSpellKnown then tests[#tests + 1] = { C_SpellBook.IsSpellKnown, "C_SpellBook.IsSpellKnown" } end
    if IsSpellKnown then tests[#tests + 1] = { IsSpellKnown, "IsSpellKnown" } end
    for _, t in ipairs(tests) do
      for _, id in ipairs(list) do
        local good, r = try(t[1], id)
        local txt = (not good) and "error" or (r == nil and "nil") or (secret(r) and "secret") or tostring(r)
        said[#said + 1] = t[2] .. "(" .. id .. ")=" .. txt
        if good and r ~= nil and not secret(r) then if r then yes = true else no = true end end
      end
    end
    if yes then return true, said end
    if no then return false, said end
    return nil, said
  end
  local function talentRank(want)
    -- reads the talent window directly: returns the rank (0 = not taken), or nil if this game has no such API
    if not GetNumTalentTabs or not GetTalentInfo then return nil end
    local good, tabs = try(GetNumTalentTabs)
    if not good or not tabs or secret(tabs) then return nil end
    for tab = 1, tabs do
      local g2, n = try(GetNumTalents, tab)
      if g2 and n and not secret(n) then
        for i = 1, n do
          local g3, name, _, _, _, rank = try(GetTalentInfo, tab, i)
          if g3 and name and not secret(name) and name == want then
            return (rank and not secret(rank)) and rank or nil
          end
        end
      end
    end
    return nil
  end
  -- the way WeakAuras' own talent loading reads talents: active talent set -> node -> rank
  local DM_NODE, DM_ENTRY = 110866, 137864                 -- Death Mark's talent node and entry (from Warcraft Logs)
  local function nodeRank(nodeId, entryId)
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetNodeInfo) then return nil, "no talent-node API" end
    local g1, configId = try(C_ClassTalents.GetActiveConfigID)
    if not g1 or not configId or secret(configId) then return nil, "no active talent set" end
    local g2, node = try(C_Traits.GetNodeInfo, configId, nodeId)
    if not g2 or type(node) ~= "table" or not node.ID or node.ID == 0 then return nil, "node not found in set " .. tostring(configId) end
    local rank = node.activeRank or node.ranksPurchased or 0
    if node.activeEntry and node.activeEntry.entryID and entryId then
      rank = (node.activeEntry.entryID == entryId) and (node.activeEntry.rank or rank) or rank
    end
    if secret(rank) then return nil, "rank hidden" end
    return rank, "talent set " .. tostring(configId)
  end
  local function specName()
    local G = C_SpecializationInfo and C_SpecializationInfo.GetSpecialization or GetSpecialization
    local I = C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo or GetSpecializationInfo
    if not G or not I then return "unknown" end
    local g1, idx = try(G)
    if not g1 or type(idx) ~= "number" or idx < 1 then return "unknown" end
    local g2, id, name = try(I, idx)
    return g2 and (tostring(name) .. " (" .. tostring(id) .. ")") or "unknown"
  end
  local function decide()
    local mode = cfg.mode or 1
    if mode == 3 then return false, "turned off in Custom Options" end
    if mode == 2 then return true, "set to always on in Custom Options" end
    local slot = cfg.slot or 1
    if slot ~= 1 then
      local GG = GetActiveTalentGroup or (C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup) or GetActiveSpecGroup
      local okg, grp = try(GG)
      if okg and ok(grp) and type(grp) == "number" then
        local want = slot - 1
        if grp ~= want then return false, "you're on talent slot " .. grp .. ", PvE is set to slot " .. want end
      end
    end
    local nr = nodeRank(DM_NODE, DM_ENTRY)
    if nr ~= nil then
      if nr > 0 then return true, "Death Mark is in your active talents" end
      return false, "Death Mark is not in your active talents (other spec)"
    end
    local rank = talentRank("Death Mark")
    if rank ~= nil then
      if rank > 0 then return true, "Death Mark talent " .. rank .. "/1" end
      return false, "Death Mark talent 0/1 (not your PvE spec)"
    end
    local dm = learned(DM_IDS)
    local mut = learned(MUT_IDS)
    local hemo = learned(HEMO_IDS)
    if mut == true then return false, "Mutilate is learned (not the Death Mark build)" end
    if dm == true then return true, "Death Mark is learned" end
    if dm == false then return false, "Death Mark is not learned" end
    if hemo == false then return false, "Hemorrhage is not learned" end
    return true, "the game couldn't tell, so it stays on (set Off in Custom Options)"
  end
  local function detail()
    local nr, how = nodeRank(DM_NODE, DM_ENTRY)
    return "spec " .. specName() .. ", Death Mark node rank " .. tostring(nr) .. " (" .. tostring(how) .. ")"
  end
  local inCombatNow = InCombatLockdown and InCombatLockdown()
  local specEvent = event == "SPELLS_CHANGED" or event == "TRAIT_CONFIG_UPDATED" or event == "PLAYER_TALENT_UPDATE"
    or event == "PLAYER_SPECIALIZATION_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED"
  if specEvent or s.dmKnown == nil or (not inCombatNow and now - (s.dmAt or 0) > 5) then
    local was = s.dmKnown
    s.dmKnown, s.dmHow = decide()
    s.dmAt = now
    if was ~= s.dmKnown and cfg.report ~= false then
      print("|cffffd100Rogue Next Button|r " .. (s.dmKnown and "|cff40ff40ON|r" or "|cffff4040OFF|r") .. " - " ..
            tostring(s.dmHow) .. "  [" .. detail() .. "]")
    end
  end
  -- PvP: stay out of the way in battlegrounds, arenas, and whenever your target is an enemy player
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
  if not s.dmKnown or pvpNow then
    local L = LibStub and LibStub("LibCustomGlow-1.0", true)
    if L then for f in pairs(s.glowed) do try(L.PixelGlow_Stop, f, "RogueNext") end end
    s.glowed = {}; s.glowSpell = nil; s.sig = nil
    return hideAll()
  end

  ---------------------------------------------------------------- bar glow
  local LCG = LibStub and LibStub("LibCustomGlow-1.0", true)
  local function glowOff()
    if LCG then for f in pairs(s.glowed) do try(LCG.PixelGlow_Stop, f, "RogueNext") end end
    s.glowed = {}
    s.glowSpell = nil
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
    for _, f in ipairs(buttons()) do
      local okv, vis = try(f.IsVisible, f)
      if okv and vis then
        local slot = f._state_action or f.action or (f.GetAttribute and f:GetAttribute("action"))
        if type(slot) == "number" and spellOnSlot(slot) == spell then
          if try(LCG.PixelGlow_Start, f, { 0.3, 0.75, 1, 1 }, 10, 0.3, nil, 2, 0, 0, true, "RogueNext") then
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
  local cp = UnitPower and UnitPower("player", 4)
  if not ok(cp) then cp = GetComboPoints and GetComboPoints("player", "target") end
  if ok(cp) and cp ~= s.cp then s.prevCp = s.cp; s.cp = cp; s.cpAt = now end
  cp = s.cp
  local energy = UnitPower and UnitPower("player", 3)
  if not ok(energy) then energy = nil end

  -- which target the bleed notes belong to. When the game hides the target's ID in combat, tell targets apart by
  -- the boss frames, then by target swaps, so swapping to an add never borrows the boss's bleed timers.
  if event == "PLAYER_TARGET_CHANGED" then s.tswap = (s.tswap or 0) + 1; if s.t0 then s.backAt = now end end
  local function tkey()
    local g = UnitGUID and UnitGUID("target")
    if ok(g) then return g end
    if UnitIsUnit then
      for i = 1, 5 do
        local okb, isB = try(UnitIsUnit, "target", "boss" .. i)
        if okb and ok(isB) and isB then return "boss" .. i end
      end
    end
    return "t" .. (s.tswap or 0)
  end
  local function left(name)
    local t = s.deb[tkey()]
    return t and t[name] and (t[name] - now) or 0
  end
  local function put(name, dur)
    local k = tkey()
    s.deb[k] = s.deb[k] or {}
    s.deb[k][name] = now + dur
  end
  s.rd = s.rd or {}
  s.rdSeen = s.rdSeen or {}
  local realCd = {}
  local function cd(name)
    if realCd[name] == nil then
      realCd[name] = false
      if C_Spell and C_Spell.GetSpellCooldown then
        local okc, info = try(C_Spell.GetSpellCooldown, name)
        if okc and type(info) == "table" and ok(info.duration) and ok(info.startTime) and type(info.duration) == "number" then
          s.rd.cd = true
          if info.duration > 1.6 and info.startTime > 0 then realCd[name] = math.max(0, info.startTime + info.duration - now)
          else realCd[name] = 0 end
        end
      end
    end
    -- the game's number can only add time, never clear it: it has read "ready" while Death Mark was still cooling down
    local mine = math.max(0, (s.cd[name] or 0) - now)
    local real = realCd[name]
    if real then
      local inC = UnitAffectingCombat and UnitAffectingCombat("player")
      if ok(inC) and inC then
        s.rd.cdLive = true
        if mine > 1.5 and real < 0.5 and s.t0 and not s.rdSeen[name .. math.floor(s.cd[name] or 0)] then
          s.rdSeen[name .. math.floor(s.cd[name] or 0)] = true
          s.rdWrong = (s.rdWrong or 0) + 1
        end
      end
      local inC2 = UnitAffectingCombat and UnitAffectingCombat("player")
      if ok(inC2) and not inC2 then s.cd[name] = now + real; mine = real end
      return math.max(mine, real)
    end
    return mine
  end

  local CD = { ["Death Mark"] = 10, ["Shank"] = 10, ["Ghostly Strike"] = 20, ["Preparation"] = 600, ["Vanish"] = 300,
               ["Eureka!"] = 120, ["Premeditation"] = 120 }
  local FIN = { ["Rupture"] = 1, ["Expose Armor"] = 1, ["Death Mark"] = 1, ["Eviscerate"] = 1, ["Slice and Dice"] = 1, ["Kidney Shot"] = 1 }
  local BUILD = { ["Ghostly Strike"] = 1, ["Garrote"] = 1 }

  if event == "UNIT_SPELLCAST_SUCCEEDED" then
    local unit, _, id = ...
    if unit == "player" and ok(id) then
      local name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id))
      if ok(name) and name == "Death Mark" then s.dmID = id end
      if ok(name) then
        local OPEN = { ["Garrote"] = 1, ["Premeditation"] = 1, ["Cheap Shot"] = 1, ["Ambush"] = 1, ["Hemorrhage"] = 1,
                       ["Shank"] = 1, ["Ghostly Strike"] = 1, ["Sinister Strike"] = 1, ["Mutilate"] = 1 }
        if not s.t0 and OPEN[name] then s.t0 = now; s.leftAt = nil end
        -- first cast after 4s+ with nothing landing: you were away from the target (moving, a mechanic, a swap)
        if s.t0 and s.okAt and now - s.okAt > 4 then s.backAt = now end
        s.okAt = now
        if s.t0 then
          s.log = s.log or {}
          local fresh0 = now - s.cpAt < 0.3
          local cpb = (FIN[name] and fresh0 and s.prevCp > s.cp) and s.prevCp or s.cp
          local sug = s.shownPick
          if s.shownAt and now - s.shownAt < 0.4 and s.shownPrev then sug = s.shownPrev end -- what was on screen as you pressed
          if name == s.shownPrev and s.shownAt and now - s.shownAt < 0.4 then sug = name end
          s.log[#s.log + 1] = { t = now - s.t0, n = name, sug = sug, cp = cpb, hp = s.hpNow }
        end
        if CD[name] then s.cd[name] = now + CD[name] end
        if name == "Ghostly Strike" then s.redoGS = 0 end
        if name == "Vanish" then s.vanishAt = now end
        if name == "Death Mark" then s.dmAt2 = now end              -- Death Mark's 6-second burst window starts
        if name == "Eureka!" then s.eurekaAt = now end
        -- item uses show up as casts too (seen in the top rogues' logs): note them even if the bag count lags
        local ITEMCAST = { ["Restore Energy"] = "tea", ["Thistle Tea"] = "tea", ["Major Frenzy Potion"] = "frenzy",
                           ["Goblin Sapper Charge"] = "sapper", ["Cloud of Chained Essence"] = "essence" }
        local ik = ITEMCAST[name]
        if ik then s.cd["item:" .. ik] = now + ((ik == "frenzy") and 120 or (ik == "essence") and 60 or 300) end
        if name == "Preparation" then
          -- resets Vanish, Ghostly Strike, Shank and Premeditation; not Death Mark (WoWSims Forever's Preparation)
          for _, k in ipairs({ "Vanish", "Ghostly Strike", "Shank", "Premeditation" }) do s.cd[k] = 0 end
          if s.gsMiss > now then s.redoGS = now + 5 end
          s.gsMiss = 0
        end
        local fresh = now - s.cpAt < 0.3
        if FIN[name] then
          local before = (fresh and s.prevCp > s.cp) and s.prevCp or s.cp
          s.pend = { name = name, before = before, at = now, target = tkey(), fin = true }
        elseif BUILD[name] then
          local before = (fresh and s.prevCp < s.cp) and s.prevCp or s.cp
          s.pend = { name = name, before = before, at = now, target = tkey(), fin = false }
        end
      end
    end
  elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_FAILED_QUIET" then
    local unit, _, id = ...
    if unit == "player" and ok(id) then
      local name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id))
      local SIDE = { ["Vanish"] = "vanish", ["Preparation"] = "prep", ["Eureka!"] = "eureka", ["Restore Energy"] = "tea", ["Cloud of Chained Essence"] = "essence",
                     ["Thistle Tea"] = "tea", ["Major Frenzy Potion"] = "frenzy", ["Goblin Sapper Charge"] = "sapper",
                     ["Dense Dynamite"] = "dynamite", ["Premeditation"] = "premed" }
      local key = ok(name) and SIDE[name]
      if key and s.shownB and s.shownB[key] then
        s.snooze = s.snooze or {}; s.snooze[key] = now + 30
        if s.t0 then s.fails = (s.fails or 0) + 1 end
      end
    end
  elseif event == "UI_ERROR_MESSAGE" then
    local _, msg = ...
    if ok(msg) and ERR_ITEM_COOLDOWN and msg == ERR_ITEM_COOLDOWN and s.shownB then
      local only, n = nil, 0
      for k in pairs(s.shownB) do if k == "tea" or k == "frenzy" or k == "sapper" or k == "dynamite" then only = k; n = n + 1 end end
      if n == 1 then s.snooze = s.snooze or {}; s.snooze[only] = now + 30; if s.t0 then s.fails = (s.fails or 0) + 1 end end
    end
  elseif event == "ENCOUNTER_START" then
    local _, encName = ...
    if ok(encName) then s.enc = encName; s.encAt = now end
  elseif event == "PLAYER_REGEN_DISABLED" then
    if not s.t0 then s.t0 = now end
    s.leftAt = nil
  elseif event == "PLAYER_REGEN_ENABLED" then
    s.leftAt = now -- Vanish drops combat for a moment: keep the notes until we've really been out a while
  end

  -- Blood Splatter adds 9s to Garrote and 6s to Rupture (WoWSims Forever spell data). Read from your talents; assume it if unknown.
  if s.bsAt == nil or now - s.bsAt > 5 or specEvent then
    local r = nodeRank(105718, 130447)
    s.bs = (r == nil) and true or (r > 0)
    s.bsAt = now
  end
  local GAR = s.bs and 27 or 18
  local function rupLen(c) return (s.bs and 12 or 6) + 2 * c end
  local p = s.pend
  if p and p.target ~= tkey() then
    s.pend = nil   -- you swapped targets before the points moved: don't credit the new target with a bleed (friend's fix, Dec 28)
  elseif p then
    local landed
    if p.fin then landed = cp < p.before else landed = cp > p.before or p.before >= 5 end
    if landed then
      if p.name == "Rupture" then put("Rupture", rupLen(p.before))
      elseif p.name == "Expose Armor" then put("Expose Armor", 30)
      elseif p.name == "Garrote" then put("Garrote", GAR)
      elseif p.name == "Ghostly Strike" then s.gWin = now + 7 end
      s.pend = nil
    elseif now - p.at > 0.6 then
      s.note = p.name
      s.noteUntil = now + 3
      s.dodges = (s.dodges or 0) + 1
      if p.name == "Ghostly Strike" then s.gsMiss = now + 7 end
      s.pend = nil
    end
  end

  ---------------------------------------------------------------- burst items: notice use from bag counts
  local ITEMS = {
    frenzy = { id = 250943, name = "Major Frenzy Potion", cd = 120, label = "FRENZY" },
    tea = { id = 7676, name = "Thistle Tea", cd = 300, label = "THISTLE TEA" },
    sapper = { id = 10646, name = "Goblin Sapper Charge", cd = 300, label = "SAPPER" },
    dynamite = { id = 18641, name = "Dense Dynamite", cd = 0, label = "DYNAMITE" },
    mongoose = { id = 13452, name = "Elixir of the Mongoose", last = 3600, label = "MONGOOSE" },
    firewater = { id = 12820, name = "Winterfall Firewater", last = 1200, label = "FIREWATER" },
    juju = { id = 12451, name = "Juju Power", last = 1800, label = "JUJU POWER" },
  }
  s.until_ = s.until_ or {}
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
    if n and was and n < was and (key == "sapper" or key == "dynamite") then s.explAt = now end
    if n and was and n < was then
      if s.t0 then s.items_used = s.items_used or {}; table.insert(s.items_used, { k = key, t = now - s.t0 }) end
      if it.cd and it.cd > 0 then s.cd["item:" .. key] = now + it.cd end
      if it.last then s.until_[key] = now + it.last; if time then e.saved.drank[key] = time() end end
    end
    if n then s.items[key] = n end
  end
  -- is an elixir's buff on you? read the game if it lets us, else our own timer from when you drank it
  -- Is an elixir's buff on you? Forever's WeakAuras throws an error if an aura reads your buffs by index in a raid
  -- (GetAuraDataByIndex, AuraUtil, UnitBuff), so this never does. It goes by when you drank one (bag count drop,
  -- remembered across reloads) and the one by-name lookup that's allowed. Unknown means no nag (Jay, Dec 28).
  e.saved = e.saved or {}
  e.saved.drank = e.saved.drank or {}
  local function buffOn(key)
    local it = ITEMS[key]
    local wall = time and time() or 0
    if s.until_[key] and s.until_[key] > now then return true end
    local drank = e.saved.drank[key]
    if it.last and drank and wall - drank < it.last then return true end
    if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
      local okc, a = try(C_UnitAuras.GetAuraDataBySpellName, "player", it.name, "HELPFUL")
      if okc and a and not secret(a) then return true end
    end
    if it.last and drank and wall - drank >= it.last then return false end   -- you drank one and it has run out
    return nil
  end
  local function have(key) return (s.items[key] or 0) > 0 end
  local itemCdFn = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
  local function itemReady(key)
    local it = ITEMS[key]
    if itemCdFn and it then
      local okc, st, du = try(itemCdFn, it.id)
      if okc and ok(st) and ok(du) and type(st) == "number" and type(du) == "number" then
        s.rd.item = true
        local realReady = st == 0 or du <= 1.6 or (st + du - now) <= 0
        if not realReady then
          local left = st + du - now
          local inC3 = UnitAffectingCombat and UnitAffectingCombat("player")
          if ok(inC3) and not inC3 and left > cd("item:" .. key) + 0.5 then s.cd["item:" .. key] = now + left end
        end
        return realReady and cd("item:" .. key) == 0
      end
    end
    return cd("item:" .. key) == 0
  end
  -- between fights, pull the game's real cooldowns into the button's timers (catches casts it missed, /reload, etc.)
  do
    local inC4 = UnitAffectingCombat and UnitAffectingCombat("player")
    if ok(inC4) and not inC4 and now - (s.syncAt or 0) > 2 then
      s.syncAt = now
      for name in pairs(CD) do cd(name) end
      for key, it in pairs(ITEMS) do if it.cd and it.cd > 0 then itemReady(key) end end
    end
  end
  local function itemIcon(id)
    return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
  end

  ---------------------------------------------------------------- where are we?
  local fighting = UnitAffectingCombat and UnitAffectingCombat("player")
  if not ok(fighting) then fighting = true end
  local stealthNow = IsStealthed and IsStealthed()
  stealthNow = ok(stealthNow) and stealthNow or false
  if not fighting and s.vanishAt and now - s.vanishAt < 12 then fighting = true end -- vanished mid-fight
  if not fighting and s.leftAt and now - s.leftAt < 3 then fighting = true end      -- brief combat drop
  if fighting then s.outSince = nil else s.outSince = s.outSince or now end
  if fighting and not s.t0 then s.t0 = now end
  if fighting and s.t0 and not s.who and UnitName then
    local nm = UnitName("target")
    if ok(nm) and nm then s.who = nm end
  end
  if not fighting and now - (s.outSince or now) > 3 and s.t0 then
    if not s.who and UnitName then local nm = UnitName("target"); if ok(nm) and nm then s.who = nm end end
    s.deb = {}; s.pend = nil; s.t0 = nil; s.vanishAt = nil; s.okAt = nil; s.backAt = nil -- really out of combat: new fight next time
    s.log = nil; s.items_used = nil; s.dodges = nil; s.acc = nil; s.accAt = nil; s.who = nil; s.boss = nil
    s.enc = nil; s.encAt = nil; s.kathrisAt = nil; s.rdWrong = nil; s.rdSeen = {}; s.rd = {}; s.fails = nil; s.snoozes = nil; s.hpSeen = nil; s.hpMark = nil; s.hpHow = nil; s.hpNow = nil; s.snooze = {}; s.shownSince = {}
  end
  local inInst, instType = false, nil
  if IsInInstance then
    local a, b = IsInInstance()
    if ok(a) then inInst = a end
    if ok(b) then instType = b end
  end
  inInst = inInst and (instType == "party" or instType == "raid")

  local function tex(n) return (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(n)) or (GetSpellTexture and GetSpellTexture(n)) end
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

  ---------------------------------------------------------------- out of combat: poison check in dungeons/raids
  if not fighting then
    glowOff()
    if inInst and GetWeaponEnchantInfo then
      local r = { try(GetWeaponEnchantInfo) }
      if r[1] then
        local mh, mhExp, oh, ohExp = r[2], r[3], r[6], r[7]
        local hasOH = GetInventoryItemID and GetInventoryItemID("player", 17)
        local msg
        local function bad(has, exp) return ok(has) and (not has or (ok(exp) and exp < 300000)) end
        local function txt(has, exp) if not has then return "NONE" end return math.floor((exp or 0) / 60000) .. "m" end
        if bad(mh, mhExp) then msg = "MAIN HAND " .. txt(mh, mhExp) end
        if ok(hasOH) and hasOH and bad(oh, ohExp) then msg = (msg and msg .. "\n" or "") .. "OFF HAND " .. txt(oh, ohExp) end
        if msg then s.poisonMsg = msg else s.poisonMsg = nil end
      end
    end
    if inInst then
      local states, sig, i = {}, "warn", 0
      if s.poisonMsg then
        i = i + 1
        states["w" .. i] = { index = i, name = "POISON\n" .. s.poisonMsg, icon = "Interface\\Icons\\Ability_Poisons",
                             isWarn = true, isNext = false, isBurst = false, dodged = false, dim = false, pips = "", tag = "" }
        sig = sig .. "|p" .. s.poisonMsg
      end
      for _, key in ipairs({ "mongoose", "firewater", "juju" }) do
        if have(key) and buffOn(key) == false then   -- only when the game says it's missing
          i = i + 1
          states["w" .. i] = { index = i, name = ITEMS[key].label, icon = itemIcon(ITEMS[key].id), isWarn = true,
                               isNext = false, isBurst = false, dodged = false, dim = false, pips = "", tag = "" }
          sig = sig .. "|" .. key
        end
      end
      -- before the pull: Premeditation in stealth, then Garrote is the opener (top logs: Premed > Garrote)
      local okst, st = try(IsStealthed)
      local okt2, tgt = try(UnitExists, "target")
      local okcan, can = try(UnitCanAttack, "player", "target")
      if okst and ok(st) and st and okt2 and ok(tgt) and tgt and okcan and ok(can) and can then
        i = i + 1
        if cp <= 3 and cd("Premeditation") == 0 then
          states["w" .. i] = { index = i, name = "PREMED\nthen GARROTE", icon = tex("Premeditation"), isWarn = true,
                               isNext = false, isBurst = false, dodged = false, dim = false, pips = "", tag = "" }
          sig = sig .. "|premed"
        else
          states["w" .. i] = { index = i, name = "OPEN: GARROTE", icon = tex("Garrote"), isWarn = true,
                               isNext = false, isBurst = false, dodged = false, dim = false, pips = "", tag = "" }
          sig = sig .. "|garrote"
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
  if bossFight == nil then bossFight = true end -- can't tell: treat as boss (normal rotation)
  local trash = (trashMode == "on") or (trashMode == "auto" and inInst and not bossFight)
  -- an add during a boss fight (target isn't one of the boss frames): no bleeds, Ghostly Strike or cooldowns on it
  local onAdd = false
  if bossFight and trashMode == "auto" and UnitIsUnit then
    local anyBoss, isBoss = false, false
    for i = 1, 5 do
      local oke, ex = try(UnitExists, "boss" .. i)
      if oke and ok(ex) and ex then
        anyBoss = true
        local okb, b = try(UnitIsUnit, "target", "boss" .. i)
        if okb and ok(b) and b then isBoss = true end
      end
    end
    if anyBoss and not isBoss then onAdd = true; trash = true end
  end

  ---------------------------------------------------------------- boss scripts
  -- From top Subtlety kills on Warcraft Logs (Dec 28): 10 per boss for Chillhowl, Amethrax (Barrow Deeps), Bandalar and
  -- Gharalis (Hyjal Summit), 6 per boss for the rest of Hyjal. Times are seconds from the pull and landed within a few
  -- seconds on every kill unless noted; every/n repeats a cue. hp = boss health the game draws but never lets the aura
  -- read (same trick as EXECUTE). aoe = when the top rogues throw Sapper/Dynamite/Chained Essence (held until then).
  -- second = a second target the top rogues save burst for (Vanish into Garrote, Frenzy, Sapper, Tea on arrival);
  -- atHp = the first target's health when it arrives (Slice and Dice keeps your points over the swap), endHp = where
  -- that target's part ends (Kathris leaves Gharalis' encounter at his 40%).
  local BOSS = {
    -- Barrow Deeps
    ["Chillhowl"] = { spot = "melee, stay on him", cues = {
      { at = 9, text = "RIME SLAM", lead = 2 }, { at = 39, text = "FRIGID SQUALL", lead = 3 },       -- Squall 32-45s
      { at = 50, text = "FURIOUS SMASH", lead = 3 } } },                                              -- Smash 43-56s
    ["Amethrax"] = { spot = "melee, stay on him", cues = {
      { at = 33, text = "ATTUNEMENT", lead = 3 }, { at = 41, text = "CRYSTAL BREAKER", lead = 3 },
      { at = 63, text = "EXPULSION", lead = 4 }, { at = 94, text = "ATTUNEMENT", lead = 3 } } },
    -- Hyjal Summit
    ["Bandalar, Summit Guardian"] = { spot = "behind him, 2-4 yd", aoe = { 30, 50 }, cues = {
      { at = 31, text = "TREANTS: SAPPER + ESSENCE", lead = 5, len = 10 }, -- top rogues: Sapper/Dynamite/Chained Essence 29-46s
      { at = 49, text = "ROOTS", lead = 3 }, { at = 51, text = "HEAVEN'S WRATH", lead = 2 },
      { at = 110, text = "ROOTS", lead = 3 }, { at = 112, text = "HEAVEN'S WRATH", lead = 2 } } },
    ["Old Gloomlurker"] = { spot = "melee, ignore the Horrors", cues = {
      { at = 17, every = 18, n = 7, text = "GRUESOME WAIL", lead = 2 },
      { at = 33, every = 44, n = 3, text = "MISTS: STAY ON BOSS", lead = 2, len = 3 } } },  -- Horrors took 0% of top damage
    ["Gharalis the Abyssal"] = { spot = "big boss: melee from his side",
      second = { name = "Kathris", unit = "boss2", at = 48, len = 30, atHp = 0, endHp = 40 }, cues = {
      { at = 14, text = "MIASMA: DON'T STAND IN IT", lead = 2, len = 4 },  -- 3 of 10 top rogues ate 14-237 ticks of it
      { at = 32, text = "MIASMA: DON'T STAND IN IT", lead = 2, len = 4 } },
      hp = { pct = 10, text = "KATHRIS SOON\nSAVE BURST" } },              -- Kathris comes at Gharalis 0% (44-58s)
    ["Kathris the Haunted"] = { spot = "melee, ignore the Souls", aoe = { 38, 52 }, cues = {   -- starts at his ~40%
      { at = 22, text = "HAUNT", lead = 2 },
      { at = 33, every = 37.6, n = 4, text = "SOUL TETHER", lead = 2 },
      { at = 38, text = "SOULS: SAPPER", lead = 2, len = 6 } } },
    ["Ancient of Decay"] = { spot = "melee, stay on him", cues = {
      { at = 15.6, every = 18.3, n = 4, text = "ROTTING BREATH", lead = 2 },
      { at = 32, text = "SPORE EXPLOSION", lead = 3 } } },
    ["Time-Lost Battalion"] = { spot = "Vaelorian first", cues = {               -- the swaps move with your dps
      { at = 14.5, text = "FEL KINDLING", lead = 2 },
      { at = 33, text = "METAMORPHOSIS: BASALTUS NEXT", lead = 3, len = 4 } } },
    ["Sylvestris Dusksong"] = { spot = "Sylvestris first",
      second = { name = "Stormwraith", at = 36, len = 140, atHp = 78, endHp = 0 }, cues = {   -- 78% of top damage on him
      { at = 26, text = "RAIN OF ARROWS", lead = 2 },
      { at = 45.5, every = 15.6, n = 8, text = "STORM LEAP", lead = 2 },
      { at = 51, every = 34, n = 3, text = "RUINATION", lead = 3 } },
      hp = { pct = 80, text = "STORMWRAITH SOON\nSAVE BURST" } },
    ["Anara Chillwind"] = { spot = "melee, stay on her", cues = {
      { at = 20.6, every = 18.2, n = 3, text = "STARFALL", lead = 2 },
      { at = 14.5, every = 22.5, n = 3, text = "LUNAR MARK", lead = 2 } } },
    ["Elder Minderel"] = { spot = "Huntress Sylandris, then Aelandra", cues = {
      { at = 8, text = "HUNTRESS SYLANDRIS", lead = 2, len = 3 },
      { at = 17, every = 12, n = 4, text = "LUCENT BEAM", lead = 2 },
      { at = 30, text = "HUNTRESS AELANDRA", lead = 2, len = 3 } } },
    ["Tracker Stillwind"] = { spot = "melee, stay on him", cues = {
      { at = 46, text = "FROSTED ARMAMENTS", lead = 2 },
      { at = 58, text = "FREEZING TRAP", lead = 3 },
      { at = 60, every = 29, n = 4, text = "HOWLING WIND", lead = 3 },
      { at = 92, text = "FIERY ARMAMENTS", lead = 2 } } },
    ["Council of Thorns"] = { spot = "Mave first, then Baelin", aoe = { 42, 60 }, cues = {   -- Mave 48%, Baelin 37% of top damage
      { at = 33, every = 48.5, n = 3, text = "HURRICANE", lead = 3 },
      { at = 44, text = "KICK TRANQUILITY", lead = 2, len = 3 },              -- Mave's first one 22-86s
      { at = 43, text = "TREANTS: ESSENCE + DYNAMITE", lead = 4, len = 10 } } },
    ["Nythus the Dreambound"] = { spot = "melee, stay on him", aoe = { 29, 40 }, cues = {
      { at = 17, every = 18, n = 8, text = "BREATH OF DECAY", lead = 2 },
      { at = 30, every = 51, n = 3, text = "BRAMBLES: SAPPER", lead = 3, len = 5 },
      { at = 56, text = "UNSTABLE DREAM", lead = 3 },
      { at = 86, text = "DREAMLESS WAKING", lead = 3 } } },
    ["The Wild King"] = { spot = "melee, stay on him", cues = {
      { at = 26, text = "DREAMFALL", lead = 2 },
      { at = 62, text = "CONVOKE THE SPIRITS", lead = 3 },                    -- 56-70s
      { at = 73, text = "WILD SPIRIT FIXATE", lead = 3 } },
      hp = { pct = 36, text = "WILD FORM SOON" } },                            -- Wild Form at his 34-36%
  }
  local PRACTICE = { "Chillhowl", "Amethrax", "Bandalar, Summit Guardian", "Gharalis the Abyssal", "Old Gloomlurker",
    "Kathris the Haunted", "Ancient of Decay", "Time-Lost Battalion", "Sylvestris Dusksong", "Anara Chillwind",
    "Elder Minderel", "Tracker Stillwind", "Council of Thorns", "Nythus the Dreambound", "The Wild King" }
  local bossName, practicing = s.enc, false
  if not bossName and bossFight then
    local okn, nm = try(UnitName, "boss1")
    if okn and ok(nm) and BOSS[nm] then bossName = nm end
  end
  if not bossName and (cfg.practice or 1) > 1 then bossName = PRACTICE[cfg.practice - 1]; practicing = true end
  local B = bossName and BOSS[bossName]
  if bossName and not B then
    local low = string.lower(bossName)
    for name, def in pairs(BOSS) do
      local first = string.lower((string.match(name, "^[^,]+")))
      if string.find(low, first, 1, true) or string.find(string.lower(name), low, 1, true) then B = def; bossName = name; break end
    end
  end
  local bt = (s.encAt and (now - s.encAt)) or (s.t0 and (now - s.t0)) or 0
  -- the second target is up (named so, or the second boss frame); practice mode plays it from its usual time
  local kathris = false
  if B and B.second then
    if practicing then
      kathris = bt >= B.second.at and bt < B.second.at + (B.second.len or 30)
    else
      if B.second.unit then
        local okb, b2 = try(UnitIsUnit, "target", B.second.unit)
        if okb and ok(b2) and b2 then kathris = true end
      end
      local okn, nm = try(UnitName, "target")
      if okn and ok(nm) and nm == B.second.name then kathris = true end
    end
    if kathris then
      s.kathrisAt = s.kathrisAt or now
      onAdd = false; trash = false     -- full rotation on it: Garrote, Rupture, Ghostly, Death Mark (top logs)
    end
  end
  local cueText, cueKind = nil, nil
  if B and B.cues then
    for _, c in ipairs(B.cues) do
      for k = 0, (c.n or 1) - 1 do
        local at = c.at + k * (c.every or 0)
        if bt >= at - (c.lead or 3) and bt < at + (c.len or 2) then
          cueText = (bt < at) and (c.text .. " " .. math.ceil(at - bt)) or c.text
          cueKind = c.kind
          break
        end
      end
      if cueText then break end
    end
  end
  if B and bt < 6 and not cueText then cueText = string.upper(B.spot) end
  if kathris and s.kathrisAt and now - s.kathrisAt < 8 then
    cueText = string.upper(B.second.name) .. ((cd("Vanish") == 0) and ": VANISH > GARROTE" or ": EVERYTHING ON HIM")
  end

  ---------------------------------------------------------------- the priority
  local stealth = IsStealthed and IsStealthed()
  local v = {
    cp = cp, dm = cd("Death Mark"), shank = cd("Shank"), gs = cd("Ghostly Strike"), prep = cd("Preparation"),
    rup = left("Rupture"), ea = left("Expose Armor"), gar = left("Garrote"),
    stealth = ok(stealth) and stealth or false, gWin = math.max(0, s.gWin - now), trash = trash,
    premed = cd("Premeditation"), van = math.min(cd("Vanish"), cd("Preparation")), energy = energy or 100,
    back = (s.backAt ~= nil and now - s.backAt < 10),
  }
  local function decide(v)
    local garroteOk = v.stealth or v.gWin > 0
    local garroteNow = garroteOk and (v.cp <= 3 or v.stealth or v.gWin < 2.5)
    -- in stealth (opener or after Vanish) with room for its 2 points (Jay, Dec 28: it skipped Premed after Vanish with points)
    if v.stealth and v.cp <= 3 and v.premed == 0 then return "Premeditation" end  -- 46 of the top 50 open with it
    if v.stealth and v.gar <= 2 then return "Garrote" end                              -- never waste stealth on anything else
    -- top 40 Subtlety logs (Dec 28): Death Mark on cooldown at 5 points (84%), 4 only when waiting would cost time
    -- back on the target after being away and Rupture fell off: Rupture first, then Death Mark (dummy, Dec 28)
    if v.back and not v.trash and v.rup <= 0 and v.cp >= 4 then return "Rupture" end
    if v.dm == 0 and (v.cp >= 5 or (v.cp >= 4 and v.energy < 60)) then return "Death Mark" end
    -- Garrote right after Ghostly Strike (only Death Mark comes first), like the top rogues (1-2s)
    if v.gWin > 0 and v.gar <= 5 then return "Garrote" end
    if v.shank == 0 and v.cp <= 3 and v.energy <= 85 then return "Shank" end
    if garroteNow and v.gar <= (v.gWin > 0 and 2 or 0) then return "Garrote" end
    -- Rupture at 4+ points only (target dummy, Dec 28: 3-point Ruptures cost ~8 dps)
    if not v.trash and v.rup <= 2 and v.cp >= 4 and v.dm > 2 then return "Rupture" end
    -- Ghostly Strike sets up the Garrote reapply in Garrote's last 4s; Vanish only covers it when Ghostly is down
    -- (shown dimmed below 50 energy: wait for it, so the Garrote after it is affordable; top rogues: median 64 at Ghostly)
    if v.gs == 0 and v.cp <= 4 and v.gWin == 0 and v.gar <= 4 and not v.trash then return "Ghostly Strike" end
    if v.shank == 0 and v.cp <= 3 then return "Shank" end
    -- 5 points and Death Mark on cooldown: pool energy for it instead of wasting a point (WoWSims' rotation does this;
    -- the icon shows Death Mark's cooldown swipe: wait for it). No Eviscerate in the Death Mark build: it lost dps.
    if v.cp >= 5 and v.energy < 75 then return "Death Mark" end
    return "Hemorrhage"
  end
  local function after(v, pick)
    local n = {}
    for k, x in pairs(v) do n[k] = x end
    local gain = { Hemorrhage = 1, ["Ghostly Strike"] = 1, Garrote = 2, Shank = 2, Premeditation = 2 }
    if gain[pick] then n.cp = math.min(5, n.cp + gain[pick]) end
    if FIN[pick] then
      if pick == "Rupture" then n.rup = rupLen(n.cp) end
      n.cp = 0
    end
    if pick == "Garrote" then n.gar = GAR; n.stealth = false; n.gWin = 0 end
    if pick == "Premeditation" then n.premed = 120 end
    if pick == "Ghostly Strike" then n.gWin = 7 end
    if pick == "Death Mark" then n.dm = 10 elseif pick == "Shank" then n.shank = 10; n.energy = math.min(100, n.energy + 25) elseif pick == "Ghostly Strike" then n.gs = 20 end
    local ecost = { Hemorrhage = 30, ["Ghostly Strike"] = 40, Garrote = 30, ["Death Mark"] = 35, Rupture = 25, Eviscerate = 35 }
    n.energy = math.min(100, math.max(0, n.energy - (ecost[pick] or 0)) + 12)
    local step = (pick == "Premeditation") and 0 or 1.2  -- Premeditation is off the global cooldown
    for _, k in ipairs({ "dm", "shank", "gs", "prep", "rup", "ea", "gar", "gWin", "premed", "van" }) do n[k] = math.max(0, n[k] - step) end
    return n
  end

  local pick = decide(v)
  local nextPick = decide(after(v, pick))
  if pick ~= s.shownPick then s.shownPrev = s.shownPick; s.shownPick = pick; s.shownAt = now end
  if s.t0 and fighting then
    s.acc = s.acc or { t = 0, gar = 0, rup = 0 }
    local dt = math.min(0.5, now - (s.accAt or now))
    s.acc.t = s.acc.t + dt
    if v.gar > 0 then s.acc.gar = s.acc.gar + dt end
    if v.rup > 0 then s.acc.rup = s.acc.rup + dt end
    s.accAt = now
    if bossFight then s.boss = true end
  end

  local label = string.upper(pick)
  local dodged = false
  if s.note and now < s.noteUntil and s.note == pick then
    label = label .. "\n|cffff5555DODGED - AGAIN|r"; dodged = true
  end
  local dim = false
  if pick == "Ghostly Strike" and (energy or 100) < 50 then dim = true end   -- pool for Ghostly + Garrote
  local usableFn = (C_Spell and C_Spell.IsSpellUsable) or IsUsableSpell
  if usableFn then
    local okc, usable, noMana = try(usableFn, pick)
    if okc and ok(noMana) and noMana then dim = true end
  end

  -- slim combo bar
  local n5 = math.min(cp, 5)
  local on = "|TInterface\\Buttons\\WHITE8X8:5:11:0:0:8:8:0:8:0:8:255:200:40|t"
  local off = "|TInterface\\Buttons\\WHITE8X8:5:11:0:0:8:8:0:8:0:8:55:55:55|t"
  local segs = {}
  for i = 1, 5 do segs[i] = (i <= n5) and on or off end
  local pips = table.concat(segs, " ")

  ---------------------------------------------------------------- burst row (only what's due now)
  local t = s.t0 and (now - s.t0) or 0
  local bursts = {}
  -- Burst plan, from the top 10 Subtlety rogues' logs and WoWSims' rotation: stack everything on the first Death Mark
  -- (Frenzy at 1-3s, Eureka! right after Death Mark, Sapper 5-9s, Thistle Tea once energy runs dry), Vanish when the
  -- first Garrote runs out (~27s), Preparation to get Vanish (and Death Mark) back. Only shows what's in your bags.
  local dmWindow = s.dmAt2 and (now - s.dmAt2) < 6
  local gnome = false
  if UnitRace then local _, rf = UnitRace("player"); gnome = ok(rf) and rf == "Gnome" end
  local eurekaOn = s.eurekaAt and (now - s.eurekaAt) < 8
  s.snooze = s.snooze or {}; s.shownSince = s.shownSince or {}
  local function add(key, label, icon)
    if s.snooze[key] and s.snooze[key] > now then return end
    bursts[#bursts + 1] = { key = key, label = label, icon = icon }
  end
  -- Gharalis: half the top rogues hold Frenzy, Sapper, Thistle Tea and Vanish for Kathris (47-66s); Bandalar: Sapper and
  -- Dynamite go into the Treants (32-39s)
  -- (if Kathris is never spotted, the hold lets go at 100s so the burst is never lost)
  local holdForKathris = B and B.second and not s.kathrisAt and bt < B.second.at + 50
  local kathrisBurst = kathris and s.kathrisAt and now - s.kathrisAt < 20
  local treantWindow = B and B.aoe and bt >= B.aoe[1] and bt < B.aoe[2]
  local holdExplosive = (B and B.aoe and not treantWindow and bt < B.aoe[2] + 40) or holdForKathris
  if not trash and not holdForKathris and have("frenzy") and itemReady("frenzy") and (t < 15 or dmWindow or kathrisBurst) then
    add("frenzy", "FRENZY", itemIcon(ITEMS.frenzy.id))
  end
  if gnome and not trash and cd("Eureka!") == 0 and (dmWindow or (t > 15 and v.dm > 4 and energy and energy >= 90)) then
    add("eureka", "EUREKA!", (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(1259812)) or tex("Eureka!") or 134400)
  end
  local explReady = not s.explAt or now - s.explAt >= 60
  if not holdExplosive and explReady and have("sapper") and itemReady("sapper") and ((t >= 3 and dmWindow) or treantWindow or kathrisBurst) then
    add("sapper", "SAPPER", itemIcon(ITEMS.sapper.id))
  end
  if not holdForKathris and have("tea") and itemReady("tea") and t >= 5 and energy and (energy <= 25 or (eurekaOn and energy <= 40)) then
    add("tea", "TEA", itemIcon(ITEMS.tea.id))
  end
  if kathrisBurst and cd("Vanish") == 0 and not v.stealth and v.gar <= 1.5 and v.gWin == 0 then  -- Garrote him from stealth
    add("vanish", "VANISH", tex("Vanish"))
  elseif not trash and not holdForKathris and cd("Vanish") == 0 and t >= 15 and not v.stealth and v.gar <= 1.5 and v.gWin == 0 and v.gs > 1.5 then
    add("vanish", "VANISH", tex("Vanish"))
  end
  if not trash and not holdForKathris and cd("Vanish") > 1.5 and cd("Preparation") == 0 and t >= 20 and not v.stealth and v.gar <= 1.5 and v.gWin == 0 and v.gs > 1.5
     and (not s.vanishAt or now - s.vanishAt > 10) then  -- gets Vanish back for the Garrote
    add("prep", "PREP", tex("Preparation"))
  end
  -- Premeditation needs no stealth on Forever (WoWSims spell data; 97 of the top rogues' 148 Premeds were mid-fight, not at
  -- the pull or after Vanish): 2 free points whenever it's up and they fit (Jay, Dec 28: it never came back after the opener)
  if not trash and not v.stealth and cd("Premeditation") == 0 and cp <= 3 and t >= 3 then   -- saved for the boss opener on trash
    add("premed", "PREMED", tex("Premeditation"))
  end
  -- Chained Essence of Eranikus (poison cloud): 7 of 10 top rogues wear it for Bandalar and drop it on the Treants
  if treantWindow and GetInventoryItemID then
    for _, slot in ipairs({ 13, 14 }) do
      local okt, iid = try(GetInventoryItemID, "player", slot)
      if okt and ok(iid) and iid == 10455 and cd("item:essence") == 0 then
        add("essence", "ESSENCE", itemIcon(10455))
      end
    end
  end
  if not holdExplosive and explReady and have("dynamite") and ((t >= 10 and dmWindow) or treantWindow) and not (have("sapper") and itemReady("sapper")) then
    add("dynamite", "DYNAMITE", itemIcon(ITEMS.dynamite.id))
  end
  for _, key in ipairs({ "mongoose", "firewater", "juju" }) do
    if not trash and have(key) and buffOn(key) == false then
      add(key, ITEMS[key].label, itemIcon(ITEMS[key].id))
    end
  end

  -- an icon you've ignored for 10s in combat is probably not usable (cooldown the button couldn't see): rest it 30s
  local shownB = {}
  for _, b in ipairs(bursts) do shownB[b.key] = true end
  for k in pairs(s.shownSince) do if not shownB[k] then s.shownSince[k] = nil end end
  local kept = {}
  for _, b in ipairs(bursts) do
    local k = b.key
    if fighting and not (k == "mongoose" or k == "firewater" or k == "juju") then
      s.shownSince[k] = s.shownSince[k] or now
      if now - s.shownSince[k] > 10 then
        s.snooze[k] = now + 30; s.shownSince[k] = nil; shownB[k] = nil
        if s.t0 then s.snoozes = (s.snoozes or 0) + 1 end
      else kept[#kept + 1] = b end
    else kept[#kept + 1] = b end
  end
  bursts = kept
  s.shownB = shownB

  -- Execute cue: a red border and EXECUTE label on the button under ~20% target health. The game draws it straight
  -- from the target's hidden health through a curve; this code never sees the number (tested in game Dec 24).
  if cfg.execOn ~= false then
    local function safeC(f, ...)
      if type(f) ~= "function" then return false end
      local args, n = { ... }, select("#", ...)
      local co = coroutine.create(function() return f(unpack(args, 1, n)) end)
      return coroutine.resume(co)
    end
    if not s.exec and WeakAuras and WeakAuras.GetRegion then
      local reg = WeakAuras.GetRegion(e.id, "1")
      if reg then
        safeC(function()
          local f = CreateFrame("Frame", nil, reg)
          f:SetAllPoints(reg)
          f:SetFrameLevel((reg:GetFrameLevel() or 1) + 5)
          local function edge(p1, p2, w, h, x1, y1, x2, y2)
            local t = f:CreateTexture(nil, "OVERLAY")
            t:SetColorTexture(1, 0.12, 0.12, 1)
            t:SetPoint(p1, f, p1, x1, y1); t:SetPoint(p2, f, p2, x2, y2)
            if w then t:SetWidth(w) end
            if h then t:SetHeight(h) end
          end
          edge("TOPLEFT", "TOPRIGHT", nil, 3, -3, 3, 3, 3)
          edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 3, -3, -3, 3, -3)
          edge("TOPLEFT", "BOTTOMLEFT", 3, nil, -3, 3, -3, -3)
          edge("TOPRIGHT", "BOTTOMRIGHT", 3, nil, 3, 3, 3, -3)
          local txt = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
          txt:SetPoint("BOTTOM", f, "TOP", 0, 22)
          txt:SetText("EXECUTE")
          txt:SetTextColor(1, 0.25, 0.25)
          f:SetAlpha(0)
          s.exec = f
        end)
      end
    end
    local at = ({ 20, 25, 30, 35 })[cfg.execAt or 1] or 20
    local scale = (cfg.execScale == 2) and 100 or 1
    local key = at .. ":" .. scale
    if s.execKey ~= key and C_CurveUtil and C_CurveUtil.CreateCurve then
      local ok, c = safeC(C_CurveUtil.CreateCurve)
      if ok and c then
        local step = Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step
        if step then safeC(c.SetType, c, step) end
        local t = at / 100 * scale
        safeC(c.AddPoint, c, 0, 1); safeC(c.AddPoint, c, t, 1)
        safeC(c.AddPoint, c, t + 0.0001 * scale, 0); safeC(c.AddPoint, c, scale, 0)
        s.execCurve = c
      end
      s.execKey = key
    end
    if s.exec then
      -- WeakAuras recycles icon frames between fights: keep the badge on whichever frame is the main button now
      local reg = WeakAuras and WeakAuras.GetRegion and WeakAuras.GetRegion(e.id, "1")
      if reg and reg ~= s.execReg then
        safeC(function()
          s.exec:SetParent(reg); s.exec:ClearAllPoints(); s.exec:SetAllPoints(reg)
          s.exec:SetFrameLevel((reg:GetFrameLevel() or 1) + 5)
        end)
        s.execReg = reg
        s.exec:SetAlpha(0)
      end
      if event == "PLAYER_TARGET_CHANGED" then s.exec:SetAlpha(0) end
      local live = s.execCurve and UnitExists("target") and UnitCanAttack and UnitCanAttack("player", "target")
      local dead = UnitIsDead and UnitIsDead("target")
      if ok(dead) and dead then live = false end
      local inFight = UnitAffectingCombat and UnitAffectingCombat("player")
      if ok(inFight) and not inFight then live = false end
      if live and not secret(live) then
        safeC(function() s.exec:SetAlpha(UnitHealthPercent("target", false, s.execCurve)) end)
      else
        s.exec:SetAlpha(0)
      end
    end
  elseif s.exec then
    s.exec:SetAlpha(0)
  end

  -- Finisher swap near a target's end (top 40 kills, Dec 28): Eviscerate at 2-6% health, last Death Mark 7-10s before the
  -- end, last Rupture 15s+ before. The game draws an Eviscerate icon over the button from the target's hidden health:
  -- over Rupture from 15%, over Death Mark from 7%, over anything at 4+ points from 5%. Kathris's phase ends at his 40%,
  -- so his are 40 higher; before Kathris, Gharalis gets Slice and Dice instead (it carries your points over to him).
  if cfg.finOn ~= false and WeakAuras and WeakAuras.GetRegion and C_CurveUtil and C_CurveUtil.CreateCurve then
    local function safeF(f, ...)
      if type(f) ~= "function" then return false end
      local args, n = { ... }, select("#", ...)
      local co = coroutine.create(function() return f(unpack(args, 1, n)) end)
      return coroutine.resume(co)
    end
    local thr, finSpell
    local base = (kathris and B.second.endHp) or 0
    if pick == "Rupture" and cp >= 3 then thr = base + 15
    elseif pick == "Death Mark" and cp >= 3 then thr = base + 7
    elseif cp >= 4 then thr = base + 5 end
    finSpell = "Eviscerate"
    if thr and B and B.second and not s.kathrisAt and not practicing then finSpell = "Slice and Dice"; thr = (B.second.atHp or 0) + 6 end
    if not s.fin then
      local reg = WeakAuras.GetRegion(e.id, "1")
      if reg then
        safeF(function()
          local f = CreateFrame("Frame", nil, reg)
          f:SetAllPoints(reg)
          f:SetFrameLevel((reg:GetFrameLevel() or 1) + 7)
          local ic = f:CreateTexture(nil, "OVERLAY")
          ic:SetAllPoints(f)
          ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
          local txt = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
          txt:SetPoint("BOTTOM", f, "BOTTOM", 0, 2)
          txt:SetTextColor(1, 0.3, 0.3)
          txt:SetText("FINISH")
          f.ic = ic
          f:SetAlpha(0)
          s.fin = f
        end)
      end
    end
    if s.fin then
      local scale = (cfg.execScale == 2) and 100 or 1
      s.finCurves = s.finCurves or {}
      local live = thr and UnitExists("target")
      local dead = UnitIsDead and UnitIsDead("target")
      if ok(dead) and dead then live = false end
      if live then
        local key = thr .. ":" .. scale
        if not s.finCurves[key] then
          local okc, c = safeF(C_CurveUtil.CreateCurve)
          if okc and c then
            local step = Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step
            if step then safeF(c.SetType, c, step) end
            local p = thr / 100 * scale
            safeF(c.AddPoint, c, 0, 1); safeF(c.AddPoint, c, p, 1)
            safeF(c.AddPoint, c, p + 0.0001 * scale, 0); safeF(c.AddPoint, c, scale, 0)
            s.finCurves[key] = c
          end
        end
        if s.finSpell ~= finSpell then
          safeF(function() s.fin.ic:SetTexture(tex(finSpell)) end)
          s.finSpell = finSpell
        end
        local curve = s.finCurves[key]
        if curve then
          safeF(function() s.fin:SetAlpha(UnitHealthPercent("target", false, curve)) end)
        else
          s.fin:SetAlpha(0)
        end
      else
        s.fin:SetAlpha(0)
      end
    end
  elseif s.fin then
    s.fin:SetAlpha(0)
  end

  -- boss health cue (Gharalis 10%: Kathris soon): the game draws it from the hidden health, like EXECUTE.
  -- In practice mode it follows your target, so a training dummy shows it too.
  if B and B.hp and WeakAuras and WeakAuras.GetRegion and C_CurveUtil and C_CurveUtil.CreateCurve then
    local function safeP(f, ...)
      if type(f) ~= "function" then return false end
      local args, n = { ... }, select("#", ...)
      local co = coroutine.create(function() return f(unpack(args, 1, n)) end)
      return coroutine.resume(co)
    end
    if not s.phase then
      local reg = WeakAuras.GetRegion(e.id, "1")
      if reg then
        safeP(function()
          local f = CreateFrame("Frame", nil, reg)
          f:SetAllPoints(reg)
          f:SetFrameLevel((reg:GetFrameLevel() or 1) + 6)
          local txt = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
          txt:SetPoint("BOTTOM", f, "TOP", 0, 44)
          txt:SetTextColor(1, 0.82, 0)
          f.txt = txt
          f:SetAlpha(0)
          s.phase = f
        end)
      end
    end
    if s.phase then
      local scale = (cfg.execScale == 2) and 100 or 1
      local key = bossName .. ":" .. scale
      if s.phaseKey ~= key then
        local okc, c = safeP(C_CurveUtil.CreateCurve)
        if okc and c then
          local step = Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step
          if step then safeP(c.SetType, c, step) end
          -- shown in a band from pct down 6 points ("soon"), then gone
          local p = B.hp.pct / 100 * scale
          local lo = math.max(0, p - 0.06 * scale)
          safeP(c.AddPoint, c, 0, 0); safeP(c.AddPoint, c, lo, 0); safeP(c.AddPoint, c, lo + 0.0001 * scale, 1)
          safeP(c.AddPoint, c, p, 1); safeP(c.AddPoint, c, p + 0.0001 * scale, 0); safeP(c.AddPoint, c, scale, 0)
          s.phaseCurve = c
        end
        safeP(function() s.phase.txt:SetText(B.hp.text) end)
        s.phaseKey = key
      end
      if s.phaseCurve and not s.kathrisAt then
        local unit = practicing and "target" or "boss1"
        safeP(function() s.phase:SetAlpha(UnitHealthPercent(unit, false, s.phaseCurve)) end)
      else
        s.phase:SetAlpha(0)
      end
    end
  elseif s.phase then
    s.phase:SetAlpha(0)
  end

  glowOn(pick)

  local dmEnds = s.cd["Death Mark"] or 0
  local ring = dmEnds > now
  local tag = trash and "|cffaaaaaaTRASH|r" or ""
  if cueText then tag = "|cffffd100" .. cueText .. "|r" .. (practicing and " |cff888888(practice)|r" or "") end
  local bsig = {}
  for i, b in ipairs(bursts) do bsig[i] = b.key end
  local sig = table.concat({ label, nextPick, cp, tostring(dodged), tostring(dim), ring and math.floor(dmEnds * 10) or 0,
                             table.concat(bsig, ","), tag }, "|")

  local states = {
    ["1"] = { index = 1, name = label, icon = tex(pick), pips = pips, tag = tag, stacks = cp,
              isNext = false, isBurst = false, isWarn = false, dodged = dodged, dim = dim,
              progressType = ring and "timed" or "static", duration = ring and 10 or 0, expirationTime = ring and dmEnds or 0 },
    ["2"] = { index = 2, name = "", icon = tex(nextPick), pips = "", tag = "",
              isNext = true, isBurst = false, isWarn = false, dodged = false, dim = false },
  }
  for i, b in ipairs(bursts) do
    if i > 3 then break end
    states["b" .. i] = { index = 2 + i, name = b.label, icon = b.icon, pips = "", tag = "",
                         isNext = false, isBurst = true, isWarn = false, dodged = false, dim = false }
  end
  return finish(states, sig)
end
