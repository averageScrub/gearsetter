-- Temporary in-game checks for the [test] items in docs/PLAN.md. Left out of releases.
-- Results go to GearsetterProbeDB, which the game writes to disk on /reload or logout.
local _, ns = ...

-- Armour and neck only: these swap one for one, unlike weapons, rings and trinkets.
local ARMOUR_SLOTS = {
    INVTYPE_HEAD = 1,
    INVTYPE_NECK = 2,
    INVTYPE_SHOULDER = 3,
    INVTYPE_CHEST = 5,
    INVTYPE_ROBE = 5,
    INVTYPE_WAIST = 6,
    INVTYPE_LEGS = 7,
    INVTYPE_FEET = 8,
    INVTYPE_WRIST = 9,
    INVTYPE_HAND = 10,
    INVTYPE_CLOAK = 15,
}
local OTHER_SLOTS = {
    INVTYPE_FINGER = 11,
    INVTYPE_TRINKET = 13,
    INVTYPE_WEAPON = 16,
    INVTYPE_2HWEAPON = 16,
    INVTYPE_WEAPONMAINHAND = 16,
    INVTYPE_RANGED = 16,
    INVTYPE_RANGEDRIGHT = 16,
    INVTYPE_WEAPONOFFHAND = 17,
    INVTYPE_HOLDABLE = 17,
    INVTYPE_SHIELD = 17,
}
local WAIT = 1.5

local run -- the record being filled in, or nil when no test is running

local function log(kind, data)
    if run then
        data = data or {}
        data.kind, data.time = kind, GetTime()
        run.entries[#run.entries + 1] = data
    end
end

local function start(name)
    if run then
        ns.Print("A test is already running. Wait a moment and try again.")
        return false
    end
    GearsetterProbeDB = GearsetterProbeDB or { runs = {} }
    run = { test = name, date = date("%Y-%m-%d %H:%M:%S"), combat = InCombatLockdown(), entries = {} }
    table.insert(GearsetterProbeDB.runs, run)
    return true
end

local function finish(text)
    run = nil
    ns.Print(text .. " Type /reload when you are done testing, so the results are saved.")
end

-- Records the results of a call, or its error, without stopping the test.
local function try(func, ...)
    local results = { pcall(func, ...) }
    if results[1] then
        return unpack(results, 2, table.maxn(results))
    end
    log("error", { message = tostring(results[2]) })
end

local events = CreateFrame("Frame")
for _, event in ipairs({
    "ADDON_ACTION_BLOCKED",
    "ADDON_ACTION_FORBIDDEN",
    "EQUIP_BIND_CONFIRM",
    "EQUIP_BIND_REFUNDABLE_CONFIRM",
    "EQUIP_BIND_TRADEABLE_CONFIRM",
    "PLAYER_EQUIPMENT_CHANGED",
    "UI_ERROR_MESSAGE",
}) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, first, second)
    -- The second value of a bind event is an item location table, which is not worth saving.
    log("event", { event = event, first = first, second = type(second) ~= "table" and second or nil })
end)

local function forEachBagItem(func)
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.hyperlink and C_Item.IsEquippableItem(info.hyperlink) then
                if func(bag, slot, info) then
                    return
                end
            end
        end
    end
end

local function describe(link)
    local base = ns.ItemLink.WithoutExtras(link)
    local _, _, _, equipLoc = C_Item.GetItemInfoInstant(link)
    local unique, category, count = try(C_Item.GetItemUniquenessByID, link)
    return {
        link = link:gsub("|", "||"),
        equipLoc = equipLoc,
        itemLevel = (try(C_Item.GetDetailedItemLevelInfo, link)),
        bindType = (select(14, try(C_Item.GetItemInfo, link))),
        setID = (select(16, try(C_Item.GetItemInfo, link))),
        unique = unique,
        uniqueCategory = category,
        uniqueCount = count,
        canUse = try(C_PlayerInfo.CanUseItem, (C_Item.GetItemInfoInstant(link))),
        stats = try(C_Item.GetItemStats, link),
        baseStats = base ~= link and try(C_Item.GetItemStats, base) or nil,
    }
end

local function scan()
    if not start("scan") then
        return
    end
    local specID, subTreeID = ns.PlayerSpec()
    local available, heroLevel = try(C_ClassTalents.GetHeroTalentSpecsForClassSpec)
    log("player", {
        build = table.concat({ GetBuildInfo() }, " ", 1, 2),
        level = UnitLevel("player"),
        class = select(2, UnitClass("player")),
        specID = specID,
        subTreeID = subTreeID,
        availableSubTreeIDs = available,
        heroLevel = heroLevel,
    })
    local count = 0
    for slot = 1, 17 do
        local link = GetInventoryItemLink("player", slot)
        if link then
            local item = describe(link)
            item.equippedSlot = slot
            log("item", item)
            count = count + 1
        end
    end
    forEachBagItem(function(bag, slot, info)
        local item = describe(info.hyperlink)
        item.bag, item.slot, item.isBound = bag, slot, info.isBound
        item.accountUntilEquip =
            try(C_Item.IsBoundToAccountUntilEquip, ItemLocation:CreateFromBagAndSlot(bag, slot))
        log("item", item)
        count = count + 1
    end)
    finish(("Recorded %d items."):format(count))
