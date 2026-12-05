-- GHCLabs (v1.11, the guild test): the test summary. Everything here is counted by itself, saved in the same file
-- as everything else (GHCLabsDB.testlog), and never rolls over like the recording does. Nobody has to do anything.
--   sessions and minutes, versions, settings; errors (Logic20); message health (sent, failed, retried, received);
--   lag: the addon's own slowest moments; which pages and features people use; how long a Need/Greed click takes;
--   enchant ids and items the addon couldn't read; the guild's ranks as Forever gives them; feedback (UI10).
-- tools/test/analyze.py reads everyone's files and makes one report.
local ADDON, FT = ...
local L, Comm, D = FT.L, FT.Comm, FT.Data

local T = {}
FT.TestLog = T
T.UNTIL = 1797465600   -- 2026-12-17 00:00 UTC, as the automatic recording

-- every enchant MythicSim knows (the leveling ones too): anything else on someone's gear is new to us
local KNOWN_ENCH = { [1]=1, [15]=1, [24]=1, [30]=1, [32]=1, [33]=1, [34]=1, [36]=1, [37]=1, [41]=1, [43]=1, [44]=1, [63]=1, [65]=1, [66]=1, [241]=1, [242]=1, [243]=1, [246]=1, [247]=1, [248]=1, [249]=1, [250]=1, [254]=1, [255]=1, [256]=1, [463]=1, [464]=1, [663]=1, [664]=1, [723]=1, [744]=1, [783]=1, [803]=1, [804]=1, [805]=1, [823]=1, [843]=1, [844]=1, [845]=1, [846]=1, [847]=1, [848]=1, [849]=1, [850]=1, [851]=1, [852]=1, [853]=1, [854]=1, [856]=1, [857]=1, [863]=1, [865]=1, [866]=1, [884]=1, [903]=1, [904]=1, [905]=1, [906]=1, [907]=1, [908]=1, [909]=1, [910]=1, [911]=1, [912]=1, [913]=1, [923]=1, [924]=1, [925]=1, [926]=1, [927]=1, [928]=1, [929]=1, [930]=1, [931]=1, [943]=1, [963]=1, [1483]=1, [1503]=1, [1504]=1, [1505]=1, [1506]=1, [1507]=1, [1508]=1, [1509]=1, [1510]=1, [1704]=1, [1883]=1, [1884]=1, [1885]=1, [1886]=1, [1887]=1, [1888]=1, [1889]=1, [1890]=1, [1891]=1, [1892]=1, [1893]=1, [1894]=1, [1896]=1, [1897]=1, [1898]=1, [1899]=1, [1900]=1, [1901]=1, [1903]=1, [1904]=1, [2443]=1, [2463]=1, [2483]=1, [2484]=1, [2485]=1, [2486]=1, [2487]=1, [2488]=1, [2503]=1, [2504]=1, [2505]=1, [2523]=1, [2543]=1, [2544]=1, [2545]=1, [2563]=1, [2564]=1, [2565]=1, [2566]=1, [2567]=1, [2568]=1, [2583]=1, [2584]=1, [2585]=1, [2586]=1, [2587]=1, [2588]=1, [2589]=1, [2590]=1, [2591]=1, [2603]=1, [2604]=1, [2605]=1, [2606]=1, [2613]=1, [2614]=1, [2615]=1, [2616]=1, [2617]=1, [2618]=1, [2619]=1, [2620]=1, [2621]=1, [2622]=1, [2646]=1, [2681]=1, [2682]=1, [2683]=1, [2715]=1, [2716]=1, [2717]=1, [2721]=1, [7123]=1, [7124]=1, [7210]=1, [7223]=1, [7325]=1, [7326]=1, [7328]=1, [7563]=1, [7564]=1, [7603]=1, [7613]=1, [7614]=1, [7615]=1, [7616]=1, [7617]=1, [7618]=1, [7619]=1, [7620]=1, [7621]=1, [7622]=1, [7623]=1, [7624]=1, [7625]=1, [7626]=1, [7627]=1, [7628]=1, [7629]=1, [7630]=1, [7631]=1, [7632]=1, [7633]=1, [7634]=1, [7635]=1, [7645]=1, [7646]=1, [7647]=1, [7648]=1, [7649]=1, [7655]=1, [7656]=1, [7657]=1, [7659]=1, [7660]=1, [7661]=1, [7662]=1, [7663]=1, [7664]=1, [7665]=1, [7667]=1, [7882]=1, [7883]=1, [7884]=1, [7885]=1, [7919]=1, [7920]=1, [7921]=1, [7940]=1, [7941]=1, [7942]=1, [7943]=1, [7944]=1, [8057]=1, [8203]=1, [8204]=1, [8205]=1, [8206]=1, [8207]=1, [8208]=1, [8209]=1, [8210]=1, [8211]=1, [8212]=1, [8213]=1, [8214]=1, [8215]=1, [8216]=1, [8217]=1, [8218]=1, [8219]=1, [8220]=1, [8481]=1, [8482]=1, [8483]=1, [8484]=1, [8485]=1, [8486]=1, [8487]=1, [8488]=1, [8489]=1, [8490]=1, [8491]=1, [8492]=1, [8691]=1, [8692]=1, [8693]=1, [8694]=1, [8695]=1, [8719]=1, [8720]=1, [8721]=1, [8734]=1 }

