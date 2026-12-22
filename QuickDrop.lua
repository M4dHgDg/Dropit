local _, ns = ...
local Dropit = ns.Dropit

local QuickDrop = {}
Dropit.QuickDrop = QuickDrop

local BUTTON_SIZE = 40
local CONFIRM_TIMEOUT = 4.0

local state = {
    candidateIndex = 1,
    armedKey = nil,
    armedUntil = 0,
    previewMode = false,
    isDragging = false,
    currentCandidate = nil,
    candidateCount = 0,
    freeSlots = 0,
    totalSlots = 0,
}

local function GetNow()
    return (GetTime and GetTime()) or (time and time()) or 0
end

local function MakeCandidateKey(cand)
    if not cand then
        return nil
    end
    return string.format("%d:%d:%d:%d", cand.bag or -1, cand.slot or -1, cand.itemID or 0, cand.stackCount or 1)
end

local function IsArmedFor(cand)
    if not cand or not state.armedKey then
        return false
    end
    return state.armedKey == MakeCandidateKey(cand) and GetNow() <= (state.armedUntil or 0)
end

local function ClearHoverBagSlot()
    if Dropit.state.hoveredBag ~= nil or Dropit.state.hoveredSlot ~= nil then
        Dropit.state.hoveredBag = nil
        Dropit.state.hoveredSlot = nil
        if Dropit.BagOverlay then
            Dropit.BagOverlay:UpdateAllBags()
        end
    end
end

function QuickDrop:SavePosition()
    local btn = self.button
    if not btn or not Dropit.db then
        return
    end
    local point, _, relativePoint, x, y = btn:GetPoint(1)
    if point then
        Dropit.db.quickDropPos = {
            point = point,
            relativePoint = relativePoint or point,
            x = math.floor((x or 0) + 0.5),
            y = math.floor((y or 0) + 0.5),
        }
    end
end

function QuickDrop:RestorePosition()
    local btn = self.button
    if not btn then
        return
    end
    btn:ClearAllPoints()
    local pos = Dropit.db and Dropit.db.quickDropPos
    if type(pos) == "table" and pos.point then
        btn:SetPoint(pos.point, UIParent, pos.relativePoint or pos.point, pos.x or 0, pos.y or 0)
    else
        btn:SetPoint("CENTER", UIParent, "CENTER", 240, -120)
    end
end

function QuickDrop:ResetPosition()
    if Dropit.db then
        Dropit.db.quickDropPos = nil
    end
    self:RestorePosition()
end

function QuickDrop:Disarm()
    state.armedKey = nil
    state.armedUntil = 0
    self:UpdateVisuals()
end

function QuickDrop:IsPreviewActive()
    return state.previewMode == true
end

function QuickDrop:SetPreviewMode(enabled)
    state.previewMode = (enabled == true)
    state.armedKey = nil
    state.armedUntil = 0
    self:Update(Dropit.state.lastScan)
    if Dropit.SettingsPanel then
        Dropit.SettingsPanel:Refresh()
    end
end

function QuickDrop:TogglePreviewMode()
    self:SetPreviewMode(not state.previewMode)
    return state.previewMode
end

