local _, ns = ...
local Dropit = ns.Dropit

local LootSwap = {}
Dropit.LootSwap = LootSwap

local CARD_WIDTH = 340
local CARD_HEIGHT = 178
local LOOT_TYPE_ITEM = (Enum and Enum.LootSlotType and Enum.LootSlotType.Item) or LOOT_SLOT_ITEM or 1
local CONFIRM_TIMEOUT = 5.0

local state = {
    lootOpen = false,
    dismissed = false,
    candidateIndex = 1,
    lootIndex = 1,
    armedKey = nil,
    armedUntil = 0,
    armedLeaveKey = nil,
    armedLeaveUntil = 0,
    currentPlan = nil,
    failedMoves = {},
    skippedLootSlots = {},
}

local QUALITY_NAMES = {
    [0] = "Poor",
    [1] = "Common",
    [2] = "Uncommon",
    [3] = "Rare",
    [4] = "Epic",
    [5] = "Legendary",
}

local function MakeSaverKey(sv)
    if not sv then return "" end
    return string.format("%s:%d:%d->%d:%d:%d",
        tostring(sv.kind or ""),
        tonumber(sv.fromBag) or -1,
        tonumber(sv.fromSlot) or -1,
        tonumber(sv.toBag) or -1,
        tonumber(sv.toSlot) or -1,
        tonumber(sv.itemID) or 0)
end

local function GetStaticItemInfo(spec)
    if C_Item and C_Item.GetItemInfo then
        return C_Item.GetItemInfo(spec)
    elseif GetItemInfo then
        return GetItemInfo(spec)
    end
    return nil
end

