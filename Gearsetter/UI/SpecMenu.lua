-- The menu for choosing which spec to look at. Every page with one shows the same spec.
local _, ns = ...

local SpecMenu = {}
ns.SpecMenu = SpecMenu

local viewed -- nil follows the player's own spec

function SpecMenu.Viewed()
    return viewed or (ns.PlayerSpec())
end

function SpecMenu.Reset()
    viewed = nil
end

local function className(spec)
    return LOCALIZED_CLASS_NAMES_MALE[spec.class:gsub("-", ""):upper()]
end

-- "Frost Mage", in the game's language.
function SpecMenu.Name(specID)
    return ("%s %s"):format(GetSpecializationNameForSpecID(specID), className(ns.specs[specID]))
end

-- { name, specIDs } for each class, by name.
function SpecMenu.Classes()
    local classes, byName = {}, {}
    for specID, spec in pairs(ns.specs) do
        local name = className(spec)
        if not byName[name] then
            byName[name] = { name = name, specIDs = {} }
            classes[#classes + 1] = byName[name]
        end
        table.insert(byName[name].specIDs, specID)
    end
    table.sort(classes, function(a, b)
        return a.name < b.name
    end)
    for _, class in ipairs(classes) do
        table.sort(class.specIDs)
    end
    return classes
end

local function build(_, root)
    for _, class in ipairs(SpecMenu.Classes()) do
        local submenu = root:CreateButton(class.name)
        for _, specID in ipairs(class.specIDs) do
            submenu:CreateRadio(GetSpecializationNameForSpecID(specID), function(data)
                return data == SpecMenu.Viewed()
            end, function(data)
                viewed = data
                ns.Window.Refresh()
            end, specID)
        end
    end
end

-- A spec menu in the page's top left corner, and a second menu beside it that the page fills in
-- with buildList. Call menus:Update() whenever the page refreshes.
function SpecMenu.Create(page, buildList)
    local menus = {}
    menus.spec = CreateFrame("DropdownButton", nil, page.frame, "WowStyle1DropdownTemplate")
    menus.spec:SetWidth(220)
    menus.spec:SetPoint("TOPLEFT", ns.Window.MARGIN, -(ns.Window.TOP + 6))
    menus.list = CreateFrame("DropdownButton", nil, page.frame, "WowStyle1DropdownTemplate")
    menus.list:SetWidth(180)
    menus.list:SetPoint("LEFT", menus.spec, "RIGHT", 12, 0)

    local ready = false
    -- listName is the text for the second menu, or nil to hide it.
    function menus:Update(listName)
        -- Not done at load, because this builds the menus and the game may not know spec names yet.
        if not ready then
            ready = true
            self.spec:SetupMenu(build)
            self.list:SetupMenu(buildList)
        end
        local specID = SpecMenu.Viewed()
        self.spec:OverrideText(ns.specs[specID] and SpecMenu.Name(specID) or "Choose a spec")
        self.list:SetShown(listName ~= nil)
        self.list:OverrideText(listName)
    end
    return menus
end
