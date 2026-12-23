local _, ns = ...
local Dropit = ns.Dropit

local Scanner = {}
Dropit.Scanner = Scanner

local QUEST_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
local KEY_CLASS_ID = (Enum and Enum.ItemClass and Enum.ItemClass.Key) or 13

local pendingRefresh = false
local hasUncachedItems = false
local lastLootAlertTime = -999
local lastLootAlertFree = nil
local LOOT_ALERT_COOLDOWN = 4.0

local function GetMaxPlayerBagIndex()
    -- Scan Backpack (0), main bags (1..4), and Reagent Bag (5).
    -- Reagent Bag & specialty bags are included for Sell Helper (AH/Vendor),
    -- while Drop Helper strictly stays restricted to general main bags (isGeneralBag).
    local reagentBag = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 5
    return math.max(NUM_BAG_SLOTS or 4, reagentBag)
end

local function IsSlotBound(bag, slot, containerInfo)
    if containerInfo and containerInfo.isBound then
        return true
    end
    if ItemLocation and ItemLocation.CreateFromBagAndSlot and C_Item and C_Item.IsBound then
        local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
        if loc and C_Item.DoesItemExist and C_Item.DoesItemExist(loc) then
            return C_Item.IsBound(loc) == true
        end
    end
    return false
end

local function GetSlotQuestInfo(bag, slot)
    if C_Container and C_Container.GetContainerItemQuestInfo then
        local qInfo = C_Container.GetContainerItemQuestInfo(bag, slot)
        if type(qInfo) == "table" then
            local qid = (not Dropit.IsSecret(qInfo.questID)) and qInfo.questID or nil
            return (qInfo.isQuestItem == true) or (qid ~= nil), qid
        elseif qInfo == true then
            return true, nil
        end
    end
    return false, nil
end

local function GetStaticItemInfo(itemSpec)
    if C_Item and C_Item.GetItemInfo then
        return C_Item.GetItemInfo(itemSpec)
    elseif GetItemInfo then
        return GetItemInfo(itemSpec)
    end
    return nil
end

local function GetItemFamilyMask(itemSpec)
    if C_Item and C_Item.GetItemFamily then
        return C_Item.GetItemFamily(itemSpec) or 0
    elseif GetItemFamily then
        return GetItemFamily(itemSpec) or 0
    end
    return 0
end

-- Pure Lua 5.1 bitwise-AND check
local function MasksOverlap(a, b)
    if not a or not b or a <= 0 or b <= 0 then
        return false
    end
    if bit and bit.band then
        return bit.band(a, b) ~= 0
    end
    while a > 0 and b > 0 do
        if (a % 2 == 1) and (b % 2 == 1) then
            return true
        end
        a = math.floor(a / 2)
        b = math.floor(b / 2)
    end
    return false
end

