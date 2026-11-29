-- GHCLabs: Settings. The look, the text size and the window, as in Wolf.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L

local P = {}
FT.Pages.settings = P

local PAD = 18

local function Row(p, y, label, hint)
    local t = UI.Text(p, 14, "text")
    t:SetPoint("TOPLEFT", PAD, y)
    t:SetText(label)
    local h = UI.Text(p, 12, "dim")
    h:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -4)
    h:SetText(hint or "")
    return t
end

function P.Build(p)
    local title = UI.Text(p, 17, "accent")
    title:SetPoint("TOPLEFT", PAD, -PAD)
    title:SetText(L["Settings"])

    local step = UI.RowH(62)
    local y = -PAD - 40
    Row(p, y, L["Look"], L["Cozy: warm leather. Classic: the game's own frames. Dark: darker and flatter. Takes a reload."])
    P.look = UI.Segmented(p, { { "cozy", L["Cozy"] }, { "classic", L["Classic"] }, { "dark", L["Dark"] } }, function(v)
        FT.S.look = v
        P.reload:Show()
    end, 22)
    P.look:SetPoint("TOPLEFT", 360, y)

    y = y - step
    Row(p, y, L["Text size"], L["Bigger text everywhere. Takes a reload."])
    P.size = UI.Segmented(p, { { 0, L["Normal"] }, { 1, L["Larger"] }, { 2, L["Largest"] } }, function(v)
        FT.S.textSize = v
        P.reload:Show()
    end, 22)
    P.size:SetPoint("TOPLEFT", 360, y)

    y = y - step
    Row(p, y, L["Window"], L["Put it back in the middle of the screen (or type /ghc reset)."])
    local reset = UI.Button(p, L["Put it back"], nil, 22, "default", function() FT.ResetWindow() end)
    reset:FitText(26)
    reset:SetPoint("TOPLEFT", 360, y)

    P.reload = UI.Button(p, L["Reload now"], nil, 26, "primary", function() ReloadUI() end)
    P.reload:FitText(30)
    P.reload:SetPoint("TOPLEFT", PAD, y - step)
    P.reload:Hide()

    local about = UI.Text(p, 13, "muted")
    about:SetPoint("BOTTOMLEFT", PAD, PAD)
    about:SetPoint("RIGHT", -PAD, 0)
    about:SetJustifyV("BOTTOM")
    if about.SetWordWrap then about:SetWordWrap(true) end
    about:SetHeight(UI.RowH(60))
    about:SetText(L["GHCLabs writes down who runs it, every loot roll in your group and who won it, and who was at each boss kill. It talks to other copies with hidden addon messages (never in chat, never during a fight), and only takes raid times, stars and BiS picks from the top two guild ranks. Screens marked SAMPLE show the star system with made-up data."])
end

function P.Show()
    P.look:SetValue((FT.S.look == "dark" or FT.S.look == "classic") and FT.S.look or "cozy")
    P.size:SetValue(tonumber(FT.S.textSize) or 0)
end
