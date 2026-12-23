local _, ns = ...
local Dropit = ns.Dropit

local MerchantPanel = {}
Dropit.MerchantPanel = MerchantPanel

local PANEL_WIDTH = 352
local ROW_HEIGHT = 38
local ROW_GAP = 3
local ICON_SIZE = 32
local MAX_SELL_BATCH = 12
local CONFIRM_TIMEOUT = 4.0

local CONSUMABLE_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0
local REAGENT_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Reagent) or 5
local PROJECTILE_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Projectile) or 6
local TRADEGOODS_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
local CLOTH_TRADE_SUBCLASS = (Enum and Enum.ItemTradegoodsSubclass and Enum.ItemTradegoodsSubclass.Cloth) or 5

local CLOTH_ITEM_IDS = {
    [2589]  = true, -- Linen Cloth
    [2996]  = true, -- Bolt of Linen Cloth
    [2592]  = true, -- Wool Cloth
    [2997]  = true, -- Bolt of Woolen Cloth
    [4306]  = true, -- Silk Cloth
    [4305]  = true, -- Bolt of Silk Cloth
    [4338]  = true, -- Mageweave Cloth
    [4339]  = true, -- Bolt of Mageweave
    [14047] = true, -- Runecloth
    [14048] = true, -- Bolt of Runecloth
    [14256] = true, -- Felcloth
    [14342] = true, -- Mooncloth
}

local REAGENT_ITEM_IDS = {
    [17056] = true, -- Light Feather
    [17057] = true, -- Shiny Fish Scales
    [17058] = true, -- Fish Oil
    [17028] = true, -- Holy Candle
    [17029] = true, -- Sacred Candle
    [17030] = true, -- Ankh
    [17031] = true, -- Rune of Teleportation
    [17032] = true, -- Rune of Portals
    [17020] = true, -- Arcane Powder
    [17021] = true, -- Wild Berries
    [17026] = true, -- Wild Thornroot
    [17033] = true, -- Symbol of Divinity
    [21177] = true, -- Symbol of Kings
    [17034] = true, -- Maple Seed
    [17035] = true, -- Stranglethorn Seed
    [17036] = true, -- Ashwood Seed
    [17037] = true, -- Hornbeam Seed
    [17038] = true, -- Ironwood Seed
    [5565]  = true, -- Infernal Stone
    [16583] = true, -- Demonic Figurine
    [5140]  = true, -- Flash Powder
    [5530]  = true, -- Blinding Powder
}

local RARITY_RGB = {
    [0] = { 0.62, 0.62, 0.62 },
    [1] = { 0.90, 0.90, 0.90 },
    [2] = { 0.12, 1.00, 0.00 },
    [3] = { 0.00, 0.56, 1.00 },
    [4] = { 0.72, 0.28, 1.00 },
    [5] = { 1.00, 0.50, 0.00 },
}

local state = {
    items = {},
    selectedKeys = {},     -- [slotKey] = true when user checked an item (default: Select None!)
    selectedCount = 0,
    selectedCopper = 0,
    selectedHasUncommonPlus = false,
    armedSellAllUntil = 0,
    dismissedThisVisit = false,
}

local function GetNow()
    return (GetTime and GetTime()) or (time and time()) or 0
end

local function MakeSlotKey(entry)
    if not entry then
        return ""
    end
    return string.format("%d:%d:%d", entry.bag or -1, entry.slot or -1, entry.itemID or 0)
end

local function IsMerchantReady()
    return Dropit.state.merchantOpen == true
        or (MerchantFrame and MerchantFrame.IsShown and MerchantFrame:IsShown())
end

local function GetFilters()
    if Dropit.db then
        Dropit.db.merchantFilters = Dropit.db.merchantFilters or {}
        return Dropit.db.merchantFilters
    end
    return {}
end

function MerchantPanel:IsClothItem(entry)
    if not entry then
        return false
    end
    if entry.itemID and CLOTH_ITEM_IDS[entry.itemID] then
        return true
    end
    if entry.classID == TRADEGOODS_CLASS_ID then
        if entry.subclassID == CLOTH_TRADE_SUBCLASS then
            return true
        end
        if type(entry.name) == "string" and string.lower(entry.name):find("cloth", 1, true) then
            return true
        end
    end
    return false
end

function MerchantPanel:IsReagentItem(entry)
    if not entry then
        return false
    end
    if entry.classID == REAGENT_CLASS_ID then
        return true
    end
    if entry.itemID and REAGENT_ITEM_IDS[entry.itemID] then
        return true
    end
    if type(entry.name) == "string" then
        local lower = string.lower(entry.name)
        if lower:find("candle", 1, true)
            or lower:find("rune of ", 1, true)
            or lower:find("symbol of ", 1, true)
            or lower:find("fish oil", 1, true)
            or lower:find("fish scales", 1, true)
            or lower:find("light feather", 1, true)
        then
            return true
        end
    end
    return false