function Scanner:ScanSlot(bag, slot, isGeneralBag)
    if not C_Container or not C_Container.GetContainerItemInfo then
        return nil
    end

    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info or not info.itemID or Dropit.IsSecret(info.itemID) then
        return nil
    end

    local itemLink = (not Dropit.IsSecret(info.hyperlink)) and info.hyperlink or nil
    local itemID = info.itemID
    local itemName, _, itemQuality, itemLevel, _, itemType, itemSubType,
        maxStack, itemEquipLoc, itemTexture, sellPrice, classID, subclassID, bindType,
        _, _, isCraftingReagent =
        GetStaticItemInfo(itemLink or itemID)

    if not itemName then
        hasUncachedItems = true
    end

    local quality = info.quality
    if quality == nil then
        quality = itemQuality or 1
    end

    local stackCount = info.stackCount or 1
    if stackCount < 1 then
        stackCount = 1
    end

    local isBound = IsSlotBound(bag, slot, info)
    local isQuestItem, bagQuestID = GetSlotQuestInfo(bag, slot)

    local entry = {
        bag = bag,
        slot = slot,
        isGeneralBag = (isGeneralBag == true),
        itemID = itemID,
        itemLink = itemLink,
        name = itemName or ("Item #" .. tostring(itemID)),
        icon = info.iconFileID or itemTexture,
        quality = quality,
        itemLevel = itemLevel or 0,
        itemType = itemType,
        itemSubType = itemSubType,
        maxStack = maxStack or 1,
        equipLoc = itemEquipLoc,
        stackCount = stackCount,
        vendorUnit = sellPrice or 0,
        hasNoValue = (info.hasNoValue == true),
        isLocked = (info.isLocked == true),
        isUserLocked = Dropit:IsItemLocked(itemID),
        isBound = isBound,
        isQuestItem = isQuestItem,
        bagQuestID = bagQuestID,
        classID = classID,
        subclassID = subclassID,
        bindType = bindType,
        isCraftingReagent = (isCraftingReagent == true),
    }

    if Dropit.QuestIntel then
        entry.questIntel = Dropit.QuestIntel:EvaluateItem(
            itemID,
            entry.name,
            isQuestItem or (classID == QUEST_CLASS_ID),
            bagQuestID
        )
    end
    entry.isSafeQuestDrop = (entry.questIntel ~= nil and entry.questIntel.canDrop == true)
    entry.pricing = Dropit.Pricing:ClassifyItem(entry)
    -- Only treat a completed/abandoned quest item as a 0-value top-priority drop if it has NO real Vendor/AH sale value!
    -- Tradeable completed quest items with real gold value (e.g., Green Hills of Stranglethorn pages) sort by their actual value.
    entry.isWorthlessQuestDrop = (entry.isSafeQuestDrop == true)
        and ((entry.pricing and entry.pricing.effectiveTotal or 0) <= 0)
    return entry
end

function Scanner:IsDropEligible(entry)
    if not entry or not entry.pricing then
        return false
    end
    if not entry.isGeneralBag or Dropit:IsReagentBagIndex(entry.bag) then
        return false
    end
    if entry.isLocked or entry.isUserLocked then
        return false
    end
    if Dropit:IsItemIgnored(entry.itemID) then
        return false
    end

    -- Leftover completed / abandoned grey quest items are SAFE & TOP-PRIORITY to drop!
    if entry.isSafeQuestDrop then
        return true
    end

    -- Protect items actively needed by a quest in your quest log
    if entry.questIntel and (entry.questIntel.state == "ACTIVE" or entry.questIntel.state == "ACTIVE_GREY") then
        return false
    end

    if entry.pricing.category == "NONE" then
        return false
    end
    if entry.isQuestItem
        or entry.classID == QUEST_CLASS_ID
        or entry.classID == KEY_CLASS_ID
    then
        return false
    end
    if Dropit.UNSELLABLE_ITEMS[entry.itemID]
        or Dropit:IsProfessionTool(entry.itemID, entry.classID, entry.subclassID, entry.equipLoc, entry.name)
        or Dropit:IsFirstAidItem(entry.itemID, entry.classID, entry.subclassID, entry.name, entry.quality)
        or Dropit:IsEngineeringExplosive(entry.itemID, entry.classID, entry.subclassID, entry.name)
    then
        return false
    end

    local maxQuality = (Dropit.db and Dropit.db.maxDropQuality) or 2
    if (entry.quality or 1) > maxQuality then
        return false
    end

    return true
end

