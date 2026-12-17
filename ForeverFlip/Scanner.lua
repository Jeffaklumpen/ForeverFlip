local ADDON, FF = ...
local M, UI = FF.Market, FF.UI
local frame = CreateFrame("Frame")
local scan
local ahOpen = false
local lastAttempt = 0
local auctionButton, minimapButton
local openedFromAH = false

local defaults = { minROI = 20, minProfit = 1000, maxSpend = 100000,
    maxUnits = 100, feePct = 5 }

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
    db.schema = 2
    if type(ForeverFlipCharacterDB) ~= "table" then ForeverFlipCharacterDB = {} end
    local character = ForeverFlipCharacterDB
    if type(character.markets) ~= "table" then character.markets = {} end
    if not M.IsRuleset(character.ruleset) then character.ruleset = nil end
    if type(db.minimap) ~= "table" then db.minimap = {} end
    if type(db.minimap.minimapPos) ~= "number" then db.minimap.minimapPos = 225 end
    FF.db, FF.settings, FF.character = db, db.settings, character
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
    if scan then self:Print("Finish the scan before changing the market."); return end
    if not M.IsRuleset(ruleset) then return end
    if not FF.db then initialize() end
    FF.character.ruleset = ruleset
    if selectMarket() then
        if FF.market.latest then
            local age = math.max(0, math.floor((time() - FF.market.latest.at) / 60))
            self:SetStatus("Saved scan: " .. age .. " min old. Verify prices before buying.")
        else
            self:SetStatus("Market selected. Open an auctioneer and click Scan Auction House.")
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

local function installAuctionButton()
    local parent = getAuctionFrame()
    if not parent then return false end
    if not auctionButton then
        auctionButton = CreateFrame("Button", "ForeverFlipAuctionButton", parent, "UIPanelButtonTemplate")
        auctionButton:SetSize(112, 22)
        -- Inside the header, just to the left of the standard close button.
        auctionButton:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -34, -4)
        auctionButton:SetText("ForeverFlip")
        auctionButton:SetFrameLevel(parent:GetFrameLevel() + 10)
        auctionButton:SetScript("OnClick", function() FF:ToggleWindow(true) end)
        auctionButton:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("ForeverFlip")
            GameTooltip:AddLine("Open the flip finder", 1, 1, 1)
            GameTooltip:Show()
        end)
        auctionButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    auctionButton:Show()
    return true
end

local icon = "Interface\\Icons\\INV_Misc_Coin_01"
local function minimapTooltip(tooltip)
    tooltip:AddLine("ForeverFlip", 1, 0.82, 0.35)
    tooltip:AddLine("Left-click to open the flip finder.", 1, 1, 1)
end

