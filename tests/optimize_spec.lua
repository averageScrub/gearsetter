local load = require("tests.load")
local core = load("/Core/")
local Optimize, Weapons, Score = core.Optimize, core.Weapons, core.Score

local nextID
local function item(equipLoc, itemLevel, stats, extra)
    nextID = nextID + 1
    local result = { itemID = nextID, link = "item" .. nextID, equipLoc = equipLoc, itemLevel = itemLevel }
    result.stats = {
        ITEM_MOD_AGILITY_SHORT = stats.agi,
        ITEM_MOD_INTELLECT_SHORT = stats.int,
        ITEM_MOD_HASTE_RATING_SHORT = stats.haste,
        ITEM_MOD_MASTERY_RATING_SHORT = stats.mastery,
        ITEM_MOD_STAMINA_SHORT = stats.stam,
        ITEM_MOD_DAMAGE_PER_SECOND_SHORT = stats.dps,
    }
    for key, value in pairs(extra or {}) do
        result[key] = value
    end
    return result
end

local PRIORITY = {
    { stat = "Haste", next = ">" },
    { stat = "Critical Strike", next = ">=" },
    { stat = "Mastery", next = ">" },
    { stat = "Versatility" },
}

local function plan(items, options)
    local context = { specID = 269, primary = "Agility", maxLevel = true, bestInSlot = {}, trinketRank = {} }
    for key, value in pairs(options or {}) do
        context[key] = value
    end
    context.weights = Score.Weights(PRIORITY, context.primary)
    local result = Optimize.Plan(items, context)
    local bySlot = {}
    for _, change in ipairs(result.changes) do
        bySlot[change.slot] = change.item
    end
    return bySlot, result
end

before_each(function()
    nextID = 0
end)

describe("Score", function()
    it("steps down by rank, and by half as much for near ties", function()
        local weights = Score.Weights(PRIORITY, "Agility")
        assert.equal(1, weights.ITEM_MOD_AGILITY_SHORT)
        assert.near(0.6, weights.ITEM_MOD_HASTE_RATING_SHORT, 1e-9)
        assert.near(0.55, weights.ITEM_MOD_CRIT_RATING_SHORT, 1e-9)
        assert.near(0.525, weights.ITEM_MOD_MASTERY_RATING_SHORT, 1e-9)
        assert.near(0.475, weights.ITEM_MOD_VERSATILITY, 1e-9)
    end)

    it("keeps the first place of a stat that is listed twice", function()
        local weights = Score.Weights({
            { stat = "Haste", ["until"] = { value = 22, unit = "percent" }, next = ">" },
            { stat = "Mastery", next = ">" },
            { stat = "Haste" },
        }, "Intellect")
        assert.near(0.6, weights.ITEM_MOD_HASTE_RATING_SHORT, 1e-9)
    end)
end)

describe("single slots", function()
    it("takes the higher item level over better secondaries", function()
        local worn = item("INVTYPE_HEAD", 260, { agi = 80, haste = 120 }, { worn = 1 })
        local new = item("INVTYPE_HEAD", 290, { agi = 110, mastery = 140 })
        assert.equal(new, plan({ worn, new })[1])
    end)

    it("ignores a tiny gain", function()
        local worn = item("INVTYPE_HEAD", 260, { agi = 100, haste = 100 }, { worn = 1 })
        assert.is_nil(plan({ worn, item("INVTYPE_HEAD", 260, { agi = 101, haste = 100 }) })[1])
    end)

    it("fills an empty slot", function()
        local cloak = item("INVTYPE_CLOAK", 1, {})
        assert.equal(cloak, plan({ cloak })[15])
    end)

    it("prefers the class's own armour type unless the other is far better", function()
        local worn = item("INVTYPE_HEAD", 260, { agi = 100 }, { worn = 1 })
        assert.is_nil(plan({ worn, item("INVTYPE_HEAD", 275, { agi = 120 }, { offType = true }) })[1])
        local huge = item("INVTYPE_HEAD", 400, { agi = 300 }, { offType = true })
        assert.equal(huge, plan({ worn, huge })[1])
    end)
end)

