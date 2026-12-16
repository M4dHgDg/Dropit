local _, ns = ...
local Dropit = ns.Dropit

local MailTracker = {}
Dropit.MailTracker = MailTracker

local ATTACHMENTS_MAX = ATTACHMENTS_MAX_RECEIVE or 12
local PENDING_TTL = 8.0

local inboxSnapshot = {}
local prevSigCounts = {}
local pendingSigCounts = {}
local pendingSigMeta = {}
local hooksInstalled = false

local function GetStaticItemInfo(spec)
    if C_Item and C_Item.GetItemInfo then
        return C_Item.GetItemInfo(spec)
    elseif GetItemInfo then
        return GetItemInfo(spec)
    end
    return nil
end

local function EscapePattern(str)
    return (tostring(str):gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
end

local function BuildSubjectPattern(globalStr, fallbackPrefix)
    if type(globalStr) == "string" and globalStr ~= "" then
        local pat = EscapePattern(globalStr)
        pat = pat:gsub("%%%%s", "(.+)")
        return "^" .. pat .. "$"
    end
    return "^" .. EscapePattern(fallbackPrefix) .. "(.+)$"
end

local function MatchExpiredSubject(subject)
    if type(subject) ~= "string" or subject == "" then
        return false, nil
    end
    local pat = BuildSubjectPattern(AUCTION_EXPIRED_MAIL_SUBJECT, "Auction expired: ")
    local matched = subject:match(pat)
    if matched then
        return true, matched
    end
    local lower = string.lower(subject)
    local eng = lower:match("^auction expired:%s*(.+)$")
    if eng then
        return true, eng
    end
    return false, nil
end

local function MatchSoldSubject(subject)
    if type(subject) ~= "string" or subject == "" then
        return false, nil
    end
    local pat = BuildSubjectPattern(AUCTION_SOLD_MAIL_SUBJECT, "Auction successful: ")
    local matched = subject:match(pat)
    if matched then
        return true, matched
    end
    local lower = string.lower(subject)
    local eng = lower:match("^auction successful:%s*(.+)$")
    if eng then
        return true, eng
    end
    return false, nil
end

-- Stable key that distinguishes random-enchant suffixes (e.g., "of the Eagle" vs "of the Bear")
function Dropit:GetExpiredItemKey(itemLink, itemID, itemName)
    local id = tonumber(itemID)
    if not id and itemLink and not self.IsSecret(itemLink) then
        id = tonumber(tostring(itemLink):match("item:(%d+)"))
    end
    if not id then
        return nil
    end

    local bracketName = nil
    if itemLink and not self.IsSecret(itemLink) then
        bracketName = tostring(itemLink):match("%[(.-)%]")
    end
    if (not bracketName or bracketName == "") and type(itemName) == "string" and itemName ~= "" then
        bracketName = itemName
    end

    if bracketName and bracketName ~= "" then
        return tostring(id) .. ":" .. string.lower(bracketName)
    end
    return tostring(id)
end

local function EnsureExpiredTable()
    if not Dropit.charDB then
        return nil
    end
    Dropit.charDB.expiredAH = Dropit.charDB.expiredAH or {}
    return Dropit.charDB.expiredAH
end

function MailTracker:GetExpiredCount(itemLink, itemID, itemName)
    local tbl = EnsureExpiredTable()
    if not tbl then
        return 0
    end
    local key = Dropit:GetExpiredItemKey(itemLink, itemID, itemName)
    if key and tbl[key] then
        return tbl[key].count or 0
    end
    -- Fallback check by bare itemID if link lacked a name
    if itemID and tbl[tostring(itemID)] then
        return tbl[tostring(itemID)].count or 0
    end
    return 0
end

function MailTracker:GetTrackedCount()
    local tbl = EnsureExpiredTable()
    if not tbl then
        return 0
    end
    local n = 0
    for _, rec in pairs(tbl) do
        if type(rec) == "table" and (rec.count or 0) > 0 then
            n = n + 1
        end
    end
    return n
end

function MailTracker:RecordExpired(itemLink, itemID, itemName, quality, maxStack)
    -- Only track non-stackable items (gear, weapons, bags, etc.); never stackable trade goods!
    if maxStack ~= nil and maxStack > 1 then
        return 0
    end
    local tbl = EnsureExpiredTable()
    if not tbl then
        return 0
    end
    local key = Dropit:GetExpiredItemKey(itemLink, itemID, itemName)
    if not key then
        return 0
    end

    local rec = tbl[key]
    if type(rec) ~= "table" then
        rec = {
            count = 0,
            itemID = tonumber(itemID) or 0,
            name = itemName or (itemLink and tostring(itemLink):match("%[(.-)%]")) or ("Item #" .. tostring(itemID)),
            quality = quality or 1,
        }
        tbl[key] = rec
    end
    rec.count = (rec.count or 0) + 1
    rec.lastTime = time and time() or 0
    if quality ~= nil then
        rec.quality = quality
    end
    if itemName and itemName ~= "" then
        rec.name = itemName
    end

    local limit = (Dropit.db and Dropit.db.maxAHExpired)
    if limit == nil then limit = 2 end
    local q = rec.quality or 1
    local label = itemLink or rec.name

    if limit > 0 and rec.count >= limit and q <= 2 then
        Dropit:Print(string.format("%s expired on AH |cFFFFAA33(%dx)|r - now marked for |cFF33E66BVendor|r.", label, rec.count))
    elseif q >= 3 and limit > 0 and rec.count >= limit then
        Dropit:Print(string.format("%s expired on AH |cFFFFAA33(%dx)|r - kept for AH (Rare+).", label, rec.count))
    else
        Dropit:Print(string.format("%s expired on AH |cFFFFD100(%dx)|r.", label, rec.count))
    end

    if Dropit.Scanner then
        Dropit.Scanner:Refresh(false)
    end
    if Dropit.SettingsPanel then
        Dropit.SettingsPanel:Refresh()
    end
    return rec.count
end

function MailTracker:ClearByItemName(soldItemName)
    if type(soldItemName) ~= "string" or soldItemName == "" then
        return 0
    end
    local tbl = EnsureExpiredTable()
    if not tbl then
        return 0
    end
    local targetLower = string.lower(soldItemName)
    local cleared = 0
    for key, rec in pairs(tbl) do
        if type(rec) == "table" and type(rec.name) == "string" and string.lower(rec.name) == targetLower then
            tbl[key] = nil
            cleared = cleared + 1
        end
    end
    if cleared > 0 then
        if Dropit.Scanner then
            Dropit.Scanner:Refresh(false)
        end
        if Dropit.SettingsPanel then
            Dropit.SettingsPanel:Refresh()
        end
    end
    return cleared
end

function MailTracker:ClearAll()
    if not Dropit.charDB then
        return
    end
    Dropit.charDB.expiredAH = {}
    Dropit:Print("AH expired history cleared for this character.")
    if Dropit.Scanner then
        Dropit.Scanner:Refresh(true)
    end
    if Dropit.SettingsPanel then
        Dropit.SettingsPanel:Refresh()
    end
end

local function BuildInboxSnapshot()
    local snap = {}
    local sigCounts = {}
    if not (GetInboxNumItems and GetInboxHeaderInfo) then
        return snap, sigCounts
    end

    local numItems = GetInboxNumItems() or 0
    for i = 1, numItems do
        local _, _, _, subject, money, _, daysLeft, hasItem = GetInboxHeaderInfo(i)
        if subject and Dropit.IsSecret(subject) then
            subject = nil
        end

        local invoiceType, invoiceItemName = nil, nil
        if GetInboxInvoiceInfo then
            invoiceType, invoiceItemName = GetInboxInvoiceInfo(i)
            if invoiceItemName and Dropit.IsSecret(invoiceItemName) then
                invoiceItemName = nil
            end
        end

        local isExpired, expiredSubjName = MatchExpiredSubject(subject)
        local isSold, soldSubjName = MatchSoldSubject(subject)
        if invoiceType == "seller" or invoiceType == "seller_temp_invoice" then
            isSold = true
        end

        local daysBucket = math.floor(((tonumber(daysLeft) or 0) * 10000) + 0.5)

        if isExpired and (hasItem or 0) > 0 then
            local attachments = {}
            for a = 1, ATTACHMENTS_MAX do
                local itemLink = GetInboxItemLink and GetInboxItemLink(i, a) or nil
                if itemLink and not Dropit.IsSecret(itemLink) then
                    local attName, itemID, _, count, quality = nil, nil, nil, 1, nil
                    if GetInboxItem then
                        attName, itemID, _, count, quality = GetInboxItem(i, a)
                    end
                    if not itemID then
                        itemID = tonumber(tostring(itemLink):match("item:(%d+)"))
                    end
                    if itemID and not Dropit.IsSecret(itemID) then
                        local infoName, _, infoQuality, _, _, _, _, maxStack = GetStaticItemInfo(itemLink)
                        local q = quality
                        if q == nil then q = infoQuality or 1 end
                        local finalName = (infoName and infoName ~= "" and infoName)
                            or (attName and attName ~= "" and attName)
                            or (tostring(itemLink):match("%[(.-)%]"))
                            or expiredSubjName
                        local key = Dropit:GetExpiredItemKey(itemLink, itemID, finalName)
                        local ms = maxStack or 1
                        if key and ms <= 1 then
                            local sig = string.format("EXP|%s|%d|%d", key, daysBucket, a)
                            sigCounts[sig] = (sigCounts[sig] or 0) + 1
                            attachments[a] = {
                                sig = sig,
                                kind = "EXPIRED",
                                key = key,
                                itemID = itemID,
                                itemLink = itemLink,
                                name = finalName,
                                quality = q,
                                maxStack = ms,
                                count = count or 1,
                            }
                        end
                    end
                end
            end
            snap[i] = {
                kind = "EXPIRED",
                attachments = attachments,
            }
        elseif isSold and ((money or 0) > 0 or invoiceType == "seller") then
            local soldName = invoiceItemName or soldSubjName
            if type(soldName) == "string" and soldName ~= "" then
                local sig = string.format("SOLD|%s|%d", string.lower(soldName), daysBucket)
                sigCounts[sig] = (sigCounts[sig] or 0) + 1
                snap[i] = {
                    kind = "SOLD",
                    sig = sig,
                    name = soldName,
                }
            end
        end
    end

    return snap, sigCounts
end

local function QueuePendingSig(meta)
    if not meta or not meta.sig then
        return
    end
    local sig = meta.sig
    local maxAvailable = prevSigCounts[sig] or 1
    local curPending = pendingSigCounts[sig] or 0
    if curPending < maxAvailable then
        pendingSigCounts[sig] = curPending + 1
    end
    local now = (GetTime and GetTime()) or (time and time()) or 0
    pendingSigMeta[sig] = {
        kind = meta.kind,
        key = meta.key,
        itemID = meta.itemID,
        itemLink = meta.itemLink,
        name = meta.name,
        quality = meta.quality,
        maxStack = meta.maxStack,
        expiresAt = now + PENDING_TTL,
    }
end

local function OnTakeItem(mailIndex, attachIndex)
    local mail = inboxSnapshot[mailIndex]
    if not mail or mail.kind ~= "EXPIRED" or not mail.attachments then
        return
    end
    if attachIndex then
        local att = mail.attachments[attachIndex]
        if att then
            QueuePendingSig(att)
        end
    else
        for _, att in pairs(mail.attachments) do
            QueuePendingSig(att)
        end
    end
end

local function OnTakeMoney(mailIndex)
    local mail = inboxSnapshot[mailIndex]
    if not mail or mail.kind ~= "SOLD" then
        return
    end
    QueuePendingSig(mail)
end

local function OnAutoLootMail(mailIndex)
    local mail = inboxSnapshot[mailIndex]
    if not mail then
        return
    end
    if mail.kind == "EXPIRED" and mail.attachments then
        for _, att in pairs(mail.attachments) do
            QueuePendingSig(att)
        end
    elseif mail.kind == "SOLD" then
        QueuePendingSig(mail)
    end
end

function MailTracker:ProcessInboxUpdate()
    local newSnap, newCounts = BuildInboxSnapshot()
    local now = (GetTime and GetTime()) or (time and time()) or 0

    for sig, wanted in pairs(pendingSigCounts) do
        local meta = pendingSigMeta[sig]
        local prev = prevSigCounts[sig] or 0
        local curr = newCounts[sig] or 0
        local removed = prev - curr
        if removed > 0 and meta then
            local confirmed = math.min(wanted, removed)
            for _ = 1, confirmed do
                if meta.kind == "EXPIRED" then
                    self:RecordExpired(meta.itemLink, meta.itemID, meta.name, meta.quality, meta.maxStack)
                elseif meta.kind == "SOLD" then
                    self:ClearByItemName(meta.name)
                end
            end
            wanted = wanted - confirmed
        end

        if wanted <= 0 or (meta and now > (meta.expiresAt or 0)) then
            pendingSigCounts[sig] = nil
            pendingSigMeta[sig] = nil
        else
            pendingSigCounts[sig] = wanted
        end
    end

    inboxSnapshot = newSnap
    prevSigCounts = newCounts
end

function MailTracker:ResetSession()
    inboxSnapshot = {}
    prevSigCounts = {}
    pendingSigCounts = {}
    pendingSigMeta = {}
end

function MailTracker:Init()
    if self.eventFrame or not CreateFrame then
        return
    end

    if not hooksInstalled and hooksecurefunc then
        hooksInstalled = true
        if TakeInboxItem then
            hooksecurefunc("TakeInboxItem", OnTakeItem)
        end
        if AutoLootMailItem then
            hooksecurefunc("AutoLootMailItem", OnAutoLootMail)
        end
        if TakeInboxMoney then
            hooksecurefunc("TakeInboxMoney", OnTakeMoney)
        end
    end

    local f = CreateFrame("Frame")
    self.eventFrame = f
    local events = {
        "MAIL_SHOW",
        "MAIL_INBOX_UPDATE",
        "MAIL_CLOSED",
    }
    for _, ev in ipairs(events) do
        pcall(f.RegisterEvent, f, ev)
    end

    f:SetScript("OnEvent", function(_, event)
        if event == "MAIL_CLOSED" then
            MailTracker:ResetSession()
        else
            MailTracker:ProcessInboxUpdate()
        end
    end)
end