local function installMinimapButton()
    if minimapButton then return end
    -- Prefer the standard broker/DBIcon integration if it is provided by
    -- OneForAll or another installed addon. No hard dependency is needed.
    if LibStub then
        local brokerLib = LibStub("LibDataBroker-1.1", true)
        local iconLib = LibStub("LibDBIcon-1.0", true)
        if brokerLib and iconLib then
            local ok, err = pcall(function()
                local broker = brokerLib:NewDataObject("ForeverFlip", {
                    type = "launcher",
                    text = "ForeverFlip",
                    label = "ForeverFlip",
                    icon = icon,
                    OnClick = function(_, mouseButton)
                        if mouseButton == "LeftButton" then FF:ToggleWindow(false) end
                    end,
                    OnTooltipShow = minimapTooltip,
                })
                iconLib:Register("ForeverFlip", broker, FF.db.minimap)
                minimapButton = true
            end)
            if ok then return end
            FF:Print("Broker icon unavailable; using the standard minimap fallback.")
        end
    end
    if not Minimap then return end
    -- A named, regular Minimap child with a normal texture allows button
    -- collectors to recognize it even if the broker libraries are absent.
    local b = CreateFrame("Button", "ForeverFlipMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    b:SetNormalTexture(icon)
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    b:SetPoint("CENTER", Minimap, "CENTER", -58, -58)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function() FF:ToggleWindow(false) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        minimapTooltip(GameTooltip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Show()
    minimapButton = b
end

local function stop(message)
    scan = nil
    FF:SetStatus(message)
    if UI.scanButton then UI.scanButton:Enable() end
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
    if s.tradeRows == 0 then
        stop("No trade goods were readable. Existing history was preserved.")
        return
    end
    if not M.Record(FF.market, s.book, time()) then
        stop("Duplicate or older snapshot ignored.")
        return
    end
    FF.db.lastSuccessfulScan = time()
    local message = string.format("Scan #%d: %d listings, %d trade goods listings. Prices are a snapshot.",
        FF.market.scans, s.num, s.tradeRows)
    stop(message)
    UI:Refresh(true)
    FF:Print(string.format("Scan complete: %d potential flips with current filters.", #(UI.results or M.Find(FF.market, FF.settings, GetMoney()))))
end

local function itemClass(id)
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if type(instant) ~= "function" then return nil end
    local _, _, _, _, _, classID = instant(id)
    return classID
end

-- Returns false only if the listing data is incomplete. Bid-only listings are irrelevant.
local function addRow(s, index)
    local name, _, count, _, _, _, _, _, _, buyout,
        _, _, _, _, _, _, itemID = C_AuctionHouse.GetReplicateItemInfo(index)
    if type(buyout) ~= "number" then return false end
    if buyout <= 0 then return true end
    if type(itemID) ~= "number" or itemID < 1 then return false end
    local classID = itemClass(itemID)
    if classID == nil then return false end
    local tradeGoods = Enum and Enum.ItemClass and Enum.ItemClass.Tradegoods or 7
    if classID ~= tradeGoods then return true end
    if type(count) ~= "number" or count < 1 then return false end
    if not name and C_Item and C_Item.GetItemNameByID then name = C_Item.GetItemNameByID(itemID) end
    M.Add(s.book, itemID, name, count, buyout)
    s.tradeRows = s.tradeRows + 1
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

function FF:StartScan()
    if scan then self:Print("A scan is already running."); return end
    if not selectMarket() then self:SetStatus(self.marketIssue); UI:Refresh(true); return end
    local auctionFrame = getAuctionFrame()
    if not ahOpen and not (auctionFrame and auctionFrame:IsShown()) then
        self:SetStatus("Open an auctioneer before scanning.")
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
    local remaining = math.max((self.db.lastSuccessfulScan or 0) + 900 - now, lastAttempt + 60 - now)
    if remaining > 0 then
        self:SetStatus(string.format("Scan cooldown: %dm %ds remaining.", math.floor(remaining / 60), remaining % 60))
        return
    end
    lastAttempt = now
    scan = { phase = "waiting", started = GetTime(), book = {}, retry = {}, tradeRows = 0 }
    UI.scanButton:Disable()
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
        local loaded = ...
        if loaded == ADDON then
            initialize()
            -- Register early for button collectors, then try at login if needed.
            installMinimapButton()
        elseif loaded == "Blizzard_AuctionHouseUI" and ahOpen then
            installAuctionButton()
        end
    elseif event == "PLAYER_LOGIN" then
        selectMarket()
        installMinimapButton()
        FF:Print("Loaded. Use the Auction House or minimap button, or /fflip.")
    elseif event == "AUCTION_HOUSE_SHOW" then
        ahOpen = true
        if not installAuctionButton() and C_Timer and C_Timer.After then
            C_Timer.After(0.1, function()
                if ahOpen then installAuctionButton() end
            end)
            C_Timer.After(0.5, function()
                if ahOpen then installAuctionButton() end
            end)
        end
        selectMarket()
        UI:Refresh(true)
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ahOpen = false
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
SlashCmdList.FOREVERFLIP = function() FF:ToggleWindow(false) end
