local _, ns = ...
local Dropit = ns.Dropit

local BagOverlay = {}
Dropit.BagOverlay = BagOverlay

-- Keyed locally by Blizzard button frames so we NEVER write fields onto Blizzard frames (taint-free)
local slotOverlays = {}
local hookedButtons = {}
local toggleButtons = {}
local buttonByParent = {}
local hookedFrames = {}
local tooltipHooked = false
local merchantHooked = false
local auctionatorMixinsHooked = {}
local auctionatorFrameHooked = {}
local hookedAuctionatorButtons = {}
local hookedAuctionatorSetItemInfo = {}
local auctionatorButtonInfo = {}

local function IsOverlayVisible(overlay)
    if not overlay then
        return false
    end
    if overlay.IsVisible then
        return overlay:IsVisible()
    end
    return overlay:IsShown()
end

-- Shared OnUpdate driver for animated Drop/Context Themes (ORBIT / PULSE); idles at 0% CPU when empty
local animatedOverlays = {}
local animPhase = 0
local animDriver = nil

local ORBIT_COMETS = 2
local ORBIT_TRAIL_LENGTH = 5
local ORBIT_SIZES = { 7, 5.5, 4.5, 3.5, 2.5 }
local ORBIT_ALPHAS = { 1.00, 0.80, 0.58, 0.36, 0.18 }
local ORBIT_SPACING = 0.095
local ORBIT_SPEED = 2.1 -- edges per second (~1.9s per full loop)

local LOCK_ATLAS_CANDIDATES = {
    "Padlock",
    "groupfinder-icon-lock",
    "UI-HUD-ActionGrid-Lock",
    "Legionfall_Padlock",
}

local function GetFillOpacity()
    local op = (Dropit.db and Dropit.db.overlayOpacity) or 0.15
    if op < 0.08 then op = 0.08 end
    if op > 0.80 then op = 0.80 end
    return op
end

local function GetPerimeterXY(p, w, h, inset)
    local pos = p % 4
    if pos < 0 then
        pos = pos + 4
    end
    local iw = math.max(8, w - (inset * 2))
    local ih = math.max(8, h - (inset * 2))

    if pos < 1 then
        return inset + (pos * iw), -inset
    elseif pos < 2 then
        return inset + iw, -inset - ((pos - 1) * ih)
    elseif pos < 3 then
        return inset + ((1 - (pos - 2)) * iw), -inset - ih
    else
        return inset, -inset - ((1 - (pos - 3)) * ih)
    end
end

local function EnsureOrbitSparks(overlay)
    if overlay.orbitSparks then
        return overlay.orbitSparks
    end
    local sparks = {}
    for c = 1, ORBIT_COMETS do
        for t = 1, ORBIT_TRAIL_LENGTH do
            local tex = overlay:CreateTexture(nil, "OVERLAY", nil, 4)
            tex:SetTexture("Interface\\Buttons\\WHITE8x8")
            if tex.SetBlendMode then
                tex:SetBlendMode("ADD")
            end
            local sz = ORBIT_SIZES[t]
            tex:SetSize(sz, sz)
            tex:Hide()
            sparks[#sparks + 1] = {
                tex = tex,
                comet = c,
                trail = t,
                baseAlpha = ORBIT_ALPHAS[t],
            }
        end
        local core = overlay:CreateTexture(nil, "OVERLAY", nil, 5)
        core:SetTexture("Interface\\Buttons\\WHITE8x8")
        if core.SetBlendMode then
            core:SetBlendMode("ADD")
        end
        core:SetSize(3.5, 3.5)
        core:SetColorTexture(1, 1, 1, 0.96)
        core:Hide()
        sparks[#sparks + 1] = {
            tex = core,
            comet = c,
            trail = 1,
            isCore = true,
            baseAlpha = 0.96,
        }
    end
    overlay.orbitSparks = sparks
    return sparks
end

local function HideOrbitSparks(overlay)
    if not overlay.orbitSparks then
        return
    end
    for _, sp in ipairs(overlay.orbitSparks) do
        sp.tex:Hide()
    end
end

local function UpdateAnimatedOverlay(overlay, phase)
    local anim = overlay._anim
    if not anim or not IsOverlayVisible(overlay) then
        return
    end

    local r, g, b = anim.r, anim.g, anim.b
    local scale = anim.intensity or 1.0

    if anim.mode == "ORBIT" then
        local w = (overlay.GetWidth and overlay:GetWidth()) or 36
        local h = (overlay.GetHeight and overlay:GetHeight()) or 36
        if w < 10 then w = 36 end
        if h < 10 then h = 36 end
        local sparks = EnsureOrbitSparks(overlay)
        local basePos = phase * ORBIT_SPEED

        for _, sp in ipairs(sparks) do
            local cometOffset = (sp.comet - 1) * (4 / ORBIT_COMETS)
            local trailOffset = (sp.trail - 1) * ORBIT_SPACING
            local x, y = GetPerimeterXY(basePos + cometOffset - trailOffset, w, h, 2)
            sp.tex:ClearAllPoints()
            sp.tex:SetPoint("CENTER", overlay, "TOPLEFT", x, y)
            if sp.isCore then
                sp.tex:SetColorTexture(1, 1, 1, math.min(1, sp.baseAlpha * scale))
            else
                sp.tex:SetColorTexture(r, g, b, math.min(1, sp.baseAlpha * scale))
            end
            sp.tex:Show()
        end
    elseif anim.mode == "PULSE" then
        local wave = 0.5 + 0.5 * math.sin(phase * 4.5)
        local baseOp = GetFillOpacity()
        local borderAlpha = (0.45 + 0.55 * wave) * scale
        local fillAlpha = (baseOp * (0.45 + 0.90 * wave)) * scale
        overlay.iconBorder:SetVertexColor(r, g, b, math.min(1.0, borderAlpha))
        overlay.iconBorder:Show()
        overlay.fill:SetColorTexture(r, g, b, math.min(0.80, fillAlpha))
        overlay.fill:Show()
        for _, edge in ipairs(overlay.edges) do
            edge:SetColorTexture(r, g, b, math.min(1.0, borderAlpha))
            edge:Show()
        end
    end
end

local function EnsureAnimDriver()
    if animDriver or not CreateFrame then
        return animDriver
    end
    animDriver = CreateFrame("Frame")
    animDriver:Hide()
    animDriver:SetScript("OnUpdate", function(self, elapsed)
        animPhase = animPhase + (elapsed or 0.016)
        local anyActive = false
        for overlay in pairs(animatedOverlays) do
            if overlay._anim and IsOverlayVisible(overlay) then
                UpdateAnimatedOverlay(overlay, animPhase)
                anyActive = true
            else
                animatedOverlays[overlay] = nil
                HideOrbitSparks(overlay)
            end
        end
        if not anyActive then
            self:Hide()
        end
    end)
    return animDriver
end

local function StopOverlayAnimation(overlay)
    if not overlay then
        return
    end
    overlay._anim = nil
    animatedOverlays[overlay] = nil
    HideOrbitSparks(overlay)
end

local function StartOverlayAnimation(overlay, mode, r, g, b, intensity)
    overlay._anim = {
        mode = mode,
        r = r,
        g = g,
        b = b,
        intensity = intensity or 1.0,
    }
    animatedOverlays[overlay] = true
    UpdateAnimatedOverlay(overlay, animPhase)
    local driver = EnsureAnimDriver()
    if driver then
        driver:Show()
    end
end

local function ApplyLockTexture(tex)
    if C_Texture and C_Texture.GetAtlasInfo and tex.SetAtlas then
        for _, atlas in ipairs(LOCK_ATLAS_CANDIDATES) do
            if C_Texture.GetAtlasInfo(atlas) then
                tex:SetAtlas(atlas, false)
                return
            end
        end
    end
    tex:SetTexture("Interface\\PetBattles\\PetBattle-LockIcon")
end

