local _, ns = ...
local Dropit = ns.Dropit

local SettingsPanel = {}
Dropit.SettingsPanel = SettingsPanel

local PANEL_WIDTH = 580

local QUALITY_CHOICES = {
    { q = 0, label = "Poor",     color = "FF9D9D9D" },
    { q = 1, label = "Common",   color = "FFFFFFFF" },
    { q = 2, label = "Uncommon", color = "FF1EFF00" },
    { q = 3, label = "Rare",     color = "FF0070DD" },
}

local STYLE_CHOICES = {
    { id = "BOTH",   label = "Tint + Border" },
    { id = "TINT",   label = "Tint Only" },
    { id = "BORDER", label = "Border Only" },
}

local THRESHOLD_PRESETS = {
    { val = 5,   label = "5" },
    { val = 10,  label = "10" },
    { val = 20,  label = "20" },
    { val = 40,  label = "40" },
    { val = 100, label = "Always" },
}

local MIN_PROFIT_PRESETS = {
    { val = 0,   label = "0c" },
    { val = 20,  label = "20c" },
    { val = 50,  label = "50c" },
    { val = 100, label = "1s" },
    { val = 300, label = "3s" },
    { val = 500, label = "5s" },
}

local EXPIRED_PRESETS = {
    { label = "Off", val = 0 },
    { label = "1x",  val = 1 },
    { label = "2x",  val = 2 },
    { label = "3x",  val = 3 },
    { label = "5x",  val = 5 },
}

local SETTINGS_TABS = {
    { id = "DROP",       label = "Drop & Loot" },
    { id = "SELL",       label = "Sell & AH" },
    { id = "APPEARANCE", label = "Appearance" },
    { id = "GENERAL",    label = "General & Data" },
}

local function CreateCard(parent, yOffset, height, titleText)
    local card = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    card:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, yOffset)
    card:SetSize(PANEL_WIDTH, height)
    card:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    card:SetBackdropColor(0.08, 0.08, 0.11, 0.72)
    card:SetBackdropBorderColor(0.25, 0.25, 0.32, 0.90)

    local title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -10)
    title:SetText("|cFFFFD100" .. titleText .. "|r")

    local line = card:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1.0, 0.82, 0.0, 0.22)
    line:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -27)
    line:SetPoint("TOPRIGHT", card, "TOPRIGHT", -14, -27)
    line:SetHeight(1)

    return card
end

local function CreateTabButton(parent, width, height, text, onClick)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    btn:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })

    local accent = btn:CreateTexture(nil, "OVERLAY")
    accent:SetColorTexture(1.0, 0.82, 0.12, 1.0)
    accent:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    accent:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -1, -1)
    accent:SetHeight(2)
    btn.accent = accent

    local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("CENTER", btn, "CENTER", 0, -1)
    lbl:SetText(text or "")
    btn.label = lbl

    function btn:SetSelected(selected)
        self._selected = (selected == true)
        if self._selected then
            self:SetBackdropColor(0.14, 0.18, 0.25, 1.0)
            self:SetBackdropBorderColor(0.85, 0.70, 0.20, 0.95)
            self.accent:Show()
            self.label:SetTextColor(1.0, 0.86, 0.25)
        else
            self:SetBackdropColor(0.09, 0.09, 0.12, 0.92)
            self:SetBackdropBorderColor(0.24, 0.24, 0.30, 0.90)
            self.accent:Hide()
            self.label:SetTextColor(0.75, 0.75, 0.80)
        end
    end

    btn:SetScript("OnClick", onClick)
    btn:SetScript("OnEnter", function(self)
        if not self._selected then
            self:SetBackdropColor(0.16, 0.16, 0.22, 1.0)
            self.label:SetTextColor(1.0, 1.0, 1.0)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        self:SetSelected(self._selected)
    end)

    btn:SetSelected(false)
    return btn
end

local function CreateChoiceButton(parent, width, height, text)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    btn:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    btn:SetBackdropColor(0.14, 0.14, 0.18, 0.95)
    btn:SetBackdropBorderColor(0.32, 0.32, 0.38, 0.95)

    local lbl = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("CENTER", btn, "CENTER", 0, 0)
    lbl:SetText(text or "")
    btn.label = lbl

    function btn:SetSelected(selected)
        self._selected = (selected == true)
        if self._selected then
            self:SetBackdropColor(0.12, 0.26, 0.38, 1.0)
            self:SetBackdropBorderColor(0.25, 0.78, 1.0, 1.0)
        else
            self:SetBackdropColor(0.14, 0.14, 0.18, 0.95)
            self:SetBackdropBorderColor(0.32, 0.32, 0.38, 0.95)
        end
    end

    btn:SetScript("OnEnter", function(self)
        if not self._selected then
            self:SetBackdropColor(0.22, 0.22, 0.28, 1.0)
        end
    end)
    btn:SetScript("OnLeave", function(self)
        self:SetSelected(self._selected)
    end)

    return btn
end

local function CreateColorSwatch(parent, colorDef, onClick)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(20, 20)
    btn:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    btn:SetBackdropColor(colorDef.r, colorDef.g, colorDef.b, 0.85)
    btn:SetBackdropBorderColor(0.2, 0.2, 0.25, 1.0)
    btn.colorId = colorDef.id

    function btn:SetSelected(selected)
        self._selected = (selected == true)
        if self._selected then
            self:SetBackdropBorderColor(1.0, 1.0, 1.0, 1.0)
            self:SetBackdropColor(colorDef.r, colorDef.g, colorDef.b, 1.0)
        else
            self:SetBackdropBorderColor(0.25, 0.25, 0.30, 0.95)
            self:SetBackdropColor(colorDef.r, colorDef.g, colorDef.b, 0.55)
        end
    end

    btn:SetScript("OnClick", function()
        onClick(colorDef.id)
    end)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(colorDef.name, colorDef.r, colorDef.g, colorDef.b)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    return btn