function LootSwap:ScanNonFittingLoot()
    local nonFitting = {}
    if not GetNumLootItems then
        return nonFitting
    end

    local numLoot = GetNumLootItems() or 0
    for slot = 1, numLoot do
        if not state.skippedLootSlots[slot] then
        local slotType = GetLootSlotType and GetLootSlotType(slot) or LOOT_TYPE_ITEM
        if slotType == LOOT_TYPE_ITEM then
            local icon, name, quantity, _, quality, locked, isQuestItem, questID = GetLootSlotInfo(slot)
            local link = GetLootSlotLink and GetLootSlotLink(slot) or nil
            if link and not Dropit.IsSecret(link) and not locked then
                local itemID = tonumber(tostring(link):match("item:(%d+)"))
                if itemID then
                    local qty = (type(quantity) == "number" and quantity > 0) and quantity or 1
                    local itemName, _, itemQuality, _, _, _, _, maxStack, equipLoc, itemTex, sellPrice,
                        classID, subclassID, bindType, _, _, isCraftingReagent = GetStaticItemInfo(link)

                    local fitsWithoutGeneral = Dropit.Scanner
                        and Dropit.Scanner:CanItemFitWithoutFreeGeneralSlot(itemID, link, qty, isCraftingReagent == true)
                        or false

                    if not fitsWithoutGeneral then
                        local q = quality
                        if q == nil then q = itemQuality or 1 end
                        local entry = {
                            lootSlot = slot,
                            itemID = itemID,
                            itemLink = link,
                            name = itemName or name or ("Item #" .. tostring(itemID)),
                            icon = icon or itemTex or 134400,
                            quality = q,
                            stackCount = qty,
                            maxStack = maxStack or 1,
                            vendorUnit = sellPrice or 0,
                            isBound = (bindType == 1),
                            isQuestItem = (isQuestItem == true) or (questID ~= nil),
                            classID = classID,
                            subclassID = subclassID,
                            equipLoc = equipLoc,
                        }
                        entry.pricing = Dropit.Pricing and Dropit.Pricing:ClassifyItem(entry) or {
                            category = "NONE",
                            effectiveTotal = (sellPrice or 0) * qty,
                            valueSource = "Vendor",
                            reason = "",
                        }
                        nonFitting[#nonFitting + 1] = entry
                    end
                end
            end
        end
        end
    end

    table.sort(nonFitting, function(a, b)
        if a.isQuestItem ~= b.isQuestItem then
            return a.isQuestItem == true
        end
        local va = (a.pricing and a.pricing.effectiveTotal) or 0
        local vb = (b.pricing and b.pricing.effectiveTotal) or 0
        if va ~= vb then
            return va > vb
        end
        return (a.quality or 1) > (b.quality or 1)
    end)

    return nonFitting
end

function LootSwap:BuildPlan()
    if not (Dropit.db and Dropit.db.enableLootSwap ~= false) then
        return nil
    end

    local scan = Dropit.Scanner and Dropit.Scanner:ScanAllBags()
    if not scan then
        return nil
    end

    local nonFitting = self:ScanNonFittingLoot()
    local needed = #nonFitting
    local free = scan.freeGeneralSlots or 0

    if needed == 0 or free >= needed then
        return nil
    end

    if state.lootIndex > needed then state.lootIndex = 1 end
    local targetLoot = nonFitting[state.lootIndex]

    -- 1. Zero-loss space savers ALWAYS come first (skip any transfer rejected by the server this session)
    local rawSavers = Dropit.Scanner:FindSpaceSavers()
    local savers = {}
    for _, sv in ipairs(rawSavers) do
        if not state.failedMoves[MakeSaverKey(sv)] then
            savers[#savers + 1] = sv
        end
    end
    if #savers > 0 then
        local saver = savers[1]
        return {
            kind = saver.kind,
            saver = saver,
            loot = targetLoot,
            slotsNeeded = needed - free,
            totalSavers = #savers,
        }
    end

    -- 2. Otherwise compare cheapest droppable bag candidate against incoming loot
    local candidates = scan.dropCandidates or {}
    if #candidates == 0 then
        return {
            kind = "NONE",
            loot = targetLoot,
            slotsNeeded = needed - free,
        }
    end

    if state.candidateIndex > #candidates then state.candidateIndex = 1 end
    local dropItem = candidates[state.candidateIndex]

    local lootVal = (targetLoot.pricing and targetLoot.pricing.effectiveTotal) or 0
    local dropVal = (dropItem.pricing and dropItem.pricing.effectiveTotal) or 0
    local delta = lootVal - dropVal

    local lootQuality = targetLoot.quality or 1
    local lootMissingAH = (not targetLoot.isBound)
        and (not targetLoot.pricing or not targetLoot.pricing.ahUnit or targetLoot.pricing.ahUnit <= 0)
    local isUnpricedValuable = (lootQuality >= 2) and lootMissingAH
    local isHighQualityLoot = (lootQuality >= 3)

    local verdictKind
    if targetLoot.isQuestItem then
        verdictKind = "QUEST"
    elseif delta > 0 then
        verdictKind = "WORTH"
    elseif delta == 0 then
        verdictKind = "EVEN"
    elseif isUnpricedValuable or isHighQualityLoot then
        verdictKind = "UNKNOWN_AH"
    else
        verdictKind = "LOSS"
    end

    return {
        kind = "SWAP",
        drop = dropItem,
        loot = targetLoot,
        delta = delta,
        verdictKind = verdictKind,
        lootMissingAH = lootMissingAH,
        candidateIndex = state.candidateIndex,
        candidateCount = #candidates,
        slotsNeeded = needed - free,
    }
end

local function SetBagHighlight(bag, slot)
    if Dropit.state.hoveredBag == bag and Dropit.state.hoveredSlot == slot then
        return
    end
    Dropit.state.hoveredBag = bag
    Dropit.state.hoveredSlot = slot
    if Dropit.BagOverlay then
        Dropit.BagOverlay:UpdateAllBags()
    end
end

local function CreateActionButton(parent, width, height, text)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    btn:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    btn:SetBackdropColor(0.16, 0.16, 0.21, 0.96)
    btn:SetBackdropBorderColor(0.36, 0.36, 0.44, 0.95)

    local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("CENTER", btn, "CENTER", 0, 0)
    lbl:SetText(text or "")
    btn.label = lbl

    btn:SetScript("OnEnter", function(self)
        if not self._accent then
            self:SetBackdropColor(0.24, 0.24, 0.31, 1.0)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        if not self._accent then
            self:SetBackdropColor(0.16, 0.16, 0.21, 0.96)
        end
    end)
    return btn
end

local function CreateItemTile(parent)
    local tile = CreateFrame("Button", nil, parent, "BackdropTemplate")
    tile:SetSize(140, 66)
    tile:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    tile:SetBackdropColor(0.10, 0.10, 0.13, 0.92)
    tile:SetBackdropBorderColor(0.25, 0.25, 0.32, 0.95)

    local caption = tile:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    caption:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "")
    caption:SetPoint("TOPLEFT", tile, "TOPLEFT", 6, -4)
    tile.caption = caption

    local icon = tile:CreateTexture(nil, "ARTWORK")
    icon:SetSize(30, 30)
    icon:SetPoint("TOPLEFT", tile, "TOPLEFT", 6, -18)
    tile.icon = icon

    local countText = tile:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    countText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    countText:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, 0)
    tile.countText = countText

    local nameText = tile:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, 0)
    nameText:SetPoint("RIGHT", tile, "RIGHT", -5, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    tile.nameText = nameText

    local valText = tile:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "")
    valText:SetPoint("TOPLEFT", nameText, "BOTTOMLEFT", 0, -2)
    valText:SetPoint("RIGHT", tile, "RIGHT", -5, 0)
    valText:SetJustifyH("LEFT")
    tile.valText = valText

    local srcText = tile:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    srcText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "")
    srcText:SetPoint("BOTTOMLEFT", tile, "BOTTOMLEFT", 6, 3)
    srcText:SetPoint("RIGHT", tile, "RIGHT", -5, 3)
    srcText:SetJustifyH("LEFT")
    tile.srcText = srcText

    tile:SetScript("OnEnter", function(self)
        local item = self.item
        if not item then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if item.bag ~= nil and item.slot ~= nil and GameTooltip.SetBagItem then
            GameTooltip:SetBagItem(item.bag, item.slot)
        elseif item.itemLink then
            GameTooltip:SetHyperlink(item.itemLink)
        end
        GameTooltip:Show()
    end)
    tile:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    function tile:Bind(captionStr, item, subLabel)
        self.item = item
        self.caption:SetText(captionStr or "")
        if not item then
            self:Hide()
            return
        end
        self.icon:SetTexture(item.icon or 134400)
        if (item.stackCount or 1) > 1 then
            self.countText:SetText(tostring(item.stackCount))
            self.countText:Show()
        else
            self.countText:Hide()
        end
        local hex = Dropit:GetQualityColorHex(item.quality)
        self.nameText:SetText("|c" .. hex .. (item.name or "?") .. "|r")
        local p = item.pricing
        if item.isQuestItem then
            self.valText:SetText("|cFFFFD100Quest Item|r")
        elseif p then
            self.valText:SetText(Dropit:FormatMoney(p.effectiveTotal))
        else
            self.valText:SetText("")
        end
        self.srcText:SetText(subLabel or (p and p.valueSource) or "")
        self:Show()
    end

    return tile
