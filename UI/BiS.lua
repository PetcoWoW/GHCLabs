-- GHCLabs: BiS. wowtbc.gg's lists for WoW Forever (Data/BiS.lua, from the BiS robot) on a character panel: your
-- character in the middle, the slots around it as on the game's character sheet, each with its best item and a
-- tick when you're wearing it. Pick a slot for the best item and the ones after it, with real tooltips: shift-click
-- links one in chat, ctrl-click tries it on. "Try it on" dresses your character in the whole list. Where an item
-- comes from is in its tooltip. Officers can make another item the best for a slot; everyone gets the change.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local Lab = FT.Lab

local P = {}
FT.Pages.bis = P

local PAD = 14
local SLOT = 40
local DOLL_W = 470
local LEFT_SLOTS = { "head", "neck", "shoulder", "back", "chest", "wrist" }
local RIGHT_SLOTS = { "hands", "waist", "legs", "feet", "finger 1", "finger 2", "trinket 1", "trinket 2" }
local BOTTOM_SLOTS = { "weapon", "off hand", "ranged" }
local SLOT_NAME = {
    head = L["Head"], neck = L["Neck"], shoulder = L["Shoulder"], back = L["Back"], chest = L["Chest"], wrist = L["Wrist"],
    hands = L["Hands"], waist = L["Waist"], legs = L["Legs"], feet = L["Feet"], ["finger 1"] = L["Ring 1"], ["finger 2"] = L["Ring 2"],
    ["trinket 1"] = L["Trinket 1"], ["trinket 2"] = L["Trinket 2"], weapon = L["Main hand"], ["off hand"] = L["Off hand"], ranged = L["Ranged"],
}
-- the game's equipment slots, for the "you're wearing it" tick
local INV = { head = { 1 }, neck = { 2 }, shoulder = { 3 }, back = { 15 }, chest = { 5 }, wrist = { 9 }, hands = { 10 }, waist = { 6 },
    legs = { 7 }, feet = { 8 }, ["finger 1"] = { 11, 12 }, ["finger 2"] = { 11, 12 }, ["trinket 1"] = { 13, 14 }, ["trinket 2"] = { 13, 14 },
    weapon = { 16 }, ["off hand"] = { 17 }, ranged = { 18 } }
-- (Update 19, Jay) three tabs: Raid first, then the two pre-raid lists
local PHASE_NAME = { ["pre-raid"] = L["Pre-BiS"], ["pre-raid-realistic"] = L["Pre-BiS realistic"], ["t1"] = L["Raid"] }
local PHASE_ORDER = { t1 = 1, ["pre-raid"] = 2, ["pre-raid-realistic"] = 3 }

