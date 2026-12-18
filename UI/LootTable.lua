-- GHCLabs: Loot table (Raid › Loot table). Every raid's bosses and everything they drop (Data/RaidLoot.lua, plus
-- anything we've seen drop that isn't in it), how often it's dropped for us, and where you'd stand on each epic
-- today: your place among everyone it's for, and who's first. (Update 20: the stars, wishlists, suggestions and
-- the sample Import/Export went; every purple is in line.)
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local D, Lab = FT.Data, FT.Lab

local P = {}
FT.Pages.table = P

local PAD = 14
local raid

local COLS = {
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
    { key = "seen", title = L["Seen drop"], width = 84, justify = "RIGHT" },
    { key = "you", title = L["You"], width = 150 },
    { key = "first", title = L["First in line"], width = 170 },
}

-- where everyone stands on an item, worked out once per showing of the page (the ranking is the advisor's)
local stand = {}
local function Stand(id)
    local s = stand[id]
    if s then return s end
    s = {}
    if FT.InLine(id) then
        local ok, rank = pcall(FT.Advisor.Rank, id)
        local n = 0
        for _, r in ipairs(ok and rank or {}) do
            if not r.excluded then
                n = n + 1
                if n == 1 then s.first = r.who end
                if r.who == D.me then s.place = n end
            elseif r.who == D.me then s.out = r.excluded end
        end
        s.n = n
    end
    stand[id] = s
    return s
end

local function Rows()
    local out = {}
    local info = raid and D.raidInfo[raid]
    for _, b in ipairs(info and info.bosses or {}) do
        out[#out + 1] = { head = b[1] }
        for _, id in ipairs(b[2]) do out[#out + 1] = { id = id } end
    end
    return out
end

function P.Build(p)
    local opts = {}
    for _, key in ipairs(D.raidOrder) do
        local r = D.raidInfo[key]
        opts[#opts + 1] = { key, r.name .. " (" .. r.size .. ")" }
    end
    raid = raid or (opts[1] and opts[1][1])
    P.seg = UI.Segmented(p, opts, function(v) raid = v; P.Show() end, 24)
    P.seg:SetPoint("TOPLEFT", PAD, -PAD)
    P.sample = Lab.SampleTag(p)
    P.sample:SetPoint("TOPRIGHT", -PAD, -PAD - 4)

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
            local it = D.items[r.id] or {}
            c.item.icon:SetItem(r.id)
            c.item.text:SetText(FT.ItemText(r.id))
            c.slot:SetText(it.slot or "")
            c.seen:SetText((it.seen or 0) > 0 and string.format(L["%d times"], it.seen) or FT.C("dim", L["not yet"]))
            local s = Stand(r.id)
            if s.place then
                UI.FitBits(c.you, FT.C(s.place == 1 and "up" or "text", string.format(L["#%d of %d"], s.place, s.n)))
            elseif s.out then
                UI.FitBits(c.you, FT.C("dim", s.out))
            else
                c.you:SetText(FT.C("dim", "-"))
            end
            UI.FitBits(c.first, s.first and (s.first == D.me and FT.C("up", L["you"]) or Lab.Who(s.first)) or FT.C("dim", s.n and L["nobody it's for"] or "-"))
        end,
        onClick = function(r)
            if r.id and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
                local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
                local ok, _, link = pcall(GetInfo, r.id)
                if ok and link then ChatEdit_InsertLink(link) end
            end
        end,
        onEnter = function(row, r)
            if r.id then Lab.ItemTip(row, r.id, L["Shift-click: link it in chat."]) end
        end,
    })
    P.list:SetPoint("TOPLEFT", P.header, "BOTTOMLEFT", 0, -2)
    P.list:SetPoint("BOTTOMRIGHT", -6, 6)
end

function P.Show()
    stand = {}
    P.seg:SetValue(raid)
    P.sample:SetShown(not D.live)
    local info = raid and D.raidInfo[raid]
    if not info then P.list:SetItems({}, true) return end
    local n, seen = 0, 0
    for _, b in ipairs(info.bosses) do
        for _, id in ipairs(b[2]) do
            n = n + 1
            if ((D.items[id] or {}).seen or 0) > 0 then seen = seen + 1 end
        end
    end
    P.lead:SetText(string.format(L["%s: %d bosses, %d items, %d seen drop for us."], info.name, #info.bosses, n, seen))
    if #info.bosses == 0 then
        P.note:SetText(L["Nothing's dropped here yet: the table fills in boss by boss from our own kills."])
        P.list:SetEmptyText(L["Nothing here yet."])
    else
        P.note:SetText(L["You: your place among everyone each epic is for, as things stand today. It moves as you wait, show up and gear up."])
        P.list:SetEmptyText(nil)
    end
    P.list:SetItems(Rows(), true)
end

function P.Dirty() if P.list then stand = {}; P.list:Refresh() end end

FT.On("FT_LOOT_CHANGED", function()
    if P.list and P.list:IsVisible() then P.Show() end
end)