end

-- A soulbound bag item that can replace something already worn.
local function findSwap()
    local found
    forEachBagItem(function(bag, slot, info)
        local itemID, _, _, equipLoc = C_Item.GetItemInfoInstant(info.hyperlink)
        local target = ARMOUR_SLOTS[equipLoc]
        local worn = target and GetInventoryItemLink("player", target)
        local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
        if
            worn
            and worn ~= info.hyperlink
            and info.isBound
            and not info.isLocked
            and not C_Item.IsBoundToAccountUntilEquip(location)
            and C_PlayerInfo.CanUseItem(itemID)
        then
            found = { bag = bag, slot = slot, link = info.hyperlink, target = target, worn = worn }
            return true
        end
    end)
    return found
end

local function equipFromBag(bag, slot, target)
    ClearCursor()
    try(C_Container.PickupContainerItem, bag, slot)
    log("pickup", { onCursor = CursorHasItem() })
    if CursorHasItem() then
        try(EquipCursorItem, target)
    end
end

-- Equips a bag item by position, then puts the old one back by link from a timer.
-- The second half shows whether equipping works without a key press or click.
local function swap()
    local item = findSwap()
    if not item then
        ns.Print(
            "Needs a soulbound armour piece or neck in your bags that you can wear. Nothing was changed."
        )
        return
    end
    if not start("swap") then
        return
    end
    ns.Print(("Swapping %s for %s, then back."):format(item.worn, item.link))
    equipFromBag(item.bag, item.slot, item.target)
    C_Timer.After(WAIT, function()
        local worked = GetInventoryItemLink("player", item.target) == item.link
        log("equipped by position", { worked = worked, combat = InCombatLockdown() })
        ClearCursor()
        if not worked then
            finish("The swap did not happen, which is a useful result.")
            return
        end
        try(C_Item.EquipItemByName, item.worn, item.target)
        C_Timer.After(WAIT, function()
            local restored = GetInventoryItemLink("player", item.target) == item.worn
            log("equipped by link from timer", { worked = restored, combat = InCombatLockdown() })
            if restored then
                finish("Swapped and restored.")
            else
                finish("|cffff4444Could not put " .. item.worn .. " back on. Please equip it yourself.|r")
            end
        end)
    end)
end

-- Starts equipping an unbound item so the game asks for confirmation. Never confirms it.
local function bindOnEquip(text)
    local wanted = ns.ItemLink.Find(text)
    local item
    if wanted then
        forEachBagItem(function(bag, slot, info)
            if info.hyperlink == wanted and not info.isBound then
                item = { bag = bag, slot = slot }
                return true
            end
        end)
    end
    if not item then
        ns.Print("Type /gearsetter test boe, a space, then shift-click an unbound item in your bags.")
        ns.Print("Use one you do not mind binding, in case the game does not ask first.")
        return
    end
    local _, _, _, equipLoc = C_Item.GetItemInfoInstant(wanted)
    local target = ARMOUR_SLOTS[equipLoc] or OTHER_SLOTS[equipLoc]
    if not target then
        ns.Print("That item does not go in a gear slot.")
        return
    end
    if not start("boe") then
        return
    end
    log("target", { slot = target, equipLoc = equipLoc })
    equipFromBag(item.bag, item.slot, target)
    C_Timer.After(WAIT, function()
        log("after", {
            equipped = GetInventoryItemLink("player", target) == wanted,
            onCursor = CursorHasItem(),
            combat = InCombatLockdown(),
        })
        finish("If the game is asking about binding, choose Cancel.")
    end)
end

-- Shows lettered sample buttons at each candidate spot on the character panel.
local samples
local function buttons()
    if samples then
        samples:SetShown(not samples:IsShown())
        return
    end
    samples = CreateFrame("Frame", nil, PaperDollFrame)
    samples:SetAllPoints()
    samples:SetFrameLevel(PaperDollItemsFrame:GetFrameLevel() + 10)
    local spots = {
        { "A", "RIGHT", CharacterMainHandSlot, "LEFT", -12, 0 },
        { "B", "LEFT", CharacterSecondaryHandSlot, "RIGHT", 12, 0 },
        { "C", "TOP", CharacterFrame.Inset, "TOP", 0, -6 },
        { "D", "TOPRIGHT", CharacterFrame, "BOTTOMRIGHT", -8, -2 },
        { "E", "BOTTOM", CharacterFrame.InsetRight, "BOTTOM", 0, 6 },
    }
    for _, spot in ipairs(spots) do
        local button = CreateFrame("Button", nil, samples, "UIPanelButtonTemplate")
        button:SetSize(70, 22)
        button:SetText("Equip " .. spot[1])
        button:SetPoint(unpack(spot, 2, 6))
    end
    ns.Print("Open your character panel (C) and take a screenshot. Run this again to hide the buttons.")
end

function ns.Probe(message)
    local command, rest = message:match("^(%S*)%s*(.*)$")
    command = command:lower()
    if command == "scan" then
        scan()
    elseif command == "swap" then
        swap()
    elseif command == "boe" then
        bindOnEquip(rest)
    elseif command == "buttons" then
        buttons()
    else
        ns.Print("Tests: /gearsetter test scan, swap, boe [item] or buttons")
    end
end
