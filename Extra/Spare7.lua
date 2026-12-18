-- GHCLabs (Update 5): out of the way.
--   Quiet: in a group with anyone who isn't running GHCLabs (a pug 5-man), or a raid with anyone from outside the
--   guild (a pug raid), the addon says nothing at drops; the game's own roll frame is left exactly as it is. With
--   only GHCLabs users, or a guild raid, everything's on. (5.2) An officer who sets the raid's mode by hand (Officer
--   tab: Core or Open) turns it back on for that raid.
--   Test mode's stand-in for the game's roll frame (a raider's "Try a loot drop": the frame, and the mug's advice).
local ADDON, FT = ...
local L, UI, D = FT.L, FT.UI, FT.Data
local LW, Lab, Roster = FT.LootWin, FT.Lab, FT.Roster

---------------------------------------------------------------------------
-- Quiet with pugs
---------------------------------------------------------------------------
local Q = {}
FT.Quiet = Q
local cache, at = false, -100
function Q.On()
    if FT.Test and FT.Test.on then return false end
    if not (IsInGroup and IsInGroup()) then return false end
    -- (5.2) a raid: quiet when someone from outside the guild is in it, unless an officer set the mode by hand
    if IsInRaid and IsInRaid() then
        if FT.S and FT.S.raidMode then return false end
        return FT.Modes and FT.Modes.Open() or false
    end
    local now = GetTime and GetTime() or 0
    if now - at < 3 then return cache end
    -- in a fight the game hides other players' names from addons: keep the last answer
    if InCombatLockdown and InCombatLockdown() and at > 0 then return cache end
    at = now
    local quiet = false
    for i = 1, 4 do
        local u = "party" .. i
        if UnitExists and UnitExists(u) then
            local key = Roster.UnitKey and Roster.UnitKey(u)
            if not key or not Roster.Heard(key) then quiet = true break end
        end
    end
    cache = quiet
    return quiet
end
-- joining a party: say hello to it, so other GHCLabs users in it (guild or not) are known
local hiPending
FT.On("GROUP_ROSTER_UPDATE", function()
    at = -100
    if hiPending or not (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid()) then return end
    hiPending = true
    C_Timer.After(3, function() hiPending = false; if IsInGroup() and not IsInRaid() then Roster.Hello("PARTY") end end)
end)
FT.On("FT_NEWCOMER", function() at = -100 end)

---------------------------------------------------------------------------
-- (Update 20) the wing on the game's roll frame is gone (the mug, Update 19): left here are its look (GameSkin,
-- used by the roll card and the raid call), its one-line "couldn't draw" note, and test mode's stand-in roll frame
---------------------------------------------------------------------------
local Wing = {}
FT.RollWing = Wing

-- (5.7) something couldn't be drawn: one chat line per session saying what (so a screenshot shows it), kept in
-- db.rollDiag too; the caller falls back to the plainer way
local function Note(how, n)
    if not FT.db then return end
    local d = FT.db.rollDiag or {}
    table.insert(d, 1, { t = FT.Time(), how = how, n = n })
    while #d > 10 do table.remove(d) end
    FT.db.rollDiag = d
end
local oopsSaid = {}
function Wing.Oops(where, err)
    local msg = tostring(err or "?"):gsub("^.-:%d+: ", "")
    Note("oops " .. where .. ": " .. msg, 0)
    if not oopsSaid[where] then
        oopsSaid[where] = true
        FT.Print(string.format(L["couldn't draw %s (%s): showing the plain one instead."], where, msg))
    end
end


-- (5.4) the game's loot look on any frame of ours: the tooltip's dark box and a gold edge (false: can't)
local GAME_BD = { bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } }
function Wing.GameSkin(f)
    if not f.SetBackdrop then return false end
    f:SetBackdrop(GAME_BD)
    f:SetBackdropColor(0, 0, 0, 0.85)
    f:SetBackdropBorderColor(0.8, 0.68, 0.32, 1)
    f.skinned = "game"
    return true
end

