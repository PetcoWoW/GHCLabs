-- GHCLabs: a minimap button with the treasure chest (placed away from Wolf's). Click: the window.
-- Right-click: start or stop recording (v1.9, easier than /ghc record). Shift-right-click (officers): officer tools
-- on or off. Drag: move it around the minimap.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L

local ICON = FT.LOGO
local mb

local function Place()
    local a = math.rad(FT.S.minimapAngle or 265) -- not where Wolf (205) or Wolf Lab (235) sit
    local r = (Minimap:GetWidth() or 140) / 2 + 8
    mb:ClearAllPoints()
    mb:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function Build()
    mb = CreateFrame("Button", "GHCLabsMinimapButton", Minimap)
    mb:SetSize(31, 31)
    mb:SetFrameStrata("MEDIUM")
    mb:SetFrameLevel(8)
    mb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mb:RegisterForDrag("LeftButton")
    mb:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local bg = mb:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(22, 22)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetPoint("CENTER")
    local icon = mb:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetTexture(ICON)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if icon.SetMask then icon:SetMask("Interface\\CharacterFrame\\TempPortraitAlphaMask") end
    icon:SetPoint("CENTER")
    local border = mb:CreateTexture(nil, "OVERLAY")
    border:SetSize(52, 52)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")
    mb:SetScript("OnClick", function(_, button)
        if button == "RightButton" and not (IsShiftKeyDown and IsShiftKeyDown()) then
            -- (v1.9) the recorder on or off
            if FT.Rec and FT.Rec.Locked and FT.Rec.Locked() then
                FT.Print(L["this records the guild test on its own until Dec 17 and stops by itself. Nothing to do."])
            elseif FT.Rec then if FT.Rec.On() then FT.Rec.Stop() else FT.Rec.Start() end end
            if GameTooltip:IsOwned(mb) then mb:GetScript("OnEnter")(mb) end
        elseif button == "RightButton" then
            -- officers: their tools on or off (raiders have nothing to switch)
            if FT.Officers.IsMe() then
                FT.SetView(FT.state.tools and "raider" or "officer")
                FT.Print(FT.state.tools and L["officer tools on."] or L["officer tools off: you see what raiders see."])
            end
        else
            FT.Toggle()
        end
    end)
    mb:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            if mx and px and s and s > 0 then
                FT.S.minimapAngle = math.deg(math.atan2(py / s - my, px / s - mx))
                Place()
            end
        end)
    end)
    mb:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    mb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(L["GHCLabs"], 1, 0.82, 0)
        GameTooltip:AddLine(L["Get Some Help's loot addon."], 0.8, 0.8, 0.8)
        if FT.Rec and FT.Rec.On() then GameTooltip:AddLine(L["Recording now."], 1, 0.19, 0.19) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Click: open"], 0.6, 0.6, 0.6)
        if FT.Rec and FT.Rec.On() then
            GameTooltip:AddLine(L["Right-click: stop recording"], 1, 0.19, 0.19)
        else
            GameTooltip:AddLine(L["Right-click: start recording"], 0.6, 0.6, 0.6)
        end
        if FT.Officers.IsMe() then
            GameTooltip:AddLine(FT.state.tools and L["Shift-right-click: officer tools off"] or L["Shift-right-click: officer tools on"], 0.6, 0.6, 0.6)
        end
        GameTooltip:AddLine(L["Drag: move it"], 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    mb:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

FT.On("PLAYER_LOGIN", function()
    if not (FT.S and Minimap) then return end
    if not mb then Build() end
    Place()
    mb:Show()
end)