end

local function CreateNumericBox(parent, width, suffixText, onCommit)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width + 16, 22)

    local eb = CreateFrame("EditBox", nil, holder, "BackdropTemplate")
    eb:SetSize(width, 22)
    eb:SetPoint("LEFT", holder, "LEFT", 0, 0)
    eb:SetAutoFocus(false)
    if eb.SetNumeric then eb:SetNumeric(true) end
    if eb.SetMaxLetters then eb:SetMaxLetters(4) end
    if eb.SetFontObject then eb:SetFontObject("GameFontHighlightSmall") end
    if eb.SetJustifyH then eb:SetJustifyH("CENTER") end
    eb:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    eb:SetBackdropColor(0.06, 0.06, 0.09, 0.95)
    eb:SetBackdropBorderColor(0.35, 0.35, 0.42, 0.95)

    local suffix = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    suffix:SetPoint("LEFT", eb, "RIGHT", 4, 0)
    suffix:SetText(suffixText)

    local function commit()
        eb:ClearFocus()
        onCommit()
    end
    eb:SetScript("OnEnterPressed", commit)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEditFocusLost", function() onCommit() end)

    holder.editBox = eb
    return holder
end

local function CreateCheckbox(parent, x, y, labelText, getVal, setVal)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

    local lbl = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("LEFT", cb, "RIGHT", 5, 0)
    lbl:SetText(labelText)

    cb:SetScript("OnClick", function(self)
        setVal(self:GetChecked() == true)
    end)

    function cb:Refresh()
        self:SetChecked(getVal() == true)
    end
    return cb
end

local function CreateSliderControl(parent, x, y, width, minVal, maxVal, step, titleText, formatValue, getVal, setVal)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    holder:SetSize(width, 38)

    local title = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    title:SetText(titleText)

    local valText = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    valText:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)

    local slider = CreateFrame("Slider", nil, holder, "BackdropTemplate")
    slider:SetOrientation("HORIZONTAL")
    slider:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -18)
    slider:SetSize(width, 14)
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    if slider.SetObeyStepOnDrag then
        slider:SetObeyStepOnDrag(true)
    end
    slider:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    slider:SetBackdropColor(0.06, 0.06, 0.09, 0.95)
    slider:SetBackdropBorderColor(0.32, 0.32, 0.38, 0.95)

    local thumb = slider:CreateTexture(nil, "ARTWORK")
    thumb:SetColorTexture(1.0, 0.82, 0.15, 1.0)
    thumb:SetSize(12, 16)
    if slider.SetThumbTexture then
        slider:SetThumbTexture(thumb)
    end

    local suppress = false
    slider:SetScript("OnValueChanged", function(_, value)
        local v = math.floor((value / step) + 0.5) * step
        valText:SetText(formatValue(v))
        if not suppress then
            setVal(v)
        end
    end)

    function holder:Refresh()
        suppress = true
        local v = getVal()
        slider:SetValue(v)
        valText:SetText(formatValue(v))
        suppress = false
    end

    return holder
end

function SettingsPanel:SelectTab(tabId)
    if not self.tabPages or not self.tabPages[tabId] then
        tabId = "DROP"
    end
    self.activeTab = tabId
    for id, page in pairs(self.tabPages) do
        page:SetShown(id == tabId)
    end
    for id, btn in pairs(self.tabButtons) do
        btn:SetSelected(id == tabId)
    end
    self:Refresh()
end