local function GetOrCreateSlotOverlay(itemButton)
    local overlay = slotOverlays[itemButton]
    if overlay then
        return overlay
    end

    overlay = CreateFrame("Frame", nil, itemButton)
    overlay:SetAllPoints(itemButton)
    overlay:EnableMouse(false)
    overlay:SetFrameLevel((itemButton:GetFrameLevel() or 1) + 5)

    -- 1. Native Blizzard item-rarity style border
    local iconBorder = overlay:CreateTexture(nil, "OVERLAY", nil, 1)
    iconBorder:SetTexture("Interface\\Common\\WhiteIconFrame")
    iconBorder:SetAllPoints(overlay)
    iconBorder:Hide()
    overlay.iconBorder = iconBorder

    -- 2. Translucent colored wash
    local fill = overlay:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", overlay, "TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -2, 2)
    fill:Hide()
    overlay.fill = fill

    -- 3. Crisp 2px inner edge lines
    local borderSize = 2
    local top = overlay:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOPLEFT", overlay, "TOPLEFT", 1, -1)
    top:SetPoint("TOPRIGHT", overlay, "TOPRIGHT", -1, -1)
    top:SetHeight(borderSize)

    local bottom = overlay:CreateTexture(nil, "OVERLAY")
    bottom:SetPoint("BOTTOMLEFT", overlay, "BOTTOMLEFT", 1, 1)
    bottom:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -1, 1)
    bottom:SetHeight(borderSize)

    local left = overlay:CreateTexture(nil, "OVERLAY")
    left:SetPoint("TOPLEFT", overlay, "TOPLEFT", 1, -1)
    left:SetPoint("BOTTOMLEFT", overlay, "BOTTOMLEFT", 1, 1)
    left:SetWidth(borderSize)

    local right = overlay:CreateTexture(nil, "OVERLAY")
    right:SetPoint("TOPRIGHT", overlay, "TOPRIGHT", -1, -1)
    right:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -1, 1)
    right:SetWidth(borderSize)

    overlay.edges = { top, bottom, left, right }
    for _, edge in ipairs(overlay.edges) do
        edge:Hide()
    end

    -- 4. Optional tiny top-left corner tag ("AH" / "V")
    local badgeBg = overlay:CreateTexture(nil, "OVERLAY", nil, 2)
    badgeBg:SetColorTexture(0.04, 0.04, 0.07, 0.80)
    badgeBg:SetPoint("TOPLEFT", overlay, "TOPLEFT", 2, -2)
    badgeBg:SetSize(20, 11)
    badgeBg:Hide()
    overlay.badgeBg = badgeBg

    local badgeText = overlay:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    badgeText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 8, "OUTLINE")
    badgeText:SetPoint("CENTER", badgeBg, "CENTER", 0, 0)
    badgeText:Hide()
    overlay.badgeText = badgeText

    -- 5. Small padlock icon in the BOTTOM-LEFT corner for locked items
    local lockBg = overlay:CreateTexture(nil, "OVERLAY", nil, 2)
    lockBg:SetColorTexture(0.04, 0.04, 0.06, 0.72)
    lockBg:SetPoint("BOTTOMLEFT", overlay, "BOTTOMLEFT", 2, 2)
    lockBg:SetSize(13, 13)
    lockBg:Hide()
    overlay.lockBg = lockBg

    local lockIcon = overlay:CreateTexture(nil, "OVERLAY", nil, 3)
    lockIcon:SetSize(11, 11)
    lockIcon:SetPoint("CENTER", lockBg, "CENTER", 0, 0)
    ApplyLockTexture(lockIcon)
    lockIcon:SetVertexColor(1.0, 0.86, 0.25, 1.0)
    lockIcon:Hide()
    overlay.lockIcon = lockIcon

    overlay:Hide()
    slotOverlays[itemButton] = overlay
    return overlay
end

local function SyncOverlayLevel(overlay, itemButton)
    local targetLevel = (itemButton:GetFrameLevel() or 1) + 5
    if (overlay:GetFrameLevel() or 0) ~= targetLevel then
        overlay:SetFrameLevel(targetLevel)
    end
end

local RARITY_RGB = {
    [0] = { 0.62, 0.62, 0.62 }, -- Poor
    [1] = { 1.00, 1.00, 1.00 }, -- Common
    [2] = { 0.12, 1.00, 0.00 }, -- Uncommon
    [3] = { 0.00, 0.56, 1.00 }, -- Rare
    [4] = { 0.72, 0.28, 1.00 }, -- Epic
    [5] = { 1.00, 0.50, 0.00 }, -- Legendary
}

local function GetRarityRGB(quality)
    if type(quality) ~= "number" then
        return nil
    end
    local c = RARITY_RGB[quality]
    if c then
        return c[1], c[2], c[3]
    end
    if C_Item and C_Item.GetItemQualityColor then
        local r, g, b = C_Item.GetItemQualityColor(quality)
        if r and g and b then
            return r, g, b
        end
    end
    return nil
end

local function ApplyVerticalGradient(tex, r, g, b, topAlpha, bottomAlpha)
    if CreateColor and tex.SetGradient then
        tex:SetColorTexture(1, 1, 1, 1)
        local ok = pcall(tex.SetGradient, tex, "VERTICAL",
            CreateColor(r, g, b, bottomAlpha),
            CreateColor(r, g, b, topAlpha))
        if ok then
            return
        end
    end
    if tex.SetGradientAlpha then
        tex:SetColorTexture(1, 1, 1, 1)
        local ok = pcall(tex.SetGradientAlpha, tex, "VERTICAL", r, g, b, bottomAlpha, r, g, b, topAlpha)
        if ok then
            return
        end
    end
    tex:SetColorTexture(r, g, b, topAlpha)
end

local function EnsureTopFadeLayers(overlay)
    if overlay.topFade then
        return overlay.topFade
    end
    local edgeSize = 2
    local tf = {}

    -- Top solid bar (100% AH / Vendor color)
    local topBar = overlay:CreateTexture(nil, "OVERLAY", nil, 2)
    topBar:SetPoint("TOPLEFT", overlay, "TOPLEFT", 1, -1)
    topBar:SetPoint("TOPRIGHT", overlay, "TOPRIGHT", -1, -1)
    topBar:SetHeight(edgeSize)
    topBar:Hide()
    tf.topBar = topBar

    -- Left & right side edges fading smoothly pixel-by-pixel from 100% at top -> 50% at middle -> 0% at bottom
    local leftFade = overlay:CreateTexture(nil, "OVERLAY", nil, 2)
    leftFade:SetPoint("TOPLEFT", overlay, "TOPLEFT", 1, -1)
    leftFade:SetPoint("BOTTOMLEFT", overlay, "BOTTOMLEFT", 1, 1)
    leftFade:SetWidth(edgeSize)
    leftFade:Hide()
    tf.leftFade = leftFade

    local rightFade = overlay:CreateTexture(nil, "OVERLAY", nil, 2)
    rightFade:SetPoint("TOPRIGHT", overlay, "TOPRIGHT", -1, -1)
    rightFade:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -1, 1)
    rightFade:SetWidth(edgeSize)
    rightFade:Hide()
    tf.rightFade = rightFade

    -- Soft top-down translucent wash fading to 0% at the bottom so original icon & rarity stay clear
    local fillFade = overlay:CreateTexture(nil, "ARTWORK")
    fillFade:SetPoint("TOPLEFT", overlay, "TOPLEFT", 2, -2)
    fillFade:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", -2, 2)
    fillFade:Hide()
    tf.fillFade = fillFade

    overlay.topFade = tf
    return tf
end

local function HideRarityLayers(overlay)
    if overlay.topFade then
        overlay.topFade.topBar:Hide()
        overlay.topFade.leftFade:Hide()
        overlay.topFade.rightFade:Hide()
        overlay.topFade.fillFade:Hide()
    end
end

local function HideColorLayers(overlay)
    StopOverlayAnimation(overlay)
    overlay.iconBorder:Hide()
    overlay.fill:Hide()
    for _, edge in ipairs(overlay.edges) do
        edge:Hide()
    end
    overlay.badgeBg:Hide()
    overlay.badgeText:Hide()
    HideRarityLayers(overlay)
end

local function SetLockVisible(overlay, visible)
    if visible then
        overlay.lockBg:Show()
        overlay.lockIcon:Show()
    else
        overlay.lockBg:Hide()
        overlay.lockIcon:Hide()
    end
end

