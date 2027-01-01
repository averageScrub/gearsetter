local ADDON, ns = ...

function ns.Print(text)
    print("|cff33ccffGearsetter:|r " .. text)
end

-- specID and hero tree SubTreeID. Either can be nil on a low level character.
function ns.PlayerSpec()
    local index = C_SpecializationInfo.GetSpecialization()
    local specID = index and C_SpecializationInfo.GetSpecializationInfo(index)
    return specID, C_ClassTalents.GetActiveHeroTalentSpec()
end

-- The player's stat choices for a spec. See Core/Priorities.lua for what is in it.
function ns.SavedPriorities(specID)
    local all = GearsetterDB.priorities
    all[specID] = all[specID] or {}
    return all[specID]
end

local function showGuide()
    local specID, subTreeID = ns.PlayerSpec()
    local spec = ns.specs[specID]
    if not spec then
        ns.Print("No guide for this character yet. Choose a specialization first.")
        return
    end
    local tree = ns.Guide.FindHeroTree(spec, subTreeID)
    local credit = spec.attribution.stats
    local name = (spec.spec .. " " .. spec.class):gsub("-", " ")
    ns.Print(name .. (tree and (", " .. tree.name) or ""))
    local saved = ns.SavedPriorities(specID)
    local list = ns.Priorities.Active(spec, subTreeID, saved)
    local _, changed = ns.Priorities.Order(list, saved)
    ns.Print(
        ns.Guide.FormatPriority(ns.Priorities.Steps(list, saved)) .. (changed and " (your own order)" or "")
    )
    ns.Print(("Guide by %s on Icy Veins: %s"):format(table.concat(credit.authors, ", "), credit.url))
end

SLASH_GEARSETTER1 = "/gearsetter"
SlashCmdList.GEARSETTER = function(message)
    local command = strtrim(message):lower()
    if command == "" then
        showGuide()
    elseif command == "equip" then
        ns.Recommend.Equip()
    elseif command == "plan" then
        ns.Window.Toggle(ns.GearPage)
    elseif command == "stats" then
        ns.Window.Toggle(ns.StatsPage)
    elseif command == "blacklist" then
        ns.Window.Toggle(ns.BlacklistPage)
    elseif command == "bis" then
        ns.Window.Toggle(ns.BisPage)
    elseif command == "credits" then
        ns.Window.Toggle(ns.CreditsPage)
    elseif command == "sets" then
        ns.Equip.ToggleSets()
    elseif command == "minimap" then
        ns.MinimapButton.Toggle()
    else
        ns.Print("/gearsetter equip: wear the best gear from your bags")
        ns.Print("/gearsetter plan: show what that would change, without changing it")
        ns.Print("/gearsetter stats: choose or reorder your stat priorities")
        ns.Print("/gearsetter bis: look at best in slot lists and trinket tiers")
        ns.Print("/gearsetter blacklist: choose items to never equip")
        ns.Print("/gearsetter credits: see who wrote the guides, with links")
        ns.Print("/gearsetter sets: turn updating your spec's equipment set on or off")
        ns.Print("/gearsetter minimap: show or hide the minimap button")
        ns.Print("/gearsetter: show your spec's stat priority")
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
    if name == ADDON then
        GearsetterDB = GearsetterDB or {}
        GearsetterDB.priorities = GearsetterDB.priorities or {}
        self:UnregisterEvent("ADDON_LOADED")
    end
end)