-- (5.6) WoW Forever's roll frame is the modern loot-toast one (Blizzard's GroupLootFrameBaseTemplate, 277x67): our
-- frames are made from that same template when the game has it, so the art is the game's own
local BASE = "GroupLootFrameBaseTemplate"
local function FromBase(kind, name, parent)
    local ok, f = pcall(CreateFrame, kind, name, parent, BASE)
    if ok and f and type(f.Background) == "table" and type(f.Border) == "table" then
        -- (5.7) the template brings Blizzard's roll scripts (show, hide, events: they run a real roll's buttons and
        -- dice animation): ours aren't real rolls, so they're switched off, and the button box they reach for is there
        -- in case anything still does
        for _, sc in ipairs({ "OnShow", "OnHide", "OnEvent", "OnUpdate" }) do
            if f.HasScript and f:HasScript(sc) then pcall(f.SetScript, f, sc, nil) end
        end
        if type(f.LootButtonContainer) ~= "table" then
            local c = CreateFrame("Frame", nil, f)
            c:Hide()
            for _, k in ipairs({ "NeedButton", "GreedButton", "PassButton", "TransmogButton" }) do c[k] = CreateFrame("Button", nil, c) end
            f.LootButtonContainer = c
        end
        return f
    end
    if ok and f then f:Hide() end
    return nil
end
Wing.FromBase = FromBase
local QUALITY_BORDER = { [2] = "loottoast-itemborder-green", [3] = "loottoast-itemborder-blue", [4] = "loottoast-itemborder-purple",
    [5] = "loottoast-itemborder-orange" }
local function QualityColor(q)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 4]
    if c then return c.r, c.g, c.b end
    return 0.64, 0.21, 0.93
end
Wing.QualityColor = QualityColor


---------------------------------------------------------------------------
-- (5.3) Test mode: a stand-in for the game's roll frame (icon, name, Need / Greed / Pass, the timer), so a test drop
-- looks the way a real one will (the answer on the mug)
---------------------------------------------------------------------------
local testFrames = {}
local ROLL_TEX = { need = "Interface\\Buttons\\UI-GroupLoot-Dice-Up", greed = "Interface\\Buttons\\UI-GroupLoot-Coin-Up",
    pass = "Interface\\Buttons\\UI-GroupLoot-Pass-Up" }
local function InList(e) for _, x in ipairs(LW.list) do if x == e then return true end end return false end

-- built to the game's own GroupLootFrameTemplate (Blizzard's Classic interface code): 243x84, the empty slot ring, the
-- 34x34 icon, the name on the merchant label plate, Need (dice) and Greed (coin) at 32x32, Pass as the red X in the
-- corner, the yellow timer in the skills bar's frame; the gold border and dragon for bind-on-pickup (every raid epic)
local function TestFrameForever(i)
    local n = "GHCLabsTestRoll" .. i
    local f = FromBase("Frame", n, UIParent)
    if not f then return nil end
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:ClearAllPoints()
    f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 190 + (i - 1) * 74)
    f.forever = true
    f.name, f.icon = f.Name, f.IconFrame.Icon
    f.timer = f.Timer
    f.timer:SetMinMaxValues(0, 1)
    f.IconFrame:SetScript("OnEnter", function(self)
        local e = f.e
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if e.link and GameTooltip.SetHyperlink then pcall(GameTooltip.SetHyperlink, GameTooltip, e.link) end
        GameTooltip:AddLine(L["TEST"], 1, 0.5, 0.25)
        GameTooltip:Show()
    end)
    f.IconFrame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.IconFrame:SetScript("OnClick", nil)
    f.IconFrame:SetScript("OnUpdate", nil)
    -- the buttons as Forever lays them out: Need, Pass beside it, Greed under Need (32x32, the toast's own icons)
    local box = CreateFrame("Frame", nil, f)
    box:SetPoint("LEFT", f.Name, "RIGHT", 3, 0)
    box:SetPoint("TOP", f, "TOP")
    box:SetPoint("BOTTOMRIGHT", f.Background, "BOTTOMRIGHT")
    local function Btn(what, label)
        local b = CreateFrame("Button", nil, box)
        b:SetSize(32, 32)
        local up, hi, dn = "lootroll-toast-icon-" .. what .. "-up", "lootroll-toast-icon-" .. what .. "-highlight", "lootroll-toast-icon-" .. what .. "-down"
        if b.SetNormalAtlas then b:SetNormalAtlas(up); b:SetHighlightAtlas(hi, "ADD"); b:SetPushedAtlas(dn)
        else b:SetNormalTexture(ROLL_TEX[what]) end
        b:SetScript("OnClick", function() if f.e then LW.Remove(f.e) end f:Hide() end)
        b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(label); GameTooltip:Show() end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end
    local need, pass, greed = Btn("need", L["Need"]), Btn("pass", L["Pass"]), Btn("greed", L["Greed"])
    need:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -7)
    pass:SetPoint("LEFT", need, "RIGHT", 6, 2)
    greed:SetPoint("TOP", need, "BOTTOM", 0, 5)
    f.rolls = { need = need, pass = pass, greed = greed }
    box.NeedButton, box.PassButton, box.GreedButton, box.TransmogButton = need, pass, greed, CreateFrame("Button", nil, box)
    box.TransmogButton:Hide()
    f.LootButtonContainer = box
    f:SetScript("OnUpdate", function(self)
        local e = self.e
        if not e then return end
        local left = math.max(0, (e.ends or 0) - FT.Time())
        self.timer:SetValue(math.min(1, left / (self.span or 60)))
    end)
    f:Hide()
    return f
