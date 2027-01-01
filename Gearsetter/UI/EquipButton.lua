-- The Equip button in the strip along the bottom of the character panel.
local _, ns = ...

local button = CreateFrame("Button", "GearsetterEquipButton", PaperDollFrame, "UIPanelButtonTemplate")
button:SetFrameLevel(PaperDollItemsFrame:GetFrameLevel() + 10)
button:SetSize(70, 20)
button:SetText("Equip")
-- The middle of the space between the weapon slots and the panel's right edge.
button:SetPoint("CENTER", CharacterSecondaryHandSlot, "RIGHT", 62, -14)

button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
button:SetScript("OnClick", function(_, mouseButton)
    if mouseButton == "RightButton" then
        ns.Window.Toggle(ns.GearPage)
    else
        ns.Recommend.Equip()
    end
end)
button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Wear the best gear from your bags for your current spec.", 1, 1, 1, true)
    GameTooltip:Show()
end)
button:SetScript("OnLeave", function()
    GameTooltip:Hide()
end)
