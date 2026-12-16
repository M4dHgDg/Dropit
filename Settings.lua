local _, ns = ...
local Dropit = ns.Dropit

local SettingsPanel = {}
Dropit.SettingsPanel = SettingsPanel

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

local function CreateSectionHeader(parent, x, y, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetText("|cFFFFD100" .. text .. "|r")

    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1.0, 0.82, 0.0, 0.25)
    line:SetSize(560, 1)
    line:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -3)
    return fs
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
    btn:SetSize(22, 20)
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
    holder:SetSize(width + 16, 20)

    local eb = CreateFrame("EditBox", nil, holder, "BackdropTemplate")
    eb:SetSize(width, 20)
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
    eb:SetBackdropColor(0.08, 0.08, 0.11, 0.95)
    eb:SetBackdropBorderColor(0.35, 0.35, 0.42, 0.95)

    local suffix = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    suffix:SetPoint("LEFT", eb, "RIGHT", 3, 0)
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
    lbl:SetPoint("LEFT", cb, "RIGHT", 4, 0)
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
    holder:SetSize(width, 36)

    local title = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    title:SetText(titleText)

    local valText = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    valText:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)

    local slider = CreateFrame("Slider", nil, holder, "BackdropTemplate")
    slider:SetOrientation("HORIZONTAL")
    slider:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -16)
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
    slider:SetBackdropColor(0.08, 0.08, 0.11, 0.95)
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

