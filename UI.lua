local _, ns = ...
local Dropit = ns.Dropit

local UI = {}
Dropit.UI = UI

local FRAME_WIDTH = 340
local FRAME_HEIGHT = 465
local ROW_HEIGHT = 32
local VISIBLE_ROWS = 9

local STYLE_LABELS = {
    BOTH = "Style: |cFFFFD100Tint + Border|r",
    TINT = "Style: |cFFFFD100Tint Only|r",
    BORDER = "Style: |cFFFFD100Border Only|r",
}

local QUALITY_LABELS = {
    [0] = "|cFF9D9D9DMax: Poor|r",
    [1] = "|cFFFFFFFFMax: Common|r",
    [2] = "|cFF1EFF00Max: Uncommon|r",
    [3] = "|cFF0070DDMax: Rare|r",
}

local function ExecuteSafeDelete(bag, slot, expectedItemID, expectedStackCount, itemLink)
    if CursorHasItem and CursorHasItem() then
        Dropit:Print("|cFFFF4444Please clear your cursor before dropping an item!|r")
        return false
    end
    if not (C_Container and C_Container.GetContainerItemInfo and C_Container.PickupContainerItem and DeleteCursorItem) then
        return false
    end

    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info or info.itemID ~= expectedItemID or (info.stackCount or 1) ~= expectedStackCount then
        Dropit:Print("|cFFFFAA00Bag contents changed, refreshing...|r")
        if Dropit.Scanner then
            Dropit.Scanner:Refresh(true)
        end
        return false
    end
    if info.isLocked then
        Dropit:Print("|cFFFFAA00That item slot is currently locked.|r")
        return false
    end

    C_Container.PickupContainerItem(bag, slot)
    if CursorHasItem and CursorHasItem() then
        DeleteCursorItem()
        Dropit:Print(string.format("Dropped: %s%s",
            itemLink or ("Item #" .. tostring(expectedItemID)),
            expectedStackCount > 1 and (" x" .. tostring(expectedStackCount)) or ""))
        return true
    end
    return false
end

if StaticPopupDialogs then
    StaticPopupDialogs["DROPIT_CONFIRM_DELETE"] = {
        text = "Are you sure you want to delete this item?\n\n%s\n%s",
        button1 = "Delete",
        button2 = "Cancel",
        OnAccept = function(_, data)
            if data then
                ExecuteSafeDelete(data.bag, data.slot, data.itemID, data.stackCount, data.itemLink)
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
end

local function SetHoveredSlot(bag, slot)
    if Dropit.state.hoveredBag == bag and Dropit.state.hoveredSlot == slot then
        return
    end
    Dropit.state.hoveredBag = bag
    Dropit.state.hoveredSlot = slot
    if Dropit.BagOverlay then
        Dropit.BagOverlay:UpdateAllBags()
    end
end

local function CreateFlatButton(parent, width, height, text)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    btn:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    btn:SetBackdropColor(0.16, 0.16, 0.20, 0.95)
    btn:SetBackdropBorderColor(0.35, 0.35, 0.42, 0.9)

    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
    fs:SetText(text or "")
    btn.label = fs

    btn:SetScript("OnEnter", function(self)
        if not self.isActive then
            self:SetBackdropColor(0.24, 0.24, 0.30, 1.0)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        if not self.isActive then
            self:SetBackdropColor(0.16, 0.16, 0.20, 0.95)
        end
    end)

    return btn
end

function UI:Init()
    if self.frame or not CreateFrame then
        return
    end

    local f = CreateFrame("Frame", "DropitMainFrame", UIParent, "BackdropTemplate")
    f:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        if Dropit.db then
            Dropit.db.position = { point = point, relPoint = relPoint, x = x, y = y }
        end
    end)

    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    f:SetBackdropColor(0.07, 0.07, 0.09, 0.95)
    f:SetBackdropBorderColor(0.28, 0.28, 0.34, 1.0)

    self.frame = f
    self:ApplySavedPosition()

    local header = CreateFrame("Frame", nil, f, "BackdropTemplate")
    header:SetHeight(28)
    header:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    header:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    header:SetBackdropColor(0.12, 0.12, 0.16, 1.0)

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", header, "LEFT", 10, 0)
    title:SetText("|cFFFFD100Dropit|r")
    self.titleText = title

    local freeText = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    freeText:SetPoint("LEFT", title, "RIGHT", 10, 0)
    freeText:SetText("")
    self.freeSlotsText = freeText

    local closeBtn = CreateFlatButton(header, 22, 20, "X")
    closeBtn:SetPoint("RIGHT", header, "RIGHT", -4, 0)
    closeBtn:SetScript("OnClick", function()
        UI:HideFrame()
    end)

    local tabBar = CreateFrame("Frame", nil, f)
    tabBar:SetHeight(24)
    tabBar:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 6, -6)
    tabBar:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", -6, -6)

    self.tabs = {}
    local tabDefs = {
        { id = "DROP", label = "Drop List" },
        { id = "SELL", label = "Sell (AH/V)" },
        { id = "SETTINGS", label = "Settings" },
    }
    local tabWidth = math.floor((FRAME_WIDTH - 24) / #tabDefs)
    for i, def in ipairs(tabDefs) do
        local tb = CreateFlatButton(tabBar, tabWidth, 22, def.label)
        if i == 1 then
            tb:SetPoint("LEFT", tabBar, "LEFT", 0, 0)
        else
            tb:SetPoint("LEFT", self.tabs[i - 1], "RIGHT", 4, 0)
        end
        tb.tabId = def.id
        tb:SetScript("OnClick", function()
            UI:SelectTab(def.id)
        end)
        self.tabs[i] = tb
    end

    local content = CreateFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -6)
    content:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 6)
    self.content = content

    self:BuildDropTab(content)
    self:BuildSellTab(content)
    self:BuildSettingsTab(content)

    self.activeTab = "DROP"
    self:SelectTab("DROP")
    f:Hide()
