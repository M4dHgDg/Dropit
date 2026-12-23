local ADDON_NAME, ns = ...

local Dropit = {}
ns.Dropit = Dropit
_G.Dropit = Dropit

Dropit.ADDON_NAME = ADDON_NAME
Dropit.VERSION = "1.6.1"

-- 12.0 / Forever 1.60.1 combat & instance secret-value guard
Dropit.IsSecret = issecretvalue or function() return false end

-- Default account-wide settings
Dropit.DEFAULTS = {
    enabled = true,
    freeSlotThreshold = 5,           -- Highlight drop candidate when general free slots < 5
    ahProfitPercent = 10,            -- AH must beat Vendor by at least 10%
    ahMinProfitCopper = 20,          -- Minimum total stack profit over vendor in copper (default 20c)
    includeAHCut = true,             -- Account for 5% Auction House cut when comparing AH vs Vendor
    ahPriceSourcePriority = "TSM_FIRST", -- "TSM_FIRST" (TSM -> Auctionator -> Cache) or "AUCTIONATOR_FIRST"
    ahMinQualityMode = "COMMON_MATS",-- POOR, COMMON, COMMON_MATS (grey & white gear = Vendor; white mats/recipes = AH), UNCOMMON
    skipVendorConsumables = true,    -- Never flag consumables (potions, food, drink, elixirs, scrolls) as Vendor items
    includePoorInAH = false,         -- Legacy mirror (true only when ahMinQualityMode == "POOR")
    maxAHExpired = 2,                -- Auto-switch non-stackable <= Uncommon items to Vendor after N AH expirations (0 = Off)
    maxDropQuality = 2,              -- 0=Poor, 1=Common, 2=Uncommon, 3=Rare (default protects Rare/Epic)
    showTooltipInfo = true,          -- Add Vendor/AH & quest recommendation lines to item tooltips
    sellHelperActive = false,        -- Manual toggle state for bag colorizer button
    autoSellHelperAtMerchant = true, -- Automatically show AH/Vendor colors when a shop opens
    autoSellHelperAtAH = true,       -- Automatically show AH/Vendor colors when the Auction House opens
    enableMerchantPanel = true,      -- Show docked Vendor quick-sell panel beside MerchantFrame
    merchantFilters = {              -- Persistent quick-exclude filters for the Vendor panel
        removeCloths = false,
        removeReagents = false,
        removeAmmo = false,
        removeConsumables = false,
        removeTradeGoods = false,
        removeUncommonPlus = false,
    },
    contextOrbitAnimation = true,    -- Animated orbit on Vendor items in Shop & AH items at Auction House
    ahColorId = "CYAN",              -- Configurable AH highlight color (default Cyan)
    vendorColorId = "YELLOW",        -- Configurable Vendor highlight color (default Yellow)
    highlightDropOnLowBags = true,   -- Highlight cheapest item(s) when free slots < threshold
    lowBagLootAlert = true,          -- Show on-screen & chat alert when looting with low bag space
    enableQuickDrop = true,          -- Show compact floating Quick-Drop icon button when bag space is low
    dropHighlightCount = 1,          -- How many cheapest stacks to highlight in-bag (default 1)
    enableLootSwap = true,           -- Show Loot Swap comparison card when loot won't fit in bags
    dropCompletedQuestItems = true,  -- Suggest dropping leftover completed & abandoned grey quest items
    dropGreyActiveQuests = false,    -- Also allow dropping active grey quest items still in your quest log
    dropTheme = "SOFT_RED",          -- Drop highlight theme (SOFT_RED, BLUE_ORBIT, RED_ORBIT, GOLD_ORBIT, BLUE_PULSE, RED_PULSE)
    overlayStyle = "BOTH",           -- "BOTH" (colored tint + border), "TINT" (translucent fill), "BORDER" (border only)
    rarityIndicatorStyle = "TOP_FADE", -- "OFF", "OUTER_BORDER", "TOP_FADE", "CORNER_TAG"
    overlayOpacity = 0.15,           -- Translucent color fill opacity (0.10 - 0.75, default 15%)
    showCornerTags = false,          -- Optional tiny "AH" / "V" corner text badge
    showMinimapButton = true,        -- Show draggable Dropit button around the Minimap
    minimapOrbitAnimation = true,    -- Show animated circular red orbit around the Minimap button
    minimapAngle = 225,              -- Saved angle around Minimap (degrees)
    minimapIcon = { hide = false, minimapPos = 225 }, -- LibDBIcon-1.0 saved state
    configVersion = 4,               -- Internal migration version
    position = nil,                  -- Saved frame position { point, relativePoint, x, y }
    quickDropPos = nil,              -- Saved floating Quick-Drop button position { point, relativePoint, x, y }
    ignoredItems = {},               -- [itemID] = true (excluded from Drop Helper suggestions)
    learnedQuests = {},              -- [itemID] = { [questID] = { name, level, faction } }
    ahCache = {},                    -- [realmKey] = { [itemID] = { price = copper, time = timestamp } }
}

-- Selectable minimum item quality rules for Auction House recommendations
Dropit.AH_QUALITY_MODES = {
    {
        id = "POOR",
        label = "Poor+",
        color = "FF9D9D9D",
        desc = "Check AH prices for all tradeable items, including grey (Poor) junk.",
    },
    {
        id = "COMMON",
        label = "Common+",
        color = "FFFFFFFF",
        desc = "Grey items always go to Vendor. All white (Common) and higher items check AH.",
    },
    {
        id = "COMMON_MATS",
        label = "Common (Mats)",
        color = "FFFFE082",
        desc = "Grey & white gear/ammo go to Vendor. White Trade Goods, Consumables, Misc turn-ins, Recipes & Bags check AH.",
    },
    {
        id = "UNCOMMON",
        label = "Uncommon+",
        color = "FF1EFF00",
        desc = "All grey & white items always go to Vendor. Only Green (Uncommon) and higher check AH.",
    },
}

Dropit.AH_QUALITY_MODE_MAP = {}
for _, m in ipairs(Dropit.AH_QUALITY_MODES) do
    Dropit.AH_QUALITY_MODE_MAP[m.id] = m
end

function Dropit:GetAHQualityMode()
    local id = self.db and self.db.ahMinQualityMode
    if id and self.AH_QUALITY_MODE_MAP[id] then
        return id
    end
    if self.db and self.db.includePoorInAH == true then
        return "POOR"
    end
    return "COMMON_MATS"
end