local function ApplySubtleStyle(overlay, r, g, b, intensity, tagText, tagR, tagG, tagB, forceTag, itemQuality)
    local style = (Dropit.db and Dropit.db.overlayStyle) or "BOTH"
    local scale = intensity or 1.0
    local fillAlpha = math.min(0.80, GetFillOpacity() * scale)

    local isSellContext = (itemQuality ~= nil)
    local rarityMode = (isSellContext and Dropit.GetRarityIndicatorStyle)
        and Dropit:GetRarityIndicatorStyle() or "OFF"

    HideColorLayers(overlay)

    -- Mode 3: Tag Only (AH / V) -> leave the entire icon & Blizzard's rarity border 100% original!
    if rarityMode == "CORNER_TAG" and tagText and tagText ~= "" then
        overlay.badgeBg:SetColorTexture(0.03, 0.03, 0.06, 0.90)
        overlay.badgeBg:SetSize(#tagText >= 2 and 22 or 15, 13)
        overlay.badgeText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
        overlay.badgeText:SetText(tagText)
        overlay.badgeText:SetTextColor(tagR or r, tagG or g, tagB or b, 1)
        overlay.badgeBg:Show()
        overlay.badgeText:Show()
        return
    end

    -- Mode 2: Top Fade -> AH / Vendor across top edge fading down both sides; bottom-up rarity veil inside
    if rarityMode == "TOP_FADE" then
        local tf = EnsureTopFadeLayers(overlay)
        local edgeAlpha = math.min(1.0, 0.98 * scale)
        tf.topBar:SetColorTexture(r, g, b, edgeAlpha)
        tf.topBar:Show()
        ApplyVerticalGradient(tf.leftFade, r, g, b, edgeAlpha, 0)
        tf.leftFade:Show()
        ApplyVerticalGradient(tf.rightFade, r, g, b, edgeAlpha, 0)
        tf.rightFade:Show()
        if style ~= "BORDER" and itemQuality and itemQuality >= 2 then
            local qr, qg, qb = GetRarityRGB(itemQuality)
            if qr then
                -- Boost bottom rarity fade (15% base -> 50% bottom rarity veil) so rarity pops cleanly in AH/Vendor view
                local bottomRarityAlpha = math.min(0.85, GetFillOpacity() + 0.35)
                ApplyVerticalGradient(tf.fillFade, qr, qg, qb, 0, bottomRarityAlpha)
                tf.fillFade:Show()
            end
        end
    elseif rarityMode == "OUTER_BORDER" and itemQuality >= 2 then
        -- Mode 1: Outer border shows the item's native rarity color; inner tint shows AH / Vendor
        local qr, qg, qb = GetRarityRGB(itemQuality)
        if qr then
            local innerAlpha = math.max(fillAlpha, style == "BORDER" and 0.28 or fillAlpha)
            overlay.fill:SetColorTexture(r, g, b, innerAlpha)
            overlay.fill:Show()
            overlay.iconBorder:SetVertexColor(qr, qg, qb, 1.0)
            overlay.iconBorder:Show()
            for _, edge in ipairs(overlay.edges) do
                edge:SetColorTexture(qr, qg, qb, 0.96)
                edge:Show()
            end
        end
    elseif style == "BORDER" then
        overlay.iconBorder:SetVertexColor(r, g, b, math.min(1.0, 0.95 * scale))
        overlay.iconBorder:Show()
        for _, edge in ipairs(overlay.edges) do
            edge:SetColorTexture(r, g, b, math.min(1.0, 0.90 * scale))
            edge:Show()
        end
    elseif style == "TINT" then
        overlay.fill:SetColorTexture(r, g, b, fillAlpha)
        overlay.fill:Show()
        for _, edge in ipairs(overlay.edges) do
            edge:SetColorTexture(r, g, b, math.min(0.95, 0.65 * scale))
            edge:Show()
        end
    else -- "BOTH"
        overlay.fill:SetColorTexture(r, g, b, fillAlpha)
        overlay.fill:Show()
        overlay.iconBorder:SetVertexColor(r, g, b, math.min(1.0, 0.95 * scale))
        overlay.iconBorder:Show()
        for _, edge in ipairs(overlay.edges) do
            edge:SetColorTexture(r, g, b, math.min(1.0, 0.90 * scale))
            edge:Show()
        end
    end

    local showTag = forceTag or (Dropit.db and Dropit.db.showCornerTags == true)
    if showTag and tagText and tagText ~= "" then
        overlay.badgeBg:SetColorTexture(0.04, 0.04, 0.07, 0.80)
        overlay.badgeBg:SetSize(#tagText >= 2 and 20 or 13, 11)
        overlay.badgeText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 8, "OUTLINE")
        overlay.badgeText:SetText(tagText)
        overlay.badgeText:SetTextColor(tagR or r, tagG or g, tagB or b, 1)
        overlay.badgeBg:Show()
        overlay.badgeText:Show()
    end
end

function BagOverlay:ApplySellPreviewToOverlay(overlay, quality, category)
    if not overlay then
        return
    end
    local c = (category == "VENDOR") and Dropit:GetVendorColor() or Dropit:GetAHColor()
    SetLockVisible(overlay, false)
    ApplySubtleStyle(overlay, c.r, c.g, c.b, 0.90, c.tag, nil, nil, nil, false, quality or 2)
    overlay:Show()
end

function BagOverlay:ApplyVendorRowOverlay(overlay, quality, animateOrbit)
    if not overlay then
        return
    end
    local c = Dropit:GetVendorColor()
    SetLockVisible(overlay, false)
    ApplySubtleStyle(overlay, c.r, c.g, c.b, 0.85, c.tag, nil, nil, nil, false, quality or 1)
    overlay:Show()
    local contextOrbit = (Dropit.db == nil) or (Dropit.db.contextOrbitAnimation ~= false)
    local allowOrbit = animateOrbit and contextOrbit and (Dropit:GetRarityIndicatorStyle() ~= "CORNER_TAG")
    if allowOrbit then
        StartOverlayAnimation(overlay, "ORBIT", c.r, c.g, c.b, 0.95)
    end
end

function BagOverlay:StopRowOverlay(overlay)
    if not overlay then
        return
    end
    StopOverlayAnimation(overlay)
    overlay:Hide()
end

function BagOverlay:ApplyDropThemeToOverlay(overlay, theme, intensity, tagText, tagR, tagG, tagB)
    theme = theme or Dropit:GetDropTheme()
    local scale = intensity or 1.0
    local style = (Dropit.db and Dropit.db.overlayStyle) or "BOTH"
    local fillAlpha = math.min(0.80, GetFillOpacity() * scale)

    HideColorLayers(overlay)
    SetLockVisible(overlay, false)

    if theme.mode == "ORBIT" then
        if style ~= "BORDER" then
            overlay.fill:SetColorTexture(theme.r, theme.g, theme.b, fillAlpha)
            overlay.fill:Show()
        end
        overlay.iconBorder:SetVertexColor(theme.r, theme.g, theme.b, math.min(1.0, 0.85 * scale))
        overlay.iconBorder:Show()
        for _, edge in ipairs(overlay.edges) do
            edge:SetColorTexture(theme.r, theme.g, theme.b, math.min(0.95, 0.70 * scale))
            edge:Show()
        end
        overlay:Show()
        StartOverlayAnimation(overlay, "ORBIT", theme.r, theme.g, theme.b, scale)
    elseif theme.mode == "PULSE" then
        overlay:Show()
        StartOverlayAnimation(overlay, "PULSE", theme.r, theme.g, theme.b, scale)
    else
        ApplySubtleStyle(overlay, theme.r, theme.g, theme.b, scale, nil)
        overlay:Show()
    end

    if Dropit.db and Dropit.db.showCornerTags == true and tagText and tagText ~= "" then
        overlay.badgeText:SetText(tagText)
        overlay.badgeText:SetTextColor(tagR or theme.r, tagG or theme.g, tagB or theme.b, 1)
        overlay.badgeBg:SetWidth(#tagText >= 2 and 20 or 13)
        overlay.badgeBg:Show()
        overlay.badgeText:Show()
    end
end

function BagOverlay:CreatePreviewOverlay(parentIconFrame)
    return GetOrCreateSlotOverlay(parentIconFrame)
end

-- Supports Ctrl+Shift+LeftClick everywhere, PLUS single-hand Alt+LeftClick outside the Auction House
-- (so Alt+Click never conflicts with Auctionator / TSM posting or searching at the Auction House).
local function IsBagLockClickModifier()
    if IsControlKeyDown and IsControlKeyDown() and IsShiftKeyDown and IsShiftKeyDown() then
        return true
    end
    if IsAltKeyDown and IsAltKeyDown()
        and not (IsControlKeyDown and IsControlKeyDown())
        and not (IsShiftKeyDown and IsShiftKeyDown())
        and not (Dropit.IsAuctionHouseVisible and Dropit:IsAuctionHouseVisible())
    then
        return true
    end
    return false
end

-- Hook Ctrl+Shift+LeftClick / Alt+LeftClick on Blizzard bag buttons to lock/unlock items safely
local function EnsureButtonClickHook(itemButton)
    if not itemButton or hookedButtons[itemButton] or not itemButton.HookScript then
        return
    end
    hookedButtons[itemButton] = true

    local dressUpWasOpen = false
    local stackSplitWasOpen = false

    itemButton:HookScript("PreClick", function(_, mouseButton)
        if mouseButton == "LeftButton" and IsBagLockClickModifier() then
            dressUpWasOpen = (DressUpFrame and DressUpFrame:IsShown()) == true
            stackSplitWasOpen = (StackSplitFrame and StackSplitFrame:IsShown()) == true
        else
            dressUpWasOpen = true
            stackSplitWasOpen = true
        end
    end)

    itemButton:HookScript("OnClick", function(self, mouseButton)
        if mouseButton ~= "LeftButton" then
            return
        end
        if not IsBagLockClickModifier() then
            return
        end
        if not self.GetBagID or not self.GetID then
            return
        end

        local bag = self:GetBagID()
        local slot = self:GetID()
        if bag == nil or slot == nil or not Dropit:IsPlayerBagIndex(bag) then
            return
        end

        local info = C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
        if not info or not info.itemID or Dropit.IsSecret(info.itemID) then
            return
        end

        Dropit:ToggleLockItem(info.itemID, (not Dropit.IsSecret(info.hyperlink)) and info.hyperlink or nil)

        if not (InCombatLockdown and InCombatLockdown()) then
            if not dressUpWasOpen and DressUpFrame and DressUpFrame:IsShown() then
                if HideUIPanel then HideUIPanel(DressUpFrame) else DressUpFrame:Hide() end
            end
            if not stackSplitWasOpen and StackSplitFrame and StackSplitFrame:IsShown() then
                StackSplitFrame:Hide()
            end
        end
    end)
end

function BagOverlay:UpdateItemButton(itemButton)
    if not itemButton or not itemButton.GetBagID or not itemButton.GetID then
        return
    end

    EnsureButtonClickHook(itemButton)

    local bag = itemButton:GetBagID()
    local slot = itemButton:GetID()
    if bag == nil or slot == nil or not Dropit:IsPlayerBagIndex(bag) then
        local existing = slotOverlays[itemButton]
        if existing then
            StopOverlayAnimation(existing)
            existing:Hide()
        end
        return
    end

    local entry = Dropit.Scanner and Dropit.Scanner:GetSlotEntry(bag, slot)
    if not entry and Dropit.Scanner then
        entry = Dropit.Scanner:ScanSlot(bag, slot, Dropit:IsMainBagIndex(bag))
    end

    if not entry then
        local existing = slotOverlays[itemButton]
        if existing then
            StopOverlayAnimation(existing)
            existing:Hide()
        end
        return
    end

    -- 1. User-locked item (Ctrl+Shift+Click)
    if entry.isUserLocked then
        local overlay = GetOrCreateSlotOverlay(itemButton)
        SyncOverlayLevel(overlay, itemButton)
        HideColorLayers(overlay)
        SetLockVisible(overlay, true)
        overlay:Show()
        return
    end

    -- 2. Hover highlight from Dropit window / LootSwap card
    if Dropit.state.hoveredBag == bag and Dropit.state.hoveredSlot == slot then
        local overlay = GetOrCreateSlotOverlay(itemButton)
        SyncOverlayLevel(overlay, itemButton)
        SetLockVisible(overlay, false)
        local c = Dropit.COLORS.DROP_HIGHLIGHT
        ApplySubtleStyle(overlay, c.r, c.g, c.b, 1.25, "!", nil, nil, nil, true)
        overlay:Show()
        return
    end

    local sellActive = Dropit:IsSellHelperVisible()
    local inSellVenue = (Dropit.state.merchantOpen or Dropit.state.auctionHouseOpen) and sellActive
    local dropRank = (Dropit:IsMainBagIndex(bag) and Dropit.Scanner)
        and Dropit.Scanner:GetDropHighlightRank(bag, slot) or nil

    -- 3. Low-bag-space (< threshold free slots): highlight cheapest stack(s) when NOT selling at Shop/AH
    if dropRank and not inSellVenue then
        local overlay = GetOrCreateSlotOverlay(itemButton)
        SyncOverlayLevel(overlay, itemButton)
        local theme = Dropit:GetDropTheme()
        local intensity = (dropRank == 1) and 0.95 or 0.60

        if sellActive and entry.pricing and entry.pricing.category ~= "NONE" then
            local sc = (entry.pricing.category == "AH") and Dropit:GetAHColor() or Dropit:GetVendorColor()
            self:ApplyDropThemeToOverlay(overlay, theme, intensity, sc.tag, sc.r, sc.g, sc.b)
        else
            self:ApplyDropThemeToOverlay(overlay, theme, intensity)
        end
        return
    end

    -- 4. Sell Helper colorizer (manual toggle OR auto-active in Shop / Auction House)
    if not sellActive then
        local existing = slotOverlays[itemButton]
        if existing then
            StopOverlayAnimation(existing)
            existing:Hide()
        end
        return
    end

    if not entry.pricing or entry.pricing.category == "NONE" then
        local existing = slotOverlays[itemButton]
        if existing then
            StopOverlayAnimation(existing)
            existing:Hide()
        end
        return
    end

    local overlay = GetOrCreateSlotOverlay(itemButton)
    SyncOverlayLevel(overlay, itemButton)
    SetLockVisible(overlay, false)

    local cat = entry.pricing.category
    local contextOrbit = (Dropit.db == nil) or (Dropit.db.contextOrbitAnimation ~= false)
    local allowOrbit = contextOrbit and (Dropit:GetRarityIndicatorStyle() ~= "CORNER_TAG")

    if cat == "AH" then
        local c = Dropit:GetAHColor()
        ApplySubtleStyle(overlay, c.r, c.g, c.b, 0.90, c.tag, nil, nil, nil, false, entry.quality or 1)
        overlay:Show()
        if allowOrbit and Dropit.state.auctionHouseOpen then
            StartOverlayAnimation(overlay, "ORBIT", c.r, c.g, c.b, 0.95)
        end
    elseif cat == "VENDOR" then
        local c = Dropit:GetVendorColor()
        ApplySubtleStyle(overlay, c.r, c.g, c.b, 0.85, c.tag, nil, nil, nil, false, entry.quality or 1)
        overlay:Show()
        if allowOrbit and Dropit.state.merchantOpen then
            StartOverlayAnimation(overlay, "ORBIT", c.r, c.g, c.b, 0.95)
        end
    else
        StopOverlayAnimation(overlay)
        overlay:Hide()
    end
end

function BagOverlay:UpdateContainerFrame(frame)
    if not frame or not frame:IsShown() then
        return
    end
    if frame.EnumerateValidItems then
        for _, itemButton in frame:EnumerateValidItems() do
            self:UpdateItemButton(itemButton)
        end
    end
end

function BagOverlay:UpdateAllBags()
    if ContainerFrameCombinedBags then
        self:UpdateContainerFrame(ContainerFrameCombinedBags)
    end

    if ContainerFrameContainer and ContainerFrameContainer.ContainerFrames then
        for _, frame in ipairs(ContainerFrameContainer.ContainerFrames) do
            self:UpdateContainerFrame(frame)
        end
    else
        for i = 1, 6 do
            local frame = _G["ContainerFrame" .. i]
            if frame then
                self:UpdateContainerFrame(frame)
            end
        end
    end

    if Baganator and Baganator.API and Baganator.API.RequestItemButtonsRefresh then
        pcall(Baganator.API.RequestItemButtonsRefresh)
    end

    self:UpdateAuctionatorSelling()
end

-- ============================================================
-- AUCTIONATOR SELLING TAB OVERLAYS
-- ============================================================
local function ExtractLocationBagSlot(loc)
    if type(loc) ~= "table" then
        return nil, nil
    end
    if loc.IsBagAndSlot and loc.GetBagAndSlot then
        local okValid, valid = pcall(loc.IsBagAndSlot, loc)
        if okValid and valid then
            local okPos, bag, slot = pcall(loc.GetBagAndSlot, loc)
            if okPos and bag ~= nil and slot ~= nil then
                return bag, slot
            end
        end
    end
    if loc.bagID ~= nil and loc.slotIndex ~= nil then
        return loc.bagID, loc.slotIndex
    end
    return nil, nil
end

local function FindScanEntryByItem(itemID, itemLink)
    local scan = Dropit.state and Dropit.state.lastScan
    if not scan or not scan.slotMap or not itemID then
        return nil
    end
    local fallback = nil
    for _, entry in pairs(scan.slotMap) do
        if entry.itemID == itemID then
            if itemLink and entry.itemLink == itemLink then
                return entry
            end
            if not fallback then
                fallback = entry
            end
        end
    end
    return fallback
end

local function ExtractAuctionatorItemData(btn, passedInfo)
    if not btn then
        return nil
    end
    if btn.IsShown and not btn:IsShown() then
        return nil
    end

    local info = passedInfo
        or auctionatorButtonInfo[btn]
        or btn.itemInfo
        or btn.info
        or btn.elementData
        or (btn.GetElementData and btn:GetElementData())
    if type(info) == "table" and not info.itemLink and not info.itemID and not info.itemKey then
        if type(info.itemInfo) == "table" then
            info = info.itemInfo
        elseif type(info.item) == "table" then
            info = info.item
        end
    end
    if type(info) ~= "table" then
        info = nil
    end

    if btn.Icon then
        if btn.Icon.IsShown and not btn.Icon:IsShown() then
            return nil
        end
        if btn.Icon.GetTexture and not btn.Icon:GetTexture() then
            return nil
        end
    end

    if not info and not btn.itemLink and not btn.itemID then
        return nil
    end

    local itemLink = (info and info.itemLink) or btn.itemLink
    if itemLink and Dropit.IsSecret(itemLink) then
        itemLink = nil
    end

    local itemID = (info and info.itemID)
        or (info and info.itemKey and info.itemKey.itemID)
        or btn.itemID
    if itemID and Dropit.IsSecret(itemID) then
        itemID = nil
    end
    if not itemID and itemLink then
        itemID = tonumber(tostring(itemLink):match("item:(%d+)"))
    end

    local bag, slot = nil, nil
    local hasAnyLocation = false
    local hasPlayerBagLocation = false

    local function considerLocation(loc)
        local b, s = ExtractLocationBagSlot(loc)
        if b ~= nil and s ~= nil then
            hasAnyLocation = true
            if Dropit:IsPlayerBagIndex(b) then
                hasPlayerBagLocation = true
                if bag == nil then
                    bag, slot = b, s
                end
            end
        end
    end

    if info then
        if info.location then
            considerLocation(info.location)
        end
        if type(info.locations) == "table" then
            for _, loc in ipairs(info.locations) do
                considerLocation(loc)
            end
        end
    end
    if bag == nil and btn.location then
        considerLocation(btn.location)
    end
    if bag == nil and btn.GetBagID and btn.GetID then
        local b, s = btn:GetBagID(), btn:GetID()
        if b ~= nil and s ~= nil then
            hasAnyLocation = true
            if Dropit:IsPlayerBagIndex(b) then
                hasPlayerBagLocation = true
                bag, slot = b, s
            end
        end
    end

    -- Skip items located solely outside player bags (e.g., Bank)
    if hasAnyLocation and not hasPlayerBagLocation then
        return nil
    end

    local count = (info and (info.count or info.quantity or info.stackCount)) or btn.count
    if count and Dropit.IsSecret(count) then
        count = nil
    end

    if (not itemID or not itemLink or not count) and bag ~= nil and slot ~= nil and C_Container and C_Container.GetContainerItemInfo then
        local cInfo = C_Container.GetContainerItemInfo(bag, slot)
        if cInfo then
            if not itemID and cInfo.itemID and not Dropit.IsSecret(cInfo.itemID) then
                itemID = cInfo.itemID
            end
            if not itemLink and cInfo.hyperlink and not Dropit.IsSecret(cInfo.hyperlink) then
                itemLink = cInfo.hyperlink
            end
            if not count and cInfo.stackCount and not Dropit.IsSecret(cInfo.stackCount) then
                count = cInfo.stackCount
            end
        end
    end

    if not itemID then
        return nil
    end

    return {
        itemID = itemID,
        itemLink = itemLink,
        bag = bag,
        slot = slot,
        count = math.max(1, tonumber(count) or 1),
    }
end

local function HideAuctionatorOverlay(btn)
    local existing = slotOverlays[btn]
    if existing then
        StopOverlayAnimation(existing)
        existing:Hide()
    end
end

local function EnsureAuctionatorButtonHideHook(btn)
    if not btn or hookedAuctionatorButtons[btn] then
        return
    end
    hookedAuctionatorButtons[btn] = true
    if btn.HookScript then
        btn:HookScript("OnHide", function(self)
            HideAuctionatorOverlay(self)
        end)
    end
    if type(btn.SetItemInfo) == "function" and not hookedAuctionatorSetItemInfo[btn.SetItemInfo] and hooksecurefunc then
        hooksecurefunc(btn, "SetItemInfo", function(self, info)
            auctionatorButtonInfo[self] = info
            BagOverlay:UpdateAuctionatorButton(self, info)
        end)
        hookedAuctionatorSetItemInfo[btn.SetItemInfo] = true
    end
end

function BagOverlay:UpdateAuctionatorButton(btn, passedInfo)
    if not btn then
        return
    end
    if passedInfo ~= nil then
        auctionatorButtonInfo[btn] = passedInfo
    end

    EnsureAuctionatorButtonHideHook(btn)

    local data = ExtractAuctionatorItemData(btn, passedInfo)
    if not data or not data.itemID then
        HideAuctionatorOverlay(btn)
        return
    end

    -- 1. User-locked item (padlock in bottom-left, even if sell helper is toggled off)
    if Dropit:IsItemLocked(data.itemID) then
        local overlay = GetOrCreateSlotOverlay(btn)
        SyncOverlayLevel(overlay, btn)
        HideColorLayers(overlay)
        SetLockVisible(overlay, true)
        overlay:Show()
        return
    end

    -- 2. Only colorize when Sell Helper is visible (auto-active at AH by default)
    if not Dropit:IsSellHelperVisible() then
        HideAuctionatorOverlay(btn)
        return
    end

    local entry = nil
    if data.bag ~= nil and data.slot ~= nil and Dropit.Scanner then
        local slotEntry = Dropit.Scanner:GetSlotEntry(data.bag, data.slot)
        if slotEntry and slotEntry.itemID == data.itemID then
            entry = slotEntry
        end
    end
    if not entry then
        entry = FindScanEntryByItem(data.itemID, data.itemLink)
    end

    if entry and entry.questIntel and entry.questIntel.protect then
        HideAuctionatorOverlay(btn)
        return
    end

    local pricing = nil
    if entry and entry.pricing and entry.stackCount == data.count then
        pricing = entry.pricing
    elseif Dropit.Pricing then
        local quality, sellPrice, classID, subclassID, maxStack, itemName
        if entry then
            quality = entry.quality
            sellPrice = entry.vendorUnit
            classID = entry.classID
            subclassID = entry.subclassID
            maxStack = entry.maxStack
            itemName = entry.name
        else
            local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            if getInfo then
                local n, _, q, _, _, _, _, ms, _, _, sp, cID, scID = getInfo(data.itemLink or data.itemID)
                itemName, quality, maxStack, sellPrice, classID, subclassID = n, q, ms, sp, cID, scID
            end
        end

        if quality ~= nil then
            pricing = Dropit.Pricing:ClassifyItem({
                itemID = data.itemID,
                itemLink = data.itemLink or (entry and entry.itemLink),
                name = itemName,
                quality = quality,
                stackCount = data.count,
                maxStack = maxStack,
                vendorUnit = sellPrice or 0,
                isBound = (entry and entry.isBound) or false,
                classID = classID,
                subclassID = subclassID,
            })
        elseif entry and entry.pricing then
            pricing = entry.pricing
        end
    end

    if not pricing or pricing.category == "NONE" then
        HideAuctionatorOverlay(btn)
        return
    end

    local overlay = GetOrCreateSlotOverlay(btn)
    SyncOverlayLevel(overlay, btn)
    SetLockVisible(overlay, false)

    local contextOrbit = (Dropit.db == nil) or (Dropit.db.contextOrbitAnimation ~= false)
    local allowOrbit = contextOrbit and (Dropit:GetRarityIndicatorStyle() ~= "CORNER_TAG")
    local isAHOpen = Dropit:IsAuctionHouseVisible()

    local itemQuality = entry and entry.quality or nil
    if itemQuality == nil then
        local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if getInfo and (data.itemLink or data.itemID) then
            local _, _, q = getInfo(data.itemLink or data.itemID)
            itemQuality = q
        end
    end

    if pricing.category == "AH" then
        local c = Dropit:GetAHColor()
        ApplySubtleStyle(overlay, c.r, c.g, c.b, 0.90, c.tag, nil, nil, nil, false, itemQuality or 1)
        overlay:Show()
        if allowOrbit and isAHOpen then
            StartOverlayAnimation(overlay, "ORBIT", c.r, c.g, c.b, 0.95)
        end
    elseif pricing.category == "VENDOR" then
        local c = Dropit:GetVendorColor()
        ApplySubtleStyle(overlay, c.r, c.g, c.b, 0.85, c.tag, nil, nil, nil, false, itemQuality or 1)
        overlay:Show()
    else
        HideAuctionatorOverlay(btn)
    end
end

local function UpdateAuctionatorGroupFrame(groupFrame)
    if not groupFrame then
        return
    end
    if groupFrame.Icon or groupFrame.IconBorder or groupFrame.itemInfo or auctionatorButtonInfo[groupFrame] then
        BagOverlay:UpdateAuctionatorButton(groupFrame)
        return
    end

    local visited = {}
    if type(groupFrame.buttons) == "table" then
        for _, btn in ipairs(groupFrame.buttons) do
            if btn and not visited[btn] then
                visited[btn] = true
                BagOverlay:UpdateAuctionatorButton(btn)
            end
        end
    end
    if groupFrame.GetChildren then
        local children = { groupFrame:GetChildren() }
        for _, child in ipairs(children) do
            if child and not visited[child] then
                if child.Icon or child.IconBorder or child.EmptySlot or child.itemInfo or child.info or auctionatorButtonInfo[child] then
                    visited[child] = true
                    BagOverlay:UpdateAuctionatorButton(child)
                end
            end
        end
    end
end

function BagOverlay:UpdateAuctionatorSelling()
    self:HookAuctionatorSelling()

    local sellingFrame = _G.AuctionatorSellingFrame
    if not sellingFrame or not sellingFrame.BagListing then
        return
    end
    if sellingFrame.IsShown and not sellingFrame:IsShown() then
        return
    end

    local view = sellingFrame.BagListing.View
    local scrollBox = view and view.ScrollBox
    if not scrollBox then
        return
    end

    if scrollBox.ForEachFrame then
        scrollBox:ForEachFrame(function(groupFrame)
            UpdateAuctionatorGroupFrame(groupFrame)
        end)
    elseif scrollBox.GetFrames then
        local frames = scrollBox:GetFrames()
        if type(frames) == "table" then
            for _, groupFrame in ipairs(frames) do
                UpdateAuctionatorGroupFrame(groupFrame)
            end
        end
    elseif scrollBox.ScrollTarget and scrollBox.ScrollTarget.GetChildren then
        local children = { scrollBox.ScrollTarget:GetChildren() }
        for _, groupFrame in ipairs(children) do
            UpdateAuctionatorGroupFrame(groupFrame)
        end
    end
end

function BagOverlay:HookAuctionatorSelling()
    -- 1. Hook Auctionator's item button mixins so every populated/recycled slot updates immediately
    local mixinNames = {
        "AuctionatorGroupsViewItemMixin",
        "AuctionatorSellingBagItemMixin",
        "AuctionatorBagItemMixin",
    }
    for _, name in ipairs(mixinNames) do
        local mixin = _G[name]
        if type(mixin) == "table" and not auctionatorMixinsHooked[name] then
            auctionatorMixinsHooked[name] = true
            if type(mixin.SetItemInfo) == "function" and hooksecurefunc then
                hooksecurefunc(mixin, "SetItemInfo", function(btn, info)
                    auctionatorButtonInfo[btn] = info
                    BagOverlay:UpdateAuctionatorButton(btn, info)
                end)
                hookedAuctionatorSetItemInfo[mixin.SetItemInfo] = true
            end
            if type(mixin.Reset) == "function" and hooksecurefunc then
                hooksecurefunc(mixin, "Reset", function(btn)
                    auctionatorButtonInfo[btn] = nil
                    HideAuctionatorOverlay(btn)
                end)
            end
        end
    end

    -- 2. Hook AuctionatorSellingFrame & its ScrollBox (often created lazily on first AH open)
    local sellingFrame = _G.AuctionatorSellingFrame
    if not sellingFrame or auctionatorFrameHooked[sellingFrame] then
        return
    end
    auctionatorFrameHooked[sellingFrame] = true

    local function scheduleUpdate()
        BagOverlay:UpdateAuctionatorSelling()
        if C_Timer and C_Timer.After then
            C_Timer.After(0.05, function()
                BagOverlay:UpdateAuctionatorSelling()
            end)
        end
    end

    if sellingFrame.HookScript then
        sellingFrame:HookScript("OnShow", scheduleUpdate)
    end

    local bagListing = sellingFrame.BagListing
    if bagListing and bagListing.HookScript then
        bagListing:HookScript("OnShow", scheduleUpdate)
    end

    local view = bagListing and bagListing.View
    if view then
        if view.HookScript then
            view:HookScript("OnShow", scheduleUpdate)
        end
        if type(view.Update) == "function" and hooksecurefunc then
            hooksecurefunc(view, "Update", function()
                BagOverlay:UpdateAuctionatorSelling()
            end)
        end
        local scrollBox = view.ScrollBox
        if scrollBox then
            if scrollBox.RegisterCallback and ScrollBoxListMixin and ScrollBoxListMixin.Event and ScrollBoxListMixin.Event.OnUpdate then
                pcall(scrollBox.RegisterCallback, scrollBox, ScrollBoxListMixin.Event.OnUpdate, function()
                    BagOverlay:UpdateAuctionatorSelling()
                end, BagOverlay)
            end
            if type(scrollBox.Update) == "function" and hooksecurefunc then
                hooksecurefunc(scrollBox, "Update", function()
                    BagOverlay:UpdateAuctionatorSelling()
                end)
            end
        end
    end
end

-- ============================================================
-- MERCHANT / SHOP WINDOW OVERLAYS
-- ============================================================
local function GetMerchantSlotInfo(index)
    local buyPrice, stackCount = 0, 1
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(index)
        if type(info) == "table" then
            buyPrice = info.price or 0
            stackCount = info.stackCount or 1
        end
    elseif GetMerchantItemInfo then
        local _, _, price, quantity = GetMerchantItemInfo(index)
        buyPrice = price or 0
        stackCount = quantity or 1
    end
    local link = GetMerchantItemLink and GetMerchantItemLink(index) or nil
    return link, buyPrice, stackCount
end

function BagOverlay:UpdateMerchantFrame()
    if not MerchantFrame or not MerchantFrame:IsShown() then
        return
    end
    local perPage = MERCHANT_ITEMS_PER_PAGE or 10
    local selectedTab = MerchantFrame.selectedTab or 1
    local page = MerchantFrame.page or 1
    local showInShop = (Dropit.db == nil) or (Dropit.db.autoSellHelperAtMerchant ~= false) or Dropit.db.sellHelperActive

    for i = 1, perPage do
        local btn = _G["MerchantItem" .. i .. "ItemButton"]
        if btn then
            local overlay = slotOverlays[btn]
            if not showInShop or not btn:IsShown() then
                if overlay then
                    overlay:Hide()
                end
            elseif selectedTab == 1 then
                local index = ((page - 1) * perPage) + i
                local itemLink, buyPrice, stackCount = GetMerchantSlotInfo(index)
                local itemID = itemLink and not Dropit.IsSecret(itemLink) and tonumber(tostring(itemLink):match("item:(%d+)"))
                local highlighted = false

                if itemID and buyPrice > 0 and Dropit.Pricing then
                    local unitBuy = buyPrice / math.max(1, stackCount)
                    local ahUnit = Dropit.Pricing:GetAuctionPrice(itemLink, itemID)
                    if ahUnit and ahUnit > 0 then
                        local includeCut = (Dropit.db == nil) or (Dropit.db.includeAHCut ~= false)
                        local ahNet = ahUnit * (includeCut and 0.95 or 1.0)
                        local profitPct = (Dropit.db and Dropit.db.ahProfitPercent) or 10
                        local minProfit = (Dropit.db and Dropit.db.ahMinProfitCopper)
                        if minProfit == nil then minProfit = 20 end
                        local stackProfit = (ahNet - unitBuy) * math.max(1, stackCount)
                        if ahNet >= unitBuy * (1 + profitPct / 100) and stackProfit >= minProfit then
                            overlay = GetOrCreateSlotOverlay(btn)
                            SyncOverlayLevel(overlay, btn)
                            SetLockVisible(overlay, false)
                            local c = Dropit:GetAHColor()
                            local _, _, mQuality = (C_Item and C_Item.GetItemInfo or GetItemInfo)(itemLink)
                            ApplySubtleStyle(overlay, c.r, c.g, c.b, 0.90, c.tag, nil, nil, nil, false, mQuality or 1)
                            overlay:Show()
                            highlighted = true
                        end
                    end
                end

                if not highlighted and overlay then
                    overlay:Hide()
                end
            elseif selectedTab == 2 then
                local itemLink = GetBuybackItemLink and GetBuybackItemLink(i) or nil
                local itemID = itemLink and not Dropit.IsSecret(itemLink) and tonumber(tostring(itemLink):match("item:(%d+)"))
                local highlighted = false

                if itemID and Dropit.Pricing then
                    local _, _, _, quantity = GetBuybackItemInfo and GetBuybackItemInfo(i)
                    local _, _, quality, _, _, _, _, _, _, _, sellPrice, classID, subclassID =
                        (C_Item and C_Item.GetItemInfo or GetItemInfo)(itemLink)
                    local p = Dropit.Pricing:ClassifyItem({
                        itemID = itemID,
                        itemLink = itemLink,
                        quality = quality or 1,
                        stackCount = quantity or 1,
                        vendorUnit = sellPrice or 0,
                        isBound = false,
                        classID = classID,
                        subclassID = subclassID,
                    })
                    if p.category == "AH" or p.category == "VENDOR" then
                        overlay = GetOrCreateSlotOverlay(btn)
                        SyncOverlayLevel(overlay, btn)
                        SetLockVisible(overlay, false)
                        local c = (p.category == "AH") and Dropit:GetAHColor() or Dropit:GetVendorColor()
                        ApplySubtleStyle(overlay, c.r, c.g, c.b, 0.85, c.tag, nil, nil, nil, false, quality or 1)
                        overlay:Show()
                        highlighted = true
                    end
                end

                if not highlighted and overlay then
                    overlay:Hide()
                end
            else
                if overlay then
                    overlay:Hide()
                end
            end
        end
    end
end

local function SyncToggleButtonLayer(btn, parentFrame)
    if not btn or not parentFrame then
        return
    end
    local maxLevel = parentFrame:GetFrameLevel() or 1
    local subframes = {
        parentFrame.NineSlice,
        parentFrame.TitleContainer,
        parentFrame.CloseButton,
        parentFrame.PortraitContainer,
    }
    for _, sub in ipairs(subframes) do
        if sub and sub.GetFrameLevel then
            local lvl = sub:GetFrameLevel() or 0
            if lvl > maxLevel then
                maxLevel = lvl
            end
        end
    end
    if parentFrame.GetFrameStrata and btn.SetFrameStrata then
        local strata = parentFrame:GetFrameStrata()
        if strata then
            btn:SetFrameStrata(strata)
        end
    end
    btn:SetFrameLevel(maxLevel + 20)

    btn:ClearAllPoints()
    if parentFrame.CloseButton then
        btn:SetPoint("RIGHT", parentFrame.CloseButton, "LEFT", -4, 0)
    else
        btn:SetPoint("TOPRIGHT", parentFrame, "TOPRIGHT", -28, -4)
    end
    btn:Show()
end

local function StyleToggleButton(btn)
    local active = Dropit:IsSellHelperVisible()
    local isManual = Dropit.db and Dropit.db.sellHelperActive
    local ahC = Dropit:GetAHColor()
    local vC = Dropit:GetVendorColor()
    if active then
        btn:SetBackdropColor(0.08, 0.24, 0.38, 0.98)
        btn:SetBackdropBorderColor(ahC.r, ahC.g, ahC.b, 1.0)
        if isManual then
            btn.label:SetText(string.format("|c%sAH|r/|c%sV|r ON", ahC.hex, vC.hex))
        elseif Dropit.state.auctionHouseOpen then
            btn.label:SetText(string.format("|c%sAH|r", ahC.hex))
        else
            btn.label:SetText(string.format("|c%sShop|r", vC.hex))
        end
    else
        btn:SetBackdropColor(0.10, 0.10, 0.13, 0.92)
        btn:SetBackdropBorderColor(0.55, 0.55, 0.62, 0.95)
        btn.label:SetText("|cFFE6E6E6AH / V|r")
    end
end

function BagOverlay:UpdateToggleButtons()
    for _, btn in ipairs(toggleButtons) do
        if btn.dropitParent then
            SyncToggleButtonLayer(btn, btn.dropitParent)
        end
        StyleToggleButton(btn)
    end
end

function BagOverlay:CreateBagToggleButton(parentFrame)
    if not parentFrame or not CreateFrame then
        return nil
    end
    if buttonByParent[parentFrame] then
        SyncToggleButtonLayer(buttonByParent[parentFrame], parentFrame)
        return buttonByParent[parentFrame]
    end

    local btn = CreateFrame("Button", nil, parentFrame, "BackdropTemplate")
    btn.dropitParent = parentFrame
    btn:SetSize(58, 18)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    btn:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    label:SetPoint("CENTER", btn, "CENTER", 0, 0)
    btn.label = label

    btn:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            if Dropit.UI then
                Dropit.UI:ToggleManual()
            end
        else
            Dropit:ToggleSellHelper()
        end
    end)

    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("|cFFFFD100Dropit|r - Sell Helper", 1, 1, 1)
        local active = Dropit:IsSellHelperVisible()
        GameTooltip:AddDoubleLine("Status:", active and "|cFF33E66BON|r" or "|cFFFF6666OFF|r")
        GameTooltip:AddLine(" ")
        local pct = (Dropit.db and Dropit.db.ahProfitPercent) or 10
        local minCopper = (Dropit.db and Dropit.db.ahMinProfitCopper)
        if minCopper == nil then minCopper = 20 end
        local limit = (Dropit.db and Dropit.db.freeSlotThreshold) or 5
        local theme = Dropit:GetDropTheme()
        local ahC = Dropit:GetAHColor()
        local vC = Dropit:GetVendorColor()
        GameTooltip:AddLine(string.format("|c%s%s:|r Sell on AH (>= +%d%% and +%s profit)", ahC.hex, ahC.name, pct, Dropit:FormatMoney(minCopper)), 1, 1, 1, true)
        GameTooltip:AddLine(string.format("|c%s%s:|r Sell to Vendor (soulbound, poor, or low AH gain)", vC.hex, vC.name), 1, 1, 1, true)
        GameTooltip:AddLine(string.format("|cFFF24038Drop Highlight (%s):|r Cheapest stack (< %d free slots)", theme.name, limit), 1, 1, 1, true)
        GameTooltip:AddLine("|cFFFFD133Padlock (bottom-left):|r Locked via Ctrl+Shift+Click (excluded)", 1, 1, 1, true)
        GameTooltip:AddLine("|cFF999999Uncolored:|r Unsellable (Soul Shard, Quest item, etc.)", 1, 1, 1, true)
        GameTooltip:AddLine(" ")
        if Dropit.Pricing then
            GameTooltip:AddDoubleLine("AH Price Source:", Dropit.Pricing:GetActivePriceSourcesSummary(), 0.75, 0.75, 0.75, 1, 0.9, 0.5)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cFF33E66BLeft-Click:|r Toggle sell highlight ON / OFF", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("|cFF33E66BRight-Click:|r Open Dropit list & settings", 0.9, 0.9, 0.9)
        GameTooltip:AddLine("|cFF33E66BCtrl + Shift + Left-Click item:|r Lock / unlock item", 0.9, 0.9, 0.9)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    SyncToggleButtonLayer(btn, parentFrame)
    StyleToggleButton(btn)
    buttonByParent[parentFrame] = btn
    toggleButtons[#toggleButtons + 1] = btn
    return btn
end

function BagOverlay:HookContainerFrame(frame)
    if not frame or hookedFrames[frame] then
        return
    end
    hookedFrames[frame] = true

    if frame.UpdateItems then
        hooksecurefunc(frame, "UpdateItems", function(f)
            if f == ContainerFrameCombinedBags or (f.GetBagID and f:GetBagID() == 0) then
                BagOverlay:CreateBagToggleButton(f)
            end
            BagOverlay:UpdateToggleButtons()
            BagOverlay:UpdateContainerFrame(f)
        end)
    end
    if frame.HookScript then
        frame:HookScript("OnShow", function(f)
            if f == ContainerFrameCombinedBags or (f.GetBagID and f:GetBagID() == 0) then
                BagOverlay:CreateBagToggleButton(f)
            end
            BagOverlay:UpdateToggleButtons()
            if Dropit.Scanner then
                Dropit.Scanner:Refresh(false)
            else
                BagOverlay:UpdateContainerFrame(f)
            end
        end)
    end
end

function BagOverlay:RegisterBaganatorWidget()
    if not (Baganator and Baganator.API and Baganator.API.RegisterCornerWidget) then
        return
    end

    local function OnUpdateSell(widget, details)
        if not details or not details.itemID then
            return false
        end
        if details.bagID ~= nil and not Dropit:IsPlayerBagIndex(details.bagID) then
            return false
        end
        if Dropit:IsItemLocked(details.itemID) then
            return false
        end

        local sellActive = Dropit:IsSellHelperVisible()
        local dropRank = (details.bagID ~= nil and details.slotID ~= nil and Dropit:IsMainBagIndex(details.bagID) and Dropit.Scanner)
            and Dropit.Scanner:GetDropHighlightRank(details.bagID, details.slotID) or nil

        if dropRank and not sellActive then
            widget:SetText("DROP")
            widget:SetTextColor(Dropit.COLORS.DROP_LOW.r, Dropit.COLORS.DROP_LOW.g, Dropit.COLORS.DROP_LOW.b)
            return true
        end

        if not sellActive then
            return false
        end

        local entry = (details.bagID ~= nil and details.slotID ~= nil and Dropit.Scanner)
            and Dropit.Scanner:GetSlotEntry(details.bagID, details.slotID) or nil
        local pricing = entry and entry.pricing
        if not pricing and Dropit.Pricing then
            local _, _, quality, _, _, _, _, _, _, _, sellPrice, classID, subclassID =
                (C_Item and C_Item.GetItemInfo or GetItemInfo)(details.itemLink or details.itemID)
            if quality == nil then
                return nil
            end
            pricing = Dropit.Pricing:ClassifyItem({
                itemID = details.itemID,
                itemLink = details.itemLink,
                quality = quality,
                stackCount = details.itemCount or 1,
                vendorUnit = sellPrice or 0,
                isBound = details.isBound == true,
                classID = classID,
                subclassID = subclassID,
            })
        end

        if not pricing or pricing.category == "NONE" then
            return false
        end

        if pricing.category == "AH" then
            local c = Dropit:GetAHColor()
            widget:SetText("AH")
            widget:SetTextColor(c.r, c.g, c.b)
            return true
        elseif pricing.category == "VENDOR" then
            local c = Dropit:GetVendorColor()
            widget:SetText("V")
            widget:SetTextColor(c.r, c.g, c.b)
            return true
        end
        return false
    end

    local function CreateTextWidget(itemButton)
        local text = itemButton:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
        return text
    end

    pcall(Baganator.API.RegisterCornerWidget,
        "Dropit (AH / Vendor)",
        "dropit_sell_helper",
        OnUpdateSell,
        CreateTextWidget,
        { default_position = "top_left", priority = 10 }
    )

    local function OnUpdateLock(_, details)
        if not details or not details.itemID then return false end
        if details.bagID ~= nil and not Dropit:IsPlayerBagIndex(details.bagID) then return false end
        return Dropit:IsItemLocked(details.itemID)
    end

    local function CreateLockWidget(itemButton)
        local tex = itemButton:CreateTexture(nil, "OVERLAY")
        tex:SetSize(12, 12)
        ApplyLockTexture(tex)
        tex:SetVertexColor(1.0, 0.86, 0.25, 1.0)
        return tex
    end

    pcall(Baganator.API.RegisterCornerWidget,
        "Dropit (Lock Icon)",
        "dropit_lock_icon",
        OnUpdateLock,
        CreateLockWidget,
        { default_position = "bottom_left", priority = 10 }
    )
end

local function IsBankOwner(owner)
    local cur = owner
    for _ = 1, 8 do
        if not cur then
            break
        end
        if (BankFrame and cur == BankFrame)
            or (ReagentBankFrame and cur == ReagentBankFrame)
            or (AccountBankPanel and cur == AccountBankPanel)
        then
            return true
        end
        if cur.GetName then
            local ok, name = pcall(cur.GetName, cur)
            if ok and type(name) == "string" and string.lower(name):find("bank", 1, true) then
                return true
            end
        end
        cur = cur.GetParent and cur:GetParent() or nil
    end
    return false
end

local function ResolveBankEntry(owner, tooltip, data)
    if not owner then
        return nil
    end

    -- 1. Modern 12.0 BankPanel / Character & Warband Bank tab buttons
    if owner.GetBankTabID and owner.GetContainerSlotID and Dropit.Scanner then
        local bag = owner:GetBankTabID()
        local slot = owner:GetContainerSlotID()
        if bag ~= nil and slot ~= nil then
            local scanned = Dropit.Scanner:ScanSlot(bag, slot, false)
            if scanned then
                return scanned
            end
        end
    end

    -- 2. Bank bags (6..12) or BANK_CONTAINER (-1) / ReagentBank (-3) via GetBagID + GetID
    if owner.GetBagID and owner.GetID and Dropit.Scanner then
        local bag = owner:GetBagID()
        local slot = owner:GetID()
        if bag ~= nil and slot ~= nil and not Dropit:IsPlayerBagIndex(bag) then
            local scanned = Dropit.Scanner:ScanSlot(bag, slot, false)
            if scanned then
                return scanned
            end
        end
    end

    -- 3. Classic/Forever BankFrameItem1..28 main bank buttons
    if not owner.isBag and owner.GetID and Dropit.Scanner then
        local isClassicBankItem = (BankFrame and owner.GetParent and owner:GetParent() == BankFrame)
        if not isClassicBankItem and owner.GetName then
            local ok, name = pcall(owner.GetName, owner)
            if ok and type(name) == "string" and name:match("^BankFrameItem%d+$") then
                isClassicBankItem = true
            end
        end
        if isClassicBankItem then
            local slot = owner:GetID()
            if slot and slot > 0 then
                local bankBag = BANK_CONTAINER or (Enum and Enum.BagIndex and Enum.BagIndex.Bank) or -1
                local scanned = Dropit.Scanner:ScanSlot(bankBag, slot, false)
                if scanned then
                    return scanned
                end
            end
        end
    end

    -- 4. Fallback for any other Bank UI frame (combined/addon bank): evaluate from tooltip item data
    if IsBankOwner(owner) and data and data.id and not Dropit.IsSecret(data.id) then
        local itemID = data.id
        local itemLink = nil
        if tooltip and tooltip.GetItem then
            local _, link = tooltip:GetItem()
            if link and not Dropit.IsSecret(link) then
                itemLink = link
            end
        end
        local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if getInfo then
            local itemName, linkFromInfo, quality, _, _, _, _, maxStack, equipLoc, _, sellPrice, classID, subclassID, bindType =
                getInfo(itemLink or itemID)
            itemLink = itemLink or linkFromInfo
            if itemName then
                local count = (owner.count and tonumber(owner.count)) or 1
                if count < 1 then count = 1 end
                local questClassID = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
                local entry = {
                    bag = -1,
                    slot = 0,
                    isGeneralBag = false,
                    itemID = itemID,
                    itemLink = itemLink,
                    name = itemName,
                    quality = quality or 1,
                    maxStack = maxStack or 1,
                    equipLoc = equipLoc,
                    stackCount = count,
                    vendorUnit = sellPrice or 0,
                    isBound = (bindType == 1),
                    isUserLocked = Dropit:IsItemLocked(itemID),
                    isQuestItem = (classID == questClassID),
                    classID = classID,
                    subclassID = subclassID,
                }
                if Dropit.QuestIntel then
                    entry.questIntel = Dropit.QuestIntel:EvaluateItem(itemID, itemName, classID == questClassID, nil)
                end
                if Dropit.Pricing then
                    entry.pricing = Dropit.Pricing:ClassifyItem(entry)
                end
                return entry
            end
        end
    end

    return nil
end

function BagOverlay:HookTooltips()
    if tooltipHooked then
        return
    end
    if not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item) then
        return
    end
    tooltipHooked = true

    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if not (Dropit.db and Dropit.db.showTooltipInfo) then
            return
        end
        if tooltip ~= GameTooltip then
            return
        end
        if not data or not data.id or Dropit.IsSecret(data.id) then
            return
        end

        local owner = tooltip:GetOwner()
        local entry = nil
        local dropRank = nil
        if owner and owner.GetBagID and owner.GetID and Dropit.Scanner then
            local bag = owner:GetBagID()
            local slot = owner:GetID()
            if bag ~= nil and slot ~= nil and Dropit:IsPlayerBagIndex(bag) then
                entry = Dropit.Scanner:GetSlotEntry(bag, slot)
                if Dropit:IsMainBagIndex(bag) then
                    dropRank = Dropit.Scanner:GetDropHighlightRank(bag, slot)
                end
            end
        end

        if not entry and owner and Dropit.Scanner then
            local aData = ExtractAuctionatorItemData(owner)
            if aData then
                if aData.bag ~= nil and aData.slot ~= nil then
                    entry = Dropit.Scanner:GetSlotEntry(aData.bag, aData.slot)
                end
                if not entry and aData.itemID then
                    entry = FindScanEntryByItem(aData.itemID, aData.itemLink)
                end
            end
        end

        if not entry and owner then
            entry = ResolveBankEntry(owner, tooltip, data)
        end

        if not entry then
            return
        end

        if entry.isUserLocked then
            tooltip:AddLine(" ")
            tooltip:AddLine("|cFFFFD100Dropit:|r |cFFFFD133Locked (Ctrl+Shift+Click to unlock)|r")
            return
        end

        local qi = entry.questIntel
        local p = entry.pricing
        local hasPrice = (p ~= nil and p.category ~= "NONE")
        if not hasPrice and not qi then
            return
        end

        tooltip:AddLine(" ")

        if hasPrice then
            local ahC = Dropit:GetAHColor()
            local vC = Dropit:GetVendorColor()
            local recText
            if p.category == "AH" then
                recText = "|c" .. ahC.hex .. p.reason .. "|r"
            else
                recText = "|c" .. vC.hex .. p.reason .. "|r"
            end
            tooltip:AddDoubleLine("|cFFFFD100Dropit:|r", recText)
        elseif qi then
            local statusLabel
            if qi.canDrop then
                statusLabel = "|cFFF24038Safe to drop|r"
            elseif qi.state == "ACTIVE" or qi.state == "ACTIVE_GREY" or qi.state == "FUTURE" then
                statusLabel = "|cFFFFD100Has a use|r"
            elseif p and p.reason and p.reason ~= "Unsellable" then
                statusLabel = "|cFF999999Protected (" .. p.reason .. ")|r"
            else
                statusLabel = "|cFF999999Quest info|r"
            end
            tooltip:AddDoubleLine("|cFFFFD100Dropit:|r", statusLabel)
        end

        if qi and qi.tooltipText then
            local c = qi.tooltipColor or { 0.9, 0.9, 0.9 }
            tooltip:AddLine("  " .. qi.tooltipText, c[1], c[2], c[3], true)
        end

        if dropRank then
            if entry.isWorthlessQuestDrop then
                tooltip:AddLine("|cFFF24038Low bag space: leftover quest item - drop this first!|r")
            else
                tooltip:AddLine("|cFFF24038Low bag space: cheapest stack to drop!|r")
            end
        end

        if hasPrice then
            local stackStr = entry.stackCount > 1 and string.format(" (x%d)", entry.stackCount) or ""
            if p.vendorTotal > 0 then
                tooltip:AddDoubleLine("  Vendor" .. stackStr .. ":", Dropit:FormatMoney(p.vendorTotal), 0.75, 0.75, 0.75, 0.25, 0.95, 0.50)
            end
            if p.ahNetTotal and p.ahNetTotal > 0 then
                local ahLabel = "  AH Net" .. stackStr
                if p.ahSource then
                    ahLabel = ahLabel .. " (" .. p.ahSource .. ")"
                end
                tooltip:AddDoubleLine(ahLabel .. ":", Dropit:FormatMoney(p.ahNetTotal), 0.75, 0.75, 0.75, 0.30, 0.78, 1.0)
            end
            if p.ahExpiredCount and p.ahExpiredCount > 0 then
                local limit = (Dropit.db and Dropit.db.maxAHExpired)
                if limit == nil then limit = 2 end
                if p.ahExpiredForcedVendor then
                    tooltip:AddDoubleLine("  AH Expired:", string.format("%dx (switched to Vendor)", p.ahExpiredCount), 0.75, 0.75, 0.75, 1.0, 0.55, 0.20)
                elseif p.ahExpiredProtected then
                    tooltip:AddDoubleLine("  AH Expired:", string.format("%dx (Rare+ kept on AH)", p.ahExpiredCount), 0.75, 0.75, 0.75, 0.40, 0.78, 1.0)
                elseif limit > 0 then
                    tooltip:AddDoubleLine("  AH Expired:", string.format("%dx (Vendor at %dx)", p.ahExpiredCount, limit), 0.75, 0.75, 0.75, 1.0, 0.82, 0.25)
                else
                    tooltip:AddDoubleLine("  AH Expired:", string.format("%dx", p.ahExpiredCount), 0.75, 0.75, 0.75, 1.0, 0.82, 0.25)
                end
            end
        end
    end)
