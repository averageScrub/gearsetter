local load = require("tests.load")

describe("guide data", function()
    local ns = load("/Data/")
    local Guide = load("/Core/").Guide

    it("has 40 specs", function()
        local count = 0
        for specID, spec in pairs(ns.specs) do
            count = count + 1
            assert.equal(specID, spec.specID)
        end
        assert.equal(40, count)
    end)

    it("has a usable stat list for every hero tree, and for no hero tree", function()
        for _, spec in pairs(ns.specs) do
            for _, tree in ipairs(spec.heroTrees) do
                if tree.subTreeID then
                    local entry = Guide.DefaultPriority(spec, tree.subTreeID)
                    assert.is_true(entry.default)
                    assert.is_true(entry.heroTree == nil or entry.heroTree == tree.name)
                end
            end
            assert.is_string(Guide.FormatPriority(Guide.DefaultPriority(spec, nil)))
        end
    end)

    it("has rising diminishing returns steps for each secondary stat", function()
        for _, stat in ipairs({ "Critical Strike", "Haste", "Mastery", "Versatility" }) do
            local steps = ns.diminishingReturns[stat]
            assert.equal(3, #steps)
            assert.is_true(steps[1].rating < steps[2].rating and steps[2].rating < steps[3].rating)
        end
    end)
end)

describe("Guide", function()
    local Guide = load("/Core/").Guide
    local spec = {
        heroTrees = { { name = "One", subTreeID = 1 }, { name = "Two", subTreeID = 2 } },
        statPriorities = {
            { heroTree = "One", default = true },
            { heroTree = "Two", default = true },
            { default = false },
        },
    }

    it("picks the list for the active hero tree", function()
        assert.equal(spec.statPriorities[2], Guide.DefaultPriority(spec, 2))
    end)

    it("falls back to the first default list when the hero tree is missing or unknown", function()
        assert.equal(spec.statPriorities[1], Guide.DefaultPriority(spec, nil))
        assert.equal(spec.statPriorities[1], Guide.DefaultPriority(spec, 99))
    end)

    it("does not match a tree that has no ID when the player has no hero tree", function()
        assert.is_nil(Guide.FindHeroTree({ heroTrees = { { name = "Unknown" } } }, nil))
    end)

    it("writes a list out with its thresholds and ties", function()
        local text = Guide.FormatPriority({
            priority = {
                { stat = "Haste", ["until"] = { value = 25, unit = "percent" }, next = ">" },
                { stat = "Critical Strike", ["until"] = { value = 1800, unit = "rating" }, next = ">=" },
                { stat = "Mastery" },
            },
        })
        assert.equal("Haste (until 25%) > Critical Strike (until 1800 rating) >= Mastery", text)
    end)
end)