function SettingsPanel:Init()
    if self.panel or not CreateFrame then
        return
    end

    local panel = CreateFrame("Frame", "DropitBlizzSettingsPanel", UIParent)
    panel.name = "Dropit"
    self.panel = panel
    self.refreshers = {}

    local function addRefresher(fn)
        self.refreshers[#self.refreshers + 1] = fn
    end

    local header = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    header:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -12)
    header:SetText("|cFFFFD100Dropit|r  |cFF999999v" .. Dropit.VERSION .. "|r")

    local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
    desc:SetText("Smart bag space helper, animated drop themes, Ctrl+Shift+Click item locking, and Shop/AH sell colorizer.")

    -- =================================================================
    -- SECTION 1: DROP HIGHLIGHT & THEMES
    -- =================================================================
    CreateSectionHeader(panel, 16, -46, "Drop Highlight (Low Bag Space)")

    local cbDrop = CreateCheckbox(
        panel, 14, -64,
        "Highlight cheapest stack to drop (full value)",
        function() return Dropit.db and Dropit.db.highlightDropOnLowBags ~= false end,
        function(v)
            Dropit.db.highlightDropOnLowBags = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        end
    )
    addRefresher(function() cbDrop:Refresh() end)

    local cbLootSwap = CreateCheckbox(
        panel, 315, -64,
        "Loot Swap card when bags are full",
        function() return Dropit.db and Dropit.db.enableLootSwap ~= false end,
        function(v)
            Dropit.db.enableLootSwap = v
            if not v and Dropit.LootSwap then Dropit.LootSwap:Hide() end
        end
    )
    addRefresher(function() cbLootSwap:Refresh() end)

    local cbDropCompletedQ = CreateCheckbox(
        panel, 14, -84,
        "Drop completed / abandoned grey quest items",
        function() return Dropit.db and Dropit.db.dropCompletedQuestItems ~= false end,
        function(v)
            Dropit.db.dropCompletedQuestItems = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        end
    )
    addRefresher(function() cbDropCompletedQ:Refresh() end)

    local cbDropGreyActiveQ = CreateCheckbox(
        panel, 315, -84,
        "Also allow dropping active grey quests",
        function() return Dropit.db and Dropit.db.dropGreyActiveQuests == true end,
        function(v)
            Dropit.db.dropGreyActiveQuests = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        end
    )
    addRefresher(function() cbDropGreyActiveQ:Refresh() end)

    local thresholdSlider = CreateSliderControl(
        panel, 16, -110, 290, 1, 100, 1,
        "Highlight when free bag slots are fewer than:",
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
        local pb = CreateChoiceButton(panel, preset.val >= 100 and 52 or 34, 20, preset.label)
        if i == 1 then
            pb:SetPoint("LEFT", thresholdSlider, "RIGHT", 12, -6)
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
        panel, 16, -150, 210, 1, 5, 1,
        "Items highlighted at once:",
        function(v) return "|cFFFFD100" .. tostring(v) .. "|r" end,
        function() return (Dropit.db and Dropit.db.dropHighlightCount) or 1 end,
        function(v)
            Dropit.db.dropHighlightCount = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        end
    )
    addRefresher(function() countSlider:Refresh() end)

    local qualLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    qualLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 250, -150)
    qualLabel:SetText("Max drop quality:")

    local qualButtons = {}
    for i, qDef in ipairs(QUALITY_CHOICES) do
        local qb = CreateChoiceButton(panel, 68, 21, "|c" .. qDef.color .. qDef.label .. "|r")
        if i == 1 then
            qb:SetPoint("TOPLEFT", qualLabel, "BOTTOMLEFT", 0, -4)
        else
            qb:SetPoint("LEFT", qualButtons[i - 1], "RIGHT", 4, 0)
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

    local themeLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    themeLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -190)
    themeLabel:SetText("Drop highlight theme (live preview):")

    local themeButtons = {}
    local cols = 2
    local btnW = 195
    local btnH = 21
    for i, theme in ipairs(Dropit.DROP_THEMES) do
        local row = math.floor((i - 1) / cols)
        local col = (i - 1) % cols
        local tb = CreateChoiceButton(panel, btnW, btnH, theme.name)
        tb:SetPoint("TOPLEFT", themeLabel, "BOTTOMLEFT", col * (btnW + 6), -4 - (row * (btnH + 4)))
        tb.themeId = theme.id
        tb:SetScript("OnClick", function()
            Dropit:SetDropTheme(theme.id)
            SettingsPanel:Refresh()
        end)
        themeButtons[i] = tb
    end

    local previewBox = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    previewBox:SetSize(130, 71)
    previewBox:SetPoint("TOPLEFT", themeLabel, "BOTTOMLEFT", 2 * (btnW + 6) + 12, -4)
    previewBox:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    previewBox:SetBackdropColor(0.06, 0.06, 0.09, 0.95)
    previewBox:SetBackdropBorderColor(0.28, 0.28, 0.34, 0.95)

    local previewCaption = previewBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    previewCaption:SetPoint("TOP", previewBox, "TOP", 0, -4)
    previewCaption:SetText("Live Preview")

    local previewIconFrame = CreateFrame("Frame", nil, previewBox)
    previewIconFrame:SetSize(38, 38)
    previewIconFrame:SetPoint("CENTER", previewBox, "CENTER", 0, -7)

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

    -- =================================================================
    -- SECTION 2: SHOP & AH SELL HELPER, COLORS & PROFIT THRESHOLDS
    -- =================================================================
    CreateSectionHeader(panel, 16, -284, "Shop & Auction House Sell Helper")

    local cbMerchant = CreateCheckbox(
        panel, 14, -302,
        "Auto-highlight bags in Shops & Auction House",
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
        panel, 286, -302,
        "Animated Orbit in Shop (Vendor) & AH (AH)",
        function() return Dropit.db and Dropit.db.contextOrbitAnimation ~= false end,
        function(v)
            Dropit.db.contextOrbitAnimation = v
            if Dropit.BagOverlay then
                Dropit.BagOverlay:UpdateAllBags()
            end
        end
    )
    addRefresher(function() cbContextOrbit:Refresh() end)

    local ahColorLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ahColorLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -328)
    ahColorLabel:SetText("AH Color:")

    local ahSwatches = {}
    for i, cDef in ipairs(Dropit.SELL_COLORS) do
        local sw = CreateColorSwatch(panel, cDef, function(id)
            Dropit:SetAHColor(id)
        end)
        if i == 1 then
            sw:SetPoint("LEFT", ahColorLabel, "RIGHT", 8, 0)
        else
            sw:SetPoint("LEFT", ahSwatches[i - 1], "RIGHT", 4, 0)
        end
        ahSwatches[i] = sw
    end

    local vendorColorLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    vendorColorLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 286, -328)
    vendorColorLabel:SetText("Vendor Color:")

    local vendorSwatches = {}
    for i, cDef in ipairs(Dropit.SELL_COLORS) do
        local sw = CreateColorSwatch(panel, cDef, function(id)
            Dropit:SetVendorColor(id)
        end)
        if i == 1 then
            sw:SetPoint("LEFT", vendorColorLabel, "RIGHT", 8, 0)
        else
            sw:SetPoint("LEFT", vendorSwatches[i - 1], "RIGHT", 4, 0)
        end
        vendorSwatches[i] = sw
    end

    addRefresher(function()
        local ahId = (Dropit.db and Dropit.db.ahColorId) or "BLUE"
        local vId = (Dropit.db and Dropit.db.vendorColorId) or "GREEN"
        for _, sw in ipairs(ahSwatches) do sw:SetSelected(sw.colorId == ahId) end
        for _, sw in ipairs(vendorSwatches) do sw:SetSelected(sw.colorId == vId) end
    end)

    local ahSlider = CreateSliderControl(
        panel, 16, -354, 240, 0, 100, 5,
        "Min AH margin (% over vendor):",
        function(v) return "|cFF40B8FF+" .. tostring(v) .. "%|r" end,
        function() return (Dropit.db and Dropit.db.ahProfitPercent) or 10 end,
        function(v)
            Dropit.db.ahProfitPercent = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        end
    )
    addRefresher(function() ahSlider:Refresh() end)

    local styleLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    styleLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 286, -354)
    styleLabel:SetText("Highlight style:")

    local styleButtons = {}
    for i, sDef in ipairs(STYLE_CHOICES) do
        local sb = CreateChoiceButton(panel, 88, 21, sDef.label)
        if i == 1 then
            sb:SetPoint("TOPLEFT", styleLabel, "BOTTOMLEFT", 0, -4)
        else
            sb:SetPoint("LEFT", styleButtons[i - 1], "RIGHT", 4, 0)
        end
        sb.styleId = sDef.id
        sb:SetScript("OnClick", function()
            Dropit.db.overlayStyle = sDef.id
            if Dropit.BagOverlay then
                Dropit.BagOverlay:UpdateAllBags()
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

    local minProfitLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    minProfitLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -394)
    minProfitLabel:SetText("Min AH profit (skip tiny copper gains):")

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

    goldBox = CreateNumericBox(panel, 36, "|cFFFFD700g|r", CommitMinProfitBoxes)
    goldBox:SetPoint("TOPLEFT", minProfitLabel, "BOTTOMLEFT", 0, -5)
    silverBox = CreateNumericBox(panel, 32, "|cFFC7C7CFs|r", CommitMinProfitBoxes)
    silverBox:SetPoint("LEFT", goldBox, "RIGHT", 6, 0)
    copperBox = CreateNumericBox(panel, 32, "|cFFEDA55Fc|r", CommitMinProfitBoxes)
    copperBox:SetPoint("LEFT", silverBox, "RIGHT", 6, 0)

    local profitPresetButtons = {}
    for i, pr in ipairs(MIN_PROFIT_PRESETS) do
        local pb = CreateChoiceButton(panel, 38, 20, pr.label)
        if i == 1 then
            pb:SetPoint("LEFT", copperBox, "RIGHT", 14, 0)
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

    local opacitySlider = CreateSliderControl(
        panel, 16, -438, 240, 10, 75, 5,
        "Tint opacity / strength:",
        function(v) return "|cFFFFD100" .. tostring(v) .. "%|r" end,
        function() return math.floor((((Dropit.db and Dropit.db.overlayOpacity) or 0.35) * 100) + 0.5) end,
        function(v)
            Dropit.db.overlayOpacity = v / 100
            if Dropit.BagOverlay then
                Dropit.BagOverlay:UpdateAllBags()
                Dropit.BagOverlay:UpdateMerchantFrame()
            end
            if previewOverlay and Dropit.BagOverlay then
                Dropit.BagOverlay:ApplyDropThemeToOverlay(previewOverlay, Dropit:GetDropTheme(), 1.0)
            end
        end
    )
    addRefresher(function() opacitySlider:Refresh() end)

    local cbCut = CreateCheckbox(
        panel, 286, -438,
        "Deduct 5% AH cut in comparisons",
        function() return Dropit.db and Dropit.db.includeAHCut ~= false end,
        function(v)
            Dropit.db.includeAHCut = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        end
    )
    addRefresher(function() cbCut:Refresh() end)

    local cbTags = CreateCheckbox(
        panel, 286, -458,
        "Show AH / V corner text tags",
        function() return Dropit.db and Dropit.db.showCornerTags == true end,
        function(v)
            Dropit.db.showCornerTags = v
            if Dropit.BagOverlay then
                Dropit.BagOverlay:UpdateAllBags()
                Dropit.BagOverlay:UpdateMerchantFrame()
            end
        end
    )
    addRefresher(function() cbTags:Refresh() end)

    local cbTooltip = CreateCheckbox(
        panel, 14, -478,
        "Show Dropit price & quest info in tooltips",
        function() return Dropit.db and Dropit.db.showTooltipInfo ~= false end,
        function(v)
            Dropit.db.showTooltipInfo = v
        end
    )
    addRefresher(function() cbTooltip:Refresh() end)

    local cbMinimap = CreateCheckbox(
        panel, 286, -478,
        "Show Minimap button",
        function() return Dropit.db and Dropit.db.showMinimapButton ~= false end,
        function(v)
            Dropit.db.showMinimapButton = v
            if Dropit.MinimapButton then
                Dropit.MinimapButton:UpdateVisibility()
            end
        end
    )
    addRefresher(function() cbMinimap:Refresh() end)

    local cbPoorAH = CreateCheckbox(
        panel, 14, -498,
        "Include Poor (grey) items in AH pricing",
        function() return Dropit.db and Dropit.db.includePoorInAH ~= false end,
        function(v)
            Dropit.db.includePoorInAH = v
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        end
    )
    addRefresher(function() cbPoorAH:Refresh() end)

    local cbMinimapOrbit = CreateCheckbox(
        panel, 286, -498,
        "Animate red orbit on Minimap button",
        function() return Dropit.db and Dropit.db.minimapOrbitAnimation ~= false end,
        function(v)
            Dropit.db.minimapOrbitAnimation = v
            if Dropit.MinimapButton then
                Dropit.MinimapButton:UpdateOrbitVisibility()
            end
        end
    )
    addRefresher(function() cbMinimapOrbit:Refresh() end)

    local expiredLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    expiredLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -524)
    expiredLabel:SetText("Switch to Vendor after AH expires (non-stackable <= Uncommon):")

    local EXPIRED_PRESETS = {
        { label = "Off", val = 0 },
        { label = "1x",  val = 1 },
        { label = "2x",  val = 2 },
        { label = "3x",  val = 3 },
        { label = "5x",  val = 5 },
    }
    local expiredButtons = {}
    for i, ep in ipairs(EXPIRED_PRESETS) do
        local eb = CreateChoiceButton(panel, 44, 20, ep.label)
        if i == 1 then
            eb:SetPoint("LEFT", expiredLabel, "RIGHT", 10, 0)
        else
            eb:SetPoint("LEFT", expiredButtons[i - 1], "RIGHT", 4, 0)
        end
        eb.presetVal = ep.val
        eb:SetScript("OnClick", function()
            Dropit.db.maxAHExpired = ep.val
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
            SettingsPanel:Refresh()
        end)
        expiredButtons[i] = eb
    end
    addRefresher(function()
        local cur = (Dropit.db and Dropit.db.maxAHExpired)
        if cur == nil then cur = 2 end
        for _, eb in ipairs(expiredButtons) do
            eb:SetSelected(cur == eb.presetVal)
        end
    end)

    -- =================================================================
    -- SECTION 3: LOCKS & ACTIONS
    -- =================================================================
    CreateSectionHeader(panel, 16, -552, "Item Locking (Ctrl + Shift + Left-Click) & Actions")

    local clearLockBtn = CreateChoiceButton(panel, 150, 23, "")
    clearLockBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -572)
    clearLockBtn:SetScript("OnClick", function()
        Dropit:ClearLockedItems()
        SettingsPanel:Refresh()
    end)

    local clearIgnoreBtn = CreateChoiceButton(panel, 145, 23, "")
    clearIgnoreBtn:SetPoint("LEFT", clearLockBtn, "RIGHT", 6, 0)
    clearIgnoreBtn:SetScript("OnClick", function()
        Dropit:ClearIgnoredItems()
        SettingsPanel:Refresh()
    end)

    local clearExpiredBtn = CreateChoiceButton(panel, 145, 23, "")
    clearExpiredBtn:SetPoint("LEFT", clearIgnoreBtn, "RIGHT", 6, 0)
    clearExpiredBtn:SetScript("OnClick", function()
        if Dropit.MailTracker then
            Dropit.MailTracker:ClearAll()
        end
        SettingsPanel:Refresh()
    end)

    local openWindowBtn = CreateChoiceButton(panel, 118, 23, "List (/dropit)")
    openWindowBtn:SetPoint("LEFT", clearExpiredBtn, "RIGHT", 6, 0)
    openWindowBtn:SetScript("OnClick", function()
        if Dropit.UI then
            Dropit.UI:ToggleManual()
        end
    end)

    local sourceStatus = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sourceStatus:SetPoint("TOPLEFT", clearLockBtn, "BOTTOMLEFT", 0, -8)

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
            sourceStatus:SetText("Active AH Source: |cFFFFD100" .. Dropit.Pricing:GetActivePriceSourcesSummary() .. "|r   |   Tip: |cFFFFFFFFCtrl + Shift + Left-Click|r any bag item to lock it.")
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

    self:Refresh()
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