end

local function TestFrame(i)
    if testFrames[i] then return testFrames[i] end
    local okf, ff = pcall(TestFrameForever, i)
    if okf and ff then testFrames[i] = ff; return ff end
    if not okf then Wing.Oops("Forever's roll frame for the test", ff) end
    local n = "GHCLabsTestRoll" .. i .. (okf and "" or "b")
    local f = CreateFrame("Frame", n, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(243, 84)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 190 + (i - 1) * 88)
    if f.SetBackdrop then
        f:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
            tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } })
    end
    f.slot = f:CreateTexture(n .. "SlotTexture", "ARTWORK")
    f.slot:SetTexture("Interface\\Buttons\\UI-EmptySlot")
    f.slot:SetSize(64, 64)
    f.slot:SetPoint("TOPLEFT", 3, -3)
    f.plate = f:CreateTexture(nil, "ARTWORK")
    f.plate:SetTexture("Interface\\MerchantFrame\\UI-Merchant-LabelSlots")
    f.plate:SetSize(128, 64)
    f.plate:SetPoint("LEFT", f.slot, "RIGHT", -9, -10)
    f.name = f:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    f.name:SetSize(90, 30)
    f.name:SetPoint("LEFT", f.slot, "RIGHT", -5, 5)
    f.name:SetJustifyH("LEFT")
    f.deco = f:CreateTexture(nil, "OVERLAY")
    f.deco:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Gold-Dragon")
    f.deco:SetSize(120, 120)
    f.deco:SetPoint("TOPLEFT", -30, 15)
    f.corner = f:CreateTexture(n .. "Corner", "OVERLAY")
    f.corner:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Gold-Corner")
    f.corner:SetSize(32, 32)
    f.corner:SetPoint("TOPRIGHT", -6, -7)
    f.iconBtn = CreateFrame("Button", nil, f)
    f.iconBtn:SetSize(34, 34)
    f.iconBtn:SetPoint("TOPLEFT", f.slot, "TOPLEFT", 15, -15)
    f.icon = f.iconBtn:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(34, 34)
    f.icon:SetPoint("TOPLEFT")
    f.iconBtn:SetScript("OnEnter", function(self)
        local e = f.e
        if not e then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if e.link and GameTooltip.SetHyperlink then pcall(GameTooltip.SetHyperlink, GameTooltip, e.link) end
        GameTooltip:AddLine(L["TEST"], 1, 0.5, 0.25)
        GameTooltip:Show()
    end)
    f.iconBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local function Roll(what)
        if f.e then LW.Remove(f.e) end
        f:Hide()
    end
    local function Tip(b, text)
        b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(text); GameTooltip:Show() end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    f.rolls = {}
    local need = CreateFrame("Button", nil, f)
    need:SetSize(32, 32)
    need:SetPoint("TOPRIGHT", -37, -14)
    need:SetNormalTexture(ROLL_TEX.need)
    if need.SetHighlightTexture then need:SetHighlightTexture("Interface\\Buttons\\UI-GroupLoot-Dice-Highlight", "ADD") end
    if need.SetPushedTexture then need:SetPushedTexture("Interface\\Buttons\\UI-GroupLoot-Dice-Down") end
    need:SetScript("OnClick", function() Roll("need") end)
    Tip(need, L["Need"])
    local greed = CreateFrame("Button", nil, f)
    greed:SetSize(32, 32)
    greed:SetPoint("TOP", need, "BOTTOM", -2, 2)
    greed:SetNormalTexture(ROLL_TEX.greed)
    if greed.SetHighlightTexture then greed:SetHighlightTexture("Interface\\Buttons\\UI-GroupLoot-Coin-Highlight", "ADD") end
    if greed.SetPushedTexture then greed:SetPushedTexture("Interface\\Buttons\\UI-GroupLoot-Coin-Down") end
    greed:SetScript("OnClick", function() Roll("greed") end)
    Tip(greed, L["Greed"])
    local ok, pass = pcall(CreateFrame, "Button", nil, f, "UIPanelCloseButton")
    if not ok then pass = CreateFrame("Button", nil, f); pass:SetSize(32, 32); pass:SetNormalTexture(ROLL_TEX.pass) end
    pass:ClearAllPoints()
    pass:SetPoint("TOPRIGHT", f.corner, "TOPRIGHT", 5, 5)
    pass:SetScript("OnClick", function() Roll("pass") end)
    Tip(pass, L["Pass"])
    f.rolls.need, f.rolls.greed, f.rolls.pass = need, greed, pass
    f.timer = CreateFrame("StatusBar", nil, f)
    f.timer:SetSize(152, 10)
    f.timer:SetPoint("TOPLEFT", f.slot, "BOTTOMLEFT", 13, 10)
    f.timer:SetStatusBarTexture("Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar")
    f.timer:SetStatusBarColor(1, 1, 0)
    f.timer:SetMinMaxValues(0, 1)
    local tbg = f.timer:CreateTexture(nil, "BACKGROUND", nil, -1)
    tbg:SetAllPoints()
    tbg:SetColorTexture(0, 0, 0)
    local tb = f.timer:CreateTexture(nil, "ARTWORK")
    tb:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Skills-BarBorder")
    tb:SetSize(156, 20)
    tb:SetPoint("TOP", 0, 5)
    f:SetScript("OnUpdate", function(self)
        local e = self.e
        if not e then return end
        local left = math.max(0, (e.ends or 0) - FT.Time())
        self.timer:SetValue(math.min(1, left / (self.span or 60)))
    end)
    f:Hide()
    testFrames[i] = f
    return f
