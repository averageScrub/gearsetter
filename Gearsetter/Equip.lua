-- Equips bag items. The game asks before binding an item but does not say which one, so this
-- names it in chat and shows its tooltip under the popup. It never answers the popup itself.
-- The second half keeps the equipment set for the player's spec up to date.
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

-- Equipment sets. After an equip run, the set tied to the player's spec is saved again, so that
-- switching to it never brings back old gear.

local MAX_NAME = 16
local LAST_SLOT = 19
-- Left out of sets made here, so that switching sets never changes them.
local SHIRT, TABARD = 4, 19

local setEvents = CreateFrame("Frame")

-- What to do with this character's sets, by set name: "made" here, "allowed" or "refused".
local function setChoices()
    GearsetterDB.sets = GearsetterDB.sets or {}
    local guid = UnitGUID("player")
    GearsetterDB.sets[guid] = GearsetterDB.sets[guid] or {}
    return GearsetterDB.sets[guid]
end

-- Cuts a name down without splitting an accented letter.
local function shorten(name)
    local letters = {}
    for letter in name:gmatch("[^\128-\191][\128-\191]*") do
        if #letters < MAX_NAME then
            letters[#letters + 1] = letter
        end
    end
    return table.concat(letters)
end

local function weaponIcon()
    local itemID = GetInventoryItemID("player", INVSLOT_MAINHAND)
    return itemID and C_Item.GetItemIconByID(itemID)
end

-- Saves the set without these slots, then puts back any slots the player has marked in the
-- equipment manager.
local function withIgnoredSlots(ignored, save)
    local function mark(slots)
        C_EquipmentSet.ClearIgnoredSlotsForSave()
        for slot = 1, LAST_SLOT do
            if slots[slot] then
                C_EquipmentSet.IgnoreSlotForSave(slot)
            end
        end
    end
    local before = {}
    for slot = 1, LAST_SLOT do
        before[slot] = C_EquipmentSet.IsSlotIgnoredForSave(slot)
    end
    mark(ignored)
    save()
    mark(before)
end

local function updateSet(setID)
    local name, icon, _, upToDate = C_EquipmentSet.GetEquipmentSetInfo(setID)
    local ignored = C_EquipmentSet.GetIgnoredSlots(setID)
    if setChoices()[name] == "made" then
        icon = weaponIcon() or icon
        -- An empty shirt or tabard slot would take the player's off. Sets made by an early version
        -- have them.
        local items = C_EquipmentSet.GetItemIDs(setID)
        for _, slot in ipairs({ SHIRT, TABARD }) do
            ignored[slot] = ignored[slot] or not items[slot]
        end
    end
    withIgnoredSlots(ignored, function()
        C_EquipmentSet.SaveEquipmentSet(setID, icon)
    end)
    if not upToDate then
        ns.Print(("Updated your %s equipment set."):format(name))
    end
end

local function createSet(name, specIndex)
    if C_EquipmentSet.GetNumEquipmentSets() >= MAX_EQUIPMENT_SETS_PER_PLAYER then
        ns.Print("You have no room for another equipment set, so your gear was not saved to one.")
        return
    end
    local icon, setID = weaponIcon(), nil
    withIgnoredSlots({ [SHIRT] = true, [TABARD] = true }, function()
        C_EquipmentSet.CreateEquipmentSet(name, icon)
        setID = C_EquipmentSet.GetEquipmentSetID(name)
        if setID then
            -- A new set has ignored slots saved as empty, which would take those items off. Saving
            -- it again records them as ignored.
            C_EquipmentSet.SaveEquipmentSet(setID, icon)
        end
    end)
    if not setID then
        ns.Print("The game could not make an equipment set, so your gear was not saved to one.")
        return
    end
    setChoices()[name] = "made"
    C_EquipmentSet.AssignSpecToEquipmentSet(setID, specIndex)
    ns.Print(
        ("Made an equipment set called %s. It will be kept up to date whenever you equip with Gearsetter."):format(
            name
        )
    )
end

StaticPopupDialogs.GEARSETTER_UPDATE_SET = {
    text = "Keep your %s equipment set up to date with the gear Gearsetter equips?\n\n"
        .. "This replaces the items saved in it now.",
    button1 = YES,
    button2 = NO,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    OnAccept = function(_, data)
        setChoices()[data.name] = "allowed"
        -- The player may have changed spec, and so gear, before answering.
        if C_SpecializationInfo.GetSpecialization() == data.specIndex then
            C_EquipmentSet.AssignSpecToEquipmentSet(data.setID, data.specIndex)
            updateSet(data.setID)
        end
    end,
    -- Escape only puts the question off.
    OnCancel = function(_, data, reason)
        if reason == "clicked" then
            setChoices()[data.name] = "refused"
            ns.Print(("Your %s set will be left alone."):format(data.name))
        end
    end,
}

-- Saves what the player is wearing to the set for their spec, making one if there is none.
function Equip.SaveSet()
    if GearsetterDB.setsOff or not C_EquipmentSet.CanUseEquipmentSets() then
        return
    end
    -- A fight can start just after the last item goes on. Save once it is over.
    if InCombatLockdown() then
        setEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    local specIndex = C_SpecializationInfo.GetSpecialization()
    local ownName = shorten(GetSpecializationNameForSpecID((ns.PlayerSpec())))
    local setID = C_EquipmentSet.GetEquipmentSetForSpec(specIndex)
        or C_EquipmentSet.GetEquipmentSetID(ownName)
    if not setID then
        createSet(ownName, specIndex)
        return
    end
    local name, _, _, upToDate = C_EquipmentSet.GetEquipmentSetInfo(setID)
    local choice = setChoices()[name]
    if choice == "made" or choice == "allowed" then
        updateSet(setID)
    elseif not choice and not upToDate then
        local data = { setID = setID, name = name, specIndex = specIndex }
        StaticPopup_Show("GEARSETTER_UPDATE_SET", name, nil, data)
    end
end

-- Turning it back on also asks again about sets the player refused.
function Equip.ToggleSets()
    GearsetterDB.setsOff = not GearsetterDB.setsOff or nil
    if GearsetterDB.setsOff then
        ns.Print("Your equipment sets will be left alone.")
        return
    end
    local choices = setChoices()
    for name, choice in pairs(choices) do
        if choice == "refused" then
            choices[name] = nil
        end
    end
    ns.Print("Your spec's equipment set will be updated whenever you equip with Gearsetter.")
end

setEvents:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent(event)
        Equip.SaveSet()
    end
end)
