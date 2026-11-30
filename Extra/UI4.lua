-- GHCLabs: the tabs that hold other pages, a row of buttons at the top, each page built inside the first time it's
-- shown.
--   Loot: Tonight (on a raid night the drops, before it who's next for every star item), Past nights, Rules.
--   My gear: Profile (with your raid prep), BiS.
--   Officer: Now (what needs you, with a count), Raiders (lists, cards and the roster), Loot table, Bank.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L

local PAD = 14

-- opts.resolve[k](): the page a button shows (Tonight shows Who's next before the raid); opts.alias[page] = button
local function Host(key, subs, first, opts)
    opts = opts or {}
    local P = {}
    FT.Pages[key] = P
    local current, forced
    local frames = {}
    local labels = {}
    for _, s in ipairs(subs) do labels[s[1]] = s[2] end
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
    -- k: a page (FT.Show asks for exactly it) or a button (the row: it may resolve to another page)
    function P.Pick(k, button)
        forced = nil
        local alias = opts.alias and opts.alias[k]
        if alias then current, forced = alias, k end
        for _, s in ipairs(subs) do
            if s[1] == k then
                current = k
                if not button and opts.resolve and opts.resolve[k] then forced = k end
            end
        end
        P.Show()
    end
    function P.Build(p)
        P.seg = UI.Segmented(p, subs, function(v) P.Pick(v, true) end, 26)
        P.seg:SetPoint("TOPLEFT", PAD, -PAD)
        P.body = CreateFrame("Frame", nil, p)
        P.body:SetPoint("TOPLEFT", 0, -(PAD + 30))
        P.body:SetPoint("BOTTOMRIGHT")
    end
    function P.Show()
        current = current or (first and first()) or subs[1][1]
        P.seg:SetValue(current)
        local page = forced or (opts.resolve and opts.resolve[current] and opts.resolve[current]()) or current
        local f = Sub(page)
        for k, fr in pairs(frames) do fr:SetShown(k == page) end
        local mod = FT.Pages[page]
        if mod and mod.Show then
            local ok, err = pcall(mod.Show, f)
            if not ok then geterrorhandler()(err) end
        end
        if P.OnShown then P.OnShown() end
    end
    function P.Dirty()
        for k in pairs(frames) do
            local mod = FT.Pages[k]
            if mod and mod.Dirty then mod.Dirty() end
        end
    end
    function P.Current() return forced or current end
    -- a button's words again ("Now · 3"): the row lays itself out again
    function P.Relabel(k, text)
        if not P.seg then return end
        local x = UI.Classic() and 0 or 2
        for _, b in ipairs(P.seg.buttons) do
            if b.value == k then b:SetLabel(text); b:FitText(18) end
            b:ClearAllPoints()
            b:SetPoint("LEFT", x, 0)
            x = x + b:GetWidth() + (UI.Classic() and 1 or 2)
        end
        P.seg:SetWidth(x)
    end
    return P
end

-- Loot opens on Tonight on a raid night (or a practice or test night), else on Past nights
local function LiveNight()
    local t = FT.Team.Tonight()
    return not FT.Data.live or (t and t.live and not t.empty) or (FT.Test and FT.Test.on)
end
-- every tab with pages inside, from the switchboard (Data/Extra3.lua: FT.LAYOUT.hosts)
local OPTS = {
    loot = { first = function() return LiveNight() and "tonight" or "history" end },
}
local hosts = {}
for _, key in ipairs(FT.LAYOUT.tabs) do
    local subs0, subs = FT.LAYOUT.hosts[key], nil
    if subs0 then
        subs = {}
        for _, s in ipairs(subs0) do
            local need = FT.LAYOUT.needs and FT.LAYOUT.needs[s[1]]
            if not need or FT.Feature(need) then subs[#subs + 1] = s end
        end
    end
    if subs and #subs > 0 then
        local o = OPTS[key] or {}
        hosts[key] = Host(key, subs, o.first, o)
    end
end
local officer = hosts.officer or Host("officer", { { "oroster", L["Roster"] } })
local fixAt = 1
local build = officer.Build
function officer.Build(p)
    build(p)
    local bar = UI.Panel(p, "bg2", "line")
    bar:SetPoint("TOPLEFT", PAD, -(PAD + 32))
    bar:SetPoint("RIGHT", -PAD, 0)
    bar:SetHeight(UI.RowH(40))
    UI.SetTexColor(bar.bg, "gold", 0.16)
    bar.fix = UI.Button(bar, "", nil, 28, "primary")
    bar.fix:SetPoint("RIGHT", -8, 0)
    bar.more = UI.Button(bar, ">", 28, 28, "default", function() fixAt = fixAt + 1; officer.ShowFix() end)
    bar.more:SetPoint("RIGHT", bar.fix, "LEFT", -6, 0)
    bar.text = UI.Text(bar, 13, "text")
    bar.text:SetPoint("LEFT", 12, 0)
    bar.text:SetPoint("RIGHT", bar.more, "LEFT", -10, 0)
    officer.bar = bar
    bar:Hide()
end
function officer.ShowFix()
    local bar = officer.bar
    if not bar then return end
    local rows = FT.Now.Rows()
    local n = #rows
    bar:SetShown(n > 0)
    officer.body:ClearAllPoints()
    officer.body:SetPoint("TOPLEFT", 0, -(PAD + 30 + (n > 0 and (UI.RowH(40) + 8) or 0)))
    officer.body:SetPoint("BOTTOMRIGHT")
    if n == 0 then return end
    if fixAt > n then fixAt = 1 end
    local r = rows[fixAt]
    bar.more:SetShown(n > 1)
    UI.FitBits(bar.text, (n > 1 and FT.C("gold", string.format(L["%d of %d to fix"], fixAt, n)) .. "  ·  " or FT.C("gold", L["To fix"]) .. "  ·  ") .. (r.text or ""))
    bar.fix:SetShown(r.fix ~= nil)
    if r.fix then
        bar.fix:SetLabel(r.fix[1]); bar.fix:FitText(24)
        bar.fix.onClick = function() r.fix[2](); FT.Fire("FT_NOW_CHANGED"); officer.ShowFix() end
    end
end
function officer.OnShown() officer.ShowFix() end
function FT.Pages.officer.SetCount() if officer.bar and officer.bar:IsVisible() then officer.ShowFix() end end
FT.On("FT_NOW_CHANGED", function() if officer.bar and officer.bar:GetParent():IsVisible() then officer.ShowFix() end end)
