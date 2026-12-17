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

-- Place a separate, unprotected button visually inside the visible auction
-- window. Anchoring to the actual frame follows its movement and scale; the
-- launcher does not modify Blizzard's tabs or any Auctionator/OneForAll UI.
function L:RefreshAuction()
    local ah = getAuctionFrame()
    if not ah or not ah:IsVisible() then
        if self.auctionButton then self.auctionButton:Hide() end
        return
    end
    if not self.auctionButton then
        self.auctionButton = CreateFrame("Button", "ForeverFlipAuctionButton", UIParent, "UIPanelButtonTemplate")
    end
    local b = self.auctionButton
    if not self.auctionReady then
        b:SetSize(125, 22)
        b:SetFrameStrata("DIALOG")
        b:SetFrameLevel(100)
        b:SetText("ForeverFlip")
        b:SetScript("OnClick", function() FF:ToggleWindow(true) end)
        addTooltip(b, "ANCHOR_TOP", "Open the auction flip finder.")
        self.auctionReady = true
    end
    if self.anchor ~= ah then
        b:ClearAllPoints()
        -- Bottom bar, between the player's money and other addon buttons.
        b:SetPoint("BOTTOM", ah, "BOTTOM", -45, 5)
        self.anchor = ah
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
    if self.minimapReady or not Minimap or Minimap:GetWidth() < 30 then return end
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
    FF:Print("0.1.2-alpha | AH: " .. describe(getAuctionFrame()))
    FF:Print("AH button: " .. describe(self.auctionButton))
    FF:Print("Minimap button: " .. describe(self.minimapButton))
    FF:Print("Market: " .. (FF.marketKey or FF.marketIssue or "not selected"))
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