end

function LootSwap:BuildFrame()
    if self.frame or not CreateFrame then
        return
    end

    local f = CreateFrame("Frame", "DropitLootSwapFrame", UIParent, "BackdropTemplate")
    f:SetSize(CARD_WIDTH, CARD_HEIGHT)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    f:SetBackdropColor(0.07, 0.07, 0.10, 0.96)
    f:SetBackdropBorderColor(0.32, 0.32, 0.40, 1.0)
    f:Hide()
    self.frame = f

    local header = CreateFrame("Frame", nil, f, "BackdropTemplate")
    header:SetHeight(24)
    header:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    header:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    header:SetBackdropColor(0.12, 0.12, 0.16, 1.0)

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("LEFT", header, "LEFT", 8, 0)
    title:SetText("|cFFFFD100Dropit|r - Bags Full")
    self.titleText = title

    local closeBtn = CreateActionButton(header, 20, 18, "X")
    closeBtn:SetPoint("RIGHT", header, "RIGHT", -3, 0)
    closeBtn:SetScript("OnClick", function()
        state.dismissed = true
        LootSwap:Hide()
    end)

    local verdict = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    verdict:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 10, -8)
    verdict:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", -10, -8)
    verdict:SetJustifyH("CENTER")
    self.verdictText = verdict

    local leftTile = CreateItemTile(f)
    leftTile:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -52)
    self.leftTile = leftTile

    local arrow = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    arrow:SetPoint("CENTER", f, "TOP", 0, -85)
    arrow:SetText("|cFFFFD100>>|r")
    self.arrowText = arrow

    local rightTile = CreateItemTile(f)
    rightTile:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -52)
    self.rightTile = rightTile

    local saverBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    saverBox:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -52)
    saverBox:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -52)
    saverBox:SetHeight(66)
    saverBox:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    saverBox:SetBackdropColor(0.08, 0.16, 0.11, 0.95)
    saverBox:SetBackdropBorderColor(0.20, 0.75, 0.40, 0.95)
    saverBox:Hide()
    self.saverBox = saverBox

    local saverIcon = saverBox:CreateTexture(nil, "ARTWORK")
    saverIcon:SetSize(34, 34)
    saverIcon:SetPoint("LEFT", saverBox, "LEFT", 10, 0)
    self.saverIcon = saverIcon

    local saverTitle = saverBox:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    saverTitle:SetPoint("TOPLEFT", saverIcon, "TOPRIGHT", 10, 0)
    saverTitle:SetPoint("RIGHT", saverBox, "RIGHT", -8, 0)
    saverTitle:SetJustifyH("LEFT")
    self.saverTitle = saverTitle

    local saverDetail = saverBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    saverDetail:SetPoint("TOPLEFT", saverTitle, "BOTTOMLEFT", 0, -4)
    saverDetail:SetPoint("RIGHT", saverBox, "RIGHT", -8, 0)
    saverDetail:SetJustifyH("LEFT")
    self.saverDetail = saverDetail

    local primaryBtn = CreateActionButton(f, 180, 24, "Drop & Loot")
    primaryBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 10)
    primaryBtn:SetScript("OnClick", function()
        LootSwap:ExecutePrimaryAction()
    end)
    self.primaryBtn = primaryBtn

    local secondaryBtn = CreateActionButton(f, 102, 24, "")
    secondaryBtn:SetPoint("LEFT", primaryBtn, "RIGHT", 6, 0)
    secondaryBtn:SetScript("OnClick", function()
        LootSwap:ExecuteSecondaryAction()
    end)
    secondaryBtn:Hide()
    self.secondaryBtn = secondaryBtn

    local nextBtn = CreateActionButton(f, 134, 24, "Next Bag Item")
    nextBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 10)
    nextBtn:SetScript("OnClick", function()
        LootSwap:CycleBagCandidate()
    end)
    self.nextBtn = nextBtn

    local subHint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    subHint:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "")
    subHint:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 39)
    subHint:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 39)
    subHint:SetJustifyH("CENTER")
    self.subHint = subHint
