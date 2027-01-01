-- Equips bag items. The game asks before binding an item but does not say which one, so this
-- names it in chat and shows its tooltip under the popup. It never answers the popup itself.
local _, ns = ...

local Equip = {}
ns.Equip = Equip

local POPUPS = {
    EQUIP_BIND_CONFIRM = "EQUIP_BIND",
    EQUIP_BIND_REFUNDABLE_CONFIRM = "EQUIP_BIND_REFUNDABLE",
    EQUIP_BIND_TRADEABLE_CONFIRM = "EQUIP_BIND_TRADEABLE",
}

-- The item being equipped: bag, slot, target, link and worn, plus popup while the game is asking.
local pending

local tooltip = CreateFrame("GameTooltip", "GearsetterBindTooltip", UIParent, "GameTooltipTemplate")

-- True if equipping the item would bind it, so the player may want to keep or sell it instead.
-- Warbound-until-equipped items report isBound = true, so isBound alone is not enough.
function Equip.WouldBind(bag, slot, info)
    return not info.isBound or C_Item.IsBoundToAccountUntilEquip(ItemLocation:CreateFromBagAndSlot(bag, slot))
end

-- Starts equipping a bag item into an inventory slot. Returns false if it could not start.
function Equip.FromBag(bag, slot, target)
    -- The game blocks addons from equipping anything in combat, and shows an error if they try.
    if InCombatLockdown() then
        ns.Print("Can't change gear in combat. Try again when the fight is over.")
        return false
    end
    if pending and pending.popup and StaticPopup_Visible(pending.popup) then
        ns.Print("Answer the question about " .. pending.link .. " first.")
        return false
    end
    pending = nil
    ClearCursor()
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info then
        return false
    end
    C_Container.PickupContainerItem(bag, slot)
    if not CursorHasItem() then
        return false
    end
    pending = {
        bag = bag,
        slot = slot,
        target = target,
        link = info.hyperlink,
        worn = GetInventoryItemLink("player", target),
    }
    EquipCursorItem(target)
    return true
end

local function showTooltip()
    local _, popup = StaticPopup_Visible(pending and pending.popup or "")
    if popup then
        tooltip:SetOwner(UIParent, "ANCHOR_NONE")
        tooltip:SetPoint("TOP", popup, "BOTTOM", 0, -4)
        tooltip:SetHyperlink(pending.link)
        if pending.worn then
            tooltip:AddLine("Replaces " .. pending.worn)
        end
        tooltip:Show()
    end
end

local function onBindQuestion(event, location)
    local bag, slot = location:GetBagAndSlot()
    if not pending or (bag and (bag ~= pending.bag or slot ~= pending.slot)) then
        return
    end
    pending.popup = POPUPS[event]
    local replaces = pending.worn and (" It replaces " .. pending.worn .. ".") or ""
    ns.Print("Equipping " .. pending.link .. " will bind it to you." .. replaces)
    -- Wait a frame, since the game may not have shown its popup yet.
    C_Timer.After(0, showTooltip)
end

hooksecurefunc("EquipPendingItem", function()
    if pending and pending.popup then
        pending.popup = nil
        tooltip:Hide()
    end
end)

-- The popup calls this on Cancel, on Escape, and again whenever it closes. After OK, the hook
-- above has already cleared pending.popup, so that last call does nothing here.
hooksecurefunc("CancelPendingEquip", function()
    if not pending or not pending.popup then
        return
    end
    local link = pending.link
    pending = nil
    tooltip:Hide()
    -- The game leaves the item on the cursor. Put it back, unless the player now holds another.
    local kind, _, held = GetCursorInfo()
    if kind == "item" and held == link then
        ClearCursor()
    end
    ns.Print("Cancelled. " .. link .. " is still in your bags.")
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
for event in pairs(POPUPS) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, first, second)
    if POPUPS[event] then
        onBindQuestion(event, second)
    elseif pending and not pending.popup and first == pending.target then
        ns.Print("Equipped " .. pending.link .. ".")
        pending = nil
    end
end)