end

function MerchantPanel:IsAmmoItem(entry)
    if not entry then
        return false
    end
    if entry.classID == PROJECTILE_CLASS_ID then
        return true
    end
    if type(entry.name) == "string" then
        local lower = string.lower(entry.name)
        if lower:find("arrow", 1, true) or lower:find("bullet", 1, true) or lower:find("shot", 1, true) then
            return (entry.classID == PROJECTILE_CLASS_ID or entry.classID == nil)
        end
    end
    return false
end

function MerchantPanel:IsConsumableItem(entry)
    if not entry then
        return false
    end
    return entry.classID == CONSUMABLE_CLASS_ID
end

local function IsFilteredOut(entry)
    local f = GetFilters()
    if f.removeCloths and MerchantPanel:IsClothItem(entry) then
        return true
    end
    if f.removeReagents and MerchantPanel:IsReagentItem(entry) then
        return true
    end
    if f.removeAmmo and MerchantPanel:IsAmmoItem(entry) then
        return true
    end
    if f.removeConsumables and MerchantPanel:IsConsumableItem(entry) then
        return true
    end
    if f.removeTradeGoods and entry.classID == TRADEGOODS_CLASS_ID then
        return true
    end
    if f.removeUncommonPlus and (entry.quality or 1) >= 2 then
        return true
    end
    return false
end

local function IsEntrySelected(entry)
    return state.selectedKeys[MakeSlotKey(entry)] == true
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

local function ApplyVendorCursor(bag, slot)
    if ShowContainerSellCursor and bag ~= nil and slot ~= nil then
        pcall(ShowContainerSellCursor, bag, slot)
    elseif SetCursor then
        pcall(SetCursor, "BUY_CURSOR")
    end
end

local function ClearVendorCursor()
    if ResetCursor then
        pcall(ResetCursor)
    end
end

local function IsSlotStillMatching(entry)
    if not entry or entry.bag == nil or entry.slot == nil then
        return false
    end
    if not (C_Container and C_Container.GetContainerItemInfo) then
        return false
    end
    local info = C_Container.GetContainerItemInfo(entry.bag, entry.slot)
    if not info or info.itemID ~= entry.itemID or (info.stackCount or 1) ~= (entry.stackCount or 1) or info.isLocked then
        return false
    end
    return true
end

local function IsLockClick()
    if IsControlKeyDown and IsControlKeyDown() and IsShiftKeyDown and IsShiftKeyDown() then
        return true
    end
    if IsAltKeyDown and IsAltKeyDown()
        and not (IsControlKeyDown and IsControlKeyDown())
        and not (IsShiftKeyDown and IsShiftKeyDown())
    then
        return true
    end
    return false
end

local function GetDisplayAHTotal(entry)
    if not entry then
        return nil
    end
    local p = entry.pricing
    if p and p.ahNetTotal and p.ahNetTotal > 0 then
        return p.ahNetTotal
    end
    if Dropit.Pricing and Dropit.Pricing.GetAuctionPrice then
        local unitAH = Dropit.Pricing:GetAuctionPrice(entry.itemLink, entry.itemID)
        if unitAH and unitAH > 0 then
            local includeCut = (Dropit.db == nil) or (Dropit.db.includeAHCut ~= false)
            local netUnit = math.floor(unitAH * (includeCut and 0.95 or 1.0) + 0.5)
            return netUnit * math.max(1, entry.stackCount or 1)
        end
    end
    return nil
end