function Dropit:SetAHQualityMode(modeId)
    if not self.db or not self.AH_QUALITY_MODE_MAP[modeId] then
        return
    end
    self.db.ahMinQualityMode = modeId
    self.db.includePoorInAH = (modeId == "POOR")
    if self.Scanner then
        self.Scanner:Refresh(true)
    end
    if self.SettingsPanel then
        self.SettingsPanel:Refresh()
    end
end

-- Selectable rarity-preserving styles shown while AH / Vendor highlight is active
Dropit.RARITY_INDICATOR_STYLES = {
    {
        id = "OFF",
        label = "Off",
        desc = "Standard solid AH / Vendor highlight (full border + tint).",
    },
    {
        id = "OUTER_BORDER",
        label = "Outer Rarity",
        desc = "Outer frame shows the item's rarity color (Uncommon+); inner tint & orbit show AH / Vendor.",
    },
    {
        id = "TOP_FADE",
        label = "Top Fade",
        desc = "AH / Vendor color across the top fading down both sides; inside fades upward from the item's rarity color at the bottom to clear at the top.",
    },
    {
        id = "CORNER_TAG",
        label = "Tag Only (AH/V)",
        desc = "Leaves the entire item icon and original rarity border untouched; shows only a crisp AH or V badge in the top-left corner.",
    },
}

Dropit.RARITY_INDICATOR_MAP = {}
for _, s in ipairs(Dropit.RARITY_INDICATOR_STYLES) do
    Dropit.RARITY_INDICATOR_MAP[s.id] = s
end

function Dropit:GetRarityIndicatorStyle()
    local id = self.db and self.db.rarityIndicatorStyle
    if id and self.RARITY_INDICATOR_MAP[id] then
        return id
    end
    return "TOP_FADE"
end

function Dropit:SetRarityIndicatorStyle(styleId)
    if not self.db or not self.RARITY_INDICATOR_MAP[styleId] then
        return
    end
    self.db.rarityIndicatorStyle = styleId
    if self.BagOverlay then
        self.BagOverlay:UpdateAllBags()
        self.BagOverlay:UpdateAuctionatorSelling()
        self.BagOverlay:UpdateMerchantFrame()
    end
    if self.SettingsPanel then
        self.SettingsPanel:Refresh()
    end
end

-- Selectable themes for highlighting the recommended item(s) to drop
Dropit.DROP_THEMES = {
    { id = "SOFT_RED",   name = "Soft Red Highlight",      mode = "STATIC", r = 0.95, g = 0.25, b = 0.22 },
    { id = "BLUE_ORBIT", name = "Blue Orbit (Animated)",   mode = "ORBIT",  r = 0.20, g = 0.72, b = 1.00 },
    { id = "RED_ORBIT",  name = "Red Orbit (Animated)",    mode = "ORBIT",  r = 1.00, g = 0.26, b = 0.22 },
    { id = "GOLD_ORBIT", name = "Gold Orbit (Animated)",   mode = "ORBIT",  r = 1.00, g = 0.82, b = 0.15 },
    { id = "BLUE_PULSE", name = "Blue Pulse (Animated)",   mode = "PULSE",  r = 0.22, g = 0.75, b = 1.00 },
    { id = "RED_PULSE",  name = "Red Pulse (Animated)",    mode = "PULSE",  r = 1.00, g = 0.25, b = 0.22 },
}

Dropit.DROP_THEME_MAP = {}
for _, t in ipairs(Dropit.DROP_THEMES) do
    Dropit.DROP_THEME_MAP[t.id] = t
end

function Dropit:GetDropTheme(themeId)
    local id = themeId or (self.db and self.db.dropTheme) or "SOFT_RED"
    return self.DROP_THEME_MAP[id] or self.DROP_THEMES[1]
end

function Dropit:SetDropTheme(themeId)
    if not self.db or not self.DROP_THEME_MAP[themeId] then
        return
    end
    self.db.dropTheme = themeId
    if self.BagOverlay then
        self.BagOverlay:UpdateAllBags()
    end
    if self.SettingsPanel then
        self.SettingsPanel:Refresh()
    end
end

