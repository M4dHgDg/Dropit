local _, ns = ...
local Dropit = ns.Dropit

local Pricing = {}
Dropit.Pricing = Pricing

local AH_CACHE_MAX_AGE_SECONDS = 14 * 24 * 60 * 60 -- 14 days
local CONSUMABLE_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0
local CONTAINER_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Container) or 1
local REAGENT_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Reagent) or 5
local TRADEGOODS_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods) or 7
local ITEM_ENHANCEMENT_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.ItemEnhancement) or 8
local RECIPE_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Recipe) or 9
local QUEST_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
local KEY_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Key) or 13
local MISC_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Miscellaneous) or 15

-- Returns true if an item is a Consumable (potions, food, drink, elixirs, flasks, scrolls, etc.)
function Pricing:IsConsumableItem(item)
    if not item then
        return false
    end
    local classID = item.classID
    if classID == nil and (item.itemLink or item.itemID) then
        local getInfo = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if getInfo then
            local _, _, _, _, _, cid = getInfo(item.itemLink or item.itemID)
            classID = cid
        end
    end
    return classID == CONSUMABLE_CLASS_ID
end

local NON_MANA_CLASSES = {
    ROGUE = true,
    WARRIOR = true,
}

local MANA_DRINK_PATTERNS = {
    "mana potion",
    "mana draught",
    "spring water",
    "fresh water",
    "purified water",
    "bottled water",
    "sparkling water",
    "crystal water",
    "glacier water",
    "mineral water",
    "bubbling water",
    "melon juice",
    "sweet nectar",
    "moonberry juice",
    "morning glory dew",
    "ice cold milk",
}

local FISHING_LURE_ITEMS = {
    [6529] = true, -- Shiny Bauble
    [6530] = true, -- Nightcrawlers
    [6532] = true, -- Bright Baubles
    [6533] = true, -- Aquadynamic Fish Attractor
    [7307] = true, -- Flesh Eating Worm
}

-- Returns true when a consumable is disposable/useless for the current player's class
-- (e.g., fishing lures, or Mana Potions & pure mana drinks on Rogue / Warrior)
function Pricing:IsSellableConsumableForPlayer(item)
    if not item then
        return false
    end
    if item.itemID and FISHING_LURE_ITEMS[item.itemID] then
        return true
    end
    local playerClass = UnitClass and select(2, UnitClass("player")) or nil
    if playerClass and NON_MANA_CLASSES[playerClass] and type(item.name) == "string" and item.name ~= "" then
        local lower = string.lower(item.name)
        if not lower:find("rejuvenation", 1, true) and not lower:find("heal", 1, true) then
            for _, pat in ipairs(MANA_DRINK_PATTERNS) do
                if lower:find(pat, 1, true) then
                    return true
                end
            end
        end
    end
    return false
end

local function ApplyConsumableVendorFilter(result, item)
    local skipConsumables = (Dropit.db == nil) or (Dropit.db.skipVendorConsumables ~= false)
    if result.category == "VENDOR" and skipConsumables and Pricing:IsConsumableItem(item)
        and not Pricing:IsSellableConsumableForPlayer(item)
    then
        result.category = "NONE"
        result.reason = "Consumable"
    end
    return result
end

local WEAPON_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
local ARMOR_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Armor) or 4
local PROJECTILE_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Projectile) or 6
local QUIVER_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Quiver) or 11

-- Returns true if a Common (white) item should check AH prices under COMMON_MATS mode:
-- Excludes white equipment (Weapons, Armor, Ammo, Quivers), while allowing Trade Goods, Consumables,
-- Recipes, Reagents, Bags, Enhancements, tradeable Quest items, and Miscellaneous (e.g. Glowing Scorpid Blood,
-- Darkmoon Faire turn-ins, Clams, Lockboxes, Pets, custom Forever items).
function Pricing:IsCommonAHMaterial(item)
    if not item then
        return false
    end
    local classID = item.classID
    if classID == nil and (item.itemLink or item.itemID) then
        local getInfo = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if getInfo then
            local _, _, _, _, _, cid = getInfo(item.itemLink or item.itemID)
            classID = cid
        end
    end
    if classID == WEAPON_CLASS_ID
        or classID == ARMOR_CLASS_ID
        or classID == PROJECTILE_CLASS_ID
        or classID == QUIVER_CLASS_ID
    then
        return false
    end
    if classID == TRADEGOODS_CLASS_ID
        or classID == CONSUMABLE_CLASS_ID
        or classID == RECIPE_CLASS_ID
        or classID == REAGENT_CLASS_ID
        or classID == CONTAINER_CLASS_ID
        or classID == ITEM_ENHANCEMENT_CLASS_ID
        or classID == MISC_CLASS_ID
    then
        return true
    end
    if (not item.isBound) and (item.isQuestItem or classID == QUEST_CLASS_ID or item.questIntel ~= nil) then
        return true
    end
    return false
