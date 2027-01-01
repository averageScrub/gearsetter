-- The minimap button, and the entry in the game's own addon menu by the minimap.
local _, ns = ...

local MinimapButton = {}
ns.MinimapButton = MinimapButton

local OUTSIDE = 5 -- how far past the minimap's edge the button's centre sits
local DEFAULT_ANGLE = math.rad(200)

local button = CreateFrame("Button", "GearsetterMinimapButton", Minimap)
button:Hide()
button:SetSize(31, 31)
button:SetFrameStrata("MEDIUM")
button:SetFrameLevel(8)
button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")

local background = button:CreateTexture(nil, "BACKGROUND")
background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
background:SetSize(24, 24)
background:SetPoint("CENTER")
local icon = button:CreateTexture(nil, "ARTWORK")
icon:SetTexture("Interface\\Icons\\INV_Chest_Chain")
icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) -- cuts off the icon's own border
icon:SetSize(18, 18)
icon:SetPoint("CENTER")
local border = button:CreateTexture(nil, "OVERLAY")
border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
border:SetSize(50, 50)
border:SetPoint("TOPLEFT")

local function saved()
    GearsetterDB.minimap = GearsetterDB.minimap or {}
    return GearsetterDB.minimap
end

local function place()
    local angle = saved().angle or DEFAULT_ANGLE
    local radius = Minimap:GetWidth() / 2 + OUTSIDE
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function followCursor()
    local x, y = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local centerX, centerY = Minimap:GetCenter()
    saved().angle = math.atan2(y / scale - centerY, x / scale - centerX)
    place()
end

local function click(mouseButton)
    if mouseButton == "RightButton" then
        ns.Recommend.Equip()
    else
        ns.Window.Toggle()
    end
end

button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
button:SetScript("OnClick", function(_, mouseButton)
    click(mouseButton)
end)
button:RegisterForDrag("LeftButton")
button:SetScript("OnDragStart", function(self)
    GameTooltip:Hide()
    self:SetScript("OnUpdate", followCursor)
end)
button:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
end)
button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Gearsetter")
    GameTooltip:AddLine("Left-click to open. Right-click to equip your best gear.", 1, 1, 1, true)
    GameTooltip:Show()
end)
button:SetScript("OnLeave", function()
    GameTooltip:Hide()
end)

function MinimapButton.Toggle()
    saved().hidden = not saved().hidden or nil
    button:SetShown(not saved().hidden)
    ns.Print(
        saved().hidden and "Minimap button hidden. Type /gearsetter minimap to bring it back."
            or "Minimap button shown."
    )
end

-- Named in the TOC. The game calls it from its addon menu.
function Gearsetter_OnAddonCompartmentClick(_, mouseButton)
    click(mouseButton)
end

-- The saved position is not loaded until now.
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
    place()
    button:SetShown(not saved().hidden)
end)
