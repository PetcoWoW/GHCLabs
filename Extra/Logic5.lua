-- GHCLabs: the raid's memory. GHCLabs grows with the raid: it remembers how everyone did and how they came.
--   Performance: after every raid boss kill, each copy reads its own damage and healing per second from the
--   game's own damage meter (C_DamageMeter, readable once the fight is over) and shares it. A "guild parse" is a
--   number against the guild's best for the same role on the same boss (100 = the best we've seen).
--   Prep: at every boss pull, each copy checks its own buffs (Update 15: a flask, a raid elixir that helps you, any
--   food, a Blasted Lands buff, a stone or oil) and shares whether it came prepared.
--   Standing: one number per raider out of 100 - attendance, prep, performance, and time without an item - that
--   the raider sees on their own profile and officers see for everyone. The gold advisor uses the same pieces.
local ADDON, FT = ...
local Comm, L, D = FT.Comm, FT.L, FT.Data
local Team, Loot = FT.Team, FT.Loot

local Memory = {}
FT.Memory = Memory

local function Me() return FT.Me() end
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
    local now = FT.Time()
    for name, p in pairs(FT.Sample.players) do
        local skill = 40 + Hash(name) % 55
        local list, prep = {}, {}
        for week = 3, 0, -1 do
            local t = now - week * 7 * 86400
            for i, b in ipairs(bosses) do
                local f = (skill + Hash(name .. b .. week) % 30 - 15) / 100
                local healer = p.role == "healer"
                local e = { t = t + i * 600, week = Loot.Week(t), zone = FT.Sample.raidInfo.bd.name, boss = b,
                    dps = healer and 60 or math.floor((p.role == "tank" and 520 or 900) * f), hps = healer and math.floor(700 * f) or 20 }
                if healer then
                    -- made-up duty: casting, mana spent, dispels on some fights, the raid's deaths (the same for everyone)
                    e.act = math.min(0.98, 0.5 + f * 0.6)
                    e.mana = math.min(1, 0.2 + f * 0.25)
                    e.disp = (i % 3 == 0) and math.floor(f * 12) or 0
                    e.deaths = Hash(b .. week) % 3
                    e.size = 10
                    e.absorb = (p.class == "PRIEST") and math.floor(f * 30 * 120) or nil
                end
                -- (v1.10) made-up tank numbers and kicks, so the sample shows what real ones do
                if p.role == "tank" then
                    e.taken = 300000 + Hash(b) % 100000
                    e.avoid = math.floor(e.taken * math.max(0, 0.16 - f * 0.12))
                    e.died = (Hash(name .. b .. week) % 9 == 0) and 1 or 0
                end
                local kicker = ({ ROGUE = true, WARRIOR = true, SHAMAN = true, MAGE = true })[p.class or ""]
                if kicker then e.kicks = Hash(name .. b .. week) % 4 end
                if healer then e.secs = 120 end
                list[#list + 1] = e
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
-- everyone's count in a meter type (deaths): the session's total
local function Total(sessionType, kind)
    local ok, s = pcall(C_DamageMeter.GetCombatSessionFromType, sessionType, kind)
    if not ok or type(s) ~= "table" then return nil end
    local n = 0
    for _, src in ipairs(s.combatSources or {}) do
        local v = src.totalAmount
        if v ~= nil and not Secret(v) then n = n + (tonumber(v) or 0) end
    end
    return n
end
local function MineTotal(sessionType, kind)
    local ok, s = pcall(C_DamageMeter.GetCombatSessionFromType, sessionType, kind)
    if not ok or type(s) ~= "table" then return nil end
    for _, src in ipairs(s.combatSources or {}) do
        if src.isLocalPlayer then
            local v = src.totalAmount
            if v ~= nil and not Secret(v) then return tonumber(v) end
        end
    end
    return 0
end

---------------------------------------------------------------------------
-- Healer duty (v1.6): healer parses reward sniping (the healing that lands first), so healers get a duty grade
-- instead, from four things a sniper can't pad: time spent casting, mana spent on the fight (the game's meter
-- can't see overhealing: mana is what a heal costs, landed or sniped), dispels and decurses (counted only on
-- fights where some healer dispelled), and the raid's deaths on the kill (shared by every healer).
-- Each healer's own copy measures it during the pull and shares it with the kill.
---------------------------------------------------------------------------
local duty = nil
local function NowT() return GetTime and GetTime() or 0 end
local function StartDuty()
    duty = { start = NowT(), cast = 0, castFrom = nil, gcdUntil = 0, mana = 0,
        lastMana = UnitPower and UnitPower("player", 0) or 0, maxMana = UnitPowerMax and UnitPowerMax("player", 0) or 0 }