end

function LootSwap:AnchorToLootFrame()
    if not self.frame then return end
    self.frame:ClearAllPoints()
    if LootFrame and LootFrame:IsShown() then
        self.frame:SetPoint("TOPLEFT", LootFrame, "TOPRIGHT", 10, 0)
    else
        self.frame:SetPoint("CENTER", UIParent, "CENTER", 140, 60)
    end
end

function LootSwap:Hide()
    state.armedKey = nil
    state.armedLeaveKey = nil
    state.currentPlan = nil
    SetBagHighlight(nil, nil)
    if self.frame then
        self.frame:Hide()
    end
end

function LootSwap:CycleBagCandidate()
    local plan = state.currentPlan
    if plan and plan.kind == "SWAP" and (plan.candidateCount or 0) > 1 then
        state.candidateIndex = (state.candidateIndex % plan.candidateCount) + 1
        state.armedKey = nil
        state.armedLeaveKey = nil
        self:Refresh()
    end
end

function LootSwap:SkipCurrentLoot(requireConfirm)
    local plan = state.currentPlan
    if not plan or not plan.loot then
        self:Hide()
        return false
    end

    local l = plan.loot
    local leaveKey = string.format("leave:%d:%d", l.lootSlot or 0, l.itemID or 0)
    local now = GetTime and GetTime() or 0

    if requireConfirm and not (state.armedLeaveKey == leaveKey and now <= state.armedLeaveUntil) then
        state.armedLeaveKey = leaveKey
        state.armedLeaveUntil = now + CONFIRM_TIMEOUT
        state.armedKey = nil
        self:RenderPlan(plan)
        return false
    end

    state.armedLeaveKey = nil
    state.armedKey = nil
    if l.lootSlot then
        state.skippedLootSlots[l.lootSlot] = true
    end
    self:Refresh()
    return true
end

function LootSwap:ExecuteSwapDrop(plan)
    if not plan or plan.kind ~= "SWAP" or not plan.drop then
        return false
    end

    local d = plan.drop
    local key = string.format("%d:%d:%d:%d", d.bag, d.slot, d.itemID, d.stackCount)
    local now = GetTime and GetTime() or 0
    local needsConfirm = ((d.quality or 1) >= 2)
        or (d.pricing and d.pricing.category == "AH")
        or (plan.verdictKind == "LOSS")

    if needsConfirm and not (state.armedKey == key and now <= state.armedUntil) then
        state.armedKey = key
        state.armedUntil = now + CONFIRM_TIMEOUT
        state.armedLeaveKey = nil
        self:RenderPlan(plan)
        return false
    end

    state.armedKey = nil
    state.armedLeaveKey = nil
    if not (C_Container and C_Container.GetContainerItemInfo and C_Container.PickupContainerItem and DeleteCursorItem) then
        return false
    end
    local info = C_Container.GetContainerItemInfo(d.bag, d.slot)
    if not info or info.itemID ~= d.itemID or (info.stackCount or 1) ~= d.stackCount or info.isLocked then
        Dropit:Print("|cFFFFAA00Bag contents changed, refreshing...|r")
        self:Refresh()
        return false
    end

    C_Container.PickupContainerItem(d.bag, d.slot)
    if CursorHasItem and CursorHasItem() then
        DeleteCursorItem()
        Dropit:Print(string.format("Dropped %s%s to loot %s",
            d.itemLink or d.name,
            d.stackCount > 1 and (" x" .. d.stackCount) or "",
            plan.loot and (plan.loot.itemLink or plan.loot.name) or "loot"))

        local lootSlot = plan.loot and plan.loot.lootSlot
        if lootSlot and LootSlot then
            pcall(LootSlot, lootSlot)
        end
        return true
    end
    return false
