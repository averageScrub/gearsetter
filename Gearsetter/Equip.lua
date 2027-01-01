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

-- How long to wait for the game to equip an item before giving up on it.
local TIMEOUT = 2

-- The item being equipped: bag, slot, target, link, worn and onDone, plus popup while the game is
-- asking about it.
local pending

local tooltip = CreateFrame("GameTooltip", "GearsetterBindTooltip", UIParent, "GameTooltipTemplate")

-- True if equipping the item would bind it, so the player may want to keep or sell it instead.
-- Warbound-until-equipped items report isBound = true, so isBound alone is not enough.
function Equip.WouldBind(bag, slot, info)
    return not info.isBound or C_Item.IsBoundToAccountUntilEquip(ItemLocation:CreateFromBagAndSlot(bag, slot))
end

local function finish(result)
    -- Forget the item first: ClearCursor makes the game call CancelPendingEquip again.
    local done = pending
    pending = nil
    tooltip:Hide()
    if result ~= "equipped" then
        -- The game leaves the item on the cursor. Put it back, unless the player has since picked
        -- up something else.
        local kind, _, held = GetCursorInfo()
        if kind == "item" and held == done.link then
            ClearCursor()
        end
    end
    done.onDone(result)
end

local function startTimeout()
    local waitingFor = pending
    C_Timer.After(TIMEOUT, function()
        if pending == waitingFor and not pending.popup then
            finish("failed")
        end
    end)
end

-- Starts equipping a bag item into an inventory slot, and returns false if it could not start.
-- Otherwise calls onDone later with "equipped", "cancelled" or "failed".
function Equip.FromBag(bag, slot, target, onDone)
    -- The game blocks addons from equipping anything in combat, and shows an error if they try.
    if InCombatLockdown() then
        ns.Print("Can't change gear in combat. Try again when the fight is over.")
        return false
    end
    if pending then
        return false
    end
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
        onDone = onDone,
    }
    startTimeout()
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
    local effect = event == "EQUIP_BIND_CONFIRM" and " will bind it to you."
        or " means you can no longer trade or refund it."
    local replaces = pending.worn and (" It replaces " .. pending.worn .. ".") or ""
    ns.Print("Equipping " .. pending.link .. effect .. replaces)
    -- Wait a frame, since the game may not have shown its popup yet.
    C_Timer.After(0, showTooltip)
end

hooksecurefunc("EquipPendingItem", function()
    if pending and pending.popup then
        pending.popup = nil
        tooltip:Hide()
        startTimeout()
    end
end)

-- The popup calls this on Cancel, on Escape, and again whenever it closes. After OK, the hook
-- above has already cleared pending.popup, so that last call does nothing here.
hooksecurefunc("CancelPendingEquip", function()
    if pending and pending.popup then
        finish("cancelled")
    end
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
        finish("equipped")
    end
end)