end

function BagOverlay:HookMerchantFrame()
    if merchantHooked then
        return
    end
    merchantHooked = true

    if MerchantFrame_Update then
        hooksecurefunc("MerchantFrame_Update", function()
            BagOverlay:UpdateMerchantFrame()
        end)
    end
    if MerchantFrame_UpdateMerchantInfo then
        hooksecurefunc("MerchantFrame_UpdateMerchantInfo", function()
            BagOverlay:UpdateMerchantFrame()
        end)
    end
    if MerchantFrame_UpdateBuybackInfo then
        hooksecurefunc("MerchantFrame_UpdateBuybackInfo", function()
            BagOverlay:UpdateMerchantFrame()
        end)
    end
end

function BagOverlay:Init()
    if ContainerFrameCombinedBags then
        self:HookContainerFrame(ContainerFrameCombinedBags)
        self:CreateBagToggleButton(ContainerFrameCombinedBags)
    end

    if ContainerFrameContainer and ContainerFrameContainer.ContainerFrames then
        for i, frame in ipairs(ContainerFrameContainer.ContainerFrames) do
            self:HookContainerFrame(frame)
            if i == 1 then
                self:CreateBagToggleButton(frame)
            end
        end
    end
    for i = 1, 6 do
        local frame = _G["ContainerFrame" .. i]
        if frame then
            self:HookContainerFrame(frame)
            if i == 1 then
                self:CreateBagToggleButton(frame)
            end
        end
    end

    self:HookMerchantFrame()
    self:HookAuctionatorSelling()
    self:RegisterBaganatorWidget()
    self:HookTooltips()
    self:UpdateToggleButtons()
end
