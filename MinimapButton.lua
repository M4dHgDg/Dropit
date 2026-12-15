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

local ldbIconLib = nil
local usingLibDBIcon = false

local function GetMinimapRadius()
    if Minimap and Minimap.GetWidth then
        local w = Minimap:GetWidth() or 140
        if w > 40 then
            return (w / 2) + 6
        end
    end
    return 80
end

local function PopulateTooltip(tooltip)
    if not tooltip then
        return
    end
    tooltip:AddLine("|cFFFFD100Dropit|r  |cFF999999v" .. Dropit.VERSION .. "|r")
    local scan = Dropit.state.lastScan
    if scan then
        local limit = (Dropit.db and Dropit.db.freeSlotThreshold) or 5
        tooltip:AddDoubleLine("Free Slots:", string.format("%d / %d (trigger: < %d)",
            scan.freeGeneralSlots or 0, scan.totalGeneralSlots or 0, limit), 0.75, 0.75, 0.75, 1, 1, 1)
    end
    local theme = Dropit:GetDropTheme()
    tooltip:AddDoubleLine("Drop Theme:", theme.name, 0.75, 0.75, 0.75, 0.25, 0.78, 1.0)
    if Dropit.Pricing then
        tooltip:AddDoubleLine("AH Price Source:", Dropit.Pricing:GetActivePriceSourcesSummary(), 0.75, 0.75, 0.75, 1, 0.9, 0.5)
    end
    tooltip:AddLine(" ")
    tooltip:AddLine("|cFF33E66BLeft-Click:|r Open Settings", 0.9, 0.9, 0.9)
    tooltip:AddLine("|cFF33E66BRight-Click:|r Open Dropit list window", 0.9, 0.9, 0.9)
    tooltip:AddLine("|cFF33E66BShift + Left-Click:|r Toggle bag AH / V highlight", 0.9, 0.9, 0.9)
    tooltip:AddLine("|cFF999999Drag:|r Move button around Minimap", 0.75, 0.75, 0.75)
end

local function HandleClick(mouseButton)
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
end

-- Attaches Dropit's signature animated circular red comet orbit onto any Minimap button
local function AttachRedOrbit(btn)
    if not btn or not CreateFrame or btn.dropitOrbitFrame then
        return
    end

    local orbitFrame = CreateFrame("Frame", nil, btn)
    orbitFrame:SetAllPoints(btn)
    orbitFrame:SetFrameLevel((btn:GetFrameLevel() or 8) + 3)

    -- Soft crimson-red translucent wash inside the circular button
    local glow = orbitFrame:CreateTexture(nil, "ARTWORK", nil, 1)
    glow:SetSize(20, 20)
    glow:SetPoint("CENTER", orbitFrame, "CENTER", 0, 0)
    glow:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    if glow.SetBlendMode then
        glow:SetBlendMode("ADD")
    end
    glow:SetVertexColor(0.95, 0.16, 0.14, 0.28)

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
            local y = math.sin(a) * ORBIT_RADIUS
            sp.tex:ClearAllPoints()
            sp.tex:SetPoint("CENTER", orbitFrame, "CENTER", x, y)
        end
    end
    UpdateOrbit(0)

    orbitFrame:SetScript("OnUpdate", function(_, elapsed)
        orbitAngle = (orbitAngle - ((elapsed or 0.016) * ORBIT_SPEED)) % (math.pi * 2)
        UpdateOrbit(orbitAngle)
    end)

    btn.dropitOrbitFrame = orbitFrame
    return orbitFrame
end

function MinimapButton:UpdatePosition()
    if usingLibDBIcon then
        return
    end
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

function MinimapButton:UpdateOrbitVisibility()
    if not self.orbitFrame then
        return
    end
    local showOrbit = (Dropit.db == nil) or (Dropit.db.minimapOrbitAnimation ~= false)
    self.orbitFrame:SetShown(showOrbit)
end