function Dropit:CycleDropTheme()
    local cur = (self.db and self.db.dropTheme) or "SOFT_RED"
    local nextTheme = self.DROP_THEMES[1]
    for i, t in ipairs(self.DROP_THEMES) do
        if t.id == cur then
            nextTheme = self.DROP_THEMES[(i % #self.DROP_THEMES) + 1]
            break
        end
    end
    self:SetDropTheme(nextTheme.id)
    return nextTheme
end

-- Items that should NEVER be suggested to drop and NEVER colored as sellable
Dropit.UNSELLABLE_ITEMS = {
    [6265] = true,  -- Soul Shard
    [6948] = true,  -- Hearthstone
}

-- Gathering, profession tools, and class spell reagents completely ignored by Dropit
Dropit.PROFESSION_TOOLS = {
    -- Mining
    [2901]   = true, -- Mining Pick
    [6206]   = true, -- Mining Pick (Forever / Classic variant)
    [259229] = true, -- WoW Forever Mining tool
    -- Skinning
    [7005]   = true, -- Skinning Knife
    [12709]  = true, -- Finkle's Skinner
    [19901]  = true, -- Zulian Slicer
    [269716] = true, -- WoW Forever Skinning tool
    -- Blacksmithing & Engineering tools
    [5956]   = true, -- Blacksmith Hammer
    [285280] = true, -- WoW Forever Blacksmith/Engineering tool
    [285281] = true, -- WoW Forever Blacksmith/Engineering tool
    -- Engineering
    [6219]   = true, -- Arclight Spanner
    [10498]  = true, -- Gyromatic Micro-Adjustor
    -- Enchanting Rods
    [6218]   = true, -- Runed Copper Rod
    [6339]   = true, -- Runed Silver Rod
    [11130]  = true, -- Runed Golden Rod
    [11145]  = true, -- Runed Truesilver Rod
    [16207]  = true, -- Runed Arcanite Rod
    -- Alchemy / Cooking / Utility
    [9149]   = true, -- Philosopher's Stone
    [13503]  = true, -- Alchemist's Stone
    [12384]  = true, -- Cache of Mau'ari
    [4471]   = true, -- Flint and Tinder
    [5060]   = true, -- Thieves' Tools
    -- Fishing Poles & Tackle
    [6256]   = true, -- Fishing Pole
    [6365]   = true, -- Strong Fishing Pole
    [6366]   = true, -- Darkwood Fishing Pole
    [6367]   = true, -- Big Iron Fishing Pole
    [12225]  = true, -- Blump Family Fishing Pole
    [19022]  = true, -- Nat Pagle's Extreme Angler FC-5000
    [19970]  = true, -- Arcanite Fishing Pole
    [19972]  = true, -- Lucky Fishing Hat
    [19969]  = true, -- Nat Pagle's Extreme Anglin' Boots
    [19979]  = true, -- Hook of the Master Angler
    -- Rogue Poisons & Powders
    [6947]   = true, -- Instant Poison
    [6949]   = true, -- Instant Poison II
    [6950]   = true, -- Instant Poison III
    [8926]   = true, -- Instant Poison IV
    [8927]   = true, -- Instant Poison V
    [8928]   = true, -- Instant Poison VI
    [2892]   = true, -- Deadly Poison
    [2893]   = true, -- Deadly Poison II
    [8984]   = true, -- Deadly Poison III
    [8985]   = true, -- Deadly Poison IV
    [20844]  = true, -- Deadly Poison V
    [3775]   = true, -- Crippling Poison
    [3776]   = true, -- Crippling Poison II
    [5237]   = true, -- Mind-numbing Poison
    [6951]   = true, -- Mind-numbing Poison II
    [9186]   = true, -- Mind-numbing Poison III
    [10918]  = true, -- Wound Poison
    [10920]  = true, -- Wound Poison II
    [10921]  = true, -- Wound Poison III
    [10922]  = true, -- Wound Poison IV
    [5140]   = true, -- Flash Powder
    [5530]   = true, -- Blinding Powder
    -- Priest Reagents
    [17028]  = true, -- Holy Candle
    [17029]  = true, -- Sacred Candle
    -- Shaman Reagents & Totems
    [17030]  = true, -- Ankh
    [5175]   = true, -- Earth Totem
    [5176]   = true, -- Fire Totem
    [5177]   = true, -- Water Totem
    [5178]   = true, -- Air Totem
    -- Mage Reagents
    [17031]  = true, -- Rune of Teleportation
    [17032]  = true, -- Rune of Portals
    [17020]  = true, -- Arcane Powder
    -- Druid Reagents
    [17021]  = true, -- Wild Berries
    [17026]  = true, -- Wild Thornroot
    [17034]  = true, -- Maple Seed
    [17035]  = true, -- Stranglethorn Seed
    [17036]  = true, -- Ashwood Seed
    [17037]  = true, -- Hornbeam Seed
    [17038]  = true, -- Ironwood Seed
    -- Paladin Reagents
    [17033]  = true, -- Symbol of Divinity
    [21177]  = true, -- Symbol of Kings
    -- Warlock Reagents
    [5565]   = true, -- Infernal Stone
    [16583]  = true, -- Demonic Figurine
}

-- Mob-dropped reagents protected ONLY for the classes that cast spells with them
Dropit.CLASS_SPECIFIC_REAGENTS = {
    PRIEST = {
        [17056] = true, -- Light Feather (Levitate)
    },
    MAGE = {
        [17056] = true, -- Light Feather (Slow Fall)
    },
    SHAMAN = {
        [17057] = true, -- Shiny Fish Scales (Water Breathing)
        [17058] = true, -- Fish Oil (Water Walking)
    },
}

Dropit.PROTECTED_DROP_ITEMS = Dropit.PROFESSION_TOOLS

local CONSUMABLE_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0
local WEAPON_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
local PROJECTILE_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Projectile) or 6
local TRADEGOODS_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
local PROFESSION_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Profession) or 19
local FISHINGPOLE_SUBCLASS_ID = (Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole) or 20
local BANDAGE_CONSUMABLE_SUBCLASS = (Enum and Enum.ItemConsumableSubclass and Enum.ItemConsumableSubclass.Bandage) or 7
local EXPLOSIVES_CONSUMABLE_SUBCLASS = Enum and Enum.ItemConsumableSubclass and Enum.ItemConsumableSubclass.ExplosivesAndDevices
local EXPLOSIVES_TRADE_SUBCLASS = Enum and Enum.ItemTradegoodsSubclass and Enum.ItemTradegoodsSubclass.Explosives

-- First Aid items (Bandages & Anti-Venom) excluded from both Vendor/AH selling and Drop suggestions
Dropit.FIRST_AID_ITEMS = {
    [1251]  = true, -- Linen Bandage
    [2581]  = true, -- Heavy Linen Bandage
    [3530]  = true, -- Wool Bandage
    [3531]  = true, -- Heavy Wool Bandage
    [6450]  = true, -- Silk Bandage
    [6451]  = true, -- Heavy Silk Bandage
    [8544]  = true, -- Mageweave Bandage
    [8545]  = true, -- Heavy Mageweave Bandage
    [14529] = true, -- Runecloth Bandage
    [14530] = true, -- Heavy Runecloth Bandage
    [19066] = true, -- Warsong Gulch Runecloth Bandage
    [19067] = true, -- Warsong Gulch Mageweave Bandage
    [19068] = true, -- Warsong Gulch Silk Bandage
    [19307] = true, -- Alterac Heavy Runecloth Bandage
    [20065] = true, -- Arathi Basin Mageweave Bandage
    [20066] = true, -- Arathi Basin Runecloth Bandage
    [20067] = true, -- Arathi Basin Silk Bandage
    [20232] = true, -- Defiler's Mageweave Bandage
    [20234] = true, -- Defiler's Runecloth Bandage
    [20235] = true, -- Defiler's Silk Bandage
    [20237] = true, -- Highlander's Mageweave Bandage
    [20243] = true, -- Highlander's Runecloth Bandage
    [20244] = true, -- Highlander's Silk Bandage
    [6452]  = true, -- Anti-Venom
    [6453]  = true, -- Strong Anti-Venom
    [19440] = true, -- Powerful Anti-Venom
}

function Dropit:IsFirstAidItem(itemID, classID, subclassID, itemName, quality)
    -- Never protect Poor (grey) vendor trash that happens to have "bandage" in its name
    if quality == 0 then
        return false
    end
    if itemID and self.FIRST_AID_ITEMS[itemID] then
        return true
    end
    if classID == CONSUMABLE_CLASS_ID and subclassID == BANDAGE_CONSUMABLE_SUBCLASS then
        return true
    end
    if type(itemName) == "string" and itemName ~= "" then
        local lower = string.lower(itemName)
        if lower:find("bandage") or lower:find("anti%-venom") then
            return true
        end
    end
    return false
end

