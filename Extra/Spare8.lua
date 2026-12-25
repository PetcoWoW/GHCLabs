-- GHCLabs (Update 6): what you control, worked out with the loot rules' own counts (Update 21: the roll's, the
-- points went):
--   Prep: ready at a boss pull = one of each: a flask, a raid elixir that helps you, food, a Blasted Lands buff, a
--   stone or oil. Missing one thing loses the pull. Ready at tonight's first pull (or half its pulls):
--   +20 on tonight's rolls; not: nothing. The card also shows the share of pulls over your last 4 nights.
--   Gear and enchants: every gear slot and enchant slot against BiS (a meter); the roll's gear part is Factors.GearReady.
-- Your bags and buffs are read when they change; Refresh reads them again on demand.
local ADDON, FT = ...
local L, D = FT.L, FT.Data
local Team, P = FT.Team, FT.PREP

local C = {}
FT.Control = C
C.scanned = 0

local function Count(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not f then return 0 end
    local ok, n = pcall(f, id)
    return ok and tonumber(n) or 0
end
C.Count = Count

-- every flask (the Natural ones count when you have one, never asked for)
-- (Update 15) Flask of Petrification left out: it turns you to stone
C.FLASKS = { 13510, 13511, 13512, 13513, 274273, 274274, 274275, 274276 }
-- Well Fed foods Wowhead lists for raids (any Well Fed buff counts at the pull; these are what the bags are checked for)
C.FOODS = { 20452, 250070, 250071, 250081, 250068, 13933, 13935, 249870, 249876, 250066, 250067, 250072, 13931, 13932, 13934, 18254, 21023 }

-- Prep: { ok, n } over the last 4 raid nights, the same count the score uses (Logic8 F.Prep)
function C.PrepCounts(who)
    local list = FT.db and FT.db.prepLog and FT.db.prepLog[who]
    if not D.live then
        local ok, n = FT.Memory.PrepRecord(who)
        return ok or 0, n or 0
    end
    if not list or #list == 0 then return 0, 0 end
    local ok, n = 0, 0
    for i = #list, math.max(1, #list - 3), -1 do
        local e = list[i]
        if e.pulls and e.pulls > 0 then ok, n = ok + (e.okPulls or 0), n + e.pulls
        else n = n + 1; if e.ok then ok = ok + 1 end end
    end
    return ok, n
end

-- (Update 21) no weights: a share is out of 1
local function Weight() return 1 end
C.Weight = Weight

-- points from a share (nil: nothing recorded yet, the neutral half)
local function Pts(share, w) return (share == nil and 0.5 or share) * w end

-- the four sockets: flask, elixir, elixir, food. Each { kind, need, on (buff active), have (in bags), id, ids }
function C.Prep()
    local me = D.me or FT.Me()
    local slug = Team.MySpec()
    local _, class = UnitClass("player")
    local want = FT.Memory.Wants(slug)
    local flaskOn, nOn, foodOn, onIds, blastedOn, imbueOn = false, 0, false, {}, false, false
    if FT.Memory.MyBuffs then flaskOn, nOn, foodOn, onIds, blastedOn, imbueOn = FT.Memory.MyBuffs() end
    onIds = onIds or {}
    local out = { sockets = {} }
    -- flask
    local fid, fhave = nil, 0
    for _, id in ipairs(C.FLASKS) do local n = Count(id); if n > 0 and not fid then fid, fhave = id, n end end
    if not fid then
        for _, c in ipairs(P.ForSpec(slug or "")) do if c.kind == "flask" then fid = c.id end end
        fid = fid or (want.flask and P.FlaskFor(slug)) or nil
    end
    out.sockets[1] = { kind = "flask", need = want.flask, on = flaskOn, have = fhave, id = fid }
    -- elixirs: what's on first, then the best of what's in your bags that stacks with it
    local useful = FT.Memory.UsefulStats(slug, class)
    local cands, seen = {}, {}
    for _, id in ipairs(onIds) do if P.elixirs[id] and not seen[id] then seen[id] = true; cands[#cands + 1] = { id = id, stats = P.elixirs[id], on = true } end end
    local bagList = {}
    for id, stats in pairs(P.elixirs) do
        if not seen[id] then local n = Count(id); if n > 0 then bagList[#bagList + 1] = { id = id, stats = stats, n = n } end end
    end
    table.sort(bagList, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
    for _, x in ipairs(bagList) do cands[#cands + 1] = x end
    local _, ids = FT.Memory.CountElixirs(cands, useful)
    local picked = {}
    for _, id in ipairs(ids or {}) do
        local on = false
        for _, x in ipairs(onIds) do if x == id then on = true end end
        picked[#picked + 1] = { id = id, on = on }
    end
    table.sort(picked, function(a, b) if a.on ~= b.on then return a.on end return a.id < b.id end)
    -- empty sockets suggest your spec's best (from the bag list)
    local sugg = {}
    for _, c in ipairs(P.ForSpec(slug or "")) do if c.kind == "elixir" then sugg[#sugg + 1] = c.id end end
    -- (Update 15) one elixir socket (P.need.elixir: Jay, Dec 11)
    for i = 1, P.need.elixir do
        local x = picked[i]
        if x then
            out.sockets[1 + i] = { kind = "elixir", need = true, on = x.on, have = Count(x.id), id = x.id }
        else
            local s
            for _, id in ipairs(sugg) do
                local used = false
                for _, y in ipairs(picked) do if y.id == id then used = true end end
                for j = 1, i - 1 do if out.sockets[1 + j] and out.sockets[1 + j].id == id then used = true end end
                if not used then s = id break end
            end
            out.sockets[1 + i] = { kind = "elixir", need = true, on = false, have = 0, id = s }
        end
    end
    -- food
    local food, fdh = nil, 0
    for _, c in ipairs(P.ForSpec(slug or "")) do if c.kind == "food" then local n = Count(c.id); if n > 0 then food, fdh = c.id, n end; food = food or c.id end end
    if fdh == 0 then for _, id in ipairs(C.FOODS) do local n = Count(id); if n > 0 then food, fdh = id, n break end end end
    out.sockets[#out.sockets + 1] = { kind = "food", need = true, on = foodOn, have = fdh, id = food }
    -- (Update 14) a Blasted Lands buff (any of the four; one at a time) and a weapon stone or oil, where the spec has one
    if want.blasted then
        local bid, bh = want.blasted, Count(want.blasted)
        if bh == 0 then for id in pairs(P.blasted) do local n = Count(id); if n > 0 then bid, bh = id, n break end end end
        out.sockets[#out.sockets + 1] = { kind = "blasted", need = true, on = blastedOn, have = bh, id = bid }
    end
    if want.imbue then
        local iid, ih = want.imbue, Count(want.imbue)
        if ih == 0 then for _, id in ipairs(P.imbues) do local n = Count(id); if n > 0 then iid, ih = id, n break end end end
        out.sockets[#out.sockets + 1] = { kind = "imbue", need = true, on = imbueOn, have = ih, id = iid }
    end
    -- a flask that isn't required goes to the optional row (since Update 15 every role needs one)
    if not want.flask then table.remove(out.sockets, 1) end
    -- ready right now (buffs, what the pull reads), and stocked (on, or in your bags)
    local now = FT.Memory.CheckMe and FT.Memory.CheckMe() or { ok = false }
    out.readyNow = now.ok and true or false
    local missing = {}
    -- (Update 15) stocked: one of each (Jay, Dec 11: one minimum, more adds nothing); P.need holds the numbers
    for _, s in ipairs(out.sockets) do
        s.want = P.need[s.kind] or 1
        if s.need and not s.on and (s.have or 0) < s.want then missing[#missing + 1] = s end
    end
    out.missing = missing
    out.stocked = #missing == 0
    -- the share of pulls: now, and after the next pull either way; and tonight's bonus either way
    local w = Weight("prep")
    local ok, n = C.PrepCounts(me)
    out.weight = w
    out.now = Pts(n > 0 and ok / n or nil, w)
    out.ifReady = Pts((ok + 1) / (n + 1), w)
    out.ifNot = Pts(ok / (n + 1), w)
    out.ok, out.n = ok, n
    local m = FT.Factors and FT.Factors.Mine and FT.Factors.Mine(me)
    out.full = m and m.full or 0
    out.half = FT.Score.Bonus({ gear = m and m.c and m.c.gear, prepped = false })
    out.tonight = m and m.c and m.c.prepped
    -- (Update 14) the rest of your spec's WoWSims list: optional, lit when it's in your bags
    out.optional = {}
    local taken = {}
    for _, s in ipairs(out.sockets) do if s.id then taken[s.id] = true end end
    for _, x in ipairs(FT.WowSims and FT.WowSims.Optional(slug, want.flask) or {}) do
        if not taken[x.id] then out.optional[#out.optional + 1] = { id = x.id, kind = x.kind, have = Count(x.id) } end
    end
    return out
end

-- to the nearest half (14.25 -> 14.5): slot counts read in halves
local function Half(x) return math.floor((x or 0) * 2 + 0.5) / 2 end
C.Half = Half
function C.HalfText(x)
    x = Half(x)
    return x % 1 == 0 and string.format("%d", x) or string.format("%.1f", x)
end

-- Gear and enchants: { total, weight, gear = { credits }, ench = { credits }, gearHave, gearOf, enchHave, enchOf, wins }
function C.Gear()
    local me = D.me or FT.Me()
    local ok, gp = pcall(FT.Factors.GearPoints, me)
    if not ok or not gp then return nil end
    local out = { total = gp.total or 0, weight = gp.weight or 0, per = gp.per or 0, gear = {}, ench = {}, wins = {} }
    local gh, go, eh, eo = 0, 0, 0, 0
    for _, r in ipairs(gp.rows or {}) do
        local cr = r.credit or 0
        if r.kind == "ench" then out.ench[#out.ench + 1] = cr; eh, eo = eh + cr, eo + 1
        else out.gear[#out.gear + 1] = cr; gh, go = gh + cr, go + 1 end
        local gain = (1 - cr) * (gp.per or 0)
        if gain > 0.05 then out.wins[#out.wins + 1] = { row = r, gain = gain } end
    end
    table.sort(out.wins, function(a, b)
        if math.abs(a.gain - b.gain) > 0.001 then return a.gain > b.gain end
        if (a.row.kind == "ench") ~= (b.row.kind == "ench") then return a.row.kind == "ench" end -- an enchant is the cheaper fix
        return tostring(a.row.slot) < tostring(b.row.slot)
    end)
    -- the order credits show in the strips: best first
    table.sort(out.gear, function(a, b) return a > b end)
    table.sort(out.ench, function(a, b) return a > b end)
    out.gearHave, out.gearOf, out.enchHave, out.enchOf = gh, go, eh, eo
    return out
end

-- the raid's "bring this too": a reminder, never points. { key, id, need, have } or nil
function C.RaidItem()
    if not (FT.Prep and FT.Prep.Settings) then return nil end
    local key = FT.Prep.NextKey and FT.Prep.NextKey()
    local zone, kind = FT.Instance()
    if kind == "raid" then key = Team.RaidKey(zone) or key end
    if not key then return nil end
    local st = FT.Prep.Settings(key)
    local id = st.school and P.protection[st.school]
    if not id then return nil end
    return { key = key, id = id, need = 2, have = Count(id) }
end

-- Refresh: read your gear and bags again, tell the officers, redraw
function C.Refresh()
    if FT.Advisor and FT.Advisor.CaptureGear then pcall(FT.Advisor.CaptureGear) end
    if FT.Prep and FT.Prep.SendStatus then pcall(FT.Prep.SendStatus, true) end
    C.scanned = FT.Time()
    FT.Fire("FT_CONTROL_CHANGED")
end
function C.When()
    local s = FT.Time() - (C.scanned or 0)
    if C.scanned == 0 or s < 60 then return L["just now"] end
    if s < 3600 then return string.format(L["%d min ago"], math.floor(s / 60)) end
    return string.format(L["%d h ago"], math.floor(s / 3600))
end

-- your bags, gear and buffs change: redraw (at most twice a second, never mid-fight work)
local soon
local function Soon()
    if soon then return end
    soon = true
    C_Timer.After(0.5, function()
        soon = false
        C.scanned = FT.Time()
        FT.Fire("FT_CONTROL_CHANGED")
    end)
end
for _, ev in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED" }) do FT.On(ev, Soon) end
-- (Update 8 bug check) your own buffs only: the game sends them for "player" alone (RegisterUnitEvent), so 40 raiders'
-- buffs don't each run a handler (as Logic5's casts and mana, Update 4.1)
local auraFrame = CreateFrame("Frame")
if auraFrame.RegisterUnitEvent then pcall(auraFrame.RegisterUnitEvent, auraFrame, "UNIT_AURA", "player")
else pcall(auraFrame.RegisterEvent, auraFrame, "UNIT_AURA") end
auraFrame:SetScript("OnEvent", function(_, _, unit) if unit == "player" then Soon() end end)
FT.On("PLAYER_LOGIN", function() C.scanned = FT.Time() end)
