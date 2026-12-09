-- GHCLabs (Update 9): WoWSims first. The class Discords' sims (Extra/Spare11.lua, read daily by tools/wowsims/fetch.py)
-- go ahead of MythicSim's wherever WoWSims has them (Jay, Dec 9): the stat weights (upgrades, hybrid pools), the BiS
-- pick per slot (counts as BiS, and is the bar Gear and enchants measures against), the enchant per slot, the talent
-- build (MythicSim's stays beside it to compare) and the consumables (the prep list's picks). wowtbc.gg's lists stay
-- as the reference for second and third picks.
local ADDON, FT = ...
local L = FT.L

local WS = {}
FT.WowSims = WS
local DATA = FT.WowSimsData and FT.WowSimsData.specs or {}

---------------------------------------------------------------------------
-- (Update 14) specs we don't carry: gone from every list, and anyone on one moves to its replacement (Jay: Survival
-- is weave only; melee hunter builds are pointless). The data robots drop them too; this covers copies of older data.
---------------------------------------------------------------------------
local RETIRED = { ["survival-melee-hunter"] = "survival-hunter" }
FT.RETIRED_SPECS = RETIRED
local function Retire()
    local B = FT.BiSData
    if B then
        if B.specs then for i = #B.specs, 1, -1 do if RETIRED[B.specs[i][1]] then table.remove(B.specs, i) end end end
        for _, k in ipairs({ "lists", "enchants" }) do if B[k] then for s in pairs(RETIRED) do B[k][s] = nil end end end
    end
    local S = FT.SimData
    if S then for _, k in ipairs({ "weights", "bis", "talents" }) do if S[k] then for s in pairs(RETIRED) do S[k][s] = nil end end end end
    if FT.PREP and FT.PREP.specs then for s in pairs(RETIRED) do FT.PREP.specs[s] = nil end end
    for s in pairs(RETIRED) do DATA[s] = nil end
end
Retire()
function WS.Retired(slug) return slug and RETIRED[slug] or nil end
function WS.MoveRetired()
    if FT.S and RETIRED[FT.S.mySpec or ""] then FT.S.mySpec = RETIRED[FT.S.mySpec] end
    if FT.S and RETIRED[FT.S.bisSpec or ""] then FT.S.bisSpec = RETIRED[FT.S.bisSpec] end
    for _, r in pairs(FT.db and FT.db.roster or {}) do if type(r) == "table" and RETIRED[r.spec or ""] then r.spec = RETIRED[r.spec] end end
end
FT.On("PLAYER_LOGIN", function() WS.MoveRetired() end)

function WS.Spec(slug) return DATA[slug or ""] end
function WS.Pick(slug, slotName) local s = DATA[slug or ""]; return s and s.gear and s.gear[slotName] end
function WS.Enchant(slug, slotName) local s = DATA[slug or ""]; local e = s and s.enchants and s.enchants[slotName]; return e and e[1], e and e[2] end
function WS.Link(slug) local s = DATA[slug or ""]; return s and s.link, s and s.preset end

-- "053303102-055030110051212151-01" -> "17/31/3"
local function Split(str)
    local out = {}
    for tree in (tostring(str) .. "-"):gmatch("([^-]*)-") do
        local n = 0
        for d in tree:gmatch("%d") do n = n + tonumber(d) end
        out[#out + 1] = n
    end
    while #out < 3 do out[#out + 1] = 0 end
    return table.concat(out, "/", 1, 3)
end
WS.Split = Split

-- lay WoWSims over MythicSim (once, at load: everything reads FT.SimData when it needs it)
local function Overlay()
    local S = FT.SimData
    if not S then return end
    S.weights, S.bis, S.talents = S.weights or {}, S.bis or {}, S.talents or {}
    S.mythic = S.mythic or { weights = {}, bis = {}, talents = {} }
    for slug, s in pairs(DATA) do
        if s.weights then
            S.mythic.weights[slug] = S.weights[slug]
            S.weights[slug] = { dps = s.weights, ref = L["WoWSims"], from = "WoWSims" }
        end
        if s.gear then
            S.mythic.bis[slug] = S.bis[slug]
            local b = {}
            for k, v in pairs(S.bis[slug] or {}) do b[k] = v end
            for k, v in pairs(s.gear) do b[k] = v end
            S.bis[slug] = b
        end
        if s.talents then
            local old = S.talents[slug]
            S.mythic.talents[slug] = old
            local t = {}
            for k, v in pairs(old or {}) do t[k] = v end
            t.string, t.split, t.from = s.talents, Split(s.talents), "WoWSims"
            t.mythicString, t.mythicSplit = old and old.string, old and old.split
            -- MythicSim's key talents only name its own build
            if not (old and old.string == s.talents) then t.key = {} end
            S.talents[slug] = t
        end
    end
end
Overlay()

-- the prep list's picks for a spec: WoWSims' flask, elixirs (and the elixir-like extras: Juju, R.O.I.D.S.,
-- Firewater), food and potions; nil when WoWSims has no consumables for it
function WS.Consumes(slug)
    local s = DATA[slug or ""]
    local c = s and s.consumes
    if not c then return nil end
    local out = { flask = {}, elixir = {}, food = {}, potion = {} }
    for _, id in ipairs(c.flask or {}) do out.flask[#out.flask + 1] = id end
    for _, id in ipairs(c.elixir or {}) do out.elixir[#out.elixir + 1] = id end
    -- (Update 14) Jujus and the other extras aren't suggested as one of the two elixirs (Jay: optional); one up at a pull
    -- still counts by the stacking rule (FT.Memory.CountElixirs)
    for _, id in ipairs(c.food or {}) do out.food[#out.food + 1] = id end
    for _, id in ipairs(c.potion or {}) do out.potion[#out.potion + 1] = id end
    return out
end

-- (Update 14) everything else on the spec's WoWSims list: good to have, never points (Jay, Dec 9). A DPS flask, the
-- elixirs past the two that count, every extra (Jujus, sappers, the Blasted Lands buffs), potions, runes and tea,
-- explosives, weapon stones, oils and poisons. Each { id, kind }, in that order, no repeats.
local DARK_RUNE, DEMONIC_RUNE = 20520, 12662
function WS.Optional(slug, flaskCounts)
    local s = DATA[slug or ""]
    local c = s and s.consumes
    if not c then return {} end
    local out, seen = {}, {}
    local function Add(id, kind) if id and not seen[id] then seen[id] = true; out[#out + 1] = { id = id, kind = kind } end end
    if not flaskCounts then for _, id in ipairs(c.flask or {}) do Add(id, "flask") end end
    for _, id in ipairs(c.elixir or {}) do Add(id, "elixir") end
    for _, k in ipairs({ "extra", "potion", "conjured", "explosive", "imbue" }) do
        for _, id in ipairs(c[k] or {}) do
            Add(id, k)
            if id == DEMONIC_RUNE then Add(DARK_RUNE, k) end
        end
    end
    return out
end
