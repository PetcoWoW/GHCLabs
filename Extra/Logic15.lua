-- GHCLabs: names saved the long way (v1.9). Before v1.9 a copy saved Forever's "Name Realm" as it came (the realm
-- after a space), so one raider could sit in the saved data twice: "Grimbear" and "Grimbear Deathhoof". Once, at
-- login, every saved name goes back to the short form; where both are there, the newer one stays.
local ADDON, FT = ...

local function Short(n) return FT.Roster.Short(n) end
local function Long(n) return type(n) == "string" and n:find("[%s%-]") ~= nil and not n:find("|", 1, true) end
local function Stamp(v)
    if type(v) ~= "table" then return 0 end
    return tonumber(v.t or v.ts or v.seen or v.time or v.lock) or 0
end

-- a table keyed by name
local function Keys(t)
    if type(t) ~= "table" then return 0 end
    local moves, n = {}, 0
    for k in pairs(t) do if Long(k) then moves[#moves + 1] = k end end
    for _, k in ipairs(moves) do
        local s = Short(k)
        if s and s ~= k then
            if t[s] == nil or Stamp(t[k]) > Stamp(t[s]) then t[s] = t[k] end
            t[k] = nil
            n = n + 1
        end
    end
    return n
end
-- a field holding a name
local function Field(t, f)
    if type(t) == "table" and Long(t[f]) then t[f] = Short(t[f]) return 1 end
    return 0
end
-- a list of names
local function Names(list)
    local n = 0
    if type(list) ~= "table" then return 0 end
    for i, v in ipairs(list) do if Long(v) then list[i] = Short(v); n = n + 1 end end
    return n
end

function FT.FixNames(db)
    db = db or FT.db
    if not db then return 0 end
    local n = 0
    for _, k in ipairs({ "roster", "gear", "gearSeen", "perf", "prepLog", "passes", "bonus", "owes", "explain", "fair" }) do
        n = n + Keys(db[k])
    end
    for _, d in ipairs(type(db.drops) == "table" and db.drops or {}) do
        n = n + Field(d, "winner") + Field(d, "heard") + Field(d, "for")
        for _, r in ipairs(type(d.rolls) == "table" and d.rolls or {}) do n = n + Field(r, "name") end
    end
    for _, m in ipairs(type(db.mats) == "table" and db.mats or {}) do n = n + Field(m, "who") end
    local s = db.shared
    if type(s) == "table" then
        for _, r in pairs(type(s.rosters) == "table" and s.rosters or {}) do
            n = n + Keys(r.g) + Keys(r.specs) + Field(r, "by")
        end
        for _, l in pairs(type(s.lists) == "table" and s.lists or {}) do n = n + Names(l.names) + Field(l, "by") end
        n = n + Keys(s.officers) + Keys(s.locks) + Keys(s.specLocks)
        if type(s.officers) == "table" and s.officers[1] then n = n + Names(s.officers) end
        for _, l in pairs(type(s.dlinks) == "table" and s.dlinks or {}) do n = n + Field(l, "n") end
        for _, v in pairs(s) do if type(v) == "table" then n = n + Field(v, "by") end end
        for _, v in pairs(type(s.stars) == "table" and s.stars or {}) do n = n + Field(v, "by") end
        for _, v in pairs(type(s.picks) == "table" and s.picks or {}) do n = n + Field(v, "by") end
    end
    return n
end

-- (Update 12) a clean start for the first real raid night: the calls and drops from testing (practice drops, and the
-- calls their explanations kept) go; rosters, specs, gear, stars and lists stay
function FT.CleanTestData(db)
    db = db or FT.db
    if not db then return 0 end
    local n = 0
    for k in pairs(type(db.explain) == "table" and db.explain or {}) do db.explain[k] = nil; n = n + 1 end
    if type(db.drops) == "table" then
        for i = #db.drops, 1, -1 do
            local d = db.drops[i]
            if type(d) ~= "table" or d.practice or d.kind ~= "raid" then table.remove(db.drops, i); n = n + 1 end
        end
    end
    return n
end
FT.On("PLAYER_LOGIN", function()
    local db = FT.db
    if not db or (db.cleanU12 or 0) >= 1 then return end
    pcall(FT.CleanTestData, db)
    db.cleanU12 = 1
    if FT.Team and FT.Team.Dirty then FT.Team.Dirty() end
end)

FT.On("PLAYER_LOGIN", function()
    local db = FT.db
    if not db or (db.namesFixed or 0) >= 1 then return end
    local ok, n = pcall(FT.FixNames, db)
    db.namesFixed = 1
    if ok and n > 0 and FT.Team and FT.Team.Dirty then FT.Team.Dirty() end
end)
