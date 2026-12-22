local _, ns = ...
local Dropit = ns.Dropit

local QuestIntel = {}
Dropit.QuestIntel = QuestIntel

local QUESTIEDB_CONTRACT = 2
local QUEST_INDEX_SCHEMA = 1
local TICK_SECONDS = 0.05
local TICK_BUDGET_MS = 2
local GROUP_ITEM_OBJECTIVES = 3
local SPECIAL_FLAG_REPEATABLE = 1

local questieLib = nil -- false once checked and unavailable
local reverseIndex = nil -- [itemID] = { [questID] = true }
local activeByItemID = {} -- [itemID] = { [questID] = info }
local activeByItemName = {} -- [lowerItemName] = { [questID] = info }
local activeByQuestID = {} -- [questID] = info
local logDirty = true
local indexBuilding = false

local OBJECTIVE_PATTERNS = {
    "^(.-)%s*:%s*%d+/%d+$",
    "^%d+/%d+%s+(.+)$",
}

local function GetQuestieDB()
    if questieLib == nil then
        local lib = _G.LibQuestieDB
        if lib and lib.Quest and lib.RequireContract and lib.RequireContract(QUESTIEDB_CONTRACT) then
            questieLib = lib
        else
            questieLib = false
        end
    end
    return questieLib or nil
end

local function GetQuestieDataVersion(lib)
    local addonName = lib.addonName or "QuestieDB"
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        local ver = C_AddOns.GetAddOnMetadata(addonName, "Version") or "?"
        local commit = C_AddOns.GetAddOnMetadata(addonName, "X-BUILD-COMMIT") or "?"
        local flavor = C_AddOns.GetAddOnMetadata(addonName, "X-Flavor") or "?"
        return ver .. "/" .. commit .. "/" .. flavor
    end
    return "v1"
end

local function IsQuestCompleted(questID)
    if not questID or questID <= 0 then return false end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        return C_QuestLog.IsQuestFlaggedCompleted(questID) == true
    end
    if IsQuestFlaggedCompleted then
        return IsQuestFlaggedCompleted(questID) == true
    end
    return false
end

local function IsOnQuest(questID)
    if not questID or questID <= 0 then return false end
    if C_QuestLog and C_QuestLog.IsOnQuest then
        return C_QuestLog.IsOnQuest(questID) == true
    end
    return activeByQuestID[questID] ~= nil
end

local function IsQuestReadyToTurnIn(questID)
    if not questID or questID <= 0 then return false end
    if C_QuestLog and C_QuestLog.IsComplete then
        return C_QuestLog.IsComplete(questID) == true
    end
    local info = activeByQuestID[questID]
    return info and info.isComplete == true or false
end

local function IsQuestLevelGrey(questLevel)
    if type(questLevel) ~= "number" or questLevel <= 0 then
        return false
    end
    local playerLevel = (UnitLevel and UnitLevel("player")) or 0
    if playerLevel <= 0 then
        return false
    end
    local greenRange = (GetQuestGreenRange and GetQuestGreenRange()) or 8
    return (playerLevel - questLevel) > greenRange
end

local function AddLearnedQuest(itemID, questID, title, level)
    if not itemID or itemID <= 0 or not questID or questID <= 0 then return end
    if not Dropit.db then return end
    Dropit.db.learnedQuests = Dropit.db.learnedQuests or {}
    Dropit.db.learnedQuests[itemID] = Dropit.db.learnedQuests[itemID] or {}
    local faction = (UnitFactionGroup and UnitFactionGroup("player")) or "Neutral"
    Dropit.db.learnedQuests[itemID][questID] = {
        name = title,
        level = level or 0,
        faction = faction,
    }
end

