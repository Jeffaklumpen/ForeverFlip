local _, FF = ...
local M = FF.Market
local UI = {}
FF.UI = UI

local function money(copper)
    if copper == nil then return "-" end
    copper = math.floor(copper)
    local g = math.floor(copper / 10000)
    local s = math.floor(copper / 100) % 100
    local c = copper % 100
    if g > 0 then return string.format("%dg %02ds %02dc", g, s, c) end
    if s > 0 then return string.format("%ds %02dc", s, c) end
    return c .. "c"
end

local function text(parent, value, x, y, width, font)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if width then label:SetWidth(width) end
    label:SetJustifyH("LEFT")
    label:SetText(value)
    return label
end

local function button(parent, label, x, y, width, func)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetPoint("TOPLEFT", x, y)
    b:SetText(label)
    b:SetScript("OnClick", func)
    return b
end

local function edit(parent, label, x, y, value)
    text(parent, label, x, y + 13, 135)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(85, 24)
    e:SetPoint("TOPLEFT", x + 5, y - 3)
    e:SetAutoFocus(false)
    e:SetMaxLetters(10)
    e:SetText(tostring(value))
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus(); UI:Apply() end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return e
end

function UI:Build()
    if self.frame then return end
    local f = CreateFrame("Frame", "ForeverFlipWindow", UIParent, "BackdropTemplate")
    self.frame = f
    f:SetSize(1000, 545)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    -- The AH launcher is also DIALOG, level 100. Keep our complete window above it.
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
    local title = text(f, "ForeverFlip", 20, -17, 200, "GameFontNormalLarge")
    title:SetTextColor(0.98, 0.77, 0.35)
    self.marketName = text(f, "", 205, -23, 345)
    self.marketName:SetWordWrap(false)
    text(f, "Ruleset:", 560, -23, 64)
    self.rulesetButtons = {}
    for i, ruleset in ipairs(M.RULESETS) do
        local selected = ruleset
        self.rulesetButtons[selected] = button(f, selected, 625 + (i - 1) * 92, -15, 85,
            function() FF:SetRuleset(selected) end)
    end
    self.scanButton = button(f, "Scan Auction House", 20, -48, 180, function() FF:StartScan() end)
    self.status = text(f, "", 215, -55, 755)
    self.status:SetWordWrap(false)

    local s = FF.settings
    self.roi = edit(f, "Min. ROI (%)", 20, -97, s.minROI)
    self.profit = edit(f, "Min. net (silver)", 155, -97, s.minProfit / 100)
    self.budget = edit(f, "Max. spend (gold)", 290, -97, s.maxSpend / 10000)
    self.units = edit(f, "Max. units", 425, -97, s.maxUnits)
    self.fee = edit(f, "AH fee (%)", 560, -97, s.feePct)
    button(f, "Apply filters", 700, -100, 120, function() UI:Apply() end)
    button(f, "Refresh", 835, -100, 120, function() UI:Refresh(true) end)

    local labels = { {"Item", 20, 214}, {"Qty", 237, 43}, {"Buy / unit", 285, 97},
        {"Sell / unit", 386, 107}, {"Net profit", 494, 109}, {"ROI", 604, 66},
        {"Removed/h", 672, 90}, {"Removed/d", 764, 93}, {"History", 861, 118} }
    for _, col in ipairs(labels) do
        local l = text(f, col[1], col[2], -145, col[3], "GameFontNormal")
        l:SetTextColor(0.9, 0.81, 0.63)
    end
    self.rows = {}
    for i = 1, 13 do
        local row = CreateFrame("Button", nil, f)
        row:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -167 - (i - 1) * 23)
        row:SetSize(976, 23)
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        if i % 2 == 0 then bg:SetColorTexture(1, 1, 1, 0.045)
        else bg:SetColorTexture(1, 1, 1, 0.015) end
        local hi = row:CreateTexture(nil, "HIGHLIGHT")
        hi:SetAllPoints()
        hi:SetColorTexture(0.88, 0.67, 0.30, 0.16)
        row.cells = {}
        for j, col in ipairs(labels) do
            local t = text(row, "", col[2] - 12, -5, col[3] - 4)
            t:SetWordWrap(false)
            row.cells[j] = t
        end
        row:SetScript("OnEnter", function(self)
            local r = self.result
            if not r then return end
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:SetText(r.name, 1, 0.82, 0.35)
            GameTooltip:AddLine("Buy all " .. r.units .. " cheapest units: " .. money(r.cost), 1, 1, 1)
            GameTooltip:AddLine("Next listed price: " .. money(r.nextPrice) .. " / unit", 1, 1, 1)
            GameTooltip:AddLine("Suggested resale: " .. money(r.sell) .. " / unit", 1, 1, 1)
            GameTooltip:AddLine("Total visible supply: " .. r.supply, 1, 1, 1)
            if r.ref then GameTooltip:AddLine("Historical median low: " .. money(r.ref), 1, 1, 1) end
            GameTooltip:AddLine("Previous snapshots: " .. r.samples, 1, 1, 1)
            if r.hourly then
                GameTooltip:AddLine(string.format("Observed over %.1f hours (%d intervals)", r.seconds / 3600, r.intervals), 1, 1, 1)
            end
            GameTooltip:AddLine("Removed = listing reduction, not confirmed sales.", 1, 0.7, 0.3)
            GameTooltip:AddLine("Profit excludes deposits and assumes all units sell.", 1, 0.7, 0.3)
            GameTooltip:AddLine("Click to print the item and purchase plan to chat.", 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:SetScript("OnClick", function(self)
            local r = self.result
            if not r then return end
            FF:Print(r.name .. ": buy " .. r.units .. " at " .. money(r.buy) ..
                "/unit; target " .. money(r.sell) .. "/unit; estimated net " .. money(r.net) .. ". Search manually in AH.")
        end)
        self.rows[i] = row
    end
    self.empty = text(f, "", 20, -215, 958, "GameFontHighlight")
    self.empty:SetJustifyH("CENTER")
    self.pageLabel = text(f, "", 760, -475, 120)
    button(f, "Prev", 690, -469, 65, function() UI.page = math.max(1, (UI.page or 1) - 1); UI:Render() end)
    button(f, "Next", 873, -469, 65, function()
        UI.page = math.min(UI.pages or 1, (UI.page or 1) + 1); UI:Render()
    end)
    text(f, "Activity = removed listings, not confirmed sales. Profit excludes deposits. No automatic purchases.", 20, -505, 960)
    text(f, "0.1.3-alpha  |  Trade goods only  |  Use the auction house to verify live prices.", 20, -524, 900)
    self.page = 1
    f:Hide()
end

local function numeric(field, lo, hi)
    local n = tonumber(field:GetText())
    if not n or n ~= n then return nil end
    return math.max(lo, math.min(hi, n))
end

function UI:Apply()
    local roi = numeric(self.roi, 0, 10000)
    local profit = numeric(self.profit, 0, 1000000)
    local budget = numeric(self.budget, 0, 1000000)
    local units = numeric(self.units, 1, 100000)
    local fee = numeric(self.fee, 0, 100)
    if not roi or not profit or not budget or not units or not fee then
        FF:Print("Enter valid numeric filter values.")
        return
    end
    local s = FF.settings
    s.minROI, s.minProfit, s.maxSpend, s.maxUnits, s.feePct =
        roi, math.floor(profit * 100 + 0.5), math.floor(budget * 10000 + 0.5), math.floor(units), fee
    self.roi:SetText(tostring(s.minROI))
    self.profit:SetText(tostring(s.minProfit / 100))
    self.budget:SetText(tostring(s.maxSpend / 10000))
    self.units:SetText(tostring(s.maxUnits))
    self.fee:SetText(tostring(s.feePct))
    self:Refresh(true)
end

function UI:SetStatus(message)
    if self.status then self.status:SetText(message or "") end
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
            local vals = { r.name, tostring(r.units), money(r.buy), money(r.sell), money(r.net),
                string.format("%.0f%%", r.roi), r.hourly and string.format("%.1f", r.hourly) or "-",
                r.daily and string.format("%.0f", r.daily) or "-", r.samples >= 3 and (r.samples .. " scans") or "Unverified" }
            for j, value in ipairs(vals) do row.cells[j]:SetText(value) end
            row.cells[5]:SetTextColor(0.47, 0.9, 0.64)
            row.cells[9]:SetTextColor(r.samples >= 3 and 0.5 or 1, r.samples >= 3 and 0.85 or 0.72, 0.4)
            row:Show()
        else
            row:Hide()
        end
    end
    if #results == 0 then
        self.empty:SetText(FF.marketIssue or (FF.market and FF.market.latest and
            "No flips meet your current filters and available gold." or "Open the auction house, then run your first scan."))
        self.empty:Show()
    else self.empty:Hide() end
end

function UI:Show()
    self:Build()
    self:Refresh(true)
    self.frame:SetFrameLevel(150)
    self.frame:Show()
    if FF.marketIssue then self:SetStatus(FF.marketIssue)
    elseif FF.status then self:SetStatus(FF.status)
    elseif FF.market and FF.market.latest then
        local age = math.max(0, math.floor((time() - FF.market.latest.at) / 60))
        self:SetStatus("Saved scan: " .. age .. " min old. Verify prices before buying.")
    else self:SetStatus("Ready to scan.") end
end
