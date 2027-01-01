-- Runs the whole addon against a small fake of the WoW API. This catches load errors and mistakes
-- in the equip run. It says nothing about how the real client behaves.
local load = require("tests.load")

local AGI = "ITEM_MOD_AGILITY_SHORT"

describe("addon", function()
    local game, printed, real, ns

    local function output()
        return table.concat(printed, "\n")
    end

    local function count(text)
        return select(2, output():gsub(text, ""))
    end

    local function fire(...)
        for _, handler in ipairs(game.handlers) do
            handler({ UnregisterEvent = function() end }, ...)
        end
    end

    -- name -> what the game knows about the item. Links are just names.
    local function define(name, equipLoc, level, agility, extra)
        game.items[name] = { equipLoc = equipLoc, level = level, stats = { [AGI] = agility }, bound = true }
        for key, value in pairs(extra or {}) do
            game.items[name][key] = value
        end
        game.nextID = game.nextID + 1
        game.items[name].id = game.nextID
        return name
    end

    local function swapIn()
        local from, target = game.cursor.from, game.pending
        game.worn[target], game.bag[from] = game.bag[from], game.worn[target]
        game.items[game.worn[target]].bound = true
        game.cursor = nil
        fire("PLAYER_EQUIPMENT_CHANGED", target)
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
            swapIn()
        end
    end

    local function runTimers()
        local limit = 500
        while #game.timers > 0 and limit > 0 do
            limit = limit - 1
            table.sort(game.timers, function(a, b)
                return a.at < b.at
            end)
            local timer = table.remove(game.timers, 1)
            game.now = math.max(game.now, timer.at)
            timer.func()
        end
        assert(limit > 0, "timers never finished")
    end

    local function fakes()
        local function info(link)
            return game.items[link]
        end
        -- Remembers text, scripts and visibility. Every other method does nothing.
        local function frame(kind, name)
            local self, scripts = { shown = true }, {}
            game.frames[#game.frames + 1] = self
            if name then
                game.frames[name] = self
            end
            self.SetScript = function(_, script, handler)
                scripts[script] = handler
                self.receivesDrag = self.receivesDrag or script == "OnReceiveDrag"
                if script == "OnEvent" then
                    table.insert(game.handlers, handler)
                end
            end
            self.Run = function(_, script, ...)
                scripts[script](self, ...)
            end
            self.SetPoint = function(_, ...)
                self.x, self.point = select(2, ...), { ... }
            end
            self.GetFrameLevel = function()
                return 1
            end
            self.SetText = function(_, text)
                self.text = text
            end
            self.OverrideText = self.SetText
            self.SetupMenu = function(_, build)
                self.build = build
            end
            self.GetStringHeight = function()
                return 60
            end
            self.SetEnabled = function(_, enabled)
                self.enabled = enabled
            end
            self.IsShown = function()
                return self.shown
            end
            self.SetShown = function(_, shown)
                self.shown = shown
            end
            self.Show = function()
                self.shown = true
            end
            self.Hide = function()
                self.shown = false
                if kind == "GameTooltip" then
                    game.tooltip = nil
                end
            end
            self.SetHyperlink = function(_, link)
                game.tooltip = link
            end
            self.CreateFontString = function()
                return frame()
            end
            self.CreateTexture = self.CreateFontString
            for _, method in ipairs({ "Normal", "Pushed", "Disabled", "Highlight" }) do
                self["Get" .. method .. "Texture"] = self.CreateFontString
            end
            if kind == "ScrollFrame" then
                self.ScrollBar = frame()
            end
            if kind == "Frame" then
                self.TitleContainer = { TitleText = frame() }
            end
            return setmetatable(self, {
                __index = function(_, key)
                    -- Methods start with a capital. Fields the addon sets itself do not.
                    return type(key) == "string" and key:find("^%u") and function() end or nil
                end,
            })
        end
        local result = {
            print = function(text)
                printed[#printed + 1] = text
            end,
            strtrim = function(text)
                return text:match("^%s*(.-)%s*$")
            end,
            tContains = function(list, value)
                for _, entry in ipairs(list) do
                    if entry == value then
                        return true
                    end
                end
                return false
            end,
            SlashCmdList = {},
            CreateFrame = frame,
            UIParent = {},
            YES = "Yes",
            NO = "No",
            INVSLOT_MAINHAND = 16,
            MAX_EQUIPMENT_SETS_PER_PLAYER = 10,
            UnitGUID = function()
                return "Player-1"
            end,
            GetInventoryItemID = function(_, slot)
                return game.worn[slot] and info(game.worn[slot]).id
            end,
            StaticPopupDialogs = {},
            StaticPopup_Show = function(which, name, _, data)
                game.question = { dialog = StaticPopupDialogs[which], name = name, data = data }
            end,
            C_EquipmentSet = {
                CanUseEquipmentSets = function()
                    return true
                end,
                GetNumEquipmentSets = function()
                    return #game.sets
                end,
                GetEquipmentSetForSpec = function(spec)
                    for setID, set in ipairs(game.sets) do
                        if set.spec == spec then
                            return setID
                        end
                    end
                end,
                GetEquipmentSetID = function(name)
                    for setID, set in ipairs(game.sets) do
                        if set.name == name and not set.making then
                            return setID
                        end
                    end
                end,
                GetEquipmentSetInfo = function(setID)
                    local set = game.sets[setID]
                    local same = true
                    for slot = 1, 19 do
                        same = same and (set.ignored[slot] or set.items[slot] == game.worn[slot])
                    end
                    return set.name, set.icon, setID, same
                end,
                GetIgnoredSlots = function(setID)
                    return game.sets[setID].ignored
                end,
                IsSlotIgnoredForSave = function(slot)
                    return game.ignored[slot] or false
                end,
                ClearIgnoredSlotsForSave = function()
                    game.ignored = {}
                end,
                IgnoreSlotForSave = function(slot)
                    game.ignored[slot] = true
                end,
                AssignSpecToEquipmentSet = function(setID, spec)
                    game.sets[setID].spec = spec
                end,
                -- The game saves and makes sets a moment later, with what is worn and ignored by then.
                SaveEquipmentSet = function(setID, icon)
                    table.insert(game.timers, {
                        at = game.now + 0.1,
                        func = function()
                            local set = game.sets[setID]
                            set.making = nil
                            set.icon, set.items, set.ignored = icon, {}, {}
                            for slot = 1, 19 do
                                set.ignored[slot] = game.ignored[slot]
                                set.items[slot] = not game.ignored[slot] and game.worn[slot] or nil
                            end
                            fire("EQUIPMENT_SETS_CHANGED")
                        end,
                    })
                end,
                CreateEquipmentSet = function(name, icon)
                    table.insert(
                        game.sets,
                        { name = name, icon = icon, items = {}, ignored = {}, making = true }
                    )
                    C_EquipmentSet.SaveEquipmentSet(#game.sets, icon)
                end,
            },
            Minimap = {
                GetWidth = function()
                    return 190
                end,
                GetCenter = function()
                    return 100, 100
                end,
                GetEffectiveScale = function()
                    return 2
                end,
            },
            GetCursorPosition = function()
                return unpack(game.mouse)
            end,
            PanelTemplates_SetNumTabs = function() end,
            PanelTemplates_SetTab = function() end,
            GetSpecializationNameForSpecID = function(specID)
                return "Spec" .. specID
            end,
            LOCALIZED_CLASS_NAMES_MALE = setmetatable({}, {
                __index = function(_, class)
                    return class
                end,
            }),
            PaperDollFrame = {},
            PaperDollItemsFrame = frame(),
            CharacterSecondaryHandSlot = {},
            GameTooltip = frame("GameTooltip"),
            UISpecialFrames = {},
            HandleModifiedItemClick = function(link)
                game.linked = link
            end,
            LE_UNIT_STAT_STRENGTH = 1,
            LE_UNIT_STAT_AGILITY = 2,
            InCombatLockdown = function()
                return game.combat
            end,
            UnitLevel = function()
                return 90
            end,
            GameRulesUtil = {
                IsPlayerAtEffectiveMaxLevel = function()
                    return true
                end,
            },
            IsItemPreferredArmorType = function()
                return true
            end,
            GetInventoryItemLink = function(_, slot)
                return game.worn[slot]
            end,
            CursorHasItem = function()
                return game.cursor ~= nil
            end,
            -- Dropping an item the game is asking about cancels its pending equip again.
            ClearCursor = function()
                if game.cursor then
                    game.cursor = nil
                    CancelPendingEquip(0)
                end
            end,
            GetCursorInfo = function()
                if game.cursor then
                    return "item", 1, game.cursor.link
                end
            end,
            EquipCursorItem = function(target)
                assert(not game.combat, "blocked by the game")
                local item = info(game.cursor.link)
                game.pending = target
                if item.stuck then
                    return
                elseif item.bound and not item.warbound then
                    swapIn()
                else
                    game.popup = true
                    local location = ItemLocation:CreateFromBagAndSlot(0, game.cursor.from)
                    fire("EQUIP_BIND_CONFIRM", 0, location)
                end
            end,
            EquipPendingItem = function() end,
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
            ItemLocation = {
                CreateFromBagAndSlot = function(_, bag, slot)
                    return {
                        link = game.bag[slot],
                        GetBagAndSlot = function()
                            return bag, slot
                        end,
                    }
                end,
                CreateFromEquipmentSlot = function(_, slot)
                    return { link = game.worn[slot] }
                end,
            },
            C_Timer = {
                After = function(delay, func)
                    table.insert(game.timers, { at = game.now + delay, func = func })
                end,
            },
            C_SpecializationInfo = {
                GetSpecialization = function()
                    return 1
                end,
                GetSpecializationInfo = function()
                    return game.specID, nil, nil, nil, nil, 2
                end,
            },
            C_ClassTalents = {
                GetActiveHeroTalentSpec = function()
                    return game.heroTree
                end,
            },
            C_Container = {
                GetContainerNumSlots = function(bag)
                    return bag == 0 and 10 or 0
                end,
                GetContainerItemInfo = function(_, slot)
                    local link = game.bag[slot]
                    return link and { hyperlink = link, isBound = info(link).bound, isLocked = false }
                end,
                PickupContainerItem = function(_, slot)
                    game.cursor = { link = game.bag[slot], from = slot }
                end,
            },
            C_PlayerInfo = {
                CanUseItem = function(itemID)
                    return itemID ~= game.unusable
                end,
            },
            C_Item = {
                IsEquippableItem = function(link)
                    return info(link).equipLoc ~= ""
                end,
                IsBoundToAccountUntilEquip = function(location)
                    return info(location.link).warbound or false
                end,
                GetItemInfoInstant = function(link)
                    return info(link).id, "", "", info(link).equipLoc, 0, 4, 2
                end,
                GetItemInfo = function(link)
                    if not info(link) or info(link).loading then
                        return nil
                    end
                    return link, link, 4, 1, info(link).minLevel or 1
                end,
                GetItemCount = function(itemID)
                    return itemID == game.owned and 1 or 0
                end,
                GetItemUniquenessByID = function()
                    return false
                end,
                GetDetailedItemLevelInfo = function(link)
                    return info(link).level
                end,
                GetItemStats = function(link)
                    return info(link).stats
                end,
                GetItemSpecInfo = function(link)
                    return info(link).specs
                end,
                GetItemIconByID = function(itemID)
                    return itemID
                end,
                GetItemSetInfo = function()
                    return "Test Set"
                end,
            },
        }
        for name, text in pairs({
            HEADSLOT = "Head",
            NECKSLOT = "Neck",
            SHOULDERSLOT = "Shoulders",
            CHESTSLOT = "Chest",
            WAISTSLOT = "Waist",
            LEGSSLOT = "Legs",
            FEETSLOT = "Feet",
            WRISTSLOT = "Wrist",
            HANDSSLOT = "Hands",
            FINGER0SLOT = "Finger",
            FINGER1SLOT = "Finger",
            TRINKET0SLOT = "Trinket",
            TRINKET1SLOT = "Trinket",
            BACKSLOT = "Back",
            MAINHANDSLOT = "Main Hand",
            SECONDARYHANDSLOT = "Off Hand",
        }) do
            result[name] = text
        end
        return result
    end

    before_each(function()
        game =
            { timers = {}, handlers = {}, frames = {}, items = {}, worn = {}, bag = {}, nextID = 0, now = 0 }
        game.combat, game.specID, game.heroTree = false, 269, 65
        game.sets, game.ignored = {}, {}
        printed, real = {}, {}
        for name, value in pairs(fakes()) do
            real[name] = rawget(_G, name) or false
            rawset(_G, name, value)
        end
        rawset(_G, "GearsetterDB", nil)
        ns = load()
        fire("ADDON_LOADED", "Gearsetter")
    end)

    after_each(function()
        for name, value in pairs(real) do
            rawset(_G, name, value or nil)
        end
    end)

    local function slash(text)
        SlashCmdList.GEARSETTER(text)
    end

    it("shows the guide for the current spec with its credit", function()
        slash("")
        assert.matches("windwalker monk, Shado-Pan", output(), 1, true)
        assert.matches("on Icy Veins: https://www.icy-veins.com/", output(), 1, true)
    end)

    it("explains itself when there is no spec yet", function()
        game.specID = 1450
        slash("equip")
        assert.matches("Choose a specialization first", output(), 1, true)
        slash("equip")
        assert.equal(2, count("Choose a specialization first"))
    end)

    it("equips every upgrade, from the button or the command", function()
        game.worn[1], game.worn[7] =
            define("OldHelm", "INVTYPE_HEAD", 200, 50), define("OldLegs", "INVTYPE_LEGS", 200, 50)
        game.bag[1], game.bag[2] =
            define("NewHelm", "INVTYPE_HEAD", 250, 80), define("NewLegs", "INVTYPE_LEGS", 250, 80)
        game.bag[3] = define("WorseHelm", "INVTYPE_HEAD", 100, 10)
        game.frames.GearsetterEquipButton:Run("OnClick", "LeftButton")
        runTimers()
        assert.equal("NewHelm", game.worn[1])
        assert.equal("NewLegs", game.worn[7])
        assert.equal("OldHelm", game.bag[1])
        assert.matches("Head: NewHelm (250) replaces OldHelm (200)", output(), 1, true)
        assert.matches("Changed 2 items", output(), 1, true)
        slash("equip")
        runTimers()
        assert.matches("already wearing the best", output(), 1, true)
    end)

    describe("gear page", function()
        -- The rows showing now, as { slot, new link, old link, note }.
        local function shownRows()
            local found = {}
            for _, row in ipairs(game.frames) do
                if rawget(row, "slot") and row.shown then
                    local old = row.old.shown and row.old.link or nil
                    found[#found + 1] = { row.slot.text, row.new.link, old, row.note.text }
                end
            end
            return found
        end

        local function window()
            return game.frames.GearsetterFrame
        end

        local function equipButton()
            for _, button in ipairs(game.frames) do
                if rawget(button, "text") == "Equip" and button ~= game.frames.GearsetterEquipButton then
                    return button
                end
            end
        end

        before_each(function()
            game.worn[1] = define("Old", "INVTYPE_HEAD", 200, 50)
            game.bag[1] = define("New", "INVTYPE_HEAD", 250, 80)
            game.bag[2] = define("Boe", "INVTYPE_LEGS", 250, 80, { bound = false })
        end)

        it("starts hidden, and opens and closes from the command or a right-click", function()
            assert.is_false(window().shown)
            slash("plan")
            assert.is_true(window().shown)
            game.frames.GearsetterEquipButton:Run("OnClick", "RightButton")
            assert.is_false(window().shown)
        end)

        it("lists each change without making it", function()
            slash("plan")
            assert.same({ { "Legs", "Boe", nil, "Asks to bind" }, { "Head", "New", "Old", "" } }, {
                shownRows()[2],
                shownRows()[1],
            })
            assert.equal("Old", game.worn[1])
            assert.is_true(equipButton().enabled)
        end)

        it("puts the worn item on the left, and leaves it blank for an empty slot", function()
            slash("plan")
            for _, row in ipairs(game.frames) do
                if rawget(row, "slot") then
                    assert.is_true(row.old.x < row.new.x)
                    assert.equal(row.slot.text == "Head", row.old.shown)
                    assert.is_true(row.new.shown)
                end
            end
        end)

        it("shows an item's tooltip on mouseover", function()
            slash("plan")
            for _, row in ipairs(game.frames) do
                if rawget(row, "slot") and row.slot.text == "Head" then
                    row.old:Run("OnEnter")
                    assert.equal("Old", game.tooltip)
                    row.old:Run("OnLeave")
                    assert.is_nil(game.tooltip)
                    row.new:Run("OnEnter")
                    assert.equal("New", game.tooltip)
                end
            end
        end)

        it("updates while open, and asks again about a declined bind", function()
            slash("plan")
            equipButton():Run("OnClick")
            runTimers()
            assert.equal("New", game.worn[1])
            answer(false)
            runTimers()
            assert.same({ { "Legs", "Boe", nil, "Asks to bind" } }, shownRows())
            slash("equip")
            runTimers()
            assert.is_false(game.popup)
            equipButton():Run("OnClick")
            runTimers()
            answer(true)
            runTimers()
            assert.same({}, shownRows())
            assert.is_false(equipButton().enabled)
        end)

        it("explains why there is no plan", function()
            game.specID = 1450
            slash("plan")
            assert.same({}, shownRows())
            assert.is_false(equipButton().enabled)
        end)
    end)

    describe("stats page", function()
        -- The frames the page shows, found by what they say or hold.
        local function withText(text)
            for _, frame in ipairs(game.frames) do
                if rawget(frame, "text") == text then
                    return frame
                end
            end
        end

        local function rows()
            local found = {}
            for _, frame in ipairs(game.frames) do
                if rawget(frame, "stat") then
                    found[#found + 1] = frame
                end
            end
            return found
        end

        local function order()
            local stats = {}
            for i, row in ipairs(rows()) do
                stats[i] = row.stat.text:match("^%d%. (%a)")
            end
            return table.concat(stats)
        end

        -- Every choice in the spec and list menus, as name -> function that picks it.
        local function choices()
            local found = {}
            local root = {}
            root.CreateButton = function()
                return root
            end
            root.CreateRadio = function(_, name, _, pick, data)
                found[name] = function()
                    pick(data)
                end
            end
            for _, frame in ipairs(game.frames) do
                if rawget(frame, "build") then
                    frame.build(frame, root)
                end
            end
            return found
        end

        it("opens on the player's spec, and closes again", function()
            slash("stats")
            assert.is_true(game.frames.GearsetterFrame.shown)
            assert.is_truthy(withText("Spec269 MONK"))
            assert.equal("HCMV", order())
            slash("stats")
            assert.is_false(game.frames.GearsetterFrame.shown)
        end)

        it("switches from one tab to the other instead of closing", function()
            slash("plan")
            slash("stats")
            assert.is_true(game.frames.GearsetterFrame.shown)
            assert.is_true(ns.StatsPage.frame.shown)
            assert.is_false(ns.GearPage.frame.shown)
        end)

        it("offers all 40 specs, and goes back to the player's own when reopened", function()
            slash("stats")
            local specs = 0
            for name in pairs(choices()) do
                specs = specs + (name:find("^Spec") and 1 or 0)
            end
            assert.equal(40, specs)
            choices().Spec268()
            assert.equal("CVMH", order())
            game.frames.GearsetterFrame:Run("OnHide")
            slash("stats")
            slash("stats")
            assert.equal("HCMV", order())
        end)

        it("reorders stats, which changes what gets equipped, and can be reset", function()
            local haste, versatility = "ITEM_MOD_HASTE_RATING_SHORT", "ITEM_MOD_VERSATILITY"
            game.worn[2] = define("HasteNeck", "INVTYPE_NECK", 250, nil, { stats = { [haste] = 100 } })
            game.bag[1] = define("VersNeck", "INVTYPE_NECK", 250, nil, { stats = { [versatility] = 100 } })
            slash("stats")
            assert.is_false(withText("Reset to guide").enabled)
            for i = 4, 2, -1 do
                rows()[i].up:Run("OnClick")
            end
            assert.equal("VHCM", order())
            slash("")
            assert.matches(
                "Versatility > Haste > Critical Strike > Mastery (your own order)",
                output(),
                1,
                true
            )
            slash("equip")
            runTimers()
            assert.equal("VersNeck", game.worn[2])

            withText("Reset to guide"):Run("OnClick")
            assert.equal("HCMV", order())
            slash("equip")
            runTimers()
            assert.equal("HasteNeck", game.worn[2])
        end)

        it("names the player's hero tree and shows ties", function()
            slash("stats")
            local function says(text)
                for _, frame in ipairs(game.frames) do
                    local own = rawget(frame, "text")
                    if own and own:find(text, 1, true) then
                        return true
                    end
                end
                return false
            end
            assert.is_true(says("Your hero tree: |cffffd100Shado-Pan|r. This guide uses the same stats"))
            choices().Spec258()
            assert.is_false(says("Your hero tree"))
            assert.equal(">= Mastery (about equal)", rows()[1].remark.text)
            choices().Spec250()
            assert.is_true(says("separate stats for each hero tree"))
        end)

        it("uses another list only when told to", function()
            game.specID, game.heroTree = 268, nil
            slash("stats")
            choices().Damage()
            assert.equal("CMVH", order())
            local use = withText("Use this list")
            assert.is_true(use.shown)
            assert.is_nil(GearsetterDB.priorities[268].list)
            use:Run("OnClick")
            assert.is_false(use.shown)
            assert.equal("damage", GearsetterDB.priorities[268].list)
            choices().Defensive()
            use:Run("OnClick")
            assert.is_nil(GearsetterDB.priorities[268].list)
        end)

        it("follows a change of spec while open, even after choosing a list", function()
            game.specID = 268
            slash("stats")
            choices().Damage()
            game.specID = 269
            fire("PLAYER_SPECIALIZATION_CHANGED")
            runTimers()
            assert.equal("HCMV", order())
        end)

        it("still opens, and offers specs, without a guide for this character", function()
            game.specID = 1450
            slash("stats")
            assert.is_truthy(withText("Choose a spec"))
            choices().Spec269()
            assert.equal("HCMV", order())
        end)
    end)

    describe("equipment sets", function()
        local function equip()
            slash("equip")
            runTimers()
        end

        local function own(extra)
            local set =
                { name = "Mine", icon = 7, spec = 1, items = { [1] = "Gone" }, ignored = { [2] = true } }
            for key, value in pairs(extra or {}) do
                set[key] = value
            end
            game.sets[#game.sets + 1] = set
            return set
        end

        before_each(function()
            game.bag[1] = define("Helm", "INVTYPE_HEAD", 250, 80)
            game.worn[16] = define("Staff", "INVTYPE_2HWEAPON", 250, 80)
            game.worn[4] = define("Shirt", "INVTYPE_BODY", 1)
        end)

        it("makes a set for the spec with the weapon's icon, without the shirt", function()
            equip()
            assert.equal(1, #game.sets)
            local set = game.sets[1]
            assert.equal("Spec269", set.name)
            assert.equal(1, set.spec)
            assert.equal(game.items.Staff.id, set.icon)
            assert.same({ [1] = "Helm", [16] = "Staff" }, set.items)
            assert.same({}, game.ignored)
        end)

        it("updates its own set after later upgrades without asking", function()
            equip()
            game.bag[1] = define("Better", "INVTYPE_HEAD", 280, 120)
            game.bag[2] = define("NewStaff", "INVTYPE_2HWEAPON", 280, 120)
            equip()
            assert.equal(1, #game.sets)
            assert.same({ [1] = "Better", [16] = "NewStaff" }, game.sets[1].items)
            assert.equal(game.items.NewStaff.id, game.sets[1].icon)
            assert.is_nil(game.question)
            assert.equal(1, count("Updated your Spec269 equipment set"))
            equip()
            assert.equal(1, count("Updated your Spec269 equipment set"))
        end)

        it("asks once before changing a set the player made, and keeps its icon and ignored slots", function()
            local set = own()
            game.ignored = { [5] = true } -- marked by the player in the equipment manager
            equip()
            assert.same({ [1] = "Gone" }, set.items)
            assert.equal("Mine", game.question.name)
            game.question.dialog.OnAccept(nil, game.question.data)
            runTimers()
            assert.equal("Helm", set.items[1])
            assert.equal(7, set.icon)
            assert.same({ [2] = true }, set.ignored)
            assert.same({ [5] = true }, game.ignored)
            game.question = nil
            game.bag[1] = define("Better", "INVTYPE_HEAD", 280, 120)
            equip()
            assert.is_nil(game.question)
            assert.equal("Better", set.items[1])
        end)

        it("puts the player's marked slots back when two saves overlap", function()
            game.ignored = { [5] = true }
            slash("equip")
            while #game.sets == 0 or game.sets[1].making do
                table.sort(game.timers, function(a, b)
                    return a.at < b.at
                end)
                local timer = table.remove(game.timers, 1)
                game.now = timer.at
                timer.func()
            end
            ns.Equip.SaveSet()
            runTimers()
            assert.is_true(game.sets[1].ignored[4])
            assert.is_nil(game.sets[1].ignored[5])
            assert.same({ [5] = true }, game.ignored)
        end)

        it("leaves a refused set alone until sets are turned off and on", function()
            local set = own()
            equip()
            game.question.dialog.OnCancel(nil, game.question.data, "clicked")
            game.question = nil
            equip()
            assert.is_nil(game.question)
            assert.same({ [1] = "Gone" }, set.items)
            slash("sets")
            slash("sets")
            equip()
            assert.is_table(game.question)
        end)

        it("does not save another spec's gear when the question is answered late", function()
            local set = own({ spec = 2, name = "Spec269" })
            equip()
            game.question.data.specIndex = 2 -- the player is in spec 1 by now
            game.question.dialog.OnAccept(nil, game.question.data)
            runTimers()
            assert.same({ [1] = "Gone" }, set.items)
        end)

        it("waits for a fight to end if it starts right after the last item", function()
            slash("equip")
            game.combat = true
            runTimers()
            assert.equal("Helm", game.worn[1])
            assert.same({}, game.sets)
            game.combat = false
            fire("PLAYER_REGEN_ENABLED")
            runTimers()
            assert.equal("Helm", game.sets[1].items[1])
        end)

        it("saves nothing when turned off, when stopped by combat, or when there is no room", function()
            slash("sets")
            equip()
            slash("sets")
            game.bag[1] = define("Better", "INVTYPE_HEAD", 280, 120)
            game.bag[2] = define("Legs", "INVTYPE_LEGS", 280, 120)
            slash("equip")
            game.combat = true
            runTimers()
            assert.same({}, game.sets)
            game.combat = false
            for i = 1, 10 do
                own({ name = "Set" .. i, spec = 5 })
            end
            equip()
            assert.equal(10, #game.sets)
            assert.matches("no room for another equipment set", output(), 1, true)
        end)
    end)

    describe("best in slot and credits pages", function()
        local function shownRows(field)
            local found = {}
            for _, row in ipairs(game.frames) do
                if rawget(row, field) and row.shown then
                    found[#found + 1] = row
                end
            end
            return found
        end

        local function pick(name)
            local root = {}
            root.CreateButton = function()
                return root
            end
            root.CreateRadio = function(_, text, _, choose, data)
                if text == name then
                    choose(data)
                end
            end
            for _, frame in ipairs(game.frames) do
                if rawget(frame, "build") then
                    frame.build(frame, root)
                end
            end
        end

        it("opens every list of every spec", function()
            slash("bis")
            for specID, spec in pairs(ns.specs) do
                pick("Spec" .. specID)
                assert.equal(#spec.bis[1].items, #shownRows("mark"))
                assert.equal(spec.bis[1].items[1].name, shownRows("mark")[1].item.text.text)
            end
        end)

        it("ticks items the player has, and links the guide's version of an item", function()
            local first = ns.specs[269].bis[1].items[1]
            game.owned = first.id
            slash("bis")
            local rows = shownRows("mark")
            assert.is_true(rows[1].mark.shown)
            assert.is_false(rows[2].mark.shown)
            local bonuses = ":" .. #first.bonusIDs .. ":" .. table.concat(first.bonusIDs, ":")
            assert.equal("item:" .. first.id .. ":0:0:0:0:0:0:0:90:269:0:0" .. bonuses, rows[1].item.link)
        end)

        it("shows trinket tiers, and the list for the player's own hero tree", function()
            slash("bis")
            pick("Trinket tiers")
            assert.matches("Tier", shownRows("mark")[1].label.text)
            slash("bis")
            game.frames.GearsetterFrame:Run("OnHide")
            game.specID = 256
            for _, tree in ipairs(ns.specs[256].heroTrees) do
                game.heroTree = tree.subTreeID
                slash("bis")
                local found = false
                for _, frame in ipairs(game.frames) do
                    found = found or rawget(frame, "text") == tree.name .. ": Overall"
                end
                assert.is_true(found)
                slash("bis")
            end
        end)

        it("keeps the chosen spec when changing tabs", function()
            slash("stats")
            pick("Spec268")
            slash("bis")
            assert.equal(ns.specs[268].bis[1].items[1].name, shownRows("mark")[1].item.text.text)
        end)

        it("credits all 40 specs, and puts a guide's link in the box", function()
            slash("credits")
            local rows, box = shownRows("writers"), nil
            assert.equal(40, #rows)
            for _, frame in ipairs(game.frames) do
                if rawget(frame, "text") == "https://www.icy-veins.com/wow/" then
                    box = frame
                end
            end
            for _, row in ipairs(rows) do
                assert.is_true(#row.writers.text > 0)
                row.gear:Run("OnClick")
                assert.matches("^https://www%.icy%-veins%.com/wow/.+gear", box.text)
            end
            local link = box.text
            box.text = "typed over"
            box:Run("OnTextChanged", true)
            assert.equal(link, box.text)
        end)
    end)

    describe("blacklist", function()
        local function listed()
            local found = {}
            for _, row in ipairs(game.frames) do
                if rawget(row, "remove") and row.shown then
                    found[#found + 1] = row
                end
            end
            return found
        end

        local function dropZone()
            for _, frame in ipairs(game.frames) do
                if frame.receivesDrag then
                    return frame
                end
            end
        end

        local function drag(slot)
            game.cursor = { link = game.bag[slot], from = slot }
            dropZone():Run("OnReceiveDrag")
        end

        before_each(function()
            game.worn[1] = define("Old", "INVTYPE_HEAD", 200, 50)
            game.bag[1] = define("Best", "INVTYPE_HEAD", 250, 80)
            game.bag[2] = define("Second", "INVTYPE_HEAD", 230, 70)
        end)

        it("takes a dragged item, puts it back in the bag, and never equips it", function()
            slash("blacklist")
            drag(1)
            assert.is_nil(game.cursor)
            assert.equal("Best", game.bag[1])
            assert.equal(1, #listed())
            slash("equip")
            runTimers()
            assert.equal("Second", game.worn[1])
        end)

        it("equips the item again once it is removed from the list", function()
            slash("blacklist")
            drag(1)
            listed()[1].remove:Run("OnClick")
            assert.same({}, listed())
            slash("equip")
            runTimers()
            assert.equal("Best", game.worn[1])
        end)

        it("takes an item by right-click on the gear page, and suggests the next best", function()
            slash("plan")
            local row
            for _, frame in ipairs(game.frames) do
                row = row or rawget(frame, "slot") and frame
            end
            row.old:Run("OnClick", "RightButton")
            assert.same({}, ns.Blacklist.Items())
            row.new:Run("OnClick", "RightButton")
            assert.equal("Best", ns.Blacklist.Items()[1].link)
            assert.equal("Second", row.new.link)
        end)

        it("leaves a listed item alone while it is worn", function()
            ns.Blacklist.Add("Old")
            game.bag = { define("Worse", "INVTYPE_HEAD", 100, 10) }
            slash("equip")
            runTimers()
            assert.equal("Old", game.worn[1])
        end)

        it("refuses things that cannot be worn, and ignores an empty cursor", function()
            slash("blacklist")
            dropZone():Run("OnReceiveDrag")
            game.bag[3] = define("Potion", "", 1)
            drag(3)
            assert.same({}, listed())
            assert.matches("not something you can wear", output(), 1, true)
        end)
    end)

    describe("minimap button", function()
        local button

        before_each(function()
            fire("PLAYER_LOGIN")
            button = game.frames.GearsetterMinimapButton
        end)

        it("opens the last page looked at, and closes it", function()
            slash("stats")
            slash("stats")
            button:Run("OnClick", "LeftButton")
            assert.is_true(ns.StatsPage.frame.shown)
            button:Run("OnClick", "LeftButton")
            assert.is_false(game.frames.GearsetterFrame.shown)
        end)

        it("equips on a right-click, also from the game's addon menu", function()
            game.bag[1] = define("Helm", "INVTYPE_HEAD", 250, 80)
            button:Run("OnClick", "RightButton")
            runTimers()
            assert.equal("Helm", game.worn[1])
            Gearsetter_OnAddonCompartmentClick("Gearsetter", "RightButton")
            assert.matches("already wearing the best", output(), 1, true)
        end)

        it("follows the mouse around the edge while dragged", function()
            button:Run("OnDragStart")
            game.mouse = { 200, 400 } -- straight above the minimap's centre, at twice its scale
            button:Run("OnUpdate")
            button:Run("OnDragStop")
            assert.is_true(math.abs(button.point[4]) < 0.001)
            assert.is_true(math.abs(button.point[5] - 100) < 0.001)
        end)

        it("stays hidden after being turned off", function()
            assert.is_true(button.shown)
            slash("minimap")
            assert.is_false(button.shown)
            fire("PLAYER_LOGIN")
            assert.is_false(button.shown)
            slash("minimap")
            assert.is_true(button.shown)
        end)
    end)

    it("refuses in combat without touching anything", function()
        game.bag[1], game.combat = define("New", "INVTYPE_HEAD", 250, 80), true
        slash("equip")
        runTimers()
        assert.is_nil(game.cursor)
        assert.matches("Can't change gear in combat", output(), 1, true)
        game.combat = false
        slash("equip")
        runTimers()
        assert.equal("New", game.worn[1])
    end)

    it("stops if combat starts part way through", function()
        game.bag[1], game.bag[2] =
            define("Helm", "INVTYPE_HEAD", 250, 80), define("Legs", "INVTYPE_LEGS", 250, 80)
        slash("equip")
        game.combat = true
        runTimers()
        assert.equal("Helm", game.worn[1])
        assert.is_nil(game.worn[7])
    end)

    describe("with an item that would bind", function()
        before_each(function()
            game.worn[1] = define("Old", "INVTYPE_HEAD", 200, 50)
            game.bag[1] = define("Bound", "INVTYPE_HEAD", 230, 70)
            game.bag[2] = define("Boe", "INVTYPE_HEAD", 260, 90, { bound = false })
            slash("equip")
            runTimers()
        end)

        it("wears the best bound item first, then asks, naming the item", function()
            assert.equal("Bound", game.worn[1])
            assert.is_true(game.popup)
            assert.matches("Equipping Boe will bind it to you. It replaces Bound.", output(), 1, true)
            assert.equal("Boe", game.tooltip)
        end)

        it("does not start again while the game is asking", function()
            slash("equip")
            assert.matches("answer that first", output(), 1, true)
        end)

        it("puts it back on cancel and does not ask again", function()
            answer(false)
            runTimers()
            assert.is_nil(game.cursor)
            assert.is_nil(game.tooltip)
            assert.equal("Bound", game.worn[1])
            assert.equal(1, count("Kept Boe"))
            slash("equip")
            runTimers()
            assert.is_false(game.popup)
            assert.matches("already wearing the best", output(), 1, true)
        end)

        it("leaves the cursor alone on cancel if the player holds something else", function()
            game.cursor = { link = "Old", from = 1 }
            answer(false)
            assert.equal("Old", game.cursor.link)
        end)

        it("equips it when the player agrees", function()
            answer(true)
            runTimers()
            assert.equal("Boe", game.worn[1])
            assert.is_nil(game.tooltip)
            assert.equal(0, count("Kept Boe"))
            assert.matches("Changed 2 items", output(), 1, true)
        end)
    end)

    it("asks about warbound until equipped items even though they look bound", function()
        game.bag[1] = define("Warbound", "INVTYPE_HEAD", 250, 80, { warbound = true })
        game.bag[2] = define("Bound", "INVTYPE_HEAD", 230, 70)
        slash("equip")
        runTimers()
        assert.is_true(game.popup)
        assert.equal("Bound", game.worn[1])
    end)

    it("gives up on an item the game will not equip, and carries on", function()
        game.bag[1] = define("Stuck", "INVTYPE_HEAD", 250, 80, { stuck = true })
        game.bag[2] = define("Legs", "INVTYPE_LEGS", 250, 80)
        slash("equip")
        runTimers()
        assert.equal("Legs", game.worn[7])
        assert.is_nil(game.cursor)
        assert.equal(1, count("would not equip Stuck"))
    end)

    it("skips items the character cannot use, and trinkets made for other specs", function()
        game.bag[1] = define("TooHigh", "INVTYPE_HEAD", 250, 80, { minLevel = 91 })
        game.bag[2] = define("Plate", "INVTYPE_LEGS", 250, 80)
        game.unusable = game.items.Plate.id
        game.bag[3] = define("TankTrinket", "INVTYPE_TRINKET", 250, 80, { specs = { 268 } })
        game.bag[4] = define("MyTrinket", "INVTYPE_TRINKET", 250, 80, { specs = { 268, 269 } })
        slash("equip")
        runTimers()
        assert.same({ [13] = "MyTrinket" }, game.worn)
    end)

    it("waits for item details instead of guessing", function()
        game.bag[1] = define("New", "INVTYPE_HEAD", 250, 80, { loading = true })
        slash("equip")
        runTimers()
        assert.is_nil(game.worn[1])
        assert.matches("still loading", output(), 1, true)
        game.items.New.loading = nil
        slash("equip")
        runTimers()
        assert.equal("New", game.worn[1])
    end)
end)
