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
local ELIXIR_EXTRA = { [12451] = true, [12460] = true, [8410] = true, [8412] = true, [8423] = true, [12820] = true, [246948] = true }
function WS.Consumes(slug)
    local s = DATA[slug or ""]
    local c = s and s.consumes
    if not c then return nil end
    local out = { flask = {}, elixir = {}, food = {}, potion = {} }
    for _, id in ipairs(c.flask or {}) do out.flask[#out.flask + 1] = id end
    for _, id in ipairs(c.elixir or {}) do out.elixir[#out.elixir + 1] = id end
    for _, id in ipairs(c.extra or {}) do if ELIXIR_EXTRA[id] then out.elixir[#out.elixir + 1] = id end end
    for _, id in ipairs(c.food or {}) do out.food[#out.food + 1] = id end
    for _, id in ipairs(c.potion or {}) do out.potion[#out.potion + 1] = id end
    return out
end
