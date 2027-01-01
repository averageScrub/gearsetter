-- Items the player never wants equipped. Saved for the whole account, by item ID, so every
-- version of an item counts. Gear that is already worn is left alone.
local _, ns = ...

local Blacklist = {}
ns.Blacklist = Blacklist

local function saved()
    GearsetterDB.blacklist = GearsetterDB.blacklist or {}
    return GearsetterDB.blacklist
end

function Blacklist.Has(itemID)
    return saved()[itemID] ~= nil
end

function Blacklist.Add(link)
    if not C_Item.IsEquippableItem(link) then
        ns.Print(link .. " is not something you can wear, so Gearsetter ignores it anyway.")
        return
    end
    -- The link is kept to show the item's name and tooltip.
    saved()[C_Item.GetItemInfoInstant(link)] = link
    ns.Print(link .. " will never be equipped. To undo this, open /gearsetter blacklist.")
end

function Blacklist.Remove(itemID)
    saved()[itemID] = nil
end

-- { itemID, link } for each item, by name.
function Blacklist.Items()
    local items = {}
    for itemID, link in pairs(saved()) do
        items[#items + 1] = { itemID = itemID, link = link, name = link:match("%[(.-)%]") or link }
    end
    table.sort(items, function(a, b)
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.itemID < b.itemID
    end)
    return items
end