local function DB()
    local db = FT.db
    if not db then return nil end
    local t = db.testlog
    if type(t) ~= "table" then t = { v = 1 }; db.testlog = t end
    t.sessions = t.sessions or {}
    t.pages = t.pages or {}
    t.use = t.use or {}
    t.comm = t.comm or { sent = 0, failed = 0, retried = 0, dropped = 0, got = 0, kinds = {} }
    t.lag = t.lag or { slow = 0, worst = {} }
    t.rolls = t.rolls or {}
    t.ench = t.ench or {}
    t.nostats = t.nostats or {}
    t.feedback = t.feedback or {}
    return t
end
T.DB = DB
local function On() return FT.Time() < T.UNTIL end

-- a session: when, how long, which version, the look and text size, and how ready they were
local session
local function Session()
    local t = DB()
    if not t or session then return end
    session = { t = FT.Time(), min = 0, ver = FT.VERSION, look = FT.S and FT.S.look, text = FT.S and FT.S.textSize,
        loot = FT.S and FT.S.lootSize, me = FT.Me(), class = select(2, UnitClass("player")),
        level = UnitLevel and UnitLevel("player") }
    table.insert(t.sessions, session)
    while #t.sessions > 60 do table.remove(t.sessions, 1) end
end
FT.On("PLAYER_LOGIN", function() C_Timer.After(5, function() pcall(Session) end) end)
C_Timer.NewTicker(60, function()
    if not session then pcall(Session) end
    if session then
        session.min = session.min + 1
        -- the latest picture of where they stand, at most once a minute
        local ok, x = pcall(function() return FT.Ready.Of(FT.Me()) end)
        if ok and x then session.ready = { spec = x.spec, locked = x.locked, gear = x.gear, ench = x.ench, enchOf = x.enchOf, current = x.current } end
        session.rank = FT.Officers.RankName and FT.Officers.RankName(FT.Me()) or nil
        session.officer = FT.Officers.IsMe() or nil
        session.live = D.live or nil
    end
end)

-- a page opened, a feature used (counted, with the first and last time)
function T.Use(key)
    local t = DB()
    if not (t and key and On()) then return end
    local u = t.use[key]
    if not u then u = { n = 0, first = FT.Time() }; t.use[key] = u end
    u.n, u.last = u.n + 1, FT.Time()
end
function T.Page(key)
    T.lastPage = key or T.lastPage
    local t = DB()
    if not (t and key and On()) then return end
    t.pages[key] = (t.pages[key] or 0) + 1
end

-- messages: what the game said to each send (0 = sent), and what came in, by kind
function T.Sent(code, m)
    local t = DB()
    if not (t and On()) then return end
    local c = t.comm
    if code == 0 then c.sent = c.sent + 1
    elseif code == 3 or code == 8 or code == 9 then c.retried = c.retried + 1
    else c.failed = c.failed + 1; c.lastFail = { t = FT.Time(), code = code, kind = (m and m.text or ""):match("^([^\t]+)") } end
end
function T.Dropped() local t = DB(); if t then t.comm.dropped = t.comm.dropped + 1 end end
function T.Got(text)
    local t = DB()
    if not (t and On()) then return end
    t.comm.got = t.comm.got + 1
    local k = (text or ""):match("^([^\t]+)")
    if k and #k <= 3 then t.comm.kinds[k] = (t.comm.kinds[k] or 0) + 1 end
end

