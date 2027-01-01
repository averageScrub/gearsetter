local load = require("tests.load")

describe("Priorities", function()
    local ns = load("/Core/")
    local Priorities = ns.Priorities
    local one, two, mythic, spec, saved

    before_each(function()
        one = {
            heroTree = "One",
            default = true,
            priority = {
                { stat = "Item Level", next = ">" },
                { stat = "Haste", ["until"] = { value = 22, unit = "percent" }, next = ">=" },
                { stat = "Mastery", next = ">" },
                { stat = "Haste", next = ">" },
                { stat = "Critical Strike", next = ">" },
                { stat = "Versatility" },
            },
        }
        two = { heroTree = "Two", default = true, priority = one.priority }
        mythic = { content = "mythicplus", default = false, priority = one.priority }
        spec = {
            heroTrees = { { name = "One", subTreeID = 1 }, { name = "Two", subTreeID = 2 } },
            statPriorities = { one, two, mythic },
        }
        saved = {}
    end)

    it("gives every list in the guide data its own key", function()
        for _, guide in pairs(load("/Data/").specs) do
            local seen = {}
            for _, entry in ipairs(guide.statPriorities) do
                local key = Priorities.Key(entry)
                assert.is_nil(seen[key])
                seen[key] = true
                assert.equal(4, #(Priorities.Order(entry, {})))
            end
        end
    end)

    it("follows the hero tree until another list is picked, and again after going back", function()
        assert.equal(two, Priorities.Active(spec, 2, saved))
        Priorities.Pick(mythic, saved)
        assert.equal(mythic, Priorities.Active(spec, 2, saved))
        Priorities.Pick(one, saved)
        assert.equal(two, Priorities.Active(spec, 2, saved))
    end)

    it("ignores a picked list that the guide no longer has", function()
        saved.list = "gone"
        assert.equal(one, Priorities.Active(spec, 1, saved))
    end)

    it("remarks on ties and limits until the order is changed", function()
        one.priority[3].next = ">="
        one.priority[2].next = ">"
        two.priority = {
            { stat = "Haste", next = ">=" },
            { stat = "Mastery", next = ">" },
            { stat = "Critical Strike", next = ">" },
            { stat = "Versatility" },
        }
        assert.equal("until 22%", Priorities.Remarks(one, saved).Haste)
        assert.same({ Haste = ">= Mastery (about equal)" }, Priorities.Remarks(two, saved))
        Priorities.Move(two, saved, 1, 2)
        assert.same({}, Priorities.Remarks(two, saved))
    end)

    it("moves a stat without changing the guide or other lists", function()
        Priorities.Move(one, saved, 4, 1)
        local order, changed = Priorities.Order(one, saved)
        assert.same({ "Versatility", "Haste", "Mastery", "Critical Strike" }, order)
        assert.is_true(changed)
        assert.same({ "Haste", "Mastery", "Critical Strike", "Versatility" }, (Priorities.Order(two, saved)))
        assert.equal(
            "Versatility > Haste > Mastery > Critical Strike",
            ns.Guide.FormatPriority(Priorities.Steps(one, saved))
        )
    end)

    it("treats moving back to the guide's order as a reset", function()
        Priorities.Move(one, saved, 1, 2)
        Priorities.Move(one, saved, 2, 1)
        assert.equal(one.priority, Priorities.Steps(one, saved))
    end)
end)
