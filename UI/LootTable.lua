-- GHCLabs: Loot table. Every raid's bosses and what they drop, with each item's star. It fills itself from our own
-- raids (the loot master's addon writes down every corpse, and every copy shares it after the fight), from other
-- players' exports (Import), and from wowtbc.gg with each update. As an officer: click an item to change its star.
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local D, Lab = FT.Data, FT.Lab

local P = {}
FT.Pages.table = P

local PAD = 14
local raid = "bd"
local CYCLE = { GOLD = "SILVER", SILVER = "NONE", NONE = "GOLD" }
local ROLE_CYCLE = { tank = "phys", phys = "caster", caster = "healer", healer = "tank" }

local COLS = {
    { key = "star", title = L["Star"], width = 84, make = function(row)
        local f = CreateFrame("Frame", nil, row)
        f:SetHeight(24)
        f.star = Lab.Star(f, 22)
        f.star:SetPoint("LEFT")
        f.word = UI.Text(f, 12, "text")
        f.word:SetPoint("LEFT", f.star, "RIGHT", 4, 0)
        function f:Set(kind)
            self.star:SetStar(kind)
            self.word:SetText(kind and Lab.StarWord(kind) or FT.C("dim", L["roll"]))
            self.word:ClearAllPoints()
            if kind then self.word:SetPoint("LEFT", self.star, "RIGHT", 4, 0) else self.word:SetPoint("LEFT", 2, 0) end
        end
        return f
    end },
    { key = "item", title = L["Item"], width = "fill", make = function(row)
        local f = CreateFrame("Frame", nil, row)
        f:SetHeight(24)
        f.icon = UI.Icon(f, 22)
        f.icon:SetPoint("LEFT")
        f.text = UI.Text(f, 13, "text")
        f.text:SetPoint("LEFT", f.icon, "RIGHT", 8, 0)
        f.text:SetPoint("RIGHT")
        return f
    end },
    { key = "slot", title = L["Slot"], width = 116 },
    { key = "role", title = L["For"], width = 150 },
    { key = "seen", title = L["Seen drop"], width = 84, justify = "RIGHT" },
    { key = "from", title = L["From, and who wants it"], width = 170 },
    { key = "want", title = "", width = 96, make = function(row)
        local b = UI.Button(row, L["I want it"], 90, 22, "default", function(self)
            if self.id then FT.Team.ToggleWant(self.id); P.list:Refresh() end
        end)
        b:SetScript("OnEnter", function(self) UI.TipText(self, L["Your wishlist"], L["Mark the items you're going for. Everyone sees who wants what; officers have the final say."]) end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end },
}

-- "3 want it", and for officers what the addon would star it (Extra/Logic4)
local function WantText(id)
    local n = #FT.Week.Wanters(id)
    local t = n > 0 and string.format(L["%d want it"], n) or FT.C("dim", L["nobody wants it yet"])
    if Lab.Officer() then
        local kind = FT.Week.Suggest(id)
        if kind then t = t .. "  ·  " .. L["suggest"] .. " " .. Lab.StarWord(kind) end
    end
    return t
end

local function SetWant(b, id)
    b.id = id
    local on = FT.Team.IsWanted(D.me, id)
    b:SetLabel(on and L["Wanted"] or L["I want it"])
    b:SetActive(on)
end

-- what we've seen drop for real (Live/Loot.lua): by place, then boss; each item once with how often
local function LiveRows()
    local groups, order = {}, {}
    for _, d in ipairs(FT.Loot.Drops()) do
        if d.itemID then
            local key = (d.zone or L["Unknown place"]) .. "|" .. (d.boss or L["Trash and other"])
            local g = groups[key]
            if not g then
                g = { zone = d.zone or L["Unknown place"], boss = d.boss or L["Trash and other"], items = {}, ids = {} }
                groups[key] = g
                order[#order + 1] = key
            end
            local it = g.items[d.itemID]
            if not it then
                it = { live = true, itemID = d.itemID, link = d.link, count = 0 }
                g.items[d.itemID] = it
                g.ids[#g.ids + 1] = d.itemID
            end
            it.count = it.count + 1
            it.last = d.time
            it.zone, it.size = d.zone, d.size
        end
    end
    local out = {}
    for _, key in ipairs(order) do
        local g = groups[key]
        out[#out + 1] = { head = g.zone .. "  ·  " .. g.boss }
        for _, id in ipairs(g.ids) do out[#out + 1] = g.items[id] end
    end
    return out
end

local function Rows()
    if raid == "live" then return LiveRows() end
    local out = {}
    for _, b in ipairs(D.raidInfo[raid].bosses) do
        out[#out + 1] = { head = b[1] .. (b.as and ("  ·  " .. L["stand-in:"] .. " " .. b.as) or "") }
        for _, id in ipairs(b[2]) do out[#out + 1] = { id = id } end
    end
    return out
end

function P.Build(p)
    local opts = { { "live", L["Seen by us"] } }
    for _, key in ipairs(D.raidOrder) do
        local r = D.raidInfo[key]
        opts[#opts + 1] = { key, r.name .. " (" .. r.size .. ")" }
    end
    P.seg = UI.Segmented(p, opts, function(v) raid = v; P.Show() end, 24)
    P.seg:SetPoint("TOPLEFT", PAD, -PAD)

    P.export = UI.Button(p, L["Export"], nil, 24, "default", function()
        Lab.ShowCopy(L["This raid's loot table"], "GHC1:" .. raid .. ":eJzT0tLS0lJmZWXl5RcU5+QmJpbk",
            L["Send it to another guild: they paste it under Import. (Sample.)"])
    end)
    P.export:FitText(28)
    P.export:SetPoint("TOPRIGHT", -PAD, -PAD)
    P.import = UI.Button(p, L["Import"], nil, 24, "default", function()
        UI.Confirm({
            title = L["Import a loot table"],
            text = L["Paste a loot table someone exported. New items and drops are added; your stars stay as they are."],
            input = "",
            ok = L["Import"],
            onOK = function() FT.Print(L["sample: nothing was imported. The real addon adds what's new and says how many."]) end,
        })
    end)
    P.import:FitText(28)
    P.import:SetPoint("RIGHT", P.export, "LEFT", -8, 0)
    -- officers: every star the addon suggests, in one click
    P.accept = UI.Button(p, "", nil, 24, "primary", function()
        local n = FT.Week.AcceptAll(P.suggested or {})
        FT.Print(string.format(L["%d stars set from the suggestions. Click any item to change its star."], n))
        P.Show()
    end)
    P.accept:SetPoint("RIGHT", P.import, "LEFT", -8, 0)
    P.accept:SetScript("OnEnter", function(self) UI.TipText(self, L["Suggested stars"], L["From what dropped and what raiders wished for: wanted by three or more and rare is gold, by two or more is silver. You decide: accept them, then change any by clicking it."]) end)
    P.accept:SetScript("OnLeave", function() GameTooltip:Hide() end)
    P.sample = Lab.SampleTag(p)
    P.sample:SetPoint("RIGHT", P.import, "LEFT", -12, 0)

    P.lead = UI.Text(p, 14, "text")
    P.lead:SetPoint("TOPLEFT", P.seg, "BOTTOMLEFT", 2, -14)
    P.lead:SetPoint("RIGHT", -PAD, 0)
    P.note = UI.Text(p, 13, "muted")
    P.note:SetPoint("TOPLEFT", P.lead, "BOTTOMLEFT", 0, -5)
    P.note:SetPoint("RIGHT", -PAD, 0)

    local box = UI.Panel(p, "bg1", "line")
    box:SetPoint("TOPLEFT", P.note, "BOTTOMLEFT", -2, -12)
    box:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    P.header = UI.Header(box, COLS)
    P.header:SetPoint("TOPLEFT", 6, -6)
    P.header:SetPoint("TOPRIGHT", -6, -6)
    P.list = UI.List(box, {
        rowHeight = UI.RowH(30), cols = COLS,
        setup = function(row)
            row.head = UI.Text(row, 12, "accent")
            row.head:SetPoint("LEFT", 10, -3)
            row.head:SetPoint("RIGHT", -10, 0)
        end,
        update = function(row, r)
            local isHead = r.head ~= nil
            for _, c in pairs(row.cells) do c:SetShown(not isHead) end
            row.head:SetShown(isHead)
            if isHead then
                row.head:SetText(string.upper(r.head))
                return
            end
            local c = row.cells
            if r.live then
                local kind, role = FT.Share.Star(r.itemID)
                c.star:Set(kind)
                Lab.Glow(c.item.icon, kind)
                c.item.icon:SetItem(r.itemID)
                c.item.text:SetText(FT.LinkText(r.link))
                local _, _, _, _, _, _, _, sub = pcall(function() return (C_Item and C_Item.GetItemInfo or GetItemInfo)(r.itemID) end)
                c.slot:SetText(type(sub) == "string" and sub or "")
                UI.FitBits(c.role, kind == "GOLD" and P.ForText(r.itemID, role) or FT.C("dim", "-"))
                c.seen:SetText(string.format(L["%d times"], r.count))
                UI.FitBits(c.from, L["Our raids"] .. "  ·  " .. WantText(r.itemID))
                SetWant(c.want, r.itemID)
                return
            end
            local it = D.items[r.id] or {}
            local kind = (it.star and it.star ~= "NONE") and it.star or nil
            c.star:Set(kind)
            Lab.Glow(c.item.icon, kind)
            c.item.icon:SetItem(r.id)
            c.item.text:SetText(FT.ItemText(r.id))
            c.slot:SetText(it.slot or "")
            UI.FitBits(c.role, kind == "GOLD" and P.ForText(r.id, it.role) or "")
            c.seen:SetText((it.seen or 0) > 0 and string.format(L["%d times"], it.seen) or FT.C("dim", L["not yet"]))
            local from = it.from == "import" and FT.C("blue", L["Shared by"] .. " " .. D.importedFrom)
                or it.from == "old" and FT.C("muted", it.oldRaid or L["old raid"])
                or it.from == "table" and FT.C("muted", L["Loot table"])
                or L["Our raids"]
            UI.FitBits(c.from, from .. "  ·  " .. WantText(r.id))
            SetWant(c.want, r.id)
        end,
        onClick = function(r, button)
            if r.live and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(r.link) return end
            -- officers: the star editor (its star, its list, the classes it's for), on any item
            local id = r.live and r.itemID or r.id
            if id and Lab.Officer() and FT.OpenStarEditor then
                FT.OpenStarEditor(id, function() if P.list:IsVisible() then P.Show() end end)
                return
            end
            -- officers star real items: click changes the star, right-click the role list a gold item goes down
            if r.live and Lab.Officer() then
                local kind, role = FT.Share.Star(r.itemID)
                if button == "RightButton" then
                    if kind == "GOLD" then FT.Share.SetStar(r.itemID, "GOLD", ROLE_CYCLE[role or "phys"]) end
                else
                    local nextKind = CYCLE[kind or "NONE"]
                    FT.Share.SetStar(r.itemID, nextKind, role or "phys")
                end
                P.list:Refresh()
                return
            end
            if not (r.id and Lab.Officer()) then return end
            local it = D.items[r.id]
            if not it then return end
            -- the live team's items are stars the whole guild shares; the sample book's only change here
            if D.live then
                if button == "RightButton" then
                    if it.star == "GOLD" then FT.Share.SetStar(r.id, "GOLD", ROLE_CYCLE[it.role or "phys"]) end
                else
                    FT.Share.SetStar(r.id, CYCLE[it.star or "NONE"], it.role or "phys")
                end
            else
                it.star = CYCLE[it.star] or "NONE"
            end
            P.list:Refresh()
        end,
        onEnter = function(row, r)
            if r.live then
                GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
                if r.link and GameTooltip.SetHyperlink then pcall(GameTooltip.SetHyperlink, GameTooltip, r.link) end
                GameTooltip:AddLine(" ")
                GameTooltip:AddDoubleLine(L["Seen drop"], string.format(L["%d times"], r.count), 0.87, 0.75, 0.42, 1, 1, 1)
                GameTooltip:AddDoubleLine(L["Last time"], FT.AgoTime(r.last), 0.87, 0.75, 0.42, 1, 1, 1)
                GameTooltip:AddLine(L["Shift-click: link it in chat."], 0.58, 0.55, 0.5)
                if Lab.Officer() then
                    GameTooltip:AddLine(L["Click: its star, its list and the classes it's for (shared with everyone)."], 0.58, 0.55, 0.5, true)
                end
                GameTooltip:Show()
                return
            end
            if r.id then Lab.ItemTip(row, r.id, Lab.Officer() and (D.live and L["Click: its star, its list and the classes it's for (shared with everyone)."] or L["Click: its star, its list and the classes it's for."]) or nil) end
        end,
    })
    P.list:SetPoint("TOPLEFT", P.header, "BOTTOMLEFT", 0, -2)
    P.list:SetPoint("BOTTOMRIGHT", -6, 6)
end

function P.Show()
    P.seg:SetValue(raid)
    P.sample:SetShown(raid ~= "live")
    P.sample:ClearAllPoints()
    P.sample:SetPoint("RIGHT", P.import, "LEFT", -12, 0)
    if raid == "live" then
        local rows = LiveRows()
        local n = 0
        for _, r in ipairs(rows) do if r.live then n = n + 1 end end
        P.lead:SetText(string.format(L["Seen by us: %d different items from %d raid drops."], n, #FT.Loot.Drops()))
        P.note:SetText(Lab.Officer() and L["Officers: click an item for its star, its list and the classes it's for. Everyone gets it."]
            or L["Every raid drop lands here by itself. Mark the ones you want; the officers star them."])
        P.list:SetEmptyText(L["Nothing seen yet: every raid drop lands here by itself."])
        -- the suggestions (officers)
        P.suggested = {}
        for _, r in ipairs(rows) do if r.live and FT.Week.Suggest(r.itemID) then P.suggested[#P.suggested + 1] = r.itemID end end
        local show = Lab.Officer() and #P.suggested > 0
        P.accept:SetShown(show)
        if show then P.accept:SetLabel(string.format(L["Accept %d suggested stars"], #P.suggested)); P.accept:FitText(28) end
        P.sample:ClearAllPoints()
        P.sample:SetPoint("RIGHT", show and P.accept or P.import, "LEFT", -12, 0)
        P.list:SetItems(rows, true)
        return
    end
    P.list:SetEmptyText(nil)
    local info = D.raidInfo[raid]
    -- suggestions here too, on the live team's tables (officers)
    P.suggested = {}
    if D.live then
        for _, b in ipairs(info.bosses) do for _, id in ipairs(b[2]) do if FT.Week.Suggest(id) then P.suggested[#P.suggested + 1] = id end end end
    end
    local show = Lab.Officer() and #P.suggested > 0
    P.accept:SetShown(show)
    if show then P.accept:SetLabel(string.format(L["Accept %d suggested stars"], #P.suggested)); P.accept:FitText(28) end
    local n, seen, gold, silver = 0, 0, 0, 0
    for _, b in ipairs(info.bosses) do
        for _, id in ipairs(b[2]) do
            local it = D.items[id] or {}
            n = n + 1
            if (it.seen or 0) > 0 then seen = seen + 1 end
            if it.star == "GOLD" then gold = gold + 1 elseif it.star == "SILVER" then silver = silver + 1 end
        end
    end
    P.lead:SetText(string.format(L["%s: %d bosses, %d items known (%d gold, %d silver)."], info.name, #info.bosses, n, gold, silver))
    if info.standIn then
        P.note:SetText(string.format(L["Stand-in loot until our first kill here: %s's, boss by boss. Star it and mark wants to try everything; our own drops replace it."], info.standIn))
    elseif D.live and #info.bosses == 0 then
        P.note:SetText(L["Nothing's dropped here yet: the table fills in boss by boss from our own kills."])
    elseif D.live and info.full then
        -- (Update 19) the full table: everything each boss drops, ours marked by how often we've seen it
        P.note:SetText(Lab.Officer() and L["Every boss and every drop. \"Not yet\": it hasn't dropped for us. Click an item for its star."]
            or L["Every boss and every drop. \"Not yet\": it hasn't dropped for us. Mark the ones you want."])
    elseif D.live then
        P.note:SetText(Lab.Officer() and L["Officers: click an item for its star, its list and the classes it's for. Everyone gets it."]
            or L["What we've seen drop here. Mark the ones you want; the officers star them."])
    elseif raid ~= "bd" then
        P.note:SetText(L["We haven't been here yet: this is what another guild shared. Our own kills fill in the rest."])
    elseif Lab.Officer() then
        P.note:SetText(L["Officers: click an item for its star, its list and the classes it's for. Raiders see it right away."])
    else
        P.note:SetText(L["Filled from our own kills, other players' exports and wowtbc.gg. Hover an item for more."])
    end
    P.list:SetItems(Rows(), true)
end

-- a gold item's list, then the classes it's for as icons ("Phys DPS" and three icons)
function P.ForText(id, role)
    local cls = FT.Classes.Of(id)
    local name = D.roleName[role or "phys"] or ""
    if not cls then return name end
    return FT.Classes.Icons(cls, 14) .. "  ·  " .. name
end

function P.Dirty() if P.list then P.list:Refresh() end end

for _, ev in ipairs({ "FT_LOOT_CHANGED", "FT_SHARED_CHANGED" }) do
    FT.On(ev, function()
        if P.list and P.list:IsVisible() and raid == "live" then P.Show() end
    end)
end
