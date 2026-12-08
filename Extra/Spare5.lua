-- GHCLabs (Update 3): festive touches for Winter Veil. A Santa hat on the logo, a candy-cane stripe under the
-- header, a few snowflakes drifting in it while the window is open, and a present by your wins ("Merry loot!").
-- On by itself Dec 15 to Jan 2; Settings: Auto, On or Off, and Snow. Nothing pops up and nothing makes a sound.
-- Only the game's own art (item icons), so nothing new to load.
local ADDON, FT = ...
local UI = FT.UI

local F = {}
FT.Festive = F

local HAT, PRESENT = 21524, 21310   -- Red Winter Hat, Gaily Wrapped Present (their icons)
local function Icon(id, fallback)
    local f = C_Item and C_Item.GetItemIconByID or GetItemIcon
    local ok, icon = pcall(f or function() end, id)
    return (ok and icon) or fallback
end

function F.InSeason(t)
    local d = date("*t", t or FT.Time())
    return (d.month == 12 and d.day >= 15) or (d.month == 1 and d.day <= 2)
end
function F.On()
    local s = FT.S and FT.S.festive
    if s == false then return false end
    if s == true then return true end
    return F.InSeason()
end
-- a present in a line of text
function F.Present(size)
    local icon = Icon(PRESENT, "Interface\\Icons\\INV_Misc_Gift_02")
    return string.format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t", tostring(icon), size or 12, size or 12)
end

local made
local function Make()
    local L = FT.Lab
    if made or not (L and L.header and L.logo) then return made end
    local h = L.header
    made = {}
    -- the hat, tilted on the logo's corner
    -- (Update 4) Cozy classic's crest stands over the window's corner: the hat goes on it, bigger
    local onCrest = UI.Parch and UI.Parch()
    local hatHost = h
    if onCrest then
        hatHost = CreateFrame("Frame", nil, L.logo)
        hatHost:SetAllPoints(L.logo)
        hatHost:SetFrameLevel(L.logo:GetFrameLevel() + 5)
    end
    local hat = hatHost:CreateTexture(nil, "OVERLAY", nil, 7)
    hat:SetSize(UI.Size(onCrest and 26 or 16), UI.Size(onCrest and 26 or 16))
    hat:SetPoint("CENTER", L.logo, "TOPLEFT", onCrest and 8 or 3, onCrest and -6 or -1)
    hat:SetTexture(Icon(HAT, "Interface\\Icons\\INV_Misc_Gift_01"))
    hat:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if hat.SetRotation then pcall(hat.SetRotation, hat, 0.35) end
    made.hat = hat
    -- the candy-cane stripe: red and cream along the header's bottom edge
    local stripe = CreateFrame("Frame", nil, h)
    stripe:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, 1)
    stripe:SetPoint("TOPRIGHT", h, "BOTTOMRIGHT", 0, 1)
    stripe:SetHeight(3)
    stripe.segs = {}
    stripe:SetScript("OnSizeChanged", function(self, w)
        local n = math.min(240, math.ceil((w or 0) / 8))
        for i = 1, n do
            local t = self.segs[i]
            if not t then
                t = self:CreateTexture(nil, "ARTWORK")
                t:SetColorTexture(i % 2 == 1 and 0.78 or 0.95, i % 2 == 1 and 0.19 or 0.91, i % 2 == 1 and 0.23 or 0.81, 1)
                self.segs[i] = t
            end
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", (i - 1) * 8, 0)
            t:SetSize(8, 3)
            t:Show()
        end
        for i = n + 1, #self.segs do self.segs[i]:Hide() end
    end)
    made.stripe = stripe
    -- four snowflakes, falling through the header on a loop (the game animates them: no code each frame)
    made.snow = {}
    local spots = { 0.30, 0.52, 0.71, 0.88 }
    for i, x in ipairs(spots) do
        local f = h:CreateTexture(nil, "OVERLAY")
        f:SetColorTexture(1, 1, 1, 0.6)
        f:SetSize(3, 3)
        f.x = x
        local ag = f:CreateAnimationGroup()
        ag:SetLooping("REPEAT")
        local move = ag:CreateAnimation("Translation")
        move:SetOffset(-6, -46)
        move:SetDuration(7)
        move:SetStartDelay((i - 1) * 1.7)
        local fade = ag:CreateAnimation("Alpha")
        fade:SetFromAlpha(0.7)
        fade:SetToAlpha(0)
        fade:SetDuration(7)
        fade:SetStartDelay((i - 1) * 1.7)
        f.ag = ag
        made.snow[i] = f
    end
    return made
end

local last
function F.Refresh(force)
    local m = Make()
    if not m then return end
    local on = F.On()
    local snowOn = on and (FT.S and FT.S.snow ~= false) and true or false
    local w0 = FT.Lab.header:GetWidth() or 800
    -- (Update 3) opening a page costs nothing unless festive changed: only then is the window redrawn
    local look = tostring(on) .. "/" .. tostring(snowOn)
    local state = look .. "/" .. math.floor(w0)
    if last and state == last.state and not force then return end
    local changed = last and look ~= last.look
    last = { state = state, look = look }
    m.hat:SetShown(on)
    m.stripe:SetShown(on)
    if FT.Lab.headerLine then FT.Lab.headerLine:SetShown(not on) end
    local w = FT.Lab.header:GetWidth() or 800
    local snow = on and (FT.S and FT.S.snow ~= false)
    for _, f in ipairs(m.snow) do
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", FT.Lab.header, "TOPLEFT", math.floor(w * f.x), -2)
        f:SetShown(snow and true or false)
        if snow then if not f.ag:IsPlaying() then f.ag:Play() end else f.ag:Stop() end
    end
    if (changed or force) and FT.RefreshAll then pcall(FT.RefreshAll) end
end

-- when the window opens (and once it exists)
FT.On("PLAYER_LOGIN", function() C_Timer.After(1, function() pcall(F.Refresh) end) end)
local show0 = FT.Show
function FT.Show(...)
    local r = show0(...)
    if not made or (FT.Lab.header and FT.Lab.header:IsVisible()) then pcall(F.Refresh) end
    return r
end
