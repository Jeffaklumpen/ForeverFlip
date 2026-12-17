local _, FF = ...
local M = FF.Market
local UI = { requested = {} }
FF.UI = UI

local function money(copper)
    if copper == nil then return "-" end
    return M.MoneyInput(copper)
end

local function text(parent, value, x, y, width, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if width then label:SetWidth(width) end
    label:SetJustifyH("LEFT")
    label:SetText(value)
    return label
end

local function button(parent, label, x, y, width, func)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 25)
    b:SetPoint("TOPLEFT", x, y)
    b:SetText(label)
    b:SetScript("OnClick", func)
    return b
end

local function tooltip(frame, heading, lines)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(heading, 1, 0.82, 0.35)
        for _, line in ipairs(lines) do GameTooltip:AddLine(line, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function edit(parent, label, x, y, value, help)
    text(parent, label, x, y + 15, 170, "GameFontNormal")
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(135, 27)
    e:SetPoint("TOPLEFT", x + 5, y - 3)
    e:SetAutoFocus(false)
    e:SetMaxLetters(24)
    e:SetText(tostring(value))
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus(); UI:Apply() end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    tooltip(e, label, help)
    return e
end

local function usableIcon(icon)
    return (type(icon) == "number" and icon > 0) or (type(icon) == "string" and icon ~= "")
end

-- ReplicateItems may return a blank item name. Use the actual item ID to
-- resolve client item data and texture, including for previously saved scans.
function UI:ResolveItem(r, request)
    local name, icon = r.name, r.icon
    if not M.HasName(name, r.id) and C_Item and C_Item.GetItemNameByID then
        local ok, value = pcall(C_Item.GetItemNameByID, r.id)
        if ok and M.HasName(value, r.id) then name = value end
    end
    if not M.HasName(name, r.id) then
        local getter = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if getter then
            local ok, value = pcall(getter, r.id)
            if ok and M.HasName(value, r.id) then name = value end
        end
    end
    if not usableIcon(icon) then
        local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
        if instant then
            local ok, _, _, _, _, value = pcall(instant, r.id)
            if ok and usableIcon(value) then icon = value end
        end
    end
    local ready = M.HasName(name, r.id)
    if ready then r.name = name end
    if usableIcon(icon) then r.icon = icon end
    if (not ready or not usableIcon(icon)) and request
        and C_Item and C_Item.RequestLoadItemDataByID then
        local now = GetTime()
        if not self.requested[r.id] or now - self.requested[r.id] > 30 then
            self.requested[r.id] = now
            pcall(C_Item.RequestLoadItemDataByID, r.id)
        end
    end
    return M.DisplayName(name, r.id), usableIcon(icon) and icon or "Interface\\Icons\\INV_Misc_QuestionMark", ready
end

function UI:UpdateRowItem(row, request)
    local r = row.result
    if not r then return end
    local name, icon, ready = self:ResolveItem(r, request)
    row.itemName:SetText(name)
    row.icon:SetTexture(icon)
    if not ready then
        row.detail:SetText("Item data loading")
        row.detail:SetTextColor(0.9, 0.75, 0.48)
    elseif r.historyBased then
        row.detail:SetText("Price history: " .. r.samples .. " scans")
        row.detail:SetTextColor(0.56, 0.83, 0.65)
    else
        row.detail:SetText("Early estimate - limited history")
        row.detail:SetTextColor(0.95, 0.77, 0.46)
    end
end

local function showRowTooltip(row)
    local r = row.result
    if not r then return end
    local name = UI:ResolveItem(r, true)
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    GameTooltip:SetText(name, 1, 0.82, 0.35)
    GameTooltip:AddLine("Buy " .. r.units .. " units for " .. money(r.cost) .. " total", 1, 1, 1)
    GameTooltip:AddLine("Buy each: " .. money(r.buy) .. "  |  Suggested sell each: " .. money(r.sell), 1, 1, 1)
    GameTooltip:AddLine("Estimated total profit: " .. money(r.net) .. string.format(" (%.1f%% return)", r.roi), 0.47, 0.9, 0.64)
    GameTooltip:AddLine("Next listed price: " .. money(r.nextPrice) .. " (" .. (r.support or 0) .. " units)", 1, 1, 1)
    GameTooltip:AddLine("Total visible supply: " .. r.supply, 1, 1, 1)
    if r.ref then GameTooltip:AddLine("Historical median low: " .. money(r.ref), 1, 1, 1) end
    GameTooltip:AddLine("Previous price scans: " .. r.samples, 1, 1, 1)
    if r.hourly then
        GameTooltip:AddLine(string.format("AH activity: %.1f/h, %.1f/day over %.1f observed hours", r.hourly, r.daily, r.seconds / 3600), 1, 1, 1)
    else
        GameTooltip:AddLine("AH activity needs at least two observed intervals (30 minutes total).", 0.9, 0.75, 0.48, true)
    end
    GameTooltip:AddLine("Activity counts listing reductions, not confirmed sales. Expired and cancelled auctions also count.", 0.9, 0.75, 0.48, true)
    GameTooltip:AddLine("Profit includes the 5% faction AH fee, but not lost deposits. Verify the current price before buying.", 0.9, 0.75, 0.48, true)
    GameTooltip:AddLine("Click to print the purchase plan to chat.", 0.8, 0.8, 0.8)
    GameTooltip:Show()
end

function UI:Build()
    if self.frame then return end
    local f = CreateFrame("Frame", "ForeverFlipWindow", UIParent, "BackdropTemplate")
    self.frame = f
    f:SetSize(1000, 555)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(150)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(0.055, 0.075, 0.095, 0.98)
    f:SetBackdropBorderColor(0.31, 0.36, 0.40, 1)
    if UISpecialFrames then table.insert(UISpecialFrames, "ForeverFlipWindow") end
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)
    local title = text(f, "ForeverFlip", 20, -14, 176, "GameFontNormalLarge")
    title:SetTextColor(0.98, 0.77, 0.35)
    self.marketName = text(f, "", 205, -20, 570, "GameFontHighlightSmall")
    self.marketName:SetWordWrap(false)
    button(f, "Settings", 855, -12, 100, function()
        if UI.settingsPanel:IsShown() then UI.settingsPanel:Hide()
        else UI.settingsPanel:SetFrameLevel(f:GetFrameLevel() + 25); UI.settingsPanel:Show() end
    end)
    local settingsPanel = CreateFrame("Frame", nil, f, "BackdropTemplate")
    self.settingsPanel = settingsPanel
    settingsPanel:SetSize(328, 128)
    settingsPanel:SetPoint("TOPRIGHT", f, "TOPRIGHT", -35, -42)
    settingsPanel:SetFrameLevel(f:GetFrameLevel() + 25)
    settingsPanel:EnableMouse(true)
    settingsPanel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    settingsPanel:SetBackdropColor(0.075, 0.095, 0.12, 1)
    settingsPanel:SetBackdropBorderColor(0.48, 0.42, 0.30, 1)
    text(settingsPanel, "Settings", 14, -10, 290, "GameFontNormalLarge")
    text(settingsPanel, "Market ruleset", 14, -35, 290, "GameFontHighlight")
    self.rulesetButtons = {}
    for i, ruleset in ipairs(M.RULESETS) do
        local selected = ruleset
        self.rulesetButtons[selected] = button(settingsPanel, selected, 14 + (i - 1) * 102, -55, 96,
            function()
                FF:SetRuleset(selected)
                if FF.market and not FF.marketIssue then settingsPanel:Hide() end
            end)
    end
    text(settingsPanel, "Saved separately for each character.", 14, -95, 290, "GameFontHighlightSmall")
    settingsPanel:Hide()

    self.scanButton = button(f, "Scan Auction House", 20, -45, 205, function()
        if UI:Apply() then FF:StartScan() end
    end)
    tooltip(self.scanButton, "Full Auction House scan", {
        "Full scans have a server cooldown of about 15 minutes.",
        "You can apply filters to your last scan at any time."
    })
    self.status = text(f, "", 238, -53, 740, "GameFontHighlightSmall")
    self.status:SetWordWrap(false)

    local s = FF.settings
    self.budget = edit(f, "Max spend / flip (g/s)", 20, -94, M.MoneyInput(s.maxSpend),
        { "Maximum total purchase cost for one flip.", "Examples: 2g, 50s, 1g 25s. A bare number means gold." })
    self.profit = edit(f, "Min profit (g/s)", 200, -94, M.MoneyInput(s.minProfit),
        { "Minimum estimated total net profit for the whole purchase.", "Examples: 50s, 2g, 1g 25s. A bare number means silver." })
    self.roi = edit(f, "Min return (%)", 380, -94, s.minROI,
        { "Estimated net profit divided by total purchase cost.", "For example, 25% means a 1g purchase should earn at least 25s." })
    button(f, "Apply filters", 560, -98, 140, function() UI:Apply() end)
    text(f, "Budget limits the whole purchase.", 718, -105, 260, "GameFontHighlightSmall")

    local labels = { {"Item", 20, 250}, {"Qty", 278, 58}, {"Total cost", 338, 133},
        {"Sell each", 475, 121}, {"Est. profit", 600, 132}, {"Return", 735, 75}, {"AH activity/day", 825, 150} }
    for _, col in ipairs(labels) do
        local l = text(f, col[1], col[2], -140, col[3], "GameFontNormal")
        l:SetTextColor(0.95, 0.83, 0.61)
    end
    self.rows = {}
    for i = 1, 9 do
        local row = CreateFrame("Button", nil, f)
        row:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -161 - (i - 1) * 36)
        row:SetSize(976, 35)
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        if i % 2 == 0 then bg:SetColorTexture(1, 1, 1, 0.045)
        else bg:SetColorTexture(1, 1, 1, 0.017) end
        local hi = row:CreateTexture(nil, "HIGHLIGHT")
        hi:SetAllPoints()
        hi:SetColorTexture(0.88, 0.67, 0.30, 0.14)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(29, 29)
        row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -3)
        row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        row.itemName = text(row, "", 46, -3, 218, "GameFontHighlight")
        row.itemName:SetWordWrap(false)
        row.detail = text(row, "", 46, -19, 218, "GameFontHighlightSmall")
        row.detail:SetWordWrap(false)
        row.cells = {}
        for j = 2, #labels do
            local col = labels[j]
            local t = text(row, "", col[2] - 12, -4, col[3] - 4, "GameFontHighlight")
            t:SetWordWrap(false)
            row.cells[j] = t
        end
        row.costEach = text(row, "", 338 - 12, -19, 129, "GameFontHighlightSmall")
        row.costEach:SetTextColor(0.7, 0.75, 0.78)
        row.activityHour = text(row, "", 825 - 12, -19, 146, "GameFontHighlightSmall")
        row.activityHour:SetTextColor(0.7, 0.75, 0.78)
        row.cells[5]:SetTextColor(0.47, 0.9, 0.64)
        row.cells[6]:SetTextColor(0.47, 0.9, 0.64)
        row:SetScript("OnEnter", showRowTooltip)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:SetScript("OnClick", function(self)
            local r = self.result
            if not r then return end
            local name = UI:ResolveItem(r, true)
            FF:Print(name .. ": buy " .. r.units .. " for " .. money(r.cost) .. " total (" ..
                money(r.buy) .. " each); sell each at " .. money(r.sell) .. "; estimated profit " .. money(r.net) .. ". Verify live prices.")
        end)
        self.rows[i] = row
    end
    self.empty = text(f, "", 20, -216, 958, "GameFontHighlight")
    self.empty:SetJustifyH("CENTER")
    self.pageLabel = text(f, "", 772, -499, 115, "GameFontHighlightSmall")
    button(f, "Prev", 702, -492, 65, function() UI.page = math.max(1, (UI.page or 1) - 1); UI:Render() end)
    button(f, "Next", 888, -492, 65, function()
        UI.page = math.min(UI.pages or 1, (UI.page or 1) + 1); UI:Render()
    end)
    text(f, "Profit includes 5% faction AH fee (lost deposits excluded). Activity measures listing reductions, not confirmed sales.", 20, -526, 960, "GameFontHighlightSmall")
    text(f, "0.2.0-alpha  |  Trade goods only  |  Click an item for its purchase plan. Verify live prices.", 20, -543, 960, "GameFontHighlightSmall")
    self.page = 1
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= 1 then elapsed = 0; UI:UpdateScanButton() end
    end)
    f:Hide()
