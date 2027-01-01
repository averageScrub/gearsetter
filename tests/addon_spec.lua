-- Runs the whole addon against a small fake of the WoW API. This catches load errors and the
-- probe's own logic. It says nothing about how the real client behaves.
local load = require("tests.load")

local NEW = "|cnIQ4:|Hitem:100::::::::90:265:::::::::|h[New Helm]|h|r"
local OLD = "|cnIQ3:|Hitem:200:7:8:::::::90:265:::::::::|h[Old Helm]|h|r"

describe("addon", function()
    local game, printed, real

    local function output()
        return table.concat(printed, "\n")
    end

    local function fire(...)
        for _, handler in ipairs(game.handlers) do
            handler({ UnregisterEvent = function() end }, ...)
        end
    end

    -- What Blizzard's popup does for each button. Closing always cancels the pending equip.
    local function answer(accept)
        if accept then
            EquipPendingItem(0)
        else
            CancelPendingEquip(0)
        end
        game.popup = false
        CancelPendingEquip(0)
        if accept then
            fire("PLAYER_EQUIPMENT_CHANGED", 1)
        end
    end

    local function runTimers()
        while #game.timers > 0 do
            table.remove(game.timers, 1)()
        end
    end

    local function fakes()
        local function frame()
            return setmetatable({
                SetScript = function(_, _, handler)
                    table.insert(game.handlers, handler)
                end,
                GetBagAndSlot = function()
                    return 0, 1
                end,
                SetHyperlink = function(_, link)
                    game.tooltip = link
                end,
                Hide = function()
                    game.tooltip = nil
                end,
            }, {
                __index = function()
                    return function() end
                end,
            })
        end
        return {
            print = function(text)
                printed[#printed + 1] = text
            end,
            date = os.date,
            GetTime = os.clock,
            SlashCmdList = {},
            CreateFrame = frame,
            InCombatLockdown = function()
                return game.combat
            end,
            GetBuildInfo = function()
                return "12.1.7", "71586", "", 120107
            end,
            UnitLevel = function()
                return 90
            end,
            UnitClass = function()
                return "Warlock", "WARLOCK"
            end,
            GetInventoryItemLink = function(_, slot)
                return slot == 1 and game.worn or nil
            end,
            CursorHasItem = function()
                return game.cursor ~= nil
            end,
            ClearCursor = function()
                game.cursor = nil
            end,
            EquipCursorItem = function()
                if game.combat then
                    error("blocked by the game")
                elseif game.bound and not game.warbound then
                    game.worn, game.bag, game.cursor = game.cursor, game.worn, nil
                    fire("PLAYER_EQUIPMENT_CHANGED", 1)
                else
                    game.popup = true
                    fire("EQUIP_BIND_CONFIRM", 0, ItemLocation:CreateFromBagAndSlot(0, 1))
                end
            end,
            GetCursorInfo = function()
                if game.cursor then
                    return "item", 100, game.cursor
                end
            end,
            EquipPendingItem = function()
                game.worn, game.bag, game.cursor = game.cursor, game.worn, nil
            end,
            CancelPendingEquip = function() end,
            StaticPopup_Visible = function(which)
                if game.popup and which == "EQUIP_BIND" then
                    return "StaticPopup1", {}
                end
            end,
            hooksecurefunc = function(name, hook)
                local original = _G[name]
                rawset(_G, name, function(...)
                    original(...)
                    hook(...)
                end)
            end,
            UIParent = {},
            ItemLocation = { CreateFromBagAndSlot = frame },
            C_Timer = {
                After = function(_, func)
                    table.insert(game.timers, func)
                end,
            },
            C_SpecializationInfo = {
                GetSpecialization = function()
                    return 1
                end,
                GetSpecializationInfo = function()
                    return game.specID
                end,
            },
            C_ClassTalents = {
                GetActiveHeroTalentSpec = function()
                    return 58
                end,
                GetHeroTalentSpecsForClassSpec = function()
                    return { 57, 58 }, 71
                end,
            },
            C_Container = {
                GetContainerNumSlots = function(bag)
                    return bag == 0 and 1 or 0
                end,
                GetContainerItemInfo = function()
                    return { hyperlink = game.bag, isBound = game.bound, isLocked = false }
                end,
                PickupContainerItem = function()
                    game.cursor = game.bag
                end,
            },
            C_PlayerInfo = {
                CanUseItem = function()
                    return true
                end,
            },
            C_Item = {
                IsEquippableItem = function()
                    return true
                end,
                IsBoundToAccountUntilEquip = function()
                    return game.warbound
                end,
                GetItemInfoInstant = function(link)
                    return tonumber(link:match("item:(%d+)")), "", "", "INVTYPE_HEAD"
                end,
                GetItemUniquenessByID = function()
                    error("not available")
                end,
                GetDetailedItemLevelInfo = function()
                    return 700
                end,
                GetItemInfo = function() end,
                GetItemStats = function()
                    return { ITEM_MOD_HASTE_RATING_SHORT = 5 }
                end,
                EquipItemByName = function(link)
                    game.bag, game.worn = game.worn, link
                end,
            },
        }
    end

    before_each(function()
        game = { timers = {}, handlers = {}, worn = OLD, bag = NEW, bound = true, warbound = false }
        game.combat, game.specID = false, 265
        printed, real = {}, {}
        for name, value in pairs(fakes()) do
            real[name] = rawget(_G, name) or false
            rawset(_G, name, value)
        end
        load()
    end)

    after_each(function()
        for name, value in pairs(real) do
            rawset(_G, name, value or nil)
        end
        rawset(_G, "GearsetterProbeDB", nil)
    end)

    local function slash(text)
        SlashCmdList.GEARSETTER(text)
    end

    it("shows the guide for the current spec with its credit", function()
        slash("")
        assert.matches("affliction warlock, Hellcaller", output(), 1, true)
        assert.matches("Motoko on Icy Veins: https://www.icy-veins.com/", output(), 1, true)
    end)

    it("explains itself when there is no spec yet", function()
        game.specID = 1454
        slash("")
        assert.matches("Choose a specialization first", output(), 1, true)
    end)

    it("scan records every item and survives a failing call", function()
        slash("test scan")
        assert.matches("Recorded 2 items", output(), 1, true)
        local items, errors = 0, 0
        for _, entry in ipairs(GearsetterProbeDB.runs[1].entries) do
            items = items + (entry.kind == "item" and 1 or 0)
            errors = errors + (entry.kind == "error" and 1 or 0)
        end
        assert.equal(2, items)
        assert.equal(2, errors)
    end)

    it("swap equips the new item and puts the old one back", function()
        slash("test swap")
        assert.equal(NEW, game.worn)
        runTimers()
        assert.equal(OLD, game.worn)
        assert.matches("Swapped and restored", output(), 1, true)
    end)

    it("refuses to equip in combat without calling the blocked function", function()
        game.combat = true
        slash("test swap")
        runTimers()
        assert.equal(OLD, game.worn)
        assert.is_nil(game.cursor)
        assert.matches("Can't change gear in combat", output(), 1, true)
        for _, entry in ipairs(GearsetterProbeDB.runs[1].entries) do
            assert.not_equal("error", entry.kind)
        end
    end)

    it("swap never touches an unbound item", function()
        game.bound = false
        slash("test swap")
        assert.equal(0, #game.timers)
        assert.is_nil(game.cursor)
        assert.matches("Nothing was changed", output(), 1, true)
    end)

    it("swap treats a warbound until equipped item as unbound", function()
        game.warbound = true
        slash("test swap")
        assert.equal(0, #game.timers)
        assert.matches("Nothing was changed", output(), 1, true)
    end)

    it("names the item that would bind, in chat and in a tooltip", function()
        game.bound = false
        slash("test boe " .. NEW)
        runTimers()
        assert.matches("Equipping " .. NEW .. " will bind it to you. It replaces " .. OLD, output(), 1, true)
        assert.equal(NEW, game.tooltip)
    end)

    it("puts the item back when the player cancels the bind", function()
        game.bound = false
        slash("test boe " .. NEW)
        runTimers()
        answer(false)
        assert.is_nil(game.cursor)
        assert.is_nil(game.tooltip)
        assert.equal(OLD, game.worn)
        assert.equal(NEW, game.bag)
        local _, count = output():gsub("Cancelled", "")
        assert.equal(1, count)
    end)

    it("leaves the cursor alone on cancel if the player is holding something else", function()
        game.bound = false
        slash("test boe " .. NEW)
        game.cursor = OLD
        answer(false)
        assert.equal(OLD, game.cursor)
    end)

    it("equips the item when the player accepts the bind", function()
        game.bound = false
        slash("test boe " .. NEW)
        runTimers()
        answer(true)
        assert.equal(NEW, game.worn)
        assert.is_nil(game.tooltip)
        assert.matches("Equipped " .. NEW, output(), 1, true)
        assert.is_nil(output():find("Cancelled", 1, true))
    end)

    it("boe only acts on an unbound item the player linked", function()
        slash("test boe")
        slash("test boe " .. NEW)
        assert.is_nil(game.cursor)
        game.bound = false
        slash("test boe " .. NEW)
        assert.equal(NEW, game.cursor)
        runTimers()
        assert.equal(OLD, game.worn)
    end)
end)
