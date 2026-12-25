-- GHCLabs (Update 19): the mug. Jay, Dec 15: "instead of it impacting the loot screen... a little icon pops up, like
-- that little beer mug... in the corner somewhere". The game's own loot frames stay vanilla.
--   Officers: a raid epic in their master loot puts the mug up with a count. Its click opens the roll card
--   (Extra/UI11.lua): the advisor's shortlist, Start roll (one raid warning, Extra/Logic21.lua), the rolls, Give.
--   Raiders: no mug until an officer starts a roll. Then it shows up for everyone, glowing for the ones on the roll;
--   its card says who's rolling and why, and for the ones on it their bonus and the rolls as they come in.
--   Group loot: the mug gives advice only (who it's best for); the game's Need / Greed works as normal.
--   Nothing in chat, no sound. Drag it anywhere: it remembers.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local ML = FT.ML

local MUG = {}
FT.Mug = MUG

local mug, card
local SIZE, CW, PAD = 40, 300, 12

-- what the mug holds: { pending = officers' master-loot drops, watch = a roll that's on, advice = group-loot drops }
function MUG.Items()
    local out = { pending = {}, advice = {} }
    if FT.Officers.IsMe() and ML then out.pending = ML.Pending() end
    out.watch = ML and ML.watch or nil
    local now = FT.Time()
    for _, e in ipairs(FT.LootWin and FT.LootWin.list or {}) do
        if not e.open and (e.ends or 0) > now and not e.gameTook then out.advice[#out.advice + 1] = e end
    end
    return out
end
function MUG.Count(it)
    it = it or MUG.Items()
    return #it.pending + #it.advice + (it.watch and 1 or 0)
end

local function SavePos(f)
    local point, _, rel, x, y = f:GetPoint(1)
    FT.db.mugPos = { point = point, rel = rel, x = x, y = y }
end
local function Place(f)
    f:ClearAllPoints()
    local p = FT.db and FT.db.mugPos
    if p and p.point then f:SetPoint(p.point, UIParent, p.rel or p.point, p.x or 0, p.y or 0)
    else f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -230, -40) end
end

local function BuildMug()
    mug = CreateFrame("Button", "GHCLabsMug", UIParent)
    mug:SetSize(SIZE, SIZE)
    mug:SetFrameStrata("MEDIUM")
    mug:SetMovable(true)
    mug:SetClampedToScreen(true)
    mug:RegisterForDrag("LeftButton")
    mug:RegisterForClicks("LeftButtonUp")
    mug:SetScript("OnDragStart", function(self) self:StartMoving() end)
    mug:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePos(self) end)
    mug.glow = UI.Tex(mug, "BACKGROUND", "accent", 0.35)
    mug.glow:SetPoint("TOPLEFT", -4, 4)
    mug.glow:SetPoint("BOTTOMRIGHT", 4, -4)
    mug.bg = UI.Tex(mug, "BORDER", "bg1", 0.95)
    mug.bg:SetAllPoints()
    UI.Border(mug, "accent", 0.9)
    mug.icon = mug:CreateTexture(nil, "ARTWORK")
    mug.icon:SetPoint("TOPLEFT", 3, -3)
    mug.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    mug.icon:SetTexture(FT.LOGO)
    mug.badge = CreateFrame("Frame", nil, mug)
    mug.badge:SetSize(18, 18)
    mug.badge:SetPoint("TOPRIGHT", 7, 7)
    mug.badge.bg = UI.Tex(mug.badge, "BACKGROUND", "down", 1)
    mug.badge.bg:SetAllPoints()
    mug.badge.n = UI.Text(mug.badge, 11, "bg0", "CENTER")
    mug.badge.n:SetPoint("CENTER", 0, 0)
    mug:SetScript("OnClick", function() MUG.Click() end)
    mug:SetScript("OnEnter", function(self)
        local it = MUG.Items()
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:AddLine("GHCLabs", 0.94, 0.73, 0.04)
        if #it.pending > 0 then GameTooltip:AddLine(string.format(#it.pending == 1 and L["%d drop waiting for a roll"] or L["%d drops waiting for a roll"], #it.pending), 1, 1, 1) end
        if it.watch then GameTooltip:AddLine(it.watch.mine and L["You're on the roll: type /roll"] or L["A roll is on"], 1, 1, 1) end
        if #it.advice > 0 then GameTooltip:AddLine(L["Who the advisor would give it to"], 1, 1, 1) end
        GameTooltip:AddLine(L["Click to open. Drag to move."], 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    mug:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mug:SetScale(FT.S.scale or 1)
    Place(mug)
    mug:Hide()
end

---------------------------------------------------------------------------
-- the card: a roll that's on (raiders), and the group-loot advice
---------------------------------------------------------------------------
local lines = {}
local function Line(i)
    local fs = lines[i]
    if not fs then fs = UI.Text(card, 12, "text"); lines[i] = fs end
    return fs
end
local icons = {}
local function IconAt(i)
    local ic = icons[i]
    if not ic then ic = UI.Icon(card, 28); icons[i] = ic end
    return ic
end
local function BuildCard()
    card = CreateFrame("Frame", "GHCLabsMugCard", UIParent, BackdropTemplateMixin and "BackdropTemplate" or UI.EdgeTemplate())
    card:SetFrameStrata("HIGH")
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    card:SetWidth(CW)
    UI.Skin(card, "popup", "bg1")
    card.x = UI.CloseButton(card, function() card:Hide() end, 22)
    card.x:SetPoint("TOPRIGHT", -4, -4)
    card:SetScale(FT.S.scale or 1)
    card:Hide()
end


-- the advisor's best few for a group-loot drop: "Skitty", "+14% upgrade · BiS"
function MUG.Advice(id)
    local ok, rank = pcall(FT.Advisor.Rank, id)
    if not ok or type(rank) ~= "table" then return {} end
    -- (Update 21) the same shortlist master loot would roll: they should Need. The officer's call: its best guess
    local out = { officer = rank.officer, guess = rank.guess }
    for _, c in ipairs(rank) do
        if #out >= 5 then break end
        if c.onList or (rank.officer and c.who == rank.guess) then out[#out + 1] = { who = c.who, why = FT.Advisor.Why(c) } end
    end
    return out
end

function MUG.DrawCard()
    if not (card and card:IsShown()) then return end
    local it = MUG.Items()
    local n, k, y = 0, 0, -PAD
    local W = CW - 2 * PAD
    local function Put(text, color, size, gap)
        n = n + 1
        local fs = Line(n)
        fs:SetFont(UI.FONT, UI.Size(size or 12), "")
        if fs.SetWordWrap then fs:SetWordWrap(true) end
        UI.SetTextColor(fs, color or "text")
        local h = UI.Wrap(fs, text, W)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, y)
        fs:Show()
        y = y - h - (gap or 4)
    end
    local function Item(id, sub)
        k = k + 1
        local ic = IconAt(k)
        ic:SetItem(id)
        ic:ClearAllPoints()
        ic:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, y)
        ic:Show()
        n = n + 1
        local fs = Line(n)
        fs:SetFont(UI.FONT, UI.Size(14), "")
        UI.SetTextColor(fs, "purple")
        fs:SetWidth(W - 36)
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        fs:SetText(FT.ItemText(id))
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", card, "TOPLEFT", PAD + 36, y - 1)
        fs:Show()
        n = n + 1
        local s2 = Line(n)
        s2:SetFont(UI.FONT, UI.Size(11), "")
        UI.SetTextColor(s2, "muted")
        s2:SetWidth(W - 36)
        if s2.SetWordWrap then s2:SetWordWrap(false) end
        s2:SetText(sub or "")
        s2:ClearAllPoints()
        local h1 = UI.Size(14) + 2
        s2:SetPoint("TOPLEFT", card, "TOPLEFT", PAD + 36, y - 1 - h1)
        s2:Show()
        y = y - math.max(28, h1 + UI.Size(11) + 4) - 8
    end
    local w = it.watch
    if w then
        Item(w.id, w.pvp and L["PvP roll · no bonuses"] or L["Master loot roll"])
        if w.mine then
            Put(L["You're on the roll. Type /roll"], "accent", 14)
            if not w.pvp and (w.myBonus or 0) > 0 then
                local m = FT.Factors and FT.Factors.Mine and FT.Factors.Mine(FT.Me())
                Put(string.format(L["Your bonus: +%d (prep +%d, gear +%d)"], w.myBonus, m and m.prep or 0, m and m.gear or 0), "text")
            end
            local rows = {}
            for _, who in ipairs(w.names) do
                local r = w.rolls[who]
                rows[#rows + 1] = { who = who, roll = r, total = r and (r + (w.bonus[who] or 0)) or nil }
            end
            table.sort(rows, function(a, b) return (a.total or -1) > (b.total or -1) end)
            for _, r in ipairs(rows) do
                local me = r.who == FT.Me()
                local txt = FT.Name(r.who) .. (me and FT.C("muted", " " .. L["(you)"]) or "") .. "   "
                    .. (r.roll and (FT.C("muted", tostring(r.roll) .. " + " .. tostring(w.bonus[r.who] or 0) .. " = ") .. FT.C("accent", tostring(r.total))) or FT.C("dim", L["not rolled yet"]))
                Put(txt, "text", 12, 3)
            end
        else
            Put(string.format(L["Rolling: %s"], table.concat(w.names, ", ")), "text")
            Put(w.pvp and L["A PvP roll: open to every spec that uses its stats."]
                or string.format(L["Why them: it's a real upgrade for them (half the biggest or more). Each roll gets +%d if prepared tonight and up to +%d for gear."], ML.PREP or 20, ML.GEAR or 20), "muted")
            Put(L["Not on it? It's a smaller upgrade for you, or you won in the last 2 raid nights."], "dim")
        end
        y = y - 6
    end
    for i, e in ipairs(it.advice) do
        if i > 3 then break end
        Item(e.id, L["Group loot · advice only"])
        local best = MUG.Advice(e.id)
        if #best == 0 then
            Put(L["Nobody here it's an upgrade for: anyone can roll."], "muted")
        else
            local names = {}
            for _, b in ipairs(best) do names[#names + 1] = b.who end
            if best.officer then
                Put(string.format(L["Not sure who it's for: %s. Best guess: %s."], FT.Advisor.UnsureWords(best.officer), best.guess or "?"), "gold", 13)
            else
                Put(string.format(#names == 1 and L["It's for: %s"] or L["Should Need: %s"], table.concat(names, ", ")), "accent", 13)
            end
            for _, b in ipairs(best) do Put(FT.Name(b.who) .. "  " .. FT.C("muted", b.why), "text", 12, 3) end
        end
        Put(L["The game's own Need / Greed works as normal."], "dim")
        y = y - 6
    end
    if not w and #it.advice == 0 then Put(L["Nothing to roll right now."], "muted") end
    for i = n + 1, #lines do lines[i]:Hide() end
    for i = k + 1, #icons do icons[i]:Hide() end
    card:SetHeight(-y + PAD - 4)
    card:ClearAllPoints()
    if mug then card:SetPoint("TOPRIGHT", mug, "BOTTOMRIGHT", 0, -6) else card:SetPoint("CENTER") end
end

function MUG.Click()
    local it = MUG.Items()
    -- officers with a drop waiting: the roll card
    if #it.pending > 0 then
        if card then card:Hide() end
        ML.Toggle()
        return
    end
    if not card then BuildCard() end
    if card:IsShown() then card:Hide() return end
    card:Show()
    MUG.DrawCard()
end

function MUG.Draw()
    if not FT.db then return end
    local it = MUG.Items()
    local count = MUG.Count(it)
    if count == 0 then
        if mug then mug:Hide() end
        if card then card:Hide() end
        return
    end
    if not mug then BuildMug() end
    mug.badge:SetShown(count > 1 or #it.pending > 0)
    mug.badge.n:SetText(tostring(count))
    mug.glow:SetShown(it.watch and it.watch.mine or false)
    mug:Show()
    MUG.DrawCard()
end
MUG.Frame = function() return mug end
MUG.Card = function() return card end
function MUG.Reset() if FT.db then FT.db.mugPos = nil end if mug then Place(mug) end end

for _, ev in ipairs({ "FT_ML", "FT_ML_WATCH", "FT_ML_GIVEN", "FT_LOOTWIN", "FT_MUG", "FT_DB_READY" }) do
    FT.On(ev, function() MUG.Draw() end)
end
