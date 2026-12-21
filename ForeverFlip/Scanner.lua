local ADDON, FF = ...
local M, UI = FF.Market, FF.UI
local frame = CreateFrame("Frame")
local scan
local ahOpen = false
local lastAttempt = 0
local openedFromAH = false

local defaults = { minProfit = 1000, maxSpend = 100000, minSold = 0, maxQuantity = 0 }

function FF:Print(message)
    print("|cffffcd70ForeverFlip|r: " .. tostring(message))
end

function FF:SetStatus(message)
    self.status = message
    UI:SetStatus(message)
end

local function initialize()
    if type(ForeverFlipDB) ~= "table" then ForeverFlipDB = {} end
    local db = ForeverFlipDB
    if type(db.markets) ~= "table" then db.markets = {} end
    if type(db.settings) ~= "table" then db.settings = {} end
    for key, value in pairs(defaults) do
        if type(db.settings[key]) ~= "number" then db.settings[key] = value end
    end
    -- The fee is now fixed for the faction auction house; the old user-entered quantity cap is replaced by smart sizing.
    db.settings.maxUnits, db.settings.feePct, db.settings.minROI = nil, nil, nil
    db.settings.categories = nil
    db.settings.category = nil
    -- Users explicitly requested safest flips first. Apply the new default
    -- once; subsequent manual column choices remain available.
    if db.settings.riskRankingVersion~=1 then
        db.settings.sortKey="flipScore"; db.settings.sortAscending=false
        db.settings.riskRankingVersion=1
    end
    if db.settings.sortKey=="roi" or not M.SORT_KEYS[db.settings.sortKey] then db.settings.sortKey="flipScore"; db.settings.sortAscending=false end
    if type(db.settings.sortAscending) ~= "boolean" then db.settings.sortAscending=false end
    if type(ForeverFlipCharacterDB) ~= "table" then ForeverFlipCharacterDB = {} end
    local character = ForeverFlipCharacterDB
    if type(character.markets) ~= "table" then character.markets = {} end
    -- Old targeted scans could divide a grouped buyout by the availability.
    -- Keep full replicate snapshots and the trading ledger, discard affected
    -- price history and partial snapshots once per storage scope.
    local function migrate(store)
        if (store.schema or 0)<7 then
            for _, market in pairs(store.markets) do
                if market.targetChecked or (market.latest and market.latest.scope=="targeted") then
                    market.history={}; market.targetChecked=nil
                    if market.latest and market.latest.scope=="targeted" then market.latest=nil end
                end
            end
            store.schema=7
        end
    end
    migrate(db); migrate(character)
    if not M.IsRuleset(character.ruleset) then character.ruleset = nil end
    if type(db.minimap) ~= "table" then db.minimap = {} end
    if type(db.minimap.minimapPos) ~= "number" then db.minimap.minimapPos = 225 end
    FF.db, FF.settings, FF.character = db, db.settings, character
    if FF.Ledger then FF.Ledger:RecoverPending() end
end

local function selectMarket()
    if not FF.db then initialize() end
    local faction = UnitFactionGroup("player")
    local region = GetCurrentRegion and GetCurrentRegion()
    local key, label, hasRegion = M.MarketIdentity(region, FF.character.ruleset, faction)
    if not key then
        FF.marketKey, FF.market, FF.marketIssue = nil, nil, label
        return false
    end
    local markets = hasRegion and FF.db.markets or FF.character.markets
    if not markets[key] then markets[key] = M.NewMarket() end
    FF.marketKey, FF.market, FF.marketIssue = label, markets[key], nil
    return true
end

function FF:SetRuleset(ruleset)
    if self:IsScanning() or (self.Buy and self.Buy.active) then self:Print("Finish the scan or purchase review before changing the market."); return end
    if not M.IsRuleset(ruleset) then return end
    if not FF.db then initialize() end
    FF.character.ruleset = ruleset
    if selectMarket() then
        if FF.market.latest then
            local age = math.max(0, math.floor((time() - FF.market.latest.at) / 60))
            self:SetStatus("Saved scan: " .. age .. " min old. Verify prices before buying.")
        else
            self:SetStatus("Market selected. Open an auctioneer and click Full scan.")
        end
    else
        self:SetStatus(FF.marketIssue)
    end
    UI:Refresh(true)
