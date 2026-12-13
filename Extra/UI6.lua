-- GHCLabs: the Officer tab's pages (Now, Raiders, Bank), the roster view, and the test panel.
--   Now: everything that needs an officer, each with its buttons. Nothing there: nothing needs you.
--   Raiders: every raider by list, their place and standing in a word; click one to move them and see their
--   card (gear, bags). Roster: who's in Group 1, Group 2 or on the bench (one roster for a 20 or 40).
--   Bank: Raid mats (who has what, where it goes) and the guild bank.
--   The test panel: test mode's buttons (Extra/Logic10.lua).
local ADDON, FT = ...
local UI, L, D = FT.UI, FT.L, FT.Data
local Lab, Team = FT.Lab, FT.Team
local R, Mats, Bank, Test = FT.RaidRoster, FT.Mats, FT.Bank, FT.Test

local PAD, GAP = 14, 12
local function TS() return tonumber(FT.S and FT.S.textSize) or 0 end

local function Head(p, title)
    local t = UI.Title(p, 20, "text")
    t:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
    t:SetText(title)
    local lead = UI.Text(p, 13, "muted")
    lead:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -8)
    lead:SetPoint("RIGHT", -PAD, 0)
    return t, lead
end

---------------------------------------------------------------------------
-- The roster view (officers set it on Officer, Roster; raiders read it on Raiders, Roster)
---------------------------------------------------------------------------
local RV = {}
FT.RosterView = RV

-- v1.5: the comp planner, as wowtbc.gg's: the raiders by class along the top, groups of five below, each group's
-- buffs under it, the raid's buffs and debuffs at the side. Click a name to put it in the first open slot, click
-- one in a group to take it out, drag a name onto any slot (whoever's there swaps). Click a spec to change it for
-- this comp. Raiders see the same groups, read-only, under a line saying where they are.
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local CLASS_WORD = { WARRIOR = L["Warrior"], PALADIN = L["Paladin"], HUNTER = L["Hunter"], ROGUE = L["Rogue"], PRIEST = L["Priest"],
    SHAMAN = L["Shaman"], MAGE = L["Mage"], WARLOCK = L["Warlock"], DRUID = L["Druid"] }
local SLOT_H = 20

-- the name being dragged: a label at the cursor
local drag
local function DragLabel()
    if not drag then
        drag = CreateFrame("Frame", nil, UIParent)
        drag:SetSize(140, 20)
        drag:SetFrameStrata("TOOLTIP")
        UI.Fill(drag, "bg2")
        drag.text = UI.Text(drag, 13, "text")
        drag.text:SetPoint("LEFT", 6, 0)
        drag:Hide()
        drag:SetScript("OnUpdate", function(self)
            -- the button let go: drop it where the cursor is (the game doesn't always tell the button that
            -- started the drag, so we watch for it ourselves)
            if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") and self.view then
                local f = self.view
                self.view = nil
                RV.StopDrag(f)
                return
            end
            if not GetCursorPosition then return end
            local x, y = GetCursorPosition()
            local sc = UIParent:GetEffectiveScale()
            self:ClearAllPoints()
            self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x / sc + 12, y / sc)
        end)
    end
    return drag
end
local function StartDrag(f, name)
    f.dragging = name
    local d = DragLabel()
    d.text:SetText(FT.Name(name))
    d.view = f
    d:Show()
end
-- is the cursor over this frame (by its own edges, so nothing on top of it gets in the way)
local function Over(frame)
    if not (frame and frame:IsVisible()) then return false end
    if frame.IsMouseOver then
        local ok, yes = pcall(frame.IsMouseOver, frame)
        if ok then return yes and true or false end
    end
    if not GetCursorPosition then return false end
    local x, y = GetCursorPosition()
    local sc = frame:GetEffectiveScale()
    x, y = x / sc, y / sc
    local l, r, t, b = frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom()
    return l and r and t and b and x >= l and x <= r and y >= b and y <= t or false
end
local function StopDrag(f)
    local name = f.dragging
    f.dragging = nil
    if drag then drag:Hide(); drag.view = nil end
    if not name then return end
    -- the slot under the cursor; else the group under it (its first open slot); else the class list: out
    for _, cell in ipairs(f.cells) do
        for s, slot in ipairs(cell.slots) do
            if Over(slot) then RV.Drop(f, name, cell.party, s) return end
        end
    end
    for _, cell in ipairs(f.cells) do
        if Over(cell) then
            local cells = R.Cells(R.Key())
            for s = 1, 5 do if not (cells[cell.party] and cells[cell.party][s]) then RV.Drop(f, name, cell.party, s) return end end
            RV.Drop(f, name, cell.party, 5)
            return
        end
    end
    if Over(f.palette) then R.Unplace(name, R.Key()); RV.Show(f) end
end
RV.StopDrag = StopDrag
function RV.Drop(f, name, party, slot)
    if not f.editable or not Lab.Officer() then return end
    R.Place(name, party, slot, R.Key())
    RV.Show(f)
end

local function NameButton(parent, f, h)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(h or SLOT_H)
    b.hl = UI.Tex(b, "BACKGROUND", "hl", 0.6)
    b.hl:SetAllPoints()
    b.hl:Hide()
    b.text = UI.Text(b, 12, "text")
    b.text:SetPoint("LEFT", 6, 0)
    b.text:SetPoint("RIGHT", -4, 0)
    b:SetScript("OnEnter", function(self) self.hl:Show(); if self.name then Lab.PlayerTip(self, self.name) end end)
    b:SetScript("OnLeave", function(self) self.hl:Hide(); GameTooltip:Hide() end)
    if b.RegisterForDrag then b:RegisterForDrag("LeftButton") end
    b:SetScript("OnDragStart", function(self) if self.name and f.editable and Lab.Officer() then StartDrag(f, self.name) end end)
    b:SetScript("OnDragStop", function() StopDrag(f) end)
    return b
end

