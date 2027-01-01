-- Shows what equipping would change, one row per slot, before anything is changed.
local _, ns = ...

local Window = ns.Window
local page = Window.AddPage("Gear")
ns.GearPage = page

local WIDTH, MARGIN = Window.WIDTH, Window.MARGIN
local BOTTOM = 44 -- space for the Equip button
local ROW_HEIGHT, ICON = 24, 20
local SLOT_WIDTH, ITEM_WIDTH, NOTE_WIDTH = 80, 260, 105

local createText = Window.CreateText

local equipButton = CreateFrame("Button", nil, page.frame, "UIPanelButtonTemplate")
equipButton:SetSize(100, 22)
equipButton:SetPoint("BOTTOM", 0, 12)
equipButton:SetText("Equip")
equipButton:SetScript("OnClick", function()
    ns.Recommend.Equip(true)
end)

-- An icon, item level and name that show the item's tooltip on mouseover.
local function createItem(row, x)
    local button = CreateFrame("Button", nil, row)
    button:SetSize(ITEM_WIDTH, ROW_HEIGHT)
    button:SetPoint("LEFT", x, 0)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(ICON, ICON)
    button.icon:SetPoint("LEFT")
    button.text = createText(button, "GameFontHighlight", ITEM_WIDTH - ICON - 10)
    button.text:SetPoint("LEFT", button.icon, "RIGHT", 5, 0)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.link)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    -- Shift-click links the item in chat and Ctrl-click tries it on, as in the bags.
    button:SetScript("OnClick", function(self)
        HandleModifiedItemClick(self.link)
    end)
    return button
end

local function showItem(button, item)
    button:SetShown(item ~= nil)
    if item then
        button.link = item.link
        button.icon:SetTexture(C_Item.GetItemIconByID(item.itemID))
        button.text:SetText(item.itemLevel .. " " .. item.link)
    end
end

-- Rows and lines of text are reused, since frames cannot be deleted.
local rows, lines = {}, {}

local function getRow(index)
    local row = rows[index]
    if not row then
        row = CreateFrame("Frame", nil, page.frame)
        row:SetSize(WIDTH - 2 * MARGIN, ROW_HEIGHT)
        row.slot = createText(row, "GameFontNormal", SLOT_WIDTH)
        row.slot:SetPoint("LEFT")
        row.old = createItem(row, SLOT_WIDTH)
        row.new = createItem(row, SLOT_WIDTH + ITEM_WIDTH)
        row.note = createText(row, "GameFontDisableSmall", NOTE_WIDTH)
        row.note:SetPoint("LEFT", SLOT_WIDTH + 2 * ITEM_WIDTH, 0)
        rows[index] = row
    end
    return row
end

local function getLine(index)
    lines[index] = lines[index] or createText(page.frame, "GameFontNormal", WIDTH - 2 * MARGIN)
    return lines[index]
end

function page.refresh()
    local preview, reason = ns.Recommend.Preview()
    local y, rowCount, lineCount = Window.TOP, 0, 0

    local function place(region)
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", MARGIN, -y)
        region:Show()
        y = y + ROW_HEIGHT
    end
    local function addLine(text)
        lineCount = lineCount + 1
        local line = getLine(lineCount)
        line:SetText(text)
        place(line)
    end
    local function addRows(entries)
        for _, entry in ipairs(entries) do
            rowCount = rowCount + 1
            local row = getRow(rowCount)
            row.slot:SetText(entry.slotName)
            row.note:SetText(entry.note or "")
            showItem(row.old, entry.old)
            showItem(row.new, entry.item)
            place(row)
        end
    end

    if not preview then
        addLine(reason)
    elseif #preview.changes == 0 then
        addLine("You are already wearing the best gear you have.")
    else
        addLine("Items on the right would replace the ones on the left.")
        addRows(preview.changes)
    end
    if preview then
        for _, note in ipairs(preview.notes) do
            addLine(note)
        end
        if #preview.suggestions > 0 then
            addLine("Worth a look: your guide ranks the trinket on the right higher.")
            addRows(preview.suggestions)
        end
    end

    for index = rowCount + 1, #rows do
        rows[index]:Hide()
    end
    for index = lineCount + 1, #lines do
        lines[index]:Hide()
    end
    equipButton:SetEnabled(preview ~= nil and #preview.changes > 0)
    return y + BOTTOM
end
