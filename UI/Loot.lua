-- GHCLabs: Loot. One tab for everything about items: Tonight (the raid-night screen), Loot tables (what we've seen
-- drop, and the sample raids) and History (every award and why, and attendance). Each is its own page, built inside
-- this one.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L

local P = {}
FT.Pages.loot = P

local PAD = 14
local SUBS = { { "tonight", L["Tonight"] }, { "table", L["Loot tables"] }, { "history", L["History"] } }
local current = "tonight"
local frames = {}

local function Sub(key)
    local f = frames[key]
    if f then return f end
    f = CreateFrame("Frame", nil, P.body)
    f:SetAllPoints()
    frames[key] = f
    local mod = FT.Pages[key]
    if mod and mod.Build then
        local ok, err = pcall(mod.Build, f)
        if not ok then geterrorhandler()(err) end
    end
    return f
end

function P.Pick(key)
    current = key
    P.Show()
end

function P.Build(p)
    P.seg = UI.Segmented(p, SUBS, function(v) P.Pick(v) end, 26)
    P.seg:SetPoint("TOPLEFT", PAD, -PAD)
    P.body = CreateFrame("Frame", nil, p)
    P.body:SetPoint("TOPLEFT", 0, -(PAD + 30))
    P.body:SetPoint("BOTTOMRIGHT")
end

function P.Show()
    P.seg:SetValue(current)
    local f = Sub(current)
    for k, fr in pairs(frames) do fr:SetShown(k == current) end
    local mod = FT.Pages[current]
    if mod and mod.Show then
        local ok, err = pcall(mod.Show, f)
        if not ok then geterrorhandler()(err) end
    end
end

function P.Dirty()
    for k in pairs(frames) do
        local mod = FT.Pages[k]
        if mod and mod.Dirty then mod.Dirty() end
    end
end