end

function Wing.ShowTest(e)
    if not e then return end
    local f
    for i = 1, 4 do
        local x = TestFrame(i)
        if not x:IsShown() or not (x.e and InList(x.e)) then f = x break end
    end
    if not f then return end
    f.e, f.span = e, math.max(1, (e.ends or FT.Time()) - FT.Time())
    local name, q, icon = FT.Item(e.id)
    f.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    if f.forever then
        -- the game's way: plain name in its quality colour, the toast's edge and the icon's border tinted to match
        f.name:SetText(name or "")
        local r, g, b = QualityColor(q)
        f.name:SetVertexColor(r, g, b)
        f.Border:SetVertexColor(r, g, b)
        local atlas = QUALITY_BORDER[q or 4] or QUALITY_BORDER[4]
        if type(f.IconFrame.Border) == "table" and f.IconFrame.Border.SetAtlas then pcall(f.IconFrame.Border.SetAtlas, f.IconFrame.Border, atlas) end
    else
        f.name:SetText((e.link and FT.LinkText(e.link)) or FT.ItemText(e.id) or name or "")
    end
    f:Show()
    -- the stand-in stays as plain as the game's own frame: the answer is on the mug
    e.wing, e.wingTried = true, true
    FT.Fire("FT_MUG")
    return f
end

-- the stand-ins: gone with their item (rolled, ended, cleared); their answer kept up to date
function Wing.RefreshTest()
    for _, f in pairs(testFrames) do
        if f:IsShown() then
            local e = f.e
            if not (e and InList(e)) or (e.rolled and e.rolled ~= true) then f:Hide() end
        end
    end
end
Wing.TestFrames = testFrames

-- the stand-ins: gone with their drop
FT.On("FT_LOOTWIN", function() pcall(Wing.RefreshTest) end)