end

function UI:ApplySavedPosition()
    if not self.frame then
        return
    end
    self.frame:ClearAllPoints()
    local pos = Dropit.db and Dropit.db.position
    if pos and pos.point and pos.x and pos.y then
        self.frame:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x, pos.y)
    else
        self.frame:SetPoint("RIGHT", UIParent, "RIGHT", -120, 40)
    end
end

function UI:ResetPosition()
    self:ApplySavedPosition()
end

function UI:SelectTab(tabId)
    self.activeTab = tabId
    for _, tb in ipairs(self.tabs) do
        if tb.tabId == tabId then
            tb.isActive = true
            tb:SetBackdropColor(0.28, 0.22, 0.05, 1.0)
            tb:SetBackdropBorderColor(1.0, 0.82, 0.0, 1.0)
            tb.label:SetTextColor(1.0, 0.86, 0.25)
        else
            tb.isActive = false
            tb:SetBackdropColor(0.14, 0.14, 0.18, 0.95)
            tb:SetBackdropBorderColor(0.30, 0.30, 0.36, 0.9)
            tb.label:SetTextColor(0.85, 0.85, 0.85)
        end
    end

    if self.dropPanel then self.dropPanel:SetShown(tabId == "DROP") end
    if self.sellPanel then self.sellPanel:SetShown(tabId == "SELL") end
    if self.settingsPanel then self.settingsPanel:SetShown(tabId == "SETTINGS") end

    if Dropit.state.lastScan then
        self:RefreshData(Dropit.state.lastScan)
    end
end

