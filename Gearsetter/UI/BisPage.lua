-- Shows a spec's best in slot lists and trinket tiers. For looking only: nothing here changes what
-- gets equipped.
local _, ns = ...

local Window, SpecMenu = ns.Window, ns.SpecMenu
local page = Window.AddPage("Best in Slot")
ns.BisPage = page

local ROW_HEIGHT, LIST_HEIGHT = 24, 288
local MARK_WIDTH, SLOT_WIDTH, ITEM_WIDTH = 20, 84, 290
local TEXT_WIDTH = Window.WIDTH - 2 * Window.MARGIN

local viewedList -- nil shows the first list that suits the player
local menus

-- Every list the guide has, as { name, heroTree, rows = { { label, item, note } } }.
local function lists(spec)
    local all = {}
    for _, list in ipairs(spec.bis) do
        local rows = {}
        for i, item in ipairs(list.items) do
            local note = item.source or ""
            rows[i] = {
                label = item.slot,
                item = item,
                note = item.catalystSourceID and note .. " (Catalyst)" or note,
            }
        end
        all[#all + 1] = {
            name = list.heroTree and ("%s: %s"):format(list.heroTree, list.name) or list.name,
            heroTree = list.heroTree,
            rows = rows,
        }
    end
    for _, group in ipairs(spec.trinketTiers) do
        local rows = {}
        for _, tier in ipairs(group.tiers) do
            for _, item in ipairs(tier.items) do
                rows[#rows + 1] = { label = tier.name:gsub(" [Tt]rinkets$", ""), item = item, note = "" }
            end
        end
        all[#all + 1] = {
            name = #spec.trinketTiers > 1 and "Trinkets: " .. group.name or "Trinket tiers",
            rows = rows,
        }
    end
    return all
end

-- The lists, and the one to show: the player's choice, else the first for their hero tree, else the
-- guide's first. Lists are matched by name, since they are rebuilt each time.
local function view()
    local spec = ns.specs[SpecMenu.Viewed()]
    if not spec then
        return {}, nil
    end
    local _, subTreeID = ns.PlayerSpec()
    local tree = ns.Guide.FindHeroTree(spec, subTreeID)
    local all, suited = lists(spec), nil
    for _, list in ipairs(all) do
        if list.name == viewedList then
            return all, list, spec
        end
        if not suited and tree and list.heroTree == tree.name then
            suited = list
        end
    end
    return all, suited or all[1], spec
end

menus = SpecMenu.Create(page, function(_, root)
    for _, list in ipairs((view())) do
        root:CreateRadio(list.name, function(name)
            local _, shown = view()
            return shown ~= nil and shown.name == name
        end, function(name)
            viewedList = name
            page.list.ScrollToTop()
            Window.Refresh()
        end, list.name)
    end
end)

local intro = Window.CreateText(page.frame, "GameFontHighlight", TEXT_WIDTH)
intro:SetPoint("TOPLEFT", menus.spec, "BOTTOMLEFT", 0, -10)

page.list = Window.CreateList(page.frame, LIST_HEIGHT, ROW_HEIGHT, function(row, width)
    row.mark = row:CreateTexture(nil, "ARTWORK")
    row.mark:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    row.mark:SetSize(14, 14)
    row.mark:SetPoint("LEFT")
    row.label = Window.CreateText(row, "GameFontNormal", SLOT_WIDTH)
    row.label:SetPoint("LEFT", MARK_WIDTH, 0)
    row.item = Window.CreateItem(row, ITEM_WIDTH)
    row.item:SetPoint("LEFT", MARK_WIDTH + SLOT_WIDTH, 0)
    local noteX = MARK_WIDTH + SLOT_WIDTH + ITEM_WIDTH
    row.note = Window.CreateText(row, "GameFontDisableSmall", width - noteX)
    row.note:SetPoint("LEFT", noteX, 0)
end)
page.list:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -10)

local credit = Window.CreateText(page.frame, "GameFontDisable", TEXT_WIDTH)
credit:SetPoint("TOPLEFT", page.list, "BOTTOMLEFT", 0, -10)

-- An item link for the version the guide lists, so the tooltip shows the right item level.
local function itemString(item, specID)
    local bonusIDs = item.bonusIDs or {}
    local parts = { "item", item.id, 0, 0, 0, 0, 0, 0, 0, UnitLevel("player"), specID, 0, 0, #bonusIDs }
    for _, bonusID in ipairs(bonusIDs) do
        parts[#parts + 1] = bonusID
    end
    return table.concat(parts, ":")
end

function page.refresh()
    local _, list, spec = view()
    menus:Update(list and list.name)
    page.list:SetShown(list ~= nil)
    credit:SetShown(list ~= nil)
    if not list then
        intro:SetText("No guide for this character yet. Choose a spec above to look at one.")
        return 0
    end
    intro:SetText("The guide's ideal gear, as something to aim for. A tick marks items you have with you.")
    local specID = SpecMenu.Viewed()
    page.list:Fill(list.rows, function(row, entry)
        local text = itemString(entry.item, specID)
        -- The full link has the item's colour and translated name, but may still be loading. The
        -- window refreshes when it arrives.
        local _, link = C_Item.GetItemInfo(text)
        row.label:SetText(entry.label)
        row.note:SetText(entry.note)
        row.mark:SetShown(C_Item.GetItemCount(entry.item.id) > 0)
        row.item:SetItem(entry.item.id, link or text, link or entry.item.name)
    end)
    local source = spec.attribution.gear
    credit:SetText(
        ("Guide by %s on Icy Veins, updated %s for patch %s."):format(
            table.concat(source.authors, ", "),
            source.updated,
            source.patch
        )
    )
    return Window.TOP + 6 + 25 + 10 + 14 + 10 + LIST_HEIGHT + 10 + 14 + Window.MARGIN
end

function page.reset()
    viewedList = nil
    SpecMenu.Reset()
end
