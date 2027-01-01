local ItemLink = require("tests.load")("/Core/").ItemLink

describe("ItemLink", function()
    local bare = "|cnIQ4:|Hitem:271874::::::::90:265::5:2:13848:1:::::|h[Cowl]|h|r"

    it("removes the enchant and gems but keeps level and bonuses", function()
        local worn = "|cnIQ4:|Hitem:271874:7777:213:214:215:216:::90:265::5:2:13848:1:::::|h[Cowl]|h|r"
        assert.equal(bare, ItemLink.WithoutExtras(worn))
    end)

    it("leaves an item without extras alone", function()
        assert.equal(bare, ItemLink.WithoutExtras(bare))
    end)

    it("finds a link inside slash command text", function()
        assert.equal(bare, ItemLink.Find("boe " .. bare .. " please"))
        assert.is_nil(ItemLink.Find("boe nothing"))
    end)
end)