local PROFESSION_TOOL_NAME_PATTERNS = {
    "mining pick",
    "skinning knife",
    "blacksmith hammer",
    "arclight spanner",
    "gyromatic micro%-adjustor",
    "runed .+ rod",
    "thieves' tools",
    "flint and tinder",
    "herbalist",
    "instant poison",
    "deadly poison",
    "crippling poison",
    "mind%-numbing poison",
    "wound poison",
    "anesthetic poison",
    "flash powder",
    "blinding powder",
    "holy candle",
    "sacred candle",
    "devout candle",
    "rune of teleportation",
    "rune of portals",
    "arcane powder",
    "symbol of divinity",
    "symbol of kings",
    "wild berries",
    "wild thornroot",
    "wild quillvine",
    "infernal stone",
    "demonic figurine",
}

local EXPLOSIVE_NAME_PATTERNS = {
    "[^%a]bomb[^%a]",
    "[^%a]bombs[^%a]",
    "[^%a]grenade[^%a]",
    "[^%a]dynamite[^%a]",
    "sapper charge",
    "target dummy",
    "goblin mortar",
    "land mine",
    "ez%-thro",
    "goblin fishing pole",
}

local function GetPlayerClassToken()
    if UnitClass then
        local _, classToken = UnitClass("player")
        return classToken
    end
    return nil
end

function Dropit:IsReagentBagIndex(bag)
    if type(bag) ~= "number" then
        return false
    end
    local reagentBag = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 5
    return bag == reagentBag
end

function Dropit:IsMainBagIndex(bag)
    if type(bag) ~= "number" then
        return false
    end
    if self:IsReagentBagIndex(bag) then
        return false
    end
    local maxMainBag = NUM_BAG_SLOTS or 4
    return bag >= 0 and bag <= maxMainBag
end

function Dropit:IsPlayerBagIndex(bag)
    return self:IsMainBagIndex(bag) or self:IsReagentBagIndex(bag)
end

function Dropit:IsProfessionTool(itemID, classID, subclassID, equipLoc, itemName)
    if itemID and self.PROFESSION_TOOLS[itemID] then
        return true
    end
    local playerClass = GetPlayerClassToken()
    if playerClass then
        local classReagents = self.CLASS_SPECIFIC_REAGENTS[playerClass]
        if itemID and classReagents and classReagents[itemID] then
            return true
        end
        if playerClass == "HUNTER" and classID == PROJECTILE_CLASS_ID then
            return true
        end
    end
    if classID == WEAPON_CLASS_ID and subclassID == FISHINGPOLE_SUBCLASS_ID then
        return true
    end
    if classID == PROFESSION_CLASS_ID then
        return true
    end
    if equipLoc == "INVTYPE_PROFESSION_TOOL" or equipLoc == "INVTYPE_PROFESSION_GEAR" then
        return true
    end
    if type(itemName) == "string" and itemName ~= "" then
        local lower = string.lower(itemName)
        for _, pat in ipairs(PROFESSION_TOOL_NAME_PATTERNS) do
            if lower:find(pat) then
                return true
            end
        end
    end
    return false
end

function Dropit:IsEngineeringExplosive(itemID, classID, subclassID, itemName)
    if EXPLOSIVES_CONSUMABLE_SUBCLASS and classID == CONSUMABLE_CLASS_ID and subclassID == EXPLOSIVES_CONSUMABLE_SUBCLASS then
        return true
    end
    if EXPLOSIVES_TRADE_SUBCLASS and classID == TRADEGOODS_CLASS_ID and subclassID == EXPLOSIVES_TRADE_SUBCLASS then
        return true
    end
    if type(itemName) == "string" and itemName ~= "" then
        local padded = " " .. string.lower(itemName) .. " "
        for _, pat in ipairs(EXPLOSIVE_NAME_PATTERNS) do
            if padded:find(pat) then
                return true
            end
        end
    end
    return false
end

-- Configurable sell color choices (used for static highlights AND Shop/AH context orbit!)
Dropit.SELL_COLORS = {
    { id = "BLUE",        name = "Blue",        r = 0.25, g = 0.72, b = 1.00, hex = "FF40B8FF" },
    { id = "GREEN",       name = "Green",       r = 0.20, g = 0.90, b = 0.42, hex = "FF33E66B" },
    { id = "YELLOW",      name = "Yellow",      r = 1.00, g = 0.94, b = 0.20, hex = "FFFFF033" },
    { id = "GOLD",        name = "Gold",        r = 1.00, g = 0.80, b = 0.12, hex = "FFFFCC1F" },
    { id = "ORANGE",      name = "Orange",      r = 1.00, g = 0.55, b = 0.18, hex = "FFFF8C2E" },
    { id = "DARK_ORANGE", name = "Dark Orange", r = 0.92, g = 0.34, b = 0.05, hex = "FFEB570D" },
    { id = "CYAN",        name = "Cyan",        r = 0.18, g = 0.92, b = 0.92, hex = "FF2EEBEB" },
    { id = "PURPLE",      name = "Purple",      r = 0.76, g = 0.40, b = 1.00, hex = "FFC266FF" },
}

Dropit.SELL_COLOR_MAP = {}
for _, c in ipairs(Dropit.SELL_COLORS) do
    Dropit.SELL_COLOR_MAP[c.id] = c
end

-- Color palette: Cyan (AH default), Yellow (Vendor default), Soft Red (Drop when low bag space)
Dropit.COLORS = {
    AH = { r = 0.18, g = 0.92, b = 0.92, hex = "FF2EEBEB", tag = "AH" },
    VENDOR = { r = 1.00, g = 0.94, b = 0.20, hex = "FFFFF033", tag = "V" },
    DROP_LOW = { r = 0.95, g = 0.25, b = 0.22, hex = "FFF24038" },
    DROP_HIGHLIGHT = { r = 1.00, g = 0.28, b = 0.20, hex = "FFFF4733" },
    LOCKED = { r = 1.00, g = 0.82, b = 0.20, hex = "FFFFD133" },
    MUTED = { r = 0.65, g = 0.65, b = 0.65, hex = "FFA6A6A6" },
}

function Dropit:GetAHColor()
    local id = (self.db and self.db.ahColorId) or "CYAN"
    local c = self.SELL_COLOR_MAP[id] or self.SELL_COLOR_MAP.CYAN
    return { r = c.r, g = c.g, b = c.b, hex = c.hex, tag = "AH", id = c.id, name = c.name }
end

