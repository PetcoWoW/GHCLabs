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
    { key = "role", title = L["For"], width = 104 },
    { key = "seen", title = L["Seen drop"], width = 84, justify = "RIGHT" },
    { key = "from", title = L["We know it from"], width = 170 },
}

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
        out[#out + 1] = { head = b[1] }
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
                c.role:SetText(kind == "GOLD" and (D.roleName[role or "phys"]) or FT.C("dim", "-"))
                c.seen:SetText(string.format(L["%d times"], r.count))
                c.from:SetText(L["Our raids"])
                return
            end
            local it = D.items[r.id]
            local kind = it.star ~= "NONE" and it.star or nil
            c.star:Set(kind)
            Lab.Glow(c.item.icon, kind)
            c.item.icon:SetItem(r.id)
            c.item.text:SetText(FT.ItemText(r.id))
            c.slot:SetText(it.slot)
            c.role:SetText(D.roleName[it.role])
            c.seen:SetText(it.seen > 0 and string.format(L["%d times"], it.seen) or FT.C("dim", L["not yet"]))
            c.from:SetText(it.from == "import" and FT.C("blue", L["Shared by"] .. " " .. D.importedFrom) or L["Our raids"])
        end,
        onClick = function(r, button)
            if r.live and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(r.link) return end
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
            it.star = CYCLE[it.star] or "NONE"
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
                    GameTooltip:AddLine(L["Click: gold, silver or none (shared with everyone). Right-click a gold item: which role list."], 0.58, 0.55, 0.5, true)
                end
                GameTooltip:Show()
                return
            end
            if r.id then Lab.ItemTip(row, r.id, Lab.Officer() and L["Click: change its star (gold, silver, none)."] or nil) end
        end,
    })
    P.list:SetPoint("TOPLEFT", P.header, "BOTTOMLEFT", 0, -2)
    P.list:SetPoint("BOTTOMRIGHT", -6, 6)
end

function P.Show()
    P.seg:SetValue(raid)
    P.sample:SetShown(raid ~= "live")
    if raid == "live" then
        local rows = LiveRows()
        local n = 0
        for _, r in ipairs(rows) do if r.live then n = n + 1 end end
        P.lead:SetText(string.format(L["Seen by us: %d different items from %d drops in our runs."], n, #FT.Loot.Drops()))
        P.note:SetText(Lab.Officer() and L["Officers: click an item to star it gold or silver, right-click a gold item for its role list. Everyone gets it."]
            or L["Every drop in a raid or dungeon lands here by itself. The sample raids beside it show the star system's look."])
        P.list:SetEmptyText(L["Nothing seen yet: every drop in your runs lands here by itself."])
        P.list:SetItems(rows, true)
        return
    end
    P.list:SetEmptyText(nil)
    local info = D.raidInfo[raid]
    local n, seen, gold, silver = 0, 0, 0, 0
    for _, b in ipairs(info.bosses) do
        for _, id in ipairs(b[2]) do
            local it = D.items[id]
            n = n + 1
            if it.seen > 0 then seen = seen + 1 end
            if it.star == "GOLD" then gold = gold + 1 elseif it.star == "SILVER" then silver = silver + 1 end
        end
    end
    P.lead:SetText(string.format(L["%s: %d bosses, %d items known (%d gold, %d silver)."], info.name, #info.bosses, n, gold, silver))
    if raid ~= "bd" then
        P.note:SetText(L["We haven't been here yet: this is what another guild shared. Our own kills fill in the rest."])
    elseif Lab.Officer() then
        P.note:SetText(L["Officers: click an item to change its star. Raiders see the change as soon as it's made."])
    else
        P.note:SetText(L["Filled from our own kills, other players' exports and wowtbc.gg. Hover an item for more."])
    end
    P.list:SetItems(Rows(), true)
end

function P.Dirty() if P.list then P.list:Refresh() end end

for _, ev in ipairs({ "FT_LOOT_CHANGED", "FT_SHARED_CHANGED" }) do
    FT.On(ev, function()
        if P.list and P.list:IsVisible() and raid == "live" then P.Show() end
    end)
end