function MinimapButton:UpdateVisibility()
    local show = (Dropit.db == nil) or (Dropit.db.showMinimapButton ~= false)
    if Dropit.db then
        Dropit.db.minimapIcon = Dropit.db.minimapIcon or { hide = not show, minimapPos = Dropit.db.minimapAngle or 225 }
        Dropit.db.minimapIcon.hide = not show
    end

    if usingLibDBIcon and ldbIconLib then
        if show then
            ldbIconLib:Show("Dropit")
        else
            ldbIconLib:Hide("Dropit")
        end
        self:UpdateOrbitVisibility()
        return
    end

    if self.button then
        self.button:SetShown(show)
    end
    self:UpdateOrbitVisibility()
end

function MinimapButton:InitLibDBIcon()
    if not LibStub then
        return false
    end
    local ldb = LibStub("LibDataBroker-1.1", true)
    local ldbIcon = LibStub("LibDBIcon-1.0", true)
    if not (ldb and ldbIcon) then
        return false
    end

    if Dropit.db then
        if type(Dropit.db.minimapIcon) ~= "table" then
            Dropit.db.minimapIcon = {
                hide = (Dropit.db.showMinimapButton == false),
                minimapPos = Dropit.db.minimapAngle or 225,
            }
        else
            Dropit.db.minimapIcon.hide = (Dropit.db.showMinimapButton == false)
        end
    end

    local dataObj = ldb.GetDataObjectByName and ldb:GetDataObjectByName("Dropit")
    if not dataObj then
        dataObj = ldb:NewDataObject("Dropit", {
            type = "launcher",
            text = "Dropit",
            icon = BAG_ICON_FILE_ID,
            OnClick = function(_, mouseButton)
                HandleClick(mouseButton)
            end,
            OnTooltipShow = function(tooltip)
                PopulateTooltip(tooltip)
            end,
        })
    end

    local iconDB = (Dropit.db and Dropit.db.minimapIcon) or { hide = false, minimapPos = 225 }
    if ldbIcon.IsRegistered and ldbIcon:IsRegistered("Dropit") then
        ldbIcon:Refresh("Dropit", iconDB)
    else
        ldbIcon:Register("Dropit", dataObj, iconDB)
    end

    ldbIconLib = ldbIcon
    usingLibDBIcon = true

    local btn = ldbIcon.GetMinimapButton and ldbIcon:GetMinimapButton("Dropit") or _G["LibDBIcon10_Dropit"]
    if btn then
        self.button = btn
        self.orbitFrame = AttachRedOrbit(btn)
    end

    self:UpdateVisibility()
    return true
end

function MinimapButton:InitStandalone()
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

    local bg = btn:CreateTexture(nil, "BACKGROUND", nil, 0)
    bg:SetSize(24, 24)
    bg:SetPoint("CENTER", btn, "CENTER", 0, 1)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetVertexColor(0.20, 0.04, 0.04, 0.96)

    local icon = btn:CreateTexture(nil, "ARTWORK", nil, 0)
    icon:SetSize(16, 16)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 1)
    icon:SetTexture(BAG_ICON_FILE_ID)
    if icon.SetTexCoord then
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    btn.icon = icon

    local border = btn:CreateTexture(nil, "OVERLAY", nil, 0)
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    self.orbitFrame = AttachRedOrbit(btn)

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
        HandleClick(mouseButton)
    end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:ClearLines()
        PopulateTooltip(GameTooltip)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    self.button = btn
    self:UpdatePosition()
    self:UpdateVisibility()
end

function MinimapButton:Init()
    if self.initialized then
        return
    end
    self.initialized = true

    -- Prefer standard LibDataBroker-1.1 + LibDBIcon-1.0 so Leatrix Plus, SexyMap, ElvUI,
    -- HidingBar, and Blizzard Addon Compartment handle the button natively!
    if self:InitLibDBIcon() then
        return
    end

    -- Clean standalone fallback when no LibDBIcon provider is installed
    self:InitStandalone()
end