end

function FF:ToggleWindow(fromAH)
    if not self.db then initialize() end
    selectMarket()
    if UI.frame and UI.frame:IsShown() then
        UI.frame:Hide()
        openedFromAH = false
    else
        openedFromAH = fromAH == true
        UI:Show()
    end
end

local function getAuctionFrame()
    return AuctionHouseFrame or AuctionFrame
end

local function stop(message)
    scan = nil
    FF:SetStatus(message)
    UI:UpdateScanButton()
end

local function finish()
    local s = scan
    if not s then return end
    if #s.retry > 0 then
        local missing = #s.retry
        stop("Incomplete scan (" .. missing .. " unresolved rows); history was not changed.")
        FF:Print("Incomplete scan. Existing history was preserved. Try again after the scan cooldown.")
        return
    end
    -- If even one gear listing for an item ID has no verifiable link, it may
    -- be a plain listing. Omit that item ID to avoid inventing a price gap.
    for id in pairs(s.unknownGear) do
        if s.book[id] then
            s.book[id] = nil
            local excluded = s.gearRows[id] or 0
            s.includedRows = s.includedRows - excluded
            s.skippedGear = s.skippedGear + excluded
        end
    end
    if not next(s.book) then
        stop("No supported listings were readable. Existing history was preserved.")
        return
    end
    for _,item in pairs(s.book) do item.observedAt=s.requestTime end
    if not M.Record(FF.market, s.book, time(), "all") then
        stop("Duplicate or older snapshot ignored.")
        return
    end
    FF.db.lastSuccessfulScan = time()
    local message = string.format("Scan #%d: %d checked, %d included, %d unverified gear listings skipped.",
        FF.market.scans, s.num, s.includedRows, s.skippedGear)
    local possible=FF.market.latest.possibleTotal or 0
    if possible>0 then message=message.." Possibly sold: "..possible.." units." end
    stop(message)
    UI:Refresh(true)
    FF:Print(string.format("Scan complete: %d potential flips with current filters.", #(UI.results or M.Find(FF.market, FF.settings, GetMoney()))))
end

local function itemMetadata(s, id)
    s.itemMetadata = s.itemMetadata or {}
    if s.itemMetadata[id] then return s.itemMetadata[id] end
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if type(instant) ~= "function" then return nil end
    local _, _, _, _, icon, classID = instant(id)
    if classID == nil then return nil end
    local meta = { classID = classID, icon = icon, category = M.CategoryForClass(classID) }
    if meta.category and C_Item and C_Item.GetItemNameByID then
        meta.name = C_Item.GetItemNameByID(id)
    end
    s.itemMetadata[id] = meta
    return meta
end

-- Returns false only if the listing data is incomplete. Bid-only listings are irrelevant.
-- Replicate exposes coarse time bands without a persistent auction ID.
-- Use the shorter possible duration for 0/1-based band numbering.
local function minimumTime(index)
    local ah=C_AuctionHouse
    if not ah.GetReplicateItemTimeLeft or not ah.GetTimeLeftBandInfo then return 0 end
    local ok,band=pcall(ah.GetReplicateItemTimeLeft,index)
    if not ok or type(band)~="number" or band<2 or band>4 or band%1~=0 then return 0 end
    local valid,seconds=pcall(ah.GetTimeLeftBandInfo,band-1)
    if valid and type(seconds)=="number" and seconds>0 then return seconds end
    return 0
end

local function addRow(s, index)
    local name, _, count, quality, _, _, _, _, _, buyout,
        _, _, _, owner, ownerFull, status, itemID, complete = C_AuctionHouse.GetReplicateItemInfo(index)
    if type(buyout) ~= "number" then return false end
    if buyout <= 0 then return true end
    if type(itemID) ~= "number" or itemID < 1 then return false end
    local meta = itemMetadata(s, itemID)
    if not meta then return false end
    if not meta.category then return true end
    if type(count) ~= "number" or count < 1 then return false end
    if M.IsEquipment(meta.category) then
        local link
        if type(C_AuctionHouse.GetReplicateItemLink) == "function" then
            local ok, value = pcall(C_AuctionHouse.GetReplicateItemLink, index)
            if ok then link = value end
        end
        local state = M.EquipmentLinkState(link, itemID)
        if state ~= "plain" then
            -- Optional gear metadata is not guaranteed by the full-scan API.
            -- Exclude unverifiable variants rather than discarding good data.
            s.skippedGear = s.skippedGear + 1
            if state == "unknown" then s.unknownGear[itemID] = true end
            return true
        end
    end
    if not M.HasName(name, itemID) then name = meta.name end
    M.Add(s.book, itemID, name, count, buyout, meta.icon, meta.category, quality)
    local item=s.book[itemID]
    local unit=math.ceil(buyout/count)
    if item and not M.IsEquipment(meta.category) and (not item.lowPrice or unit<=item.lowPrice) then
        local untilAt=s.requestTime+minimumTime(index)
        -- Keep only unambiguous sellers at the current cheapest price.
        -- A second stack by that seller makes a partial fill indistinguishable
        -- from cancelling one stack. Unknown sellers cannot be matched.
        if item.lowPrice~=unit then item.lowStacks=nil; item.unknownSeller=nil end
        local seller=ownerFull and ownerFull~="" and ownerFull or owner
        if type(seller)~="string" or seller=="" or seller==UNKNOWN or seller==UNKNOWNOBJECT
            or seller=="Unknown" or seller=="?" or not s.player then
            item.unknownSeller=true
            item.lowStacks=nil
        elseif not item.unknownSeller and seller:match("^[^-]+")~=s.player then
            local stacks=item.lowStacks or {}
            item.lowStacks=stacks
            if stacks[seller]~=nil or complete==false or (status and status~=0)
                or buyout~=unit*count or untilAt<=s.requestTime or count%1~=0 then
                stacks[seller]=false
            else
                stacks[seller]={qty=count,minimum=untilAt-s.requestTime}
            end
        end
        item.lowUntil=item.lowPrice==unit and math.min(item.lowUntil,untilAt) or untilAt
        item.lowPrice=unit
    end
    if M.IsEquipment(meta.category) then s.gearRows[itemID] = (s.gearRows[itemID] or 0) + 1 end
    s.includedRows = s.includedRows + 1
    return true
end

local function processBatch()
    local s = scan
    if not s then return end
    if s.phase == "reading" then
        local last = math.min(s.num - 1, s.cursor + 399)
        for i = s.cursor, last do
            if not addRow(s, i) then s.retry[#s.retry + 1] = i end
        end
        s.cursor = last + 1
        if s.cursor >= s.num then
            if #s.retry == 0 then finish(); return end
            s.phase, s.retryAt, s.pass = "retryWait", GetTime() + 1.5, 1
        end
        if scan then FF:SetStatus("Reading " .. s.cursor .. " / " .. s.num .. " auctions...") end
    elseif s.phase == "retryWait" and GetTime() >= s.retryAt then
        s.pending, s.retry, s.cursor = s.retry, {}, 1
        s.phase = "retry"
    elseif s.phase == "retry" then
        local last = math.min(#s.pending, s.cursor + 399)
        for i = s.cursor, last do
            local index = s.pending[i]
            if not addRow(s, index) then s.retry[#s.retry + 1] = index end
        end
        s.cursor = last + 1
        if s.cursor > #s.pending then
            if #s.retry == 0 or s.pass >= 3 then finish(); return end
            s.pass, s.phase, s.retryAt = s.pass + 1, "retryWait", GetTime() + 1.5
        end
        if scan then FF:SetStatus("Checking uncached rows (pass " .. s.pass .. ")...") end
    end
end

function FF:GetScanCooldown()
    if not self.db then return 0 end
    local now = time()
    return math.max(0, (self.db.lastSuccessfulScan or 0) + 900 - now, lastAttempt + 60 - now)
end

function FF:IsScanning()
    return scan ~= nil
end

function FF:StopScan()
    if scan then stop("Full scan stopped. Previous scan preserved.") end
end

function FF:StartScan(mode)
    if self.Buy and self.Buy.active then
        if self.Buy.active.phase=="native" then self:SetStatus("Close the native buy check before scanning."); self:Print(self.status); return end
        self.Buy:Cancel()
    end
    if self:IsScanning() then self:Print("A scan is already running."); return end
    if not selectMarket() then self:SetStatus(self.marketIssue); UI:Refresh(true); return end
    local auctionFrame = getAuctionFrame()
    if not ahOpen and not (auctionFrame and auctionFrame:IsShown()) then
        self:SetStatus("Open an auctioneer before scanning.")
        self:Print(self.status)
        return
    end
    if not C_AuctionHouse or type(C_AuctionHouse.ReplicateItems) ~= "function"
        or type(C_AuctionHouse.GetNumReplicateItems) ~= "function"
        or type(C_AuctionHouse.GetReplicateItemInfo) ~= "function" then
        self:SetStatus("Full-scan API unavailable in this client.")
        self:Print("Please send the client build using /run print(GetBuildInfo()).")
        return
    end
    local now = time()
    local remaining = self:GetScanCooldown()
    if remaining > 0 then
        self:SetStatus(string.format("Scan cooldown: %dm %ds remaining.", math.floor(remaining / 60), remaining % 60))
        return
    end
    lastAttempt = now
    scan = { phase = "waiting", player = UnitName and UnitName("player"), started = GetTime(), requestTime = now, book = {}, retry = {},
        includedRows = 0, skippedGear = 0, unknownGear = {}, gearRows = {} }
    self:SetStatus("Requesting auction data (full scan)...")
    local ok, err = pcall(C_AuctionHouse.ReplicateItems)
    if not ok then
        stop("Scan request rejected by the client.")
        self:Print(tostring(err))
    end
end

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("AUCTION_HOUSE_SHOW")
frame:RegisterEvent("AUCTION_HOUSE_CLOSED")
frame:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")

frame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if (...) == ADDON then initialize() end
    elseif event == "PLAYER_LOGIN" then
        selectMarket()
        FF:Print("Loaded. Use the Auction House or minimap button, or /fflip.")
    elseif event == "AUCTION_HOUSE_SHOW" then
        ahOpen = true
        selectMarket()
        UI:Refresh(true)
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ahOpen = false
        if UI.restore then UI.restore:Hide(); UI.minimized=nil end
        if scan then stop("Auction house closed. Scan discarded.") end
        if openedFromAH and UI.frame then UI.frame:Hide() end
        openedFromAH = false
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" and scan and scan.phase == "waiting" then
        scan.phase, scan.readyAt = "settling", GetTime() + 0.8
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" and scan and scan.phase == "settling" then
        scan.readyAt = GetTime() + 0.8
    end
end)

frame:SetScript("OnUpdate", function()
    if not scan then return end
    local now = GetTime()
    if now - scan.started > 120 then
        stop("Scan timed out or server throttled the request. History was preserved.")
        FF:Print("No complete scan received. Try after the server's full-scan cooldown (typically 15 minutes).")
        return
    end
    if scan.phase == "settling" and now >= scan.readyAt then
        local n = C_AuctionHouse.GetNumReplicateItems()
        if type(n) ~= "number" or n <= 0 then
            stop("No auction results received; history was not changed.")
            return
        end
        scan.num, scan.cursor, scan.phase = n, 0, "reading"
    end
    local ok, err = pcall(processBatch)
    if not ok then
        stop("Error reading auctions. Existing history was preserved.")
        FF:Print(tostring(err))
    end
end)

SLASH_FOREVERFLIP1 = "/fflip"
SLASH_FOREVERFLIP2 = "/foreverflip"
SlashCmdList.FOREVERFLIP = function(input)
    local command = (input or ""):match("^%s*(.-)%s*$"):lower()
    if command == "debug" and FF.Launchers then FF.Launchers:Debug(); return end
    if command == "mail" and FF.MailTracker then FF.MailTracker:Debug(); return end
    FF:ToggleWindow(false)
end