function QuickDrop:PopulateTooltip()
    local btn = self.button
    if not btn or not GameTooltip then
        return
    end
    GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()

    local cand = state.currentCandidate
    local armed = IsArmedFor(cand)
    local isPreviewOnly = state.previewMode and not (Dropit.state.lastScan and Dropit.state.lastScan.isLowBagSpace)

    if isPreviewOnly then
        GameTooltip:AddLine("|cFFFFD100Dropit — Quick Drop|r |cFF40B8FF(Move Preview)|r")
        GameTooltip:AddLine("Drag this button anywhere on your screen.", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("It will automatically appear only when bag space is low.", 0.70, 0.70, 0.70)
        GameTooltip:AddLine("Right-Click to exit preview mode.", 0.65, 0.85, 1.0)
        GameTooltip:Show()
        return
    end

    GameTooltip:AddLine("|cFFFFD100Bag space|r")
    local freeColor = (state.freeSlots <= 0) and "|cFFFF4444" or "|cFFFFAA33"
    GameTooltip:AddLine(string.format("Free slots: %s%d|r of %d", freeColor, state.freeSlots or 0, state.totalSlots or 0), 0.90, 0.90, 0.90)

    if cand then
        local qHex = Dropit:GetQualityColorHex(cand.quality)
        local itemName = cand.itemLink or ("|c" .. qHex .. "[" .. (cand.name or "?") .. "]|r")
        local qtyStr = (cand.stackCount or 1) > 1 and (" x" .. tostring(cand.stackCount)) or ""
        if cand.isWorthlessQuestDrop then
            local qDesc = (cand.questIntel and cand.questIntel.tooltipText) or "Leftover quest item"
            GameTooltip:AddLine("Safe to drop: " .. itemName .. qtyStr, 1, 0.85, 0.35)
            GameTooltip:AddLine("  " .. qDesc, 0.78, 0.78, 0.78)
        else
            local val = (cand.pricing and cand.pricing.effectiveTotal) or 0
            local src = (cand.pricing and cand.pricing.valueSource) or "Vendor"
            GameTooltip:AddLine(string.format("Cheapest item: %s%s (%s, %s)",
                itemName, qtyStr, Dropit:FormatMoney(val), src), 0.92, 0.92, 0.92)
        end

        GameTooltip:AddLine(" ")
        if armed then
            GameTooltip:AddLine("|cFFFF4444Click again now to DELETE this stack!|r")
        else
            GameTooltip:AddLine("Click twice to delete it.", 0.75, 0.75, 0.75)
        end
        if state.candidateCount > 1 then
            GameTooltip:AddLine(string.format("Right-Click for next item (%d/%d).",
                state.candidateIndex, state.candidateCount), 0.70, 0.70, 0.70)
        end
        GameTooltip:AddLine("Ctrl + Shift + Click to lock item.", 0.70, 0.70, 0.70)
    end
    GameTooltip:AddLine("Drag to move.", 0.60, 0.60, 0.60)
    GameTooltip:Show()
end

function QuickDrop:UpdateVisuals()
    local btn = self.button
    if not btn then
        return
    end

    local cand = state.currentCandidate
    local armed = IsArmedFor(cand)
    local isPreviewOnly = state.previewMode and not (Dropit.state.lastScan and Dropit.state.lastScan.isLowBagSpace)

    if cand then
        btn.icon:SetTexture(cand.icon or 134400)
        if (cand.stackCount or 1) > 1 then
            btn.countText:SetText(tostring(cand.stackCount))
            btn.countText:Show()
        else
            btn.countText:Hide()
        end
    else
        btn.icon:SetTexture(133633)
        btn.countText:Hide()
    end

    if isPreviewOnly then
        btn.freeText:SetText("MOVE")
        btn.freeText:SetTextColor(0.30, 0.82, 1.0)
        btn.freeBg:SetWidth(30)
        btn.freeBg:Show()
        btn.freeText:Show()
        btn.confirmOverlay:Hide()
        btn.confirmText:Hide()
        btn:SetBackdropBorderColor(0.25, 0.78, 1.0, 1.0)
        return
    end

    btn.freeText:SetText(tostring(state.freeSlots or 0))
    if (state.freeSlots or 0) <= 0 then
        btn.freeText:SetTextColor(1.0, 0.30, 0.25)
    else
        btn.freeText:SetTextColor(1.0, 0.78, 0.22)
    end
    btn.freeBg:SetWidth((state.freeSlots or 0) >= 10 and 18 or 13)
    btn.freeBg:Show()
    btn.freeText:Show()

    if armed then
        btn.confirmOverlay:Show()
        btn.confirmText:Show()
        btn:SetBackdropBorderColor(1.0, 0.22, 0.18, 1.0)
    else
        btn.confirmOverlay:Hide()
        btn.confirmText:Hide()
        btn:SetBackdropBorderColor(0.85, 0.26, 0.22, 0.95)
    end
end

function QuickDrop:ExecuteClick(mouseButton)
    if state.isDragging then
        return false
    end

    local isPreviewOnly = state.previewMode and not (Dropit.state.lastScan and Dropit.state.lastScan.isLowBagSpace)
    if isPreviewOnly then
        if mouseButton == "RightButton" then
            self:SetPreviewMode(false)
        end
        return false
    end

    local cand = state.currentCandidate
    if not cand then
        return false
    end

    -- Right-click cycles to the next cheapest item
    if mouseButton == "RightButton" then
        state.armedKey = nil
        state.armedUntil = 0
        if state.candidateCount > 1 then
            state.candidateIndex = (state.candidateIndex % state.candidateCount) + 1
            self:Update(Dropit.state.lastScan)
            if self.button and self.button.IsMouseOver and self.button:IsMouseOver() then
                self:PopulateTooltip()
            end
        end
        return false
    end

    if mouseButton ~= "LeftButton" then
        return false
    end

    -- Ctrl + Shift + Left-Click locks the item so Dropit won't suggest it again
    if IsControlKeyDown and IsControlKeyDown() and IsShiftKeyDown and IsShiftKeyDown() then
        state.armedKey = nil
        state.armedUntil = 0
        Dropit:ToggleLockItem(cand.itemID, cand.itemLink)
        return false
    end

    -- 2-click safety confirmation
    local key = MakeCandidateKey(cand)
    local now = GetNow()
    if not (state.armedKey == key and now <= (state.armedUntil or 0)) then
        state.armedKey = key
        state.armedUntil = now + CONFIRM_TIMEOUT
        self:UpdateVisuals()
        if self.button and self.button.IsMouseOver and self.button:IsMouseOver() then
            self:PopulateTooltip()
        end
        if C_Timer and C_Timer.After then
            local expectedKey = key
            local expectedUntil = state.armedUntil
            C_Timer.After(CONFIRM_TIMEOUT + 0.05, function()
                if state.armedKey == expectedKey and state.armedUntil == expectedUntil and GetNow() >= expectedUntil then
                    QuickDrop:Disarm()
                    if QuickDrop.button and QuickDrop.button.IsMouseOver and QuickDrop.button:IsMouseOver() then
                        QuickDrop:PopulateTooltip()
                    end
                end
            end)
        end
        return false
    end

    -- Second click confirmed: execute safe delete!
    state.armedKey = nil
    state.armedUntil = 0

    if CursorHasItem and CursorHasItem() then
        Dropit:Print("|cFFFF4444Please clear your cursor before deleting an item!|r")
        self:UpdateVisuals()
        return false
    end
    if not (C_Container and C_Container.GetContainerItemInfo and C_Container.PickupContainerItem and DeleteCursorItem) then
        self:UpdateVisuals()
        return false
    end

    local info = C_Container.GetContainerItemInfo(cand.bag, cand.slot)
    if not info or info.itemID ~= cand.itemID or (info.stackCount or 1) ~= (cand.stackCount or 1) or info.isLocked then
        Dropit:Print("|cFFFFAA00Bag contents changed, refreshing...|r")
        if Dropit.Scanner then
            Dropit.Scanner:Refresh(true)
        end
        return false
    end

    C_Container.PickupContainerItem(cand.bag, cand.slot)
    if CursorHasItem and CursorHasItem() then
        DeleteCursorItem()
        local qtyStr = (cand.stackCount or 1) > 1 and (" x" .. tostring(cand.stackCount)) or ""
        local valStr = ""
        if cand.pricing and (cand.pricing.effectiveTotal or 0) > 0 then
            valStr = " (" .. Dropit:FormatMoney(cand.pricing.effectiveTotal) .. ")"
        end
        Dropit:Print(string.format("Deleted %s%s%s.",
            cand.itemLink or cand.name or ("Item #" .. tostring(cand.itemID)),
            qtyStr,
            valStr))
        ClearHoverBagSlot()
        if Dropit.Scanner then
            Dropit.Scanner:Refresh(true)
        end
        return true
    end

    self:UpdateVisuals()
    return false
end

function QuickDrop:BuildButton()
    if self.button or not CreateFrame then
        return
    end

    local btn = CreateFrame("Button", "DropitQuickDropButton", UIParent, "BackdropTemplate")
    btn:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    btn:SetFrameStrata("MEDIUM")
    btn:SetClampedToScreen(true)
    btn:SetMovable(true)
    btn:EnableMouse(true)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")

    btn:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 2,
    })
    btn:SetBackdropColor(0.05, 0.05, 0.08, 0.95)
    btn:SetBackdropBorderColor(0.85, 0.26, 0.22, 0.95)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
    icon:SetTexture(133633)
    if icon.SetTexCoord then
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    btn.icon = icon

    -- Stack count (bottom-right)
    local countText = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    countText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    countText:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -3, 3)
    countText:SetJustifyH("RIGHT")
    countText:Hide()
    btn.countText = countText

    -- Free slot counter badge (top-left)
    local freeBg = btn:CreateTexture(nil, "OVERLAY", nil, 1)
    freeBg:SetColorTexture(0.04, 0.04, 0.07, 0.85)
    freeBg:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
    freeBg:SetSize(14, 12)
    btn.freeBg = freeBg

    local freeText = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    freeText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    freeText:SetPoint("CENTER", freeBg, "CENTER", 0, 0)
    btn.freeText = freeText

    -- Armed confirm red wash + "DEL?" overlay
    local confirmOverlay = btn:CreateTexture(nil, "OVERLAY", nil, 2)
    confirmOverlay:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
    confirmOverlay:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
    confirmOverlay:SetColorTexture(0.85, 0.10, 0.08, 0.55)
    confirmOverlay:Hide()
    btn.confirmOverlay = confirmOverlay

    local confirmText = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    confirmText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    confirmText:SetPoint("CENTER", btn, "CENTER", 0, 0)
    confirmText:SetText("|cFFFFFFFFDEL?|r")
    confirmText:Hide()
    btn.confirmText = confirmText

    btn:SetScript("OnDragStart", function(self)
        state.isDragging = true
        state.armedKey = nil
        state.armedUntil = 0
        self:StartMoving()
    end)
    btn:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        QuickDrop:SavePosition()
        if C_Timer and C_Timer.After then
            C_Timer.After(0.05, function()
                state.isDragging = false
            end)
        else
            state.isDragging = false
        end
    end)

    btn:SetScript("OnClick", function(_, mouseButton)
        QuickDrop:ExecuteClick(mouseButton)
    end)

    btn:SetScript("OnEnter", function()
        local cand = state.currentCandidate
        if cand and cand.bag ~= nil and cand.slot ~= nil then
            Dropit.state.hoveredBag = cand.bag
            Dropit.state.hoveredSlot = cand.slot
            if Dropit.BagOverlay then
                Dropit.BagOverlay:UpdateAllBags()
            end
        end
        QuickDrop:PopulateTooltip()
    end)

    btn:SetScript("OnLeave", function()
        ClearHoverBagSlot()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    btn:Hide()
    self.button = btn
    self:RestorePosition()
end

function QuickDrop:Update(scan)
    if not self.button then
        return
    end

    scan = scan or Dropit.state.lastScan
    local enabled = (Dropit.db == nil) or (Dropit.db.enabled ~= false and Dropit.db.enableQuickDrop ~= false)
    local inSellVenue = (Dropit.state.merchantOpen == true) or (Dropit.IsAuctionHouseVisible and Dropit:IsAuctionHouseVisible())

    if not enabled and not state.previewMode then
        state.currentCandidate = nil
        state.armedKey = nil
        self.button:Hide()
        return
    end

    local candidates = (scan and scan.dropCandidates) or {}
    state.freeSlots = (scan and scan.freeGeneralSlots) or 0
    state.totalSlots = (scan and scan.totalGeneralSlots) or 0
    state.candidateCount = #candidates

    local isLow = (scan and scan.isLowBagSpace == true)
    if not state.previewMode and (not isLow or inSellVenue or #candidates == 0) then
        state.candidateIndex = 1
        state.currentCandidate = nil
        state.armedKey = nil
        self.button:Hide()
        return
    end

    if #candidates == 0 then
        state.candidateIndex = 1
        state.currentCandidate = nil
    else
        if state.candidateIndex < 1 or state.candidateIndex > #candidates then
            state.candidateIndex = 1
        end
        state.currentCandidate = candidates[state.candidateIndex]
    end

    if state.armedKey and state.armedKey ~= MakeCandidateKey(state.currentCandidate) then
        state.armedKey = nil
        state.armedUntil = 0
    end

    self:UpdateVisuals()
    self.button:Show()
    if self.button.IsMouseOver and self.button:IsMouseOver() then
        self:PopulateTooltip()
    end
end

function QuickDrop:Init()
    self:BuildButton()
    if Dropit.state.lastScan then
        self:Update(Dropit.state.lastScan)
    end
end