-- Scans the player's live Quest Log to learn item <-> quest links and track active quests
function QuestIntel:RefreshQuestLog()
    logDirty = false
    activeByItemID = {}
    activeByItemName = {}
    activeByQuestID = {}

    local numEntries = (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries())
        or (GetNumQuestLogEntries and GetNumQuestLogEntries()) or 0

    for i = 1, numEntries do
        local questID, title, level, isComplete
        if C_QuestLog and C_QuestLog.GetInfo then
            local info = C_QuestLog.GetInfo(i)
            if info and not info.isHeader and info.questID and not Dropit.IsSecret(info.questID) then
                questID = info.questID
                title = (not Dropit.IsSecret(info.title)) and info.title or nil
                level = (not Dropit.IsSecret(info.level)) and info.level or 0
                isComplete = IsQuestReadyToTurnIn(questID)
            end
        elseif GetQuestLogTitle then
            local t, lvl, _, isHeader, _, comp, _, qid = GetQuestLogTitle(i)
            if not isHeader and qid then
                questID, title, level = qid, t, lvl or 0
                isComplete = (comp == 1 or comp == true)
            end
        end

        if questID and questID > 0 then
            local qRecord = {
                questID = questID,
                name = title or ("Quest #" .. tostring(questID)),
                level = level or 0,
                isComplete = isComplete == true,
                objectiveTexts = {},
            }
            activeByQuestID[questID] = qRecord

            -- Quest tracker usable item (e.g. Yeh'kinya's Bramble!)
            if GetQuestLogSpecialItemInfo then
                local link = GetQuestLogSpecialItemInfo(i)
                if type(link) == "string" and not Dropit.IsSecret(link) then
                    local usedID = tonumber(link:match("item:(%d+)"))
                    if usedID and usedID > 0 then
                        activeByItemID[usedID] = activeByItemID[usedID] or {}
                        activeByItemID[usedID][questID] = qRecord
                        AddLearnedQuest(usedID, questID, qRecord.name, qRecord.level)
                    end
                end
            end

            -- Quest objectives (both classic "item" collect objectives AND custom Forever delivery text objectives!)
            local objectives = C_QuestLog and C_QuestLog.GetQuestObjectives and C_QuestLog.GetQuestObjectives(questID)
            for _, obj in ipairs(objectives or {}) do
                if obj then
                    if type(obj.text) == "string" and not Dropit.IsSecret(obj.text) and obj.text ~= "" then
                        qRecord.objectiveTexts[#qRecord.objectiveTexts + 1] = string.lower(obj.text)
                    end
                    if obj.type == "item" then
                        local oid = obj.itemID
                        if type(oid) == "number" and not Dropit.IsSecret(oid) and oid > 0 then
                            activeByItemID[oid] = activeByItemID[oid] or {}
                            activeByItemID[oid][questID] = qRecord
                            AddLearnedQuest(oid, questID, qRecord.name, qRecord.level)
                        elseif type(obj.text) == "string" and not Dropit.IsSecret(obj.text) then
                            local extracted
                            for _, pat in ipairs(OBJECTIVE_PATTERNS) do
                                extracted = extracted or obj.text:match(pat)
                            end
                            extracted = extracted and extracted:match("^%s*(.-)%s*$")
                            if extracted and extracted ~= "" then
                                local key = string.lower(extracted)
                                activeByItemName[key] = activeByItemName[key] or {}
                                activeByItemName[key][questID] = qRecord
                            end
                        end
                    end
                end
            end
        end
    end
end

local function AddQuestToIndex(items, itemID, questID)
    if type(itemID) ~= "number" or itemID <= 0 then return end
    local bucket = items[itemID]
    if not bucket then
        items[itemID] = { [questID] = true }
    else
        bucket[questID] = true
    end
end

-- Asynchronously builds a lightweight itemID -> questIDs reverse index from LibQuestieDB's public API
function QuestIntel:StartQuestieIndex()
    local lib = GetQuestieDB()
    if not lib or indexBuilding or reverseIndex then
        return
    end

    local version = GetQuestieDataVersion(lib)
    if Dropit.db and Dropit.db.questIndex
        and Dropit.db.questIndex.version == version
        and Dropit.db.questIndex.schema == QUEST_INDEX_SCHEMA
        and type(Dropit.db.questIndex.items) == "table"
    then
        reverseIndex = Dropit.db.questIndex.items
        return
    end

    if not (lib.Quest.GetAllIds and lib.Quest.Get) then
        return
    end

    local questIDs = lib.Quest.GetAllIds()
    if type(questIDs) ~= "table" then
        return
    end

    local items = {}
    local pos = 1

    local function processOne(questID)
        local objectives = lib.Quest.Get(questID, "objectives")
        local itemObjs = type(objectives) == "table" and objectives[GROUP_ITEM_OBJECTIVES]
        if type(itemObjs) == "table" then
            for _, entry in ipairs(itemObjs) do
                local id = type(entry) == "table" and entry[1] or entry
                AddQuestToIndex(items, id, questID)
            end
        end

        local reqSource = lib.Quest.Get(questID, "requiredSourceItems")
        if type(reqSource) == "table" then
            for _, id in ipairs(reqSource) do
                AddQuestToIndex(items, id, questID)
            end
        end

        local sourceId = lib.Quest.Get(questID, "sourceItemId")
        AddQuestToIndex(items, sourceId, questID)
    end

    if not (C_Timer and C_Timer.NewTicker and debugprofilestop) then
        for _, qid in ipairs(questIDs) do
            processOne(qid)
        end
        reverseIndex = items
        if Dropit.db then
            Dropit.db.questIndex = { version = version, schema = QUEST_INDEX_SCHEMA, items = items }
        end
        return
    end

    indexBuilding = true
    local ticker
    ticker = C_Timer.NewTicker(TICK_SECONDS, function()
        local started = debugprofilestop()
        repeat
            local qid = questIDs[pos]
            if not qid then
                ticker:Cancel()
                indexBuilding = false
                reverseIndex = items
                if Dropit.db then
                    Dropit.db.questIndex = { version = version, schema = QUEST_INDEX_SCHEMA, items = items }
                end
                if Dropit.Scanner then
                    Dropit.Scanner:Refresh(false)
                end
                return
            end
            pos = pos + 1
            processOne(qid)
        until (debugprofilestop() - started) >= TICK_BUDGET_MS
    end)
end

function QuestIntel:IsQuestieAvailable()
    return GetQuestieDB() ~= nil
end

local function DescribeQuest(questID)
    local activeRec = activeByQuestID[questID]
    local isActive = (activeRec ~= nil) or IsOnQuest(questID)
    local isReady = isActive and ((activeRec and activeRec.isComplete) or IsQuestReadyToTurnIn(questID))
    local isCompleted = (not isActive) and IsQuestCompleted(questID)

    local name = activeRec and activeRec.name
    local level = activeRec and activeRec.level or 0
    local isRepeatable = false

    local lib = GetQuestieDB()
    if lib and lib.Quest and lib.Quest.Get then
        if not name then
            local qName = lib.Quest.Get(questID, "name")
            if type(qName) == "string" and qName ~= "" then
                name = qName
            end
        end
        if level == 0 then
            local qLvl = lib.Quest.Get(questID, "questLevel")
            if type(qLvl) == "number" and qLvl > 0 then
                level = qLvl
            end
        end
        local sFlags = lib.Quest.Get(questID, "specialFlags")
        if type(sFlags) == "number" and (sFlags % (2 * SPECIAL_FLAG_REPEATABLE)) >= SPECIAL_FLAG_REPEATABLE then
            isRepeatable = true
        end
    end

    if not name and C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local t = C_QuestLog.GetTitleForQuestID(questID)
        if type(t) == "string" and not Dropit.IsSecret(t) and t ~= "" then
            name = t
        end
    end

    return {
        questID = questID,
        name = name or ("Quest #" .. tostring(questID)),
        level = level or 0,
        isActive = isActive,
        isReady = isReady,
        isCompleted = isCompleted,
        isRepeatable = isRepeatable,
        isGrey = IsQuestLevelGrey(level),
    }
end

local function FormatQuestLabel(q)
    if q.level and q.level > 0 then
        return string.format("[%d] %s", q.level, q.name)
    end
    return q.name
end

function QuestIntel:EvaluateItem(itemID, itemName, isBagQuestItem, bagQuestID)
    if not itemID then
        return nil
    end
    if logDirty then
        self:RefreshQuestLog()
    end

    local questSet = {}
    local learnedMeta = {}

    if bagQuestID and type(bagQuestID) == "number" and bagQuestID > 0 then
        questSet[bagQuestID] = true
    end

    -- 1. Live Quest Log matches
    if activeByItemID[itemID] then
        for qid in pairs(activeByItemID[itemID]) do
            questSet[qid] = true
        end
    end
    if type(itemName) == "string" and itemName ~= "" then
        local lowerName = string.lower(itemName)
        if activeByItemName[lowerName] then
            for qid, rec in pairs(activeByItemName[lowerName]) do
                questSet[qid] = true
                AddLearnedQuest(itemID, qid, rec.name, rec.level)
            end
        end
        -- Delivery / turn-in objective text matching (catches custom WoW Forever quests like
        -- "Bring Tazzik's Sweaty Shirt to Friz Frazzlespark in Powderfuse Port.")
        if isBagQuestItem and #lowerName >= 4 then
            for qid, rec in pairs(activeByQuestID) do
                if not questSet[qid] and rec.objectiveTexts then
                    for _, objText in ipairs(rec.objectiveTexts) do
                        if objText:find(lowerName, 1, true) then
                            questSet[qid] = true
                            AddLearnedQuest(itemID, qid, rec.name, rec.level)
                            break
                        end
                    end
                end
            end
        end
    end

    -- 2. QuestieDB reverse index + startQuest
    if reverseIndex and reverseIndex[itemID] then
        for qid in pairs(reverseIndex[itemID]) do
            questSet[qid] = true
        end
    end
    local lib = GetQuestieDB()
    if lib and lib.Item and lib.Item.Get then
        local startQuest = lib.Item.Get(itemID, "startQuest")
        if type(startQuest) == "number" and startQuest > 0 then
            questSet[startQuest] = true
        end
    end

    -- 3. Learned quests from previous quest log sessions
    local playerFaction = (UnitFactionGroup and UnitFactionGroup("player")) or "Neutral"
    local learned = Dropit.db and Dropit.db.learnedQuests and Dropit.db.learnedQuests[itemID]
    if type(learned) == "table" then
        for qid, meta in pairs(learned) do
            if not meta.faction or meta.faction == playerFaction or IsOnQuest(qid) then
                questSet[qid] = true
                learnedMeta[qid] = meta
            end
        end
    end

    local quests = {}
    for qid in pairs(questSet) do
        local q = DescribeQuest(qid)
        if learnedMeta[qid] then
            if q.name == ("Quest #" .. tostring(qid)) and learnedMeta[qid].name then
                q.name = learnedMeta[qid].name
            end
            if q.level == 0 and (learnedMeta[qid].level or 0) > 0 then
                q.level = learnedMeta[qid].level
                q.isGrey = IsQuestLevelGrey(q.level)
            end
        end
        quests[#quests + 1] = q
    end

    if #quests == 0 then
        if isBagQuestItem then
            return {
                state = "UNKNOWN_QUEST",
                canDrop = false,
                tooltipText = "Quest item (no quest link found)",
                tooltipColor = { 0.85, 0.85, 0.55 },
            }
        end
        return nil
    end

    local activeNonGrey, activeGrey, futureNonGrey, repeatableQ, greyOrphan, completedQ = nil, nil, nil, nil, nil, nil

    for _, q in ipairs(quests) do
        if q.isActive then
            if q.isGrey then
                activeGrey = activeGrey or q
            else
                activeNonGrey = activeNonGrey or q
            end
        elseif q.isRepeatable then
            repeatableQ = repeatableQ or q
        elseif q.isCompleted then
            completedQ = completedQ or q
        else
            if q.isGrey then
                greyOrphan = greyOrphan or q
            else
                futureNonGrey = futureNonGrey or q
            end
        end
    end

    local dropCompleted = (Dropit.db == nil) or (Dropit.db.dropCompletedQuestItems ~= false)
    local dropGreyActive = (Dropit.db ~= nil) and (Dropit.db.dropGreyActiveQuests == true)

    if activeNonGrey then
        local prefix = activeNonGrey.isReady and "Ready to turn in: " or "In your log: "
        return {
            state = "ACTIVE",
            canDrop = false,
            primaryQuest = activeNonGrey,
            tooltipText = prefix .. FormatQuestLabel(activeNonGrey),
            tooltipColor = activeNonGrey.isReady and { 0.25, 0.95, 0.45 } or { 1.0, 0.82, 0.15 },
        }
    end

    if activeGrey then
        local prefix = activeGrey.isReady and "Ready to turn in: " or "In your log: "
        local suffix = dropGreyActive and " (Grey - droppable)" or " (Grey)"
        return {
            state = "ACTIVE_GREY",
            canDrop = dropGreyActive,
            primaryQuest = activeGrey,
            tooltipText = prefix .. FormatQuestLabel(activeGrey) .. suffix,
            tooltipColor = { 0.65, 0.65, 0.65 },
        }
    end

    if futureNonGrey then
        return {
            state = "FUTURE",
            canDrop = false,
            primaryQuest = futureNonGrey,
            tooltipText = "Quest ahead: " .. FormatQuestLabel(futureNonGrey),
            tooltipColor = { 0.90, 0.80, 0.45 },
        }
    end

    if repeatableQ then
        return {
            state = "FUTURE",
            canDrop = false,
            primaryQuest = repeatableQ,
            tooltipText = "Repeatable: " .. FormatQuestLabel(repeatableQ),
            tooltipColor = { 0.45, 0.80, 1.0 },
        }
    end

    -- Only actual quest-flagged items should be flagged "safe to drop" on quest completion/grey status.
    -- Normal trade goods / gems / materials (e.g. Jade, Cloth, Bars) keep their normal Vendor/AH value & quality rules!
    local allowQuestDrop = dropCompleted and (isBagQuestItem == true)

    if completedQ and not greyOrphan then
        return {
            state = "COMPLETED",
            canDrop = allowQuestDrop,
            primaryQuest = completedQ,
            tooltipText = "Quest completed: " .. FormatQuestLabel(completedQ) .. (allowQuestDrop and " (safe to drop)" or ""),
            tooltipColor = { 0.30, 0.95, 0.45 },
        }
    end

    if greyOrphan then
        return {
            state = "GREY_ORPHAN",
            canDrop = allowQuestDrop,
            primaryQuest = greyOrphan,
            tooltipText = "Grey quest (not in log): " .. FormatQuestLabel(greyOrphan) .. (allowQuestDrop and " (safe to drop)" or ""),
            tooltipColor = { 0.72, 0.72, 0.72 },
        }
    end

    return nil
end

function QuestIntel:Init()
    self:RefreshQuestLog()
    self:StartQuestieIndex()

    if self.eventFrame or not CreateFrame then
        return
    end

    local f = CreateFrame("Frame")
    self.eventFrame = f
    local events = {
        "QUEST_LOG_UPDATE",
        "QUEST_ACCEPTED",
        "QUEST_TURNED_IN",
        "QUEST_REMOVED",
        "PLAYER_LEVEL_UP",
    }
    for _, ev in ipairs(events) do
        pcall(f.RegisterEvent, f, ev)
    end

    f:SetScript("OnEvent", function()
        logDirty = true
        if Dropit.Scanner then
            Dropit.Scanner:Refresh(false)
        end
    end)
end
