-- Reads worn and carried gear into the plain tables that Core/Optimize.lua works on.
local _, ns = ...

local Gear = {}
ns.Gear = Gear

local BAGS = 4 -- the last normal bag; 0 is the backpack
local LAST_SLOT, SHIRT = 17, 4
local ARMOUR_LOCS = {
    INVTYPE_HEAD = true,
    INVTYPE_SHOULDER = true,
    INVTYPE_CHEST = true,
    INVTYPE_ROBE = true,
    INVTYPE_WAIST = true,
    INVTYPE_LEGS = true,
    INVTYPE_FEET = true,
    INVTYPE_WRIST = true,
    INVTYPE_HAND = true,
}

-- Returns nil if the game has not loaded the item's details yet.
local function read(link, location)
    local itemID, _, _, equipLoc, _, _, subclassID = C_Item.GetItemInfoInstant(link)
    local name, _, _, _, minLevel = C_Item.GetItemInfo(link)
    if not name then
        return nil
    end
    local setID = select(16, C_Item.GetItemInfo(link))
    local unique, _, limitCount, limitID = C_Item.GetItemUniquenessByID(link)
    return {
        link = link,
        itemID = itemID,
        itemLevel = C_Item.GetDetailedItemLevelInfo(link) or 0,
        minLevel = minLevel or 0,
        equipLoc = equipLoc,
        subclassID = subclassID,
        stats = C_Item.GetItemStats(link) or {},
        setID = setID,
        unique = unique,
        limit = limitID and { key = limitID, count = limitCount or 1 } or nil,
        offType = ARMOUR_LOCS[equipLoc] and not IsItemPreferredArmorType(location),
    }
end

-- Some trinkets are made for certain specs. The game returns nothing, or an empty list, for others.
local function suitsSpec(item, specID)
    local specs = item.equipLoc == "INVTYPE_TRINKET" and C_Item.GetItemSpecInfo(item.link)
    return not specs or #specs == 0 or tContains(specs, specID)
end

-- Everything worn, plus everything in the bags this character could wear now.
-- The second result is false if some items had not loaded and were left out.
function Gear.Collect(specID)
    local items, complete = {}, true
    for slot = 1, LAST_SLOT do
        local link = slot ~= SHIRT and GetInventoryItemLink("player", slot)
        if link then
            local item = read(link, ItemLocation:CreateFromEquipmentSlot(slot))
            if item then
                item.worn = slot
                items[#items + 1] = item
            else
                complete = false
            end
        end
    end
    local level = UnitLevel("player")
    for bag = 0, BAGS do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and not info.isLocked and C_Item.IsEquippableItem(info.hyperlink) then
                local item = read(info.hyperlink, ItemLocation:CreateFromBagAndSlot(bag, slot))
                if not item then
                    complete = false
                elseif
                    item.minLevel <= level
                    and C_PlayerInfo.CanUseItem(item.itemID)
                    and suitsSpec(item, specID)
                then
                    item.bag, item.bagSlot = bag, slot
                    item.binds = ns.Equip.WouldBind(bag, slot, info)
                    items[#items + 1] = item
                end
            end
        end
    end
    return items, complete
end
