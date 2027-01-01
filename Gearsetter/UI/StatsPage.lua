-- Shows a spec's stat order, and lets the player pick another of its guide's lists or reorder it.
local _, ns = ...

local Window, Priorities = ns.Window, ns.Priorities
local page = Window.AddPage("Stats")
ns.StatsPage = page

local ROW_HEIGHT, GAP = 26, 10
local TEXT_WIDTH = Window.WIDTH - 2 * Window.MARGIN
local STATS = 4
local LIST_NAMES = {
    ["single-target"] = "Single target",
    aoe = "AoE",
    raid = "Raid",
    mythicplus = "Mythic+",
    defensive = "Defensive",
    damage = "Damage",
}

-- What the player chose to look at. nil follows their own spec, and the list in use.
local viewedSpec, viewedList

local specMenu, listMenu, status, useButton, resetButton, heroTree, intro, details
local rows = {}
local menusReady = false

local function specID()
    return viewedSpec or (ns.PlayerSpec())
end

-- The spec, its saved data, the list on show and the list in use. nil without a guide.
local function view()
    local id = specID()
    local spec = ns.specs[id]
    if not spec then
        return nil
    end
    local ownSpec, subTreeID = ns.PlayerSpec()
    local saved = ns.SavedPriorities(id)
    local active = Priorities.Active(spec, id == ownSpec and subTreeID or nil, saved)
    -- The player may have changed spec since choosing a list.
    local entry = tContains(spec.statPriorities, viewedList) and viewedList or active
    return spec, saved, entry, active, id == ownSpec
end

local function listName(entry)
    local key = Priorities.Key(entry)
    return LIST_NAMES[key] or key
end

local function className(spec)
    return LOCALIZED_CLASS_NAMES_MALE[spec.class:gsub("-", ""):upper()]
end

