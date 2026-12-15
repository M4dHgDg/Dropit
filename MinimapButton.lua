local _, ns = ...
local Dropit = ns.Dropit

local MinimapButton = {}
Dropit.MinimapButton = MinimapButton

local DROPIT_ICON_TEXTURE = "Interface\\AddOns\\Dropit\\Media\\Icon"

local function GetMinimapRadius()
    if Minimap and Minimap.GetWidth then
        local w = Minimap:GetWidth() or 140
        if w > 40 then
            return (w / 2) + 6
        end
    end
    return 80
end

function MinimapButton:UpdatePosition()
    if not self.button or not Minimap then
        return
    end
    local angleDeg = (Dropit.db and Dropit.db.minimapAngle) or 225
    local rad = math.rad(angleDeg)
    local radius = GetMinimapRadius()
    local x = math.cos(rad) * radius
    local y = math.sin(rad) * radius

    self.button:ClearAllPoints()
    self.button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function MinimapButton:UpdateVisibility()
    if not self.button then
        return
    end
    local show = (Dropit.db == nil) or (Dropit.db.showMinimapButton ~= false)
    self.button:SetShown(show)
end

function MinimapButton:Init()
    if self.button or not CreateFrame or not Minimap then
        return
    end

    local btn = CreateFrame("Button", "DropitMinimapButton", Minimap)
    btn:SetSize(31, 31)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER", btn, "CENTER", 0, 1)
    bg:SetColorTexture(0.06, 0.06, 0.09, 0.92)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 1)
    icon:SetTexture(DROPIT_ICON_TEXTURE)
    if icon.SetTexCoord then
        icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    end
    if btn.CreateMaskTexture and icon.AddMaskTexture then
        local mask = btn:CreateMaskTexture()
        mask:SetAllPoints(icon)
        mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        icon:AddMaskTexture(mask)
        if bg.AddMaskTexture then
            bg:AddMaskTexture(mask)
        end
        btn.mask = mask
    end
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local isDragging = false
    btn:SetScript("OnDragStart", function(self)
        isDragging = true
        self:SetScript("OnUpdate", function()
            if not Minimap or not GetCursorPosition then
                return
            end
            local cx, cy = GetCursorPosition()
            local scale = (Minimap.GetEffectiveScale and Minimap:GetEffectiveScale()) or 1
            cx = cx / scale
            cy = cy / scale
            local mx, my = Minimap:GetCenter()
            if not mx or not my then
                return
            end
            local angle = math.deg(math.atan2(cy - my, cx - mx))
            if Dropit.db then
                Dropit.db.minimapAngle = angle
            end
            MinimapButton:UpdatePosition()
        end)
    end)

    btn:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        if C_Timer and C_Timer.After then
            C_Timer.After(0.05, function()
                isDragging = false
            end)
        else
            isDragging = false
        end
    end)

    btn:SetScript("OnClick", function(_, mouseButton)
        if isDragging then
            return
        end
        if mouseButton == "RightButton" then
            if Dropit.UI then
                Dropit.UI:ToggleManual()
            end
        elseif IsShiftKeyDown and IsShiftKeyDown() then
            Dropit:ToggleSellHelper()
        else
            if Dropit.SettingsPanel then
                Dropit.SettingsPanel:Open()
            elseif Dropit.UI then
                Dropit.UI:ToggleManual()
            end
        end
    end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cFFFFD100Dropit|r  |cFF999999v" .. Dropit.VERSION .. "|r")
        local scan = Dropit.state.lastScan
        if scan then
            local limit = (Dropit.db and Dropit.db.freeSlotThreshold) or 5
            GameTooltip:AddDoubleLine("Free Slots:", string.format("%d / %d (trigger: < %d)",
                scan.freeGeneralSlots or 0, scan.totalGeneralSlots or 0, limit), 0.75, 0.75, 0.75, 1, 1, 1)
        end
        local theme = Dropit:GetDropTheme()
        GameTooltip:AddDoubleLine("Drop Theme:", theme.name, 0.75, 0.75, 0.75, 0.25, 0.78, 1.0)
        if Dropit.Pricing then
            GameTooltip:AddDoubleLine("AH Price Source:", Dropit.Pricing:GetActivePriceSourcesSummary(), 0.75, 0.75, 0.75, 1, 0.9, 0.5)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cFF33E66BLeft-Click:|r Open Settings", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("|cFF33E66BRight-Click:|r Open Dropit list window", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("|cFF33E66BShift + Left-Click:|r Toggle bag AH / V highlight", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("|cFF999999Drag:|r Move button around Minimap", 0.75, 0.75, 0.75)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    self.button = btn
    self:UpdatePosition()
    self:UpdateVisibility()
end
