#!/usr/bin/env python3
"""Where GHCLabs spends its time on a real raid night: loads a raider's real saved data (their drops, the guild's
gear, history), plays their /ghc record recording back through the addon, and times every game event it handles.
Prints the slowest events (and which kind of addon message, for CHAT_MSG_ADDON) and, from a sampling profiler, the
functions the time goes into.

Usage: python3 tools/test/perf.py <GHCLabs.lua saved variables> [addon root] [--items <WoWSims db.json>]
"""
import collections
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
ITEMS_DB = None
if '--items' in sys.argv:
    i = sys.argv.index('--items')
    ITEMS_DB = sys.argv[i + 1]
    del sys.argv[i:i + 2]
SV = sys.argv[1] if len(sys.argv) > 1 else None
ROOT = sys.argv[2] if len(sys.argv) > 2 else '.'
sys.argv = [sys.argv[0], ROOT]
import duo  # noqa: E402

duo.ROOT = ROOT


def main():
    if not SV or not os.path.exists(SV):
        print(__doc__)
        return 2
    src = open(SV, encoding='utf-8', errors='replace').read()
    # their saved data goes in place of the fresh one the test copy starts with (the recording kept aside)
    import lupa.lua51 as L51m
    Real = L51m.LuaRuntime
    LOAD = ('''function(src) local f = loadstring(src, "@saved") local env = {} setfenv(f, env) f()
      local db = env.GHCLabsDB; PERF_REC = db.rec; db.rec = { on = false, list = {}, autoNever = true }; GHCLabsDB = db end''')

    class RT:
        def __init__(self, *a, **k):
            self._rt = Real(*a, **k)

        def execute(self, code):
            if code.startswith('GHCLabsDB = { settings'):
                return self._rt.eval(LOAD)(src)
            return self._rt.execute(code)

        def __getattr__(self, k):
            return getattr(self._rt, k)
    duo.L51.LuaRuntime = RT
    # (real item stats) WoWSims' item database, when given: --items <db.json>. The test game's made-up items have
    # no stats for Forever's real ones, so the advisor never really scores them without it.
    if ITEMS_DB:
        import json
        STAT = {0: 'ITEM_MOD_STRENGTH_SHORT', 1: 'ITEM_MOD_AGILITY_SHORT', 2: 'ITEM_MOD_STAMINA_SHORT',
                3: 'ITEM_MOD_INTELLECT_SHORT', 4: 'ITEM_MOD_SPELL_HEALING_DONE_SHORT', 5: 'ITEM_MOD_SPELL_POWER_SHORT',
                13: 'ITEM_MOD_SPIRIT_SHORT', 14: 'ITEM_MOD_ATTACK_POWER_SHORT', 15: 'ITEM_MOD_RANGED_ATTACK_POWER_SHORT',
                16: 'ITEM_MOD_FERAL_ATTACK_POWER_SHORT', 17: 'ITEM_MOD_HIT_RATING_SHORT', 18: 'ITEM_MOD_CRIT_RATING_SHORT',
                19: 'ITEM_MOD_HASTE_RATING_SHORT', 22: 'ITEM_MOD_DEFENSE_SKILL_RATING_SHORT', 23: 'ITEM_MOD_BLOCK_RATING_SHORT',
                24: 'ITEM_MOD_BLOCK_VALUE_SHORT', 25: 'ITEM_MOD_DODGE_RATING_SHORT', 26: 'ITEM_MOD_PARRY_RATING_SHORT',
                12: 'ITEM_MOD_SPELL_PENETRATION_SHORT'}
        SLOT = {1: 'INVTYPE_HEAD', 2: 'INVTYPE_NECK', 3: 'INVTYPE_SHOULDER', 4: 'INVTYPE_CLOAK', 5: 'INVTYPE_CHEST',
                6: 'INVTYPE_WRIST', 7: 'INVTYPE_HAND', 8: 'INVTYPE_WAIST', 9: 'INVTYPE_LEGS', 10: 'INVTYPE_FEET',
                11: 'INVTYPE_FINGER', 12: 'INVTYPE_TRINKET', 14: 'INVTYPE_RANGED'}
        HAND = {1: 'INVTYPE_WEAPONMAINHAND', 2: 'INVTYPE_WEAPON', 3: 'INVTYPE_WEAPONOFFHAND', 4: 'INVTYPE_2HWEAPON'}
        ARMOR = {1: 'Cloth', 2: 'Leather', 3: 'Mail', 4: 'Plate'}
        n = 0
        for it in json.load(open(ITEMS_DB))['items']:
            so = (it.get('scalingOptions') or {}).get('0') or {}
            st = {STAT[int(k)]: int(v) for k, v in (so.get('stats') or {}).items() if int(k) in STAT and v}
            if not st:
                continue
            ty = it.get('type', 0)
            equip = SLOT.get(ty) or (HAND.get(it.get('handType', 2), 'INVTYPE_WEAPON') if ty == 13 else None)
            if not equip:
                continue
            name = str(it.get('name', 'Item')).replace('"', "'")
            duo.ITEMS[it['id']] = (name, it.get('quality', 4), st, ARMOR.get(it.get('armorType'), 'Cloth'), equip)
            n += 1
        print('real item stats for %d items' % n)
    import lupa.lua51 as L51
    pre = L51.LuaRuntime()
    me = pre.eval('function(src) local f = loadstring(src) local env = {} setfenv(f, env) pcall(f) '
                  'return env.GHCLabsDB and env.GHCLabsDB.rec and env.GHCLabsDB.rec.me end')(src)
    me = str(me or 'Jay').split('-')[0]
    duo.COPIES = [(me, 1, 'Hunter', 'HUNTER', 0)] + [x for x in duo.COPIES if x[0] != me]
    duo.RAID = [x[0] for x in duo.COPIES] + [o[0] for o in duo.OUTSIDE]
    c = duo.Copy(me, 1, 'Hunter', 'HUNTER', 0)
    duo.L51.LuaRuntime = Real
    out = c.lua.eval('''function(FT)
  local rec = PERF_REC
  local list = rec and rec.list or {}
  local clock = os.clock
  local byEvent, slow, samples = {}, {}, {}
  local depth, cur, t0 = 0, nil, 0
  local fire = FT.Fire
  FT.Fire = function(event, ...)
    if depth > 0 then return fire(event, ...) end
    depth = 1
    local a1 = ...
    cur = event == "CHAT_MSG_ADDON" and ("CHAT_MSG_ADDON " .. tostring(select(2, ...)):match("^([^\\t]*)")) or event
    t0 = clock()
    local r = { pcall(fire, event, ...) }
    local ms = (clock() - t0) * 1000
    depth = 0
    local b = byEvent[cur] or { n = 0, ms = 0, max = 0 }
    byEvent[cur] = b
    b.n, b.ms = b.n + 1, b.ms + ms
    if ms > b.max then b.max = ms end
    if ms >= 16 then slow[#slow + 1] = { cur, ms } end
    cur = nil
    if not r[1] then error(r[2]) end
    return unpack(r, 2)
  end
  -- sampling: every 1000 instructions inside one of our events, charge the function running (and its callers)
  debug.sethook(function()
    if not cur then return end
    local seen = {}
    for lvl = 2, 12 do
      local i = debug.getinfo(lvl, "S")
      if not i then break end
      if i.source and i.source:sub(1, 1) == "@" and not i.source:find("mock") then
        local k = i.source:sub(2) .. ":" .. i.linedefined
        if not seen[k] then
          seen[k] = true
          local sm = samples[k] or { 0, 0 }
          samples[k] = sm
          sm[2] = sm[2] + 1
          if lvl == 2 then sm[1] = sm[1] + 1 end
        end
      end
    end
  end, "", 1000)
  local t00 = clock()
  local prev = list[1] and list[1].t or 0
  for _, e in ipairs(list) do
    local gap = math.min(30, math.max(0, (e.t or prev) - prev))
    if gap > 0 then mock.run(gap, 0.5) end
    prev = e.t or prev
    local x, a = e.x or {}, e.a or {}
    if e.e == "START" or e.e == "PLAYER_ENTERING_WORLD" or e.e == "ZONE_CHANGED_NEW_AREA" then
      local inst = x.inst
      if inst and inst[1] then local i = inst; GetInstanceInfo = function() return i[1], i[2], i[3], i[4], i[5] end end
    end
    if e.e == "GROUP_ROSTER_UPDATE" and x.raid then mock.inRaid = x.raid[1] and true or false end
    if e.e == "START_LOOT_ROLL" and x.link then mock.rolls[a[1]] = { link = x.link[1] } end
    if e.e == "LOOT_HISTORY_UPDATE_DROP" and x.drop and x.drop[1] then mock.lootInfo = mock.lootInfo or {}; mock.lootInfo[a[2]] = x.drop[1] end
    if e.e == "ENCOUNTER_START" then mock.encounter = true end
    if e.e == "ENCOUNTER_END" then mock.encounter = false end
    if e.e ~= "START" and e.e ~= "STOP" and e.e ~= "SENT" and e.e ~= "ERROR" and not e.e:find("^GHC_") then
      mock.fire(e.e, unpack(a, 1, a.n or #a))
    end
  end
  mock.run(5, 0.5)
  debug.sethook()
  local total = (clock() - t00) * 1000
  return { byEvent = byEvent, slow = slow, samples = samples, total = total, n = #list }
end''')(c.ns)
    print('Replayed %d recorded events (%.0f ms of addon time in all, mock included)\n' % (out['n'], out['total']))
    rows = [(v['ms'], k, v['n'], v['max']) for k, v in out['byEvent'].items()]
    rows.sort(reverse=True)
    print('%-44s %6s %9s %8s %8s' % ('event', 'times', 'total ms', 'avg ms', 'max ms'))
    for ms, k, n, mx in rows[:25]:
        print('%-44s %6d %9.0f %8.1f %8.1f' % (k[:44], n, ms, ms / n, mx))
    slow = list(out['slow'].values())
    print('\n%d events over one frame (16 ms)' % len(slow))
    cnt = collections.Counter(str(s[1]) for s in slow)
    for k, n in cnt.most_common(10):
        print('  %4d  %s' % (n, k))
    samp = sorted(((v[2], v[1], k) for k, v in out['samples'].items()), reverse=True)
    print('\nWhere the time goes (samples, inclusive of what it calls; self = in the function itself):')
    for incl, slf, k in samp[:35]:
        print('  incl %6d  self %6d  %s' % (incl, slf, k))
    # the advisor itself, on their real data: every raid epic in their history ranked against everyone, cold (first
    # time this session) and warm (asked again, as the pages do)
    rk = c.lua.eval('''function(FT)
  local clock = os.clock
  FT.Team.Dirty(); FT.Team.Sync(true)
  local D = FT.Data
  -- the test game's guild doesn't hold their real names: everyone counts as in it, nobody owes a trade
  FT.Officers.InGuild = function() return true end
  FT.Factors.Owes = function() return nil end
  local ids, seen = {}, {}
  for _, d in ipairs(FT.db.drops or {}) do
    local id = d.itemID
    if id and not seen[id] and mock.itemData[id] and (mock.itemData[id][2] or 0) >= 4 then seen[id] = true; ids[#ids + 1] = id end
  end
  local n = 0
  for _ in pairs(D.players or {}) do n = n + 1 end
  local cold, warm, worst, worstId = 0, 0, 0, nil
  -- what one ranking spends its time on
  local prof = {}
  debug.sethook(function()
    local seen = {}
    for lvl = 2, 14 do
      local i = debug.getinfo(lvl, "S")
      if not i then break end
      if i.source and i.source:sub(1, 1) == "@" and not i.source:find("mock") then
        local k = i.source:sub(2) .. ":" .. i.linedefined
        if not seen[k] then seen[k] = true; local p = prof[k] or { 0, 0 }; prof[k] = p; p[2] = p[2] + 1; if lvl == 2 then p[1] = p[1] + 1 end end
      end
    end
  end, "", 200)
  for _, id in ipairs(ids) do FT.Advisor.ResetWeightsCache(); FT.Factors.ClearLists(); FT.Advisor.Rank(id) end
  debug.sethook()
  local pl = {}
  for k, v in pairs(prof) do pl[#pl + 1] = { k, v[1], v[2] } end
  table.sort(pl, function(a, b) return a[3] > b[3] end)
  local lines = {}
  for i = 1, math.min(25, #pl) do lines[#lines + 1] = string.format("  incl %5d  self %5d  %s", pl[i][3], pl[i][2], pl[i][1]) end
  PERF_RANKPROF = table.concat(lines, string.char(10))
  for _, id in ipairs(ids) do
    local t = clock(); FT.Advisor.Rank(id); local ms = (clock() - t) * 1000
    cold = cold + ms
    if ms > worst then worst, worstId = ms, id end
    t = clock(); FT.Advisor.Rank(id); warm = warm + (clock() - t) * 1000
  end
  local reasons = {}
  for _, c in ipairs(FT.Advisor.Rank(ids[1] or 0)) do local k = c.excluded or c.out or "scored"; reasons[k] = (reasons[k] or 0) + 1 end
  local rs = {}
  for k, v in pairs(reasons) do rs[#rs + 1] = k .. " " .. v end
  PERF_REASONS = table.concat(rs, "; ")
  -- each stage of a ranking, by the clock
  local stages = {}
  local function Time(tbl, name, label)
    local f = tbl[name]
    if type(f) ~= "function" then return end
    tbl[name] = function(...)
      local t = clock()
      local r = { f(...) }
      stages[label] = (stages[label] or 0) + (clock() - t) * 1000
      return unpack(r, 1, table.maxn(r))
    end
  end
  Time(FT.Factors, "For", "F.For (each candidate)")
  Time(FT.Advisor, "FitGate", "FitGate (who it's for)")
  Time(FT.Score, "Decide", "Score.Decide")
  Time(FT.Advisor, "Tiers", "Tiers")
  Time(FT.Team, "Sync", "Team.Sync")
  Time(FT.Advisor, "CanWear", "CanWear")
  Time(FT.Advisor, "RolesFor", "RolesFor")
  Time(FT.Factors, "Geared", "Geared")
  Time(FT.Factors, "Wait", "Wait")
  Time(FT.Factors, "Attendance", "Attendance")
  Time(FT.Factors, "Prep", "Prep")
  Time(FT.Factors, "EnchantCount", "EnchantCount")
  Time(FT.Team, "EpicSpec", "EpicSpec")
  local t1 = clock()
  for _, id in ipairs(ids) do FT.Advisor.Rank(id) end
  local all = (clock() - t1) * 1000
  local sl = {}
  for k, v in pairs(stages) do sl[#sl + 1] = string.format("  %7.1f ms  %s", v, k) end
  table.sort(sl, function(a, b) return tonumber(a:match("[%d%.]+")) > tonumber(b:match("[%d%.]+")) end)
  PERF_STAGES = string.format("  %7.1f ms  all %d rankings", all, #ids) .. string.char(10) .. table.concat(sl, string.char(10))
  -- Gear and enchants for everyone (Who's next and the Raid page ask it for each raider)
  local t = clock()
  for who in pairs(D.players or {}) do FT.Factors.Geared(who) end
  local geared = (clock() - t) * 1000
  return { live = D.live and true or false, players = n, items = #ids, cold = cold, warm = warm, worst = worst, worstId = worstId, geared = geared }
end''')(c.ns)
    if rk['items']:
        print('\nThe advisor on your data (live %s, %d raiders, %d raid epics):' % (rk['live'], rk['players'], rk['items']))
        print('  ranking one drop: %.1f ms on average the first time (worst %.1f ms, item %s), %.1f ms asked again' % (
            rk['cold'] / rk['items'], rk['worst'], rk['worstId'], rk['warm'] / rk['items']))
        print('  Gear and enchants for every raider: %.1f ms' % rk['geared'])
        print('  who was scored on the first: %s' % c.lua.eval('PERF_REASONS'))
        print('\nStages, by the clock:')
        print(c.lua.eval('PERF_STAGES'))
        print('\nInside one ranking:')
        print(c.lua.eval('PERF_RANKPROF'))
    errs = c.errors()
    if errs:
        print('\n%d Lua errors in the replay, first: %s' % (len(errs), errs[0]))
    return 0


if __name__ == '__main__':
    sys.exit(main())
