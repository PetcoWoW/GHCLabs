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

-- Tonight: the drops on a raid night (or a practice or test night), else who's next
local function NightPage()
    local t = FT.Team.Tonight()
    if not FT.Data.live or (t and t.live and not t.empty) or (FT.Test and FT.Test.on) then return "tonight" end
    return "next"
end
Host("loot", { { "tonight", L["Tonight"] }, { "history", L["Past nights"] }, { "rules", L["How it works"] } }, nil,
    { resolve = { tonight = NightPage }, alias = { next = "tonight" } })
Host("gear", { { "profile", L["Profile"] }, { "bis", L["BiS"] } })
local officer = Host("officer", { { "now", L["Now"] }, { "oraiders", L["Raiders"] }, { "table", L["Loot table"] }, { "bank", L["Bank"] } })
local lastCount
function FT.Pages.officer.SetCount(n)
    if n == lastCount then return end
    lastCount = n
    officer.Relabel("now", n and n > 0 and string.format(L["Now  ·  %d"], n) or L["Now"])
end
function officer.OnShown() FT.Pages.officer.SetCount(FT.Now.Count()) end