function Dropit:GetVendorColor()
    local id = (self.db and self.db.vendorColorId) or "YELLOW"
    local c = self.SELL_COLOR_MAP[id] or self.SELL_COLOR_MAP.YELLOW
    return { r = c.r, g = c.g, b = c.b, hex = c.hex, tag = "V", id = c.id, name = c.name }
end

function Dropit:SetAHColor(colorId)
    if not self.db or not self.SELL_COLOR_MAP[colorId] then return end
    self.db.ahColorId = colorId
    local c = self.SELL_COLOR_MAP[colorId]
    self.COLORS.AH.r, self.COLORS.AH.g, self.COLORS.AH.b, self.COLORS.AH.hex = c.r, c.g, c.b, c.hex
    if self.BagOverlay then
        self.BagOverlay:UpdateAllBags()
        self.BagOverlay:UpdateToggleButtons()
        self.BagOverlay:UpdateMerchantFrame()
    end
    if self.UI and self.state.lastScan then self.UI:RefreshData(self.state.lastScan) end
    if self.SettingsPanel then self.SettingsPanel:Refresh() end
end

function Dropit:SetVendorColor(colorId)
    if not self.db or not self.SELL_COLOR_MAP[colorId] then return end
    self.db.vendorColorId = colorId
    local c = self.SELL_COLOR_MAP[colorId]
    self.COLORS.VENDOR.r, self.COLORS.VENDOR.g, self.COLORS.VENDOR.b, self.COLORS.VENDOR.hex = c.r, c.g, c.b, c.hex
    if self.BagOverlay then
        self.BagOverlay:UpdateAllBags()
        self.BagOverlay:UpdateToggleButtons()
        self.BagOverlay:UpdateMerchantFrame()
    end
    if self.UI and self.state.lastScan then self.UI:RefreshData(self.state.lastScan) end
    if self.SettingsPanel then self.SettingsPanel:Refresh() end
end

function Dropit:ParseMoneyInput(str)
    if not str or str == "" then return nil end
    local clean = string.lower((str:gsub("%s+", "")))
    local plain = tonumber(clean)
    if plain and plain >= 0 then
        return math.floor(plain)
    end
    local g = tonumber(clean:match("(%d+)g")) or 0
    local s = tonumber(clean:match("(%d+)s")) or 0
    local c = tonumber(clean:match("(%d+)c")) or 0
    if clean:find("[gsc]") then
        return (g * 10000) + (s * 100) + c
    end
    return nil
end

-- Runtime state
Dropit.state = {
    initialized = false,
    merchantOpen = false,
    auctionHouseOpen = false,
    hoveredBag = nil,
    hoveredSlot = nil,
    lastScan = nil,
}