end

function UI:Apply()
    local budget = M.ParseMoney(self.budget:GetText(), "g")
    local profit = M.ParseMoney(self.profit:GetText(), "s")
    local roi = tonumber((self.roi:GetText():gsub(",", ".")))
    if not budget or not profit or not roi or roi < 0 or roi > 10000 or roi ~= roi then
        FF:Print("Enter amounts like 1g 25s, 50s or 2g. Return must be a non-negative percentage.")
        return false
    end
    local s = FF.settings
    s.minROI, s.minProfit, s.maxSpend = roi, profit, budget
    self.roi:SetText(tostring(s.minROI))
    self.profit:SetText(M.MoneyInput(s.minProfit))
    self.budget:SetText(M.MoneyInput(s.maxSpend))
    self.roi:ClearFocus()
    self.profit:ClearFocus()
    self.budget:ClearFocus()
    self:Refresh(true)
    return true
end

function UI:UpdateScanButton()
    if not self.scanButton then return end
    if FF.IsScanning and FF:IsScanning() then
        self.scanButton:SetText("Scanning...")
        self.scanButton:Disable()
        return
    end
    local remaining = FF.GetScanCooldown and FF:GetScanCooldown() or 0
    if remaining > 0 then
        self.scanButton:SetText(string.format("Scan in %d:%02d", math.floor(remaining / 60), remaining % 60))
        self.scanButton:Disable()
    else
        self.scanButton:SetText("Scan Auction House")
        self.scanButton:Enable()
    end