function UI:CreateScrollList(parent, topOffset, bottomOffset, rowBuilder)
    local container = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    container:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -topOffset)
    container:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, bottomOffset)
    container:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    container:SetBackdropColor(0.05, 0.05, 0.07, 0.9)
    container:SetBackdropBorderColor(0.22, 0.22, 0.28, 0.9)

    local state = {
        container = container,
        offset = 0,
        items = {},
        rows = {},
    }

    container:EnableMouseWheel(true)
    container:SetScript("OnMouseWheel", function(_, delta)
        local maxOffset = math.max(0, #state.items - VISIBLE_ROWS)
        state.offset = math.max(0, math.min(maxOffset, state.offset - delta))
        state:Render()
    end)

    for i = 1, VISIBLE_ROWS do
        local row = rowBuilder(container, i)
        row:SetPoint("TOPLEFT", container, "TOPLEFT", 4, -4 - ((i - 1) * ROW_HEIGHT))
        row:SetPoint("TOPRIGHT", container, "TOPRIGHT", -4, -4 - ((i - 1) * ROW_HEIGHT))
        row:SetHeight(ROW_HEIGHT - 2)
        row:Hide()
        state.rows[i] = row
    end

    local emptyText = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    emptyText:SetPoint("CENTER", container, "CENTER", 0, 0)
    emptyText:SetWidth(FRAME_WIDTH - 40)
    emptyText:SetJustifyH("CENTER")
    emptyText:Hide()
    state.emptyText = emptyText

    local scrollHint = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    scrollHint:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -6, 3)
    scrollHint:Hide()
    state.scrollHint = scrollHint

    function state:SetItems(items, emptyMessage)
        self.items = items or {}
        local maxOffset = math.max(0, #self.items - VISIBLE_ROWS)
        if self.offset > maxOffset then
            self.offset = maxOffset
        end
        self.emptyMessage = emptyMessage
        self:Render()
    end

    function state:Render()
        local count = #self.items
        if count == 0 then
            for i = 1, VISIBLE_ROWS do
                self.rows[i]:Hide()
            end
            self.emptyText:SetText(self.emptyMessage or "No items to display.")
            self.emptyText:Show()
            self.scrollHint:Hide()
            return
        end

        self.emptyText:Hide()
        for i = 1, VISIBLE_ROWS do
            local idx = self.offset + i
            local entry = self.items[idx]
            local row = self.rows[i]
            if entry then
                row:Bind(entry, idx)
                row:Show()
            else
                row:Hide()
            end
        end

        if count > VISIBLE_ROWS then
            self.scrollHint:SetText(string.format("%d-%d / %d (scroll)",
                self.offset + 1, math.min(count, self.offset + VISIBLE_ROWS), count))
            self.scrollHint:Show()
        else
            self.scrollHint:Hide()
        end
    end

    return state
end

function UI:BuildDropTab(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints(parent)
    self.dropPanel = panel

    local infoBar = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    infoBar:SetPoint("TOPLEFT", panel, "TOPLEFT", 2, -2)
    infoBar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -2, -2)
    infoBar:SetJustifyH("LEFT")
    infoBar:SetText("|cFFBBBBBBSorted by total stack value (cheapest first):|r")
    self.dropSubtitle = infoBar

    self.dropList = self:CreateScrollList(panel, 20, 22, function(container)
        local row = CreateFrame("Button", nil, container, "BackdropTemplate")
        row:RegisterForClicks("RightButtonUp")
        row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        row:SetBackdropColor(0.11, 0.11, 0.14, 0.85)

        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(24, 24)
        icon:SetPoint("LEFT", row, "LEFT", 4, 0)
        row.icon = icon

        local stackText = row:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        stackText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
        stackText:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, 0)
        row.stackText = stackText

        local dropBtn = CreateFlatButton(row, 48, 22, "|cFFFF6655Drop|r")
        dropBtn:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.dropBtn = dropBtn

        local priceText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        priceText:SetPoint("RIGHT", dropBtn, "LEFT", -6, 5)
        priceText:SetJustifyH("RIGHT")
        row.priceText = priceText

        local sourceText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        sourceText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "")
        sourceText:SetPoint("RIGHT", dropBtn, "LEFT", -6, -7)
        sourceText:SetJustifyH("RIGHT")
        row.sourceText = sourceText

        local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        nameText:SetPoint("LEFT", icon, "RIGHT", 6, 5)
        nameText:SetPoint("RIGHT", priceText, "LEFT", -6, 5)
        nameText:SetJustifyH("LEFT")
        nameText:SetWordWrap(false)
        row.nameText = nameText

        local subText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        subText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "")
        subText:SetPoint("LEFT", icon, "RIGHT", 6, -7)
        subText:SetPoint("RIGHT", sourceText, "LEFT", -6, -7)
        subText:SetJustifyH("LEFT")
        subText:SetWordWrap(false)
        row.subText = subText

        row:SetScript("OnEnter", function(self)
            self:SetBackdropColor(0.18, 0.18, 0.24, 1.0)
            local e = self.entry
            if not e then return end
            SetHoveredSlot(e.bag, e.slot)

            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            if e.bag ~= nil and e.slot ~= nil and GameTooltip.SetBagItem then
                GameTooltip:SetBagItem(e.bag, e.slot)
            elseif e.itemLink then
                GameTooltip:SetHyperlink(e.itemLink)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine("|cFFFFD100Dropit Total Value:|r", Dropit:FormatMoney(e.pricing.effectiveTotal))
            if e.stackCount > 1 then
                GameTooltip:AddDoubleLine("  Unit Price:", Dropit:FormatMoney(e.pricing.effectiveUnit) .. " x " .. e.stackCount, 0.75, 0.75, 0.75, 0.9, 0.9, 0.9)
            end
            GameTooltip:AddDoubleLine("  Recommendation:", e.pricing.reason, 0.75, 0.75, 0.75, 1, 0.9, 0.5)
            GameTooltip:AddLine("|cFF33E66BRight-Click:|r Protect item (hide from drop list)", 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end)

        row:SetScript("OnLeave", function(self)
            self:SetBackdropColor(0.11, 0.11, 0.14, 0.85)
            SetHoveredSlot(nil, nil)
            GameTooltip:Hide()
        end)

        row:SetScript("OnClick", function(self, mouseButton)
            if mouseButton == "RightButton" and self.entry then
                Dropit:ToggleIgnoreItem(self.entry.itemID, self.entry.itemLink)
            end
        end)

        dropBtn:SetScript("OnEnter", function(self)
            self:SetBackdropColor(0.45, 0.12, 0.12, 1.0)
            local e = row.entry
            if e then
                SetHoveredSlot(e.bag, e.slot)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine("Delete Item", 1, 0.4, 0.3)
                GameTooltip:AddLine(string.format("%s%s", e.itemLink or e.name, e.stackCount > 1 and (" x" .. e.stackCount) or ""), 1, 1, 1)
                GameTooltip:AddLine("Total value lost: " .. Dropit:FormatMoney(e.pricing.effectiveTotal), 0.9, 0.9, 0.9)
                if (e.quality or 1) >= 2 or e.pricing.category == "AH" then
                    GameTooltip:AddLine("|cFFFFD100Prompts confirmation|r (Shift+Click to delete immediately)", 1, 0.82, 0)
                end
                GameTooltip:Show()
            end
        end)

        dropBtn:SetScript("OnLeave", function(self)
            self:SetBackdropColor(0.16, 0.16, 0.20, 0.95)
            SetHoveredSlot(nil, nil)
            GameTooltip:Hide()
        end)

        dropBtn:SetScript("OnClick", function()
            local e = row.entry
            if not e then return end
            local needsConfirm = ((e.quality or 1) >= 2 or e.pricing.category == "AH")
                and not (IsShiftKeyDown and IsShiftKeyDown())

            if needsConfirm and StaticPopup_Show then
                local label = string.format("%s%s", e.itemLink or e.name, e.stackCount > 1 and (" x" .. e.stackCount) or "")
                local valLine = string.format("Value: %s (%s)", Dropit:FormatMoney(e.pricing.effectiveTotal), e.pricing.reason)
                local popup = StaticPopup_Show("DROPIT_CONFIRM_DELETE", label, valLine)
                if popup then
                    popup.data = {
                        bag = e.bag,
                        slot = e.slot,
                        itemID = e.itemID,
                        stackCount = e.stackCount,
                        itemLink = e.itemLink,
                    }
                end
            else
                ExecuteSafeDelete(e.bag, e.slot, e.itemID, e.stackCount, e.itemLink)
            end
        end)

        function row:Bind(entry)
            self.entry = entry
            self.icon:SetTexture(entry.icon or 134400)
            if entry.stackCount > 1 then
                self.stackText:SetText(tostring(entry.stackCount))
                self.stackText:Show()
            else
                self.stackText:Hide()
            end

            local hex = Dropit:GetQualityColorHex(entry.quality)
            self.nameText:SetText("|c" .. hex .. (entry.name or "?") .. "|r")

            local p = entry.pricing
            if entry.isSafeQuestDrop and entry.questIntel then
                self.priceText:SetText("|cFF33E66B0c|r")
                self.sourceText:SetText("|cFF33E66B[Done]|r")
                self.subText:SetText(entry.questIntel.state == "COMPLETED" and "Completed quest item" or "Grey quest item")
            else
                self.priceText:SetText(Dropit:FormatMoney(p.effectiveTotal))

                if p.category == "AH" then
                    self.sourceText:SetText("|cFF40B8FF[AH]|r")
                else
                    self.sourceText:SetText("|cFF33E66B[V]|r")
                end

                if entry.stackCount > 1 then
                    self.subText:SetText(string.format("x%d (%s/ea)", entry.stackCount, Dropit:FormatMoney(p.effectiveUnit)))
                else
                    self.subText:SetText(string.format("Bag %d, Slot %d", entry.bag + 1, entry.slot))
                end
            end
        end

        return row
    end)

    local footer = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footer:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 2, 3)
    footer:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -2, 3)
    footer:SetJustifyH("LEFT")
    footer:SetText("Right-Click: protect item | Hover: locate slot in bag")