function MerchantPanel:RecalculateSelectionStats()
    local selCount = 0
    local selCopper = 0
    local selUncommon = false
    for _, entry in ipairs(state.items) do
        if IsEntrySelected(entry) then
            selCount = selCount + 1
            selCopper = selCopper + ((entry.pricing and entry.pricing.vendorTotal) or 0)
            if (entry.quality or 1) >= 2 then
                selUncommon = true
            end
        end
    end
    state.selectedCount = selCount
    state.selectedCopper = selCopper
    state.selectedHasUncommonPlus = selUncommon
    if self.frame and self.frame.summary then
        self.frame.summary:SetText(string.format("%d/%d selected  |cFF888888-|r  %s",
            selCount, #state.items, Dropit:FormatMoney(selCopper)))
    end
    self:UpdateSellAllButton()
end

function MerchantPanel:ToggleEntrySelection(entry)
    if not entry then
        return false
    end
    local key = MakeSlotKey(entry)
    if state.selectedKeys[key] then
        state.selectedKeys[key] = nil
    else
        state.selectedKeys[key] = true
    end
    state.armedSellAllUntil = 0
    self:RefreshRowStyles()
    self:RecalculateSelectionStats()
    return state.selectedKeys[key] == true
end

function MerchantPanel:SetAllSelected(selected)
    state.armedSellAllUntil = 0
    state.selectedKeys = {}
    if selected then
        for _, entry in ipairs(state.items) do
            state.selectedKeys[MakeSlotKey(entry)] = true
        end
    end
    self:RefreshRowStyles()
    self:RecalculateSelectionStats()
end

function MerchantPanel:SelectByMaxQuality(maxQuality)
    state.armedSellAllUntil = 0
    state.selectedKeys = {}
    for _, entry in ipairs(state.items) do
        if (entry.quality or 1) <= maxQuality then
            state.selectedKeys[MakeSlotKey(entry)] = true
        end
    end
    self:RefreshRowStyles()
    self:RecalculateSelectionStats()
end

function MerchantPanel:SellEntry(entry)
    if not entry or not IsMerchantReady() then
        return false
    end
    if not (C_Container and C_Container.UseContainerItem) then
        return false
    end
    if CursorHasItem and CursorHasItem() then
        Dropit:Print("|cFFFF4444Please clear your cursor before selling!|r")
        return false
    end
    if not IsSlotStillMatching(entry) then
        if Dropit.Scanner then
            Dropit.Scanner:Refresh(true)
        end
        return false
    end

    state.selectedKeys[MakeSlotKey(entry)] = nil
    C_Container.UseContainerItem(entry.bag, entry.slot)
    ClearHoverBagSlot()
    ClearVendorCursor()
    if Dropit.Scanner then
        Dropit.Scanner:Refresh(false)
    end
    return true
end

function MerchantPanel:SellAllSelected()
    if not IsMerchantReady() or state.selectedCount == 0 then
        return 0
    end
    if not (C_Container and C_Container.UseContainerItem) then
        return 0
    end
    if CursorHasItem and CursorHasItem() then
        Dropit:Print("|cFFFF4444Please clear your cursor before selling!|r")
        return 0
    end

    -- Safety: require 2-click confirm if any selected item is Uncommon+ (Green/Blue/Epic)
    local now = GetNow()
    if state.selectedHasUncommonPlus and now > (state.armedSellAllUntil or 0) then
        state.armedSellAllUntil = now + CONFIRM_TIMEOUT
        self:UpdateSellAllButton()
        if C_Timer and C_Timer.After then
            local expectedUntil = state.armedSellAllUntil
            C_Timer.After(CONFIRM_TIMEOUT + 0.05, function()
                if state.armedSellAllUntil == expectedUntil and GetNow() >= expectedUntil then
                    state.armedSellAllUntil = 0
                    MerchantPanel:UpdateSellAllButton()
                end
            end)
        end
        return 0
    end

    state.armedSellAllUntil = 0
    local soldCount = 0
    local soldCopper = 0

    for _, entry in ipairs(state.items) do
        if soldCount >= MAX_SELL_BATCH then
            break
        end
        if entry and IsEntrySelected(entry) and not Dropit:IsItemLocked(entry.itemID) and IsSlotStillMatching(entry) then
            state.selectedKeys[MakeSlotKey(entry)] = nil
            C_Container.UseContainerItem(entry.bag, entry.slot)
            soldCount = soldCount + 1
            soldCopper = soldCopper + ((entry.pricing and entry.pricing.vendorTotal) or 0)
        end
    end

    if soldCount > 0 then
        local remaining = math.max(0, state.selectedCount - soldCount)
        if remaining > 0 then
            Dropit:Print(string.format("Sold %d selected item(s) for %s (%d selected remaining - click again).",
                soldCount, Dropit:FormatMoney(soldCopper), remaining))
        else
            Dropit:Print(string.format("Sold %d selected item(s) for %s.",
                soldCount, Dropit:FormatMoney(soldCopper)))
        end
    end

    ClearHoverBagSlot()
    ClearVendorCursor()
    if Dropit.Scanner then
        Dropit.Scanner:Refresh(false)
    end
    return soldCount
end

function MerchantPanel:SellAllBatch()
    return self:SellAllSelected()
end

function MerchantPanel:UpdateSellAllButton()
    local f = self.frame
    if not f or not f.sellAllBtn then
        return
    end
    local count = state.selectedCount or 0
    local now = GetNow()
    if count == 0 then
        f.sellAllBtn.label:SetText("|cFF888888Sell All Selected (0)|r")
        f.sellAllBtn:SetBackdropColor(0.11, 0.11, 0.14, 0.90)
        f.sellAllBtn:SetBackdropBorderColor(0.26, 0.26, 0.32, 0.90)
        return
    end
    if state.selectedHasUncommonPlus and now <= (state.armedSellAllUntil or 0) then
        f.sellAllBtn.label:SetText("|cFFFF5544Confirm Sell Selected (" .. tostring(count) .. ")?|r")
        f.sellAllBtn:SetBackdropColor(0.42, 0.12, 0.10, 1.0)
        f.sellAllBtn:SetBackdropBorderColor(1.0, 0.30, 0.22, 1.0)
    else
        local label = count > MAX_SELL_BATCH
            and string.format("Sell Selected (%d/%d)", MAX_SELL_BATCH, count)
            or string.format("Sell All Selected (%d)", count)
        f.sellAllBtn.label:SetText("|cFFFFE866" .. label .. "|r")
        f.sellAllBtn:SetBackdropColor(0.22, 0.20, 0.08, 0.98)
        f.sellAllBtn:SetBackdropBorderColor(0.88, 0.76, 0.18, 0.95)
    end
end

local function ApplyRowVisualState(row)
    local entry = row.entry
    if not entry then
        return
    end
    local selected = IsEntrySelected(entry)
    local rc = RARITY_RGB[entry.quality or 1] or RARITY_RGB[1]
    local qHex = Dropit:GetQualityColorHex(entry.quality)

    -- Simulated native Blizzard rarity border underneath Dropit's Vendor overlay (so Top Fade / Outer Rarity match bags!)
    if row.baseRarityBorder then
        if (entry.quality or 1) >= 2 then
            row.baseRarityBorder:SetVertexColor(rc[1], rc[2], rc[3], 1.0)
            row.baseRarityBorder:Show()
        else
            row.baseRarityBorder:Hide()
        end
    end

    -- Apply Dropit's exact configured Shop Vendor overlay + animated orbit around every item icon!
    if Dropit.BagOverlay and Dropit.BagOverlay.CreatePreviewOverlay and Dropit.BagOverlay.ApplyVendorRowOverlay then
        if not row.bagOverlay then
            row.bagOverlay = Dropit.BagOverlay:CreatePreviewOverlay(row.iconFrame)
        end
        Dropit.BagOverlay:ApplyVendorRowOverlay(row.bagOverlay, entry.quality or 1, true)
    end

    -- Keep top-left checkbox cleanly above the icon overlay
    if row.bagOverlay and row.checkBox then
        row.checkBox:SetFrameLevel((row.bagOverlay:GetFrameLevel() or 5) + 4)
    end

    if selected then
        row:SetBackdropColor(0.14, 0.17, 0.12, 0.96)
        row:SetBackdropBorderColor(0.32, 0.85, 0.42, 0.98)
        if row.icon.SetDesaturated then row.icon:SetDesaturated(false) end
        if row.icon.SetAlpha then row.icon:SetAlpha(1.0) end
        row.checkBox:SetBackdropColor(0.06, 0.28, 0.12, 0.98)
        row.checkBox:SetBackdropBorderColor(0.28, 0.95, 0.45, 1.0)
        row.checkIcon:Show()
        local qtyStr = (entry.stackCount or 1) > 1 and (" |cFFCCCCCCx" .. tostring(entry.stackCount) .. "|r") or ""
        row.nameText:SetText("|c" .. qHex .. (entry.name or "?") .. "|r" .. qtyStr)
        if row.vendorText.SetAlpha then row.vendorText:SetAlpha(1.0) end
        if row.ahText.SetAlpha then row.ahText:SetAlpha(1.0) end
    else
        row:SetBackdropColor(0.09, 0.09, 0.12, 0.92)
        row:SetBackdropBorderColor(0.22, 0.22, 0.28, 0.92)
        if row.icon.SetDesaturated then row.icon:SetDesaturated(false) end
        if row.icon.SetAlpha then row.icon:SetAlpha(0.95) end
        row.checkBox:SetBackdropColor(0.06, 0.06, 0.09, 0.92)
        row.checkBox:SetBackdropBorderColor(0.45, 0.45, 0.52, 0.95)
        row.checkIcon:Hide()
        local qtyStr = (entry.stackCount or 1) > 1 and (" |cFFAAAAAAx" .. tostring(entry.stackCount) .. "|r") or ""
        row.nameText:SetText("|c" .. qHex .. (entry.name or "?") .. "|r" .. qtyStr)
        if row.vendorText.SetAlpha then row.vendorText:SetAlpha(0.90) end
        if row.ahText.SetAlpha then row.ahText:SetAlpha(0.85) end
    end
end

function MerchantPanel:RefreshRowStyles()
    local f = self.frame
    if not f or not f.rowButtons then
        return
    end
    for _, row in ipairs(f.rowButtons) do
        if row:IsShown() and row.entry then
            ApplyRowVisualState(row)
        end
    end
end

local function CreateItemRow(parent, width)
    local row = CreateFrame("Button", nil, parent, "BackdropTemplate")
    row:SetSize(width, ROW_HEIGHT)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    row:SetBackdropColor(0.09, 0.09, 0.12, 0.92)
    row:SetBackdropBorderColor(0.22, 0.22, 0.28, 0.92)

    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(row)
    hover:SetColorTexture(1.0, 0.94, 0.45, 0.10)

    local iconFrame = CreateFrame("Frame", nil, row)
    iconFrame:SetSize(ICON_SIZE, ICON_SIZE)
    iconFrame:SetPoint("LEFT", row, "LEFT", 5, 0)
    row.iconFrame = iconFrame

    local icon = iconFrame:CreateTexture(nil, "BACKGROUND")
    icon:SetAllPoints(iconFrame)
    if icon.SetTexCoord then
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    row.icon = icon

    local baseRarityBorder = iconFrame:CreateTexture(nil, "BORDER")
    baseRarityBorder:SetTexture("Interface\\Common\\WhiteIconFrame")
    baseRarityBorder:SetAllPoints(iconFrame)
    baseRarityBorder:Hide()
    row.baseRarityBorder = baseRarityBorder

    -- Top-left checkbox on the icon (Left-Click anywhere on row OR checkbox toggles selection!)
    local checkBox = CreateFrame("Button", nil, iconFrame, "BackdropTemplate")
    checkBox:SetSize(14, 14)
    checkBox:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", -2, 2)
    checkBox:SetFrameLevel((iconFrame:GetFrameLevel() or 2) + 12)
    checkBox:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    local checkIcon = checkBox:CreateTexture(nil, "OVERLAY")
    checkIcon:SetPoint("TOPLEFT", checkBox, "TOPLEFT", -1, 1)
    checkIcon:SetPoint("BOTTOMRIGHT", checkBox, "BOTTOMRIGHT", 1, -1)
    checkIcon:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    if checkIcon.SetTexCoord then
        checkIcon:SetTexCoord(0.14, 0.86, 0.14, 0.86)
    end
    checkIcon:SetVertexColor(0.25, 1.0, 0.45, 1.0)
    checkIcon:Hide()
    checkBox:SetScript("OnClick", function()
        if row.entry then
            MerchantPanel:ToggleEntrySelection(row.entry)
        end
    end)
    row.checkBox = checkBox
    row.checkIcon = checkIcon

    -- Vendor price (top-right) & AH price (bottom-right)
    local vendorText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    vendorText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "")
    vendorText:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -5)
    vendorText:SetJustifyH("RIGHT")
    row.vendorText = vendorText

    local ahText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ahText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "")
    ahText:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -6, 4)
    ahText:SetJustifyH("RIGHT")
    row.ahText = ahText

    -- Item name & reason (left of price column)
    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("TOPLEFT", iconFrame, "TOPRIGHT", 7, -2)
    nameText:SetPoint("RIGHT", row, "RIGHT", -104, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    row.nameText = nameText

    local subText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    subText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "")
    subText:SetPoint("BOTTOMLEFT", iconFrame, "BOTTOMRIGHT", 7, 1)
    subText:SetPoint("RIGHT", row, "RIGHT", -104, 0)
    subText:SetJustifyH("LEFT")
    subText:SetWordWrap(false)
    row.subText = subText

    row:SetScript("OnClick", function(self, mouseButton)
        local entry = self.entry
        if not entry then
            return
        end
        if mouseButton == "LeftButton" and IsLockClick() then
            Dropit:ToggleLockItem(entry.itemID, entry.itemLink)
            return
        end
        if mouseButton == "LeftButton" then
            MerchantPanel:ToggleEntrySelection(entry)
            return
        end
        if mouseButton == "RightButton" then
            MerchantPanel:SellEntry(entry)
            return
        end
    end)

    row:SetScript("OnEnter", function(self)
        local entry = self.entry
        if not entry then
            return
        end
        ApplyVendorCursor(entry.bag, entry.slot)
        Dropit.state.hoveredBag = entry.bag
        Dropit.state.hoveredSlot = entry.slot
        if Dropit.BagOverlay then
            Dropit.BagOverlay:UpdateAllBags()
        end
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if GameTooltip.SetBagItem and entry.bag ~= nil and entry.slot ~= nil then
                GameTooltip:SetBagItem(entry.bag, entry.slot)
            elseif entry.itemLink and GameTooltip.SetHyperlink then
                GameTooltip:SetHyperlink(entry.itemLink)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("|cFF33E66BLeft-Click:|r Select / Unselect   |cFFFFE866Right-Click:|r Sell now", 0.85, 0.85, 0.85)
            GameTooltip:AddLine("|cFFFFFFFFAlt-Click or Ctrl+Shift+Click:|r Lock permanently", 0.75, 0.75, 0.75)
            GameTooltip:Show()
        end
    end)

    row:SetScript("OnLeave", function()
        ClearVendorCursor()
        ClearHoverBagSlot()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    row:Hide()
    return row
end

local function CreateFilterChip(parent, width, labelText, filterKey)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, 19)
    btn:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })

    local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "")
    lbl:SetPoint("CENTER", btn, "CENTER", 0, 0)
    btn.label = lbl

    function btn:Refresh()
        local f = GetFilters()
        local on = f[filterKey] == true
        if on then
            self:SetBackdropColor(0.32, 0.16, 0.10, 0.98)
            self:SetBackdropBorderColor(1.0, 0.62, 0.20, 1.0)
            self.label:SetText("|cFFFFD166[x] " .. labelText .. "|r")
        else
            self:SetBackdropColor(0.12, 0.12, 0.16, 0.95)
            self:SetBackdropBorderColor(0.28, 0.28, 0.34, 0.95)
            self.label:SetText("|cFFB8B8C0[ ] " .. labelText .. "|r")
        end
    end

    btn:SetScript("OnClick", function()
        local f = GetFilters()
        f[filterKey] = not (f[filterKey] == true)
        btn:Refresh()
        MerchantPanel:Update(Dropit.state.lastScan)
    end)

    btn:Refresh()
    return btn