end

function UI:SetStatus(message)
    if self.status then self.status:SetText(message or "") end
    self:UpdateScanButton()
end

function UI:Refresh(reset)
    if not self.frame then return end
    self.marketName:SetText(FF.marketKey or "Select your market once")
    for ruleset, b in pairs(self.rulesetButtons) do
        if FF.character and FF.character.ruleset == ruleset then b:Disable()
        else b:Enable() end
    end
    self.results = M.Find(FF.market, FF.settings, GetMoney())
    if reset then self.page = 1 end
    self:Render()
    self:UpdateScanButton()
end

local function activityText(rate)
    if rate == nil then return "Learning" end
    if rate > 0 and rate < 1 then return "<1" end
    return string.format("%.0f", rate)
end

function UI:Render()
    local results = self.results or {}
    self.pages = math.max(1, math.ceil(#results / #self.rows))
    self.page = math.max(1, math.min(self.page or 1, self.pages))
    self.pageLabel:SetText(string.format("%d/%d  |  %d flips", self.page, self.pages, #results))
    local first = (self.page - 1) * #self.rows
    for i, row in ipairs(self.rows) do
        local r = results[first + i]
        row.result = r
        if r then
            self:UpdateRowItem(row, true)
            row.cells[2]:SetText(tostring(r.units))
            row.cells[3]:SetText(money(r.cost))
            row.costEach:SetText(money(r.buy) .. " each")
            row.cells[4]:SetText(money(r.sell))
            row.cells[5]:SetText("+" .. money(r.net))
            row.cells[6]:SetText(string.format("%.0f%%", r.roi))
            row.cells[7]:SetText(activityText(r.daily))
            row.activityHour:SetText(r.hourly and string.format("%.1f / hour", r.hourly) or "No volume yet")
            row:Show()
        else
            row:Hide()
        end
    end
    if #results == 0 then
        self.empty:SetText(FF.marketIssue or (FF.market and FF.market.latest and
            "No flips meet your budget, profit and return filters." or "Open the auction house, then run your first scan."))
        self.empty:Show()
    else self.empty:Hide() end
end

function UI:Show()
    self:Build()
    self:Refresh(true)
    self.frame:SetFrameLevel(150)
    self.frame:Show()
    if FF.character and not M.IsRuleset(FF.character.ruleset) then
        self.settingsPanel:Show()
    else
        self.settingsPanel:Hide()
    end
    if FF.marketIssue then self:SetStatus(FF.marketIssue)
    elseif FF.status then self:SetStatus(FF.status)
    elseif FF.market and FF.market.latest then
        local age = math.max(0, math.floor((time() - FF.market.latest.at) / 60))
        self:SetStatus("Saved scan: " .. age .. " min old. Verify prices before buying.")
    else self:SetStatus("Ready to scan.") end
end

local itemEvents = CreateFrame("Frame")
itemEvents:RegisterEvent("ITEM_DATA_LOAD_RESULT")
itemEvents:SetScript("OnEvent", function(_, event, id, success)
    if not UI.rows or not success then return end
    for _, row in ipairs(UI.rows) do
        if row.result and row.result.id == id then UI:UpdateRowItem(row, false) end
    end
end)