end
-- (Update 4.1) only your own casts and mana: the game sends them for "player" alone (RegisterUnitEvent), so no
-- other unit's name is ever compared. In a fight Forever hands addons other units' names as secret values, and
-- comparing one is an error (the guild test: Logic5 lines 128-139, 4 people). The old handlers also read the cast's
-- id where the unit is, so the time spent casting was never counted.
local function CastStart()
    if not duty then return end
    duty.castFrom = NowT()
end
local function CastEnd()
    if not (duty and duty.castFrom) then return end
    duty.cast = duty.cast + math.max(0, NowT() - duty.castFrom)
    duty.castFrom = nil
    duty.gcdUntil = NowT() + 0.2
end
-- an instant spell: its global cooldown counts as time spent casting
local function CastDone()
    if not duty or duty.castFrom then return end
    local now = NowT()
    if now >= duty.gcdUntil then duty.cast = duty.cast + 1.5; duty.gcdUntil = now + 1.5 end
end
local function PowerUpdate(kind)
    if not duty then return end
    if kind ~= nil and (Secret(kind) or kind ~= "MANA") then return end
    local m = UnitPower("player", 0) or 0
    if Secret(m) then return end
    if m < duty.lastMana then duty.mana = duty.mana + (duty.lastMana - m) end
    duty.lastMana = m
end
local ON_ME = {
    UNIT_SPELLCAST_START = CastStart, UNIT_SPELLCAST_CHANNEL_START = CastStart,
    UNIT_SPELLCAST_STOP = CastEnd, UNIT_SPELLCAST_CHANNEL_STOP = CastEnd, UNIT_SPELLCAST_INTERRUPTED = CastEnd,
    UNIT_SPELLCAST_FAILED = CastEnd, UNIT_SPELLCAST_SUCCEEDED = CastDone, UNIT_POWER_UPDATE = PowerUpdate,
}
local meFrame = CreateFrame("Frame")
local unitOnly = meFrame.RegisterUnitEvent ~= nil
for ev in pairs(ON_ME) do
    if unitOnly then pcall(meFrame.RegisterUnitEvent, meFrame, ev, "player") else pcall(meFrame.RegisterEvent, meFrame, ev) end
end
meFrame:SetScript("OnEvent", function(_, ev, unit, a2)
    -- without RegisterUnitEvent (an old client): yours only, and never compare a secret name
    if not unitOnly and (Secret(unit) or unit ~= "player") then return end
    local fn = ON_ME[ev]
    if not fn then return end
    local ok, err = pcall(fn, ev == "UNIT_POWER_UPDATE" and a2 or nil)
    if not ok then geterrorhandler()(err) end
end)
Memory.OnMe = function(ev, ...) local fn = ON_ME[ev]; if fn then fn(...) end end
Memory.meFrame = meFrame
Memory.StartDuty = StartDuty
-- the pull's duty numbers: share of the fight spent casting, mana spent per minute (a share of your mana)
function Memory.EndDuty(secs)
    if not duty then return nil end
    local d = duty
    duty = nil
    if d.castFrom then d.cast = d.cast + math.max(0, NowT() - d.castFrom) end
    secs = secs and secs > 0 and secs or math.max(1, NowT() - d.start)
    local maxM = (d.maxMana and d.maxMana > 0) and d.maxMana or 1
    return math.max(0, math.min(1, d.cast / secs)), math.max(0, math.min(2, d.mana / maxM / (secs / 60)))
