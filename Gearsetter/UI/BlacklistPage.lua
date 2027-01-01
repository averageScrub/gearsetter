-- Shows the items that are never equipped, and takes new ones by drag and drop.
local _, ns = ...

local Window, Blacklist = ns.Window, ns.Blacklist
local page = Window.AddPage("Blacklist")
ns.BlacklistPage = page

local ROW_HEIGHT, DROP_HEIGHT, LIST_HEIGHT = 24, 40, 270
local REMOVE_WIDTH = 80
local WIDTH = Window.WIDTH - 2 * Window.MARGIN

local function addFromCursor()
    local kind, _, link = GetCursorInfo()
    if kind == "item" then
        ClearCursor() -- puts the item back where it was
        Blacklist.Add(link)
        Window.Refresh()
    end
end

local drop = CreateFrame("Button", nil, page.frame)
drop:SetSize(WIDTH, DROP_HEIGHT)
drop:SetPoint("TOPLEFT", Window.MARGIN, -(Window.TOP + 6))
local background = drop:CreateTexture(nil, "BACKGROUND")
background:SetAllPoints()
background:SetColorTexture(1, 1, 1, 0.08)
local highlight = drop:CreateTexture(nil, "HIGHLIGHT")
highlight:SetAllPoints()
highlight:SetColorTexture(1, 1, 1, 0.08)
local dropText = Window.CreateText(drop, "GameFontNormal", WIDTH - 20)
dropText:SetJustifyH("CENTER")
dropText:SetPoint("CENTER")
dropText:SetText("Drag an item here and Gearsetter will never equip it")
drop:SetScript("OnReceiveDrag", addFromCursor)
-- For players who pick an item up with one click and put it down with another.
drop:SetScript("OnClick", addFromCursor)

local empty = Window.CreateText(page.frame, "GameFontDisable", WIDTH)
empty:SetPoint("TOPLEFT", drop, "BOTTOMLEFT", 0, -12)
empty:SetText("Nothing here yet. You can also right-click a suggested item on the Gear tab.")

local list = Window.CreateList(page.frame, LIST_HEIGHT, ROW_HEIGHT, function(row, width)
    row.item = Window.CreateItem(row, width - REMOVE_WIDTH - 10)
    row.item:SetPoint("LEFT")
    row.remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.remove:SetSize(REMOVE_WIDTH, 20)
    row.remove:SetPoint("RIGHT")
    row.remove:SetText("Remove")
    row.remove:SetScript("OnClick", function()
        Blacklist.Remove(row.itemID)
        Window.Refresh()
    end)
end)
list:SetPoint("TOPLEFT", drop, "BOTTOMLEFT", 0, -10)

function page.refresh()
    local items = Blacklist.Items()
    list:Fill(items, function(row, item)
        row.itemID = item.itemID
        row.item:SetItem(item.itemID, item.link, item.link)
    end)
    empty:SetShown(#items == 0)
    return Window.TOP + 6 + DROP_HEIGHT + 10 + LIST_HEIGHT + Window.MARGIN
end