end

function UI:BuildSellTab(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints(parent)
    self.sellPanel = panel

    local toggleBtn = CreateFlatButton(panel, FRAME_WIDTH - 14, 26, "Bag Sell Highlight: OFF")
    toggleBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -2)
    toggleBtn:SetScript("OnClick", function()
        Dropit:ToggleSellHelper()
    end)
    self.sellToggleBtn = toggleBtn

    local summaryText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summaryText:SetPoint("TOPLEFT", toggleBtn, "BOTTOMLEFT", 2, -6)
    summaryText:SetPoint("TOPRIGHT", toggleBtn, "BOTTOMRIGHT", -2, -6)
    summaryText:SetJustifyH("LEFT")
    self.sellSummaryText = summaryText

    local sourceInfo = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sourceInfo:SetPoint("TOPLEFT", summaryText, "BOTTOMLEFT", 0, -3)
    sourceInfo:SetPoint("TOPRIGHT", summaryText, "BOTTOMRIGHT", 0, -3)
    sourceInfo:SetJustifyH("LEFT")
    self.sellSourceText = sourceInfo

    self.sellList = self:CreateScrollList(panel, 64, 4, function(container)
        local row = CreateFrame("Button", nil, container, "BackdropTemplate")
        row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        row:SetBackdropColor(0.11, 0.11, 0.14, 0.85)

        local tag = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        tag:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
        tag:SetWidth(28)
        tag:SetPoint("LEFT", row, "LEFT", 4, 0)
        tag:SetJustifyH("CENTER")
        row.tag = tag

        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(22, 22)
        icon:SetPoint("LEFT", tag, "RIGHT", 4, 0)
        row.icon = icon

        local stackText = row:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        stackText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
        stackText:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, 0)
        row.stackText = stackText

        local priceText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        priceText:SetPoint("RIGHT", row, "RIGHT", -6, 5)
        priceText:SetJustifyH("RIGHT")
        row.priceText = priceText

        local reasonText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        reasonText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "")
        reasonText:SetPoint("RIGHT", row, "RIGHT", -6, -7)
        reasonText:SetJustifyH("RIGHT")
        row.reasonText = reasonText

        local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        nameText:SetPoint("LEFT", icon, "RIGHT", 6, 5)
        nameText:SetPoint("RIGHT", priceText, "LEFT", -6, 5)
        nameText:SetJustifyH("LEFT")
        nameText:SetWordWrap(false)
        row.nameText = nameText

        local subText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        subText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "")
        subText:SetPoint("LEFT", icon, "RIGHT", 6, -7)
        subText:SetPoint("RIGHT", reasonText, "LEFT", -6, -7)
        subText:SetJustifyH("LEFT")
        subText:SetWordWrap(false)
        row.subText = subText

        row:SetScript("OnEnter", function(self)
            self:SetBackdropColor(0.18, 0.18, 0.24, 1.0)
            local e = self.entry
            if not e then return end
            SetHoveredSlot(e.bag, e.slot)
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            if e.bag ~= nil and e.slot ~= nil and GameTooltip.SetBagItem then
                GameTooltip:SetBagItem(e.bag, e.slot)
            elseif e.itemLink then
                GameTooltip:SetHyperlink(e.itemLink)
            end
            GameTooltip:Show()
        end)

        row:SetScript("OnLeave", function(self)
            self:SetBackdropColor(0.11, 0.11, 0.14, 0.85)
            SetHoveredSlot(nil, nil)
            GameTooltip:Hide()
        end)

        function row:Bind(entry)
            self.entry = entry
            self.icon:SetTexture(entry.icon or 134400)
            if entry.stackCount > 1 then
                self.stackText:SetText(tostring(entry.stackCount))
                self.stackText:Show()
            else
                self.stackText:Hide()
            end

            local hex = Dropit:GetQualityColorHex(entry.quality)
            self.nameText:SetText("|c" .. hex .. (entry.name or "?") .. "|r")

            local p = entry.pricing
            if p.category == "AH" then
                self.tag:SetText("|cFF40B8FFAH|r")
                self.priceText:SetText(Dropit:FormatMoney(p.ahNetTotal))
                self.reasonText:SetText("|cFF40B8FF" .. p.reason .. "|r")
                self.subText:SetText("Vendor: " .. Dropit:FormatMoney(p.vendorTotal))
            else
                self.tag:SetText("|cFF33E66BV|r")
                self.priceText:SetText(Dropit:FormatMoney(p.vendorTotal))
                self.reasonText:SetText("|cFF33E66B" .. p.reason .. "|r")
                if p.ahNetTotal and p.ahNetTotal > 0 then
                    self.subText:SetText("AH Net: " .. Dropit:FormatMoney(p.ahNetTotal))
                else
                    self.subText:SetText(entry.isBound and "Soulbound" or "Vendor")
                end
            end
        end

        return row
    end)

    self:UpdateSellToggleState()
