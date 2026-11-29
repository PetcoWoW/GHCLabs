-- GHCLabs: the window. Wolf's classic frame (the game's dialog edge, round portrait, red X, the game's tabs on the
-- header line), five pages (Tonight, Lists, Loot table, BiS, History) and Settings. "View as" in the header shows
-- the same pages as a raider or as an officer sees them.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local D = FT.Data

-- the star colours, in both looks
for _, look in pairs(UI.LOOKS) do
    look.gold = { 0.910, 0.725, 0.137 }
    look.silver = { 0.753, 0.776, 0.800 }
end
UI.LOOKS.classic.orange = { 1, 0.604, 0.180 }
UI.LOOKS.dark.orange = { 1, 0.604, 0.180 }

local Lab = {}
FT.Lab = Lab
FT.Pages = FT.Pages or {}
-- what the mock-up is showing: as a raider or an officer; week 1 rules or gold and silver
FT.state = { view = "raider", mode = "stars" }

local ORDER = { "tonight", "lists", "table", "bis", "history" }
local LABELS = { tonight = L["Tonight"], lists = L["Lists"], table = L["Loot table"], bis = L["BiS"], history = L["History"], settings = L["Settings"] }
local W, H = 1120, 700

local win, content, nav, gear, viewSeg
local pages = {}
local current, lastPage

---------------------------------------------------------------------------
-- Shared pieces the pages use
---------------------------------------------------------------------------
function Lab.Officer() return FT.state.view == "officer" end

-- a star badge: GOLD, SILVER or ROLL (no star), or a raider's answer (MAIN SPEC, OFF SPEC, PASS)
function Lab.Badge(parent, w, h)
    return UI.Badge(parent, w or 64, h or 20)
end

-- an item's tooltip: its name, slot, star, whose list and how often it has dropped
function Lab.ItemTip(owner, id, extra)
    local it = D.items[id]
    if not it then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(FT.ItemText(id))
    GameTooltip:AddLine(it.slot, 1, 1, 1)
    GameTooltip:AddLine(" ")
    local star = it.star == "GOLD" and FT.C("gold", L["Gold item"]) or (it.star == "SILVER" and FT.C("silver", L["Silver item"]) or L["No star: main spec over off spec roll"])
    GameTooltip:AddLine(star, 1, 1, 1)
    if it.star == "GOLD" then
        GameTooltip:AddLine(string.format(L["Goes down the %s list. Whoever takes it drops to the bottom."], D.roleName[it.role]), 0.75, 0.78, 0.82, true)
    elseif it.star == "SILVER" then
        GameTooltip:AddLine(L["A roll, unless the officers give it to someone."], 0.75, 0.78, 0.82, true)
    end
    GameTooltip:AddDoubleLine(L["Seen drop"], it.seen > 0 and string.format(L["%d times"], it.seen) or L["not yet"], 0.87, 0.75, 0.42, 1, 1, 1)
    if extra then GameTooltip:AddLine(extra, 0.75, 0.78, 0.82, true) end
    GameTooltip:AddLine(L["Sample item: the real ones fill in as they drop."], 0.58, 0.55, 0.5, true)
    GameTooltip:Show()
end

