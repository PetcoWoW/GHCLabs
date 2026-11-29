-- GHCLabs: Rules. How loot works in Get Some Help, on one plain page: the stars, the lists, your wishlist, loot
-- night, the officers, and what the addon sends. (Hovering any star anywhere says what it means, too.)
local ADDON, FT = ...
local UI, L = FT.UI, FT.L
local Lab = FT.Lab

local P = {}
FT.Pages.rules = P

local PAD = 14
local STAR = "|T" .. FT.STAR_TEX .. ":18|t "

-- { heading, text }: written the way you'd explain it in voice
local SECTIONS = {
    { STAR .. L["Gold items"], L["The highest raider on that role's list who wants it gets it. Then they drop to the bottom of their list. A gold item you won anywhere else, a pug or a soft-res, counts too."] },
    { L["Silver items"], L["A roll among everyone who wants it, main spec first. Officers may give it to whoever has gone longest without an item instead."] },
    { L["Everything else"], L["No star: main spec over off spec, then the highest roll. That's also how every item works before the officers have starred anything."] },
    { L["The lists"], L["Four lists: Tank, Physical DPS, Caster DPS and Healer. Hybrids sit where they play (Enhancement and Survival on Physical DPS). A new raider starts at the bottom of their spec's list. Your place only changes when you win a gold item, or when an officer moves you."] },
    { L["Your wishlist"], L["Mark the items you're going for with I want it on Who's next. Everyone can see who wants what. The officers have the final say: a wishlist is your voice, not a rule."] },
    { L["On a raid night"], L["When a starred item drops, the addon says in raid chat who it goes to. Roll on the game's own window as always. Won a gold item that was meant for someone else? The addon asks you to trade it to them: the game gives you two hours."] },
    { L["Raid prep"], L["Before each raid, Raiders, Prep lists what to bring for your spec, and any resistance the raid needs. It ticks itself off from your bags, and the officers can see who's ready."] },
    { L["The officers"], L["The top two guild ranks. They set the raid times, the stars and the prep, and they can overrule anything. Their call is final."] },
    { L["What the addon sends"], L["Hidden messages to the guild and the raid, never during a boss fight: your hello (name, class, level, spec, version), your wishlist, and how ready you are for the next raid. Officers' copies also send the raid times, the stars and the lists. Nothing is ever posted in chat except the loot calls on a raid night."] },
}

function P.Build(p)
    P.title = UI.Title(p, 20, "text")
    P.title:SetPoint("TOPLEFT", PAD + 2, -PAD - 2)
    P.title:SetText(L["How loot works"])
    P.lead = UI.Text(p, 13, "muted")
    P.lead:SetPoint("TOPLEFT", P.title, "BOTTOMLEFT", 0, -8)
    P.lead:SetPoint("RIGHT", -PAD, 0)
    P.lead:SetText(L["Get Some Help's rules, in plain words. Hover any star in the addon for the short version."])
    local scroll, content = UI.ScrollArea(p)
    scroll:SetPoint("TOPLEFT", P.lead, "BOTTOMLEFT", -2, -14)
    scroll:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    P.scroll, P.content = scroll, content
    P.blocks = {}
    for i, s in ipairs(SECTIONS) do
        local b = UI.Panel(content, "bg1", "line")
        b.head = UI.Title(b, 15, i == 1 and "gold" or (i == 2 and "silver" or "text"))
        b.head:SetPoint("TOPLEFT", 14, -12)
        b.head:SetPoint("RIGHT", -14, 0)
        b.head:SetText(s[1])
        b.body = UI.Text(b, 14, "text")
        b.body:SetPoint("TOPLEFT", b.head, "BOTTOMLEFT", 0, -8)
        b.text = s[2]
        P.blocks[i] = b
    end
    UI.OnSize(scroll, function() if P.shown then P.Layout() end end)
end

-- two columns of cards, each as tall as its words
function P.Layout()
    local w = P.scroll:GetWidth() or 800
    P.content:SetWidth(w)
    local gap = 12
    local cw = math.floor((w - gap) / 2)
    local colY = { 0, 0 }
    for i, b in ipairs(P.blocks) do
        local col = colY[1] <= colY[2] and 1 or 2
        local h = UI.Wrap(b.body, b.text, cw - 28)
        local bh = h + UI.RowH(48)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", P.content, "TOPLEFT", (col - 1) * (cw + gap), -colY[col])
        b:SetSize(cw, bh)
        colY[col] = colY[col] + bh + gap
    end
    P.content:SetHeight(math.max(colY[1], colY[2], 10))
end

function P.Show()
    P.shown = true
    P.Layout()
end