end

function UI:UpdateSellToggleState()
    if not self.sellToggleBtn then
        return
    end
    local active = Dropit.db and Dropit.db.sellHelperActive
    if active then
        self.sellToggleBtn.isActive = true
        self.sellToggleBtn:SetBackdropColor(0.08, 0.24, 0.38, 0.95)
        self.sellToggleBtn:SetBackdropBorderColor(0.25, 0.72, 1.00, 1.0)
        self.sellToggleBtn.label:SetText("Bag Sell Highlight: |cFF33E66BON|r  (|cFF40B8FFAH|r / |cFF33E66BVendor|r)")
    else
        self.sellToggleBtn.isActive = false
        self.sellToggleBtn:SetBackdropColor(0.16, 0.16, 0.20, 0.95)
        self.sellToggleBtn:SetBackdropBorderColor(0.35, 0.35, 0.42, 0.9)
        self.sellToggleBtn.label:SetText("Bag Sell Highlight: |cFFFF6666OFF|r  (auto-on in shops)")
    end
end

local function CreateStepperRow(parent, yOffset, labelText, getValue, setValue, formatVal, minVal, maxVal, step)
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, -yOffset)
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -6, -yOffset)
    row:SetHeight(24)

    local lbl = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("LEFT", row, "LEFT", 0, 0)
    lbl:SetText(labelText)

    local plusBtn = CreateFlatButton(row, 22, 20, "+")
    plusBtn:SetPoint("RIGHT", row, "RIGHT", 0, 0)

    local valText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    valText:SetPoint("RIGHT", plusBtn, "LEFT", -6, 0)
    valText:SetWidth(48)
    valText:SetJustifyH("CENTER")

    local minusBtn = CreateFlatButton(row, 22, 20, "-")
    minusBtn:SetPoint("RIGHT", valText, "LEFT", -6, 0)

    local function RefreshVal()
        valText:SetText(formatVal(getValue()))
    end

    minusBtn:SetScript("OnClick", function()
        local v = math.max(minVal, getValue() - step)
        setValue(v)
        RefreshVal()
    end)

    plusBtn:SetScript("OnClick", function()
        local v = math.min(maxVal, getValue() + step)
        setValue(v)
        RefreshVal()
    end)

    RefreshVal()
    row.Refresh = RefreshVal
    return row