function SettingsPanel:Init()
    if self.panel or not CreateFrame then
        return
    end

    local panel = CreateFrame("Frame", "DropitBlizzSettingsPanel", UIParent)
    panel.name = "Dropit"
    self.panel = panel
    self.refreshers = {}
    self.tabPages = {}
    self.tabButtons = {}
    self.activeTab = "DROP"

    local function addRefresher(fn)
        self.refreshers[#self.refreshers + 1] = fn
    end

    -- =================================================================
    -- HEADER & TOP NAVIGATION TABS
    -- =================================================================
    local header = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -12)
    header:SetText("|cFFFFD100Dropit|r  |cFF999999v" .. Dropit.VERSION .. "|r")

    local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -3)
    desc:SetText("Smart bag space helper, Loot Swap, animated drop themes, and Shop/AH sell colorizer.")

    local tabBar = CreateFrame("Frame", nil, panel)
    tabBar:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -52)
    tabBar:SetSize(PANEL_WIDTH, 26)

    local tabGap = 6
    local tabW = math.floor((PANEL_WIDTH - (tabGap * (#SETTINGS_TABS - 1))) / #SETTINGS_TABS)
    for i, def in ipairs(SETTINGS_TABS) do
        local btn = CreateTabButton(tabBar, tabW, 26, def.label, function()
            SettingsPanel:SelectTab(def.id)
        end)
        btn:SetPoint("TOPLEFT", tabBar, "TOPLEFT", (i - 1) * (tabW + tabGap), 0)
        self.tabButtons[def.id] = btn

        local page = CreateFrame("Frame", nil, panel)
        page:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -88)
        page:SetSize(PANEL_WIDTH, 470)
        page:Hide()
        self.tabPages[def.id] = page
    end

    local tabDivider = panel:CreateTexture(nil, "ARTWORK")
    tabDivider:SetColorTexture(1.0, 0.82, 0.0, 0.25)
    tabDivider:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -4)
    tabDivider:SetSize(PANEL_WIDTH, 1)

    -- =================================================================
    -- TAB 1: DROP & LOOT
    -- =================================================================
    local dropPage = self.tabPages.DROP

    local lowBagCard = CreateCard(dropPage, 0, 242, "Low Bag Space & Alerts")

    local cbDrop = CreateCheckbox(
        lowBagCard, 12, -36,
        "Highlight cheapest stack to drop (uses full stack value)",
        function() return Dropit.db and Dropit.db.highlightDropOnLowBags ~= false end,
        function(v)
            Dropit.db.highlightDropOnLowBags = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        end
    )
    addRefresher(function() cbDrop:Refresh() end)

    local cbLootAlert = CreateCheckbox(
        lowBagCard, 12, -62,
        "Alert on low bag space while looting (on-screen & chat)",
        function() return Dropit.db and Dropit.db.lowBagLootAlert ~= false end,
        function(v)
            Dropit.db.lowBagLootAlert = v
        end
    )
    addRefresher(function() cbLootAlert:Refresh() end)

    local cbQuickDrop = CreateCheckbox(
        lowBagCard, 12, -88,
        "Floating Quick-Drop button on low bag space (click twice to delete)",
        function() return Dropit.db and Dropit.db.enableQuickDrop ~= false end,
        function(v)
            Dropit.db.enableQuickDrop = v
            if Dropit.QuickDrop then
                Dropit.QuickDrop:Update(Dropit.state.lastScan)
            end
        end
    )
    addRefresher(function() cbQuickDrop:Refresh() end)

    local moveQuickDropBtn = CreateChoiceButton(lowBagCard, 112, 21, "Move / Preview")
    moveQuickDropBtn:SetPoint("TOPRIGHT", lowBagCard, "TOPRIGHT", -14, -88)
    moveQuickDropBtn:SetScript("OnClick", function()
        if Dropit.QuickDrop then
            Dropit.QuickDrop:TogglePreviewMode()
        end
    end)
    addRefresher(function()
        local active = Dropit.QuickDrop and Dropit.QuickDrop:IsPreviewActive()
        moveQuickDropBtn:SetSelected(active == true)
        moveQuickDropBtn.label:SetText(active and "Stop Moving" or "Move / Preview")
    end)

    local thresholdSlider = CreateSliderControl(
        lowBagCard, 16, -124, 272, 1, 100, 1,
        "Trigger when free general bag slots are fewer than:",
        function(v)
            if v >= 100 then
                return "|cFF33E66BAlways (100)|r"
            end
            return "|cFFFFD100" .. tostring(v) .. " free slots|r"
        end,
        function() return (Dropit.db and Dropit.db.freeSlotThreshold) or 5 end,
        function(v)
            Dropit.db.freeSlotThreshold = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
            SettingsPanel:Refresh()
        end
    )
    addRefresher(function() thresholdSlider:Refresh() end)

    local presetButtons = {}
    for i, preset in ipairs(THRESHOLD_PRESETS) do
        local pb = CreateChoiceButton(lowBagCard, preset.val >= 100 and 54 or 36, 22, preset.label)
        if i == 1 then
            pb:SetPoint("LEFT", thresholdSlider, "RIGHT", 14, -7)
        else
            pb:SetPoint("LEFT", presetButtons[i - 1], "RIGHT", 4, 0)
        end
        pb.presetVal = preset.val
        pb:SetScript("OnClick", function()
            Dropit.db.freeSlotThreshold = preset.val
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
            SettingsPanel:Refresh()
        end)
        presetButtons[i] = pb
    end
    addRefresher(function()
        local cur = (Dropit.db and Dropit.db.freeSlotThreshold) or 5
        for _, pb in ipairs(presetButtons) do
            pb:SetSelected(cur == pb.presetVal)
        end
    end)

    local countSlider = CreateSliderControl(
        lowBagCard, 16, -182, 272, 1, 5, 1,
        "Cheapest stacks highlighted at once:",
        function(v) return "|cFFFFD100" .. tostring(v) .. "|r" end,
        function() return (Dropit.db and Dropit.db.dropHighlightCount) or 1 end,
        function(v)
            Dropit.db.dropHighlightCount = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        end
    )
    addRefresher(function() countSlider:Refresh() end)

    local lootProtCard = CreateCard(dropPage, -254, 198, "Loot Swap & Drop Protection")

    local cbLootSwap = CreateCheckbox(
        lootProtCard, 12, -36,
        "Show Loot Swap comparison card when bags are full",
        function() return Dropit.db and Dropit.db.enableLootSwap ~= false end,
        function(v)
            Dropit.db.enableLootSwap = v
            if not v and Dropit.LootSwap then Dropit.LootSwap:Hide() end
        end
    )
    addRefresher(function() cbLootSwap:Refresh() end)

    local cbDropCompletedQ = CreateCheckbox(
        lootProtCard, 12, -62,
        "Allow dropping leftover completed / abandoned grey quest items",
        function() return Dropit.db and Dropit.db.dropCompletedQuestItems ~= false end,
        function(v)
            Dropit.db.dropCompletedQuestItems = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        end
    )
    addRefresher(function() cbDropCompletedQ:Refresh() end)

    local cbDropGreyActiveQ = CreateCheckbox(
        lootProtCard, 12, -88,
        "Also allow dropping active grey quest items still in your quest log",
        function() return Dropit.db and Dropit.db.dropGreyActiveQuests == true end,
        function(v)
            Dropit.db.dropGreyActiveQuests = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        end
    )
    addRefresher(function() cbDropGreyActiveQ:Refresh() end)

    local qualLabel = lootProtCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    qualLabel:SetPoint("TOPLEFT", lootProtCard, "TOPLEFT", 16, -124)
    qualLabel:SetText("Max drop quality (higher rarities are always protected):")

    local qualButtons = {}
    for i, qDef in ipairs(QUALITY_CHOICES) do
        local qb = CreateChoiceButton(lootProtCard, 92, 24, "|c" .. qDef.color .. qDef.label .. "|r")
        if i == 1 then
            qb:SetPoint("TOPLEFT", qualLabel, "BOTTOMLEFT", 0, -6)
        else
            qb:SetPoint("LEFT", qualButtons[i - 1], "RIGHT", 8, 0)
        end
        qb.qualityVal = qDef.q
        qb:SetScript("OnClick", function()
            Dropit.db.maxDropQuality = qDef.q
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
            SettingsPanel:Refresh()
        end)
        qualButtons[i] = qb
    end
    addRefresher(function()
        local cur = (Dropit.db and Dropit.db.maxDropQuality) or 2
        for _, qb in ipairs(qualButtons) do
            qb:SetSelected(cur == qb.qualityVal)
        end
    end)

    -- =================================================================
    -- TAB 2: SELL & AH
    -- =================================================================
    local sellPage = self.tabPages.SELL

    local ahQualCard = CreateCard(sellPage, 0, 148, "Minimum Auction House Quality")

    local ahQualPrompt = ahQualCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ahQualPrompt:SetPoint("TOPLEFT", ahQualCard, "TOPLEFT", 16, -38)
    ahQualPrompt:SetText("Choose which item rarities Dropit should evaluate for Auction House sales:")

    local ahQualButtons = {}
    for i, mDef in ipairs(Dropit.AH_QUALITY_MODES) do
        local mb = CreateChoiceButton(ahQualCard, 132, 24, "|c" .. mDef.color .. mDef.label .. "|r")
        if i == 1 then
            mb:SetPoint("TOPLEFT", ahQualPrompt, "BOTTOMLEFT", 0, -6)
        else
            mb:SetPoint("LEFT", ahQualButtons[i - 1], "RIGHT", 6, 0)
        end
        mb.modeId = mDef.id
        mb:SetScript("OnClick", function()
            Dropit:SetAHQualityMode(mDef.id)
        end)
        ahQualButtons[i] = mb
    end

    local ahQualDesc = ahQualCard:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ahQualDesc:SetPoint("TOPLEFT", ahQualButtons[1], "BOTTOMLEFT", 0, -8)
    ahQualDesc:SetWidth(PANEL_WIDTH - 32)
    ahQualDesc:SetJustifyH("LEFT")

    addRefresher(function()
        local cur = Dropit:GetAHQualityMode()
        for _, mb in ipairs(ahQualButtons) do
            mb:SetSelected(cur == mb.modeId)
        end
        local def = Dropit.AH_QUALITY_MODE_MAP[cur]
        if def then
            ahQualDesc:SetText("|cFFC8D2E0" .. def.desc .. "|r")
        end
    end)

    local cbSkipConsumables = CreateCheckbox(
        ahQualCard, 12, -114,
        "Do not flag Consumables (potions, food, drink, scrolls) for Vendor",
        function() return Dropit.db and Dropit.db.skipVendorConsumables ~= false end,
        function(v)
            Dropit.db.skipVendorConsumables = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        end
    )
    addRefresher(function() cbSkipConsumables:Refresh() end)

    local profitCard = CreateCard(sellPage, -160, 178, "AH vs. Vendor Profit Thresholds")

    local ahSlider = CreateSliderControl(
        profitCard, 16, -38, 256, 0, 100, 5,
        "Min AH margin (% over vendor):",
        function(v) return "|cFF40B8FF+" .. tostring(v) .. "%|r" end,
        function() return (Dropit.db and Dropit.db.ahProfitPercent) or 10 end,
        function(v)
            Dropit.db.ahProfitPercent = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        end
    )
    addRefresher(function() ahSlider:Refresh() end)

    local cbCut = CreateCheckbox(
        profitCard, 296, -42,
        "Deduct 5% Auction House cut",
        function() return Dropit.db and Dropit.db.includeAHCut ~= false end,
        function(v)
            Dropit.db.includeAHCut = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        end
    )
    addRefresher(function() cbCut:Refresh() end)

    local cbMerchantPanel = CreateCheckbox(
        profitCard, 296, -66,
        "Show Vendor quick-sell panel beside Shops",
        function() return Dropit.db and Dropit.db.enableMerchantPanel ~= false end,
        function(v)
            Dropit.db.enableMerchantPanel = v
            if Dropit.MerchantPanel then Dropit.MerchantPanel:Update(Dropit.state.lastScan) end
        end
    )
    addRefresher(function() cbMerchantPanel:Refresh() end)

    local minProfitLabel = profitCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    minProfitLabel:SetPoint("TOPLEFT", profitCard, "TOPLEFT", 16, -92)
    minProfitLabel:SetText("Min total stack profit over vendor (skip tiny copper gains):")

    local goldBox, silverBox, copperBox
    local suppressMoneyBoxes = false
    local function CommitMinProfitBoxes()
        if suppressMoneyBoxes or not Dropit.db then return end
        local g = tonumber(goldBox.editBox:GetText()) or 0
        local s = tonumber(silverBox.editBox:GetText()) or 0
        local c = tonumber(copperBox.editBox:GetText()) or 0
        g = math.max(0, math.floor(g))
        s = math.max(0, math.min(99, math.floor(s)))
        c = math.max(0, math.min(99, math.floor(c)))
        Dropit.db.ahMinProfitCopper = (g * 10000) + (s * 100) + c
        if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        SettingsPanel:Refresh()
    end

    goldBox = CreateNumericBox(profitCard, 38, "|cFFFFD700g|r", CommitMinProfitBoxes)
    goldBox:SetPoint("TOPLEFT", minProfitLabel, "BOTTOMLEFT", 0, -6)
    silverBox = CreateNumericBox(profitCard, 34, "|cFFC7C7CFs|r", CommitMinProfitBoxes)
    silverBox:SetPoint("LEFT", goldBox, "RIGHT", 6, 0)
    copperBox = CreateNumericBox(profitCard, 34, "|cFFEDA55Fc|r", CommitMinProfitBoxes)
    copperBox:SetPoint("LEFT", silverBox, "RIGHT", 6, 0)

    local profitPresetButtons = {}
    for i, pr in ipairs(MIN_PROFIT_PRESETS) do
        local pb = CreateChoiceButton(profitCard, 42, 22, pr.label)
        if i == 1 then
            pb:SetPoint("LEFT", copperBox, "RIGHT", 16, 0)
        else
            pb:SetPoint("LEFT", profitPresetButtons[i - 1], "RIGHT", 4, 0)
        end
        pb.presetVal = pr.val
        pb:SetScript("OnClick", function()
            Dropit.db.ahMinProfitCopper = pr.val
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
            SettingsPanel:Refresh()
        end)
        profitPresetButtons[i] = pb
    end

    local profitHint = profitCard:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    profitHint:SetPoint("TOPLEFT", goldBox, "BOTTOMLEFT", 0, -10)
    profitHint:SetText("Both the percentage margin and minimum profit must be met before marking an item for AH.")

    addRefresher(function()
        local total = (Dropit.db and Dropit.db.ahMinProfitCopper)
        if total == nil then total = 20 end
        suppressMoneyBoxes = true
        goldBox.editBox:SetText(tostring(math.floor(total / 10000)))
        silverBox.editBox:SetText(tostring(math.floor((total % 10000) / 100)))
        copperBox.editBox:SetText(tostring(total % 100))
        suppressMoneyBoxes = false
        for _, pb in ipairs(profitPresetButtons) do
            pb:SetSelected(total == pb.presetVal)
        end
    end)

    local expiredCard = CreateCard(sellPage, -350, 114, "Unsold / Expired Auctions")

    local expiredLabel = expiredCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    expiredLabel:SetPoint("TOPLEFT", expiredCard, "TOPLEFT", 16, -38)
    expiredLabel:SetText("Auto-switch non-stackable <= Uncommon items to Vendor after expiring on AH:")

    local expiredButtons = {}
    for i, ep in ipairs(EXPIRED_PRESETS) do
        local eb = CreateChoiceButton(expiredCard, 64, 22, ep.label)
        if i == 1 then
            eb:SetPoint("TOPLEFT", expiredLabel, "BOTTOMLEFT", 0, -6)
        else
            eb:SetPoint("LEFT", expiredButtons[i - 1], "RIGHT", 6, 0)
        end
        eb.presetVal = ep.val
        eb:SetScript("OnClick", function()
            Dropit.db.maxAHExpired = ep.val
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
            SettingsPanel:Refresh()
        end)
        expiredButtons[i] = eb
    end

    local expiredHint = expiredCard:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    expiredHint:SetPoint("TOPLEFT", expiredButtons[1], "BOTTOMLEFT", 0, -8)
    expiredHint:SetText("Rare & Epic gear stay protected (tooltip warning only). Stackable crafting mats are ignored.")

    addRefresher(function()
        local cur = (Dropit.db and Dropit.db.maxAHExpired)
        if cur == nil then cur = 2 end
        for _, eb in ipairs(expiredButtons) do
            eb:SetSelected(cur == eb.presetVal)
        end
    end)

    -- =================================================================
    -- TAB 3: APPEARANCE
    -- =================================================================
    local appearPage = self.tabPages.APPEARANCE

    local themeCard = CreateCard(appearPage, 0, 146, "Drop Highlight Theme (Live Preview)")

    local themeButtons = {}
    local cols = 2
    local btnW = 186
    local btnH = 24
    for i, theme in ipairs(Dropit.DROP_THEMES) do
        local row = math.floor((i - 1) / cols)
        local col = (i - 1) % cols
        local tb = CreateChoiceButton(themeCard, btnW, btnH, theme.name)
        tb:SetPoint("TOPLEFT", themeCard, "TOPLEFT", 16 + col * (btnW + 8), -40 - (row * (btnH + 6)))
        tb.themeId = theme.id
        tb:SetScript("OnClick", function()
            Dropit:SetDropTheme(theme.id)
            SettingsPanel:Refresh()
        end)
        themeButtons[i] = tb
    end

    local previewBox = CreateFrame("Frame", nil, themeCard, "BackdropTemplate")
    previewBox:SetSize(150, 84)
    previewBox:SetPoint("TOPRIGHT", themeCard, "TOPRIGHT", -16, -40)
    previewBox:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    previewBox:SetBackdropColor(0.05, 0.05, 0.08, 0.95)
    previewBox:SetBackdropBorderColor(0.28, 0.28, 0.34, 0.95)

    local previewCaption = previewBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    previewCaption:SetPoint("TOP", previewBox, "TOP", 0, -6)
    previewCaption:SetText("Live Preview")

    local previewIconFrame = CreateFrame("Frame", nil, previewBox)
    previewIconFrame:SetSize(42, 42)
    previewIconFrame:SetPoint("CENTER", previewBox, "CENTER", 0, -8)

    local sampleTex = previewIconFrame:CreateTexture(nil, "BACKGROUND")
    sampleTex:SetAllPoints(previewIconFrame)
    sampleTex:SetTexture(134400)
    if sampleTex.SetTexCoord then
        sampleTex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end

    local previewOverlay = nil
    addRefresher(function()
        local curTheme = Dropit:GetDropTheme()
        for _, tb in ipairs(themeButtons) do
            tb:SetSelected(curTheme.id == tb.themeId)
        end
        if Dropit.BagOverlay and Dropit.BagOverlay.CreatePreviewOverlay then
            if not previewOverlay then
                previewOverlay = Dropit.BagOverlay:CreatePreviewOverlay(previewIconFrame)
            end
            Dropit.BagOverlay:ApplyDropThemeToOverlay(previewOverlay, curTheme, 1.0)
        end
    end)

    local colorCard = CreateCard(appearPage, -158, 134, "Shop & Auction House Colors")

    local cbMerchant = CreateCheckbox(
        colorCard, 12, -36,
        "Auto-highlight bags when opening Shops & Auction House",
        function() return Dropit.db and Dropit.db.autoSellHelperAtMerchant ~= false end,
        function(v)
            Dropit.db.autoSellHelperAtMerchant = v
            Dropit.db.autoSellHelperAtAH = v
            if Dropit.BagOverlay then
                Dropit.BagOverlay:UpdateAllBags()
                Dropit.BagOverlay:UpdateToggleButtons()
                Dropit.BagOverlay:UpdateMerchantFrame()
            end
        end
    )
    addRefresher(function() cbMerchant:Refresh() end)

    local cbContextOrbit = CreateCheckbox(
        colorCard, 12, -62,
        "Animated orbit on Vendor items in Shop & AH items at Auction House",
        function() return Dropit.db and Dropit.db.contextOrbitAnimation ~= false end,
        function(v)
            Dropit.db.contextOrbitAnimation = v
            if Dropit.BagOverlay then
                Dropit.BagOverlay:UpdateAllBags()
            end
        end
    )
    addRefresher(function() cbContextOrbit:Refresh() end)

    local ahColorLabel = colorCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ahColorLabel:SetPoint("TOPLEFT", colorCard, "TOPLEFT", 16, -98)
    ahColorLabel:SetText("AH Color:")

    local ahSwatches = {}
    for i, cDef in ipairs(Dropit.SELL_COLORS) do
        local sw = CreateColorSwatch(colorCard, cDef, function(id)
            Dropit:SetAHColor(id)
        end)
        if i == 1 then
            sw:SetPoint("LEFT", ahColorLabel, "RIGHT", 8, 0)
        else
            sw:SetPoint("LEFT", ahSwatches[i - 1], "RIGHT", 3, 0)
        end
        ahSwatches[i] = sw
    end

    local vendorColorLabel = colorCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    vendorColorLabel:SetPoint("TOPLEFT", colorCard, "TOPLEFT", 282, -98)
    vendorColorLabel:SetText("Vendor Color:")

    local vendorSwatches = {}
    for i, cDef in ipairs(Dropit.SELL_COLORS) do
        local sw = CreateColorSwatch(colorCard, cDef, function(id)
            Dropit:SetVendorColor(id)
        end)
        if i == 1 then
            sw:SetPoint("LEFT", vendorColorLabel, "RIGHT", 8, 0)
        else
            sw:SetPoint("LEFT", vendorSwatches[i - 1], "RIGHT", 3, 0)
        end
        vendorSwatches[i] = sw
    end

    addRefresher(function()
        local ahId = (Dropit.db and Dropit.db.ahColorId) or "CYAN"
        local vId = (Dropit.db and Dropit.db.vendorColorId) or "YELLOW"
        for _, sw in ipairs(ahSwatches) do sw:SetSelected(sw.colorId == ahId) end
        for _, sw in ipairs(vendorSwatches) do sw:SetSelected(sw.colorId == vId) end
    end)

    local styleCard = CreateCard(appearPage, -304, 212, "Overlay Style, Strength & Rarity Indicator")

    local styleLabel = styleCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    styleLabel:SetPoint("TOPLEFT", styleCard, "TOPLEFT", 16, -38)
    styleLabel:SetText("Highlight style:")

    local styleButtons = {}
    for i, sDef in ipairs(STYLE_CHOICES) do
        local sb = CreateChoiceButton(styleCard, 96, 24, sDef.label)
        if i == 1 then
            sb:SetPoint("TOPLEFT", styleLabel, "BOTTOMLEFT", 0, -6)
        else
            sb:SetPoint("LEFT", styleButtons[i - 1], "RIGHT", 6, 0)
        end
        sb.styleId = sDef.id
        sb:SetScript("OnClick", function()
            Dropit.db.overlayStyle = sDef.id
            if Dropit.BagOverlay then
                Dropit.BagOverlay:UpdateAllBags()
                Dropit.BagOverlay:UpdateAuctionatorSelling()
                Dropit.BagOverlay:UpdateMerchantFrame()
            end
            SettingsPanel:Refresh()
        end)
        styleButtons[i] = sb
    end
    addRefresher(function()
        local cur = (Dropit.db and Dropit.db.overlayStyle) or "BOTH"
        for _, sb in ipairs(styleButtons) do
            sb:SetSelected(cur == sb.styleId)
        end
    end)

    local opacitySlider = CreateSliderControl(
        styleCard, 344, -38, 220, 10, 75, 5,
        "Tint opacity / strength:",
        function(v) return "|cFFFFD100" .. tostring(v) .. "%|r" end,
        function() return math.floor((((Dropit.db and Dropit.db.overlayOpacity) or 0.15) * 100) + 0.5) end,
        function(v)
            Dropit.db.overlayOpacity = v / 100
            if Dropit.BagOverlay then
                Dropit.BagOverlay:UpdateAllBags()
                Dropit.BagOverlay:UpdateAuctionatorSelling()
                Dropit.BagOverlay:UpdateMerchantFrame()
            end
            if previewOverlay and Dropit.BagOverlay then
                Dropit.BagOverlay:ApplyDropThemeToOverlay(previewOverlay, Dropit:GetDropTheme(), 1.0)
            end
            SettingsPanel:Refresh()
        end
    )
    addRefresher(function() opacitySlider:Refresh() end)

    local cbTags = CreateCheckbox(
        styleCard, 12, -92,
        "Show tiny \"AH\" / \"V\" corner text tags on bag & shop slots",
        function() return Dropit.db and Dropit.db.showCornerTags == true end,
        function(v)
            Dropit.db.showCornerTags = v
            if Dropit.BagOverlay then
                Dropit.BagOverlay:UpdateAllBags()
                Dropit.BagOverlay:UpdateAuctionatorSelling()
                Dropit.BagOverlay:UpdateMerchantFrame()
            end
            SettingsPanel:Refresh()
        end
    )
    addRefresher(function() cbTags:Refresh() end)

    -- Rarity indicator while AH / Vendor highlight is ON
    local rarityLabel = styleCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rarityLabel:SetPoint("TOPLEFT", styleCard, "TOPLEFT", 16, -124)
    rarityLabel:SetText("Item rarity indicator (when AH / Vendor highlight is active):")

    local rarityWidths = { OFF = 48, OUTER_BORDER = 96, TOP_FADE = 82, CORNER_TAG = 118 }
    local rarityButtons = {}
    for i, rDef in ipairs(Dropit.RARITY_INDICATOR_STYLES) do
        local rb = CreateChoiceButton(styleCard, rarityWidths[rDef.id] or 96, 24, rDef.label)
        if i == 1 then
            rb:SetPoint("TOPLEFT", rarityLabel, "BOTTOMLEFT", 0, -6)
        else
            rb:SetPoint("LEFT", rarityButtons[i - 1], "RIGHT", 6, 0)
        end
        rb.rarityStyleId = rDef.id
        rb:SetScript("OnClick", function()
            Dropit:SetRarityIndicatorStyle(rDef.id)
        end)
        rarityButtons[i] = rb
    end

    local rarityDesc = styleCard:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    rarityDesc:SetPoint("TOPLEFT", rarityButtons[1], "BOTTOMLEFT", 0, -7)
    rarityDesc:SetWidth(392)
    rarityDesc:SetJustifyH("LEFT")

    local rarityPreviewBox = CreateFrame("Frame", nil, styleCard, "BackdropTemplate")
    rarityPreviewBox:SetSize(136, 70)
    rarityPreviewBox:SetPoint("TOPRIGHT", styleCard, "TOPRIGHT", -16, -126)
    rarityPreviewBox:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    rarityPreviewBox:SetBackdropColor(0.05, 0.05, 0.08, 0.95)
    rarityPreviewBox:SetBackdropBorderColor(0.28, 0.28, 0.34, 0.95)

    local rarityPreviewCap = rarityPreviewBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    rarityPreviewCap:SetPoint("TOP", rarityPreviewBox, "TOP", 0, -5)
    rarityPreviewCap:SetText("AH Preview (Green / Epic)")

    local function createSellPreviewSlot(parent, xOffset, iconId, qr, qg, qb)
        local slot = CreateFrame("Frame", nil, parent)
        slot:SetSize(38, 38)
        slot:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", xOffset, 8)
        local tex = slot:CreateTexture(nil, "BACKGROUND")
        tex:SetAllPoints(slot)
        tex:SetTexture(iconId)
        if tex.SetTexCoord then
            tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        -- Simulated Blizzard native rarity border underneath Dropit's overlay
        local baseBorder = slot:CreateTexture(nil, "BORDER")
        baseBorder:SetTexture("Interface\\Common\\WhiteIconFrame")
        baseBorder:SetAllPoints(slot)
        baseBorder:SetVertexColor(qr, qg, qb, 1.0)
        return slot
    end

    local greenPreviewSlot = createSellPreviewSlot(rarityPreviewBox, 20, 135327, 0.12, 1.00, 0.00)
    local epicPreviewSlot = createSellPreviewSlot(rarityPreviewBox, 78, 132758, 0.72, 0.28, 1.00)
    local greenPreviewOverlay, epicPreviewOverlay = nil, nil

    addRefresher(function()
        local cur = Dropit:GetRarityIndicatorStyle()
        for _, rb in ipairs(rarityButtons) do
            rb:SetSelected(cur == rb.rarityStyleId)
        end
        local def = Dropit.RARITY_INDICATOR_MAP[cur]
        if def then
            rarityDesc:SetText("|cFFC8D2E0" .. def.desc .. "|r")
        end
        if Dropit.BagOverlay and Dropit.BagOverlay.CreatePreviewOverlay and Dropit.BagOverlay.ApplySellPreviewToOverlay then
            if not greenPreviewOverlay then
                greenPreviewOverlay = Dropit.BagOverlay:CreatePreviewOverlay(greenPreviewSlot)
            end
            if not epicPreviewOverlay then
                epicPreviewOverlay = Dropit.BagOverlay:CreatePreviewOverlay(epicPreviewSlot)
            end
            Dropit.BagOverlay:ApplySellPreviewToOverlay(greenPreviewOverlay, 2, "AH")
            Dropit.BagOverlay:ApplySellPreviewToOverlay(epicPreviewOverlay, 4, "AH")
        end
    end)

    -- =================================================================
    -- TAB 4: GENERAL & DATA
    -- =================================================================
    local generalPage = self.tabPages.GENERAL

    local uiCard = CreateCard(generalPage, 0, 126, "Tooltips & Minimap")

    local cbTooltip = CreateCheckbox(
        uiCard, 12, -36,
        "Show Dropit prices, recommendations & quest info in item tooltips",
        function() return Dropit.db and Dropit.db.showTooltipInfo ~= false end,
        function(v)
            Dropit.db.showTooltipInfo = v
        end
    )
    addRefresher(function() cbTooltip:Refresh() end)

    local cbMinimap = CreateCheckbox(
        uiCard, 12, -62,
        "Show draggable Minimap button",
        function() return Dropit.db and Dropit.db.showMinimapButton ~= false end,
        function(v)
            Dropit.db.showMinimapButton = v
            if Dropit.MinimapButton then
                Dropit.MinimapButton:UpdateVisibility()
            end
        end
    )
    addRefresher(function() cbMinimap:Refresh() end)

    local cbMinimapOrbit = CreateCheckbox(
        uiCard, 12, -88,
        "Animate red orbit around Minimap button",
        function() return Dropit.db and Dropit.db.minimapOrbitAnimation ~= false end,
        function(v)
            Dropit.db.minimapOrbitAnimation = v
            if Dropit.MinimapButton then
                Dropit.MinimapButton:UpdateOrbitVisibility()
            end
        end
    )
    addRefresher(function() cbMinimapOrbit:Refresh() end)

    local dataCard = CreateCard(generalPage, -138, 136, "Item Locking & Stored Data")

    local lockHint = dataCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lockHint:SetPoint("TOPLEFT", dataCard, "TOPLEFT", 16, -38)
    lockHint:SetText("Use |cFFFFD100Alt + Left-Click|r (outside AH) or |cFFFFD100Ctrl + Shift + Left-Click|r on any bag item to lock/unlock it.")

    local clearLockBtn = CreateChoiceButton(dataCard, 174, 24, "")
    clearLockBtn:SetPoint("TOPLEFT", dataCard, "TOPLEFT", 16, -64)
    clearLockBtn:SetScript("OnClick", function()
        Dropit:ClearLockedItems()
        SettingsPanel:Refresh()
    end)

    local clearIgnoreBtn = CreateChoiceButton(dataCard, 174, 24, "")
    clearIgnoreBtn:SetPoint("LEFT", clearLockBtn, "RIGHT", 10, 0)
    clearIgnoreBtn:SetScript("OnClick", function()
        Dropit:ClearIgnoredItems()
        SettingsPanel:Refresh()
    end)

    local clearExpiredBtn = CreateChoiceButton(dataCard, 174, 24, "")
    clearExpiredBtn:SetPoint("LEFT", clearIgnoreBtn, "RIGHT", 10, 0)
    clearExpiredBtn:SetScript("OnClick", function()
        if Dropit.MailTracker then
            Dropit.MailTracker:ClearAll()
        end
        SettingsPanel:Refresh()
    end)

    local openWindowBtn = CreateChoiceButton(dataCard, 210, 24, "Open Bag List Window (/dropit)")
    openWindowBtn:SetPoint("TOPLEFT", clearLockBtn, "BOTTOMLEFT", 0, -10)
    openWindowBtn:SetScript("OnClick", function()
        if Dropit.UI then
            Dropit.UI:ToggleManual()
        end
    end)

    local statusCard = CreateCard(generalPage, -286, 152, "Price Sources & Quick Commands")

    local sourceStatus = statusCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sourceStatus:SetPoint("TOPLEFT", statusCard, "TOPLEFT", 16, -38)

    local prioLabel = statusCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    prioLabel:SetPoint("TOPLEFT", statusCard, "TOPLEFT", 16, -64)
    prioLabel:SetText("AH Price Priority:")

    local prioTSMBtn = CreateChoiceButton(statusCard, 154, 21, "TSM First (Auto)")
    prioTSMBtn:SetPoint("LEFT", prioLabel, "RIGHT", 10, 0)
    prioTSMBtn:SetScript("OnClick", function()
        Dropit.db.ahPriceSourcePriority = "TSM_FIRST"
        if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        SettingsPanel:Refresh()
    end)

    local prioAuctBtn = CreateChoiceButton(statusCard, 134, 21, "Auctionator First")
    prioAuctBtn:SetPoint("LEFT", prioTSMBtn, "RIGHT", 6, 0)
    prioAuctBtn:SetScript("OnClick", function()
        Dropit.db.ahPriceSourcePriority = "AUCTIONATOR_FIRST"
        if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        SettingsPanel:Refresh()
    end)

    local cmdLine1 = statusCard:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    cmdLine1:SetPoint("TOPLEFT", statusCard, "TOPLEFT", 16, -96)
    cmdLine1:SetText("|cFFFFD100/dropit|r  Open list     |cFFFFD100/dropit sell|r  Toggle bag colors     |cFFFFD100/dropit ahquality|r  Min AH quality")

    local cmdLine2 = statusCard:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    cmdLine2:SetPoint("TOPLEFT", statusCard, "TOPLEFT", 16, -118)
    cmdLine2:SetText("|cFFFFD100/dropit settings|r  Open this panel     |cFFFFD100/dropit quickdrop move|r  Move Quick-Drop     |cFFFFD100/dropit help|r  All")

    addRefresher(function()
        clearLockBtn.label:SetText(string.format("Unlock All (%d)", Dropit:GetLockedItemCount()))
        local ignoredCount = 0
        if Dropit.db and Dropit.db.ignoredItems then
            for _ in pairs(Dropit.db.ignoredItems) do
                ignoredCount = ignoredCount + 1
            end
        end
        clearIgnoreBtn.label:SetText(string.format("Clear Protected (%d)", ignoredCount))
        local expCount = (Dropit.MailTracker and Dropit.MailTracker:GetTrackedCount()) or 0
        clearExpiredBtn.label:SetText(string.format("Clear Expired (%d)", expCount))
        if Dropit.Pricing then
            sourceStatus:SetText("Active AH Source: |cFFFFD100" .. Dropit.Pricing:GetActivePriceSourcesSummary() .. "|r")
            local prio = Dropit.Pricing:GetPriceSourcePriority()
            prioTSMBtn:SetSelected(prio == "TSM_FIRST")
            prioAuctBtn:SetSelected(prio == "AUCTIONATOR_FIRST")
        end
    end)

    panel:SetScript("OnShow", function()
        SettingsPanel:Refresh()
    end)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, "Dropit")
        if category then
            Settings.RegisterAddOnCategory(category)
            self.category = category
            self.categoryID = category.ID
        end
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end

    self:SelectTab("DROP")
end

function SettingsPanel:Refresh()
    if not self.refreshers then
        return
    end
    for _, fn in ipairs(self.refreshers) do
        fn()
    end
end

function SettingsPanel:Open()
    if not self.panel then
        self:Init()
    end
    if Settings and Settings.OpenToCategory and self.categoryID then
        Settings.OpenToCategory(self.categoryID)
    elseif InterfaceOptionsFrame_OpenToCategory and self.panel then
        InterfaceOptionsFrame_OpenToCategory(self.panel)
    elseif Dropit.UI then
        Dropit.UI:ToggleManual()
        Dropit.UI:SelectTab("SETTINGS")
    end
end