end

function LootSwap:ExecuteSecondaryAction()
    local plan = state.currentPlan
    if not plan or plan.kind ~= "SWAP" then
        return false
    end
    if plan.verdictKind == "LOSS" then
        -- Secondary button in LOSS mode is "Drop Anyway" (2-click confirmed)
        return self:ExecuteSwapDrop(plan)
    elseif plan.verdictKind == "UNKNOWN_AH" then
        -- Secondary button in UNKNOWN_AH mode is "Leave Behind" (2-click confirmed so unpriced greens/blues aren't abandoned by accident!)
        return self:SkipCurrentLoot(true)
    else
        self:CycleBagCandidate()
        return true
    end
end

function LootSwap:ExecutePrimaryAction()
    local plan = state.currentPlan
    if not plan then return end

    if CursorHasItem and CursorHasItem() then
        Dropit:Print("|cFFFF4444Please clear your cursor first.|r")
        return false
    end

    if plan.kind == "COMBINE" or plan.kind == "MOVE" then
        local sv = plan.saver
        local svKey = MakeSaverKey(sv)
        if not (C_Container and C_Container.PickupContainerItem and C_Container.GetContainerItemInfo) then
            return false
        end
        local fromInfo = C_Container.GetContainerItemInfo(sv.fromBag, sv.fromSlot)
        if not fromInfo or fromInfo.itemID ~= sv.itemID or fromInfo.isLocked then
            self:Refresh()
            return false
        end
        local origItemID = fromInfo.itemID
        local origCount = fromInfo.stackCount or 1

        C_Container.PickupContainerItem(sv.fromBag, sv.fromSlot)
        if CursorHasItem and not CursorHasItem() then
            return false
        end
        C_Container.PickupContainerItem(sv.toBag, sv.toSlot)

        if CursorHasItem and CursorHasItem() then
            -- Put item safely back if the target container rejected it while leaving cursor held
            C_Container.PickupContainerItem(sv.fromBag, sv.fromSlot)
            if CursorHasItem and CursorHasItem() and ClearCursor then
                ClearCursor()
            end
            state.failedMoves[svKey] = true
            Dropit:Print(string.format("|cFFFFAA00Could not move %s into %s.|r",
                sv.itemLink or sv.name, sv.toBagName or "target bag"))
            self:Refresh()
            return false
        end

        local lootSlot = plan.loot and plan.loot.lootSlot
        local function verifyTransfer()
            local afterFrom = C_Container.GetContainerItemInfo(sv.fromBag, sv.fromSlot)
            local moved = (afterFrom == nil)
                or (afterFrom.itemID ~= origItemID)
                or ((afterFrom.stackCount or 1) < origCount)

            if not moved then
                state.failedMoves[svKey] = true
                if plan.kind == "COMBINE" then
                    Dropit:Print(string.format("|cFFFFAA00Could not combine %s.|r", sv.itemLink or sv.name))
                else
                    Dropit:Print(string.format("|cFFFFAA00Could not move %s into %s.|r",
                        sv.itemLink or sv.name, sv.toBagName or "target bag"))
                end
                LootSwap:Refresh()
                return false
            end

            if plan.kind == "COMBINE" then
                Dropit:Print(string.format("Combined %s (x%d + x%d -> x%d) - 1 slot freed!",
                    sv.itemLink or sv.name, sv.fromCount, sv.toCount, sv.mergedCount))
            else
                Dropit:Print(string.format("Moved %s -> %s - 1 slot freed!",
                    sv.itemLink or sv.name, sv.toBagName))
            end

            if lootSlot and LootSlot and state.lootOpen then
                pcall(LootSlot, lootSlot)
            end
            return true
        end

        if C_Timer and C_Timer.After then
            local result = true
            C_Timer.After(0.15, function()
                result = verifyTransfer()
            end)
            return result
        else
            return verifyTransfer()
        end
    end

    if plan.kind == "SWAP" and plan.drop then
        if plan.verdictKind == "LOSS" then
            -- Safe default for LOSS: skip the lower-value loot item and keep your better bag item!
            return self:SkipCurrentLoot(false)
        end
        return self:ExecuteSwapDrop(plan)
    end

    return false
end

function LootSwap:RenderPlan(plan)
    if not self.frame then
        self:BuildFrame()
    end
    if not self.frame then return end

    state.currentPlan = plan
    if not plan then
        self:Hide()
        return
    end

    self.titleText:SetText(string.format("|cFFFFD100Dropit|r - Bags Full (need %d slot%s)",
        plan.slotsNeeded, plan.slotsNeeded == 1 and "" or "s"))

    if plan.kind == "COMBINE" or plan.kind == "MOVE" then
        local sv = plan.saver
        self.leftTile:Hide()
        self.rightTile:Hide()
        self.arrowText:Hide()
        self.saverBox:Show()

        self.verdictText:SetText("|cFF33E66BNo items lost! Free 1 slot instantly:|r")
        self.saverIcon:SetTexture(sv.icon or 134400)
        local hex = Dropit:GetQualityColorHex(sv.quality)

        if plan.kind == "COMBINE" then
            self.saverTitle:SetText("Combine |c" .. hex .. (sv.name or "?") .. "|r")
            self.saverDetail:SetText(string.format("Merge partial stacks: x%d + x%d -> x%d", sv.fromCount, sv.toCount, sv.mergedCount))
            self.primaryBtn.label:SetText("|cFF33E66BCombine & Loot|r")
        else
            self.saverTitle:SetText("Move |c" .. hex .. (sv.name or "?") .. "|r")
            self.saverDetail:SetText(string.format("Move stack (x%d) into %s", sv.stackCount or 1, sv.toBagName or "Specialty Bag"))
            self.primaryBtn.label:SetText("|cFF33E66BMove & Loot|r")
        end

        self.primaryBtn._accent = true
        self.primaryBtn:SetWidth(320)
        self.primaryBtn:SetBackdropColor(0.08, 0.28, 0.15, 0.98)
        self.primaryBtn:SetBackdropBorderColor(0.20, 0.90, 0.42, 1.0)
        self.secondaryBtn:Hide()
        self.nextBtn:Hide()
        self.subHint:SetText("Zero-loss space saver found before dropping anything.")
        SetBagHighlight(sv.fromBag, sv.fromSlot)

    elseif plan.kind == "SWAP" then
        self.saverBox:Hide()
        self.leftTile:Show()
        self.rightTile:Show()
        self.arrowText:Show()

        local d = plan.drop
        local l = plan.loot
        local qName = QUALITY_NAMES[l.quality or 1] or "Valuable"
        local hasMoreCandidates = (plan.candidateCount or 0) > 1

        if plan.verdictKind == "QUEST" then
            self.verdictText:SetText("|cFF33E66BWorth making room (Quest Item)|r")
        elseif plan.verdictKind == "WORTH" then
            self.verdictText:SetText("|cFF33E66BWorth making room (+" .. Dropit:FormatMoney(plan.delta) .. ")|r")
        elseif plan.verdictKind == "EVEN" then
            self.verdictText:SetText("|cFFFFD100Even trade (0c difference)|r")
        elseif plan.verdictKind == "UNKNOWN_AH" then
            if plan.lootMissingAH then
                self.verdictText:SetText(string.format("|cFFFFB833%s loot (no AH price!) - Check first!|r", qName))
            else
                self.verdictText:SetText(string.format("|cFFFFB833%s loot - Verify before leaving!|r", qName))
            end
        else
            self.verdictText:SetText("|cFFF24038Not worth it (-" .. Dropit:FormatMoney(math.abs(plan.delta)) .. " loss)|r")
        end

        local dropSub = string.format("Bag %d | %s", d.bag + 1, d.isWorthlessQuestDrop and "Done Quest" or (d.pricing and d.pricing.valueSource or "Vendor"))
        local lootSub
        if l.isQuestItem then
            lootSub = "Quest"
        elseif plan.verdictKind == "UNKNOWN_AH" and plan.lootMissingAH then
            lootSub = "|cFFFFB833No AH data|r"
        else
            lootSub = (l.pricing and l.pricing.valueSource) or "Vendor"
        end
        self.leftTile:Bind("|cFFF24038DROP|r", d, dropSub)
        self.rightTile:Bind("|cFF33E66BLOOT|r", l, lootSub)

        local key = string.format("%d:%d:%d:%d", d.bag, d.slot, d.itemID, d.stackCount)
        local leaveKey = string.format("leave:%d:%d", l.lootSlot or 0, l.itemID or 0)
        local now = GetTime and GetTime() or 0
        local isArmedDrop = (state.armedKey == key and now <= state.armedUntil)
        local isArmedLeave = (state.armedLeaveKey == leaveKey and now <= state.armedLeaveUntil)

        if plan.verdictKind == "LOSS" then
            -- 3-button layout: [Skip Loot] [Drop Anyway] [Next Item >]
            self.primaryBtn._accent = true
            self.primaryBtn:SetWidth(hasMoreCandidates and 108 or 157)
            self.primaryBtn:SetBackdropColor(0.10, 0.24, 0.20, 0.98)
            self.primaryBtn:SetBackdropBorderColor(0.25, 0.80, 0.55, 1.0)
            self.primaryBtn.label:SetText(hasMoreCandidates and "|cFF33E66BSkip Loot|r" or "|cFF33E66BSkip Loot (Keep)|r")

            self.secondaryBtn._accent = true
            self.secondaryBtn:SetWidth(hasMoreCandidates and 102 or 157)
            self.secondaryBtn:Show()
            if isArmedDrop then
                self.secondaryBtn:SetBackdropColor(0.48, 0.10, 0.10, 1.0)
                self.secondaryBtn:SetBackdropBorderColor(1.0, 0.30, 0.25, 1.0)
                self.secondaryBtn.label:SetText("|cFFFFEE55Confirm Drop?|r")
                self.subHint:SetText("Click again to drop anyway (loses gold!).")
            else
                self.secondaryBtn:SetBackdropColor(0.24, 0.11, 0.11, 0.94)
                self.secondaryBtn:SetBackdropBorderColor(0.65, 0.26, 0.24, 0.92)
                self.secondaryBtn.label:SetText("|cFFDD8888Drop Anyway|r")
                self.subHint:SetText(string.format("Bag item is worth more (option %d/%d).",
                    plan.candidateIndex, plan.candidateCount))
            end

            if hasMoreCandidates then
                self.nextBtn._accent = false
                self.nextBtn:SetWidth(98)
                self.nextBtn:SetBackdropColor(0.16, 0.16, 0.21, 0.96)
                self.nextBtn:SetBackdropBorderColor(0.36, 0.36, 0.44, 0.95)
                self.nextBtn.label:SetText("Next Item >")
                self.nextBtn:Show()
            else
                self.nextBtn:Hide()
            end

        elseif plan.verdictKind == "UNKNOWN_AH" then
            -- 3-button layout: [Drop & Loot] [Leave Behind] [Next Item >]
            self.primaryBtn._accent = true
            self.primaryBtn:SetWidth(hasMoreCandidates and 108 or 157)
            if isArmedDrop then
                self.primaryBtn:SetBackdropColor(0.45, 0.10, 0.10, 1.0)
                self.primaryBtn:SetBackdropBorderColor(1.0, 0.30, 0.25, 1.0)
                self.primaryBtn.label:SetText("|cFFFFEE55Confirm Drop?|r")
            else
                self.primaryBtn:SetBackdropColor(0.12, 0.26, 0.18, 0.98)
                self.primaryBtn:SetBackdropBorderColor(0.30, 0.85, 0.45, 1.0)
                self.primaryBtn.label:SetText("Drop & Loot")
            end

            self.secondaryBtn._accent = true
            self.secondaryBtn:SetWidth(hasMoreCandidates and 102 or 157)
            self.secondaryBtn:Show()
            if isArmedLeave then
                self.secondaryBtn:SetBackdropColor(0.46, 0.26, 0.06, 1.0)
                self.secondaryBtn:SetBackdropBorderColor(1.0, 0.72, 0.20, 1.0)
                self.secondaryBtn.label:SetText("|cFFFFEE55Confirm Leave?|r")
                self.subHint:SetText(string.format("Sure you want to leave this %s item behind?", qName))
            else
                self.secondaryBtn:SetBackdropColor(0.22, 0.18, 0.10, 0.96)
                self.secondaryBtn:SetBackdropBorderColor(0.85, 0.62, 0.20, 0.95)
                self.secondaryBtn.label:SetText("|cFFFFCC55Leave Behind|r")
                if plan.lootMissingAH then
                    self.subHint:SetText("No AH price data - may sell for more on the Auction House!")
                else
                    self.subHint:SetText(string.format("%s item - check carefully before leaving behind!", qName))
                end
            end

            if hasMoreCandidates then
                self.nextBtn._accent = false
                self.nextBtn:SetWidth(98)
                self.nextBtn:SetBackdropColor(0.16, 0.16, 0.21, 0.96)
                self.nextBtn:SetBackdropBorderColor(0.36, 0.36, 0.44, 0.95)
                self.nextBtn.label:SetText("Next Item >")
                self.nextBtn:Show()
            else
                self.nextBtn:Hide()
            end

        else
            -- 2-button layout: [Drop & Loot] [Next Bag Item >]
            self.secondaryBtn:Hide()
            self.primaryBtn._accent = true
            self.primaryBtn:SetWidth(hasMoreCandidates and 180 or 320)
            if isArmedDrop then
                self.primaryBtn:SetBackdropColor(0.45, 0.10, 0.10, 1.0)
                self.primaryBtn:SetBackdropBorderColor(1.0, 0.30, 0.25, 1.0)
                self.primaryBtn.label:SetText("|cFFFFEE55Confirm Drop?|r")
                self.subHint:SetText("Click again to permanently destroy this stack.")
            else
                self.primaryBtn:SetBackdropColor(0.10, 0.26, 0.18, 0.98)
                self.primaryBtn:SetBackdropBorderColor(0.25, 0.85, 0.45, 1.0)
                self.primaryBtn.label:SetText("Drop & Loot")
                self.subHint:SetText(string.format("Option %d of %d cheapest bag stacks",
                    plan.candidateIndex, plan.candidateCount))
            end

            if hasMoreCandidates then
                self.nextBtn._accent = false
                self.nextBtn:SetWidth(134)
                self.nextBtn:SetBackdropColor(0.16, 0.16, 0.21, 0.96)
                self.nextBtn:SetBackdropBorderColor(0.36, 0.36, 0.44, 0.95)
                self.nextBtn.label:SetText("Next Bag Item >")
                self.nextBtn:Show()
            else
                self.nextBtn:Hide()
            end
        end

        SetBagHighlight(d.bag, d.slot)
    else
        self.saverBox:Hide()
        self.leftTile:Hide()
        self.rightTile:Hide()
        self.arrowText:Hide()
        self.verdictText:SetText("|cFFFFAA22No eligible items to drop (all protected/locked).|r")
        self.primaryBtn:Hide()
        self.secondaryBtn:Hide()
        self.nextBtn:Hide()
        self.subHint:SetText("Free a bag slot manually or unlock an item.")
    end

    if plan.kind ~= "NONE" then
        self.primaryBtn:Show()
    end

    if not self.frame:IsShown() then
        self:AnchorToLootFrame()
        self.frame:Show()
    end
end

function LootSwap:Refresh()
    if not state.lootOpen or state.dismissed then
        self:Hide()
        return
    end
    local plan = self:BuildPlan()
    if not plan then
        self:Hide()
        return
    end
    self:RenderPlan(plan)
end

function LootSwap:Init()
    if self.eventFrame or not CreateFrame then
        return
    end

    self:BuildFrame()

    local f = CreateFrame("Frame")
    self.eventFrame = f
    local events = {
        "LOOT_OPENED",
        "LOOT_SLOT_CLEARED",
        "LOOT_CLOSED",
        "BAG_UPDATE_DELAYED",
    }
    for _, ev in ipairs(events) do
        pcall(f.RegisterEvent, f, ev)
    end

    f:SetScript("OnEvent", function(_, event)
        if event == "LOOT_OPENED" then
            state.lootOpen = true
            state.dismissed = false
            state.candidateIndex = 1
            state.lootIndex = 1
            state.armedKey = nil
            state.armedLeaveKey = nil
            state.failedMoves = {}
            state.skippedLootSlots = {}
            if C_Timer and C_Timer.After then
                C_Timer.After(0.08, function()
                    LootSwap:Refresh()
                end)
            else
                LootSwap:Refresh()
            end
        elseif event == "LOOT_CLOSED" then
            state.lootOpen = false
            state.dismissed = false
            state.armedKey = nil
            state.armedLeaveKey = nil
            state.failedMoves = {}
            state.skippedLootSlots = {}
            LootSwap:Hide()
        elseif event == "LOOT_SLOT_CLEARED" or event == "BAG_UPDATE_DELAYED" then
            if state.lootOpen and not state.dismissed then
                LootSwap:Refresh()
            end
        end
    end)
end