describe("rings", function()
    it("lets better stats beat item level, since rings have no primary stat", function()
        local a = item("INVTYPE_FINGER", 280, { mastery = 200 }, { worn = 11 })
        local b = item("INVTYPE_FINGER", 280, { haste = 210 }, { worn = 12 })
        local new = item("INVTYPE_FINGER", 276, { haste = 200 })
        local slots, result = plan({ a, b, new })
        assert.equal(new, slots[11])
        assert.is_nil(slots[12])
        assert.equal("stats", result.changes[1].reason)
    end)

    it("never pairs two of the same unique ring, and replaces the worn copy", function()
        local a = item("INVTYPE_FINGER", 260, { haste = 100 }, { worn = 11, unique = true })
        local b = item("INVTYPE_FINGER", 260, { haste = 90 }, { worn = 12, unique = true })
        local better = item("INVTYPE_FINGER", 290, { haste = 150 }, { unique = true, itemID = b.itemID })
        local slots = plan({ a, b, better })
        assert.is_nil(slots[11])
        assert.equal(better, slots[12])
        local other = item("INVTYPE_FINGER", 290, { haste = 150 }, { unique = true })
        slots = plan({ a, b, other, better })
        assert.equal(better, slots[12])
        assert.equal(other, slots[11])
        better.itemID = a.itemID
        slots = plan({ a, b, other, better })
        assert.equal(better, slots[11])
        assert.equal(other, slots[12])
    end)
end)