-- lag: our own handlers for one event taking longer than a frame (16 ms); the 10 worst kept
function T.Time(event, ms)
    if ms < 16 or not On() then return end
    local t = DB()
    if not t then return end
    t.lag.slow = t.lag.slow + 1
    local w = t.lag.worst
    w[#w + 1] = { e = event, ms = math.floor(ms * 10 + 0.5) / 10, t = FT.Time(), combat = (InCombatLockdown and InCombatLockdown()) or nil }
    table.sort(w, function(a, b) return a.ms > b.ms end)
    while #w > 10 do table.remove(w) end
end

-- a click on Need/Greed/Pass in our window: how long after the drop
function T.Roll(what, e)
    local t = DB()
    if not (t and e and On()) then return end
    table.insert(t.rolls, { what = what, s = e.t and (FT.Time() - e.t) or nil, practice = e.practice or nil, t = FT.Time() })
    while #t.rolls > 100 do table.remove(t.rolls, 1) end
end

-- an enchant id on someone's gear that MythicSim's list doesn't have (Forever's new ones)
function T.Enchant(id, slot)
    if type(id) ~= "number" or KNOWN_ENCH[id] or not On() then return end
    local t = DB()
    if not t then return end
    local k = tostring(id)
    if t.ench[k] then t.ench[k].n = t.ench[k].n + 1 return end
    local n = 0
    for _ in pairs(t.ench) do n = n + 1 end
    if n < 60 then t.ench[k] = { n = 1, slot = slot } end
end
-- an item the game knows but gives no stats for (an on-use trinket, or something Forever changed): once per item
local checked = {}
function T.NoStats(id)
    if type(id) ~= "number" or checked[id] or not On() then return end
    local info = (C_Item and C_Item.GetItemInfo or GetItemInfo)
    if not (info and info(id)) then return end   -- not loaded yet: asked again later
    checked[id] = true
    local f = (C_Item and C_Item.GetItemStats) or GetItemStats
    local ok, stats = pcall(f, "item:" .. id)
    if ok and type(stats) == "table" and next(stats) ~= nil then return end
    local t = DB()
    if not t then return end
    local n = 0
    for _ in pairs(t.nostats) do n = n + 1 end
    if n < 80 then t.nostats[tostring(id)] = true end
end

