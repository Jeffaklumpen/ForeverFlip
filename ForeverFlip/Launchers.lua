-- Launchers are independent of the market scanner: they must remain usable
-- even before SavedVariables or the selected market are ready.
local _, FF = ...
local L = { errors = {} }
FF.Launchers = L

local function getAuctionFrame()
    if AuctionHouseFrame and AuctionHouseFrame:IsVisible() then return AuctionHouseFrame end
    if AuctionFrame and AuctionFrame:IsVisible() then return AuctionFrame end
    return AuctionHouseFrame or AuctionFrame
end

local function addTooltip(b, anchor, description)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, anchor)
        GameTooltip:SetText("ForeverFlip", 1, 0.82, 0.35)
        GameTooltip:AddLine(description, 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Find the actual Mastercraft button when it is available. The addon may
-- create it after AH_SHOW, so retry occasionally until we can anchor to it.
-- Only inspect button captions in/near the auction window; do not alter
-- any frames owned by other addons.
local function isMastercraftButton(frame)
    local ok, matches = pcall(function()
        if not frame:IsVisible() or not frame:IsObjectType("Button") or not frame.GetText then return false end
        local caption = frame:GetText()
        return type(caption) == "string" and caption:lower() == "mastercraft"
    end)
    return ok and matches
end

local function findMastercraft(ah)
    local seen = 0
    local function search(parent, depth)
        if not parent or not parent.GetChildren or depth < 0 then return end
        local children = { parent:GetChildren() }
        for _, child in ipairs(children) do
            seen = seen + 1
            if seen > 250 then return end
            if isMastercraftButton(child) then return child end
        end
        if depth > 0 then
            for _, child in ipairs(children) do
                if seen > 250 then return end
                local result = search(child, depth - 1)
                if result then return result end
            end
        end
    end
    local found = search(ah, 2)
    if found then return found end
    -- Some addons create the button as a direct UIParent child.
    for _, child in ipairs({ UIParent:GetChildren() }) do
        if isMastercraftButton(child) then return child end
    end
end

-- Convert Mastercraft's bounds into AH-local coordinates. The two buttons can
-- have different effective scales, and anchoring a UIParent child directly to
-- Mastercraft previously put our launcher on top of the tab row.
local function mastercraftPosition(ah, target)
    if not target or not target:IsVisible() then return end
    local as, ts = ah:GetEffectiveScale(), target:GetEffectiveScale()
    local ar, ab = ah:GetRight(), ah:GetBottom()
    local tl, tb, th = target:GetLeft(), target:GetBottom(), target:GetHeight()
    if not as or as <= 0 or not ts or ts <= 0 or not ar or not ab or not tl or not tb or not th then return end
    local x = (tl * ts - ar * as) / as - 5
    local y = (tb * ts - ab * as) / as
    local h = th * ts / as
    -- Do not attach to an element below the window, or outside its bottom bar.
    -- A header fallback is preferable to covering native/Auctionator tabs.
    if y < 1 or y > 45 or h < 12 or h > 34 or x > -5 or x - 118 < -ah:GetWidth() then return end
    return x, y, h
end

-- Parent to the actual AH to inherit its scale; do not modify any other tab.
function L:RefreshAuction()
    local ah = getAuctionFrame()
    if not ah or not ah:IsVisible() then
        if self.auctionButton then self.auctionButton:Hide() end
        self.mastercraft, self.nextAnchorSearch = nil, nil
        self.anchor, self.anchorMastercraft, self.position = nil, nil, nil
        return
    end
    if not self.auctionButton then
        self.auctionButton = CreateFrame("Button", "ForeverFlipAuctionButton", ah, "UIPanelButtonTemplate")
    end
    local b = self.auctionButton
    if not self.auctionReady then
        b:SetSize(118, 22)
        b:SetFrameStrata("DIALOG")
        b:SetFrameLevel(100)
        b:SetText("ForeverFlip")
        b:SetScript("OnClick", function() FF:ToggleWindow(true) end)
        addTooltip(b, "ANCHOR_TOP", "Open the auction flip finder.")
        self.auctionReady = true
    end
    if self.anchor ~= ah then
        self.mastercraft, self.nextAnchorSearch = nil, nil
        b:SetParent(ah)
    end
    local now = GetTime()
    if not self.mastercraft and (not self.nextAnchorSearch or now >= self.nextAnchorSearch) then
        self.mastercraft = findMastercraft(ah)
        self.nextAnchorSearch = now + 3
    end
    local x, y, h = mastercraftPosition(ah, self.mastercraft)
    local adjacent = x and self.mastercraft or nil
    local signature = x and string.format("%.1f:%.1f:%.1f", x, y, h) or "header"
    if self.anchor ~= ah or self.anchorMastercraft ~= adjacent or self.position ~= signature then
        b:ClearAllPoints()
        if adjacent then
            b:SetSize(118, h)
            b:SetPoint("BOTTOMRIGHT", ah, "BOTTOMRIGHT", x, y)
        else
            b:SetSize(118, 22)
            b:SetPoint("TOPRIGHT", ah, "TOPRIGHT", -35, -4)
        end
        self.anchor, self.anchorMastercraft, self.position = ah, adjacent, signature
    end
    if not b:IsShown() then b:Show() end
end

-- Native named Minimap button. OFA Forever's collector discovers actual
-- Minimap children; no broker library or private collector API is required.
-- Drag scripts also let older collectors recognize it as a minimap launcher.
local function setMinimapOffset(b, x, y)
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function dragUpdate(b)
    if b:GetParent() ~= Minimap then return end
    local scale = Minimap:GetEffectiveScale()
    if not scale or scale <= 0 then return end
    local cx, cy = Minimap:GetCenter()
    if not cx or not cy then return end
    local x, y = GetCursorPosition()
    local dx, dy = x / scale - cx, y / scale - cy
    local distance = math.sqrt(dx * dx + dy * dy)
    if distance <= 0 then return end
    local radius = Minimap:GetWidth() / 2 + 3
    dx, dy = dx * radius / distance, dy * radius / distance
    b.ffX, b.ffY = dx, dy
    setMinimapOffset(b, dx, dy)
end

function L:RefreshMinimap()
    if self.minimapReady then
        local b = self.minimapButton
        local parent = b and b:GetParent()
        -- In OFA Forever 6.17 the debug output confirmed our button was
        -- collected but its own shown state was false. Restore only our
        -- button when the real collector bar opens. Do not move the button
        -- or change the collector's settings/visibility.
        if parent and parent:GetName() == "OneForAllMinimapCollectorBar"
            and parent:IsVisible() and not b:IsShown() then
            b:Show()
        end
        return
    end
    if not Minimap or Minimap:GetWidth() < 30 then return end
    if not self.minimapButton then
        self.minimapButton = CreateFrame("Button", "ForeverFlipMinimapButton", Minimap)
    end
    local b = self.minimapButton
    b:SetSize(32, 32)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    b:SetNormalTexture("Interface\\Icons\\INV_Misc_Coin_01")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    -- Short visible label makes the icon identifiable even with a UI skin.
    if not b.ffLabel then
        local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("BOTTOM", 0, 3)
        label:SetText("FF")
        label:SetTextColor(1, 0.9, 0.55)
        label:SetShadowOffset(1, -1)
        b.ffLabel = label
    end
    local db = FF.db and FF.db.minimap
    local radius = Minimap:GetWidth() / 2 + 3
    local x = db and type(db.x) == "number" and db.x or -0.707 * radius
    local y = db and type(db.y) == "number" and db.y or -0.707 * radius
    setMinimapOffset(b, x, y)
    b:RegisterForClicks("LeftButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnClick", function() FF:ToggleWindow(false) end)
    b:SetScript("OnDragStart", function(self)
        -- Once a collector reparents the button, let that collector own it.
        if self:GetParent() ~= Minimap then return end
        self.ffDragging = true
        self:SetScript("OnUpdate", dragUpdate)
    end)
    b:SetScript("OnDragStop", function(self)
        if not self.ffDragging then return end
        self.ffDragging = false
        self:SetScript("OnUpdate", nil)
        if self:GetParent() == Minimap and FF.db and FF.db.minimap and self.ffX and self.ffY then
            FF.db.minimap.x, FF.db.minimap.y = self.ffX, self.ffY
        end
    end)
    addTooltip(b, "ANCHOR_LEFT", "Left-click to open ForeverFlip.")
    b:Show()
    self.minimapReady = true
end

local function safeRefresh(method, name)
    local ok, err = pcall(method, L)
    if not ok then
        if not L.errors[name] then FF:Print(name .. " launcher error; use /fflip debug.") end
        L.errors[name] = tostring(err)
    else
        L.errors[name] = nil
    end
end

local function refresh()
    safeRefresh(L.RefreshAuction, "Auction House")
    safeRefresh(L.RefreshMinimap, "Minimap")
end

local function nameOf(frame)
    if not frame then return "missing" end
    return (frame.GetName and frame:GetName()) or "unnamed"
end

local function describe(frame)
    if not frame then return "missing" end
    return nameOf(frame) .. " shown=" .. tostring(frame:IsShown()) ..
        " visible=" .. tostring(frame:IsVisible()) .. " parent=" .. nameOf(frame:GetParent())
end

function L:Debug()
    refresh()
    FF:Print("0.7.15-alpha | AH: " .. describe(getAuctionFrame()))
    FF:Print("AH button: " .. describe(self.auctionButton))
    FF:Print("Mastercraft anchor: " .. describe(self.anchorMastercraft))
    FF:Print("Minimap button: " .. describe(self.minimapButton))
    FF:Print("Market: " .. (FF.marketKey or FF.marketIssue or "not selected"))
    FF:Print("Last status: "..tostring(FF.status or "-"))
    if FF.Targeted then
        local ok,missing=FF.Targeted:Supported()
        FF:Print("Category search API: "..(ok and "available" or ("missing "..tostring(missing)))..
            " | phase: "..(FF.Targeted.active and FF.Targeted.active.phase or "idle"))
    end
    for name, err in pairs(self.errors) do FF:Print(name .. ": " .. err) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
events:SetScript("OnEvent", refresh)
-- Some UIs and load-on-demand addons finish building after AH_SHOW.
-- A lightweight poll also catches reloads, custom UI layouts and missed events.
local elapsed = 0
events:SetScript("OnUpdate", function(self, dt)
    elapsed = elapsed + dt
    if elapsed < 0.5 then return end
    elapsed = 0
    refresh()
end)