end

local function CreateCheckRow(parent, yOffset, labelText, getValue, setValue)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -yOffset)

    local lbl = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    lbl:SetText(labelText)

    cb:SetScript("OnClick", function(self)
        setValue(self:GetChecked() == true)
    end)

    function cb:Refresh()
        self:SetChecked(getValue() == true)
    end

    cb:Refresh()
    return cb
end

function UI:BuildSettingsTab(parent)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetAllPoints(parent)
    self.settingsPanel = panel
    self.settingWidgets = {}

    self.settingWidgets[#self.settingWidgets + 1] = CreateStepperRow(
        panel, 6,
        "Drop trigger (< free slots):",
        function() return (Dropit.db and Dropit.db.freeSlotThreshold) or 5 end,
        function(v)
            Dropit.db.freeSlotThreshold = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
            if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
        end,
        function(v) return v >= 100 and "Always" or tostring(v) end,
        1, 100, 1
    )

    self.settingWidgets[#self.settingWidgets + 1] = CreateStepperRow(
        panel, 32,
        "Highlighted drop items:",
        function() return (Dropit.db and Dropit.db.dropHighlightCount) or 1 end,
        function(v)
            Dropit.db.dropHighlightCount = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
            if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
        end,
        function(v) return tostring(v) end,
        1, 5, 1
    )

    self.settingWidgets[#self.settingWidgets + 1] = CreateStepperRow(
        panel, 58,
        "Min AH profit margin:",
        function() return (Dropit.db and Dropit.db.ahProfitPercent) or 10 end,
        function(v)
            Dropit.db.ahProfitPercent = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
            if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
        end,
        function(v) return "+" .. tostring(v) .. "%" end,
        0, 200, 5
    )

    self.settingWidgets[#self.settingWidgets + 1] = CreateCheckRow(
        panel, 86,
        "Highlight drop item in bags (< threshold)",
        function() return Dropit.db and Dropit.db.highlightDropOnLowBags end,
        function(v)
            Dropit.db.highlightDropOnLowBags = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
            if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
        end
    )

    self.settingWidgets[#self.settingWidgets + 1] = CreateCheckRow(
        panel, 110,
        "Auto AH / Vendor highlight in shops & AH",
        function() return Dropit.db and Dropit.db.autoSellHelperAtMerchant ~= false end,
        function(v)
            Dropit.db.autoSellHelperAtMerchant = v
            Dropit.db.autoSellHelperAtAH = v
            if Dropit.BagOverlay then
                Dropit.BagOverlay:UpdateAllBags()
                Dropit.BagOverlay:UpdateAuctionatorSelling()
                Dropit.BagOverlay:UpdateToggleButtons()
                Dropit.BagOverlay:UpdateMerchantFrame()
            end
            if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
        end
    )

    self.settingWidgets[#self.settingWidgets + 1] = CreateCheckRow(
        panel, 134,
        "Show AH / V corner text tags",
        function() return Dropit.db and Dropit.db.showCornerTags == true end,
        function(v)
            Dropit.db.showCornerTags = v
            if Dropit.BagOverlay then
                Dropit.BagOverlay:UpdateAllBags()
                Dropit.BagOverlay:UpdateAuctionatorSelling()
                Dropit.BagOverlay:UpdateMerchantFrame()
            end
            if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
        end
    )

    self.settingWidgets[#self.settingWidgets + 1] = CreateCheckRow(
        panel, 158,
        "Deduct 5% AH cut in comparisons",
        function() return Dropit.db and Dropit.db.includeAHCut end,
        function(v)
            Dropit.db.includeAHCut = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
            if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
        end
    )

    self.settingWidgets[#self.settingWidgets + 1] = CreateCheckRow(
        panel, 182,
        "Show Dropit info in item tooltips",
        function() return Dropit.db and Dropit.db.showTooltipInfo end,
        function(v)
            Dropit.db.showTooltipInfo = v
            if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
        end
    )

    local themeBtn = CreateFlatButton(panel, FRAME_WIDTH - 24, 23, "")
    themeBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, -210)
    local function RefreshThemeBtn()
        local t = Dropit:GetDropTheme()
        themeBtn.label:SetText("Drop Theme: |cFF40B8FF" .. t.name .. "|r")
    end
    themeBtn:SetScript("OnClick", function()
        Dropit:CycleDropTheme()
        RefreshThemeBtn()
    end)
    themeBtn.Refresh = RefreshThemeBtn
    RefreshThemeBtn()
    self.settingWidgets[#self.settingWidgets + 1] = themeBtn

    local styleBtn = CreateFlatButton(panel, FRAME_WIDTH - 24, 23, "")
    styleBtn:SetPoint("TOPLEFT", themeBtn, "BOTTOMLEFT", 0, -5)
    local function RefreshStyleBtn()
        local s = (Dropit.db and Dropit.db.overlayStyle) or "BOTH"
        styleBtn.label:SetText(STYLE_LABELS[s] or STYLE_LABELS.BOTH)
    end
    styleBtn:SetScript("OnClick", function()
        Dropit:CycleOverlayStyle()
        RefreshStyleBtn()
        if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
    end)
    styleBtn.Refresh = RefreshStyleBtn
    RefreshStyleBtn()
    self.settingWidgets[#self.settingWidgets + 1] = styleBtn

    local qualBtn = CreateFlatButton(panel, FRAME_WIDTH - 24, 23, "")
    qualBtn:SetPoint("TOPLEFT", styleBtn, "BOTTOMLEFT", 0, -5)
    local function RefreshQualBtn()
        local q = (Dropit.db and Dropit.db.maxDropQuality) or 2
        qualBtn.label:SetText("Drop List - " .. (QUALITY_LABELS[q] or QUALITY_LABELS[2]))
    end
    qualBtn:SetScript("OnClick", function()
        local q = ((Dropit.db and Dropit.db.maxDropQuality) or 2) + 1
        if q > 3 then q = 0 end
        Dropit.db.maxDropQuality = q
        RefreshQualBtn()
        if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
    end)
    qualBtn.Refresh = RefreshQualBtn
    RefreshQualBtn()
    self.settingWidgets[#self.settingWidgets + 1] = qualBtn

    local clearLockBtn = CreateFlatButton(panel, FRAME_WIDTH - 24, 23, "")
    clearLockBtn:SetPoint("TOPLEFT", qualBtn, "BOTTOMLEFT", 0, -5)
    local function RefreshLockBtn()
        local count = Dropit:GetLockedItemCount()
        clearLockBtn.label:SetText(string.format("Unlock All Locked Items (%d)", count))
    end
    clearLockBtn:SetScript("OnClick", function()
        Dropit:ClearLockedItems()
        RefreshLockBtn()
        if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
    end)
    clearLockBtn.Refresh = RefreshLockBtn
    RefreshLockBtn()
    self.settingWidgets[#self.settingWidgets + 1] = clearLockBtn

    local clearIgnoreBtn = CreateFlatButton(panel, FRAME_WIDTH - 24, 23, "")
    clearIgnoreBtn:SetPoint("TOPLEFT", clearLockBtn, "BOTTOMLEFT", 0, -5)
    local function RefreshIgnoreBtn()
        local count = 0
        if Dropit.db and Dropit.db.ignoredItems then
            for _ in pairs(Dropit.db.ignoredItems) do
                count = count + 1
            end
        end
        clearIgnoreBtn.label:SetText(string.format("Clear Protected List (%d)", count))
    end
    clearIgnoreBtn:SetScript("OnClick", function()
        Dropit:ClearIgnoredItems()
        RefreshIgnoreBtn()
        if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
    end)
    clearIgnoreBtn.Refresh = RefreshIgnoreBtn
    RefreshIgnoreBtn()
    self.settingWidgets[#self.settingWidgets + 1] = clearIgnoreBtn

    local fullSettingsBtn = CreateFlatButton(panel, FRAME_WIDTH - 24, 24, "|cFFFFD100Open Full Settings Page|r")
    fullSettingsBtn:SetPoint("TOPLEFT", clearIgnoreBtn, "BOTTOMLEFT", 0, -6)
    fullSettingsBtn:SetScript("OnClick", function()
        if Dropit.SettingsPanel then
            Dropit.SettingsPanel:Open()
        end
    end)
end

function UI:ToggleManual()
    if not self.frame then
        return
    end
    if self.frame:IsShown() then
        self:HideFrame()
    else
        self.frame:Show()
        if Dropit.Scanner then
            Dropit.Scanner:Refresh(true)
        end
    end
end

function UI:HideFrame()
    if not self.frame then
        return
    end
    self.frame:Hide()
    SetHoveredSlot(nil, nil)
end

function UI:RefreshData(scan)
    if not self.frame or not scan then
        return
    end

    local free = scan.freeGeneralSlots or 0
    local total = scan.totalGeneralSlots or 0
    local threshold = (Dropit.db and Dropit.db.freeSlotThreshold) or 5

    local colorHex = "FF44DD66"
    if free == 0 then
        colorHex = "FFFF3333"
    elseif free < threshold then
        colorHex = "FFFFAA22"
    end
    self.freeSlotsText:SetText(string.format("|c%sFree: %d / %d|r (min: %d)", colorHex, free, total, threshold))

    if self.dropList then
        self.dropList:SetItems(
            scan.dropCandidates,
            "No droppable items in your bags (or all items are protected/quest items)."
        )
    end

    self:UpdateSellToggleState()
    if self.sellSummaryText then
        self.sellSummaryText:SetText(string.format(
            "|cFF40B8FFAH:|r %d (%s)   |   |cFF33E66BVendor:|r %d (%s)",
            #scan.sellAH, Dropit:FormatMoney(scan.totalAHValue),
            #scan.sellVendor, Dropit:FormatMoney(scan.totalVendorValue)
        ))
    end
    if self.sellSourceText and Dropit.Pricing then
        self.sellSourceText:SetText("AH Price Source: " .. Dropit.Pricing:GetActivePriceSourcesSummary())
    end
    if self.sellList then
        local combined = {}
        for _, e in ipairs(scan.sellAH) do
            combined[#combined + 1] = e
        end
        for _, e in ipairs(scan.sellVendor) do
            combined[#combined + 1] = e
        end
        self.sellList:SetItems(combined, "No sellable items in your bags.")
    end

    if self.settingWidgets then
        for _, w in ipairs(self.settingWidgets) do
            if w.Refresh then
                w:Refresh()
            end
        end
    end
end