-- a raider's tooltip: role, spec, list place, gold they have, last item, attendance
function Lab.PlayerTip(owner, who)
    local p = D.players[who]
    if not p then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(FT.Name(who))
    GameTooltip:AddLine(p.spec .. "  ·  " .. D.roleName[p.role], 1, 1, 1)
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(L["Place on the list"], "#" .. Lab.Place(who) .. " " .. L["of"] .. " " .. #D.lists[p.role], 0.87, 0.75, 0.42, 1, 1, 1)
    local gold = p.gold or {}
    if #gold == 0 then
        GameTooltip:AddDoubleLine(L["Gold items"], L["none yet"], 0.87, 0.75, 0.42, 1, 1, 1)
    else
        for i, g in ipairs(gold) do
            GameTooltip:AddDoubleLine(i == 1 and L["Gold items"] or " ", FT.ItemText(g[1]), 0.87, 0.75, 0.42, 1, 1, 1)
            GameTooltip:AddDoubleLine(" ", g[2], 1, 1, 1, 0.6, 0.6, 0.6)
        end
    end
    GameTooltip:AddDoubleLine(L["Last item"], p.last and (FT.ItemText(p.last[1]) .. "  " .. FT.Ago(p.last[2])) or L["nothing yet"], 0.87, 0.75, 0.42, 1, 1, 1)
    GameTooltip:AddDoubleLine(L["Raids"], string.format(L["%d of %d"], p.att, D.raids), 0.87, 0.75, 0.42, 1, 1, 1)
    GameTooltip:Show()
end

-- where a raider stands on their role list
function Lab.Place(who)
    local p = D.players[who]
    for i, n in ipairs(D.lists[p.role]) do if n == who then return i end end
    return 0
end

-- a gold item: those who marked it, in list order (the first one gets it)
function Lab.GoldOrder(id)
    local it = D.items[id]
    local out = {}
    for i, who in ipairs(D.lists[it.role] or {}) do
        for _, w in ipairs(D.wants[who] or {}) do
            if w == id then out[#out + 1] = { who = who, place = i } end
        end
    end
    return out
end

-- a roll: main spec beats off spec, then the higher number
function Lab.SortRolls(rolls)
    local out = {}
    for _, r in ipairs(rolls or {}) do
        if r[2] ~= "PASS" then out[#out + 1] = r end
    end
    table.sort(out, function(a, b)
        if a[2] ~= b[2] then return a[2] == "MS" end
        return a[3] > b[3]
    end)
    return out
end

-- a copy box (exports, links): addons can't open the browser or write files
local copyBox
function Lab.ShowCopy(title, text, hint)
    if not copyBox then
        copyBox = CreateFrame("Frame", "GHCLabsCopy", UIParent, UI.EdgeTemplate())
        copyBox:SetSize(560, 128)
        copyBox:SetPoint("CENTER", 0, 120)
        copyBox:SetFrameStrata("DIALOG")
        copyBox:EnableMouse(true)
        UI.Skin(copyBox, "popup", "bg1")
        copyBox.title = UI.Text(copyBox, 14, "accent")
        copyBox.title:SetPoint("TOPLEFT", 16, -14)
        copyBox.title:SetPoint("RIGHT", -40, 0)
        copyBox.hint = UI.Text(copyBox, 12, "muted")
        copyBox.hint:SetPoint("TOPLEFT", copyBox.title, "BOTTOMLEFT", 0, -6)
        copyBox.hint:SetPoint("RIGHT", -16, 0)
        copyBox.edit = UI.Input(copyBox, 528, 24, "")
        copyBox.edit:SetPoint("BOTTOMLEFT", 16, 16)
        copyBox.edit:SetScript("OnEscapePressed", function() copyBox:Hide() end)
        local x = UI.CloseButton(copyBox, function() copyBox:Hide() end, 26)
        x:SetPoint("TOPRIGHT", -4, -4)
        table.insert(UISpecialFrames, "GHCLabsCopy")
    end
    copyBox.title:SetText(title or "")
    copyBox.hint:SetText(hint or L["Copy it (Ctrl+C) and paste it where you need it."])
    copyBox.edit:SetText(text or "")
    copyBox:Show()
    copyBox.edit:SetFocus()
    copyBox.edit:HighlightText()
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function SavePos()
    local point, _, relPoint, x, y = win:GetPoint(1)
    local p = FT.db.frame
    p.point, p.relPoint, p.x, p.y = point, relPoint, x, y
end

local function Place()
    local p = FT.db.frame
    win:ClearAllPoints()
    win:SetSize(W, H)
    if p.point then
        win:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)
    else
        win:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    end
end

function FT.ResetWindow() if win then Place() end end

local function Page(key)
    local p = pages[key]
    if p then return p end
    p = CreateFrame("Frame", nil, content)
    p:SetAllPoints()
    pages[key] = p
    local mod = FT.Pages[key]
    if mod and mod.Build then
        local ok, err = pcall(mod.Build, p)
        if not ok then geterrorhandler()(err) end
    end
    return p
end

function FT.SelectPage(key)
    if not FT.Pages[key] then key = "tonight" end
    current = key
    if key ~= "settings" then lastPage = key end
    nav:SetValue(key ~= "settings" and key or nil)
    gear:SetActive(key == "settings")
    local p = Page(key)
    for k, pg in pairs(pages) do pg:SetShown(k == key) end
    local mod = FT.Pages[key]
    if mod and mod.Show then
        local ok, err = pcall(mod.Show, p)
        if not ok then geterrorhandler()(err) end
    end
end

-- every page again (after View as)
function FT.RefreshAll()
    for k, p in pairs(pages) do
        local mod = FT.Pages[k]
        if mod and mod.Show and p:IsShown() then pcall(mod.Show, p) end
        if mod and mod.Dirty then mod.Dirty() end
    end
end

function FT.SetView(v)
    FT.state.view = v
    if viewSeg then viewSeg:SetValue(v) end
    FT.RefreshAll()
end

local function Build()
    win = CreateFrame("Frame", "GHCLabsFrame", UIParent, UI.EdgeTemplate())
    win:SetFrameStrata("HIGH")
    win:SetToplevel(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetScale(FT.S.scale or 1)
    Place()
    UI.Skin(win, "window", "bg0")
    table.insert(UISpecialFrames, "GHCLabsFrame")

    -- header: portrait, the name, the five tabs; View as, Settings and the X on the right
    local header = CreateFrame("Frame", nil, win)
    header:SetPoint("TOPLEFT", UI.INSET, -UI.INSET)
    header:SetPoint("TOPRIGHT", -UI.INSET, -UI.INSET)
    header:SetHeight(48)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() win:StartMoving() end)
    header:SetScript("OnDragStop", function() win:StopMovingOrSizing(); SavePos() end)
    local hl = UI.HLine(header, "line")
    hl:SetPoint("BOTTOMLEFT")
    hl:SetPoint("BOTTOMRIGHT")

    local logo = UI.Classic() and UI.Portrait(header, 22, FT.LOGO) or UI.Icon(header, 24)
    logo:SetIcon(FT.LOGO)
    logo:SetPoint("LEFT", UI.Classic() and 10 or 14, 0)
    local brand = UI.Text(header, 15, "accent")
    brand:SetPoint("LEFT", logo, "RIGHT", UI.Classic() and 18 or 10, 0)
    brand:SetText("GHC")
    local lab = UI.Text(header, 11, "dim")
    lab:SetPoint("LEFT", brand, "RIGHT", 5, -1)
    lab:SetText(L["LABS"])

    local items = {}
    for _, key in ipairs(ORDER) do items[#items + 1] = { key, LABELS[key] } end
    nav = UI.NavTabs(header, items, function(key) FT.SelectPage(key) end)
    nav:SetPoint("LEFT", lab, "RIGHT", 22, 0)

    local close = UI.CloseButton(header, function() win:Hide() end)
    close:SetPoint("RIGHT", UI.Classic() and -4 or -8, 0)
    gear = UI.Button(header, L["Settings"], nil, 22, "default", function()
        if current == "settings" then FT.SelectPage(lastPage or "tonight") else FT.SelectPage("settings") end
    end)
    gear:FitText(22)
    gear:SetPoint("RIGHT", close, "LEFT", -8, 0)
    viewSeg = UI.Segmented(header, { { "raider", L["Raider"] }, { "officer", L["Officer"] } }, function(v) FT.SetView(v) end, 22)
    viewSeg:SetPoint("RIGHT", gear, "LEFT", -14, 0)
    viewSeg:SetValue(FT.state.view)
    local viewLabel = UI.Text(header, 11, "dim", "RIGHT")
    viewLabel:SetPoint("RIGHT", viewSeg, "LEFT", -8, 0)
    viewLabel:SetText(L["View as"])

    -- status line: what this is
    local status = CreateFrame("Frame", nil, win)
    status:SetPoint("BOTTOMLEFT", UI.INSET, UI.INSET)
    status:SetPoint("BOTTOMRIGHT", -UI.INSET, UI.INSET)
    status:SetHeight(UI.RowH(22))
    local sl = UI.HLine(status, "line")
    sl:SetPoint("TOPLEFT")
    sl:SetPoint("TOPRIGHT")
    local left = UI.Text(status, 11, "dim")
    left:SetPoint("LEFT", 12, 0)
    left:SetText(L["GHCLabs: the look of Get Some Help's loot addon, with sample raiders and items. Nothing here is real."])
    local right = UI.Text(status, 11, "dim", "RIGHT")
    right:SetPoint("RIGHT", -12, 0)
    right:SetText("/ghc  ·  " .. tostring(FT.VERSION))

    content = CreateFrame("Frame", nil, win)
    content:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -1)
    content:SetPoint("BOTTOMRIGHT", status, "TOPRIGHT", 0, 0)
    win:Hide()
end

function FT.Show(key)
    if not FT.db then return end
    if not win then Build() end
    win:Show()
    win:Raise()
    FT.SelectPage(key or current or "tonight")
end

function FT.Toggle(key)
    if win and win:IsShown() and not key then win:Hide() else FT.Show(key) end
end

-- once, the first time: a line in chat saying how to open it (never a pop-up)
FT.On("PLAYER_LOGIN", function()
    if FT.db and not FT.db.told then
        FT.db.told = true
        FT.Print(L["the loot addon's look, with sample data: type /ghc to open it."])
    end
end)