-- the guild's ranks as Forever gives them (once a session)
local function Ranks()
    local t = DB()
    if not (t and GuildControlGetNumRanks and GuildControlGetRankName) then return end
    local ok, n = pcall(GuildControlGetNumRanks)
    local out = {}
    for r = 1, (ok and tonumber(n)) or 0 do
        local ok2, nm = pcall(GuildControlGetRankName, r)
        if ok2 and type(nm) == "string" and not (issecretvalue and issecretvalue(nm)) then out[#out + 1] = nm end
    end
    if #out > 0 then t.ranks = out end
end
FT.On("PLAYER_LOGIN", function() C_Timer.After(20, function() pcall(Ranks) end) end)

---------------------------------------------------------------------------
-- The hooks: wrapped around what's already there, each in a pcall so counting can never break the addon
---------------------------------------------------------------------------
local function Wrap(tbl, name, before)
    local f = tbl and tbl[name]
    if type(f) ~= "function" then return end
    tbl[name] = function(...)
        pcall(before, ...)
        return f(...)
    end
end
Wrap(FT, "SelectPage", function(key) T.Page(key) end)
Wrap(FT.Lab, "ShowCopy", function(title) T.Use("copy: " .. tostring(title)) end)
Wrap(FT.MyPicks, "Set", function(slot, id) T.Use(id and "my pick set" or "my pick cleared") end)
Wrap(FT.Advisor, "ShareGearNow", function() T.Use("share gear now") end)
Wrap(FT.LootWin, "Roll", function(e, what) T.Roll(what, e) end)
local worth0 = FT.Factors.EnchantWorth
FT.Factors.EnchantWorth = function(e)
    if type(e) == "number" then pcall(T.Enchant, e) end
    return worth0(e)
end
local stat0 = FT.Advisor.StatScore
FT.Advisor.StatScore = function(id, slug, ...)
    local s = stat0(id, slug, ...)
    if s == nil and id then pcall(T.NoStats, tonumber(id)) end
    return s
end

---------------------------------------------------------------------------
-- (Update 2) Nobody has to send a file: everyone's copy whispers its test summary to the officers online (at most
-- every 15 minutes, only when something changed, never in a fight; the message queue waits out combat anyway).
-- An officer's own GHCLabs.lua then holds the whole guild's: tools/test/analyze.py reads it like everyone's files.
--   "TS" key=value;key=value...   (WHISPER to each officer online; long ones go in parts)
---------------------------------------------------------------------------
local function Clean(x) return (tostring(x or ""):gsub("[;=,\t|\n]", " ")) end
local function Top(t, n, fmt)
    local keys = {}
    for k, v in pairs(t or {}) do keys[#keys + 1] = { k = k, v = type(v) == "table" and (v.n or 0) or v } end
    table.sort(keys, function(a, b) if a.v ~= b.v then return (tonumber(a.v) or 0) > (tonumber(b.v) or 0) end return tostring(a.k) < tostring(b.k) end)
    local out = {}
    for i = 1, math.min(n, #keys) do out[#out + 1] = Clean(keys[i].k) .. (fmt and (":" .. tostring(keys[i].v)) or "") end
    return table.concat(out, ",")
end
function T.Summary()
    local t = DB()
    if not t then return nil end
    local s = { v = FT.VERSION, b = FT.BUILD, at = FT.Time() }
    local mins, n = 0, 0
    for _, x in ipairs(t.sessions) do mins = mins + (x.min or 0); n = n + 1 end
    s.min, s.ses = mins, n
    local last = t.sessions[#t.sessions] or {}
    s.look, s.text, s.class, s.rank = last.look, last.text, last.class, last.rank
    local r = last.ready or {}
    s.ready = table.concat({ r.spec and "spec" or "", r.locked and "locked" or "", r.gear and "gear" or "",
        r.current and "current" or "", r.ench and (r.ench .. "/" .. (r.enchOf or "?")) or "" }, ",")
    local c = t.comm
    s.comm = table.concat({ c.sent, c.failed, c.retried, c.dropped, c.got }, ",")
    s.slow = t.lag.slow
    local w = t.lag.worst[1]
    if w then s.worst = Clean(w.e) .. ":" .. tostring(w.ms) end
    s.pages = Top(t.pages, 12, true)
    s.use = Top(t.use, 16, true)
    local secs = {}
    for _, x in ipairs(t.rolls) do if x.s and not x.practice then secs[#secs + 1] = x.s end end
    table.sort(secs)
    s.rolls = #secs > 0 and (#secs .. ":" .. secs[math.ceil(#secs / 2)] .. ":" .. secs[#secs]) or nil
    s.ench = Top(t.ench, 10)
    s.nostats = Top(t.nostats, 10)
    local errs = {}
    for i = #(FT.db.myErrors or {}), math.max(1, #(FT.db.myErrors or {}) - 2), -1 do
        local e = FT.db.myErrors[i]
        if e then errs[#errs + 1] = Clean(e.msg):sub(1, 160) end
    end
    s.nerr = #(FT.db.myErrors or {})
    s.errs = table.concat(errs, ",")
    local fb = {}
    for i = #t.feedback, math.max(1, #t.feedback - 2), -1 do fb[#fb + 1] = Clean(t.feedback[i].text):sub(1, 160) end
    s.nfb, s.fb = #t.feedback, table.concat(fb, ",")
    local out = {}
    for k, v in pairs(s) do if v ~= nil and v ~= "" then out[#out + 1] = k .. "=" .. Clean(v) end end
    table.sort(out)
    return table.concat(out, ";")
end
function T.Parse(text)
    local s = {}
    for kv in tostring(text or ""):gmatch("[^;]+") do
        local k, v = kv:match("^(%w+)=(.*)$")
        if k then s[k] = v end
    end
    return s
end

-- officers online right now (the guild roster's online flag; never whisper someone who's gone: the game says so in chat)
local function OfficersOnline()
    local out = {}
    if not (IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo) then return out end
    for i = 1, GetNumGuildMembers() or 0 do
        local ok, name, _, _, _, _, _, _, _, online = pcall(GetGuildRosterInfo, i)
        if ok and type(name) == "string" and online and not (issecretvalue and issecretvalue(name)) then
            local short = FT.Roster.Short(name)
            if short ~= FT.Me() and FT.Officers.Is(short) then out[#out + 1] = short end
        end
    end
    return out
end
T.OfficersOnline = OfficersOnline

T.EVERY = 15 * 60
local sentTo = {}    -- officer -> { t, text }
function T.Share(force)
    if not On() or (InCombatLockdown and InCombatLockdown()) then return end
    local text = T.Summary()
    if not text then return end
    for _, o in ipairs(OfficersOnline()) do
        local last = sentTo[o]
        local same = last and last.text:gsub("at=%d+", "") == text:gsub("at=%d+", "")
        if force or not last or (not same and FT.Time() - last.t >= T.EVERY) then
            sentTo[o] = { t = FT.Time(), text = text }
            Comm.Send("TS\t" .. text, "WHISPER", o)
        end
    end
end
C_Timer.NewTicker(60, function() pcall(T.Share) end)
-- an officer just came online (their hello): they get ours in a little while
FT.On("FT_NEWCOMER", function(name)
    if FT.Officers.Is(name) then C_Timer.After(20 + math.random() * 40, function() pcall(T.Share) end) end
end)

-- an officer's copy keeps everyone's latest
Comm.On("TS", function(f, sender)
    if not (FT.db and FT.Officers.IsMe()) or type(f[2]) ~= "string" then return end
    local who = FT.Roster.Short(sender)
    if who == FT.Me() then return end
    FT.db.testFrom = FT.db.testFrom or {}
    FT.db.testFrom[who] = { t = FT.Time(), text = f[2]:sub(1, 4000) }
end)