local function buildSpecMenu(_, root)
    local classes, byName = {}, {}
    for id, spec in pairs(ns.specs) do
        local name = className(spec)
        if not byName[name] then
            byName[name] = {}
            classes[#classes + 1] = name
        end
        table.insert(byName[name], id)
    end
    table.sort(classes)
    for _, name in ipairs(classes) do
        local submenu = root:CreateButton(name)
        table.sort(byName[name])
        for _, id in ipairs(byName[name]) do
            submenu:CreateRadio(GetSpecializationNameForSpecID(id), function(data)
                return data == specID()
            end, function(data)
                viewedSpec, viewedList = data, nil
                Window.Refresh()
            end, id)
        end
    end
end

local function buildListMenu(_, root)
    local spec = view()
    for _, entry in ipairs(spec and spec.statPriorities or {}) do
        root:CreateRadio(listName(entry), function(data)
            return data == select(3, view())
        end, function(data)
            viewedList = data
            Window.Refresh()
        end, entry)
    end
end

local function move(from, to)
    local _, saved, entry = view()
    Priorities.Move(entry, saved, from, to)
    Window.Refresh()
end

local function createArrow(row, direction, x, onClick)
    local button = CreateFrame("Button", nil, row)
    button:SetSize(20, 18)
    button:SetPoint("LEFT", x, 0)
    local path = "Interface\\Buttons\\UI-ScrollBar-Scroll" .. direction .. "Button-"
    button:SetNormalTexture(path .. "Up")
    button:SetPushedTexture(path .. "Down")
    button:SetDisabledTexture(path .. "Disabled")
    button:SetHighlightTexture(path .. "Highlight", "ADD")
    -- These pictures have a wide empty border.
    for _, texture in ipairs({
        button:GetNormalTexture(),
        button:GetPushedTexture(),
        button:GetDisabledTexture(),
        button:GetHighlightTexture(),
    }) do
        texture:SetTexCoord(0.2, 0.8, 0.25, 0.75)
    end
    button:SetScript("OnClick", onClick)
    return button
end

local function createButton(text, width, onClick)
    local button = CreateFrame("Button", nil, page.frame, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

do
    local left, y = Window.MARGIN, -(Window.TOP + 6)
    specMenu = CreateFrame("DropdownButton", nil, page.frame, "WowStyle1DropdownTemplate")
    specMenu:SetWidth(220)
    specMenu:SetPoint("TOPLEFT", left, y)
    listMenu = CreateFrame("DropdownButton", nil, page.frame, "WowStyle1DropdownTemplate")
    listMenu:SetWidth(180)
    listMenu:SetPoint("LEFT", specMenu, "RIGHT", 12, 0)

    status = Window.CreateText(page.frame, "GameFontDisable", 260)
    status:SetPoint("LEFT", listMenu, "RIGHT", 14, 0)
    useButton = createButton("Use this list", 110, function()
        local _, saved, entry = view()
        Priorities.Pick(entry, saved)
        Window.Refresh()
    end)
    useButton:SetPoint("LEFT", listMenu, "RIGHT", 12, 0)

    y = y - 25 - GAP
    heroTree = Window.CreateText(page.frame, "GameFontHighlight", TEXT_WIDTH)
    heroTree:SetPoint("TOPLEFT", left, y)
    y = y - 14 - GAP
    intro = Window.CreateText(page.frame, "GameFontHighlight", TEXT_WIDTH)
    intro:SetPoint("TOPLEFT", left, y)
    y = y - 14 - GAP

    for i = 1, STATS do
        local row = CreateFrame("Frame", nil, page.frame)
        row:SetSize(500, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", left, y)
        row.stat = Window.CreateText(row, "GameFontNormalLarge", 190)
        row.stat:SetPoint("LEFT")
        row.up = createArrow(row, "Up", 200, function()
            move(i, i - 1)
        end)
        row.down = createArrow(row, "Down", 224, function()
            move(i, i + 1)
        end)
        row.remark = Window.CreateText(row, "GameFontDisable", 240)
        row.remark:SetPoint("LEFT", 256, 0)
        row.up:SetEnabled(i > 1)
        row.down:SetEnabled(i < STATS)
        rows[i] = row
        y = y - ROW_HEIGHT
    end

    resetButton = createButton("Reset to guide", 120, function()
        local _, saved, entry = view()
        Priorities.Reset(entry, saved)
        Window.Refresh()
    end)
    resetButton:SetPoint("LEFT", rows[1], "RIGHT", 12, 0)

    details = Window.CreateText(page.frame, "GameFontHighlight", TEXT_WIDTH)
    details:SetWordWrap(true)
    details:SetSpacing(4)
    details:SetPoint("TOPLEFT", left, y - GAP)
    page.detailsTop = GAP - y
end

-- Names the hero tree, and says whether it changes the stats.
local function describeHeroTree(spec, own)
    local split = false
    for _, entry in ipairs(spec.statPriorities) do
        split = split or entry.heroTree ~= nil
    end
    local effect = split and "This guide has separate stats for each hero tree."
        or "This guide uses the same stats for every hero tree."
    if own then
        local _, subTreeID = ns.PlayerSpec()
        local tree = ns.Guide.FindHeroTree(spec, subTreeID)
        return ("Your hero tree: |cffffd100%s|r. %s"):format(tree and tree.name or "none yet", effect)
    end
    return effect
end

-- The guide's own list, its notes that apply here, and who wrote it.
local function describe(spec, entry)
    local parts = { "Guide: " .. ns.Guide.FormatPriority(entry.priority), "" }
    for _, note in ipairs(spec.notes) do
        if not note.heroTree then
            parts[#parts + 1] = "- " .. note.note
        elseif not entry.heroTree or entry.heroTree == note.heroTree then
            parts[#parts + 1] = ("- %s: %s"):format(note.heroTree, note.note)
        end
    end
    local credit = spec.attribution.stats
    parts[#parts + 1] = ""
    parts[#parts + 1] = ("|cff999999Guide by %s on Icy Veins, updated %s for patch %s.|r"):format(
        table.concat(credit.authors, ", "),
        credit.updated,
        credit.patch
    )
    return table.concat(parts, "\n")
end

function page.refresh()
    local id = specID()
    local spec, saved, entry, active, own = view()

    -- Not done at load, because this builds the menus and the game may not know spec names yet.
    if not menusReady then
        menusReady = true
        specMenu:SetupMenu(buildSpecMenu)
        listMenu:SetupMenu(buildListMenu)
    end
    specMenu:OverrideText(
        spec and ("%s %s"):format(GetSpecializationNameForSpecID(id), className(spec)) or "Choose a spec"
    )

    for _, region in ipairs({ status, heroTree, resetButton, details, unpack(rows) }) do
        region:SetShown(spec ~= nil)
    end
    listMenu:SetShown(spec ~= nil and #spec.statPriorities > 1)
    useButton:Hide()
    if not spec then
        intro:SetText("No guide for this character yet. Choose a spec above to look at one.")
        return 0
    end

    heroTree:SetText(describeHeroTree(spec, own))
    intro:SetText("Best first. This decides between items once item level and main stat are counted.")
    listMenu:OverrideText(listName(entry))
    if #spec.statPriorities == 1 then
        status:SetText("")
    elseif entry == active and (own or not entry.heroTree) then
        status:SetText("In use")
    elseif entry.heroTree and not Priorities.Picked(spec, saved) then
        status:SetText("Used while you play " .. entry.heroTree)
    else
        status:Hide()
        useButton:Show()
    end

    local order, changed = Priorities.Order(entry, saved)
    local remarks = Priorities.Remarks(entry, saved)
    for i, row in ipairs(rows) do
        row.stat:SetText(("%d. %s"):format(i, order[i]))
        row.remark:SetText(remarks[order[i]] or "")
    end
    resetButton:SetEnabled(changed)
    details:SetText(describe(spec, entry))
    return page.detailsTop + details:GetStringHeight() + Window.MARGIN
end

function page.reset()
    viewedSpec, viewedList = nil, nil
end
