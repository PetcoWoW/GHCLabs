-- GHCLabs (Update 5): out of the way.
--   Quiet: in a group with anyone who isn't running GHCLabs (a pug 5-man), or a raid with anyone from outside the
--   guild (a pug raid), the addon says nothing at drops; the game's own roll frame is left exactly as it is. With
--   only GHCLabs users, or a guild raid, everything's on. (5.2) An officer who sets the raid's mode by hand (Officer
--   tab: Core or Open) turns it back on for that raid.
--   The wing: our answer sits on the game's own roll frame, a small panel on its edge in the frame's own border.
--   Hover it for Why; click it for the full window. Our window no longer opens by itself on a roll.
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
-- The wing on the game's roll frame
---------------------------------------------------------------------------
local Wing = {}
FT.RollWing = Wing
local WING_W = 200

local function EntryFor(rollID)
    for _, e in ipairs(LW.list) do if e.rollID == rollID then return e end end
end

-- the game's roll frames showing this roll: the classic names first, then any frame the game shows that carries
-- this roll (5.2: WoW Forever may name them differently); what was found is kept in db.rollDiag for checking
local known = setmetatable({}, { __mode = "k" })
local function Note(how, n)
    if not FT.db then return end
    local d = FT.db.rollDiag or {}
    table.insert(d, 1, { t = FT.Time(), how = how, n = n })
    while #d > 10 do table.remove(d) end
    FT.db.rollDiag = d
end
-- (5.7) something couldn't be drawn: one chat line per session saying what (so a screenshot shows it), kept in
-- db.rollDiag too; the caller falls back to the plainer way
local oopsSaid = {}
function Wing.Oops(where, err)
    local msg = tostring(err or "?"):gsub("^.-:%d+: ", "")
    Note("oops " .. where .. ": " .. msg, 0)
    if not oopsSaid[where] then
        oopsSaid[where] = true
        FT.Print(string.format(L["couldn't draw %s (%s): showing the plain one instead."], where, msg))
    end
end