end

-- Checks whether an item's quality meets the user's configured Min AH Quality policy
function Pricing:IsQualityAllowedForAH(item, quality)
    local mode = Dropit.GetAHQualityMode and Dropit:GetAHQualityMode() or "COMMON_MATS"
    if quality >= 2 then
        return true
    elseif quality == 1 then
        if mode == "POOR" or mode == "COMMON" then
            return true
        elseif mode == "COMMON_MATS" then
            return self:IsCommonAHMaterial(item)
        end
        return false
    elseif quality == 0 then
        return mode == "POOR"
    end
    return false
end

function Pricing:GetRealmCache()
    if not Dropit.db then
        return nil
    end
    Dropit.db.ahCache = Dropit.db.ahCache or {}
    local key = Dropit:GetRealmKey()
    Dropit.db.ahCache[key] = Dropit.db.ahCache[key] or {}
    return Dropit.db.ahCache[key]
end

function Pricing:SaveCachePrice(itemID, copper)
    if not itemID or not copper or copper <= 0 then
        return
    end
    local cache = self:GetRealmCache()
    if not cache then
        return
    end
    cache[itemID] = {
        price = math.floor(copper),
        time = time and time() or 0,
    }
end

function Pricing:GetCacheEntryCount()
    local cache = self:GetRealmCache()
    if not cache then
        return 0
    end
    local count = 0
    for _ in pairs(cache) do
        count = count + 1
    end
    return count
end

function Pricing:GetPriceSourcePriority()
    local p = Dropit.db and Dropit.db.ahPriceSourcePriority
    if p == "AUCTIONATOR_FIRST" then
        return "AUCTIONATOR_FIRST"
    end
    return "TSM_FIRST"
end