function Scanner:ScanAllBags()
    hasUncachedItems = false

    local result = {
        freeGeneralSlots = 0,
        totalGeneralSlots = 0,
        isLowBagSpace = false,
        slotMap = {},
        dropHighlightMap = {},
        dropCandidates = {},
        sellAH = {},
        sellVendor = {},
        totalAHValue = 0,
        totalVendorValue = 0,
        hasUncachedItems = false,
    }

    if not C_Container or not C_Container.GetContainerNumSlots then
        return result
    end

    local maxBag = GetMaxPlayerBagIndex()

    for bag = 0, maxBag do
        if Dropit:IsPlayerBagIndex(bag) then
            local numSlots = C_Container.GetContainerNumSlots(bag) or 0
            if numSlots > 0 then
                local freeSlots, bagFamily = 0, 0
                if C_Container.GetContainerNumFreeSlots then
                    freeSlots, bagFamily = C_Container.GetContainerNumFreeSlots(bag)
                end
                local isReagentBag = Dropit:IsReagentBagIndex(bag)
                local isGeneralBag = (not isReagentBag) and ((bag == 0) or (bagFamily == nil) or (bagFamily == 0))

                if isGeneralBag then
                    result.totalGeneralSlots = result.totalGeneralSlots + numSlots
                    result.freeGeneralSlots = result.freeGeneralSlots + (freeSlots or 0)
                end

                for slot = 1, numSlots do
                    local entry = self:ScanSlot(bag, slot, isGeneralBag)
                    if entry then
                        local key = bag .. ":" .. slot
                        result.slotMap[key] = entry

                        if self:IsDropEligible(entry) then
                            result.dropCandidates[#result.dropCandidates + 1] = entry
                        end

                        if not entry.isUserLocked then
                            local cat = entry.pricing.category
                            if cat == "AH" then
                                result.sellAH[#result.sellAH + 1] = entry
                                result.totalAHValue = result.totalAHValue + (entry.pricing.ahNetTotal or 0)
                            elseif cat == "VENDOR" then
                                result.sellVendor[#result.sellVendor + 1] = entry
                                result.totalVendorValue = result.totalVendorValue + (entry.pricing.vendorTotal or 0)
                            end
                        end
                    end
                end
            end
        end
    end

    -- Sort drop candidates: worthless 0c leftover quest items FIRST, then lowest TOTAL stack value!
    -- Sellable completed quest items (e.g., Green Hills pages worth 3s+ on AH) sort fairly by their actual gold value.
    table.sort(result.dropCandidates, function(a, b)
        if (a.isWorthlessQuestDrop == true) ~= (b.isWorthlessQuestDrop == true) then
            return a.isWorthlessQuestDrop == true
        end
        local va = (a.pricing and a.pricing.effectiveTotal) or 0
        local vb = (b.pricing and b.pricing.effectiveTotal) or 0
        if va ~= vb then
            return va < vb
        end
        if (a.quality or 1) ~= (b.quality or 1) then
            return (a.quality or 1) < (b.quality or 1)
        end
        if (a.stackCount or 1) ~= (b.stackCount or 1) then
            return (a.stackCount or 1) < (b.stackCount or 1)
        end
        if a.bag ~= b.bag then
            return a.bag < b.bag
        end
        return a.slot < b.slot
    end)

    -- Sort sell lists: highest TOTAL stack value first
    table.sort(result.sellAH, function(a, b)
        local va = a.pricing.ahNetTotal or 0
        local vb = b.pricing.ahNetTotal or 0
        if va ~= vb then
            return va > vb
        end
        return (a.name or "") < (b.name or "")
    end)

    table.sort(result.sellVendor, function(a, b)
        local va = a.pricing.vendorTotal or 0
        local vb = b.pricing.vendorTotal or 0
        if va ~= vb then
            return va > vb
        end
        return (a.name or "") < (b.name or "")
    end)

    result.hasUncachedItems = hasUncachedItems

    local threshold = (Dropit.db and Dropit.db.freeSlotThreshold) or 5
    result.isLowBagSpace = (result.freeGeneralSlots < threshold)
    if result.isLowBagSpace and Dropit.db and Dropit.db.enabled ~= false and Dropit.db.highlightDropOnLowBags ~= false then
        local highlightCount = Dropit.db.dropHighlightCount or 1
        for i = 1, math.min(highlightCount, #result.dropCandidates) do
            local cand = result.dropCandidates[i]
            result.dropHighlightMap[cand.bag .. ":" .. cand.slot] = i
        end
    end

    Dropit.state.lastScan = result
    return result
end

function Scanner:GetSlotEntry(bag, slot)
    local scan = Dropit.state.lastScan
    if not scan or not scan.slotMap then
        return nil
    end
    return scan.slotMap[bag .. ":" .. slot]
end

function Scanner:GetDropHighlightRank(bag, slot)
    local scan = Dropit.state.lastScan
    if not scan or not scan.dropHighlightMap then
        return nil
    end
    return scan.dropHighlightMap[bag .. ":" .. slot]
end

local UNIVERSAL_REAGENT_BAG_FAMILY = 2048

-- Determines whether an item can actually be placed into a specialty or reagent bag.
-- Crucial for WoW Forever 1.60.1: profession bags (e.g., Apprentice's Mining Bag, bagFamily=1024)
-- can be equipped in slot 5 (Enum.BagIndex.ReagentBag). Any bag with a specific specialty bagFamily
-- MUST only accept items whose GetItemFamily bitmask overlaps bagFamily!
local function CanItemFitSpecialBag(itemFamily, isCraftingReagent, isReagentSlot, bagFamily)
    local fam = bagFamily or 0
    local isUniversalReagent = isReagentSlot and (fam == 0 or fam == UNIVERSAL_REAGENT_BAG_FAMILY)
    if isUniversalReagent then
        return (isCraftingReagent == true) or MasksOverlap(itemFamily, fam)
    end
    if fam ~= 0 then
        return MasksOverlap(itemFamily, fam)
    end
    return false
end

-- Finds zero-loss actions that immediately free a general main-bag slot:
--   1. COMBINE: merge two partial stacks of the same item (where fromCount + toCount <= maxStack)
--   2. MOVE: move a crafting reagent or specialty item into an empty slot in Reagent/Specialty bag
function Scanner:FindSpaceSavers()
    local savers = {}
    if not (C_Container and C_Container.GetContainerNumSlots) then
        return savers
    end

    local scan = Dropit.state.lastScan or self:ScanAllBags()
    if not scan or not scan.slotMap then
        return savers
    end

    local partialsByItem = {}
    for _, entry in pairs(scan.slotMap) do
        if entry.isGeneralBag and not entry.isLocked and (entry.maxStack or 1) > 1 and entry.stackCount < entry.maxStack then
            partialsByItem[entry.itemID] = partialsByItem[entry.itemID] or {}
            partialsByItem[entry.itemID][#partialsByItem[entry.itemID] + 1] = entry
        end
    end

    for _, list in pairs(partialsByItem) do
        if #list >= 2 then
            table.sort(list, function(a, b)
                if a.stackCount ~= b.stackCount then
                    return a.stackCount < b.stackCount
                end
                if a.bag ~= b.bag then return a.bag < b.bag end
                return a.slot < b.slot
            end)
            local small = list[1]
            for i = #list, 2, -1 do
                local target = list[i]
                if small.stackCount + target.stackCount <= (small.maxStack or 1) then
                    savers[#savers + 1] = {
                        kind = "COMBINE",
                        fromBag = small.bag,
                        fromSlot = small.slot,
                        toBag = target.bag,
                        toSlot = target.slot,
                        itemID = small.itemID,
                        itemLink = small.itemLink,
                        name = small.name,
                        icon = small.icon,
                        quality = small.quality,
                        fromCount = small.stackCount,
                        toCount = target.stackCount,
                        mergedCount = small.stackCount + target.stackCount,
                    }
                    break
                end
            end
        end
    end

    local reagentBag = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 5
    local maxEquipped = math.max(NUM_BAG_SLOTS or 4, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4, reagentBag)
    local targetBags = {}

    for bag = 1, maxEquipped do
        local numSlots = C_Container.GetContainerNumSlots(bag) or 0
        if numSlots > 0 and C_Container.GetContainerNumFreeSlots then
            local freeSlots, bagFamily = C_Container.GetContainerNumFreeSlots(bag)
            local isReagent = (bag == reagentBag)
            local isSpecialty = (bagFamily ~= nil and bagFamily ~= 0)
            if (freeSlots or 0) > 0 and (isReagent or isSpecialty) then
                local emptySlot = nil
                for s = 1, numSlots do
                    local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, s)
                    if not info or not info.itemID then
                        emptySlot = s
                        break
                    end
                end
                if emptySlot then
                    local realBagName = C_Container.GetBagName and C_Container.GetBagName(bag)
                    local bagName = (realBagName and realBagName ~= "") and realBagName
                        or (isReagent and "Reagent Bag" or "Specialty Bag")
                    targetBags[#targetBags + 1] = {
                        bag = bag,
                        emptySlot = emptySlot,
                        isReagent = isReagent,
                        bagFamily = bagFamily or 0,
                        bagName = bagName,
                    }
                end
            end
        end
    end

    if #targetBags > 0 then
        for _, entry in pairs(scan.slotMap) do
            if entry.isGeneralBag and not entry.isLocked then
                local itemFamily = GetItemFamilyMask(entry.itemLink or entry.itemID)
                for _, tb in ipairs(targetBags) do
                    local fits = CanItemFitSpecialBag(itemFamily, entry.isCraftingReagent, tb.isReagent, tb.bagFamily)
                    if fits then
                        savers[#savers + 1] = {
                            kind = "MOVE",
                            fromBag = entry.bag,
                            fromSlot = entry.slot,
                            toBag = tb.bag,
                            toSlot = tb.emptySlot,
                            toBagName = tb.bagName,
                            itemID = entry.itemID,
                            itemLink = entry.itemLink,
                            name = entry.name,
                            icon = entry.icon,
                            quality = entry.quality,
                            stackCount = entry.stackCount,
                        }
                        break
                    end
                end
            end
        end
    end

    return savers
end

function Scanner:CanItemFitWithoutFreeGeneralSlot(itemID, itemLink, quantity, isCraftingReagent)
    local qty = quantity or 1
    if not itemID or qty <= 0 then
        return true
    end

    local scan = Dropit.state.lastScan or self:ScanAllBags()
    local remaining = qty

    if scan and scan.slotMap then
        for _, entry in pairs(scan.slotMap) do
            if entry.itemID == itemID and (entry.maxStack or 1) > entry.stackCount then
                remaining = remaining - ((entry.maxStack or 1) - entry.stackCount)
                if remaining <= 0 then
                    return true
                end
            end
        end
    end

    if C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumFreeSlots then
        local reagentBag = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag) or 5
        local maxEquipped = math.max(NUM_BAG_SLOTS or 4, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4, reagentBag)
        local itemFamily = GetItemFamilyMask(itemLink or itemID)

        for bag = 1, maxEquipped do
            local numSlots = C_Container.GetContainerNumSlots(bag) or 0
            if numSlots > 0 then
                local freeSlots, bagFamily = C_Container.GetContainerNumFreeSlots(bag)
                local isReagent = (bag == reagentBag)
                local isSpecialty = (bagFamily ~= nil and bagFamily ~= 0)
                if (freeSlots or 0) > 0 then
                    if CanItemFitSpecialBag(itemFamily, isCraftingReagent, isReagent, bagFamily) then
                        return true
                    end
                end
            end
        end
    end

    return false
end

function Scanner:Refresh(immediate)
    local function doRefresh()
        pendingRefresh = false
        local scan = self:ScanAllBags()

        if Dropit.UI then
            Dropit.UI:RefreshData(scan)
        end
        if Dropit.QuickDrop then
            Dropit.QuickDrop:Update(scan)
        end
        if Dropit.MerchantPanel then
            Dropit.MerchantPanel:Update(scan)
        end
        if Dropit.BagOverlay then
            Dropit.BagOverlay:UpdateAllBags()
            Dropit.BagOverlay:UpdateToggleButtons()
            if Dropit.state.merchantOpen then
                Dropit.BagOverlay:UpdateMerchantFrame()
            end
        end
    end

    if immediate or not (C_Timer and C_Timer.After) then
        doRefresh()
        return
    end

    if pendingRefresh then
        return
    end
    pendingRefresh = true
    C_Timer.After(0.08, doRefresh)
end

function Scanner:CheckLowBagLootAlert()
    if not (Dropit.db and Dropit.db.lowBagLootAlert ~= false) then
        return false
    end

    local scan = self:ScanAllBags()
    local threshold = (Dropit.db and Dropit.db.freeSlotThreshold) or 5
    local free = (scan and scan.freeGeneralSlots) or 0
    if free >= threshold then
        lastLootAlertFree = nil
        return false
    end

    local now = (GetTime and GetTime()) or (time and time()) or 0
    if lastLootAlertFree ~= nil and free >= lastLootAlertFree and (now - lastLootAlertTime) < LOOT_ALERT_COOLDOWN then
        return false
    end

    lastLootAlertTime = now
    lastLootAlertFree = free

    local msg
    if free <= 0 then
        msg = "Low bag space! Your bags are FULL (0 free slots remaining)."
    elseif free == 1 then
        msg = "Low bag space! Only 1 free slot remaining."
    else
        msg = string.format("Low bag space! Only %d free slots remaining.", free)
    end

    if UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage(msg, 1.0, 0.28, 0.22, 1.0)
    end
    Dropit:Print("|cFFFF5544" .. msg .. "|r")
    return true
end

function Scanner:Init()
    if not CreateFrame then
        return
    end
    if self.eventFrame then
        return
    end

    local f = CreateFrame("Frame")
    self.eventFrame = f

    local events = {
        "BAG_UPDATE_DELAYED",
        "ITEM_LOCK_CHANGED",
        "GET_ITEM_INFO_RECEIVED",
        "PLAYER_ENTERING_WORLD",
        "MERCHANT_SHOW",
        "MERCHANT_CLOSED",
        "MERCHANT_UPDATE",
        "AUCTION_HOUSE_SHOW",
        "AUCTION_HOUSE_CLOSED",
        "LOOT_OPENED",
        "ADDON_LOADED",
    }
    for _, ev in ipairs(events) do
        pcall(f.RegisterEvent, f, ev)
    end

    f:SetScript("OnEvent", function(_, event, arg1)
        if event == "ADDON_LOADED" then
            if arg1 == "Blizzard_AuctionHouseUI" or arg1 == "Auctionator" then
                if Dropit.BagOverlay then
                    Dropit.BagOverlay:HookAuctionatorSelling()
                end
            end
        elseif event == "GET_ITEM_INFO_RECEIVED" then
            if hasUncachedItems then
                Scanner:Refresh(false)
            end
        elseif event == "PLAYER_ENTERING_WORLD" then
            if C_Timer and C_Timer.After then
                C_Timer.After(0.5, function()
                    Scanner:Refresh(true)
                end)
            else
                Scanner:Refresh(true)
            end
        elseif event == "MERCHANT_SHOW" then
            Dropit.state.merchantOpen = true
            Scanner:Refresh(true)
            if Dropit.MerchantPanel then
                Dropit.MerchantPanel:OnMerchantShow()
            end
        elseif event == "MERCHANT_CLOSED" then
            Dropit.state.merchantOpen = false
            if Dropit.MerchantPanel then
                Dropit.MerchantPanel:OnMerchantClosed()
            end
            Scanner:Refresh(true)
        elseif event == "MERCHANT_UPDATE" then
            if Dropit.BagOverlay then
                Dropit.BagOverlay:UpdateMerchantFrame()
            end
        elseif event == "AUCTION_HOUSE_SHOW" then
            Dropit.state.auctionHouseOpen = true
            if Dropit.BagOverlay then
                Dropit.BagOverlay:HookAuctionatorSelling()
            end
            Scanner:Refresh(true)
            if C_Timer and C_Timer.After then
                C_Timer.After(0.15, function()
                    if Dropit.BagOverlay and Dropit:IsAuctionHouseVisible() then
                        Dropit.BagOverlay:UpdateAuctionatorSelling()
                    end
                end)
            end
        elseif event == "AUCTION_HOUSE_CLOSED" then
            Dropit.state.auctionHouseOpen = false
            Scanner:Refresh(true)
        elseif event == "LOOT_OPENED" then
            if C_Timer and C_Timer.After then
                C_Timer.After(0.15, function()
                    Scanner:CheckLowBagLootAlert()
                end)
            else
                Scanner:CheckLowBagLootAlert()
            end
        else
            Scanner:Refresh(false)
        end
    end)
end