-- Deep-fill missing default keys without overwriting user settings
local function CopyDefaults(target, defaults)
    if type(target) ~= "table" then
        target = {}
    end
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then
                target[k] = {}
            end
            CopyDefaults(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
    return target
end

function Dropit:GetRealmKey()
    local realm = (GetNormalizedRealmName and GetNormalizedRealmName())
        or (GetRealmName and GetRealmName())
        or "Default"
    local faction = (UnitFactionGroup and UnitFactionGroup("player")) or "Neutral"
    return tostring(realm) .. "-" .. tostring(faction)
end

function Dropit:Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cFFFFD100[Dropit]|r " .. tostring(msg))
    end
end

function Dropit:FormatMoney(copper)
    copper = math.floor(tonumber(copper) or 0)
    if copper <= 0 then
        return "|cFF9999990c|r"
    end

    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        return C_CurrencyInfo.GetCoinTextureString(copper)
    elseif GetCoinTextureString then
        return GetCoinTextureString(copper)
    end

    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local cop = copper % 100
    local parts = {}
    if gold > 0 then
        parts[#parts + 1] = string.format("|cFFFFD700%dg|r", gold)
    end
    if silver > 0 or gold > 0 then
        parts[#parts + 1] = string.format("|cFFC7C7CF%ds|r", silver)
    end
    parts[#parts + 1] = string.format("|cFFEDA55F%dc|r", cop)
    return table.concat(parts, " ")
end

function Dropit:GetQualityColorHex(quality)
    if C_Item and C_Item.GetItemQualityColor then
        local _, _, _, hex = C_Item.GetItemQualityColor(quality or 1)
        if hex then
            return hex
        end
    elseif ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1] then
        local c = ITEM_QUALITY_COLORS[quality or 1]
        if c.hex then
            return string.gsub(c.hex, "^|c", "")
        end
    end
    local fallback = {
        [0] = "FF9D9D9D", -- Poor
        [1] = "FFFFFFFF", -- Common
        [2] = "FF1EFF00", -- Uncommon
        [3] = "FF0070DD", -- Rare
        [4] = "FFA335EE", -- Epic
        [5] = "FFFF8000", -- Legendary
    }
    return fallback[quality or 1] or "FFFFFFFF"
end

function Dropit:IsItemLocked(itemID)
    return itemID ~= nil and self.charDB and self.charDB.lockedItems and self.charDB.lockedItems[itemID] == true
end

function Dropit:ToggleLockItem(itemID, itemLink)
    if not itemID or not self.charDB then
        return false
    end
    self.charDB.lockedItems = self.charDB.lockedItems or {}
    local isNowLocked
    if self.charDB.lockedItems[itemID] then
        self.charDB.lockedItems[itemID] = nil
        isNowLocked = false
        self:Print("Unlocked: " .. (itemLink or ("Item #" .. itemID)))
    else
        self.charDB.lockedItems[itemID] = true
        isNowLocked = true
        self:Print("|cFFFFD100Locked|r (excluded from sell & drop hints): " .. (itemLink or ("Item #" .. itemID)))
    end
    if self.Scanner then
        self.Scanner:Refresh(true)
    end
    return isNowLocked
end

function Dropit:ClearLockedItems()
    if not self.charDB then
        return
    end
    self.charDB.lockedItems = {}
    self:Print("All locked items have been unlocked.")
    if self.Scanner then
        self.Scanner:Refresh(true)
    end
end

function Dropit:GetLockedItemCount()
    if not self.charDB or not self.charDB.lockedItems then
        return 0
    end
    local count = 0
    for _ in pairs(self.charDB.lockedItems) do
        count = count + 1
    end
    return count
end

function Dropit:IsAuctionHouseVisible()
    if self.state.auctionHouseOpen then
        return true
    end
    if AuctionHouseFrame and AuctionHouseFrame.IsShown and AuctionHouseFrame:IsShown() then
        return true
    end
    if AuctionatorSellingFrame and AuctionatorSellingFrame.IsShown and AuctionatorSellingFrame:IsShown() then
        return true
    end
    return false
end

function Dropit:IsSellHelperVisible()
    if not self.db then
        return false
    end
    if self.db.sellHelperActive then
        return true
    end
    if self.state.merchantOpen and self.db.autoSellHelperAtMerchant ~= false then
        return true
    end
    if self:IsAuctionHouseVisible() and self.db.autoSellHelperAtAH ~= false then
        return true
    end
    return false
end

function Dropit:CycleOverlayStyle()
    if not self.db then
        return "BOTH"
    end
    local order = { "BOTH", "TINT", "BORDER" }
    local cur = self.db.overlayStyle or "BOTH"
    local nextStyle = "BOTH"
    for i, s in ipairs(order) do
        if s == cur then
            nextStyle = order[(i % #order) + 1]
            break
        end
    end
    self.db.overlayStyle = nextStyle
    if self.BagOverlay then
        self.BagOverlay:UpdateAllBags()
        self.BagOverlay:UpdateMerchantFrame()
    end
    return nextStyle
end

function Dropit:IsItemIgnored(itemID)
    return itemID ~= nil and self.db and self.db.ignoredItems and self.db.ignoredItems[itemID] == true
end

function Dropit:ToggleIgnoreItem(itemID, itemLink)
    if not itemID or not self.db then
        return
    end
    self.db.ignoredItems = self.db.ignoredItems or {}
    if self.db.ignoredItems[itemID] then
        self.db.ignoredItems[itemID] = nil
        self:Print("Removed from protected list: " .. (itemLink or ("Item #" .. itemID)))
    else
        self.db.ignoredItems[itemID] = true
        self:Print("Added to protected list (never suggested to drop): " .. (itemLink or ("Item #" .. itemID)))
    end
    if self.Scanner then
        self.Scanner:Refresh(true)
    end
end

function Dropit:ClearIgnoredItems()
    if not self.db then
        return
    end
    self.db.ignoredItems = {}
    self:Print("Protected (ignored) list cleared.")
    if self.Scanner then
        self.Scanner:Refresh(true)
    end
end

function Dropit:ToggleSellHelper(forceState)
    if not self.db then
        return
    end
    if forceState ~= nil then
        self.db.sellHelperActive = (forceState == true)
    else
        self.db.sellHelperActive = not self.db.sellHelperActive
    end

    if self.BagOverlay then
        self.BagOverlay:UpdateAllBags()
        self.BagOverlay:UpdateToggleButtons()
        self.BagOverlay:UpdateMerchantFrame()
    end
    if self.UI then
        self.UI:UpdateSellToggleState()
    end
end

function Dropit:InitDB()
    local oldVer = (type(DropitDB) == "table" and DropitDB.configVersion) or 0
    local isPreV2 = type(DropitDB) == "table" and oldVer < 2
    local isPreV3 = type(DropitDB) == "table" and oldVer < 3
    local isPreV4 = type(DropitDB) == "table" and oldVer < 4
    DropitDB = CopyDefaults(DropitDB, self.DEFAULTS)
    if isPreV2 then
        if DropitDB.overlayStyle == "BORDER" then
            DropitDB.overlayStyle = "BOTH"
        end
    end
    if isPreV3 then
        DropitDB.ahMinQualityMode = "COMMON_MATS"
        DropitDB.includePoorInAH = false
    end
    if isPreV4 then
        if DropitDB.ahColorId == "BLUE" then
            DropitDB.ahColorId = "CYAN"
        end
        if DropitDB.vendorColorId == "GREEN" then
            DropitDB.vendorColorId = "YELLOW"
        end
        if DropitDB.overlayOpacity == 0.35 or DropitDB.overlayOpacity == 0.30 then
            DropitDB.overlayOpacity = 0.15
        end
        DropitDB.rarityIndicatorStyle = "TOP_FADE"
    end
    DropitDB.configVersion = self.DEFAULTS.configVersion
    DropitCharDB = DropitCharDB or {}
    DropitCharDB.lockedItems = DropitCharDB.lockedItems or {}
    DropitCharDB.expiredAH = DropitCharDB.expiredAH or {}
    self.db = DropitDB
    self.charDB = DropitCharDB

    -- Sync dynamic AH / Vendor colors into Dropit.COLORS
    local ahC = self.SELL_COLOR_MAP[self.db.ahColorId] or self.SELL_COLOR_MAP.CYAN
    self.COLORS.AH.r, self.COLORS.AH.g, self.COLORS.AH.b, self.COLORS.AH.hex = ahC.r, ahC.g, ahC.b, ahC.hex
    local vC = self.SELL_COLOR_MAP[self.db.vendorColorId] or self.SELL_COLOR_MAP.YELLOW
    self.COLORS.VENDOR.r, self.COLORS.VENDOR.g, self.COLORS.VENDOR.b, self.COLORS.VENDOR.hex = vC.r, vC.g, vC.b, vC.hex
end

-- Slash commands: /dropit
function Dropit:RegisterSlashCommands()
    SLASH_DROPIT1 = "/dropit"
    SLASH_DROPIT2 = "/di"
    SlashCmdList["DROPIT"] = function(rawMsg)
        local msg = (rawMsg or ""):match("^%s*(.-)%s*$")
        local cmd, arg = msg:match("^(%S+)%s*(.-)$")
        cmd = cmd and string.lower(cmd) or ""

        if cmd == "" or cmd == "toggle" then
            if Dropit.UI then
                Dropit.UI:ToggleManual()
            end
        elseif cmd == "settings" or cmd == "config" or cmd == "options" then
            if Dropit.SettingsPanel then
                Dropit.SettingsPanel:Open()
            elseif Dropit.UI then
                Dropit.UI:ToggleManual()
            end
        elseif cmd == "sell" then
            Dropit:ToggleSellHelper()
            Dropit:Print("Sell helper highlight: " .. (Dropit.db.sellHelperActive and "|cFF33E66BON|r" or "|cFFFF4444OFF|r"))
        elseif cmd == "limit" or cmd == "slots" then
            local num = tonumber(arg)
            if num and num >= 1 and num <= 150 then
                Dropit.db.freeSlotThreshold = math.floor(num)
                Dropit:Print(string.format("Drop highlight threshold: < %d free slots.", Dropit.db.freeSlotThreshold))
                if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
                if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
            else
                Dropit:Print("Usage: /dropit limit <1-150> (current: " .. tostring(Dropit.db.freeSlotThreshold) .. ")")
            end
        elseif cmd == "theme" then
            local t = Dropit:CycleDropTheme()
            Dropit:Print("Drop highlight theme: |cFFFFD100" .. t.name .. "|r")
        elseif cmd == "count" then
            local num = tonumber(arg)
            if num and num >= 1 and num <= 5 then
                Dropit.db.dropHighlightCount = math.floor(num)
                Dropit:Print(string.format("Highlighted drop items: %d.", Dropit.db.dropHighlightCount))
                if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
            else
                Dropit:Print("Usage: /dropit count <1-5> (current: " .. tostring(Dropit.db.dropHighlightCount) .. ")")
            end
        elseif cmd == "ah" or cmd == "percent" then
            local pct = tonumber(arg)
            if pct and pct >= 0 and pct <= 500 then
                Dropit.db.ahProfitPercent = math.floor(pct)
                Dropit:Print(string.format("AH profit margin set to: +%d%%.", Dropit.db.ahProfitPercent))
                if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
            else
                Dropit:Print("Usage: /dropit ah <0-500> (current: " .. tostring(Dropit.db.ahProfitPercent) .. "%)")
            end
        elseif cmd == "minprofit" or cmd == "copper" then
            local copper = Dropit:ParseMoneyInput(arg)
            if copper and copper >= 0 and copper <= 10000000 then
                Dropit.db.ahMinProfitCopper = copper
                Dropit:Print("Min AH profit threshold set to: " .. Dropit:FormatMoney(copper))
                if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
                if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
            else
                Dropit:Print("Usage: /dropit minprofit <copper or 2s50c> (current: " .. Dropit:FormatMoney(Dropit.db.ahMinProfitCopper or 20) .. ")")
            end
        elseif cmd == "alert" then
            Dropit.db.lowBagLootAlert = not (Dropit.db.lowBagLootAlert ~= false)
            Dropit:Print("Low bag space loot alert: " .. (Dropit.db.lowBagLootAlert and "|cFF33E66BON|r" or "|cFFFF4444OFF|r"))
            if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
        elseif cmd == "quickdrop" or cmd == "qd" then
            local sub = string.lower(arg or "")
            if sub == "move" or sub == "preview" then
                if Dropit.QuickDrop then
                    local on = Dropit.QuickDrop:TogglePreviewMode()
                    Dropit:Print("Quick-Drop move preview: " .. (on and "|cFF33E66BON|r (drag button to position, right-click to finish)" or "|cFFFF4444OFF|r"))
                end
            elseif sub == "reset" then
                if Dropit.QuickDrop then
                    Dropit.QuickDrop:ResetPosition()
                end
                Dropit:Print("Quick-Drop button position reset.")
            else
                Dropit.db.enableQuickDrop = not (Dropit.db.enableQuickDrop ~= false)
                Dropit:Print("Floating Quick-Drop button: " .. (Dropit.db.enableQuickDrop and "|cFF33E66BON|r" or "|cFFFF4444OFF|r"))
                if Dropit.QuickDrop then Dropit.QuickDrop:Update(Dropit.state.lastScan) end
                if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
            end
        elseif cmd == "vendorpanel" or cmd == "shop" then
            Dropit.db.enableMerchantPanel = not (Dropit.db.enableMerchantPanel ~= false)
            Dropit:Print("Vendor quick-sell side panel: " .. (Dropit.db.enableMerchantPanel and "|cFF33E66BON|r" or "|cFFFF4444OFF|r"))
            if Dropit.MerchantPanel then Dropit.MerchantPanel:Update(Dropit.state.lastScan) end
            if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
        elseif cmd == "lootswap" then
            Dropit.db.enableLootSwap = not Dropit.db.enableLootSwap
            Dropit:Print("Loot Swap card (when bags are full): " .. (Dropit.db.enableLootSwap and "|cFF33E66BON|r" or "|cFFFF4444OFF|r"))
            if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
        elseif cmd == "contextorbit" then
            Dropit.db.contextOrbitAnimation = not Dropit.db.contextOrbitAnimation
            Dropit:Print("Shop/AH context orbit animation: " .. (Dropit.db.contextOrbitAnimation and "|cFF33E66BON|r" or "|cFFFF4444OFF|r"))
            if Dropit.BagOverlay then Dropit.BagOverlay:UpdateAllBags() end
            if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
        elseif cmd == "ahcut" then
            Dropit.db.includeAHCut = not Dropit.db.includeAHCut
            Dropit:Print("Include 5% AH cut: " .. (Dropit.db.includeAHCut and "|cFF33E66BON|r" or "|cFFFF4444OFF|r"))
            if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
        elseif cmd == "ahquality" or cmd == "ahmin" then
            local alias = {
                poor = "POOR",
                grey = "POOR",
                gray = "POOR",
                common = "COMMON",
                white = "COMMON",
                mats = "COMMON_MATS",
                common_mats = "COMMON_MATS",
                uncommon = "UNCOMMON",
                green = "UNCOMMON",
            }
            local chosen = alias[string.lower(arg or "")]
            if chosen then
                Dropit:SetAHQualityMode(chosen)
                local def = Dropit.AH_QUALITY_MODE_MAP[chosen]
                Dropit:Print("Min AH quality set to: |c" .. def.color .. def.label .. "|r - " .. def.desc)
            else
                local cur = Dropit:GetAHQualityMode()
                local def = Dropit.AH_QUALITY_MODE_MAP[cur]
                Dropit:Print("Usage: /dropit ahquality <poor|common|mats|uncommon> (current: " .. (def and def.label or cur) .. ")")
            end
        elseif cmd == "alpha" or cmd == "opacity" then
            local pct = tonumber(arg)
            if pct and pct >= 10 and pct <= 75 then
                Dropit.db.overlayOpacity = math.floor(pct) / 100
                Dropit:Print(string.format("Tint opacity set to: |cFFFFD100%d%%|r", math.floor(pct)))
                if Dropit.BagOverlay then
                    Dropit.BagOverlay:UpdateAllBags()
                    Dropit.BagOverlay:UpdateMerchantFrame()
                end
                if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
            else
                local cur = math.floor(((Dropit.db.overlayOpacity or 0.15) * 100) + 0.5)
                Dropit:Print("Usage: /dropit alpha <10-75> (current: " .. tostring(cur) .. "%)")
            end
        elseif cmd == "minimap" then
            Dropit.db.showMinimapButton = not Dropit.db.showMinimapButton
            if Dropit.MinimapButton then Dropit.MinimapButton:UpdateVisibility() end
            if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
            Dropit:Print("Minimap button: " .. (Dropit.db.showMinimapButton and "|cFF33E66BON|r" or "|cFFFF4444OFF|r"))
        elseif cmd == "style" then
            local style = Dropit:CycleOverlayStyle()
            local labels = {
                BOTH = "Tint + Border",
                TINT = "Tint Only",
                BORDER = "Border Only",
            }
            Dropit:Print("Highlight style: |cFFFFD100" .. (labels[style] or style) .. "|r")
        elseif cmd == "expired" then
            local n = tonumber(arg)
            if n and n >= 0 and n <= 10 then
                Dropit.db.maxAHExpired = math.floor(n)
                if Dropit.db.maxAHExpired == 0 then
                    Dropit:Print("AH expired auto-vendor limit: |cFFFF6666OFF|r (tooltip tracking only)")
                else
                    Dropit:Print(string.format("AH expired auto-vendor limit: |cFFFFD100%dx|r (non-stackable <= Uncommon)", Dropit.db.maxAHExpired))
                end
                if Dropit.Scanner then Dropit.Scanner:Refresh(true) end
                if Dropit.SettingsPanel then Dropit.SettingsPanel:Refresh() end
            else
                Dropit:Print("Usage: /dropit expired <0-10> (0 = off, default: 2)")
            end
        elseif cmd == "resetexpired" then
            if Dropit.MailTracker then Dropit.MailTracker:ClearAll() end
        elseif cmd == "resetlock" then
            Dropit:ClearLockedItems()
        elseif cmd == "resetignore" then
            Dropit:ClearIgnoredItems()
        elseif cmd == "resetpos" then
            Dropit.db.position = nil
            Dropit.db.quickDropPos = nil
            if Dropit.UI then Dropit.UI:ResetPosition() end
            if Dropit.QuickDrop then Dropit.QuickDrop:ResetPosition() end
            Dropit:Print("Window & Quick-Drop button positions reset.")
        else
            Dropit:Print("Commands:")
            Dropit:Print("  |cFFFFD100/dropit|r - Toggle list window")
            Dropit:Print("  |cFFFFD100/dropit settings|r - Open Settings (Esc -> Options -> AddOns -> Dropit)")
            Dropit:Print("  |cFFFFD100/dropit sell|r - Toggle bag sell highlight ON/OFF")
            Dropit:Print("  |cFFFFD100/dropit limit <1-150>|r - Highlight drop item when free slots < N (default: 5)")
            Dropit:Print("  |cFFFFD100/dropit theme|r - Cycle drop highlight theme")
            Dropit:Print("  |cFFFFD100/dropit count <1-5>|r - Number of cheapest items to highlight (default: 1)")
            Dropit:Print("  |cFFFFD100/dropit ah <%>|r - Min AH advantage over vendor % (default: 10)")
            Dropit:Print("  |cFFFFD100/dropit ahquality <poor|common|mats|uncommon>|r - Min item quality for AH recommendations (default: mats)")
            Dropit:Print("  |cFFFFD100/dropit minprofit <val>|r - Min AH profit in copper or g/s/c (e.g. 20, 2s50c; default: 20c)")
            Dropit:Print("  |cFFFFD100/dropit contextorbit|r - Toggle animated orbit in Shop (Vendor) & AH (AH)")
            Dropit:Print("  |cFFFFD100/dropit alert|r - Toggle low bag space alert when looting")
            Dropit:Print("  |cFFFFD100/dropit quickdrop [move|reset]|r - Toggle or reposition floating Quick-Drop button")
            Dropit:Print("  |cFFFFD100/dropit vendorpanel|r - Toggle Vendor quick-sell panel beside shops")
            Dropit:Print("  |cFFFFD100/dropit lootswap|r - Toggle Loot Swap card when bags are full")
            Dropit:Print("  |cFFFFD100/dropit ahcut|r - Toggle 5% AH fee deduction")
            Dropit:Print("  |cFFFFD100/dropit alpha <10-75>|r - Set tint opacity % (default: 15)")
            Dropit:Print("  |cFFFFD100/dropit minimap|r - Toggle Minimap button")
            Dropit:Print("  |cFFFFD100/dropit style|r - Cycle highlight style (Tint + Border / Tint / Border)")
            Dropit:Print("  |cFFFFD100/dropit expired <0-10>|r - Switch non-stackable <= Uncommon to Vendor after N AH expires (default: 2)")
            Dropit:Print("  |cFFFFD100/dropit resetexpired|r - Clear AH expired history for this character")
            Dropit:Print("  |cFFFFD100/dropit resetlock|r - Unlock all Ctrl+Shift+Click locked items")
            Dropit:Print("  |cFFFFD100/dropit resetignore|r - Clear protected drop list")
            Dropit:Print("  |cFFFFD100/dropit resetpos|r - Reset window position")
        end
    end
end

-- Bootstrap event frame
local bootFrame = CreateFrame and CreateFrame("Frame") or nil
if bootFrame then
    bootFrame:RegisterEvent("ADDON_LOADED")
    bootFrame:RegisterEvent("PLAYER_LOGIN")
    bootFrame:SetScript("OnEvent", function(self, event, arg1)
        if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
            Dropit:InitDB()
            Dropit:RegisterSlashCommands()
            if Dropit.Pricing then
                Dropit.Pricing:Init()
            end
        elseif event == "PLAYER_LOGIN" then
            if not Dropit.db then
                Dropit:InitDB()
            end
            Dropit.state.initialized = true
            if Dropit.UI then
                Dropit.UI:Init()
            end
            if Dropit.SettingsPanel then
                Dropit.SettingsPanel:Init()
            end
            if Dropit.BagOverlay then
                Dropit.BagOverlay:Init()
            end
            if Dropit.MinimapButton then
                Dropit.MinimapButton:Init()
            end
            if Dropit.LootSwap then
                Dropit.LootSwap:Init()
            end
            if Dropit.QuickDrop then
                Dropit.QuickDrop:Init()
            end
            if Dropit.MerchantPanel then
                Dropit.MerchantPanel:Init()
            end
            if Dropit.QuestIntel then
                Dropit.QuestIntel:Init()
            end
            if Dropit.MailTracker then
                Dropit.MailTracker:Init()
            end
            if Dropit.Scanner then
                Dropit.Scanner:Init()
                Dropit.Scanner:Refresh(false)
            end
            Dropit:Print("Loaded (v" .. Dropit.VERSION .. "). Type |cFFFFD100/dropit help|r or click the Minimap icon.")
        end
    end)
end