function Pricing:GetActivePriceSourcesSummary()
    local hasTSM = (TSM_API and TSM_API.GetCustomPriceValue) ~= nil
    local hasAuct = (Auctionator and Auctionator.API and Auctionator.API.v1) ~= nil
    local sources = {}
    if self:GetPriceSourcePriority() == "AUCTIONATOR_FIRST" then
        if hasAuct then sources[#sources + 1] = "Auctionator" end
        if hasTSM then sources[#sources + 1] = "TSM" end
    else
        if hasTSM then sources[#sources + 1] = "TSM" end
        if hasAuct then sources[#sources + 1] = "Auctionator" end
    end
    local cached = self:GetCacheEntryCount()
    if cached > 0 then
        sources[#sources + 1] = string.format("AH Cache (%d)", cached)
    end
    if #sources == 0 then
        return "None (Vendor only)"
    end
    return table.concat(sources, " -> ")
end

local TSM_PRICE_SOURCES = { "dbminbuyout", "dbmarket", "dbrecent", "dbregionmarketavg" }

function Pricing:GetTSMPrice(itemLink, itemID)
    if not (TSM_API and TSM_API.GetCustomPriceValue) then
        return nil, nil
    end
    local itemString = nil
    if itemLink and TSM_API.ToItemString then
        local ok, str = pcall(TSM_API.ToItemString, itemLink)
        if ok and str then
            itemString = str
        end
    end
    if not itemString and itemID then
        itemString = "i:" .. tostring(itemID)
    end
    if not itemString then
        return nil, nil
    end
    for _, src in ipairs(TSM_PRICE_SOURCES) do
        local ok, price = pcall(TSM_API.GetCustomPriceValue, src, itemString)
        if ok and type(price) == "number" and price > 0 then
            return price, "TSM"
        end
    end
    return nil, nil
end

function Pricing:GetAuctionatorPrice(itemLink, itemID)
    if not (Auctionator and Auctionator.API and Auctionator.API.v1) then
        return nil, nil
    end
    local api = Auctionator.API.v1
    if itemLink and api.GetAuctionPriceByItemLink then
        local ok, price = pcall(api.GetAuctionPriceByItemLink, Dropit.ADDON_NAME, itemLink)
        if ok and type(price) == "number" and price > 0 then
            return price, "Auctionator"
        end
    end
    if itemID and api.GetAuctionPriceByItemID then
        local ok, price = pcall(api.GetAuctionPriceByItemID, Dropit.ADDON_NAME, itemID)
        if ok and type(price) == "number" and price > 0 then
            return price, "Auctionator"
        end
    end
    return nil, nil
end

-- Returns unitAHPrice (copper) or nil, sourceName or nil
function Pricing:GetAuctionPrice(itemLink, itemID)
    local price, source
    if self:GetPriceSourcePriority() == "AUCTIONATOR_FIRST" then
        price, source = self:GetAuctionatorPrice(itemLink, itemID)
        if price then return price, source end
        price, source = self:GetTSMPrice(itemLink, itemID)
        if price then return price, source end
    else
        -- Default: TSM first (30-min desktop app updates), falling back seamlessly to Auctionator
        price, source = self:GetTSMPrice(itemLink, itemID)
        if price then return price, source end
        price, source = self:GetAuctionatorPrice(itemLink, itemID)
        if price then return price, source end
    end

    -- 3. Dropit's own passive C_AuctionHouse cache
    if itemID then
        local cache = self:GetRealmCache()
        local entry = cache and cache[itemID]
        if entry and entry.price and entry.price > 0 then
            local now = time and time() or 0
            if now == 0 or not entry.time or (now - entry.time) <= AH_CACHE_MAX_AGE_SECONDS then
                return entry.price, "AH Cache"
            end
        end
    end

    return nil, nil
end

-- Classifies a bag item into:
--   "AH"     -> Tradeable, Common+, AH beats Vendor by >= ahProfitPercent AND >= ahMinProfitCopper
--   "VENDOR" -> Sellable at vendor (Soulbound, Poor quality, or AH doesn't beat thresholds)
--   "NONE"   -> Unsellable / Quest item / Soul Shard / Hearthstone / Key / Profession Tool / First Aid
function Pricing:ClassifyItem(item)
    local result = {
        category = "NONE",
        reason = "Unsellable",
        vendorUnit = 0,
        vendorTotal = 0,
        ahUnit = nil,
        ahNetUnit = nil,
        ahRawTotal = 0,
        ahNetTotal = 0,
        ahSource = nil,
        ahDiffPct = nil,
        ahExpiredCount = 0,
        ahExpiredForcedVendor = false,
        ahExpiredProtected = false,
        effectiveUnit = 0,
        effectiveTotal = 0,
        valueSource = "Vendor",
    }

    if not item or not item.itemID then
        return result
    end

    local itemID = item.itemID
    local quality = item.quality
    if quality == nil then
        quality = 1
    end
    local stackCount = item.stackCount or 1
    if stackCount < 1 then
        stackCount = 1
    end

    -- Quest items are protected when Soulbound OR actively needed by a quest in your Quest Log.
    -- Tradeable non-active quest/turn-in items (e.g., Darkmoon Faire Vibrant Plume) ARE evaluated for AH / Vendor!
    local isQuestFlagged = (item.isQuestItem == true) or (item.classID == QUEST_CLASS_ID)
    local isActiveQuest = item.questIntel and (item.questIntel.state == "ACTIVE" or item.questIntel.state == "ACTIVE_GREY")
    local isProtectedQuest = isQuestFlagged and (item.isBound or isActiveQuest)

    -- Hard-excluded unsellable / special items (Soul Shard, Hearthstone, protected Quest items, Keys, Profession Tools, First Aid)
    if Dropit.UNSELLABLE_ITEMS[itemID]
        or isProtectedQuest
        or item.classID == KEY_CLASS_ID
        or Dropit:IsProfessionTool(itemID, item.classID, item.subclassID, item.equipLoc, item.name)
        or Dropit:IsFirstAidItem(itemID, item.classID, item.subclassID, item.name, quality)
    then
        if isProtectedQuest then
            result.reason = "Quest Item"
        elseif itemID == 6265 then
            result.reason = "Soul Shard"
        elseif Dropit:IsFirstAidItem(itemID, item.classID, item.subclassID, item.name, quality) then
            result.reason = "First Aid"
        elseif Dropit:IsProfessionTool(itemID, item.classID, item.subclassID, item.equipLoc, item.name) then
            result.reason = "Profession Tool"
        end
        return result
    end

    local vendorUnit = 0
    if not item.hasNoValue and item.vendorUnit and item.vendorUnit > 0 then
        vendorUnit = item.vendorUnit
    end
    local vendorTotal = vendorUnit * stackCount

    result.vendorUnit = vendorUnit
    result.vendorTotal = vendorTotal

    -- Soulbound items are never recommended for AH; quality eligibility follows ahMinQualityMode
    local qualityAllowedForAH = self:IsQualityAllowedForAH(item, quality)
    local canAuction = (not item.isBound) and qualityAllowedForAH
    local ahUnit, ahSource = nil, nil
    if canAuction then
        ahUnit, ahSource = self:GetAuctionPrice(item.itemLink, itemID)
    end

    -- If neither vendorable nor auctionable with a known price -> unsellable (do not color)
    if vendorUnit <= 0 and (not ahUnit or ahUnit <= 0) then
        result.reason = "Unsellable"
        return result
    end

    local includeCut = (Dropit.db == nil) or (Dropit.db.includeAHCut ~= false)
    local cutFactor = includeCut and 0.95 or 1.0
    local profitPct = (Dropit.db and Dropit.db.ahProfitPercent) or 10
    local minProfitCopper = (Dropit.db and Dropit.db.ahMinProfitCopper)
    if minProfitCopper == nil then
        minProfitCopper = 20
    end
    local requiredFactor = 1 + (profitPct / 100)

    local maxStack = item.maxStack
    if maxStack == nil then
        local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if getInfo then
            local _, _, _, _, _, _, _, ms = getInfo(item.itemLink or itemID)
            maxStack = ms
        end
    end
    local isNonStackable = (maxStack == nil or maxStack <= 1) and (stackCount <= 1)

    local expiredCount = 0
    if isNonStackable and Dropit.MailTracker then
        expiredCount = Dropit.MailTracker:GetExpiredCount(item.itemLink, itemID, item.name)
    end
    result.ahExpiredCount = expiredCount

    local maxExpired = (Dropit.db and Dropit.db.maxAHExpired)
    if maxExpired == nil then
        maxExpired = 2
    end
    local hitExpiredLimit = (expiredCount > 0 and maxExpired > 0 and expiredCount >= maxExpired)

    if ahUnit and ahUnit > 0 then
        local ahNetUnit = math.floor(ahUnit * cutFactor + 0.5)
        result.ahUnit = ahUnit
        result.ahNetUnit = ahNetUnit
        result.ahRawTotal = ahUnit * stackCount
        result.ahNetTotal = ahNetUnit * stackCount
        result.ahSource = ahSource

        -- Auto-switch non-stackable <= Uncommon items to Vendor after reaching AH expiration limit!
        -- Rare (Blue) & Epic (Purple) items stay eligible for AH and are marked as protected.
        if hitExpiredLimit and quality <= 2 and vendorUnit > 0 then
            result.category = "VENDOR"
            result.reason = string.format("Vendor (expired %dx on AH)", expiredCount)
            result.effectiveUnit = vendorUnit
            result.effectiveTotal = vendorTotal
            result.valueSource = "Vendor"
            result.ahExpiredForcedVendor = true
            return ApplyConsumableVendorFilter(result, item)
        elseif hitExpiredLimit and quality >= 3 then
            result.ahExpiredProtected = true
        end

        if vendorUnit <= 0 then
            if result.ahNetTotal >= minProfitCopper then
                result.category = "AH"
                result.reason = "AH (no vendor price)"
                result.effectiveUnit = ahNetUnit
                result.effectiveTotal = result.ahNetTotal
                result.valueSource = "AH"
            else
                result.category = "NONE"
                result.reason = "Below min AH profit"
                result.effectiveUnit = ahNetUnit
                result.effectiveTotal = result.ahNetTotal
                result.valueSource = "AH"
            end
            return result
        end

        local diffPct = math.floor(((ahNetUnit - vendorUnit) / vendorUnit) * 100 + 0.5)
        local stackProfitCopper = result.ahNetTotal - vendorTotal
        result.ahDiffPct = diffPct
        result.ahProfitCopper = stackProfitCopper

        local meetsPercent = ahNetUnit >= (vendorUnit * requiredFactor)
        local meetsCopper = stackProfitCopper >= minProfitCopper

        if meetsPercent and meetsCopper then
            result.category = "AH"
            result.reason = string.format("AH (+%d%%)", diffPct)
            result.effectiveUnit = ahNetUnit
            result.effectiveTotal = result.ahNetTotal
            result.valueSource = "AH"
            return result
        else
            result.category = "VENDOR"
            if meetsPercent and not meetsCopper then
                result.reason = string.format("Vendor (gain < %dc min)", minProfitCopper)
            else
                result.reason = string.format("Vendor (AH %+d%% < +%d%%)", diffPct, profitPct)
            end
            if result.ahNetTotal > vendorTotal then
                result.effectiveUnit = ahNetUnit
                result.effectiveTotal = result.ahNetTotal
                result.valueSource = "AH"
            else
                result.effectiveUnit = vendorUnit
                result.effectiveTotal = vendorTotal
                result.valueSource = "Vendor"
            end
            return ApplyConsumableVendorFilter(result, item)
        end
    end

    -- Vendor-only (soulbound, grey, or no AH price available)
    result.category = "VENDOR"
    result.effectiveUnit = vendorUnit
    result.effectiveTotal = vendorTotal
    result.valueSource = "Vendor"

    if item.isBound then
        result.reason = "Vendor (Soulbound)"
    elseif quality == 0 and not qualityAllowedForAH then
        result.reason = "Vendor (Poor)"
    elseif quality == 1 and not qualityAllowedForAH then
        result.reason = "Vendor (Common)"
    else
        result.reason = "Vendor (no AH data)"
    end

    return ApplyConsumableVendorFilter(result, item)
end

-- Passive C_AuctionHouse listener so Dropit learns AH prices organically on WoW Forever 1.60.1
function Pricing:Init()
    if not CreateFrame or not C_AuctionHouse then
        return
    end
    if self.ahFrame then
        return
    end

    local f = CreateFrame("Frame")
    self.ahFrame = f

    local events = {
        "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
        "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
        "COMMODITY_SEARCH_RESULTS_UPDATED",
        "ITEM_SEARCH_RESULTS_UPDATED",
    }
    for _, ev in ipairs(events) do
        pcall(f.RegisterEvent, f, ev)
    end

    f:SetScript("OnEvent", function(_, event, arg1)
        if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
            if C_AuctionHouse.GetBrowseResults then
                local results = C_AuctionHouse.GetBrowseResults()
                if type(results) == "table" then
                    for _, res in ipairs(results) do
                        if res and res.itemKey and res.itemKey.itemID and res.minPrice and res.minPrice > 0 then
                            Pricing:SaveCachePrice(res.itemKey.itemID, res.minPrice)
                        end
                    end
                end
            end
        elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" and type(arg1) == "table" then
            for _, res in ipairs(arg1) do
                if res and res.itemKey and res.itemKey.itemID and res.minPrice and res.minPrice > 0 then
                    Pricing:SaveCachePrice(res.itemKey.itemID, res.minPrice)
                end
            end
        elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" and arg1 then
            local itemID = arg1
            if C_AuctionHouse.GetNumCommoditySearchResults and C_AuctionHouse.GetCommoditySearchResultInfo then
                local num = C_AuctionHouse.GetNumCommoditySearchResults(itemID)
                if num and num > 0 then
                    local info = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, 1)
                    if info and info.unitPrice and info.unitPrice > 0 then
                        Pricing:SaveCachePrice(itemID, info.unitPrice)
                    end
                end
            end
        elseif event == "ITEM_SEARCH_RESULTS_UPDATED" and type(arg1) == "table" and arg1.itemID then
            local itemKey = arg1
            if C_AuctionHouse.GetNumItemSearchResults and C_AuctionHouse.GetItemSearchResultInfo then
                local num = C_AuctionHouse.GetNumItemSearchResults(itemKey)
                if num and num > 0 then
                    local info = C_AuctionHouse.GetItemSearchResultInfo(itemKey, 1)
                    local buyout = info and (info.buyoutAmount or info.unitPrice)
                    if buyout and buyout > 0 then
                        Pricing:SaveCachePrice(itemKey.itemID, buyout)
                    end
                end
            end
        end
    end)
end
