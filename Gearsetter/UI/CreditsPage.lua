-- Credits the guide writers and gives links to their guides. Addons cannot open a browser, so links
-- go in a box to copy from.
local _, ns = ...

local Window, SpecMenu = ns.Window, ns.SpecMenu
local page = Window.AddPage("Credits")
ns.CreditsPage = page

local SITE = "https://www.icy-veins.com/wow/"
local ROW_HEIGHT, LIST_HEIGHT = 26, 250
local NAME_WIDTH, BUTTON_WIDTH = 220, 100
local TEXT_WIDTH = Window.WIDTH - 2 * Window.MARGIN

local intro = Window.CreateText(page.frame, "GameFontHighlight", TEXT_WIDTH)
intro:SetWordWrap(true)
intro:SetSpacing(4)
intro:SetPoint("TOPLEFT", Window.MARGIN, -(Window.TOP + 6))
intro:SetText(
    "Every stat priority, best in slot list and trinket ranking comes from the guides on Icy Veins. They "
        .. "belong to Icy Veins and the writers below. Please visit the guides: they explain far more than this "
        .. "addon can.\nGearsetter is made by averageScrub, and is not affiliated with Icy Veins or Blizzard."
)

local hint = Window.CreateText(page.frame, "GameFontNormal", 190)
hint:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", 0, -16)
hint:SetText("Press Ctrl+C to copy this link:")

local box = CreateFrame("EditBox", nil, page.frame, "InputBoxTemplate")
box:SetSize(TEXT_WIDTH - 205, 20)
box:SetPoint("LEFT", hint, "RIGHT", 12, 0)
box:SetAutoFocus(false)
local url = SITE

local function showLink(link)
    url = link
    box:SetText(url)
    box:SetCursorPosition(0)
end

-- Selects the link, ready to copy.
local function offerLink(link)
    showLink(link)
    box:SetFocus()
    box:HighlightText()
end

showLink(SITE)
-- The box is only for copying, so undo any typing.
box:SetScript("OnTextChanged", function(_, typed)
    if typed then
        offerLink(url)
    end
end)

local function createLinkButton(row, text, x)
    local button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    button:SetSize(BUTTON_WIDTH, 20)
    button:SetPoint("RIGHT", x, 0)
    button:SetText(text)
    button:SetScript("OnClick", function(self)
        offerLink(self.url)
    end)
    return button
end

local list = Window.CreateList(page.frame, LIST_HEIGHT, ROW_HEIGHT, function(row, width)
    row.name = Window.CreateText(row, "GameFontNormal", NAME_WIDTH)
    row.name:SetPoint("LEFT")
    row.writers = Window.CreateText(row, "GameFontHighlight", width - NAME_WIDTH - 2 * BUTTON_WIDTH - 20)
    row.writers:SetPoint("LEFT", NAME_WIDTH, 0)
    row.stats = createLinkButton(row, "Stats guide", -BUTTON_WIDTH - 6)
    row.gear = createLinkButton(row, "Gear guide", 0)
end)
list:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -16)

function page.refresh()
    local specIDs = {}
    for _, class in ipairs(SpecMenu.Classes()) do
        for _, specID in ipairs(class.specIDs) do
            specIDs[#specIDs + 1] = specID
        end
    end
    list:Fill(specIDs, function(row, specID)
        local credit = ns.specs[specID].attribution
        row.name:SetText(SpecMenu.Name(specID))
        row.writers:SetText(table.concat(credit.stats.authors, ", "))
        row.stats.url, row.gear.url = credit.stats.url, credit.gear.url
    end)
    return Window.TOP + 6 + intro:GetStringHeight() + 16 + 14 + 16 + LIST_HEIGHT + Window.MARGIN
end

function page.reset()
    showLink(SITE)
    box:ClearFocus()
end