end

-- a healer's duty grade on one kill, 0 to 10: against the other healers on the same kill where there are any
local function PeersOn(boss, t)
    local out = {}
    for name, list in pairs(Perf()) do
        for _, e in ipairs(list) do
            if e.act and e.boss == boss and math.abs((e.t or 0) - t) < 900 then out[#out + 1] = e end
        end
    end
    return out
end
local function Rank(v, list, key)
    if #list < 2 then return nil end
    local below = 0
    for _, x in ipairs(list) do
        local y = x[key] or 0
        if y < v then below = below + 1 elseif y == v then below = below + 0.5 end
    end
    return 10 * (below - 0.5) / (#list - 1)
end
function Memory.Duty(e)
    if not e.act then return nil end
    local peers = PeersOn(e.boss or "", e.t or 0)
    local parts = {}
    -- casting: against the others, else as it is (90% of the fight spent casting is a 9)
    parts.cast = Rank(e.act, peers, "act") or math.min(10, e.act * 10)
    parts.mana = Rank(e.mana or 0, peers, "mana") or math.min(10, (e.mana or 0) * 25)
    -- dispels: only where somebody had something to dispel
    local any = false
    for _, x in ipairs(peers) do if (x.disp or 0) > 0 then any = true end end
    if (e.disp or 0) > 0 then any = true end
    if any then parts.disp = Rank(e.disp or 0, peers, "disp") or ((e.disp or 0) > 0 and 10 or 0) end
    -- deaths: the raid's, the same for every healer; per ten players, each one costs 2.5
    local size = (e.size and e.size > 0) and e.size or 10
    parts.deaths = math.max(0, 10 - 2.5 * (e.deaths or 0) * 10 / size)
    local sum, n = 0, 0
    for _, v in pairs(parts) do sum, n = sum + v, n + 1 end
    return math.max(0, math.min(10, sum / n)), parts
end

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
    -- one of my own numbers of a kind from the meter (this fight, else the one that just ended)
    local function My(kind) return kind and (MineTotal(ST.Current, kind) or MineTotal(ST.Expired, kind)) or nil end
    local role = Team.SpecRole and Team.SpecRole(Team.MySpec())
    -- (v1.10) everyone: kicks and dispels (the first recordings showed the meter counts both)
    e.kicks = My(MT.Interrupts)
    e.disp = My(MT.Dispels)
    -- a healer: the pull's duty numbers, their dispels and the raid's deaths from the meter
    local act, mana = Memory.EndDuty(secs or k.secs)
    if act and role == "healer" then
        e.act, e.mana = math.floor(act * 100 + 0.5) / 100, math.floor(mana * 100 + 0.5) / 100
        e.disp = e.disp or 0
        e.deaths = MT.Deaths and (Total(ST.Current, MT.Deaths) or Total(ST.Expired, MT.Deaths)) or 0
        e.size = GetNumGroupMembers and GetNumGroupMembers() or 10
    end
    -- (v1.10) a healer's shields count as healing on the board
    if role == "healer" then e.absorb = My(MT.Absorbs) end
    -- (v1.10) a tank: damage taken, the avoidable part of it, and whether they died
    if role == "tank" then
        e.taken, e.avoid, e.died = My(MT.DamageTaken), My(MT.AvoidableDamageTaken), My(MT.Deaths)
    end
    for _, key in ipairs({ "kicks", "disp", "absorb", "taken", "avoid", "died" }) do if e[key] then e[key] = math.floor(e[key] + 0.5) end end
    -- the recorder keeps everything the meter said about me, so a recording shows what Forever counts
    if FT.Rec and FT.Rec.On() then
        local all = {}
        for name, v in pairs(MT) do all[#all + 1] = name .. "=" .. tostring(My(v)) end
        table.sort(all)
        FT.Rec.Note("METER", e.boss, role or "", table.concat(all, " "))
    end
    Memory.Note(Me(), e)
    local function N(v) return v and tostring(v) or "" end
    local text = table.concat({ "M", tostring(e.t), e.zone or "", e.boss or "", tostring(e.dps), tostring(e.hps), tostring(e.secs or 0), e.slug or "",
        N(e.act), N(e.mana), N(e.disp), N(e.deaths), N(e.size), N(e.kicks), N(e.taken), N(e.avoid), N(e.died), N(e.absorb) }, "\t")
    Comm.Send(text, "RAID")
    Comm.Send(text, "GUILD")
end
Memory.ReadMeter = ReadMeter

FT.On("ENCOUNTER_END", function(_, name, _, _, success)
    if success ~= 1 and success ~= true then Memory.EndDuty(); return end
    local zone, kind = FT.Instance()
    if kind ~= "raid" and not (FT.Practice and FT.Practice.on) then return end
    pending = { t = FT.Time(), zone = zone, boss = name }
    C_Timer.After(2, ReadMeter)
end)
FT.On("PLAYER_REGEN_ENABLED", function() if pending then C_Timer.After(1.5, ReadMeter) end end)

Comm.On("M", function(f, sender)
    local who = FT.Roster.Short(sender)
    local t = tonumber(f[2])
    if not (who and t) or who == Me() then return end
    Memory.Note(who, { t = t, zone = f[3] ~= "" and f[3] or nil, boss = f[4], dps = tonumber(f[5]) or 0, hps = tonumber(f[6]) or 0, secs = tonumber(f[7]), slug = f[8] ~= "" and f[8] or nil,
        act = tonumber(f[9] or ""), mana = tonumber(f[10] or ""), disp = tonumber(f[11] or ""), deaths = tonumber(f[12] or ""), size = tonumber(f[13] or ""),
        kicks = tonumber(f[14] or ""), taken = tonumber(f[15] or ""), avoid = tonumber(f[16] or ""), died = tonumber(f[17] or ""), absorb = tonumber(f[18] or "") })
end)

-- a role's number: damage for damage dealers and tanks (each against their own), duty for healers
-- (v1.10) a healer's shields count as healing: absorbs over the fight added to their healing per second
local function Amount(e, role)
    if role == "healer" then
        local secs = (e.secs and e.secs > 0) and e.secs or nil
        return (e.hps or 0) + ((e.absorb and secs) and math.floor(e.absorb / secs + 0.5) or 0)
    end
    return e.dps or 0
end
local function RoleOf(name)
    local p = D.players[name]
    return (p and p.role) or Team.RoleOf(name) or "phys"
end
local function KindOf(name)
    local r = RoleOf(name)
    if r == "healer" then return "hps" elseif r == "tank" then return "tank" end
    return "dps"
end
Memory.KindOf = KindOf

-- the guild's best on a boss for a role (healers against healers, the rest against the rest)
local bestCache, bestLive
local function Best(boss, kind)
    if Memory.dirty or not bestCache or bestLive ~= D.live then bestCache, Memory.dirty, bestLive = {}, false, D.live end
    local key = boss .. "|" .. kind
    if bestCache[key] then return bestCache[key] end
    local best = 0
    for name, list in pairs(Perf()) do
        if KindOf(name) == kind then
            for _, e in ipairs(list) do
                -- (Update 2) healers against healers on healing done
                if e.boss == boss then best = math.max(best, (kind == "hps" and e.hps or e.dps) or 0) end
            end
        end
    end
    bestCache[key] = best
    return best
end

---------------------------------------------------------------------------
-- (v1.10) Tank grade: a tank's damage says little about tanking. From the game's meter, against the other tanks on
-- the same kill where there are any: how little of the damage they took was avoidable (standing in fire, frontals),
-- staying alive, kicks (only on kills where some tank kicked), and a little for damage (half the weight of the rest).
-- Kills from before v1.10 (no damage taken shared) keep the damage parse.
---------------------------------------------------------------------------
local function TankPeers(boss, t)
    local out = {}
    for name, list in pairs(Perf()) do
        if KindOf(name) == "tank" then
            for _, e in ipairs(list) do
                if e.taken and e.boss == boss and math.abs((e.t or 0) - t) < 900 then out[#out + 1] = e end
            end
        end
    end
    return out
end
local function AvoidShare(e) return (e.taken or 0) > 0 and (e.avoid or 0) / e.taken or 0 end
Memory.TANK_DMG_WEIGHT = 0.5
function Memory.TankDuty(e)
    if not e.taken then return nil end
    local peers = TankPeers(e.boss or "", e.t or 0)
    local parts, w = {}, {}
    -- avoidable damage: the lower the share the better; only where the meter counted some (on any tank)
    local anyAvoid = (e.avoid or 0) > 0
    for _, x in ipairs(peers) do if (x.avoid or 0) > 0 then anyAvoid = true end end
    if anyAvoid then
        local mine = AvoidShare(e)
        local flipped = {}
        for _, x in ipairs(peers) do flipped[#flipped + 1] = { v = -AvoidShare(x) } end
        -- alone: none of it avoidable is a 10, a fifth of it is a 0
        parts.avoid = Rank(-mine, flipped, "v") or math.max(0, math.min(10, 10 - 50 * mine))
        w.avoid = 1
    end
    parts.alive = (e.died or 0) > 0 and 0 or 10
    w.alive = 1
    local anyKick = (e.kicks or 0) > 0
    for _, x in ipairs(peers) do if (x.kicks or 0) > 0 then anyKick = true end end
    if anyKick then
        parts.kicks = Rank(e.kicks or 0, peers, "kicks") or ((e.kicks or 0) > 0 and 10 or 0)
        w.kicks = 1
    end
    local best = 0
    for _, x in ipairs(peers) do best = math.max(best, x.dps or 0) end
    best = math.max(best, e.dps or 0)
    if best > 0 then parts.dmg = 10 * (e.dps or 0) / best; w.dmg = Memory.TANK_DMG_WEIGHT end
    local sum, n = 0, 0
    for k, v in pairs(parts) do sum, n = sum + v * w[k], n + w[k] end
    return math.max(0, math.min(10, sum / n)), parts
end

-- a guild parse, 1-100: damage against the guild's best of the same kind; a tank's is their tank grade times ten
-- (v1.10; older kills: damage against the best tank); a healer's is their duty grade times ten (nil before the duty
-- count: older kills)
function Memory.Parse(name, e)
    local kind = KindOf(name)
    -- (Update 2) healers: healing done, like damage for everyone else (Jay and Sarge: the same system for all; the
    -- old duty grade stays as the hover's detail). A kill without a healing number falls back to the duty grade.
    if kind == "hps" then
        local best = Best(e.boss or "", "hps")
        if (e.hps or 0) > 0 and best > 0 then return math.max(1, math.min(100, math.floor(100 * e.hps / best + 0.5))) end
        local d = Memory.Duty(e)
        return d and math.max(1, math.min(100, math.floor(d * 10 + 0.5))) or nil
    end
    if kind == "tank" and e.taken then
        local d = Memory.TankDuty(e)
        return d and math.max(1, math.min(100, math.floor(d * 10 + 0.5))) or nil
    end
    local best = Best(e.boss or "", kind)
    if best <= 0 then return nil end
    return math.max(1, math.min(100, math.floor(100 * (e.dps or 0) / best + 0.5)))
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
        if KindOf(name) == kind then
            local bossBest, sum, n, best, bestBoss, bestAmt, bestParts = {}, 0, 0, -1, nil, 0, nil
            local kicks, kickKills = 0, 0
            for _, e in ipairs(list) do
                if (not raidKey or Team.RaidKey(e.zone) == raidKey) and (not week or e.week == thisWeek) and (not boss or e.boss == boss) then
                    if e.kicks then kicks, kickKills = kicks + e.kicks, kickKills + 1 end
                    local p = Memory.Parse(name, e)
                    if p then
                        if not bossBest[e.boss] or p > bossBest[e.boss].parse then
                            local parts
                            if kind == "tank" then _, parts = Memory.TankDuty(e) else _, parts = Memory.Duty(e) end
                            bossBest[e.boss] = { boss = e.boss, parse = p, amount = Amount(e, healerBoard and "healer" or "dps"), parts = parts }
                        end
                    end
                end
            end
            local parses = {}
            for _, b in pairs(bossBest) do
                parses[#parses + 1] = b
                sum, n = sum + b.parse, n + 1
                if b.parse > best then best, bestBoss, bestAmt, bestParts = b.parse, b.boss, b.amount, b.parts end
            end
            if n > 0 then
                table.sort(parses, function(a, b) return a.boss < b.boss end)
                local p = D.players[name] or {}
                out[#out + 1] = { name = name, spec = p.spec or "", parses = parses, avg = math.floor(sum / n + 0.5), parse = best, boss = (not boss) and bestBoss or nil, amount = bestAmt, parts = bestParts, real = true,
                    kicks = kickKills > 0 and kicks or nil, kickKills = kickKills }
            end
        end
    end
    table.sort(out, function(a, b) if a.parse ~= b.parse then return a.parse > b.parse end return a.name < b.name end)
    return out
end

---------------------------------------------------------------------------
-- Prep at the ready check
---------------------------------------------------------------------------
-- the spell each flask and raid elixir puts on you (the game knows: the item's use spell)
-- (Update 6) spellInfo[spellID] = { kind = "flask" } or { kind = "elixir", id = itemID, stats = { ... } }
-- (Update 8 bug check) the game only answers for items it has loaded: right after login some come back empty. Those
-- are asked for, and the table is built again (at most every 5 seconds) until every item has answered.
local spellInfo, missing, tried = nil, 0, 0
local function SpellInfo()
    if spellInfo and (missing == 0 or GetTime() - tried < 5) then return spellInfo end
    spellInfo, missing, tried = {}, 0, GetTime()
    local f = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    local load = C_Item and C_Item.RequestLoadItemDataByID
    local P = FT.PREP
    local function Add(id, info)
        if not f then return end
        local ok, _, spellID = pcall(f, id)
        if ok and spellID then spellInfo[spellID] = info
        else
            missing = missing + 1
            if load then pcall(load, id) end
        end
    end
    for _, c in ipairs(P.consumables) do if c[2] == "flask" then Add(c[1], { kind = "flask" }) end end
    for id, stats in pairs(P.elixirs or {}) do Add(id, { kind = "elixir", id = id, stats = stats }) end
    -- (Update 14) the Blasted Lands buffs
    for id in pairs(P.blasted or {}) do Add(id, { kind = "blasted", id = id }) end
    return spellInfo
end
Memory.SpellInfo = SpellInfo
function Memory.SpellInfoReset() spellInfo, missing, tried = nil, 0, 0 end

local function WellFedName()
    local f = (C_Spell and C_Spell.GetSpellName) or (GetSpellInfo and function(id) return (GetSpellInfo(id)) end)
    local ok, n = pcall(f, 19705)
    return ok and n or "Well Fed"
end

-- (Update 6) the stats that help your spec (role, plus what a hybrid class uses)
function Memory.UsefulStats(slug, class)
    local P = FT.PREP
    local role = Team.SpecRole(slug) or "phys"
    local out = {}
    for k in pairs(P.elixirStats[role] or P.elixirStats.phys) do out[k] = true end
    if role ~= "caster" and role ~= "healer" then
        for k in pairs(P.elixirClassStats[class or ""] or {}) do out[k] = true end
    end
    -- (Update 9) every elixir WoWSims has the spec drink helps it (that elixir, not everything sharing its stats:
    -- WoWSims gives Holy Priests the Grizzly elixir for its crit, which doesn't make Juju Power a healer's)
    local ws = FT.WowSims and FT.WowSims.Consumes(slug)
    for _, id in ipairs(ws and ws.elixir or {}) do out["id:" .. id] = true end
    return out
end

-- (Update 6) how many of these elixirs count together: the most that help you and share no stat (Forever: the same
-- stat doesn't stack, and only one 2% crit counts). list = { { id, stats }, ... }; returns the count and the ids
function Memory.CountElixirs(list, useful)
    local ok = {}
    for _, e in ipairs(list) do
        local helps = useful["id:" .. tostring(e.id)] or false
        for _, st in ipairs(e.stats or {}) do if useful[st] then helps = true end end
        if helps then ok[#ok + 1] = e end
    end
    local best, bestIds = 0, {}
    local n = math.min(#ok, 8)
    for mask = 1, 2 ^ n - 1 do
        local used, cnt, ids, clash = {}, 0, {}, false
        for i = 1, n do
            if math.floor(mask / 2 ^ (i - 1)) % 2 == 1 then
                for _, st in ipairs(ok[i].stats) do if used[st] then clash = true end; used[st] = true end
                cnt = cnt + 1; ids[#ids + 1] = ok[i].id
            end
        end
        if not clash and cnt > best then best, bestIds = cnt, ids end
    end
    return best, bestIds
end

-- the Flask of Petrification's buff (spell 17624)
local PETRIFIED = 17624
-- what you have on: flask (true/false), elixirs (how many count), food (true/false), the elixirs' item ids
function Memory.MyBuffs()
    local info = SpellInfo()
    local flask, food, blasted = false, false, false
    local found = {}
    local fed = WellFedName()
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or not a then break end
            local id, name = a.spellId, a.name
            if not Secret(id) then
                local x = info[id]
                -- (Update 15) Flask of Petrification turns you to stone: it never counts (10g, Jay wants one that helps)
                if x and x.kind == "flask" then flask = flask or id ~= PETRIFIED
                elseif x and x.kind == "elixir" then found[#found + 1] = { id = x.id, stats = x.stats }
                elseif x and x.kind == "blasted" then blasted = true end
            end
            if not Secret(name) and type(name) == "string" then
                if name == fed then food = true end
                if name:find(L["Flask"], 1, true) and not name:find(L["Petrification"], 1, true) and (Secret(id) or id ~= PETRIFIED) then flask = true end
            end
        end
    end
    local _, class = UnitClass("player")
    local n, ids = Memory.CountElixirs(found, Memory.UsefulStats(Team.MySpec(), class))
    return flask, n, food, ids, blasted, Memory.WeaponImbued()
end
-- (Update 14) a stone, oil or poison on the main hand (the game's temporary weapon enchant)
function Memory.WeaponImbued()
    if not GetWeaponEnchantInfo then return false end
    local ok, has = pcall(GetWeaponEnchantInfo)
    return ok and has and not Secret(has) and true or false
end

-- (Update 15) what a pull needs, the same for every role (Jay, Dec 11): a flask, a raid elixir that helps you, any
-- Well Fed, a Blasted Lands buff and a stone or oil on the main hand (where the spec uses one). The raid's "bring this
-- too" is a reminder, never points.
function Memory.Wants(slug)
    local P = FT.PREP
    local role = Team.SpecRole(slug or "") or "phys"
    return { flask = P.flaskRoles[role] and true or false, elixirs = P.need.elixir, food = true,
        blasted = P.BlastedFor and P.BlastedFor(slug) or nil, imbue = P.ImbueFor and P.ImbueFor(slug) or nil }
end

-- did you come prepared: { t, flask, elixirs, food, ok }
function Memory.CheckMe()
    local want = Memory.Wants(Team.MySpec())
    local flask, elixirs, food, _, blasted, imbued = Memory.MyBuffs()
    local ok = (not want.flask or flask) and elixirs >= want.elixirs and food and (not want.blasted or blasted) and (not want.imbue or imbued)
    return { t = FT.Time(), flask = flask, elixirs = elixirs, food = food, blasted = blasted, imbue = imbued, ok = ok and true or false }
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
    local _, kind = FT.Instance()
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
    local _, kind = FT.Instance()
    local healer = Team.SpecRole and Team.SpecRole(Team.MySpec()) == "healer"
    -- (v1.10) practice mode: dungeon bosses count the healer's duty too (testable before the raids open)
    if kind ~= "raid" then
        if healer and FT.Practice and FT.Practice.on then StartDuty() end
        return
    end
    -- a healer: start the duty count for this pull
    if healer then StartDuty() end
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
