-- GHCLabs: the tabs that hold other pages. Loot (Items, Tonight, Past nights, How it works), My gear (Profile,
-- BiS, Raid prep) and Officer (Calls, Lists, Loot table, Advisor, Raiders, Week): a row of buttons at the top,
-- each page built inside the first time it's shown.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L

local PAD = 14

local function Host(key, subs, first)
    local P = {}
    FT.Pages[key] = P
    local current
    local frames = {}
    local function Sub(k)
        local f = frames[k]
        if f then return f end
        f = CreateFrame("Frame", nil, P.body)
        f:SetAllPoints()
        frames[k] = f
        local mod = FT.Pages[k]
        if mod and mod.Build then
            local ok, err = pcall(mod.Build, f)
            if not ok then geterrorhandler()(err) end
        end
        return f
    end
    function P.Pick(k)
        for _, s in ipairs(subs) do if s[1] == k then current = k end end
        P.Show()
    end
    function P.Build(p)
        P.seg = UI.Segmented(p, subs, function(v) P.Pick(v) end, 26)
        P.seg:SetPoint("TOPLEFT", PAD, -PAD)
        P.body = CreateFrame("Frame", nil, p)
        P.body:SetPoint("TOPLEFT", 0, -(PAD + 30))
        P.body:SetPoint("BOTTOMRIGHT")
    end
    function P.Show()
        current = current or (first and first()) or subs[1][1]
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
    function P.Current() return current end
    return P
end

-- Loot opens on tonight's drops on a raid night
Host("loot", { { "next", L["Who's next"] }, { "tonight", L["Tonight"] }, { "history", L["Past nights"] }, { "rules", L["How it works"] } }, function()
    local t = FT.Team.Tonight()
    return (t and t.live and not t.empty) and "tonight" or "next"
end)
Host("gear", { { "profile", L["Profile"] }, { "bis", L["BiS"] }, { "prep", L["Raid prep"] } })
Host("officer", { { "calls", L["Calls"] }, { "olists", L["Lists"] }, { "table", L["Loot table"] }, { "advisor", L["Advisor"] }, { "oraiders", L["Raiders"] }, { "week", L["Week"] } })
