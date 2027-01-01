-- The addon's window: a frame with one tab per page.
local _, ns = ...

local Window = { WIDTH = 740, MARGIN = 16, TOP = 32 } -- TOP leaves space for the title bar
ns.Window = Window

local MIN_HEIGHT = 380 -- keeps the tabs still when switching between short pages
local REFRESH_DELAY = 0.1
local ITEM_HEIGHT, ICON = 24, 20
local SCROLL_BAR = 24

local frame = CreateFrame("Frame", "GearsetterFrame", UIParent, "DefaultPanelFlatTemplate")
frame:Hide()
frame:SetSize(Window.WIDTH, MIN_HEIGHT)
frame:SetPoint("TOP", 0, -150)
frame:SetFrameStrata("HIGH")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    -- The game may now hold the window by another corner. Hold it by the top, so it grows downwards.
    local left, top = self:GetLeft(), self:GetTop()
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
end)
frame.TitleContainer.TitleText:SetText("Gearsetter")
CreateFrame("Button", nil, frame, "UIPanelCloseButtonDefaultAnchors")
-- Lets Escape close the window.
table.insert(UISpecialFrames, "GearsetterFrame")

local pages = {}
local current

function Window.Refresh()
    frame:SetHeight(math.max(MIN_HEIGHT, current.refresh()))
end

local function open(page)
    current = page
    for _, other in ipairs(pages) do
        other.frame:SetShown(other == page)
    end
    PanelTemplates_SetTab(frame, page.index)
    frame:Show()
    Window.Refresh()
end

-- Adds a tab. The caller then sets
--   page.refresh   draws the page and returns the window height it needs
--   page.reset     optional, called when the window closes
function Window.AddPage(title)
    local page = { index = #pages + 1, frame = CreateFrame("Frame", nil, frame) }
    pages[page.index] = page
    page.frame:SetAllPoints()
    page.frame:Hide()
    local tab = CreateFrame("Button", "GearsetterFrameTab" .. page.index, frame, "PanelTabButtonTemplate")
    tab:SetID(page.index)
    tab:SetText(title)
    tab:SetScript("OnClick", function()
        open(page)
    end)
    if page.index == 1 then
        tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 11, 2)
    end
    PanelTemplates_SetNumTabs(frame, page.index)
    return page
end

-- Opens the window on a page, or closes it if that page is already showing. Without a page, this
-- is the last one the player looked at.
function Window.Toggle(page)
    page = page or current or pages[1]
    if frame:IsShown() and current == page then
        frame:Hide()
    else
        open(page)
    end
end

function Window.CreateText(parent, font, width)
    local text = parent:CreateFontString(nil, "ARTWORK", font)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    text:SetWidth(width)
    return text
end

-- An icon and text that show the item's tooltip on mouseover. Fill it with button:SetItem().
--   button.hint           optional line to add to the tooltip
--   button.onRightClick   optional, called with the item's link
function Window.CreateItem(parent, width)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, ITEM_HEIGHT)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(ICON, ICON)
    button.icon:SetPoint("LEFT")
    button.text = Window.CreateText(button, "GameFontHighlight", width - ICON - 10)
    button.text:SetPoint("LEFT", button.icon, "RIGHT", 5, 0)
    function button:SetItem(itemID, link, text)
        self.link = link
        self.icon:SetTexture(C_Item.GetItemIconByID(itemID))
        self.text:SetText(text)
    end
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.link)
        if self.hint then
            GameTooltip:AddLine(self.hint, 0.5, 0.8, 1)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    button:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "RightButton" then
            if self.onRightClick then
                GameTooltip:Hide()
                self.onRightClick(self.link)
            end
        else
            -- Shift-click links the item in chat and Ctrl-click tries it on, as in the bags.
            HandleModifiedItemClick(self.link)
        end
    end)
    return button
end

-- A scrolling list as wide as the window.
--   createRow(row, width)    adds what a row shows, once per row
--   list:Fill(entries, fill) shows one row per entry, calling fill(row, entry)
function Window.CreateList(parent, height, rowHeight, createRow)
    local width = Window.WIDTH - 2 * Window.MARGIN - SCROLL_BAR
    local list = CreateFrame("ScrollFrame", nil, parent, "ScrollFrameTemplate")
    list:SetSize(width, height)
    list.ScrollBar:SetHideIfUnscrollable(true)
    local content = CreateFrame("Frame", nil, list)
    content:SetSize(width, 1)
    list:SetScrollChild(content)

    local rows = {} -- reused, since frames cannot be deleted
    function list.Fill(_, entries, fill)
        for index, entry in ipairs(entries) do
            local row = rows[index]
            if not row then
                row = CreateFrame("Frame", nil, content)
                row:SetSize(width, rowHeight)
                row:SetPoint("TOPLEFT", 0, -(index - 1) * rowHeight)
                createRow(row, width)
                rows[index] = row
            end
            fill(row, entry)
            row:Show()
        end
        for index = #entries + 1, #rows do
            rows[index]:Hide()
        end
        content:SetHeight(math.max(1, #entries * rowHeight))
    end
    function list.ScrollToTop()
        list:SetVerticalScroll(0)
    end
    return list
end

frame:SetScript("OnHide", function()
    for _, page in ipairs(pages) do
        if page.reset then
            page.reset()
        end
    end
end)

-- Keep an open window up to date. Several of these fire together, so wait and refresh once.
local waiting = false
local events = CreateFrame("Frame")
for _, event in ipairs({
    "BAG_UPDATE_DELAYED",
    "GET_ITEM_INFO_RECEIVED",
    "PLAYER_EQUIPMENT_CHANGED",
    "PLAYER_LEVEL_UP",
    "PLAYER_SPECIALIZATION_CHANGED",
    "TRAIT_CONFIG_UPDATED",
}) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function()
    if waiting or not frame:IsShown() then
        return
    end
    waiting = true
    C_Timer.After(REFRESH_DELAY, function()
        waiting = false
        if frame:IsShown() then
            Window.Refresh()
        end
    end)
end)
