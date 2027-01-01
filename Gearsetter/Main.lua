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
    ns.Print(ns.Guide.FormatPriority(ns.Guide.DefaultPriority(spec, subTreeID)))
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
        ns.Recommend.ShowPlan()
    else
        ns.Print("/gearsetter equip: wear the best gear from your bags")
        ns.Print("/gearsetter plan: show what that would change, without changing it")
        ns.Print("/gearsetter: show your spec's stat priority")
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, _, name)
    if name == ADDON then
        GearsetterDB = GearsetterDB or {}
        self:UnregisterEvent("ADDON_LOADED")
    end
end)
