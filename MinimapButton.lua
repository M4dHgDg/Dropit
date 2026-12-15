local _, ns = ...
local Dropit = ns.Dropit

local MinimapButton = {}
Dropit.MinimapButton = MinimapButton

local BAG_ICON_FILE_ID = 133633 -- Built-in WoW backpack icon (INV_Misc_Bag_08)
local ORBIT_COMETS = 2
local ORBIT_TRAIL = 6
local ORBIT_RADIUS = 10.5
local ORBIT_SPEED = 2.8 -- radians per second (~2.2s per full circle)
local ORBIT_STEP = 0.19 -- radians between trail dots
local ORBIT_SIZES = { 4.5, 3.8, 3.2, 2.6, 2.1, 1.6 }
local ORBIT_ALPHAS = { 1.00, 0.82, 0.64, 0.46, 0.30, 0.16 }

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

    -- Circular dark crimson-charcoal background (native WoW circular texture, no mask needed)
    local bg = btn:CreateTexture(nil, "BACKGROUND", nil, 0)
    bg:SetSize(24, 24)
    bg:SetPoint("CENTER", btn, "CENTER", 0, 1)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetVertexColor(0.20, 0.04, 0.04, 0.96)

    -- Built-in backpack icon centered neatly inside the circular rim (no broken SetMask!)
    local icon = btn:CreateTexture(nil, "ARTWORK", nil, 0)
    icon:SetSize(15, 15)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 1)
    icon:SetTexture(BAG_ICON_FILE_ID)
    if icon.SetTexCoord then
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    icon:SetVertexColor(1.0, 0.86, 0.82, 1.0)
    btn.icon = icon

    -- Soft crimson-red translucent wash matching Dropit's drop highlight
    local glow = btn:CreateTexture(nil, "ARTWORK", nil, 1)
    glow:SetSize(22, 22)
    glow:SetPoint("CENTER", btn, "CENTER", 0, 1)
    glow:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    if glow.SetBlendMode then
        glow:SetBlendMode("ADD")
    end
    glow:SetVertexColor(0.95, 0.16, 0.14, 0.34)

    local border = btn:CreateTexture(nil, "OVERLAY", nil, 0)
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    -- Circular animated red orbit comets chasing around the Minimap button rim
    local orbitFrame = CreateFrame("Frame", nil, btn)
    orbitFrame:SetAllPoints(btn)
    local sparks = {}
    for c = 1, ORBIT_COMETS do
        for t = 1, ORBIT_TRAIL do
            local dot = orbitFrame:CreateTexture(nil, "OVERLAY", nil, 4)
            dot:SetTexture("Interface\\Buttons\\WHITE8x8")
            if dot.SetBlendMode then
                dot:SetBlendMode("ADD")
            end
            local sz = ORBIT_SIZES[t]
            dot:SetSize(sz, sz)
            dot:SetColorTexture(1.0, 0.22, 0.18, ORBIT_ALPHAS[t])
            sparks[#sparks + 1] = { tex = dot, comet = c, trail = t, isCore = false }
        end
        local core = orbitFrame:CreateTexture(nil, "OVERLAY", nil, 5)
        core:SetTexture("Interface\\Buttons\\WHITE8x8")
        if core.SetBlendMode then
            core:SetBlendMode("ADD")
        end
        core:SetSize(2.6, 2.6)
        core:SetColorTexture(1.0, 1.0, 1.0, 0.98)
        sparks[#sparks + 1] = { tex = core, comet = c, trail = 1, isCore = true }
    end

    local orbitAngle = 0
    local function UpdateOrbit(angle)
        for _, sp in ipairs(sparks) do
            local cometOffset = (sp.comet - 1) * math.pi
            local trailOffset = (sp.trail - 1) * ORBIT_STEP
            local a = angle + cometOffset + trailOffset
            local x = math.cos(a) * ORBIT_RADIUS
            local y = (math.sin(a) * ORBIT_RADIUS) + 1
            sp.tex:ClearAllPoints()
            sp.tex:SetPoint("CENTER", orbitFrame, "CENTER", x, y)
        end
    end
    UpdateOrbit(0)

    orbitFrame:SetScript("OnUpdate", function(_, elapsed)
        orbitAngle = (orbitAngle - ((elapsed or 0.016) * ORBIT_SPEED)) % (math.pi * 2)
        UpdateOrbit(orbitAngle)
    end)
    btn.orbitFrame = orbitFrame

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