end

local function CreateHeaderMiniBtn(parent, width, text, bgR, bgG, bgB, edgeR, edgeG, edgeB, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width, 16)
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    b:SetBackdropColor(bgR, bgG, bgB, 0.95)
    b:SetBackdropBorderColor(edgeR, edgeG, edgeB, 0.95)
    local lbl = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "")
    lbl:SetPoint("CENTER", b, "CENTER", 0, 0)
    lbl:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

function MerchantPanel:AnchorToMerchant()
    local f = self.frame
    if not f then
        return
    end
    f:ClearAllPoints()
    if MerchantFrame then
        f:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 4, 0)
        local mh = (MerchantFrame.GetHeight and MerchantFrame:GetHeight()) or 444
        if mh < 320 then mh = 444 end
        f:SetHeight(mh)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 220, 0)
        f:SetHeight(444)
    end
end

function MerchantPanel:StopAllRowOverlays()
    if not self.frame or not self.frame.rowButtons or not Dropit.BagOverlay then
        return
    end
    for _, row in ipairs(self.frame.rowButtons) do
        if row.bagOverlay then
            Dropit.BagOverlay:StopRowOverlay(row.bagOverlay)
        end
    end
end

function MerchantPanel:BuildFrame()
    if self.frame or not CreateFrame then
        return
    end

    local parent = MerchantFrame or UIParent
    local f = CreateFrame("Frame", "DropitMerchantVendorPanel", parent, "BackdropTemplate")
    f:SetSize(PANEL_WIDTH, 444)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    f:SetBackdropColor(0.07, 0.07, 0.10, 0.96)
    f:SetBackdropBorderColor(0.32, 0.30, 0.22, 0.98)

    local header = CreateFrame("Frame", nil, f, "BackdropTemplate")
    header:SetHeight(44)
    header:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    header:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    header:SetBackdropColor(0.11, 0.11, 0.15, 1.0)

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", header, "TOPLEFT", 10, -6)
    title:SetText("|cFFFFD100Dropit|r  |cFFFFF033Vendor|r")

    local closeBtn = CreateFrame("Button", nil, header, "BackdropTemplate")
    closeBtn:SetSize(18, 18)
    closeBtn:SetPoint("TOPRIGHT", header, "TOPRIGHT", -6, -6)
    closeBtn:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    closeBtn:SetBackdropColor(0.18, 0.14, 0.16, 0.95)
    closeBtn:SetBackdropBorderColor(0.35, 0.30, 0.34, 0.95)
    local closeLbl = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    closeLbl:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
    closeLbl:SetText("x")
    closeBtn:SetScript("OnClick", function()
        state.dismissedThisVisit = true
        ClearVendorCursor()
        f:Hide()
    end)

    local summary = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summary:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 10, 5)
    summary:SetJustifyH("LEFT")
    f.summary = summary

    -- Quick Select All / Grey / None buttons
    local noneBtn = CreateHeaderMiniBtn(header, 38, "None", 0.16, 0.12, 0.12, 0.38, 0.25, 0.25, function()
        MerchantPanel:SetAllSelected(false)
    end)
    noneBtn:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -6, 4)

    local greyBtn = CreateHeaderMiniBtn(header, 40, "|cFFCCCCCCGrey|r", 0.15, 0.15, 0.18, 0.38, 0.38, 0.44, function()
        MerchantPanel:SelectByMaxQuality(0)
    end)
    greyBtn:SetPoint("RIGHT", noneBtn, "LEFT", -4, 0)

    local allBtn = CreateHeaderMiniBtn(header, 56, "|cFF66FF88Select All|r", 0.10, 0.22, 0.13, 0.24, 0.48, 0.28, function()
        MerchantPanel:SetAllSelected(true)
    end)
    allBtn:SetPoint("RIGHT", greyBtn, "LEFT", -4, 0)

    -- 2-Row Exclude Filter Strip (Cloth, Reagents, Ammo / Food-Pots, Mats, Green+)
    local filterBar = CreateFrame("Frame", nil, f, "BackdropTemplate")
    filterBar:SetHeight(50)
    filterBar:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    filterBar:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)
    filterBar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    filterBar:SetBackdropColor(0.09, 0.09, 0.12, 1.0)

    local chipW = 108
    local chipGap = 6

    local chipCloth = CreateFilterChip(filterBar, chipW, "No Cloth", "removeCloths")
    chipCloth:SetPoint("TOPLEFT", filterBar, "TOPLEFT", 8, -4)

    local chipReagents = CreateFilterChip(filterBar, chipW, "No Reagents", "removeReagents")
    chipReagents:SetPoint("LEFT", chipCloth, "RIGHT", chipGap, 0)

    local chipAmmo = CreateFilterChip(filterBar, chipW, "No Ammo", "removeAmmo")
    chipAmmo:SetPoint("LEFT", chipReagents, "RIGHT", chipGap, 0)

    local chipFood = CreateFilterChip(filterBar, chipW, "No Food/Pots", "removeConsumables")
    chipFood:SetPoint("TOPLEFT", chipCloth, "BOTTOMLEFT", 0, -4)

    local chipMats = CreateFilterChip(filterBar, chipW, "No Mats", "removeTradeGoods")
    chipMats:SetPoint("LEFT", chipFood, "RIGHT", chipGap, 0)

    local chipGreen = CreateFilterChip(filterBar, chipW, "No Green+", "removeUncommonPlus")
    chipGreen:SetPoint("LEFT", chipMats, "RIGHT", chipGap, 0)

    f.filterChips = { chipCloth, chipReagents, chipAmmo, chipFood, chipMats, chipGreen }

    local filterLine = f:CreateTexture(nil, "ARTWORK")
    filterLine:SetColorTexture(1.0, 0.85, 0.20, 0.22)
    filterLine:SetPoint("TOPLEFT", filterBar, "BOTTOMLEFT", 0, 0)
    filterLine:SetPoint("TOPRIGHT", filterBar, "BOTTOMRIGHT", 0, 0)
    filterLine:SetHeight(1)

    -- Scrollable row list
    local scrollFrame = CreateFrame("ScrollFrame", "DropitMerchantVendorScroll", f, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", filterBar, "BOTTOMLEFT", 6, -6)
    scrollFrame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -24, 52)
    f.scrollFrame = scrollFrame

    local rowWidth = PANEL_WIDTH - 34
    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(rowWidth, 100)
    if scrollFrame.SetScrollChild then
        scrollFrame:SetScrollChild(scrollChild)
    end
    f.scrollChild = scrollChild
    f.rowWidth = rowWidth

    -- Bottom action area
    local footerLine = f:CreateTexture(nil, "ARTWORK")
    footerLine:SetColorTexture(1.0, 0.85, 0.20, 0.20)
    footerLine:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 8, 46)
    footerLine:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 46)
    footerLine:SetHeight(1)

    local sellAllBtn = CreateFrame("Button", nil, f, "BackdropTemplate")
    sellAllBtn:SetHeight(24)
    sellAllBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 18)
    sellAllBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 18)
    sellAllBtn:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    local sellLbl = sellAllBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sellLbl:SetPoint("CENTER", sellAllBtn, "CENTER", 0, 0)
    sellAllBtn.label = sellLbl
    sellAllBtn:SetScript("OnClick", function()
        MerchantPanel:SellAllSelected()
    end)
    f.sellAllBtn = sellAllBtn

    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "")
    hint:SetPoint("BOTTOM", f, "BOTTOM", 0, 5)
    hint:SetText("L-Click: Select  |  R-Click: Sell 1  |  Alt-Click: Lock")

    f:SetScript("OnHide", function()
        MerchantPanel:StopAllRowOverlays()
        ClearVendorCursor()
        ClearHoverBagSlot()
    end)

    f.rowButtons = {}
    f.slotButtons = f.rowButtons
    f:Hide()
    self.frame = f
    self:AnchorToMerchant()
