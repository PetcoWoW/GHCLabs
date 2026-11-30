-- GHCLabs: the raid's memory. GHCLabs grows with the raid: it remembers how everyone did and how they came.
--   Performance: after every raid boss kill, each copy reads its own damage and healing per second from the
--   game's own damage meter (C_DamageMeter, readable once the fight is over) and shares it. A "guild parse" is a
--   number against the guild's best for the same role on the same boss (100 = the best we've seen).
--   Prep: at every ready check, each copy checks its own buffs (a flask, elixirs, food from the prep list) and
--   shares whether it came prepared.
--   Standing: one number per raider out of 100 - attendance, prep, performance, and time without an item - that
--   the raider sees on their own profile and officers see for everyone. The gold advisor uses the same pieces.
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data
local Team, Loot = FT.Team, FT.Loot

local Memory = {}
FT.Memory = Memory

local function Me() return UnitName("player") end
local function Secret(v) return issecretvalue and issecretvalue(v) end
local function Cap(t, n) while #t > n do table.remove(t, 1) end end

-- the sample raid has a made-up memory: four weeks of kills and ready checks, the same every time
local function Hash(str)
    local h = 5381
    for i = 1, #str do h = (h * 33 + str:byte(i)) % 2147483647 end
    return h
end
local samplePerf, samplePrep
local function SampleMemory()
    if samplePerf then return samplePerf, samplePrep end
    samplePerf, samplePrep = {}, {}
    local bosses = {}
    for _, b in ipairs(FT.Sample.raidInfo.bd.bosses) do bosses[#bosses + 1] = b[1] end
    local now = time()
    for name, p in pairs(FT.Sample.players) do
        local skill = 40 + Hash(name) % 55
        local list, prep = {}, {}
        for week = 3, 0, -1 do
            local t = now - week * 7 * 86400
            for i, b in ipairs(bosses) do
                local f = (skill + Hash(name .. b .. week) % 30 - 15) / 100
                local healer = p.role == "healer"
                list[#list + 1] = { t = t + i * 600, week = Loot.Week(t), zone = FT.Sample.raidInfo.bd.name, boss = b,
                    dps = healer and 60 or math.floor(900 * f), hps = healer and math.floor(700 * f) or 20 }
            end
            prep[#prep + 1] = { t = t, ok = (Hash(name .. "prep" .. week) % 10) < (p.att or 4) * 2 + 1 }
        end
        samplePerf[name], samplePrep[name] = list, prep
    end
    return samplePerf, samplePrep
end
local function Perf() if D.live then return FT.db.perf end return (SampleMemory()) end
local function PrepLog() if D.live then return FT.db.prepLog end local _, p = SampleMemory() return p end

---------------------------------------------------------------------------
-- Performance
---------------------------------------------------------------------------
-- db.perf[name] = { { t, week, zone, boss, dps, hps, secs, slug }, ... }
function Memory.Note(name, e)
    local list = FT.db.perf[name] or {}
    FT.db.perf[name] = list
    for _, x in ipairs(list) do
        if x.boss == e.boss and math.abs((x.t or 0) - e.t) < 900 then return end
    end
    e.week = e.week or Loot.Week(e.t)
    list[#list + 1] = e
    Cap(list, 200)
    Memory.dirty = true
    FT.Fire("FT_MEMORY_CHANGED", "perf", name)
end

local pending
local function Mine(sessionType, kind)
    local ok, s = pcall(C_DamageMeter.GetCombatSessionFromType, sessionType, kind)
    if not ok or type(s) ~= "table" then return nil end
    for _, src in ipairs(s.combatSources or {}) do
        if src.isLocalPlayer then
            local v = src.amountPerSecond
            if v ~= nil and not Secret(v) then return tonumber(v), (not Secret(s.durationSeconds)) and tonumber(s.durationSeconds) or nil end
        end
    end
end

-- the fight just ended: your numbers from the game's meter, to the raid and the guild
local function ReadMeter()
    local k = pending
    if not k then return end
    if InCombatLockdown and InCombatLockdown() then return end
    pending = nil
    if not (C_DamageMeter and Enum and Enum.DamageMeterSessionType and Enum.DamageMeterType) then return end
    local ST, MT = Enum.DamageMeterSessionType, Enum.DamageMeterType
    local dps, secs = Mine(ST.Current, MT.Dps)
    local hps = Mine(ST.Current, MT.Hps)
    if not (dps or hps) then
        dps, secs = Mine(ST.Expired, MT.Dps)
        hps = Mine(ST.Expired, MT.Hps)
    end
    if not (dps or hps) then return end
    local e = { t = k.t, zone = k.zone, boss = k.boss, dps = math.floor(dps or 0), hps = math.floor(hps or 0), secs = secs and math.floor(secs) or nil, slug = Team.MySpec() }
    Memory.Note(Me(), e)
    local text = table.concat({ "M", tostring(e.t), e.zone or "", e.boss or "", tostring(e.dps), tostring(e.hps), tostring(e.secs or 0), e.slug or "" }, "\t")
    Comm.Send(text, "RAID")
    Comm.Send(text, "GUILD")
end
Memory.ReadMeter = ReadMeter

FT.On("ENCOUNTER_END", function(_, name, _, _, success)
    if success ~= 1 and success ~= true then return end
    local zone, kind = GetInstanceInfo()
    if kind ~= "raid" and not (FT.Practice and FT.Practice.on) then return end
    pending = { t = time(), zone = zone, boss = name }
    C_Timer.After(2, ReadMeter)
end)
FT.On("PLAYER_REGEN_ENABLED", function() if pending then C_Timer.After(1.5, ReadMeter) end end)

Comm.On("M", function(f, sender)
    local who = FT.Roster.Short(sender)
    local t = tonumber(f[2])
    if not (who and t) or who == Me() then return end
    Memory.Note(who, { t = t, zone = f[3] ~= "" and f[3] or nil, boss = f[4], dps = tonumber(f[5]) or 0, hps = tonumber(f[6]) or 0, secs = tonumber(f[7]), slug = f[8] ~= "" and f[8] or nil })
end)

-- a role's number: damage for damage dealers and tanks, healing for healers
local function Amount(e, role) return role == "healer" and (e.hps or 0) or (e.dps or 0) end
local function RoleOf(name)
    local p = D.players[name]
    return (p and p.role) or Team.RoleOf(name) or "phys"
end

-- the guild's best on a boss for a role (healers against healers, the rest against the rest)
local bestCache, bestLive
local function Best(boss, healer)
    if Memory.dirty or not bestCache or bestLive ~= D.live then bestCache, Memory.dirty, bestLive = {}, false, D.live end
    local key = boss .. (healer and "|h" or "|d")
    if bestCache[key] then return bestCache[key] end
    local best = 0
    for name, list in pairs(Perf()) do
        local isHealer = RoleOf(name) == "healer"
        if isHealer == healer then
            for _, e in ipairs(list) do
                if e.boss == boss then best = math.max(best, healer and (e.hps or 0) or (e.dps or 0)) end
            end
        end
    end
    bestCache[key] = best
    return best
end

-- a guild parse: 1-100 against the guild's best
function Memory.Parse(name, e)
    local healer = RoleOf(name) == "healer"
    local best = Best(e.boss or "", healer)
    if best <= 0 then return nil end
    return math.max(1, math.min(100, math.floor(100 * Amount(e, healer and "healer" or "dps") / best + 0.5)))
end

function Memory.HasPerf(zoneKey)
    if not FT.db then return false end
    for _, list in pairs(Perf()) do
        for _, e in ipairs(list) do
            if not zoneKey or Team.RaidKey(e.zone) == zoneKey then return true end
        end
    end
    return false
end

-- the last few guild parses for a raider (newest first): { parse, boss, t }
function Memory.Recent(name, n)
    local out = {}
    local list = Perf()[name] or {}
    for i = #list, math.max(1, #list - (n or 10) + 1), -1 do
        local p = Memory.Parse(name, list[i])
        if p then out[#out + 1] = { parse = p, boss = list[i].boss, t = list[i].t } end
    end
    return out
end

-- leaderboard rows from real kills: like FT.Board.Rows; week = only this raid week
function Memory.BoardRows(raidKey, kind, boss, week)
    local healerBoard = kind == "hps"
    local out = {}
    local thisWeek = Loot.Week()
    for name, list in pairs(Perf()) do
        local isHealer = RoleOf(name) == "healer"
        if isHealer == healerBoard then
            local bossBest, sum, n, best, bestBoss, bestAmt = {}, 0, 0, -1, nil, 0
            for _, e in ipairs(list) do
                if (not raidKey or Team.RaidKey(e.zone) == raidKey) and (not week or e.week == thisWeek) and (not boss or e.boss == boss) then
                    local p = Memory.Parse(name, e)
                    if p then
                        if not bossBest[e.boss] or p > bossBest[e.boss].parse then bossBest[e.boss] = { boss = e.boss, parse = p, amount = Amount(e, healerBoard and "healer" or "dps") } end
                    end
                end
            end
            local parses = {}
            for _, b in pairs(bossBest) do
                parses[#parses + 1] = b
                sum, n = sum + b.parse, n + 1
                if b.parse > best then best, bestBoss, bestAmt = b.parse, b.boss, b.amount end
            end
            if n > 0 then
                table.sort(parses, function(a, b) return a.boss < b.boss end)
                local p = D.players[name] or {}
                out[#out + 1] = { name = name, spec = p.spec or "", parses = parses, avg = math.floor(sum / n + 0.5), parse = best, boss = (not boss) and bestBoss or nil, amount = bestAmt, real = true }
            end
        end
    end
    table.sort(out, function(a, b) if a.parse ~= b.parse then return a.parse > b.parse end return a.name < b.name end)
    return out
end

---------------------------------------------------------------------------
-- Prep at the ready check
---------------------------------------------------------------------------
-- the spell each consumable puts on you (the game knows: the item's use spell)
local spellKind
local function SpellKinds()
    if spellKind then return spellKind end
    spellKind = {}
    local f = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    for _, c in ipairs(FT.PREP.consumables) do
        if f and (c[2] == "flask" or c[2] == "elixir") then
            local ok, _, spellID = pcall(f, c[1])
            if ok and spellID then spellKind[spellID] = c[2] end
        end
    end
    return spellKind
end

local function WellFedName()
    local f = (C_Spell and C_Spell.GetSpellName) or (GetSpellInfo and function(id) return (GetSpellInfo(id)) end)
    local ok, n = pcall(f, 19705)
    return ok and n or "Well Fed"
end

-- what you have on: flask (true/false), elixirs (count), food (true/false)
function Memory.MyBuffs()
    local kinds = SpellKinds()
    local flask, elixirs, food = false, 0, false
    local fed = WellFedName()
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or not a then break end
            local id, name = a.spellId, a.name
            if not Secret(id) then
                if kinds[id] == "flask" then flask = true elseif kinds[id] == "elixir" then elixirs = elixirs + 1 end
            end
            if not Secret(name) and type(name) == "string" then
                if name == fed then food = true end
                if name:find(L["Flask"], 1, true) then flask = true end
            end
        end
    end
    return flask, elixirs, food
end

-- did you come prepared, for your spec's list: { t, flask, elixirs, food, ok }
function Memory.CheckMe()
    local want = { flask = 0, elixir = 0, food = 0 }
    for _, c in ipairs(FT.PREP.ForSpec(Team.MySpec() or "")) do want[c.kind] = (want[c.kind] or 0) + 1 end
    local flask, elixirs, food = Memory.MyBuffs()
    local ok = (want.flask == 0 or flask) and elixirs >= math.min(want.elixir, 2) and (want.food == 0 or food)
    return { t = time(), flask = flask, elixirs = elixirs, food = food, ok = ok and true or false }
end

function Memory.NotePrep(name, e)
    local list = FT.db.prepLog[name] or {}
    FT.db.prepLog[name] = list
    -- one a raid night is enough: a later check that night replaces an earlier one
    local last = list[#list]
    if last and e.t - last.t < 4 * 3600 then
        -- a ready check doesn't overwrite the pulls counted that night
        if (e.ok or not last.ok) then e.pulls, e.okPulls = last.pulls, last.okPulls; list[#list] = e end
    else
        list[#list + 1] = e
    end
    Cap(list, 60)
    FT.Fire("FT_MEMORY_CHANGED", "prep", name)
end

FT.On("READY_CHECK", function()
    local _, kind = GetInstanceInfo()
    if kind ~= "raid" and not (FT.Practice and FT.Practice.on) then return end
    C_Timer.After(1, function()
        local e = Memory.CheckMe()
        Memory.NotePrep(Me(), e)
        local text = table.concat({ "J", tostring(e.t), e.flask and "1" or "0", tostring(e.elixirs), e.food and "1" or "0", e.ok and "1" or "0" }, "\t")
        Comm.Send(text, "RAID")
        Comm.Send(text, "GUILD")
    end)
end)

-- at each boss pull: ready or not, counted per raid night (prep is checked at the pull, not just the ready check)
function Memory.NotePull(name, ok, t)
    local list = FT.db.prepLog[name] or {}
    FT.db.prepLog[name] = list
    local last = list[#list]
    if not (last and t - last.t < 4 * 3600) then
        last = { t = t, ok = ok, pulls = 0, okPulls = 0 }
        list[#list + 1] = last
        Cap(list, 60)
    end
    last.pulls = (last.pulls or 0) + 1
    if ok then last.okPulls = (last.okPulls or 0) + 1 end
    FT.Fire("FT_MEMORY_CHANGED", "prep", name)
end
FT.On("ENCOUNTER_START", function()
    local _, kind = GetInstanceInfo()
    if kind ~= "raid" then return end
    local e = Memory.CheckMe()
    Memory.NotePull(Me(), e.ok, e.t)
    Comm.Send(table.concat({ "J", tostring(e.t), e.flask and "1" or "0", tostring(e.elixirs), e.food and "1" or "0", e.ok and "1" or "0", "P" }, "\t"), "RAID")
end)

local function OnPrep(f, sender)
    local who = FT.Roster.Short(sender)
    local t = tonumber(f[2])
    if not (who and t) or who == Me() then return end
    if f[7] == "P" then Memory.NotePull(who, f[6] == "1", t) return end
    Memory.NotePrep(who, { t = t, flask = f[3] == "1", elixirs = tonumber(f[4]) or 0, food = f[5] == "1", ok = f[6] == "1" })
end
Comm.On("J", OnPrep)
-- copies older than 1.0 sent it as "B" (which BiS picks use): theirs start with a 0 or a 1, a pick with a spec
Comm.On("B", function(f, sender) if f[3] == "0" or f[3] == "1" then OnPrep(f, sender) end end)

-- of the last ten raid nights checked, how many they came prepared to
function Memory.PrepRecord(name)
    local list = PrepLog()[name] or {}
    local ok, n = 0, 0
    for i = #list, math.max(1, #list - 9), -1 do
        n = n + 1
        if list[i].ok then ok = ok + 1 end
    end
    return ok, n
end

---------------------------------------------------------------------------
-- Standing: out of 100
---------------------------------------------------------------------------
-- { score, word, parts = { { label, value 0-1, text } } }
function Memory.Standing(name)
    local p = D.players[name] or {}
    local parts = {}
    local total = math.max(1, D.raids or 1)
    local att = math.min(p.att or 0, total) / total
    parts[#parts + 1] = { L["Attendance"], att, string.format(L["%d of %d raids"], math.min(p.att or 0, total), total), 30 }
    local ok, n = Memory.PrepRecord(name)
    local prep = n > 0 and ok / n or 0.5
    parts[#parts + 1] = { L["Came prepared"], prep, n > 0 and string.format(L["%d of %d ready checks"], ok, n) or L["no ready checks yet"], 25 }
    local recent = Memory.Recent(name, 10)
    local sum = 0
    for _, r in ipairs(recent) do sum = sum + r.parse end
    local perf = #recent > 0 and (sum / #recent) / 100 or 0.5
    parts[#parts + 1] = { L["Performance"], perf, #recent > 0 and string.format(L["guild parse %d on average"], math.floor(sum / #recent + 0.5)) or L["no boss kills yet"], 25 }
    local days = p.last and p.last[2] or 21
    local dry = math.min(days, 21) / 21
    parts[#parts + 1] = { L["Waiting for loot"], dry, p.last and string.format(L["%d days since an item"], days) or L["no item yet"], 20 }
    local score = 0
    for _, part in ipairs(parts) do score = score + part[4] * part[2] end
    score = math.floor(score + 0.5)
    local word = score >= 75 and L["Great standing"] or score >= 55 and L["Good standing"] or score >= 35 and L["Fair standing"] or L["Needs work"]
    return { score = score, word = word, parts = parts, prep = prep, perf = perf, prepN = n, perfN = #recent }
end