function RV.Build(p, top, editable)
    local f = CreateFrame("Frame", nil, p)
    f:SetPoint("TOPLEFT", top, "BOTTOMLEFT", -2, -10)
    f:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    f.editable = editable
    local opts = {}
    for _, k in ipairs(D.raidOrder) do
        opts[#opts + 1] = { k, FT.Sample.raidInfo[k].name .. " (" .. FT.Sample.raidInfo[k].size .. ")" }
    end
    f.raid = UI.Segmented(f, opts, function(v) R.key = v; RV.Show(f) end, 24)
    f.raid:SetPoint("TOPLEFT", 0, 0)
    -- raiders: where you are (or that you're not on it)
    f.info = UI.Text(f, 14, "text")
    f.info:SetPoint("LEFT", f.raid, "RIGHT", 16, 0)
    f.info:SetPoint("RIGHT", 0, 0)
    -- the counts and the comp's line (officers)
    f.buffs = UI.Text(f, 12, "muted")
    if editable then
        f.suggest = UI.Button(f, L["Suggest"], nil, 24, "primary", function()
            R.SetAll(R.Suggest(), R.Key())
            FT.Print(L["groups suggested: an officer, tanks and healers in each, the raid buffs covered, raiders who need the same drops split up. Swap anyone you like."])
            RV.Show(f)
        end)
        f.suggest:FitText(26)
        f.suggest:SetPoint("TOPRIGHT", 0, 0)
        f.clear = UI.Button(f, L["Reset"], nil, 24, "default", function() R.Clear(R.Key()); RV.Show(f) end)
        f.clear:FitText(26)
        f.clear:SetPoint("RIGHT", f.suggest, "LEFT", -6, 0)
        f.share = UI.Button(f, L["Share"], nil, 24, "default", function()
            local r = R.Get(R.Key())
            R.SetAll(r and r.g or {}, R.Key())
            FT.Print(L["roster shared with the guild: everyone sees their group."])
        end)
        f.share:FitText(26)
        f.share:SetPoint("RIGHT", f.clear, "LEFT", -6, 0)
        f.save = UI.Button(f, L["Save"], nil, 24, "default", function()
            if f.nameBox:IsShown() then
                local name = f.nameBox:GetText()
                if R.SavePreset(name, R.Key()) then FT.Print(string.format(L["preset saved: %s"], name)) end
                f.nameBox:SetText(""); f.nameBox:Hide(); f.nameBox:ClearFocus()
                RV.Show(f)
            else
                f.nameBox:Show(); f.nameBox:SetFocus()
            end
        end)
        f.save:FitText(26)
        f.save:SetPoint("RIGHT", f.share, "LEFT", -6, 0)
        -- (v1.8) Raid-Helper's sign-ups into this raid's roster
        f.rh = UI.Button(f, L["Raid-Helper"], nil, 24, "default", function() FT.RHWin.Show(R.Key()) end)
        f.rh:FitText(26)
        f.presets = UI.Dropdown(f, 150, {}, function(v)
            local what, name = v:match("^(%a+):(.*)$")
            if what == "apply" then
                local gone = R.ApplyPreset(name, R.Key()) or {}
                FT.Print(string.format(L["preset applied: %s"], name) .. (#gone > 0 and ("  " .. string.format(L["not around: %s"], table.concat(gone, ", "))) or ""))
            elseif what == "del" then
                R.DeletePreset(name, R.Key())
            end
            RV.Show(f)
        end)
        f.presets:SetPoint("RIGHT", f.save, "LEFT", -6, 0)
        f.rh:SetPoint("RIGHT", f.presets, "LEFT", -6, 0)
        f.nameBox = UI.Input(f, 150, 24, L["Preset name"], nil, function() f.save.onClick(f.save) end)
        f.nameBox:SetPoint("RIGHT", f.save, "LEFT", -6, 0)
        f.nameBox:SetFrameLevel((f.presets:GetFrameLevel() or 1) + 2)
        f.nameBox:Hide()
        -- the raiders by class (not placed yet)
        f.palette = UI.Panel(f, "bg1", "line")
        f.cols = {}
        for i, class in ipairs(CLASSES) do
            local c = CreateFrame("Frame", nil, f.palette)
            c.class = class
            c.head = UI.Title(c, 12, "text")
            c.head:SetPoint("TOPLEFT", 6, -6)
            c.head:SetText("|cff" .. (FT.CLASS_HEX[class] or "ffffff") .. CLASS_WORD[class] .. "|r")
            c.btns = {}
            for k = 1, 8 do
                local b = NameButton(c, f, SLOT_H)
                b:SetPoint("TOPLEFT", 0, -(UI.RowH(22) + (k - 1) * (SLOT_H + 1)))
                b:SetPoint("RIGHT", c, "RIGHT", -2, 0)
                b:SetScript("OnClick", function(self)
                    if not (self.name and Lab.Officer()) then return end
                    if not R.AddFirst(self.name, R.Key()) then FT.Print(L["every slot is taken: take someone out first."]) end
                    RV.Show(f)
                end)
                c.btns[k] = b
            end
            c.more = UI.Text(c, 11, "dim")
            f.cols[i] = c
        end
        -- the raid's buffs and debuffs
        f.side = UI.Panel(f, "bg1", "line")
    else
        f.lobby = UI.Panel(f, "bg1", "line")
        f.lobbyBig = UI.Title(f.lobby, 20, "text")
        f.lobbyBig:SetPoint("TOPLEFT", 16, -12)
        f.lobbyBig:SetPoint("RIGHT", -16, 0)
        f.lobbySub = UI.Text(f.lobby, 13, "muted")
        f.lobbySub:SetPoint("TOPLEFT", f.lobbyBig, "BOTTOMLEFT", 0, -6)
        f.lobbySub:SetPoint("RIGHT", -16, 0)
        -- what the raid brings, under the groups
        f.side = UI.Panel(f, "bg1", "line")
    end
    -- the raid's buffs and debuffs: a heading each, the names in columns (lit: someone brings it)
    f.sideRows = {}
    for k = 1, #R.COMP + 2 do
        local t = CreateFrame("Frame", nil, f.side)
        t:SetHeight(UI.Size(12) + 4)
        t.text = UI.Text(t, 12, "text")
        t.text:SetPoint("LEFT")
        t.text:SetPoint("RIGHT")
        t:EnableMouse(true)
        t:SetScript("OnEnter", function(self) if self.tip then UI.TipText(self, self.tip[1], self.tip[2]) end end)
        t:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.sideRows[k] = t
    end
    f.sideHeads = { UI.Text(f.side, 11, "muted"), UI.Text(f.side, 11, "muted") }
    -- the groups (up to eight)
    f.cells = {}
    for party = 1, 8 do
        local cell = UI.Panel(f, "bg1", "line")
        cell.party = party
        cell.title = UI.Title(cell, 12, "accent")
        cell.title:SetPoint("TOPLEFT", 8, -6)
        cell.slots = {}
        for s = 1, 5 do
            local b = NameButton(cell, f, SLOT_H)
            b:SetPoint("TOPLEFT", 4, -(UI.RowH(22) + (s - 1) * (SLOT_H + 2)))
            b:SetPoint("RIGHT", cell, "RIGHT", -4, 0)
            b.spec = CreateFrame("Button", nil, b)
            b.spec:SetPoint("RIGHT", -2, 0)
            b.spec:SetSize(UI.Size(12) * 6.5, SLOT_H)
            b.spec.text = UI.Text(b.spec, 12, "muted", "RIGHT")
            b.spec.text:SetPoint("RIGHT")
            b.spec.text:SetPoint("LEFT")
            b.text:SetPoint("RIGHT", b.spec, "LEFT", -4, 0)
            b.spec:SetScript("OnClick", function()
                if b.name and f.editable and Lab.Officer() then R.CycleSpec(b.name, R.Key()); RV.Show(f) end
            end)
            b.spec:SetScript("OnEnter", function(self)
                if f.editable and b.name then UI.TipText(self, (self.full and (self.full .. "  ·  ") or "") .. L["Spec in this comp"], L["Click to change it for this comp. Their own spec stays as they locked it."]) end
            end)
            b.spec:SetScript("OnLeave", function() GameTooltip:Hide() end)
            b:SetScript("OnClick", function(self)
                if not (self.name and f.editable and Lab.Officer()) then return end
                R.Unplace(self.name, R.Key())
                RV.Show(f)
            end)
            cell.slots[s] = b
        end
        -- this group's buffs, under it
        cell.brings = UI.Text(cell, 11, "muted")
        cell.brings:SetPoint("BOTTOMLEFT", 8, 6)
        cell.brings:SetPoint("RIGHT", -6, 0)
        f.cells[party] = cell
    end
    function f.Layout(w, h)
        local key = R.Key()
        local P = R.Parties(key)
        local top = UI.RowH(32)
        local sideW = f.editable and math.floor(math.max(210, w * 0.21)) or 0
        local lw = w - (f.editable and (sideW + GAP) or 0)
        if f.editable then
            -- the class list: as tall as its longest column (up to 8 names)
            local most = 1
            for _, c in ipairs(f.cols) do most = math.max(most, c.n or 0) end
            -- (eight groups need the room: four names a class, then "+N more")
            f.palRows = P > 4 and 4 or 8
            local ph = UI.RowH(22) + math.min(f.palRows, most) * (SLOT_H + 1) + 10
            f.palette:ClearAllPoints()
            f.palette:SetPoint("TOPLEFT", 0, -top)
            f.palette:SetSize(lw, ph)
            local cw = (lw - 8) / #CLASSES
            for i, c in ipairs(f.cols) do
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", f.palette, "TOPLEFT", 4 + (i - 1) * cw, 0)
                c:SetSize(cw, ph)
            end
            f.buffs:ClearAllPoints()
            f.buffs:SetPoint("TOPLEFT", f.palette, "BOTTOMLEFT", 2, -8)
            f.buffs:SetWidth(lw - 4)
            top = top + ph + UI.RowH(30)
            f.side:ClearAllPoints()
            f.side:SetPoint("TOPRIGHT", 0, -UI.RowH(32))
            f.side:SetSize(sideW, h - UI.RowH(32))
        else
            f.lobby:ClearAllPoints()
            f.lobby:SetPoint("TOPLEFT", 0, -top)
            f.lobby:SetSize(w, UI.RowH(64))
            top = top + UI.RowH(64) + GAP
        end
        -- groups: four across; eight in two rows. Raiders get the buffs under the groups.
        -- (raiders: two across up to four groups, so Barrow Deeps reads as Raid 1 over Raid 2)
        -- (two across when there's room for it; else four in a row)
        local under = f.editable and 0 or (UI.RowH(30) + 4 * (UI.Size(11) + 4) + GAP)
        local extra = f.editable and UI.RowH(18) or 6
        local across, rows, room, slotH
        for _, a in ipairs((P <= 4) and { 2, 4 } or { math.min(4, P) }) do
            across = math.min(a, P)
            rows = math.ceil(P / across)
            room = (h - top - under - GAP * (rows - 1)) / rows
            slotH = math.floor(math.min(UI.RowH(f.editable and 30 or 34), (room - UI.RowH(22) - extra - 6) / 5 - 2))
            if slotH >= UI.Size(12) + 6 then break end
        end
        local gw = (lw - GAP * (across - 1)) / across
        if slotH < 16 and f.editable then extra = 0; slotH = math.floor((room - UI.RowH(22) - 6) / 5 - 2) end
        slotH = math.max(UI.Size(13) + 2, slotH)
        f.noBrings = extra == 0
        local gh = UI.RowH(22) + 5 * (slotH + 2) + extra + 4
        for _, cell in ipairs(f.cells) do
            for s, b in ipairs(cell.slots) do
                b:SetHeight(slotH)
                b.spec:SetHeight(slotH)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", cell, "TOPLEFT", 4, -(UI.RowH(22) + (s - 1) * (slotH + 2)))
                b:SetPoint("RIGHT", cell, "RIGHT", -4, 0)
            end
        end
        if not f.editable then
            f.side:ClearAllPoints()
            f.side:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(top + rows * (gh + GAP)))
            f.side:SetPoint("RIGHT", 0, 0)
            f.side:SetHeight(under - GAP)
        end
        for party, cell in ipairs(f.cells) do
            cell:ClearAllPoints()
            if party <= P then
                local r, c = math.floor((party - 1) / across), (party - 1) % across
                cell:SetPoint("TOPLEFT", f, "TOPLEFT", c * (gw + GAP), -(top + r * (gh + GAP)))
                cell:SetSize(gw, gh)
                cell:Show()
            else
                cell:Hide()
            end
        end
    end
    UI.OnSize(f, function(_, w, h) f.Layout(w, h); if f:IsVisible() then RV.Show(f, true) end end)
    return f
end

-- the raid's buffs and debuffs: officers, at the side in two columns; raiders, under the groups across
function RV.Side(f, placed, key)
    local comp = R.CompOf(placed, key)
    if not f.editable then
        -- raiders: two wrapped lines, what the raid has lit, what it lacks dim
        for _, row in ipairs(f.sideRows) do row:Hide() end
        local w = math.max(200, (f.side:GetWidth() or 600) - 24)
        local y = -10
        for hk, kind in ipairs({ "buff", "debuff" }) do
            local bits = {}
            for _, e in ipairs(comp) do
                if e.kind == kind then bits[#bits + 1] = e.ok and FT.C("up", e.short) or FT.C("dim", e.short) end
            end
            local head = f.sideHeads[hk]
            head:ClearAllPoints()
            head:SetPoint("TOPLEFT", f.side, "TOPLEFT", 12, y)
            head:SetWidth(w)
            local text = FT.C("muted", string.upper(kind == "buff" and L["Buffs"] or L["Debuffs"])) .. "   " .. table.concat(bits, "  ·  ")
            y = y - UI.Wrap(head, text, w) - 8
        end
        return
    end
    local sw, sh = f.side:GetWidth() or 200, f.side:GetHeight() or 300
    local cols = f.editable and 2 or math.max(2, math.min(7, math.floor((sw - 24) / 130)))
    local cw = (sw - 24) / cols
    local rowH = UI.Size(12) + 6
    local i, y = 0, -10
    for hk, kind in ipairs({ "buff", "debuff" }) do
        local head = f.sideHeads[hk]
        head:ClearAllPoints()
        if f.editable or hk == 1 then
            head:SetPoint("TOPLEFT", f.side, "TOPLEFT", 12, y)
        else
            head:SetPoint("TOPLEFT", f.side, "TOPLEFT", 12, y)
        end
        local n = 0
        for _, e in ipairs(comp) do if e.kind == kind then n = n + 1 end end
        head:SetText(string.upper(kind == "buff" and L["Buffs"] or L["Debuffs"]) .. "  " .. FT.C("dim", ""))
        y = y - UI.Size(11) - 8
        local k = 0
        for _, e in ipairs(comp) do
            if e.kind == kind then
                i, k = i + 1, k + 1
                local row = f.sideRows[i]
                local c, r = (k - 1) % cols, math.floor((k - 1) / cols)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", f.side, "TOPLEFT", 12 + c * cw, y - r * rowH)
                row:SetWidth(cw - 6)
                local label = e.need > 1 and string.format("%s %d/%d", e.short, math.min(e.have, e.need), e.need) or e.short
                UI.FitBits(row.text, e.ok and (FT.C("up", "+ ") .. label) or FT.C("dim", "- " .. label))
                row.tip = { e.label, #e.who > 0 and table.concat(e.who, ", ") or L["Nobody in the groups brings it."] }
                row:Show()
            end
        end
        y = y - math.ceil(k / cols) * rowH - 8
    end
    for k = i + 1, #f.sideRows do f.sideRows[k]:Hide() end
end

function RV.Show(f, noLayout)
    -- the roster is Barrow Deeps and Hyjal: any other night opens on Barrow Deeps
    if not FT.Sample.raidInfo[R.Key()] then R.key = "bd" end
    local key = R.Key()
    f.raid:SetValue(key)
    local r = R.Get(key)
    local has = r and r.g and next(r.g) ~= nil
    local cells, at = R.Cells(key)
    local officer = f.editable and Lab.Officer()
    -- the class list: everyone not in a group
    if f.editable then
        -- (v1.8) the guild's raiders, and anyone on this roster's bench (a Raid-Helper sign-up without GHCLabs)
        local cands, inPool = R.Pool(), {}
        for _, n in ipairs(cands) do inPool[n] = true end
        local extra = {}
        for n in pairs(r and r.g or {}) do if not inPool[n] then extra[#extra + 1] = n end end
        table.sort(extra)
        for _, n in ipairs(extra) do cands[#cands + 1] = n end
        for _, c in ipairs(f.cols) do
            local names = {}
            for _, n in ipairs(cands) do if not at[n] and R.ClassOf(n) == c.class then names[#names + 1] = n end end
            c.n = #names
            local cap = (R.Parties(key) > 4) and 4 or #c.btns
            for k, b in ipairs(c.btns) do
                local n = names[k]
                b:SetShown(n ~= nil and k <= cap and (k < cap or #names <= cap))
                b.name = n
                if n then UI.FitBits(b.text, FT.Name(n)) end
            end
            c.more:ClearAllPoints()
            c.more:SetPoint("TOPLEFT", c.btns[cap], "TOPLEFT", 6, -2)
            c.more:SetText(#names > cap and string.format(L["+%d more"], #names - cap + 1) or "")
        end
    end
    if not noLayout then
        local w, h = f:GetWidth() or 0, f:GetHeight() or 0
        if w > 0 then f.Layout(w, h) end
    end
    -- the groups
    for party, cell in ipairs(f.cells) do
        if cell:IsShown() then
            cell.title:SetText(R.PartyLabel(party, key))
            local names = {}
            for s, b in ipairs(cell.slots) do
                local n = cells[party] and cells[party][s]
                b.name = n
                if n then
                    names[#names + 1] = n
                    local me = n == D.me
                    UI.FitBits(b.text, FT.Name(n) .. (me and FT.C("accent", "  " .. L["(you)"]) or ""))
                    local sp, picked = R.SpecIn(n, key)
                    -- the spec's full name when it fits next to the name, else its short one; the box takes
                    -- only the room its text needs, the name the rest
                    local room = math.max(30, (b:GetWidth() or 160) * 0.45)
                    local label = Team.SpecName(sp) or ""
                    b.spec.text:SetText(label)
                    if (b.spec.text:GetStringWidth() or 0) > room then label = Team.SpecShort(sp) or label; b.spec.text:SetText(label) end
                    b.spec:SetWidth(math.min(room, (b.spec.text:GetStringWidth() or 0) + 4))
                    UI.FitBits(b.spec.text, FT.C(picked and "gold" or "muted", label))
                    b.spec.full = Team.SpecName(sp)
                    b.spec:Show()
                else
                    UI.FitBits(b.text, FT.C("dim", officer and L["empty"] or "-"))
                    b.spec:Hide()
                end
            end
            if f.editable and not f.noBrings then
                local bits = {}
                for _, e in ipairs(R.CompOf(names, key)) do if e.have > 0 and e.kind == "buff" then bits[#bits + 1] = e.short end end
                UI.FitBits(cell.brings, #bits > 0 and table.concat(bits, " · ") or L["No group buffs yet"])
            else
                UI.FitBits(cell.brings, "")
            end
        end
    end
    if f.editable then
        -- counts, and the buffs and debuffs the whole raid has
        local t, h, d = R.Counts(key)
        local placed = R.Placed(key)
        UI.FitBits(f.buffs, string.format(L["%d tanks · %d healers · %d DPS"], t, h, d) .. "  ·  " .. string.format(L["%d of %d placed"], #placed, R.Parties(key) * 5)
            .. FT.C("dim", "  ·  " .. L["click a name to add it, click it in a group to take it out, or drag it to a slot"]))
        RV.Side(f, placed, key)
        -- the presets
        local opts = {}
        for _, n in ipairs(R.Presets(key)) do opts[#opts + 1] = { "apply:" .. n, string.format(L["Apply: %s"], n) } end
        for _, n in ipairs(R.Presets(key)) do opts[#opts + 1] = { "del:" .. n, FT.C("dim", string.format(L["Delete: %s"], n)) } end
        f.presets:SetOptions(opts)
        f.presets.label:SetText(#opts > 0 and string.format(L["Presets (%d)"], #opts / 2) or L["No presets yet"])
        f.presets:SetUsable(#opts > 0)
        for _, b in ipairs({ f.suggest, f.clear, f.share, f.save, f.presets }) do b:SetShown(officer) end
        f.clear:SetShown(officer and has)
        f.share:SetShown(officer and has)
        f.save:SetShown(officer and has)
        f.presets:SetShown(officer and not f.nameBox:IsShown())
        f.info:SetPoint("RIGHT", f.presets, "LEFT", -8, 0)
        UI.FitBits(f.info, "")
    else
        RV.Side(f, R.Placed(key), key)
        -- the lobby: where you are, in a word; nothing to see yet; or not on it this time
        local _, atMe = nil, at[D.me]
        if not has then
            f.lobbyBig:SetText(FT.C("dim", L["No roster yet"]))
            f.lobbySub:SetText(L["The officers post it before the raid. It shows here, and on Me."])
        elseif atMe then
            f.lobbyBig:SetText(FT.C("up", string.format(L["You're in: %s"], R.PartyLabel(math.floor(atMe / 10), key))))
            UI.FitBits(f.lobbySub, R.MyLine(D.me, key) or "")
        else
            f.lobbyBig:SetText(FT.C("muted", L["You're not on this roster"]))
            f.lobbySub:SetText(L["Not this time. Here's who's going."])
        end
        f.info:SetText("")
    end
end

---------------------------------------------------------------------------
-- Officer: Roster (first: set it up before the raid)
---------------------------------------------------------------------------
local RO = {}
FT.Pages.oroster = RO
function RO.Build(p)
    RO.title, RO.lead = Head(p, L["Roster"])
    RO.test = UI.Button(p, L["Test mode"], nil, 26, "default", function() FT.TestPanel.Show() end)
    RO.test:FitText(30)
    RO.test:SetPoint("TOPRIGHT", -PAD, -PAD)
    RO.sr = UI.Button(p, L["Soft reserves"], nil, 26, "default", function() FT.OpenSoftRes() end)
    RO.sr:FitText(30)
    RO.sr:SetPoint("RIGHT", RO.test, "LEFT", -8, 0)
    -- (Update 3) the pause switch: plain rolls for the rest of tonight, on every copy (Extra/Spare3.lua)
    RO.pause = UI.Button(p, L["Pause: plain rolls tonight"], nil, 26, "default", function()
        FT.Pause.Set(not FT.Pause.On())
        RO.Show()
    end)
    RO.pause:FitText(30)
    RO.pause:SetTip(L["Pause"], L["Something's wrong tonight? Everyone's GHCLabs stops calling loot until the night ends: plain main spec rolls, still recorded. Click again to turn it back on."])
    -- (Update 18) Call the raid: a banner for everyone online with GHCLabs (Extra/UI12.lua)
    RO.call = UI.Button(p, L["Call the raid"], nil, 26, "primary", function() FT.RaidCall.Open() end)
    RO.call:FitText(30)
    RO.call:SetTip(L["Call the raid"], L["A banner with the ready-check sound for everyone online with GHCLabs: Coming, Late or Can't tonight. Officers only, once every 5 minutes."])
    RO.view = RV.Build(p, RO.lead, true)
end
function RO.Show()
    -- the resistance line before a raid that needs it (from everyone's prep)
    local line = L["Build the comp: groups of five, what each brings. Everyone sees the groups."]
    local board, key = FT.Prep.Board()
    local st = key and FT.Prep.Settings(key)
    if st and st.target and st.school then
        local ok, n = 0, 0
        for _, b in ipairs(board) do if b.r then n = n + 1; if (b.r.resist or 0) >= st.target then ok = ok + 1 end end end
        line = string.format(L["%s resistance: %d of %d raiders have %d."], st.school:sub(1, 1):upper() .. st.school:sub(2), ok, n, st.target)
    end
    UI.FitBits(RO.lead, line)
    RO.sr:Hide()   -- (Update 15) soft reserves were only for the 40, which runs its own loot system
    local paused = FT.Pause and FT.Pause.On()
    RO.pause:SetLabel(paused and L["Resume GHCLabs"] or L["Pause: plain rolls tonight"])
    RO.pause:FitText(30)
    RO.pause:ClearAllPoints()
    RO.pause:SetPoint("RIGHT", RO.sr:IsShown() and RO.sr or RO.test, "LEFT", -8, 0)
    RO.call:ClearAllPoints()
    RO.call:SetPoint("RIGHT", RO.pause, "LEFT", -8, 0)
    RO.lead:SetPoint("RIGHT", RO.call, "LEFT", -12, 0)
    if paused then UI.FitBits(RO.lead, FT.C("gold", string.format(L["Paused by %s: plain rolls until the night ends."], FT.Name(FT.Pause.By() or "?"))) .. "  ·  " .. line) end
    RV.Show(RO.view)
end
FT.On("FT_SOFTRES_CHANGED", function() if RO.view and RO.view:IsVisible() then RO.Show() end end)
FT.On("FT_PAUSE", function() if RO.view and RO.view:IsVisible() then RO.Show() end end)

-- the soft reserve paste box (softres.it: Export, then paste here)
local srBox
function FT.OpenSoftRes()
    if not srBox then
        srBox = CreateFrame("Frame", "GHCLabsSoftRes", UIParent, UI.EdgeTemplate())
        srBox:SetSize(560, 330)
        srBox:SetPoint("CENTER", 0, 60)
        srBox:SetFrameStrata("DIALOG")
        srBox:EnableMouse(true)
        UI.Skin(srBox, "popup", "bg1")
        table.insert(UISpecialFrames, "GHCLabsSoftRes")
        srBox.title = UI.Title(srBox, 16, "text")
        srBox.title:SetPoint("TOPLEFT", 16, -14)
        srBox.title:SetText(L["Soft reserves"])
        local x = UI.CloseButton(srBox, function() srBox:Hide() end, 26)
        x:SetPoint("TOPRIGHT", -4, -4)
        srBox.hint = UI.Text(srBox, 12, "muted")
        srBox.hint:SetPoint("TOPLEFT", srBox.title, "BOTTOMLEFT", 0, -6)
        srBox.hint:SetPoint("RIGHT", -16, 0)
        srBox.hint:SetText(L["On softres.it: Export, copy it all, then paste it here (Ctrl+V)."])
        srBox.area = UI.Panel(srBox, "bg2", "line")
        srBox.area:SetPoint("TOPLEFT", srBox.hint, "BOTTOMLEFT", 0, -10)
        srBox.area:SetPoint("BOTTOMRIGHT", -16, 56)
        srBox.edit = CreateFrame("EditBox", nil, srBox.area)
        if srBox.edit.SetMultiLine then pcall(srBox.edit.SetMultiLine, srBox.edit, true) end
        srBox.edit:SetPoint("TOPLEFT", 8, -8)
        srBox.edit:SetPoint("BOTTOMRIGHT", -8, 8)
        srBox.edit:SetFont(UI.FONT, UI.Size(12), "")
        srBox.edit:SetAutoFocus(false)
        srBox.edit:SetScript("OnEscapePressed", function() srBox:Hide() end)
        srBox.count = UI.Text(srBox, 12, "text")
        srBox.count:SetPoint("BOTTOMLEFT", 16, 22)
        srBox.save = UI.Button(srBox, L["Save and share"], nil, 28, "primary", function()
            local list, n = FT.SoftRes.Parse(srBox.edit:GetText())
            FT.SoftRes.Set(list)
            FT.Print(string.format(L["%d soft reserves saved and sent to the raid."], n))
            srBox:Hide()
        end)
        srBox.save:FitText(30)
        srBox.save:SetPoint("BOTTOMRIGHT", -16, 14)
        srBox.clear = UI.Button(srBox, L["Clear them"], nil, 28, "default", function() FT.SoftRes.Clear(); srBox:Hide() end)
        srBox.clear:FitText(30)
        srBox.clear:SetPoint("RIGHT", srBox.save, "LEFT", -8, 0)
    end
    srBox.edit:SetText("")
    srBox.count:SetText(string.format(L["Now: %d soft reserves"], FT.SoftRes.Count()))
    srBox:Show()
    srBox.edit:SetFocus()
end
FT.On("FT_ROSTER_SET", function() if RO.view and RO.view:IsVisible() then RV.Show(RO.view) end end)

---------------------------------------------------------------------------
-- Officer: Raiders (lists and cards, or the roster)
---------------------------------------------------------------------------
local OR = {}
FT.Pages.oraiders = OR

function OR.Build(p)
    OR.title, OR.lead = Head(p, L["Raiders"])

    OR.left = CreateFrame("Frame", nil, p)
    OR.left:SetPoint("TOPLEFT", OR.lead, "BOTTOMLEFT", -2, -14)
    OR.left:SetPoint("BOTTOMLEFT", PAD, PAD)
    OR.left:SetWidth(330)
    OR.box = UI.Panel(OR.left, "bg2", "line")
    OR.box:SetPoint("BOTTOMLEFT")
    OR.box:SetPoint("BOTTOMRIGHT")
    OR.box:SetHeight(UI.RowH(152) + 6 * TS())
    OR.list = UI.List(OR.left, {
        rowHeight = UI.RowH(28),
        setup = function(row)
            row.word = UI.Text(row, 12, "muted", "RIGHT")
            row.word:SetPoint("RIGHT", -10, 0)
            row.word:SetWidth(UI.Size(12) * 6)
            row.text = UI.Text(row, 14, "text")
            row.text:SetPoint("LEFT", 10, 0)
            row.text:SetPoint("RIGHT", row.word, "LEFT", -6, 0)
        end,
        update = function(row, r)
            if r.head then
                row.word:SetText("")
                row.text:SetText(FT.C("accent", string.upper(r.head)))
                return
            end
            row.text:SetText((r.place and FT.C("muted", r.place .. ".  ") or "") .. Lab.Who(r.name))
            local word = (r.word or ""):gsub(" " .. L["standing"] .. "$", "")
            row.word:SetText(word)
        end,
        onClick = function(r) if r.name then OR.selected = r.name; OR.Show() end end,
        isSelected = function(r) return r.name ~= nil and r.name == OR.selected end,
        onEnter = function(row, r) if r.name then Lab.PlayerTip(row, r.name) end end,
    })
    OR.list:SetPoint("TOPLEFT")
    OR.list:SetPoint("BOTTOMRIGHT", OR.box, "TOPRIGHT", 0, GAP)

    OR.who = UI.Text(OR.box, 14, "text")
    OR.who:SetPoint("TOPLEFT", 12, -12)
    OR.who:SetPoint("RIGHT", -12, 0)
    OR.moves = {}
    local moves = { { "up", L["Up one"] }, { "down", L["Down one"] }, { "bottom", L["To the bottom"] }, { "off", L["Off the lists"] } }
    for i, m in ipairs(moves) do
        local b = UI.Button(OR.box, m[2], 147, 30, "default", function()
            local name = OR.selected
            if not name then return end
            local role, place = R.RoleOf(name), nil
            for j, n in ipairs(D.lists[role or ""] or {}) do if n == name then place = j end end
            local Move = FT.Pages.olists.Move
            if m[1] == "off" then Move(name, "off")
            elseif role and place then Move(name, role, m[1] == "up" and place - 1 or m[1] == "down" and place + 1 or 999) end
            OR.Show()
        end)
        b:SetPoint("TOPLEFT", OR.who, "BOTTOMLEFT", ((i - 1) % 2) * 155, -10 - math.floor((i - 1) / 2) * 36)
        OR.moves[i] = b
    end
    local opts = {}
    for _, r in ipairs(D.roles) do opts[#opts + 1] = { r.key, D.roleName[r.key] } end
    OR.listLabel = UI.Text(OR.box, 12, "muted")
    OR.listLabel:SetPoint("TOPLEFT", OR.moves[3], "BOTTOMLEFT", 0, -12)
    OR.listLabel:SetText(L["Their list:"])
    function OR.PickList(v)
        if OR.selected then FT.Pages.olists.Move(OR.selected, v, 999); OR.Show() end
    end
    OR.role = UI.Dropdown(OR.box, 190, opts, function(v) OR.PickList(v) end)
    OR.role:SetPoint("LEFT", OR.listLabel, "RIGHT", 10, 0)

    OR.card = FT.Profile.New(p)
    OR.card:SetPoint("TOPLEFT", OR.left, "TOPRIGHT", GAP, 0)
    OR.card:SetPoint("BOTTOMRIGHT", -PAD, PAD)

end

function OR.Show()
    OR.lead:SetText(L["Every raider by their list. Click one: move them, and see their card, gear and bags."])
    local rows, placed = {}, {}
    for _, r in ipairs(D.roles) do
        rows[#rows + 1] = { head = D.roleName[r.key] }
        for i, n in ipairs(D.lists[r.key] or {}) do
            placed[n] = true
            rows[#rows + 1] = { name = n, place = i, role = r.key, word = FT.Memory.Standing(n).word }
        end
    end
    local loose = {}
    for name in pairs(D.players) do if not placed[name] then loose[#loose + 1] = name end end
    table.sort(loose)
    if #loose > 0 then
        rows[#rows + 1] = { head = L["Not on a list"] }
        for _, n in ipairs(loose) do rows[#rows + 1] = { name = n, word = FT.Memory.Standing(n).word } end
    end
    OR.list:SetItems(rows, true)
    if not OR.selected or not D.players[OR.selected] then
        for _, r in ipairs(rows) do if r.name then OR.selected = r.name break end end
    end
    local name = OR.selected
    local role, place
    for _, r in ipairs(rows) do if r.name == name then role, place = r.role, r.place end end
    UI.FitBits(OR.who, name and (Lab.Who(name) .. FT.C("muted", "  ·  " .. (role and string.format(L["#%d of %d on %s"], place, #D.lists[role], D.roleName[role]) or L["not on a list"]))) or FT.C("dim", L["Pick a raider"]))
    for i, b in ipairs(OR.moves) do b:SetUsable(name ~= nil and (role ~= nil or i == 4)) end
    OR.role:SetValue(role)
    if name then FT.Profile.Fill(OR.card, name, name ~= D.me) end
end
FT.On("FT_BAGS_CHANGED", function() if OR.card and OR.card:IsVisible() then OR.Show() end end)

-- a raider's card, from anywhere (officers)
function FT.OpenRaider(who)
    OR.selected = who
    FT.Show("oraiders")
end

---------------------------------------------------------------------------
-- Officer: Bank (raid mats and the guild bank)
---------------------------------------------------------------------------
local BK = {}
FT.Pages.bank = BK
local bkView = "mats"

local function ToMenu(anchor, id)
    UI.Confirm({
        title = string.format(L["Where %s goes"], FT.ItemText(id)),
        text = L["A crafter's name, or bank for the guild bank. Every raider holding it sees it on their profile."],
        input = Mats.Where(id) or "",
        ok = L["Save and share"],
        onOK = function(text)
            text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
            if text:lower() == "bank" or text:lower() == "guild bank" then text = "bank" end
            Mats.SetTo(id, text)
            BK.Show()
        end,
    })
end

function BK.Build(p)
    BK.title, BK.lead = Head(p, L["Bank"])
    BK.seg = UI.Segmented(p, { { "mats", L["Raid mats"] }, { "bank", L["Guild bank"] } }, function(v) bkView = v; BK.Show() end, 26)
    BK.seg:SetPoint("TOPRIGHT", -PAD, -PAD)
    BK.sample = Lab.SampleTag(p)
    BK.sample:SetPoint("RIGHT", BK.seg, "LEFT", -12, 0)
    BK.list = UI.List(p, {
        rowHeight = UI.RowH(46) + 2 * TS(),
        setup = function(row)
            row.icon = UI.Icon(row, 28)
            row.icon:SetPoint("LEFT", 10, 0)
            row.given = UI.Button(row, L["Given"], 84, 28, "default")
            row.given:SetPoint("RIGHT", -10, 0)
            row.to = UI.Button(row, L["Goes to..."], 104, 28, "default")
            row.to:SetPoint("RIGHT", row.given, "LEFT", -6, 0)
            row.right = UI.Text(row, 14, "text", "RIGHT")
            row.right:SetPoint("RIGHT", -12, 0)
            row.right:SetWidth(UI.Size(14) * 5)
            row.text = UI.Text(row, 14, "text")
            row.text:SetPoint("TOPLEFT", 48, -6)
            row.sub = UI.Text(row, 12, "muted")
            row.sub:SetPoint("BOTTOMLEFT", 48, 6)
        end,
        update = function(row, r)
            row.icon:SetItem(r.id)
            local mats = r.who ~= nil
            row.given:SetShown(mats and Lab.Officer() and r.owed > 0)
            row.to:SetShown(mats and Lab.Officer())
            row.right:SetShown(not mats)
            local anchor = mats and (Lab.Officer() and row.to or nil) or row.right
            for _, t in ipairs({ row.text, row.sub }) do
                t:SetPoint("RIGHT", anchor or row, anchor and "LEFT" or "RIGHT", -10, 0)
            end
            if mats then
                UI.FitBits(row.text, Lab.Who(r.who) .. "  ·  " .. r.n .. " " .. FT.ItemText(r.id))
                local state = r.owed > 0 and FT.C("gold", string.format(L["still has %d"], r.owed)) or FT.C("up", L["all handed over"])
                UI.FitBits(row.sub, L["Goes to"] .. " " .. Mats.ToText(r.to) .. "  ·  " .. state .. "  ·  " .. FT.AgoTime(r.last))
                row.given.onClick = function() Mats.MarkGiven(r.who, r.id); BK.Show() end
                row.to.onClick = function(self) ToMenu(self, r.id) end
            else
                UI.FitBits(row.text, FT.ItemText(r.id))
                UI.FitBits(row.sub, r.tab or "")
                row.right:SetText(tostring(r.n))
            end
        end,
        onEnter = function(row, r)
            GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetItemByID, GameTooltip, r.id)
            GameTooltip:Show()
        end,
    })
    BK.list:SetPoint("TOPLEFT", BK.lead, "BOTTOMLEFT", -2, -14)
    BK.list:SetPoint("BOTTOMRIGHT", -PAD, PAD)
end

function BK.Show()
    BK.seg:SetValue(bkView)
    BK.sample:SetShown(true)
    if bkView == "mats" then
        BK.lead:SetText(L["Every crafting material looted in a raid, by who has it. Say once where each kind goes; a trade to them (or a deposit in the guild bank) marks it given."])
        BK.list:SetEmptyText(L["No raid mats looted yet."])
        BK.list:SetItems(Mats.Rows(), true)
    else
        local b = Bank.Get()
        if b then
            local g = math.floor((b.money or 0) / 10000)
            BK.lead:SetText(string.format(L["Last read by %s, %s  ·  %s gold  ·  %d tabs. Officers' copies read it each time one opens the guild bank."], FT.Name(b.by or "?"), FT.AgoTime(b.ts), BreakUpLargeNumbers and BreakUpLargeNumbers(g) or tostring(g), #(b.tabs or {})))
        else
            BK.lead:SetText(L["Not read yet: open the guild bank once and your copy reads every tab you can see, for the other officers too."])
        end
        BK.list:SetEmptyText(L["Nothing to show yet."])
        BK.list:SetItems(Bank.Rows(), true)
    end
end
FT.On("FT_MATS_CHANGED", function() if BK.list and BK.list:IsVisible() then BK.Show() end end)
FT.On("FT_BANK_CHANGED", function() if BK.list and BK.list:IsVisible() then BK.Show() end end)

---------------------------------------------------------------------------
-- The test panel
---------------------------------------------------------------------------
local TP = {}
FT.TestPanel = TP
local panel

-- (Update 7) raiders get the loot drops only; officers get everything
local RAIDER_SCENES = { gold = true, silver = true, three = true, close = true }
local SCENES = {
    { "gold", L["An epic drops"] }, { "close", L["Too close: roll-off"] }, { "three", L["3 drops at once"] }, { "silver", L["A blue drops"] },
    { "pass", L["Everyone passes"] },
    { "ready", L["Ready check"] }, { "boss", L["Boss kill"] }, { "split", L["Two 10-man groups"] }, { "pugs", L["Pug raid (2SR)"] },
    { "fix", L["Something to fix"] }, { "mats", L["Raid mats"] },
}

local function BuildPanel()
    panel = CreateFrame("Frame", "GHCLabsTest", UIParent, UI.EdgeTemplate())
    panel:SetFrameStrata("HIGH")
    panel:SetToplevel(true)
    panel:SetSize(330, 100)
    panel:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -40, -160)
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    panel:SetScale(FT.S.scale or 1)
    UI.Skin(panel, "popup", "bg1")
    table.insert(UISpecialFrames, "GHCLabsTest")
    panel.title = UI.Title(panel, 16, "text")
    panel.title:SetPoint("TOPLEFT", 16, -14)
    panel.title:SetText(L["Test"])
    panel.titleFor = function(officer) panel.title:SetText(officer and L["Test"] or L["Try a loot drop"]) end
    panel.x = UI.CloseButton(panel, function() panel:Hide() end, 24)
    panel.x:SetPoint("TOPRIGHT", -4, -4)
    panel.tag = UI.Text(panel, 11, "orange", "RIGHT")
    panel.tag:SetPoint("RIGHT", panel.x, "LEFT", -6, 0)
    panel.tag:SetText(L["Only you see this"])
    panel.view = UI.Segmented(panel, { { "officer", L["See as officer"] }, { "raider", L["See as raider"] } }, function(v) Test.SetView(v) end, 28)
    panel.night = UI.Button(panel, L["Play a full raid night"], 298, 34, "primary", function() Test.Night() end)
    -- the one thing here that does reach people: a line to every copy in the guild, to check messages get through
    panel.msg = UI.Button(panel, L["Message check (reaches the guild)"], 298, 30, "default", function() FT.MessageCheck.Show() end)
    panel.tour = UI.Button(panel, L["Show me every screen"], 298, 30, "default", function() Test.Tour() end)
    panel.btns = {}
    for i, s in ipairs(SCENES) do
        panel.btns[i] = UI.Button(panel, s[2], 145, 30, "default", function() Test.Play(s[1]) end)
    end
    panel.note = UI.Text(panel, 11, "dim")
    panel.stop = UI.Button(panel, L["End test"], 298, 30, "default", function() Test.Stop(); TP.Draw() end)
end

function TP.Draw()
    if not panel then return end
    local y = 14 + UI.Size(16) + 14
    local officer = FT.Officers.IsMe()
    panel.titleFor(officer)
    panel.view:SetShown(officer)
    if officer then
        panel.view:ClearAllPoints()
        panel.view:SetPoint("TOPLEFT", 16, -y)
        panel.view:SetValue(FT.state.tools ~= false and "officer" or "raider")
        y = y + 28 + 10
    end
    panel.night:SetShown(officer)
    panel.tour:SetShown(officer)
    panel.msg:SetShown(officer)
    if officer then
        panel.night:ClearAllPoints()
        panel.night:SetPoint("TOPLEFT", 16, -y)
        y = y + 34 + 8
        panel.tour:ClearAllPoints()
        panel.tour:SetPoint("TOPLEFT", 16, -y)
        y = y + 30 + 8
        panel.msg:ClearAllPoints()
        panel.msg:SetPoint("TOPLEFT", 16, -y)
        y = y + 30 + 10
    end
    local n = 0
    for i, b in ipairs(panel.btns) do
        local show = officer or RAIDER_SCENES[SCENES[i][1]]
        b:SetShown(show and true or false)
        if show then
            n = n + 1
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 16 + ((n - 1) % 2) * 153, -(y + math.floor((n - 1) / 2) * 36))
        end
    end
    y = y + math.ceil(n / 2) * 36 + 6
    panel.note:ClearAllPoints()
    panel.note:SetPoint("TOPLEFT", 16, -y)
    local h = UI.Wrap(panel.note, not officer and L["Try a loot drop: you'll see the game's roll frame and what GHCLabs says about it. Nothing reaches anyone."]
        or (Test.on and L["Test mode is on: made-up raiders on every screen. Nothing reaches the guild or the raid."])
        or L["Any button starts test mode: made-up raiders on every screen, nothing reaches anyone."], 298)
    y = y + h + 10
    panel.stop:ClearAllPoints()
    panel.stop:SetPoint("TOPLEFT", 16, -y)
    panel.stop:SetShown(Test.on)
    if Test.on then y = y + 30 end
    panel:SetHeight(y + 16)
end

function TP.Show()
    if not panel then BuildPanel() end
    if not Test.on then Test.Start() end
    TP.Draw()
    panel:Show()
    panel:Raise()
end
function TP.Frame() return panel end
FT.On("FT_TEST_CHANGED", function() if panel and panel:IsShown() then TP.Draw() end end)

---------------------------------------------------------------------------
-- The message check: type a line, every GHCLabs copy in the guild gets it (a chat line on their screen) and
-- answers, so you see whose copy heard it. "Who has GHCLabs?" asks every copy to answer with its version.
-- Hidden addon messages, like everything else; it works in test mode too (it's meant to reach people).
---------------------------------------------------------------------------
local MC = {}
FT.MessageCheck = MC
local mcFrame
local log = {}         -- newest first: { t = time, text = line }
local sentAt = {}      -- id -> GetTime() when it went out
local heard = {}       -- id -> { names in order }
local function Short(n) return FT.Roster.Short(tostring(n or "")) end
local function Me() return FT.Me() end
local function Clean(text) return (tostring(text or ""):gsub("[\t|]", " "):gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 180)) end
local function Where()
    if IsInGuild and IsInGuild() then return "GUILD" end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
end
local function Log(text)
    table.insert(log, 1, { t = FT.Time(), text = text })
    while #log > 12 do table.remove(log) end
    if mcFrame and mcFrame:IsShown() then MC.Draw() end
end
local function NewID() return string.format("%s%d", Me() or "?", math.floor((GetTime() or 0) * 1000) % 1000000) end

function MC.Send(text)
    text = Clean(text)
    local ch = Where()
    if text == "" then return end
    if not ch then Log(FT.C("orange", L["Not in a guild or group: nobody to send to."])) return end
    local id = NewID()
    sentAt[id], heard[id] = GetTime(), {}
    FT.Comm.Raw(table.concat({ "CT", id, text }, "\t"), ch)
    local held = FT.Comm.Held()
    Log(FT.C("gold", L["You"]) .. ": " .. text .. "  " .. FT.C("dim", held and L["(waits for combat to end)"] or string.format(L["(sent to %s)"], ch:lower())))
end

function MC.Ping()
    local ch = Where()
    if not ch then Log(FT.C("orange", L["Not in a guild or group: nobody to ask."])) return end
    local id = NewID()
    sentAt[id], heard[id] = GetTime(), {}
    FT.Comm.Raw("CP\t" .. id, ch)
    Log(FT.C("gold", L["You"]) .. ": " .. FT.C("muted", L["who has GHCLabs? (answers come in below)"]))
end

-- someone's line: show it, and tell them it got here
FT.Comm.On("CT", function(f, sender)
    local who = Short(sender)
    if who == Me() then
        local id = f[2]
        if id and heard[id] and not heard[id].echo then heard[id].echo = true; Log(FT.C("dim", L["Your line went out: the game handed it back."])) end
        return
    end
    local text = Clean(f[3])
    if text == "" then return end
    FT.Print(FT.C("orange", L["Message check"]) .. "  " .. FT.Name(who) .. ": " .. text)
    Log(FT.Name(who) .. ": " .. text)
    FT.Comm.Raw("CA\t" .. tostring(f[2] or ""), "WHISPER", sender)
end)
-- "got it"
FT.Comm.On("CA", function(f, sender)
    local id, who = f[2], Short(sender)
    if not (id and heard[id]) or who == Me() then return end
    table.insert(heard[id], who)
    Log(FT.C("up", L["Got it"]) .. ": " .. FT.Name(who) .. FT.C("dim", string.format("  %.1fs", GetTime() - (sentAt[id] or GetTime()))))
end)
-- "who has GHCLabs?": every copy answers with its version
FT.Comm.On("CP", function(f, sender)
    if Short(sender) == Me() then return end
    FT.Comm.Raw("CQ\t" .. tostring(f[2] or "") .. "\t" .. tostring(FT.VERSION), "WHISPER", sender)
end)
FT.Comm.On("CQ", function(f, sender)
    local id, who = f[2], Short(sender)
    if not (id and heard[id]) then return end
    table.insert(heard[id], who)
    local v = tostring(f[3] or "?")
    local same = v == tostring(FT.VERSION)
    Log(FT.C("up", L["Has it"]) .. ": " .. FT.Name(who) .. "  " .. FT.C(same and "dim" or "gold", same and v or (v .. "  " .. L["(not your version)"]))
        .. FT.C("dim", string.format("  %.1fs", GetTime() - (sentAt[id] or GetTime()))))
end)

local function BuildMC()
    mcFrame = CreateFrame("Frame", "GHCLabsMessageCheck", UIParent, UI.EdgeTemplate())
    local f = mcFrame
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetSize(380, 300)
    f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -390, -160)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:SetScale(FT.S.scale or 1)
    UI.Skin(f, "popup", "bg1")
    table.insert(UISpecialFrames, "GHCLabsMessageCheck")
    f.title = UI.Title(f, 16, "text")
    f.title:SetPoint("TOPLEFT", 16, -14)
    f.title:SetText(L["Message check"])
    f.x = UI.CloseButton(f, function() f:Hide() end, 24)
    f.x:SetPoint("TOPRIGHT", -4, -4)
    f.lead = UI.Text(f, 12, "muted")
    f.box = UI.Input(f, 260, 26, L["Type a line for the guild's copies"], nil, function(text) MC.Send(text); f.box:SetValue("") end)
    f.send = UI.Button(f, L["Send"], 74, 26, "primary", function() MC.Send(f.box:GetText()); f.box:SetValue("") end)
    f.ping = UI.Button(f, L["Who has GHCLabs?"], 348, 28, "default", function() MC.Ping() end)
    f.lines = {}
    for i = 1, 12 do f.lines[i] = UI.Text(f, 12, "text") end
    f.empty = UI.Text(f, 12, "dim")
end

function MC.Draw()
    local f = mcFrame
    if not f then return end
    local W = 348
    local y = 14 + UI.Size(16) + 10
    f.lead:ClearAllPoints()
    f.lead:SetPoint("TOPLEFT", 16, -y)
    y = y + UI.Wrap(f.lead, L["Sends a hidden line to every GHCLabs copy in the guild. It shows in their chat, and each copy answers, so you see whose copy heard it."], W) + 10
    f.box:ClearAllPoints()
    f.box:SetPoint("TOPLEFT", 16, -y)
    f.box:SetWidth(W - 74 - 8)
    f.send:ClearAllPoints()
    f.send:SetPoint("LEFT", f.box, "RIGHT", 8, 0)
    y = y + UI.ControlH(26) + 8
    f.ping:ClearAllPoints()
    f.ping:SetPoint("TOPLEFT", 16, -y)
    y = y + UI.ControlH(28) + 12
    local lh = UI.Size(12) + 6
    f.empty:ClearAllPoints()
    f.empty:SetPoint("TOPLEFT", 16, -y)
    f.empty:SetText(#log == 0 and L["Nothing yet. Send a line, or ask who has GHCLabs."] or "")
    for i, fs in ipairs(f.lines) do
        local e = log[i]
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", 16, -(y + (i - 1) * lh))
        fs:SetWidth(W)
        if e then UI.FitBits(fs, FT.C("dim", date("%H:%M", e.t)) .. "  " .. e.text) else fs:SetText("") end
    end
    y = y + math.max(1, #log) * lh + 12
    f:SetHeight(y)
end

function MC.Show()
    if not mcFrame then BuildMC() end
    MC.Draw()
    mcFrame:Show()
    mcFrame:Raise()
end
function MC.Frame() return mcFrame end

---------------------------------------------------------------------------
-- Officer: People. Who the officers are (the guild's leaders always; anyone a leader makes one), and everyone
-- else: their line, attendance, whether they have GHCLabs. Leaders: Make officer on any row.
---------------------------------------------------------------------------
local PE = {}
FT.Pages.people = PE

local function Everyone()
    local seen, out = {}, {}
    local function Add(n) if n and not seen[n] then seen[n] = true; out[#out + 1] = n end end
    for n in pairs(D.players or {}) do Add(n) end
    for _, n in ipairs(FT.Roster.List()) do Add(n) end
    for _, o in ipairs(FT.Officers.List()) do Add(o.name) end
    table.sort(out)
    return out
end

-- (Update 3) People, simpler (Jay: too busy): one line of counts, filters, one clean line per raider, and a side
-- panel with everything for whoever you click (spec and Unlock, raid jobs incl. main tank and off-tank, Make
-- officer, attendance, waiting, enchants, passes, version). The launch reset lives in Settings.
local filter, picked = "all", nil
local function Status(n)
    if not (FT.db.roster[n] or n == D.me) then return L["no GHCLabs"], "down" end
    if D.live and FT.Ready then
        local x = FT.Ready.Of(n)
        if not x.current then return L["needs: update"], "gold" end
        if not x.spec then return L["needs: spec"], "gold" end
        if not x.locked then return L["needs: spec lock"], "gold" end
        if x.ench and x.enchOf and x.enchOf > 0 and x.ench < x.enchOf then return L["needs: enchants"], "gold" end
        return L["ready"], "up"
    end
    local spec, locked = Team.SpecOf(n)
    if not spec then return L["needs: spec"], "gold" end
    if not locked then return L["needs: spec lock"], "gold" end
    return L["ready"], "up"
end
local function Tags(n)
    local t = {}
    local roles = R.Roles(n)
    for _, r0 in ipairs(R.ROLES) do if roles[r0[1]] then t[#t + 1] = r0[2] end end
    if FT.Officers.IsLeader(n) then t[#t + 1] = L["guild leader"] elseif FT.Officers.Is(n) then t[#t + 1] = L["Officer"] end
    return t
end
local function IsTank(n)
    local roles = R.Roles(n)
    return roles.maintank or roles.offtank or R.RoleOf(n) == "tank"
end

function PE.Build(p)
    PE.title, PE.lead = Head(p, L["People"])
    PE.reset = UI.Button(p, L["Launch reset"], nil, 24, "default", function() FT.LaunchReset.Ask() end)
    PE.reset:FitText(26)
    PE.reset:SetPoint("TOPRIGHT", -PAD, -PAD)
    PE.reset:Hide()
    PE.copy = UI.Button(p, L["Copy for Discord"], nil, 24, "default", function()
        Lab.ShowCopy(L["Who still needs what"], FT.Ready.Discord(), L["Copy it, then paste it in Discord."])
    end)
    PE.copy:FitText(26)
    PE.copy:SetPoint("TOPRIGHT", -PAD, -PAD)
    PE.recap = UI.Button(p, L["Night recap"], nil, 24, "default", function() FT.Recap.Show() end)
    PE.recap:FitText(26)
    PE.recap:SetPoint("RIGHT", PE.copy, "LEFT", -8, 0)
    PE.lead:SetPoint("RIGHT", PE.recap, "LEFT", -12, 0)
    -- the counts: click to copy who still needs what (and errors, feedback) for Discord
    PE.errs = CreateFrame("Button", nil, p)
    PE.errs:SetPoint("TOPLEFT", PE.lead, "BOTTOMLEFT", 0, -10)
    PE.errs:SetPoint("RIGHT", -PAD, 0)
    PE.errs:SetHeight(UI.RowH(18))
    PE.errs.text = UI.Text(PE.errs, 14, "text")
    PE.errs.text:SetPoint("LEFT")
    PE.errs.text:SetPoint("RIGHT")
    PE.errs:SetScript("OnClick", function() Lab.ShowCopy(L["Who still needs what"], FT.Ready.Discord(), L["Copy it, then paste it in Discord."]) end)
    -- the filters, and the longest dry spells beside them
    PE.filter = UI.Segmented(p, { { "all", L["All"] }, { "needs", L["Needs something"] }, { "tanks", L["Tanks"] }, { "officers", L["Officers"] } },
        function(v) filter = v; PE.Show() end, 22)
    PE.filter:SetPoint("TOPLEFT", PE.errs, "BOTTOMLEFT", 0, -10)
    PE.dry = UI.Text(p, 12, "muted", "RIGHT")
    PE.dry:SetPoint("LEFT", PE.filter, "RIGHT", 16, 0)
    PE.dry:SetPoint("RIGHT", -PAD, 0)
    -- the side panel: whoever you clicked
    local sd = UI.Panel(p, "bg2", "line")
    PE.side = sd
    sd:SetWidth(UI.Size(14) * 22)
    -- below the filters, on the right (the counts line runs the page's width)
    sd:SetPoint("TOPRIGHT", PE.errs, "BOTTOMRIGHT", 0, -(UI.ControlH(22) + 20))
    sd:SetPoint("BOTTOM", 0, PAD)
    sd.name = UI.Title(sd, 16, "text")
    sd.name:SetPoint("TOPLEFT", 14, -12)
    sd.name:SetPoint("RIGHT", -14, 0)
    sd.spec = UI.Text(sd, 13, "muted")
    sd.spec:SetPoint("TOPLEFT", sd.name, "BOTTOMLEFT", 0, -4)
    sd.spec:SetPoint("RIGHT", -14, 0)
    sd.unlock = UI.Button(sd, L["Unlock spec"], nil, 22, "default", function()
        if picked and Team.UnlockSpec(picked) then FT.Print(string.format(L["%s's spec is unlocked: they can pick again."], picked)) end
        PE.Show()
    end)
    sd.unlock:FitText(24)
    sd.unlock:SetPoint("TOPLEFT", sd.spec, "BOTTOMLEFT", 0, -8)
    sd.jobsTitle = UI.Text(sd, 12, "accent")
    sd.jobsTitle:SetPoint("TOPLEFT", sd.unlock, "BOTTOMLEFT", 0, -12)
    sd.jobsTitle:SetText(L["Raid jobs"])
    sd.jobs = {}
    for i, r0 in ipairs(R.ROLES) do
        local c = UI.Check(sd, r0[2], function(on) if picked then R.SetRole(picked, r0[1], on and true or false); PE.Show() end end)
        c.key = r0[1]
        sd.jobs[i] = c
    end
    sd.facts = UI.Text(sd, 13, "text")
    sd.officer = UI.Button(sd, "", nil, 24, "default")
    sd.officer:SetPoint("BOTTOMLEFT", 14, 12)
    sd.officer:SetPoint("BOTTOMRIGHT", -14, 12)
    -- the list: one line each
    PE.list = UI.List(p, {
        rowHeight = UI.RowH(30),
        setup = function(row)
            row.status = UI.Text(row, 12, "up", "RIGHT")
            row.status:SetPoint("RIGHT", -10, 0)
            row.status:SetWidth(UI.Size(12) * 10)
            row.word = UI.Text(row, 12, "muted")
            row.word:SetPoint("LEFT", 10 + UI.Size(14) * 8, 0)
            row.word:SetWidth(UI.Size(12) * 15)
            row.text = UI.Text(row, 14, "text")
            row.text:SetPoint("LEFT", 10, 0)
            row.text:SetPoint("RIGHT", row.word, "LEFT", -6, 0)
            row.tags = UI.Text(row, 12, "accent")
            row.tags:SetPoint("LEFT", row.word, "RIGHT", 6, 0)
            row.tags:SetPoint("RIGHT", row.status, "LEFT", -8, 0)
            row.sel = UI.Tex(row, "BACKGROUND", "sel", 0.10)
            row.sel:SetAllPoints()
        end,
        update = function(row, n)
            row.who = n
            UI.FitBits(row.text, Lab.Who(n))
            local spec, locked = Team.SpecOf(n)
            UI.FitBits(row.word, spec and ((Team.SpecName(spec) or spec) .. (locked and FT.C("up", " " .. L["locked"]) or FT.C("gold", " " .. L["not locked"]))) or FT.C("dim", L["no spec yet"]))
            UI.FitBits(row.tags, table.concat(Tags(n), " · "))
            local st, col = Status(n)
            UI.FitBits(row.status, FT.C(col, st))
            row.sel:SetShown(n == picked)
        end,
        onClick = function(n) picked = n; PE.Show() end,
        onEnter = function(row, n) Lab.PlayerTip(row, n) end,
    })
    PE.list:SetPoint("TOPLEFT", PE.filter, "BOTTOMLEFT", -8, -10)
    PE.list:SetPoint("BOTTOMRIGHT", sd, "BOTTOMLEFT", -10, 0)
end

-- the side panel for one raider
function PE.Side(n)
    local sd = PE.side
    if not n then sd:Hide() return end
    sd:Show()
    local Off = FT.Officers
    local leader, officer = Off.IsLeader(n), Off.Is(n)
    local p0 = D.players[n] or {}
    UI.FitBits(sd.name, Lab.Who(n))
    local spec, locked = Team.SpecOf(n)
    UI.FitBits(sd.spec, spec and ((Team.SpecName(spec) or spec) .. "  ·  " .. (locked and FT.C("up", L["locked"]) or FT.C("gold", L["not locked"]))) or FT.C("dim", L["no spec yet"]))
    local isOff = Lab.Officer()
    sd.unlock:SetShown(isOff and locked == true)
    -- raid jobs, two columns
    local roles = R.Roles(n)
    local colW = (sd:GetWidth() or 300) / 2 - 14
    local top = sd.unlock:IsShown() and sd.unlock or sd.spec
    sd.jobsTitle:ClearAllPoints()
    sd.jobsTitle:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -12)
    local showJobs = isOff and FT.Feature("raidRoles")
    sd.jobsTitle:SetShown(showJobs and true or false)
    local y = 0
    for i, c in ipairs(sd.jobs) do
        c:ClearAllPoints()
        local col, rowI = (i - 1) % 2, math.floor((i - 1) / 2)
        c:SetPoint("TOPLEFT", sd.jobsTitle, "BOTTOMLEFT", col * colW, -6 - rowI * UI.RowH(22))
        if c.SetChecked then c:SetChecked(roles[c.key] and true or false) end
        c:SetShown(showJobs and true or false)
        y = rowI
    end
    -- the facts
    local att = string.format(L["%d of %d raids"], math.min(p0.att or 0, D.raids or 1), math.max(1, D.raids or 1))
    local wait = FT.Factors.Wait and FT.Factors.Wait(n)
    local passes, small = FT.Factors.PassCount(n, 30)
    local lines = {
        FT.C("muted", L["Attendance"]) .. "  " .. att,
        FT.C("muted", L["Waiting"]) .. "  " .. (wait and string.format(wait == 1 and L["1 night"] or L["%d nights"], wait) or "-"),
        FT.C("muted", L["Passes (30 days)"]) .. "  " .. (passes > 0 and FT.C("gold", string.format(passes == 1 and L["1 real upgrade"] or L["%d real upgrades"], passes)) or L["none"])
            .. (small > 0 and FT.C("dim", "  ·  " .. string.format(L["%d small"], small)) or ""),
    }
    if D.live and FT.Ready and (FT.db.roster[n] or n == D.me) then
        local x = FT.Ready.Of(n)
        if x.ench and x.enchOf and x.enchOf > 0 then
            lines[#lines + 1] = FT.C("muted", L["Enchants"]) .. "  " .. string.format(L["%s of %d"], (x.ench % 1 == 0) and tostring(x.ench) or string.format("%.1f", x.ench), x.enchOf)
        end
        lines[#lines + 1] = FT.C("muted", L["GHCLabs"]) .. "  " .. (x.current and FT.C("up", tostring(x.ver or "?") .. ", " .. L["up to date"]) or FT.C("gold", tostring(x.ver or "?") .. ", " .. L["old version"]))
    elseif not (FT.db.roster[n] or n == D.me) then
        lines[#lines + 1] = FT.C("down", L["no GHCLabs"])
    end
    local role, place = R.RoleOf(n), nil
    for i, x in ipairs(D.lists[role or ""] or {}) do if x == n then place = i end end
    if FT.Feature("lines") and role and place then lines[#lines + 1] = FT.C("muted", L["Line"]) .. "  " .. string.format(L["#%d %s"], place, D.roleName[role] or role) end
    sd.facts:ClearAllPoints()
    if showJobs then sd.facts:SetPoint("TOPLEFT", sd.jobsTitle, "BOTTOMLEFT", 0, -12 - (y + 1) * UI.RowH(22))
    else sd.facts:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -12) end
    UI.Wrap(sd.facts, table.concat(lines, "\n"), (sd:GetWidth() or 300) - 28)
    -- officers: the guild's leaders make them
    local canSet = Off.IsLeaderMe() and not leader
    sd.officer:SetShown(canSet)
    if canSet then
        sd.officer:SetLabel(officer and L["Remove officer"] or L["Make officer"])
        sd.officer.onClick = function()
            Off.Set(n, not officer)
            FT.Print(string.format(officer and L["%s is no longer an officer."] or L["%s is now an officer."], n))
            PE.Show()
        end
    end
end

function PE.Select(n) picked = n; PE.Show() end

function PE.Show()
    PE.lead:SetText(L["Click someone: their spec, raid jobs, passes and more are on the right."])
    local all = Everyone()
    -- the counts
    local ready, have, old = 0, 0, 0
    local shown = {}
    -- (Update 14, Jay: counts don't help) who to nudge, by name, grouped by what they need
    local nudge, order = {}, { L["needs: update"], L["needs: spec"], L["needs: spec lock"], L["needs: enchants"], L["no GHCLabs"] }
    for _, n in ipairs(all) do
        local st = Status(n)
        if st ~= L["no GHCLabs"] then have = have + 1 end
        if st == L["ready"] then ready = ready + 1 end
        if st == L["needs: update"] then old = old + 1 end
        if st ~= L["ready"] then nudge[st] = nudge[st] or {}; table.insert(nudge[st], n) end
        local keep = filter == "all" or (filter == "needs" and st ~= L["ready"]) or (filter == "tanks" and IsTank(n))
            or (filter == "officers" and FT.Officers.Is(n))
        if keep then shown[#shown + 1] = n end
    end
    local errs = FT.Ready.Errors()
    local fbs = FT.Feedback and FT.Feedback.List() or {}
    local NUDGE = { [L["needs: update"]] = L["Update"], [L["needs: spec"]] = L["Pick a spec"], [L["needs: spec lock"]] = L["Lock spec"],
        [L["needs: enchants"]] = L["Enchants"], [L["no GHCLabs"]] = L["No GHCLabs"] }
    local bits = {}
    for _, st in ipairs(order) do
        local list = nudge[st]
        if list and #list > 0 then
            table.sort(list)
            local names = #list > 4 and (table.concat(list, ", ", 1, 4) .. string.format(L[" +%d"], #list - 4)) or table.concat(list, ", ")
            bits[#bits + 1] = FT.C("gold", NUDGE[st] .. ":") .. " " .. names
        end
    end
    if #bits == 0 then bits[1] = FT.C("up", L["Everyone's ready."]) end
    -- error reports and feedback only when there are some, and only as a count to copy
    if #errs + #fbs > 0 then bits[#bits + 1] = FT.C("muted", string.format(L["%d reports to copy"], #errs + #fbs)) end
    UI.FitBits(PE.errs.text, table.concat(bits, "  ·  "))
    PE.filter:SetValue(filter)
    local dry = FT.Factors.DrySpells and FT.Factors.DrySpells(3) or {}
    local db = {}
    for i, r in ipairs(dry) do db[#db + 1] = FT.Name(r.who) .. FT.C("muted", " " .. (i == 1 and string.format(L["%d nights"], r.wait) or tostring(r.wait))) end
    UI.FitBits(PE.dry, FT.C("muted", L["Longest without an epic:"]) .. " " .. (#db > 0 and table.concat(db, "  ·  ") or FT.C("dim", L["nobody yet"])))
    if picked then
        local still = false
        for _, n in ipairs(shown) do if n == picked then still = true end end
        if not still then picked = nil end
    end
    picked = picked or shown[1]
    PE.list:SetItems(shown, true)
    PE.Side(picked)
end
FT.On("FT_RANKS_CHANGED", function() if PE.list and PE.list:IsVisible() then PE.Show() end end)
FT.On("FT_ERRORS", function() if PE.list and PE.list:IsVisible() then PE.Show() end end)

-- someone new says hello: a leader's copy tells them who the officers are
local catchOfficers = Team.CatchUpMore
function Team.CatchUpMore(name, theirStamp)
    if catchOfficers then catchOfficers(name, theirStamp) end
    local o = FT.db.shared.officers
    if FT.Officers.IsLeaderMe() and o and (o.ts or 0) > (theirStamp or 0) then FT.Officers.Send("WHISPER", name) end
end