local spec, phase, slot
-- (v1.11) the enchants view: every slot's recommended enchant on one screen
local enchView = false
-- (v1.11) your gear points: what each slot and enchant adds to Gear and enchants
local gearView = false
-- (Update 2) officers: Edit mode (Extra/Spare2.lua). Click an item, then a button; everyone gets the change.
local editMode, editSel = false, nil
-- (Update 3) How it counts: a short card on how your gear choices count (Jay: like Loot's How it works)
local howView = false

local function Data() return FT.BiSData or { specs = {}, lists = {}, items = {}, phases = {} } end

local function PhaseName(ph)
    return PHASE_NAME[ph] or (ph:gsub("-", " "):gsub("^%l", string.upper))
end

-- a slot's items, best first: an officer's pick goes to the top
local function Rows(sl)
    local list = (((Data().lists[spec] or {})[phase] or {})[sl]) or {}
    local picked, by = FT.Share.Pick(spec or "", phase or "", sl)
    local out = {}
    if picked then out[1] = { id = picked, picked = true, by = by } end
    -- (Update 12) WoWSims' pick is the BiS: first (after an officer's pick), then wowtbc.gg's list
    local ws = FT.WowSims and FT.WowSims.Spec(spec)
    -- (Update 19) on a raid phase, WoWSims' raid set (where it has one); before raids, its pre-raid set
    local wsGear = ws and ((phase or ""):match("^t%d") and ws.raid or (not (phase or ""):match("^t%d") and ws.gear))
    local wsId = wsGear and wsGear[sl]
    -- (officers' Edit mode works on wowtbc.gg's list as it is: WoWSims' pick isn't put on top there)
    if editMode then wsId = nil end
    if wsId and wsId ~= picked then out[#out + 1] = { id = wsId, ws = true, tbc = list[1] and list[1][1] == wsId } end
    for _, e in ipairs(list) do
        if e[1] ~= picked and e[1] ~= wsId then out[#out + 1] = { id = e[1], delta = e[2], officer = e[4] } end
    end
    -- MythicSim's pick: marked where it's in the list, added at the end where it isn't
    local S = FT.SimData
    local sim = S and ((S.mythic and S.mythic.bis and S.mythic.bis[spec or ""]) or (not wsId and S.bis and S.bis[spec or ""]))
    local simId = sim and sim[sl]
    if simId then
        local found
        for _, r in ipairs(out) do if r.id == simId then r.sim, found = true, true end end
        if not found then out[#out + 1] = { id = simId, sim = true, extra = true } end
    end
    for i, r in ipairs(out) do r.rank = i end
    -- (v1.11) My picks: on your own spec, what you wear in this slot when it isn't listed (you may use it on purpose)
    if spec and spec == FT.Team.MySpec() and GetInventoryItemID then
        for _, inv in ipairs(INV[sl] or {}) do
            local ok, have = pcall(GetInventoryItemID, "player", inv)
            local listed = false
            for _, r in ipairs(out) do if r.id == have then listed = true end end
            if ok and have and not listed then out[#out + 1] = { id = have, rank = #out + 1, worn = true } end
        end
    end
    return out
end
local function MineHere() return spec and spec == FT.Team.MySpec() end
-- your pick's state in words
local function PickState(id)
    local MP = FT.MyPicks
    if not (MP and MineHere() and MP.Get(slot) == id) then return nil end
    local by = MP.Approved(FT.Data.me, slot, id)
    if by then return FT.C("up", string.format(L["Your pick  ·  OK'd by %s"], by)) end
    if MP.Close(FT.Data.me, slot, id) then return FT.C("up", L["Your pick  ·  close enough: counts"]) end
    return FT.C("gold", L["Your pick  ·  waiting for an officer"])
end

local function Best(sl)
    local r = Rows(sl)[1]
    return r and r.id
end

local function Wearing(sl, id)
    if not (id and GetInventoryItemID) then return false end
    for _, inv in ipairs(INV[sl] or {}) do
        local ok, have = pcall(GetInventoryItemID, "player", inv)
        if ok and have == id then return true end
    end
    return false
end

local function Source(id)
    local b = Data().items[id]
    if not b then return "" end
    local s, t = b[3] or "", b[4] or ""
    if s ~= "" and t ~= "" and s ~= t then return s .. "  ·  " .. t end
    return s ~= "" and s or t
end

local function ItemLink(id)
    local _, _, _, _, link = FT.Item(id)
    return link or ("item:" .. id)
end

local function ItemTip(owner, id, extra)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local ok = GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, id)
    if not ok then GameTooltip:AddLine(FT.ItemText(id)) end
    local src = Source(id)
    if src ~= "" then GameTooltip:AddLine(" "); GameTooltip:AddLine(L["From:"] .. " " .. src, 0.87, 0.75, 0.42, true) end
    if extra then GameTooltip:AddLine(extra, 0.75, 0.78, 0.82, true) end
    GameTooltip:AddLine(L["Shift-click: link in chat  ·  Ctrl-click: try it on"], 0.58, 0.55, 0.5, true)
    GameTooltip:Show()
end

-- shift-click links it, ctrl-click tries it on; true when a modifier did something
local function Modified(id)
    if IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
        local _, _, _, _, link = FT.Item(id)
        if link then ChatEdit_InsertLink(link) end
        return true
    end
    if IsModifiedClick and IsModifiedClick("DRESSUP") then
        if P.model and P.model.TryOn then pcall(P.model.TryOn, P.model, ItemLink(id)) end
        return true
    end
    return false
end

---------------------------------------------------------------------------
-- The character panel
---------------------------------------------------------------------------
local function SlotButton(parent, sl)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(SLOT, SLOT)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.icon = UI.Icon(b, SLOT)
    b.icon:SetAllPoints()
    b.sel = b:CreateTexture(nil, "BACKGROUND", nil, -2)
    b.sel:SetPoint("TOPLEFT", -3, 3)
    b.sel:SetPoint("BOTTOMRIGHT", 3, -3)
    b.sel:SetColorTexture(UI.RGB("accent"))
    b.sel:Hide()
    -- (Update 12) the marks sit on a frame above the icon (the icon is a frame of its own and hid them)
    b.over = CreateFrame("Frame", nil, b)
    b.over:SetAllPoints()
    b.over:SetFrameLevel(b.icon:GetFrameLevel() + 3)
    b.tick = b.over:CreateTexture(nil, "OVERLAY")
    b.tick:SetSize(16, 16)
    b.tick:SetPoint("BOTTOMRIGHT", 3, -3)
    b.tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    b.tick:Hide()
    -- (v1.11) your own spec: this slot has a recommended enchant and yours has none
    b.noEnch = b.over:CreateTexture(nil, "OVERLAY")
    b.noEnch:SetSize(14, 14)
    b.noEnch:SetPoint("TOPLEFT", -3, 3)
    b.noEnch:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
    b.noEnch:Hide()
    -- (Update 11) your own spec: a strip under the slot, how much of the slot your gear counts (green all, gold part, red none)
    -- (Update 14, Jay: the tick hid under the strip, and 0.5s said nothing) a plain word on a dark band across the
    -- slot's foot: Full, 3/4, Half or None (how much of the slot your piece counts), and BiS at the top when it's the #1
    b.band = b.over:CreateTexture(nil, "ARTWORK")
    b.band:SetPoint("BOTTOMLEFT", 1, 1)
    b.band:SetPoint("BOTTOMRIGHT", -1, 1)
    b.band:SetHeight(13)
    b.band:SetColorTexture(0, 0, 0, 0.72)
    b.band:Hide()
    b.word = UI.Text(b.over, 10, "text", "CENTER")
    b.word:SetPoint("BOTTOMLEFT", 1, 1)
    b.word:SetPoint("BOTTOMRIGHT", -1, 1)
    b.word:SetHeight(13)
    b.bisTag = UI.Text(b.over, 10, "gold", "RIGHT")
    b.bisTag:SetPoint("TOPRIGHT", -2, -1)
    b.bisTag:SetText("BiS")
    b.bisTag:Hide()
    b.strip = b.band
    b.slot = sl
    b:SetScript("OnClick", function(self)
        if self.id and Modified(self.id) then return end
        enchView, gearView = false, false
        P.SelectSlot(self.slot)
    end)
    b:SetScript("OnEnter", function(self)
        if self.id then
            ItemTip(self, self.id, SLOT_NAME[self.slot] .. (self.wearing and ("  ·  " .. L["you're wearing it"]) or "")
                .. (self.ptsLine and ("\n" .. self.ptsLine) or "")
                .. (self.missingEnch and ("\n" .. string.format(L["No enchant yet: %s"], self.missingEnch)) or ""))
        else
            UI.TipText(self, SLOT_NAME[self.slot], L["No pick for this slot."])
        end
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function b:Update()
        local id = Best(self.slot)
        -- (Update 11) your own spec shows your gear (the best piece seen in the slot) unless Show BiS is ticked
        local cmp = P.Compare and P.Compare(self.slot)
        if cmp and not P.showBiS and cmp.nowId then id = cmp.nowId end
        self.id = id
        self.ptsLine = cmp and P.CompareLine(cmp) or nil
        if cmp and not P.showBiS then
            local c = cmp.credit or 0
            local word = c >= 1 and L["Full"] or c >= 0.75 and "3/4" or c > 0 and L["Half"] or L["None"]
            self.word:SetText(FT.C(c >= 1 and "up" or c > 0 and "gold" or "down", word))
            self.band:Show(); self.word:Show()
        else
            self.band:Hide(); self.word:Hide()
        end
        if id then
            self.icon:SetItem(id)
        else
            self.icon:SetIcon("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
        end
        -- (Update 12) "you wear it": the BiS piece, whichever piece the slot shows
        self.wearing = Wearing(self.slot, Best(self.slot))
        self.tick:Hide()
        self.bisTag:SetShown(self.wearing and not P.showBiS)
        self.sel:SetShown(self.slot == slot and not enchView)
        local st = P.EnchState and P.EnchState(self.slot)
        self.missingEnch = st and st.mine and st.have == 0 and st.name or nil
        self.noEnch:SetShown(self.missingEnch ~= nil)
    end
    return b
end

local function BuildDoll(p)
    local doll = UI.Panel(p, "bg1", "line")
    P.doll = doll
    doll:SetWidth(DOLL_W)
    P.slots = {}
    local y0 = -16
    for i, sl in ipairs(LEFT_SLOTS) do
        local b = SlotButton(doll, sl)
        b:SetPoint("TOPLEFT", 16, y0 - (i - 1) * (SLOT + 8))
        P.slots[#P.slots + 1] = b
    end
    for i, sl in ipairs(RIGHT_SLOTS) do
        local b = SlotButton(doll, sl)
        b:SetPoint("TOPRIGHT", -16, y0 - (i - 1) * (SLOT + 8))
        P.slots[#P.slots + 1] = b
    end
    for i, sl in ipairs(BOTTOM_SLOTS) do
        local b = SlotButton(doll, sl)
        b:SetPoint("BOTTOM", doll, "BOTTOM", (i - 2) * (SLOT + 10), 16)
        P.slots[#P.slots + 1] = b
    end
    -- your character, between the slots (the game's own model of you)
    local ok, m = pcall(CreateFrame, "DressUpModel", nil, doll)
    if ok and m then
        m:SetPoint("TOPLEFT", 16 + SLOT + 12, -16)
        m:SetPoint("BOTTOMRIGHT", -(16 + SLOT + 12), 16 + SLOT + 12)
        if m.SetUnit then pcall(m.SetUnit, m, "player") end
        if m.EnableMouse then m:EnableMouse(true) end
        -- drag to turn it
        if m.SetScript and m.SetFacing then
            m:SetScript("OnMouseDown", function(self) self.turnX = GetCursorPosition() end)
            m:SetScript("OnMouseUp", function(self) self.turnX = nil end)
            m:SetScript("OnUpdate", function(self)
                if not self.turnX then return end
                local x = GetCursorPosition()
                self.facing = (self.facing or 0) + (x - self.turnX) / 100
                self.turnX = x
                pcall(self.SetFacing, self, self.facing)
            end)
        end
        P.model = m
    end
end

---------------------------------------------------------------------------
-- The chosen slot: its items, best first
---------------------------------------------------------------------------
local function BuildSlotList(p)
    local box = UI.Panel(p, "bg1", "line")
    P.box = box
    P.slotTitle = UI.Text(box, 16, "accent")
    P.slotTitle:SetPoint("TOPLEFT", 16, -14)
    P.slotTitle:SetPoint("RIGHT", -230, 0)
    P.slotNote = UI.Text(box, 12, "muted")
    P.slotNote:SetPoint("TOPLEFT", P.slotTitle, "BOTTOMLEFT", 0, -5)
    P.slotNote:SetPoint("RIGHT", -16, 0)
    P.list = UI.List(box, {
        rowHeight = UI.RowH(44),
        setup = function(row)
            row.rank = UI.Text(row, 13, "muted", "RIGHT")
            row.rank:SetPoint("LEFT", 4, 0)
            row.rank:SetWidth(26)
            row.icon = UI.Icon(row, 32)
            row.icon:SetPoint("LEFT", row.rank, "RIGHT", 8, 0)
            row.right = UI.Text(row, 12, "muted", "RIGHT")
            row.right:SetPoint("RIGHT", -10, 0)
            row.right:SetWidth(170)
            row.name = UI.Text(row, 14, "text")
            row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, -1)
            row.name:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
            row.sub = UI.Text(row, 12, "dim")
            row.sub:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4)
            row.sub:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
        end,
        update = function(row, r)
            if r.kind then
                -- (v1.11) a gear points row: the piece (or enchant), why it counts what it counts, and its points
                row.rank:SetText("")
                local eItem = r.kind == "ench" and P.EnchantItem(r.name)
                if r.kind == "gear" and r.id then row.icon:SetItem(r.id) elseif eItem then row.icon:SetItem(eItem) else row.icon:SetIcon(r.kind == "ench" and "Interface\\Icons\\Trade_Engraving" or "Interface\\PaperDoll\\UI-Backpack-EmptySlot") end
                UI.FitBits(row.name, r.kind == "gear" and (r.id and FT.ItemText(r.id) or L["Nothing worn"]) or (L["Enchant"] .. ": " .. tostring(r.name)))
                local share = r.credit >= 1 and L["full"] or r.credit >= 0.75 and "3/4" or r.credit > 0 and "1/2" or L["none"]
                UI.FitBits(row.sub, (SLOT_NAME[r.slot] or r.slot) .. "  ·  " .. share .. "  ·  " .. tostring(r.how))
                local col = r.credit >= 1 and "up" or r.credit > 0 and "gold" or "down"
                row.right:SetText(FT.C(col, string.format("+%.2f", r.points)))
                return
            end
            if r.ench then
                -- (v1.11) the enchants view: slot, enchant, and on your own spec whether yours has it
                row.sub.fitText = nil
                row.rank:SetText("")
                if r.id then row.icon:SetItem(r.id) else row.icon:SetIcon("Interface\\PaperDoll\\UI-Backpack-EmptySlot") end
                UI.FitBits(row.name, r.st.name)
                local sub = SLOT_NAME[r.slot] or r.slot
                if r.st.mine and r.per then sub = sub .. "  ·  " .. string.format(L["worth %s points in Gear and enchants"], string.format("%.1f", r.per)) end
                UI.FitBits(row.sub, sub)
                if not r.st.mine then row.right:SetText("")
                elseif not r.st.known then row.right:SetText(FT.C("muted", L["not seen yet"]))
                elseif r.st.have >= 1 then row.right:SetText(FT.C("up", L["Yours is enchanted"]))
                elseif r.st.have > 0 then row.right:SetText(FT.C("gold", L["Leveling enchant: half"]))
                else row.right:SetText(FT.C("down", L["Missing"])) end
                return
            end
            row.rank:SetText(r.rank == 1 and FT.C("accent", L["BiS"]) or ("#" .. r.rank))
            row.icon:SetItem(r.id)
            row.name:SetText(FT.ItemText(r.id))
            if r.search then
                UI.FitBits(row.sub, r.where)
                row.right:SetText("")
                return
            end
            row.sub.fitText = nil
            if r.worn then
                row.rank:SetText(FT.C("muted", L["you"]))
                row.sub:SetText(L["Not on the list  ·  you wear it"])
            elseif r.picked then
                row.sub:SetText(FT.C("accent", string.format(L["Officer's pick (%s)"], r.by or "?")))
            elseif r.officer and not r.delta and not r.sim then
                row.sub:SetText(FT.C("accent", r.rank == 1 and L["Officers' list: the best"] or L["Officers' list"]))
            elseif r.ws then
                -- (Update 12) WoWSims' pick: the BiS
                UI.FitBits(row.sub, FT.C("accent", (r.tbc and r.sim) and L["WoWSims' pick · all three agree"]
                    or r.tbc and L["WoWSims' pick (wowtbc.gg's #1 too)"] or r.sim and L["WoWSims' pick (MythicSim's too)"] or L["WoWSims' pick"]))
            elseif r.sim then
                -- MythicSim's pick: BiS too
                UI.FitBits(row.sub, FT.C("accent", r.rank == 1 and L["wowtbc.gg's and MythicSim's pick"] or L["MythicSim's pick: BiS too"]))
            elseif r.delta then
                row.sub:SetText(string.format(L["%s behind the best in wowtbc.gg's sims"], tostring(r.delta)))
            else
                row.sub:SetText(L["wowtbc.gg's pick"])
            end
            local ps = PickState(r.id)
            if editMode then
                row.right:SetText(editSel == r.id and FT.C("accent", L["selected"]) or FT.C("dim", L["click to select"]))
            elseif ps then
                UI.FitBits(row.right, ps)
            elseif Wearing(slot, r.id) and not MineHere() then
                row.right:SetText(FT.C("up", L["You wear it"]))
            elseif Lab.Officer() and r.rank > 1 and not r.worn then
                row.right:SetText(FT.C("muted", MineHere() and L["Click: best  ·  Right: mine"] or L["Click: make it the best"]))
            elseif MineHere() then
                row.right:SetText(FT.C("muted", (Wearing(slot, r.id) and (L["You wear it"] .. "  ·  ") or "") .. L["Click: my pick"]))
            else
                row.right:SetText("")
            end
        end,
        onClick = function(r, button)
            if r.kind then gearView = false; P.SelectSlot(r.slot) return end
            if r.ench then enchView = false; P.SelectSlot(r.slot) return end
            if Modified(r.id) then return end
            -- (Update 2) Edit mode: a click selects the item for the buttons below
            if editMode and not r.search and not r.worn then editSel = r.id; P.Show() return end
            -- (v1.11) My picks: your own spec, click (officers: right-click) marks the piece you really use; again unmarks it
            if not r.search and MineHere() and FT.MyPicks and (button == "RightButton" or not Lab.Officer() or r.worn) then
                FT.MyPicks.Set(slot, FT.MyPicks.Get(slot) ~= r.id and r.id or nil)
                P.Show()
                return
            end
            if not r.search and Lab.Officer() and r.rank > 1 and not r.worn then
                FT.Share.SetPick(spec, phase, slot, r.id)
                P.Show()
            end
        end,
        onEnter = function(row, r)
            if r.kind == "gear" and r.id then ItemTip(row, r.id, string.format(L["%s: +%.2f points (%s)"], SLOT_NAME[r.slot] or r.slot, r.points, tostring(r.how))) return end
            if r.kind == "ench" then P.EnchantTip(row, r.name, string.format(L["%s: +%.2f points (%s)"], SLOT_NAME[r.slot] or r.slot, r.points, tostring(r.how))) return end
            if r.kind then UI.TipText(row, SLOT_NAME[r.slot] or r.slot, string.format(L["+%.2f points (%s)"], r.points, tostring(r.how))) return end
            if r.ench then P.EnchantTip(row, r.st.name, string.format(L["%s: the recommended enchant (WoWSims first, then wowtbc.gg). Any raid enchant here counts in full; only leveling enchants (Minor, Lesser) count half. Click for the slot's items."], SLOT_NAME[r.slot] or r.slot)) return end
            ItemTip(row, r.id)
        end,
    })
    P.list:SetPoint("TOPLEFT", P.slotNote, "BOTTOMLEFT", -12, -10)
    P.list:SetPoint("BOTTOMRIGHT", -6, 6)
    -- (Update 2) Edit mode's buttons, along the bottom of the box
    P.tools = CreateFrame("Frame", nil, box)
    P.tools:SetPoint("BOTTOMLEFT", 12, 10)
    P.tools:SetPoint("BOTTOMRIGHT", -12, 10)
    P.tools:SetHeight(UI.ControlH(24))
    P.tools:Hide()
    local function Move(by)
        local ids = FT.BiSEdit.Current(spec, phase, slot)
        for i, id in ipairs(ids) do
            if id == editSel then
                local j = by == "top" and 1 or (i + by)
                if j < 1 or j > #ids or j == i then return end
                table.remove(ids, i)
                table.insert(ids, j, id)
                FT.BiSEdit.Set(spec, phase, slot, ids, false)
                P.Show()
                return
            end
        end
    end
    local TOOLS = {
        { L["Make BiS"], function() Move("top") end },
        { L["Up"], function() Move(-1) end },
        { L["Down"], function() Move(1) end },
        { L["Remove"], function()
            local ids, keep = FT.BiSEdit.Current(spec, phase, slot), {}
            for _, id in ipairs(ids) do if id ~= editSel then keep[#keep + 1] = id end end
            if #keep == #ids then return end
            editSel = nil
            -- an empty list would mean "the robot's": keep it empty on purpose only through the robot's own list
            if #keep == 0 then FT.Print(L["a slot needs at least one item: add one first, or use Back to the robot's list."]) return end
            FT.BiSEdit.Set(spec, phase, slot, keep, false)
            P.Show()
        end },
        { L["Add item"], function()
            UI.Confirm({ owner = P, title = L["Add an item to this slot"],
                text = L["Paste the item's ID (from Wowhead) or its link. It goes to the bottom; then move it up."], input = "",
                ok = L["Add"], onOK = function(text)
                    local id = tonumber(tostring(text or ""):match("item:(%d+)") or tostring(text or ""):match("(%d+)") or "")
                    if not id then FT.Print(L["that isn't an item ID or link."]) return end
                    local ids = FT.BiSEdit.Current(spec, phase, slot)
                    for _, x in ipairs(ids) do if x == id then return end end
                    ids[#ids + 1] = id
                    editSel = id
                    FT.BiSEdit.Set(spec, phase, slot, ids, false)
                    P.Show()
                end })
        end },
        { L["Enchant"], function()
            local E0 = Data().enchants and Data().enchants[spec or ""]
            local cur = E0 and E0[phase] and E0[phase][slot]
            UI.Confirm({ owner = P, title = L["This slot's enchant"],
                text = L["Type the enchant raiders should use here. Empty: no enchant expected in this slot."], input = cur and cur[2] or "",
                ok = L["Save"], onOK = function(text)
                    FT.BiSEdit.Set(spec, phase, slot, false, (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")))
                    P.Show()
                end })
        end },
        { L["Done"], function() editMode, editSel = false, nil; P.Show() end },
    }
    P.toolBtns = {}
    local prev
    for i, t in ipairs(TOOLS) do
        local b = UI.Button(P.tools, t[1], nil, 24, i == #TOOLS and "primary" or "default", t[2])
        b:FitText(14)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("LEFT") end
        prev = b
        P.toolBtns[#P.toolBtns + 1] = b
    end
    P.list:SetEmptyText(L["Nothing listed for this slot."])
    P.reset = UI.Button(box, L["Back to the robot's list"], nil, 22, "default", function()
        FT.BiSEdit.Reset(spec, phase, slot)
        editSel = nil
        P.Show()
    end)
    P.reset:FitText(24)
    -- (Update 2) officers: Edit
    P.edit = UI.Button(box, L["Edit"], nil, 22, "default", function()
        editMode, editSel = not editMode, nil
        if editMode and FT.TestLog then FT.TestLog.Use("bis edit") end
        P.Show()
    end)
    P.edit:FitText(20)
    P.edit:SetPoint("TOPRIGHT", -14, -12)
    P.reset:SetPoint("RIGHT", P.edit, "LEFT", -6, 0)
    -- (v1.11) Gear points: send your gear to the guild now, so the raid lead's copy has it
    P.share = UI.Button(box, L["Share my gear now"], nil, 22, "default", function()
        if FT.Advisor.ShareGearNow and FT.Advisor.ShareGearNow() then FT.Print(L["Gear shared with the guild."]) end
        P.Show()
    end)
    P.share:FitText(24)
    P.share:SetPoint("TOPRIGHT", -14, -12)
    P.share:SetScript("OnEnter", function(self) UI.TipText(self, L["Share my gear now"], self.tip or "") end)
    P.share:SetScript("OnLeave", function() GameTooltip:Hide() end)
    P.share:Hide()
end

-- what's on screen (tests and the edit buttons)
function P.Where() return spec, phase, slot end
function P.SelectSlot(sl)
    slot = sl
    P.query = nil
    if P.search then P.search:SetValue("") end
    P.Show()
end

---------------------------------------------------------------------------
-- Finding an item across every spec: which lists have it, and where (built the first time someone searches)
---------------------------------------------------------------------------
local index, names
local function BuildIndex()
    if index then return end
    index, names = {}, {}
    local d = Data()
    local specName = {}
    for _, sp in ipairs(d.specs) do specName[sp[1]] = sp[3] .. " " .. (sp[2]:sub(1, 1) .. sp[2]:sub(2):lower()) end
    for slug, phases in pairs(d.lists) do
        local ph = phases[d.phases[1]] or select(2, next(phases))
        for sl, rows in pairs(ph or {}) do
            for i, e in ipairs(rows) do
                local t = index[e[1]] or {}
                index[e[1]] = t
                t[#t + 1] = { spec = specName[slug] or slug, slot = sl, rank = i }
            end
        end
    end
    for id, b in pairs(d.items) do
        if index[id] and b[1] ~= "" then names[#names + 1] = { id = id, low = b[1]:lower() } end
    end
    table.sort(names, function(x, y) return x.low < y.low end)
end

local function Search(q)
    BuildIndex()
    q = q:lower()
    local out = {}
    for _, n in ipairs(names) do
        if n.low:find(q, 1, true) then
            local where = index[n.id]
            table.sort(where, function(x, y) return x.rank < y.rank end)
            local best, parts = where[1].rank, {}
            for i, w in ipairs(where) do
                if i > 3 then break end
                parts[#parts + 1] = w.spec .. " " .. (SLOT_NAME[w.slot] or w.slot):lower() .. (w.rank > 1 and (" #" .. w.rank) or "")
            end
            out[#out + 1] = { id = n.id, rank = best, search = true,
                -- (" · " between them: a narrow window drops the last ones whole instead of cutting one)
                where = table.concat(parts, "  ·  ") .. (#where > 3 and ("  ·  " .. string.format(L["and %d more"], #where - 3)) or "") }
            if #out >= 60 then break end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- The class and spec picker: nine class icons, then that class's specs
---------------------------------------------------------------------------
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

local function ClassIcon(class)
    return "Interface\\Icons\\ClassIcon_" .. class:sub(1, 1) .. class:sub(2):lower()
end

local function SpecsOf(class)
    local out = {}
    for _, sp in ipairs(Data().specs) do if sp[2] == class then out[#out + 1] = sp end end
    return out
end

local function ClassOfSpec(sl)
    for _, sp in ipairs(Data().specs) do if sp[1] == sl then return sp[2] end end
end

local function BuildPicker(p)
    P.classBtns = {}
    local prev
    for _, class in ipairs(CLASSES) do
        if #SpecsOf(class) > 0 then
            local b = CreateFrame("Button", nil, p)
            b:SetSize(32, 32)
            b.icon = UI.Icon(b, 32)
            b.icon:SetAllPoints()
            b.icon:SetIcon(ClassIcon(class))
            b.ring = b:CreateTexture(nil, "BACKGROUND", nil, -2)
            b.ring:SetPoint("TOPLEFT", -3, 3)
            b.ring:SetPoint("BOTTOMRIGHT", 3, -3)
            b.ring:SetColorTexture(1, 1, 1, 1)
            b.class = class
            if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("TOPLEFT", PAD + 3, -PAD - 3) end
            b:SetScript("OnClick", function(self)
                local first = SpecsOf(self.class)[1]
                if first then spec = first[1]; FT.S.bisSpec = spec; P.SelectSlot(slot) end
            end)
            b:SetScript("OnEnter", function(self) UI.TipText(self, self.class:sub(1, 1) .. self.class:sub(2):lower()) end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            P.classBtns[#P.classBtns + 1] = b
            prev = b
        end
    end
    -- one row of spec buttons per class, the chosen class's shown
    P.specSegs = {}
    for _, class in ipairs(CLASSES) do
        local specs = SpecsOf(class)
        if #specs > 0 then
            local opts = {}
            for _, sp in ipairs(specs) do opts[#opts + 1] = { sp[1], sp[3] } end
            local seg = UI.Segmented(p, opts, function(v)
                -- (v1.5: browsing a list no longer changes your spec; you pick and lock it on Me)
                spec = v; FT.S.bisSpec = v
                P.SelectSlot(slot)
            end, 26)
            seg:SetPoint("LEFT", prev, "RIGHT", 18, 0)
            seg:Hide()
            P.specSegs[class] = seg
        end
    end
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------
function P.Build(p)
    local d = Data()
    -- (Update 9) your own spec (the one you locked in on Me), every time the addon loads; browsing another spec
    -- lasts until then. No spec of yours with a list: the one you looked at last, else your class's first
    local _, class = UnitClass("player")
    local my = FT.Team.MySpec()
    spec = (my and d.lists[my]) and my or FT.S.bisSpec
    if not (spec and d.lists[spec]) then
        spec = nil
        for _, sp in ipairs(d.specs) do if not spec and sp[2] == class then spec = sp[1] end end
    end
    if not (spec and d.lists[spec]) then spec = d.specs[1] and d.specs[1][1] end
    -- (Update 19) the raid list first when there is one: it's what the score measures against now
    phase = d.lists[spec or ""] and d.lists[spec or ""][FT.Factors.BIS_PHASE or "t1"] and (FT.Factors.BIS_PHASE or "t1") or d.phases[1]
    slot = "head"
    -- (Update 9) your own spec opens on your gear and what each slot is worth now (click a slot for its list)
    gearView = (spec ~= nil and spec == FT.Team.MySpec()) and true or false

    BuildPicker(p)
    P.search = UI.Input(p, 230, 26, L["Find an item in every list"], function(text)
        P.query = (text and #text >= 2) and text or nil
        P.ShowList()
    end)
    P.search:SetPoint("TOPRIGHT", -PAD, -PAD - 3)

    -- second row: the phase, only-missing, and the character's buttons
    local popts = {}
    for _, ph in ipairs(d.phases) do popts[#popts + 1] = { ph, PhaseName(ph) } end
    table.sort(popts, function(a, b) return (PHASE_ORDER[a[1]] or 9) < (PHASE_ORDER[b[1]] or 9) end)
    P.phase = UI.Segmented(p, popts, function(v) phase = v; P.Show() end, 24)
    P.phase:SetPoint("TOPLEFT", PAD + 2, -PAD - 48)
    P.missing = UI.Check(p, L["Only what I'm missing"], function(on) P.onlyMissing = on; P.Show() end)
    P.missing:SetPoint("LEFT", P.phase, "RIGHT", 18, 0)
    P.mine = UI.Button(p, L["Your gear"], nil, 24, "default", function()
        if P.model and P.model.SetUnit then pcall(P.model.SetUnit, P.model, "player") end
    end)
    P.mine:FitText(28)
    P.mine:SetPoint("TOPRIGHT", -PAD, -PAD - 48)
    P.try = UI.Button(p, L["Try it on"], nil, 24, "primary", function()
        local m = P.model
        if not (m and m.TryOn) then return end
        if m.Undress then pcall(m.Undress, m) end
        for _, b in ipairs(P.slots) do
            local best = Best(b.slot)
            if best then pcall(m.TryOn, m, ItemLink(best)) end
        end
    end)
    P.try:FitText(28)
    P.try:SetPoint("RIGHT", P.mine, "LEFT", -8, 0)
    -- (v1.11) every slot's enchant on one screen, and the way back to your own spec's list
    P.ench = UI.Button(p, L["Enchants"], nil, 24, "default", function()
        enchView = not enchView
        gearView, howView = false, false
        if enchView and FT.TestLog then FT.TestLog.Use("enchants view") end
        P.query = nil
        if P.search then P.search:SetValue("") end
        P.Show()
    end)
    P.ench:FitText(28)
    P.ench:SetPoint("TOPRIGHT", -PAD, -PAD - 48)
    P.points = UI.Button(p, L["Gear points"], nil, 24, "default", function()
        gearView = not gearView
        if gearView and FT.TestLog then FT.TestLog.Use("gear points") end
        enchView, howView = false, false
        P.query = nil
        if P.search then P.search:SetValue("") end
        P.Show()
    end)
    P.points:FitText(28)
    P.points:SetPoint("RIGHT", P.ench, "LEFT", -8, 0)
    P.how = UI.Button(p, L["How it counts"], nil, 24, "default", function()
        howView = not howView
        if howView then gearView, enchView = false, false; if FT.TestLog then FT.TestLog.Use("bis how it counts") end end
        P.query = nil
        if P.search then P.search:SetValue("") end
        P.Show()
    end)
    P.how:FitText(28)
    P.how:SetPoint("RIGHT", P.points, "LEFT", -8, 0)
    -- (Update 9) where the #1s come from: the spec's WoWSims sim, to open and check yourself
    P.ws = UI.Button(p, L["WoWSims"], nil, 24, "default", function()
        local link, preset = FT.WowSims.Link(spec)
        if link then
            FT.Lab.ShowCopy(string.format(L["WoWSims: %s"], P.SpecLabel(spec)), link,
                string.format(L["Paste it in your browser. The #1s here are its \"%s\" set; pick that preset there to see the same gear, enchants, consumables and talents."], preset or "Default"))
        end
    end)
    P.ws:FitText(24)
    P.ws:SetPoint("RIGHT", P.how, "LEFT", -8, 0)
    P.ws:SetTip(L["WoWSims"], L["The class Discords' sim for this spec: the #1 for each slot comes from it. Click for the link."])
    P.back = UI.Button(p, L["Back to my spec"], nil, 24, "default", function()
        local my = FT.Team.MySpec()
        if my and Data().lists[my] then spec = my; FT.S.bisSpec = my; P.SelectSlot(slot) end
    end)
    P.back:FitText(28)
    P.back:SetPoint("RIGHT", P.ench, "LEFT", -8, 0)

    BuildDoll(p)
    P.doll:SetPoint("TOPLEFT", PAD, -PAD - 84)
    -- (Update 11) your own spec: the character wears your gear (each slot's strip: how much it counts); tick to see BiS
    P.bisCheck = UI.Check(P.doll, L["Show BiS"], function(on)
        P.showBiS = on
        if on and FT.TestLog then FT.TestLog.Use("show bis") end
        P.Show()
        P.Dress(on)
    end)
    P.bisCheck:SetPoint("TOP", P.doll, "TOP", 0, -12)
    P.bisCheck:SetFrameLevel(P.doll:GetFrameLevel() + 10)
    P.doll:SetPoint("BOTTOMLEFT", PAD, PAD + UI.RowH(20))
    BuildSlotList(p)
    P.box:SetPoint("TOPLEFT", P.doll, "TOPRIGHT", 12, 0)
    P.box:SetPoint("BOTTOMRIGHT", -PAD, PAD + UI.RowH(20))
    P.lead = UI.Text(p, 12, "dim")
    P.lead:SetPoint("BOTTOMLEFT", PAD + 2, PAD)
    P.lead:SetPoint("RIGHT", -PAD, 0)

    P.empty = UI.EmptyState(p, L["No BiS lists yet"], L["The BiS robot brings wowtbc.gg's lists with the next update."])
    P.empty:SetPoint("CENTER")
end

-- a spec's name, class and all ("Fury Warrior")
local function SpecLabel(sl)
    for _, sp in ipairs(Data().specs) do
        if sp[1] == sl then
            local cn = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[sp[2]]) or (sp[2]:sub(1, 1) .. sp[2]:sub(2):lower())
            return sp[3] .. " " .. cn
        end
    end
    return sl or "?"
end
P.SpecLabel = SpecLabel
-- (v1.11) one slot's recommended enchant, and on your own spec whether yours has it:
-- { name, mine = true when this is your spec, have = 1 / 0.5 (leveling enchant) / 0, known = your enchants are known }
function P.EnchState(sl)
    local E = Data().enchants and Data().enchants[spec or ""]
    local e = E and ((E[phase] or E["pre-raid-realistic"] or {})[sl])
    if not (e and e[2]) then return nil end
    local out = { name = e[2], id = e[1] }
    if spec == FT.Team.MySpec() then
        local g = FT.Advisor.Gear and FT.Advisor.Gear(FT.Data.me)
        if g and g.ench then
            out.mine, out.known, out.have = true, true, 0
            out.have = FT.Factors.EnchantIn(FT.Data.me, INV[sl], g)
        end
    end
    return out
end
-- what one enchant is worth to you in Gear and enchants (points), from your own count
local function EnchPoints()
    local ok, m = pcall(FT.Factors.Mine, FT.Data.me)
    if not ok or not m then return nil end
    local eh, eo = FT.Factors.EnchantCount(FT.Data.me)
    local n = (m.c.gearedOf or 0) + (eo or 0)
    local w = FT.Advisor.ScoreWeights().geared or 0
    if n <= 0 or w <= 0 then return nil end
    return w / n
end
local function EnchRows()
    local out, per = {}, EnchPoints()
    for _, sl in ipairs({ "head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet", "finger 1", "finger 2", "weapon", "off hand", "ranged" }) do
        local st = P.EnchState(sl)
        if st then out[#out + 1] = { ench = true, slot = sl, st = st, id = Best(sl), per = per, rank = #out + 1 } end
    end
    return out
end

-- the right side: the chosen slot's items, or what the search found
local function Ago(t)
    if not t then return L["not yet"] end
    local m = math.floor((FT.Time() - t) / 60)
    if m < 1 then return L["just now"] end
    if m < 60 then return string.format(L["%d min ago"], m) end
    return string.format(L["%d h ago"], math.floor(m / 60))
end
local HOW = {
    { L["The list"], L["Best first: the #1 is the best pre-raid piece for your spec (wowtbc.gg, or MythicSim's pick). The rest are good choices too."] },
    { L["What counts"], L["Every gear slot and raid enchant is worth the same in Gear and enchants. The #1, #2 or #3 all count in full: no #1, no problem. So does anything within 3% of the #1; within 8% three quarters; further down the list half. A listed piece in your bags counts too, so swapping to an odd piece for its effect costs nothing. Leveling enchants count half."] },
    { L["Your pick"], L["Use something that isn't on the list? Click it in the slot: it becomes your pick, and counts once an officer OKs it."] },
    { L["The loot score"], L["Gear and enchants is one part of it (more in the first two weeks). The BiS part: how close an item gets you to your #1."] },
    { L["See yours"], L["Gear points shows what every slot and enchant of yours adds, and why."] },
}
function P.ShowList()
    P.share:Hide()
    P.tools:Hide()
    P.edit:Hide()
    P.list:SetPoint("BOTTOMRIGHT", -6, 6)
    if P.howText then P.howText:Hide() end
    P.list:Show()
    if P.how then P.how:SetLabel(howView and L["Items"] or L["How it counts"]); P.how:FitText(28) end
    if howView and not P.query then
        P.reset:Hide()
        P.slotTitle:SetText(L["How your gear counts"])
        P.slotNote:SetText("")
        P.list:Hide()
        if not P.howText then P.howText = UI.Text(P.box, 13, "text") end
        local t = {}
        for _, h in ipairs(HOW) do t[#t + 1] = FT.C("accent", h[1]) .. "  " .. h[2] end
        P.howText:ClearAllPoints()
        P.howText:SetPoint("TOPLEFT", P.slotNote, "TOPLEFT", 0, 0)
        UI.Wrap(P.howText, table.concat(t, "\n\n"), math.max(200, (P.box:GetWidth() or 500) - 28))
        P.howText:Show()
        return
    end
    if gearView and spec == FT.Team.MySpec() and not P.query then
        local gp = FT.Factors.GearPoints and FT.Factors.GearPoints(FT.Data.me)
        P.reset:Hide()
        P.slotTitle:SetText(L["Gear points"] .. FT.C("muted", "  ·  " .. P.SpecLabel(spec)))
        if gp then
            UI.FitBits(P.slotNote, string.format(L["%s of %s points  ·  %s a slot  ·  sent %s"],
                string.format("%.1f", gp.total), tostring(gp.weight), string.format("%.2f", gp.per), Ago(gp.sentAt)))
            P.share.tip = L["Each gear slot and each raid enchant is worth the same. A slot counts the best piece you've worn in it. Your own copy updates a few seconds after you change gear; the raid lead's copy gets it when your gear is sent (Share my gear now sends it)."]
            P.share:Show()
            P.list:SetItems(gp.rows)
        else
            UI.FitBits(P.slotNote, L["Your gear hasn't been read yet: wait a few seconds after logging in."])
            P.list:SetItems({})
        end
        P.list:SetEmptyText(L["Nothing to show yet."])
        return
    end
    if enchView and not P.query then
        local rows = EnchRows()
        local mine = spec == FT.Team.MySpec()
        local have, of = 0, 0
        for _, r in ipairs(rows) do if r.st.known then of = of + 1; have = have + (r.st.have or 0) end end
        P.slotTitle:SetText(L["Enchants"] .. FT.C("muted", "  ·  " .. SpecLabel(spec)))
        P.slotNote:SetText(mine and of > 0 and string.format(L["You have %s of %d. Any raid enchant counts in full; leveling ones half."], FT.Control.HalfText(have), of)
            or L["Any raid enchant counts in full; leveling ones half."])
        P.reset:Hide()
        P.list:SetEmptyText(L["No enchants listed for this spec."])
        P.list:SetItems(rows)
        return
    end
    if P.query then
        local rows = Search(P.query)
        P.slotTitle:SetText(string.format(L["\"%s\" in every list"], P.query))
        P.slotNote:SetText(string.format(L["%d item(s). Hover for the tooltip and where it comes from."], #rows))
        P.reset:Hide()
        P.list:SetEmptyText(L["No item by that name in any list."])
        P.list:SetItems(rows)
        return
    end
    local rows = Rows(slot)
    P.slotTitle:SetText(SLOT_NAME[slot] .. ((spec ~= FT.Team.MySpec()) and FT.C("muted", "  ·  " .. SpecLabel(spec)) or ""))
    -- (v1.10) the enchant wowtbc.gg recommends for this slot, and whether yours has one (Came geared counts it)
    local E = Data().enchants and Data().enchants[spec or ""]
    local ench = E and ((E[phase] or E["pre-raid-realistic"] or {})[slot])
    local enchLine = ""
    if ench and ench[2] then
        local mine = FT.Advisor.Gear and FT.Advisor.Gear(FT.Data.me)
        local inv = ({ head = 1, neck = 2, shoulder = 3, back = 15, chest = 5, wrist = 9, hands = 10, waist = 6, legs = 7, feet = 8,
            weapon = 16, ["off hand"] = 17, ranged = 18 })[slot]
        local has = mine and mine.ench and inv and mine.ench[inv]
        enchLine = FT.C("accent", L["Enchant"]) .. "  " .. ench[2]
            .. (has and FT.C("up", "  ·  " .. L["yours is enchanted"]) or (mine and mine.ench and FT.C("gold", "  ·  " .. L["yours isn't yet"]) or "")) .. "\n"
    end
    local ed = FT.BiSEdit and FT.BiSEdit.Get(spec, phase, slot)
    local who = ed and string.format(L["Officers' list (%s, %s)"], ed.by or "?", date("%b %d", ed.ts or 0))
    if ed and FT.BiSEdit.RobotChanged(spec, phase, slot) then who = who .. FT.C("gold", "  ·  " .. L["wowtbc.gg changed this slot since: Back to the robot's list takes theirs"]) end
    local note
    if editMode then note = L["Edit: click an item, then a button below. Everyone gets the change, and the loot score uses it."]
    elseif MineHere() then note = L["Click the piece you really use: it becomes your pick."]
    elseif Lab.Officer() then note = L["Officers: Edit changes this list for everyone. Click an item to make it the best."]
    else note = L["Best first. Hover for the tooltip and where it comes from."] end
    local cmp = P.Compare(slot)
    local cmpLine = cmp and (P.CompareLine(cmp, true) .. "\n") or ""
    -- (Update 12) as many lines as it needs (it was cut to one)
    UI.Wrap(P.slotNote, cmpLine .. enchLine .. (who and (FT.C("accent", who) .. "\n") or "") .. note, math.max(200, (P.box:GetWidth() or 500) - 32))
    local officer = Lab.Officer() and FT.BiSEdit ~= nil
    if not officer then editMode, editSel = false, nil end
    P.edit:SetShown(officer)
    if P.edit.SetLabel then P.edit:SetLabel(editMode and L["Done"] or L["Edit"]) end
    P.tools:SetShown(editMode)
    for i, b in ipairs(P.toolBtns) do if i <= 4 and b.SetUsable then b:SetUsable(editSel ~= nil) end end
    P.list:SetPoint("BOTTOMRIGHT", -6, editMode and (UI.ControlH(24) + 18) or 6)
    P.reset:SetShown(officer and (FT.Share.Pick(spec, phase, slot) ~= nil or ed ~= nil))
    P.list:SetEmptyText(L["Nothing listed for this slot."])
    P.list:SetItems(rows)
end

function P.Show()
    local d = Data()
    local has = spec ~= nil and d.lists[spec] ~= nil
    for _, f in ipairs({ P.phase, P.lead, P.doll, P.box, P.search, P.ench }) do f:SetShown(has) end
    -- (Update 12, Jay: too much going on) Show BiS does what Try it on, Your gear and Only what I'm missing did
    for _, f in ipairs({ P.missing, P.mine, P.try }) do f:Hide() end
    P.ws:SetShown(has and FT.WowSims.Link(spec) ~= nil)
    local my = FT.Team.MySpec()
    P.back:SetShown(has and my ~= nil and my ~= spec and Data().lists[my] ~= nil)
    P.points:SetShown(has and my ~= nil and my == spec)
    -- (Update 12) Back to my spec and Gear points take turns in one spot: How it counts sits left of whichever shows
    -- (Update 14) How it counts is gone from here (Rules > Gear and enchants says it): WoWSims sits beside the others
    P.how:Hide()
    P.ws:ClearAllPoints()
    P.ws:SetPoint("RIGHT", P.back:IsShown() and P.back or P.points, "LEFT", -8, 0)
    if P.ench.SetLabel then P.ench:SetLabel(enchView and L["Items"] or L["Enchants"]) end
    if P.points.SetLabel then P.points:SetLabel(gearView and L["Items"] or L["Gear points"]) end
    for _, b in ipairs(P.classBtns) do b:SetShown(has) end
    P.empty:SetShown(not has)
    if not has then for _, seg in pairs(P.specSegs) do seg:Hide() end return end
    local class = ClassOfSpec(spec)
    for c, seg in pairs(P.specSegs) do
        seg:SetShown(c == class)
        if c == class then seg:SetValue(spec) end
    end
    for _, b in ipairs(P.classBtns) do
        local on = b.class == class
        local hex = FT.CLASS_HEX[b.class] or "ffffff"
        b.ring:SetVertexColor(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, on and 1 or 0)
        b:SetAlpha(on and 1 or 0.55)
    end
    if not (d.lists[spec][phase]) then phase = d.lists[spec][FT.Factors.BIS_PHASE or "t1"] and (FT.Factors.BIS_PHASE or "t1") or d.phases[1] end
    P.phase:SetValue(phase)
    P.ReadPoints()
    P.bisCheck:SetShown(MineHere() and P.gp ~= nil)
    local edits, wearing = 0, 0
    for _, b in ipairs(P.slots) do
        b:Update()
        if FT.Share.Pick(spec, phase, b.slot) or (FT.BiSEdit and FT.BiSEdit.Get(spec, phase, b.slot)) then edits = edits + 1 end
        if b.wearing then wearing = wearing + 1 end
        b:SetAlpha((P.onlyMissing and b.wearing) and 0.3 or 1)
    end
    -- (Update 14) your own spec: what the words on the slots mean, in points
    local legend = ""
    if P.gp and not P.showBiS then
        local per = P.gp.per or 0
        local function N(x) x = math.floor(x * 10 + 0.5) / 10; return x % 1 == 0 and string.format("%d", x) or string.format("%.1f", x) end
        legend = string.format(L["Each slot: Full %s, 3/4 %s, Half %s, None 0 points  ·  red X: no enchant (worth %s more)"], N(per), N(per * 0.75), N(per * 0.5), N(per)) .. "  ·  "
    end
    UI.FitBits(P.lead, legend .. string.format(L["BiS from WoWSims (%s), then wowtbc.gg (%s) and MythicSim"], FT.WowSimsData and FT.WowSimsData.updated or "?", d.updated ~= "" and d.updated or "?")
        .. "  ·  " .. string.format(L["you wear %d of %d"], wearing, #P.slots)
        .. (edits > 0 and ("  ·  " .. string.format(L["%d slot(s) edited by officers"], edits)) or "")
        .. "  ·  " .. L["drag your character to turn it"])
    P.ShowList()
end

-- (Update 12) an enchant's tooltip: the game's own, from its scroll or kit (or its recipe), then our line
function P.EnchantTip(owner, name, extra)
    local t = FT.WowSimsData and FT.WowSimsData.enchantTips and FT.WowSimsData.enchantTips[name or ""]
    if t and (t[2] or 0) > 0 then
        ItemTip(owner, t[2], extra)
        return
    end
    if t and (t[1] or 0) > 0 and GameTooltip.SetSpellByID then
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        local ok = pcall(GameTooltip.SetSpellByID, GameTooltip, t[1])
        if ok then
            if extra then GameTooltip:AddLine(" "); GameTooltip:AddLine(extra, 1, 0.82, 0, true) end
            GameTooltip:Show()
            return
        end
    end
    UI.TipText(owner, name or "", extra or "")
end
function P.EnchantItem(name)
    local t = FT.WowSimsData and FT.WowSimsData.enchantTips and FT.WowSimsData.enchantTips[name or ""]
    return t and (t[2] or 0) > 0 and t[2] or nil
end
-- (Update 12) the character in the middle: the BiS pieces on (Show BiS), or you as you are
function P.Dress(bis)
    local m = P.model
    if not m then return end
    if not bis then if m.SetUnit then pcall(m.SetUnit, m, "player") end return end
    if not m.TryOn then return end
    if m.Undress then pcall(m.Undress, m) end
    for _, b in ipairs(P.slots or {}) do
        local best = Best(b.slot)
        if best then pcall(m.TryOn, m, ItemLink(best)) end
    end
end
function P.SlotName(sl) return SLOT_NAME[sl] or sl end
-- (Update 12) from Me's gear card: straight to one slot of your own spec
function P.OpenSlot(sl)
    gearView, enchView, howView = false, false, false
    P.query = nil
    local my = FT.Team.MySpec()
    if my and Data().lists[my] then spec = my; FT.S.bisSpec = my end
    slot = sl or slot
    if FT.TestLog then FT.TestLog.Use("gear slot (from Me)") end
    FT.Show("bis")
end
-- (Update 11) your gear against the BiS piece, slot by slot (your own spec only): what you have now, what the #1 gives
function P.ReadPoints()
    P.gp, P.gpGear, P.gpEnch = nil, {}, {}
    if not MineHere() or not (FT.Factors and FT.Factors.GearPoints) then return end
    local ok, gp = pcall(FT.Factors.GearPoints, FT.Data.me)
    if not ok or not gp then return end
    P.gp = gp
    for _, r in ipairs(gp.rows or {}) do
        if r.kind == "gear" then P.gpGear[r.slot] = r elseif r.kind == "ench" then P.gpEnch[r.slot] = r end
    end
end
function P.Compare(sl)
    local g = P.gp and P.gpGear and P.gpGear[sl]
    if not g then return nil end
    local e = P.gpEnch[sl]
    local per = P.gp.per or 0
    local now = (g.points or 0) + (e and e.points or 0)
    local max = per * (e and 2 or 1)
    return { slot = sl, nowId = g.id, bestId = Best(sl), credit = g.credit or 0, now = now, max = max, gain = math.max(0, max - now),
        ench = e, enchGain = e and math.max(0, per - (e.points or 0)) or 0, per = per }
end
local function Pts(x) x = math.floor((x or 0) * 10 + 0.5) / 10; return x % 1 == 0 and string.format("%d", x) or string.format("%.1f", x) end
function P.CompareLine(c, long)
    local t = string.format(L["Now %s of %s points"], Pts(c.now), Pts(c.max))
    if c.gain >= 0.05 then t = t .. "  ·  " .. FT.C("up", string.format(L["+%s with the BiS piece and enchant"], Pts(c.gain)))
    else t = t .. "  ·  " .. FT.C("up", L["all of it"]) end
    if not long then return t end
    local now = c.nowId and FT.ItemText(c.nowId) or FT.C("dim", L["nothing worn"])
    local best = c.bestId and FT.ItemText(c.bestId) or "-"
    local same = c.nowId and c.nowId == c.bestId
    return FT.C("accent", L["You"]) .. "  " .. now .. (same and FT.C("up", "  ·  " .. L["best in slot"]) or ("   " .. FT.C("accent", L["BiS"]) .. "  " .. best)) .. "\n" .. t
end

function P.Dirty() if P.list then P.list:Refresh() end end

FT.On("FT_SHARED_CHANGED", function(kind)
    if kind == "picks" and P.box and P.box:IsVisible() then P.Show() end
end)
FT.On("FT_MYPICKS", function() if P.box and P.box:IsVisible() then P.Show() end end)
-- (v1.11) to open straight on your gear points (from Me)
function P.OpenGearPoints()
    gearView, enchView = true, false
    if FT.TestLog then FT.TestLog.Use("gear points (from Me)") end
    P.query = nil
    local my = FT.Team.MySpec()
    if my and Data().lists[my] then spec = my; FT.S.bisSpec = my end
    FT.Show("bis")
end
FT.On("PLAYER_EQUIPMENT_CHANGED", function()
    if P.box and P.box:IsVisible() then P.Show() end
end)
-- (Update 9) picking or locking in your spec on Me: the BiS tab follows it
local function FollowMySpec()
    local my = FT.Team.MySpec()
    if my and Data().lists[my] then
        spec = my; FT.S.bisSpec = my
        if P.box and P.box:IsVisible() then P.Show() end
    end
end
FT.On("FT_SPEC_LOCK", FollowMySpec)
FT.On("FT_SPEC_SET", FollowMySpec)