local function FramesFor(rollID, diag)
    local out, seen = {}, {}
    local function Take(f, how)
        if f and not seen[f] and f.rollID == rollID and f.IsShown and f:IsShown() then
            seen[f] = true; out[#out + 1] = f; known[f] = true
            if diag then Note(how .. ":" .. tostring(f.GetName and f:GetName() or "?"), #out) end
        end
    end
    for i = 1, 4 do Take(_G["GroupLootFrame" .. i], "classic") end
    local c = _G.GroupLootContainer
    for _, f in pairs(c and c.rollFrames or {}) do if type(f) == "table" then Take(f, "container") end end
    for f in pairs(known) do Take(f, "known") end
    if #out == 0 and EnumerateFrames then
        local f = EnumerateFrames()
        local guard = 0
        while f and guard < 20000 do
            guard = guard + 1
            if rawget(f, "rollID") == rollID then Take(f, "scan") end
            f = EnumerateFrames(f)
        end
    end
    if diag and #out == 0 then Note("none", 0) end
    return out
end
Wing.FramesFor = FramesFor

-- my place in line (nil: not in it)
local function Place(id)
    local top = LW.Top(id, 40)
    for i, n in ipairs(top) do if n == D.me then return i, top end end
    return nil, top
end
local function Ord(n)
    local s = (n % 100 >= 11 and n % 100 <= 13) and "th" or ({ "st", "nd", "rd" })[n % 10] or "th"
    return n .. s
end

-- the two lines: the answer, then what it means for you. tone: "me" (bright), "on", "far" (faded), "off" (nearly gone)
function Wing.Lines(e)
    local kind = Lab.StarOf(e.id)
    local v = LW.RaiderView(e) or {}
    if Lab.Officer() and kind == "GOLD" and not e.open and v.state ~= "paused" then
        local o = LW.OfficerView(e) or {}
        if o.who then return L["Going to"] .. " " .. Lab.Who(o.who), L["Click to change it."], "on" end
        if o.pick then
            local left = o.left and (o.left + (FT.Calls.EARLY or 0)) or nil
            return L["The call"] .. ": " .. Lab.Who(o.pick),
                (o.waiting and left) and FT.C("gold", string.format(L["Close: your pick, %d s"], left)) or L["Click to change it."], "me"
        end
    end
    if v.state == "paused" then return L["Plain rolls tonight"], L["Main spec over off spec."], "on" end
    if v.state == "open" then return L["Soft reserves"], v.line or "", "on" end
    if kind ~= "GOLD" then return L["Main spec roll"], L["Main spec over off spec."], "far" end
    local line2 = v.mine
    if v.state == "going" then
        if v.who == D.me then return FT.C("up", L["It's yours"]), FT.C("up", L["Click Need."]), "me" end
        return L["Going to"] .. " " .. Lab.Who(v.who), line2 or L["Everyone else: Pass."], "on"
    elseif v.state == "roll-off" then
        local mine = false
        for _, n in ipairs(v.roll or {}) do if n == D.me then mine = true end end
        return L["Roll-off"], mine and FT.C("up", L["You're in it: Need."]) or table.concat(v.roll or {}, ", "), mine and "me" or "on"
    elseif v.state == "deciding" then
        return FT.C("gold", L["Hold your roll"]), L["The addon is picking."], "on"
    elseif v.state == "nobody" then
        return L["Nobody needs it"], L["Main spec roll."], "far"
    end
    -- not called (a 5-man, or no officer here): who the score puts first, and where you are
    local place, top = Place(e.id)
    if not top[1] then return L["Main spec roll"], L["Main spec over off spec."], "far" end
    local head = "#1 " .. Lab.Who(top[1])
    if place == 1 then return head, FT.C("up", L["That's you."]), "me" end
    if place == 2 then return head, L["You're next."], "me" end
    if place then return head, string.format(L["You're %s."], Ord(place)), "far" end
    return head, L["Not for you."], "off"
end

local ALPHA = { me = 1, on = 1, far = 0.85, off = 0.6 }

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

local function BuildBase(f)
    local base = FromBase("Button", nil, f)
    if base then
        local w = base
        w:SetSize(WING_W, (f.GetHeight and f:GetHeight() or 67))
        w:SetFrameLevel((f.GetFrameLevel and f:GetFrameLevel() or 1) + 2)
        for _, k in ipairs({ "IconFrame", "Timer", "Name" }) do if w[k] then w[k]:Hide() end end
        -- the toast's edge is drawn at 286x76 around 277x67: the same 9 and 9 around ours
        w.Border:ClearAllPoints(); w.Border:SetPoint("CENTER"); w.Border:SetSize(WING_W + 9, (w:GetHeight() or 67) + 9)
        if type(f.Border) == "table" and f.Border.GetVertexColor then w.Border:SetVertexColor(f.Border:GetVertexColor()) end
        w.pad = 14
        w.crest = w:CreateTexture(nil, "ARTWORK")
        w.crest:SetSize(14, 14)
        w.crest:SetPoint("TOPRIGHT", -12, -12)
        w.crest:SetTexture(FT.LOGO)
        w.crest:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        w.l1 = w:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        w.l1:SetPoint("TOPLEFT", 14, -15)
        w.l1:SetPoint("RIGHT", w.crest, "LEFT", -4, 0)
        w.l1:SetJustifyH("LEFT")
        w.l2 = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        w.l2:SetPoint("TOPLEFT", w.l1, "BOTTOMLEFT", 0, -3)
        w.l2:SetPoint("RIGHT", -12, 0)
        w.l2:SetJustifyH("LEFT")
        w.l2:SetJustifyV("TOP")
        if w.l2.SetMaxLines then pcall(w.l2.SetMaxLines, w.l2, 2) end
        w:SetScript("OnEnter", function(self) Wing.Tip(self) end)
        w:SetScript("OnLeave", function() GameTooltip:Hide() end)
        w:SetScript("OnClick", function(self) Wing.Open(self.e, self) end)
        f.ghcWing = w
        return w
    end
end

local function Build(f)
    local ok, w0 = pcall(BuildBase, f)
    if ok and w0 then return w0 end
    if not ok then Wing.Oops("the answer panel in Forever's style", w0) end
    local w = CreateFrame("Button", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    w:SetWidth(WING_W)
    w:SetFrameLevel((f.GetFrameLevel and f:GetFrameLevel() or 1) + 2)
    -- the roll frame's own border when it has one, else the game's tooltip edge
    local bd = f.GetBackdrop and f:GetBackdrop()
    if w.SetBackdrop then
        w:SetBackdrop(bd or { bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        if bd and f.GetBackdropColor then w:SetBackdropColor(f:GetBackdropColor()) else w:SetBackdropColor(0, 0, 0, 0.82) end
        if bd and f.GetBackdropBorderColor then w:SetBackdropBorderColor(f:GetBackdropBorderColor()) else w:SetBackdropBorderColor(0.62, 0.52, 0.28, 1) end
    end
    -- the game's roll frame has a thick dialog edge (32): the words sit inside it
    local pad = (bd and (bd.edgeSize or 16) >= 24) and 15 or 8
    w.pad = pad
    w.crest = w:CreateTexture(nil, "ARTWORK")
    w.crest:SetSize(14, 14)
    w.crest:SetPoint("TOPRIGHT", -pad, -pad)
    w.crest:SetTexture(FT.LOGO)
    w.crest:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    w.l1 = w:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    w.l1:SetPoint("TOPLEFT", pad + 1, -pad)
    w.l1:SetPoint("RIGHT", w.crest, "LEFT", -4, 0)
    w.l1:SetJustifyH("LEFT")
    w.l2 = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    w.l2:SetPoint("TOPLEFT", w.l1, "BOTTOMLEFT", 0, -3)
    w.l2:SetPoint("RIGHT", -pad, 0)
    w.l2:SetJustifyH("LEFT")
    w.l2:SetJustifyV("TOP")
    if w.l2.SetMaxLines then pcall(w.l2.SetMaxLines, w.l2, 2) end
    w:SetScript("OnEnter", function(self) Wing.Tip(self) end)
    w:SetScript("OnLeave", function() GameTooltip:Hide() end)
    w:SetScript("OnClick", function(self) Wing.Open(self.e, self) end)
    f.ghcWing = w
    return w
end

local function Side(w, f)
    w:ClearAllPoints()
    local right = f.GetRight and f:GetRight()
    local sw = UIParent.GetWidth and UIParent:GetWidth() or 1920
    if right and right + WING_W > sw then
        w:SetPoint("TOPRIGHT", f, "TOPLEFT", 2, 0)
    else
        w:SetPoint("TOPLEFT", f, "TOPRIGHT", -2, 0)
    end
end

function Wing.Fill(w, e)
    w.e = e
    local l1, l2, tone = Wing.Lines(e)
    UI.FitBits(w.l1, l1 or "")
    w.l2:SetText(l2 or "")
    w:SetAlpha(ALPHA[tone] or 1)
    w.tone = tone
    -- as tall as the roll frame, taller only when a long name needs two lines
    local fh = w:GetParent() and w:GetParent():GetHeight() or 0
    local need = 2 * (w.pad or 8) + (w.l1:GetStringHeight() or 12) + 3 + (w.l2:GetStringHeight() or 10)
    w:SetHeight(math.max(fh or 0, need))
end

-- attach to every roll frame showing this roll; true when one was found
function Wing.Attach(rollID)
    local e = EntryFor(rollID)
    local found = false
    for _, f in ipairs(FramesFor(rollID, true)) do
        local w = f.ghcWing
        -- (Update 19) the mug: the game's roll frame stays vanilla
        if e and not (FT.Quiet.On()) and not FT.Feature("mug") then
            w = w or Build(f)
            Side(w, f)
            w.rollID = rollID
            Wing.Fill(w, e)
            w:Show()
            found = true
        elseif w then w:Hide() end
    end
    if e then
        local was = e.wing
        e.wingTried, e.wing = true, found
        if was ~= found then FT.Fire("FT_LOOTWIN") end
    end
    return found
end

-- every wing showing: again (a call came in, the lists changed)
function Wing.Refresh()
    local frames = {}
    for i = 1, 4 do frames[#frames + 1] = _G["GroupLootFrame" .. i] end
    local c = _G.GroupLootContainer
    for _, f in pairs(c and c.rollFrames or {}) do if type(f) == "table" then frames[#frames + 1] = f end end
    Wing.RefreshTest()
    for _, f in ipairs(frames) do
        local w = f and f.ghcWing
        if w and w:IsShown() then
            local e = f.rollID and EntryFor(f.rollID)
            if e and not FT.Quiet.On() and not FT.Feature("mug") then pcall(Wing.Fill, w, e) else w:Hide() end
        end
    end
end

function Wing.Tip(w)
    local e = w.e
    if not e then return end
    GameTooltip:SetOwner(w, "ANCHOR_RIGHT")
    GameTooltip:AddLine("GHC Labs", 1, 0.82, 0)
    local t3 = LW.Top3 and LW.Top3(e)
    if t3 and t3.rows and #t3.rows > 0 then
        for k, r in ipairs(t3.rows) do
            GameTooltip:AddDoubleLine(k .. ". " .. Lab.Who(r.who) .. (r.who == D.me and (" " .. L["(you)"]) or ""), tostring(r.total), 1, 1, 1, 1, 0.82, 0)
        end
        if t3.edge then GameTooltip:AddLine(t3.edge, 0.75, 0.75, 0.75, true) end
        local place = Place(e.id)
        if place and place > 3 then GameTooltip:AddLine(string.format(L["You: %s in line."], Ord(place)), 0.6, 0.85, 0.5) end
    else
        local v = LW.RaiderView(e) or {}
        if v.line then GameTooltip:AddLine(v.line, 0.9, 0.9, 0.9, true) end
    end
    GameTooltip:AddLine(L["Click for the full window."], 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

-- the full window, for this item: (5.4) right above the roll frame it was opened from (a spot it was dragged to is
-- for when there's no roll frame)
function Wing.Open(e, from)
    if not e then return end
    for i, x in ipairs(LW.list) do if x == e then LW.current = i end end
    e.opened = true
    local win = FT.LootWindow and FT.LootWindow.Frame()
    if win then win.whyOpen = Lab.StarOf(e.id) == "GOLD" end
    FT.Fire("FT_LOOTWIN")
    win = FT.LootWindow and FT.LootWindow.Frame()
    local roll = from and from.GetParent and from:GetParent()
    if win and roll then
        win:ClearAllPoints()
        win:SetPoint("BOTTOMLEFT", roll, "TOPLEFT", 0, 6)
    end
end

-- our own window: only when asked for, when there's no game roll frame to sit on (test mode, master loot,
-- practice), or when an officer's pick is needed
function Wing.WindowWanted(e)
    if not e then return false end
    if e.opened then return true end
    -- (Update 19) the mug: our window only when someone opens it from the mug's card
    if FT.Feature("mug") then return false end
    -- Settings: the full window on every roll too
    if FT.S and FT.S.lootFull then return true end
    if Lab.Officer() and FT.Calls and FT.Calls.Find then
        local c = FT.Calls.Find(e.id)
        if c and c.status == "waiting" then return true end
    end
    -- (5.3) a test drop: its stand-in roll frame carries the answer, as a real drop's does
    if e.testRoll then return false end
    if not e.rollID then return true end
    if e.wing then return false end
    -- the wing gets a moment to find the frame (no flash of the window); a client without the game's roll
    -- frames gets the window at once
    if not e.wingTried then return not (_G.GroupLootFrame1 or _G.GroupLootContainer) end
    return true
end
-- the window shows the first item that wants it
function Wing.FirstWanted()
    for i, x in ipairs(LW.list) do if Wing.WindowWanted(x) then return i end end
end

-- the game's own roll frame, as it opens (whatever it's called): the wing goes on it at once
if hooksecurefunc then
    for _, fn in ipairs({ "GroupLootFrame_OpenNewFrame", "GroupLootContainer_AddFrame", "GroupLootFrame_OnShow" }) do
        if type(_G[fn]) == "function" then
            pcall(hooksecurefunc, fn, function(a, b)
                local f = (type(b) == "table" and b.rollID and b) or (type(a) == "table" and a.rollID and a) or nil
                if f then known[f] = true; C_Timer.After(0, function() pcall(Wing.Attach, f.rollID) end) end
            end)
        end
    end
end
FT.On("START_LOOT_ROLL", function(rollID)
    C_Timer.After(0.25, function() pcall(Wing.Attach, rollID) end)
    -- the container can lay its frames out a moment later
    C_Timer.After(1.2, function() pcall(Wing.Attach, rollID) end)
end)
FT.On("FT_LOOTWIN", function() pcall(Wing.Refresh) end)
FT.On("FT_CALLS_CHANGED", function() pcall(Wing.Refresh) end)

---------------------------------------------------------------------------
-- (5.3) Test mode: a stand-in for the game's roll frame (icon, name, Need / Greed / Pass, the timer), so a test drop
-- looks the way a real one will: the answer on its edge, the full window only when clicked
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
        b:SetScript("OnClick", function() if f.e then LW.Roll(f.e, what) end f:Hide() end)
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
        if f.e then LW.Roll(f.e, what) end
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
    -- (Update 19) the mug: the stand-in stays as plain as the game's own frame; the answer is on the mug
    if FT.Feature("mug") then
        if f.ghcWing then f.ghcWing:Hide() end
        e.wing, e.wingTried = true, true
        FT.Fire("FT_MUG")
        return f
    end
    local w = f.ghcWing or Build(f)
    Side(w, f)
    Wing.Fill(w, e)
    w:Show()
    e.wing, e.wingTried = true, true
    return f
end

-- the stand-ins: gone with their item (rolled, ended, cleared); their answer kept up to date
function Wing.RefreshTest()
    for _, f in pairs(testFrames) do
        if f:IsShown() then
            local e = f.e
            if not (e and InList(e)) or (e.rolled and e.rolled ~= true) then f:Hide()
            elseif f.ghcWing and not FT.Feature("mug") then pcall(Wing.Fill, f.ghcWing, e) end
        end
    end
end
Wing.TestFrames = testFrames

---------------------------------------------------------------------------
-- (5.4) The real roll frame, measured: the first time the game shows one this session, its size and every piece on
-- it (icons, buttons, the name, the timer: size, place, texture, font size) go to db.rollShape, so the stand-in and
-- the panel can match it exactly
---------------------------------------------------------------------------
local measured = false
local function Pt(r)
    local out = {}
    for i = 1, math.min(r.GetNumPoints and r:GetNumPoints() or 0, 2) do
        local p, rel, rp, x, y = r:GetPoint(i)
        local rn = rel and rel.GetName and rel:GetName() or (rel and "parent?") or "-"
        out[#out + 1] = string.format("%s>%s:%s %.0f,%.0f", tostring(p), tostring(rn), tostring(rp), x or 0, y or 0)
    end
    return table.concat(out, " ; ")
end
local function Shape(r, key)
    local e = { key = key, kind = r.GetObjectType and r:GetObjectType() or "?", name = r.GetName and r:GetName() or nil }
    local ok = pcall(function()
        e.w, e.h = math.floor((r:GetWidth() or 0) + 0.5), math.floor((r:GetHeight() or 0) + 0.5)
        e.at = Pt(r)
        e.shown = r.IsShown and r:IsShown() or nil
        if r.GetTexture then local t = r:GetTexture(); e.tex = t and tostring(t) or nil end
        if r.GetFont then local _, size = r:GetFont(); e.font = size and math.floor(size + 0.5) or nil; e.text = r.GetText and r:GetText() or nil end
    end)
    return e
end
function Wing.Measure(f)
    if measured or not (f and FT.db) then return end
    measured = true
    local out = { t = FT.Time(), frame = Shape(f, "frame"), parts = {} }
    local keys = {}
    for k, v in pairs(f) do if type(v) == "table" and v.GetObjectType then keys[v] = k end end
    local n = 0
    local function Add(r, depth)
        if n >= 60 or not r then return end
        n = n + 1
        out.parts[#out.parts + 1] = Shape(r, (keys[r] or "") .. (depth > 1 and " (in a child)" or ""))
    end
    for _, r in ipairs({ f.GetRegions and f:GetRegions() }) do Add(r, 1) end
    for _, c in ipairs({ f.GetChildren and f:GetChildren() }) do
        Add(c, 1)
        for _, r in ipairs({ c.GetRegions and c:GetRegions() }) do Add(r, 2) end
    end
    FT.db.rollShape = out
end
FT.On("START_LOOT_ROLL", function(rollID)
    if measured then return end
    C_Timer.After(0.4, function()
        local f = FramesFor(rollID)[1]
        if f then pcall(Wing.Measure, f) end
    end)
end)