end

function MerchantPanel:OnMerchantShow()
    state.dismissedThisVisit = false
    state.selectedKeys = {} -- Default: Select None!
    state.armedSellAllUntil = 0
    if not self.frame then
        self:BuildFrame()
    end
    self:AnchorToMerchant()
    self:Update(Dropit.state.lastScan)
end

function MerchantPanel:OnMerchantClosed()
    state.dismissedThisVisit = false
    state.selectedKeys = {}
    state.armedSellAllUntil = 0
    self:StopAllRowOverlays()
    ClearVendorCursor()
    if self.frame then
        self.frame:Hide()
    end
end

function MerchantPanel:Update(scan)
    local enabled = (Dropit.db == nil) or (Dropit.db.enabled ~= false and Dropit.db.enableMerchantPanel ~= false)
    if not enabled or not IsMerchantReady() or state.dismissedThisVisit then
        if self.frame then
            self.frame:Hide()
        end
        return
    end

    if not self.frame then
        self:BuildFrame()
    end
    local f = self.frame
    if not f then
        return
    end

    if f.filterChips then
        for _, chip in ipairs(f.filterChips) do
            chip:Refresh()
        end
    end

    scan = scan or Dropit.state.lastScan
    local raw = (scan and scan.sellVendor) or {}
    local list = {}
    local rawCount = 0

    for _, entry in ipairs(raw) do
        if entry and not entry.isUserLocked and not Dropit:IsItemLocked(entry.itemID) then
            rawCount = rawCount + 1
            if not IsFilteredOut(entry) then
                list[#list + 1] = entry
            end
        end
    end

    -- Sort: Descending by rarity (Epic -> Rare -> Uncommon -> Common -> Poor), then highest Vendor value, then name
    table.sort(list, function(a, b)
        local qa = a.quality or 1
        local qb = b.quality or 1
        if qa ~= qb then
            return qa > qb
        end
        local va = (a.pricing and a.pricing.vendorTotal) or 0
        local vb = (b.pricing and b.pricing.vendorTotal) or 0
        if va ~= vb then
            return va > vb
        end
        return (a.name or "") < (b.name or "")
    end)

    state.items = list

    if rawCount == 0 then
        self:StopAllRowOverlays()
        f:Hide()
        return
    end

    self:AnchorToMerchant()

    local rows = f.rowButtons
    for i, entry in ipairs(list) do
        local row = rows[i]
        if not row then
            row = CreateItemRow(f.scrollChild, f.rowWidth)
            rows[i] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", f.scrollChild, "TOPLEFT", 0, -((i - 1) * (ROW_HEIGHT + ROW_GAP)))

        row.entry = entry
        row.icon:SetTexture(entry.icon or 134400)

        local vTotal = (entry.pricing and entry.pricing.vendorTotal) or 0
        row.vendorText:SetText("|cFFFFF033V:|r " .. Dropit:FormatMoney(vTotal))

        local ahTotal = GetDisplayAHTotal(entry)
        if ahTotal and ahTotal > 0 then
            row.ahText:SetText("|cFF2EEBEBAH:|r " .. Dropit:FormatMoney(ahTotal))
        else
            row.ahText:SetText("|cFF666666AH: -|r")
        end

        local reason = (entry.pricing and entry.pricing.reason) or "Vendor"
        row.subText:SetText(reason)

        ApplyRowVisualState(row)
        row:Show()
    end

    for i = #list + 1, #rows do
        rows[i].entry = nil
        if rows[i].bagOverlay and Dropit.BagOverlay then
            Dropit.BagOverlay:StopRowOverlay(rows[i].bagOverlay)
        end
        rows[i]:Hide()
    end

    local contentH = math.max(ROW_HEIGHT, #list * (ROW_HEIGHT + ROW_GAP))
    f.scrollChild:SetHeight(contentH)

    self:RecalculateSelectionStats()
    f:Show()
end

function MerchantPanel:Init()
    self:BuildFrame()
end