describe("limits and sets", function()
    it("respects a limit across slots and drops the least valuable item", function()
        local limit = { key = 512, count = 1 }
        local head = item("INVTYPE_HEAD", 290, { agi = 150 }, { limit = limit })
        local plainHead = item("INVTYPE_HEAD", 280, { agi = 140 })
        local legs = item("INVTYPE_LEGS", 290, { agi = 150 }, { limit = limit })
        local plainLegs = item("INVTYPE_LEGS", 280, { agi = 100 })
        local slots = plan({ head, plainHead, legs, plainLegs })
        assert.equal(plainHead, slots[1])
        assert.equal(legs, slots[7])
    end)

    local function tier(level, agi, extra)
        local items = {}
        for loc, slot in pairs({ INVTYPE_HEAD = 1, INVTYPE_LEGS = 7, INVTYPE_CHEST = 5, INVTYPE_HAND = 10 }) do
            items[#items + 1] = item(loc, level, { agi = agi }, { worn = slot, setID = 9 })
        end
        items[#items + 1] = extra
        return items
    end

    it("keeps an active bonus over a small upgrade", function()
        local _, result = plan(tier(276, 100, item("INVTYPE_HEAD", 280, { agi = 110 })))
        assert.equal(0, #result.changes)
    end)

    it("ends a bonus for a big upgrade, and says so", function()
        local slots, result = plan(tier(276, 100, item("INVTYPE_HEAD", 330, { agi = 200 })))
        assert.is_not_nil(slots[1])
        assert.same({ 9 }, result.brokenSets)
    end)

    -- Wears this many pieces of a set, with a non-set item this much higher in each of those slots.
    local function upgrades(pieces, lead)
        local slots =
            { { "INVTYPE_HEAD", 1 }, { "INVTYPE_CHEST", 5 }, { "INVTYPE_LEGS", 7 }, { "INVTYPE_HAND", 10 } }
        local items = {}
        for i = 1, pieces do
            local loc, slot = slots[i][1], slots[i][2]
            local better = 1.0072 ^ lead
            items[#items + 1] = item(loc, 270, { agi = 100, haste = 150 }, { worn = slot, setID = 9 })
            items[#items + 1] = item(loc, 270 + lead, { agi = 100 * better, haste = 150 * better })
        end
        return #select(2, plan(items)).changes
    end

    it("trades a 2-piece bonus for about 15 item levels on both slots", function()
        assert.equal(0, upgrades(2, 10))
        assert.equal(2, upgrades(2, 20))
    end)

    it("trades a 4-piece bonus for about 20 item levels on all four slots", function()
        assert.equal(0, upgrades(4, 15))
        assert.equal(4, upgrades(4, 25))
    end)

    it("says when a weaker item was picked to keep a bonus", function()
        -- From a real Windwalker: the chest was part of the set, and its upgrade is not.
        local items = {
            item("INVTYPE_HEAD", 250, { agi = 90, haste = 60 }, { worn = 1, setID = 9 }),
            item("INVTYPE_CHEST", 250, { agi = 90, haste = 60 }, { worn = 5, setID = 9 }),
            item("INVTYPE_SHOULDER", 256, { agi = 68, mastery = 90 }, { worn = 3 }),
            item("INVTYPE_LEGS", 305, { agi = 144, haste = 170 }, { worn = 7 }),
            item("INVTYPE_CHEST", 311, { agi = 152, mastery = 126 }),
            item("INVTYPE_SHOULDER", 237, { agi = 57, mastery = 80 }, { setID = 9 }),
        }
        local _, result = plan(items)
        assert.equal(2, #result.changes)
        assert.equal("keepsSet", result.changes[1].reason)
        assert.is_nil(result.changes[2].reason)
        assert.same({}, result.brokenSets)
        -- Without the set, the higher item level wins.
        items[6].setID = nil
        assert.equal(1, #select(2, plan(items)).changes)
    end)

    it("completes the current tier set, but not some other set", function()
        local items = {
            item("INVTYPE_HEAD", 280, { agi = 100 }, { worn = 1 }),
            item("INVTYPE_LEGS", 280, { agi = 100 }, { worn = 7 }),
            item("INVTYPE_HEAD", 280, { agi = 99 }, { setID = 9, itemID = 5000 }),
            item("INVTYPE_LEGS", 280, { agi = 99 }, { setID = 9 }),
        }
        assert.equal(0, #select(2, plan(items)).changes)
        local _, result = plan(items, { bestInSlot = { [5000] = true } })
        assert.equal(2, #result.changes)
        assert.equal("addsSet", result.changes[1].reason)
    end)
end)

describe("weapons", function()
    local STAFF, SWORD, DAGGER = { subclassID = 10 }, { subclassID = 7 }, { subclassID = 15 }

    it("knows every spec in the guide data, and accepts each guide's own setup", function()
        local count = 0
        for specID in pairs(load("/Data/").specs) do
            count = count + 1
            assert.is_table(Weapons.SETUPS[specID])
        end
        assert.equal(40, count)
    end)

    it("swaps two weapons of the wrong primary stat for lower level ones of the right one", function()
        local main = item("INVTYPE_WEAPON", 189, { agi = 24, haste = 41 }, { worn = 16, subclassID = 7 })
        local off = item("INVTYPE_WEAPON", 180, { agi = 22, haste = 39 }, { worn = 17, subclassID = 7 })
        local a = item("INVTYPE_WEAPON", 139, { int = 89, haste = 28 }, SWORD)
        local b = item("INVTYPE_WEAPON", 133, { int = 84, haste = 28 }, DAGGER)
        local slots = plan({ main, off, a, b }, { specID = 1480, primary = "Intellect" })
        assert.equal(a, slots[16])
        assert.equal(b, slots[17])
    end)

    it("does not leave a good pair for an equal two-hander", function()
        local main = item(
            "INVTYPE_WEAPON",
            276,
            { agi = 55, haste = 77, dps = 62 },
            { worn = 16, subclassID = 7 }
        )
        local off = item(
            "INVTYPE_WEAPON",
            276,
            { agi = 55, haste = 77, dps = 62 },
            { worn = 17, subclassID = 7 }
        )
        local staff = item("INVTYPE_2HWEAPON", 276, { agi = 110, haste = 154, dps = 82.6 }, STAFF)
        assert.is_nil(plan({ main, off, staff })[16])
    end)

    it("gives a tank a shield even over a much better two-hander", function()
        local big = item("INVTYPE_2HWEAPON", 300, { agi = 200, dps = 100 }, { worn = 16, subclassID = 8 })
        local sword = item("INVTYPE_WEAPON", 250, { agi = 40, dps = 50 }, SWORD)
        local shield = item("INVTYPE_SHIELD", 250, { agi = 40 }, { subclassID = 6 })
        local slots = plan({ big, sword, shield }, { specID = 73 })
        assert.equal(sword, slots[16])
        assert.equal(shield, slots[17])
    end)

    it("uses an unsuitable weapon when there is nothing else", function()
        local sword = item("INVTYPE_WEAPON", 250, { agi = 40, dps = 50 }, SWORD)
        assert.equal(sword, plan({ sword }, { specID = 71 })[16])
    end)

    it("wants daggers for Assassination", function()
        local sword = item("INVTYPE_WEAPON", 290, { agi = 90, dps = 80 }, { worn = 16, subclassID = 7 })
        local a = item("INVTYPE_WEAPON", 250, { agi = 40, dps = 50 }, DAGGER)
        local b = item("INVTYPE_WEAPON", 250, { agi = 40, dps = 50 }, DAGGER)
        local slots = plan({ sword, a, b }, { specID = 259 })
        assert.is_not_nil(slots[16])
        assert.is_not_nil(slots[17])
    end)

    it("lets only Fury hold two two-handers, and never a staff", function()
        local function two(subclass)
            return item("INVTYPE_2HWEAPON", 280, {}, { subclassID = subclass })
        end
        assert.is_true(Weapons.CanPair(72, two(1), two(6)))
        assert.is_false(Weapons.CanPair(72, two(1), two(10)))
        assert.is_false(Weapons.CanPair(71, two(1), two(8)))
    end)

    it("never picks a fishing pole", function()
        assert.is_nil(plan({ item("INVTYPE_2HWEAPON", 300, { agi = 99 }, { subclassID = 20 }) })[16])
    end)
end)

describe("trinkets", function()
    local function pair(level)
        return item("INVTYPE_TRINKET", level, { agi = 50 }, { worn = 13 }),
            item("INVTYPE_TRINKET", level, { agi = 50 }, { worn = 14 })
    end

    it("are left alone at max level without a large lead", function()
        local a, b = pair(260)
        local new = item("INVTYPE_TRINKET", 275, { agi = 60 })
        assert.equal(0, #select(2, plan({ a, b, new })).changes)
        assert.equal(new, plan({ a, b, new }, { maxLevel = false })[13])
    end)

    it("replace the lowest one when the lead is large", function()
        local a, b = pair(260)
        b.itemLevel = 250
        local new = item("INVTYPE_TRINKET", 290, { agi = 80 })
        local slots = plan({ a, b, new })
        assert.is_nil(slots[13])
        assert.equal(new, slots[14])
    end)

    it("never replace a guide trinket with an unlisted or lower one", function()
        local a, b = pair(250)
        local new = item("INVTYPE_TRINKET", 300, { agi = 90 })
        local ranks = { [a.itemID] = 1, [b.itemID] = 2 }
        assert.equal(0, #select(2, plan({ a, b, new }, { trinketRank = ranks })).changes)
        ranks[new.itemID] = 2
        assert.equal(new, plan({ a, b, new }, { trinketRank = ranks })[14])
    end)

    it("suggest a better ranked one instead of swapping it in", function()
        local a, b = pair(260)
        local new = item("INVTYPE_TRINKET", 262, { agi = 51 })
        local _, result = plan({ a, b, new }, { trinketRank = { [new.itemID] = 1 } })
        assert.equal(0, #result.changes)
        assert.equal(new, result.suggestions[1].item)
    end)

    it("made only of stamina are for tanks", function()
        local a, b = pair(200)
        local new = item("INVTYPE_TRINKET", 290, { stam = 500 })
        assert.equal(0, #select(2, plan({ a, b, new })).changes)
        assert.equal(new, plan({ a, b, new }, { tank = true })[13])
    end)
end)
