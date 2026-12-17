local _, FF = ...
local M = FF.Market
local UI = { requested = {} }
FF.UI = UI

-- Original merchant theme, using a generated TGA header and native item icons.
local C = {
    root = {0.037, 0.051, 0.045, 1},
    surface = {0.075, 0.105, 0.090, 1},
    field = {0.052, 0.075, 0.062, 1},
    line = {0.25, 0.30, 0.22, 1},
    row = {0.061, 0.084, 0.071, 1},
    rowAlt = {0.085, 0.111, 0.093, 1},
    hover = {0.39, 0.31, 0.15, 0.45},
    gold = {0.82, 0.65, 0.32, 1},
    goldBright = {1, 0.86, 0.56, 1},
    muted = {0.69, 0.76, 0.69, 1},
    text = {0.94, 0.95, 0.89, 1},
    green = {0.53, 0.95, 0.65, 1},
    ink = {0.10, 0.09, 0.05, 1},
    disabled = {0.12, 0.15, 0.13, 1},
}
local unpack = unpack or table.unpack
local WHITE = "Interface\\Buttons\\WHITE8X8"
local function money(copper)
    if copper == nil then return "-" end
    return M.MoneyInput(copper)
end

local function surface(frame, fill, border)
    frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    frame:SetBackdropColor(unpack(fill))
    frame:SetBackdropBorderColor(unpack(border or C.line))
end

local function panel(parent, x, y, w, h, fill, border)
    local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    p:SetSize(w, h)
    p:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    surface(p, fill or C.surface, border)
    return p
end

local function text(parent, value, x, y, width, size, color, justify, titleFont)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if width then label:SetWidth(width) end
    label:SetJustifyH(justify or "LEFT")
    label:SetWordWrap(false)
    -- Use built-in font files. Keep the template font if a client doesn't
    -- provide the preferred font or if it can't render a localized glyph.
    if label.SetFont then
        local face = titleFont and (STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF") or "Fonts\\ARIALN.TTF"
        pcall(label.SetFont, label, face, size or 14, "")
    end
    label:SetTextColor(unpack(color or C.text))
    label:SetText(value or "")
    return label
end

local function refreshButton(b)
    local enabled = b:IsEnabled()
    local fill, border, fg = C.field, C.line, C.text
    if not enabled then
        fill, border, fg = C.disabled, C.line, C.muted
        if b.ffSelected then border, fg = C.gold, C.goldBright end
    elseif b.ffPrimary then
        fill, border, fg = b.ffHover and C.goldBright or C.gold, C.gold, C.ink
    elseif b.ffHover then
        fill, border, fg = C.surface, C.gold, C.goldBright
    elseif b.ffSelected then
        fill, border, fg = C.surface, C.gold, C.goldBright
    end
    b:SetBackdropColor(unpack(fill))
    b:SetBackdropBorderColor(unpack(border))
    b.ffLabel:SetTextColor(unpack(fg))
end

local function button(parent, label, x, y, width, height, func, primary)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width, height)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    surface(b, C.field)
    b.ffPrimary = primary
    b.ffLabel = text(b, label, 0, 0, width - 8, 14, C.text, "CENTER")
    b.ffLabel:ClearAllPoints()
    b.ffLabel:SetPoint("CENTER", b, "CENTER", 0, 0)
    -- Text belongs to our own button, not to an inherited Blizzard template.
    function b:SetText(value) self.ffLabel:SetText(value) end
    function b:GetText() return self.ffLabel:GetText() end
    b:SetScript("OnClick", func)
    b:SetScript("OnEnter", function(self) self.ffHover = true; refreshButton(self) end)
    b:SetScript("OnLeave", function(self) self.ffHover = false; refreshButton(self) end)
    b:SetScript("OnEnable", refreshButton)
    b:SetScript("OnDisable", refreshButton)
    refreshButton(b)
    return b
end

local function tooltip(frame, heading, lines)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(heading, 1, 0.82, 0.35)
        for _, line in ipairs(lines) do GameTooltip:AddLine(line, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function edit(parent, label, x, y, width, value, help)
    text(parent, label, x, y + 18, width + 10, 12, C.muted)
    local box = panel(parent, x, y, width, 34, C.field)
    local e = CreateFrame("EditBox", nil, box)
    e:SetAllPoints(box)
    e:SetFontObject(GameFontHighlight)
    if e.SetFont then pcall(e.SetFont, e, "Fonts\\ARIALN.TTF", 16, "") end
    e:SetTextColor(unpack(C.text))
    e:SetTextInsets(10, 8, 0, 0)
    e:SetAutoFocus(false)
    e:SetMaxLetters(24)
    e:SetText(tostring(value))
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus(); UI:Apply() end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEditFocusGained", function() box:SetBackdropBorderColor(unpack(C.gold)) end)
    e:SetScript("OnEditFocusLost", function() box:SetBackdropBorderColor(unpack(C.line)) end)
    tooltip(e, label, help)
    return e
end

local function metric(parent, x, y, width, label, initial, color)
    local card = panel(parent, x, y, width, 65, C.surface)
    text(card, label, 15, -10, width - 30, 13, C.muted)
    return text(card, initial, 15, -29, width - 30, 23, color or C.text)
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
        row.detail:SetText(r.category .. "  |  " .. r.samples .. " price scans")
        row.detail:SetTextColor(0.56, 0.83, 0.65)
    else
        row.detail:SetText(r.category .. "  |  Early estimate")
        row.detail:SetTextColor(0.95, 0.77, 0.46)
    end
end

local function tooltipValue(parent, label, y, color)
    text(parent,label,16,y,154,14,C.muted)
    return text(parent,"",169,y,178,15,color or C.text,"RIGHT")
end

function UI:BuildTradeTooltip()
    if self.tradeTooltip then return self.tradeTooltip end
    local f=CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
    f:SetSize(370,421)
    f:SetFrameStrata("TOOLTIP")
    f:SetClampedToScreen(true)
    surface(f,C.root,C.gold)
    f.itemIcon=f:CreateTexture(nil,"ARTWORK")
    f.itemIcon:SetSize(40,40)
    f.itemIcon:SetPoint("TOPLEFT",f,"TOPLEFT",15,-14)
    f.itemIcon:SetTexCoord(.07,.93,.07,.93)
    f.itemName=text(f,"",65,-13,290,18,C.goldBright,"LEFT",true)
    f.itemMeta=text(f,"",65,-36,290,13,C.muted)
    local gain=panel(f,14,-67,342,59,C.surface,C.gold)
    text(gain,"Estimated net profit",12,-8,210,13,C.muted)
    f.net=text(gain,"",12,-25,220,23,C.green)
    f.roi=text(gain,"",232,-23,98,19,C.green,"RIGHT")
    text(f,"BUY",16,-141,150,13,C.goldBright)
    f.quantity=tooltipValue(f,"Quantity", -160)
    f.buy=tooltipValue(f,"Buy each", -181)
    f.cost=tooltipValue(f,"Total cost", -202)
    text(f,"SELL",16,-231,150,13,C.goldBright)
    f.sell=tooltipValue(f,"Suggested each", -250)
    text(f,"MARKET",16,-278,150,13,C.goldBright)
    f.nextPrice=tooltipValue(f,"Next price (units)", -297)
    f.activity=tooltipValue(f,"AH activity / day", -318)
    f.activityHint=text(f,"",16,-342,338,12,C.muted)
    text(f,"Includes 5% AH fee. Deposits & unsold items not included.",16,-377,340,12,C.muted)
    text(f,"Click item for purchase plan. Verify live prices.",16,-397,340,12,C.goldBright)
    f:Hide()
    self.tradeTooltip=f
    return f
end

function UI:ShowTradeTooltip(row)
    local r=row.result
    if not r then return end
    local f=self:BuildTradeTooltip()
    local name,icon=self:ResolveItem(r,true)
    f.itemName:SetText(name)
    f.itemIcon:SetTexture(icon)
    f.itemMeta:SetText(r.category.."  |  "..(r.historyBased and (r.samples.." price scans") or "Early estimate"))
    f.net:SetText("+"..money(r.net))
    f.roi:SetText(string.format("%.0f%%",r.roi))
    f.quantity:SetText(tostring(r.units).." units")
    f.buy:SetText(money(r.buy))
    f.cost:SetText(money(r.cost))
    f.sell:SetText(money(r.sell))
    f.nextPrice:SetText(money(r.nextPrice).." ("..(r.support or 0)..")")
    if r.daily then
        f.activity:SetText(string.format("%.0f / day",r.daily))
        f.activityHint:SetText(string.format("%.1f / hour • listing reductions, not confirmed sales",r.hourly))
    elseif M.IsEquipment(r.category) then
        f.activity:SetText("Not measured")
        f.activityHint:SetText("Equipment variants make activity unreliable.")
    else
        f.activity:SetText("Learning")
        f.activityHint:SetText("Requires repeated price observations; not confirmed sales.")
    end
    f:ClearAllPoints()
    f:SetPoint("BOTTOMLEFT",row,"TOPLEFT",42,5)
    f:Show()
end

function UI:HideTradeTooltip()
    if self.tradeTooltip then self.tradeTooltip:Hide() end
end

function UI:Build()
    if self.frame then return end
    local f = CreateFrame("Frame", "ForeverFlipWindow", UIParent, "BackdropTemplate")
    self.frame = f
    f:SetSize(1150,720)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(150)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    surface(f, C.root, C.gold)
    if UISpecialFrames then table.insert(UISpecialFrames, "ForeverFlipWindow") end
    -- Header artwork uses a real raster texture bundled with the addon.
    local hero=panel(f,2,-2,1146,138,{0.026,0.038,0.032,1},{0.28,0.25,0.16,1})
    local art=hero:CreateTexture(nil,"ARTWORK")
    art:SetSize(506,136)
    art:SetPoint("TOPRIGHT",hero,"TOPRIGHT",-1,-1)
    art:SetTexture("Interface\\AddOns\\ForeverFlip\\Art\\Merchant")
    art:SetTexCoord(0.08,1,0.17,0.78)
    self.heroTexture=art
    local trim=f:CreateTexture(nil,"ARTWORK")
    trim:SetPoint("TOPLEFT",f,"TOPLEFT",2,-140)
    trim:SetPoint("TOPRIGHT",f,"TOPRIGHT",-2,-140)
    trim:SetHeight(2)
    trim:SetColorTexture(unpack(C.gold))
    text(hero,"ForeverFlip",24,-18,540,36,C.goldBright,"LEFT",true)
    self.marketName=text(hero,"",27,-61,530,15,C.muted)
    self.status=text(hero,"",27,-99,620,14,C.text)
    button(f,"Settings",1002,-12,96,31,function()
        if UI.settingsPanel:IsShown() then UI.settingsPanel:Hide()
        else UI.settingsPanel:SetFrameLevel(f:GetFrameLevel()+40); UI.settingsPanel:Show() end
    end)
    button(f,"X",1107,-12,29,31,function() f:Hide() end)

    -- Persistent category list doubles as the filter AND the actual server
    -- category selection. Do not silently run a full scan for this button.
    local side=panel(f,15,-155,211,526,C.surface)
    text(side,"Scan categories",13,-12,185,18,C.goldBright,"LEFT",true)
    text(side,"Select one or more",13,-37,185,13,C.muted)
    button(side,"All",12,-59,89,27,function()
        if FF:IsScanning() then return end
        for _,name in ipairs(M.CATEGORIES) do if name~="All items" then FF.settings.categories[name]=true end end
        UI:Refresh(true)
    end)
    button(side,"None",110,-59,89,27,function()
        if FF:IsScanning() then return end
        FF.settings.categories={}; UI:Refresh(true)
    end)
    self.categoryButtons={}
    local i=0
    for _,category in ipairs(M.CATEGORIES) do
        if category~="All items" then
            local selected=category
            local b=button(side,category,12,-95-i*32,187,29,function()
                if FF:IsScanning() then return end
                local set=FF.settings.categories
                set[selected]=not set[selected] or nil
                UI:Refresh(true)
            end)
            b.ffLabel:ClearAllPoints()
            b.ffLabel:SetPoint("LEFT",b,"LEFT",28,0)
            b.ffLabel:SetWidth(154)
            b.ffLabel:SetJustifyH("LEFT")
            local square=b:CreateTexture(nil,"ARTWORK")
            square:SetSize(16,16); square:SetPoint("LEFT",b,"LEFT",7,0)
            square:SetColorTexture(0.15,0.21,0.16,1)
            local check=b:CreateTexture(nil,"OVERLAY")
            check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            check:SetSize(21,21); check:SetPoint("CENTER",square,"CENTER",0,0)
            b.ffCheck=check
            self.categoryButtons[category]=b
            i=i+1
        end
    end
    self.selectedLabel=text(side,"",13,-389,184,13,C.muted)
    self.scanButton=button(side,"Scan selected",12,-414,187,37,function()
        if FF:IsScanning() then FF:StopScan()
        elseif UI:Apply() then FF:StartScan("targeted") end
    end,true)
    tooltip(self.scanButton,"Targeted scan",{
        "Searches ONLY selected auction categories, then checks complete price levels for candidate items.",
        "Up to 120 item price checks per run; repeat to cover more. No full-scan cooldown; normal search throttling applies.",
        "Keep the auction house open and avoid other auction searches during the scan."
    })
    self.fullButton=button(side,"Full scan",12,-458,187,33,function()
        if UI:Apply() then FF:StartScan("full") end
    end)
    tooltip(self.fullButton,"Full market scan",{"Downloads all auction categories in one snapshot.","Subject to the server's 15-minute full-scan cooldown."})
    self.scanLabel=text(side,"",12,-499,188,12,C.muted,"CENTER")

    self.bestMetric=metric(f,242,-155,290,"Best estimated profit","-",C.green)
    self.countMetric=metric(f,542,-155,268,"Matching flips","0")
    self.goldMetric=metric(f,820,-155,315,"Available gold",money(GetMoney()),C.goldBright)

    local s=FF.settings
    self.budget=edit(f,"Max spend / flip",242,-253,190,M.MoneyInput(s.maxSpend),
        {"Maximum total cost of one flip.","Examples: 2g, 50s, 1g 25s. A bare number means gold."})
    self.profit=edit(f,"Minimum profit",444,-253,190,M.MoneyInput(s.minProfit),
        {"Minimum estimated total net profit.","Examples: 50s, 2g, 1g 25s. A bare number means silver."})
    self.roi=edit(f,"Minimum return %",646,-253,168,s.minROI,
        {"Estimated net profit divided by total purchase cost.","25% means a 1g purchase should earn at least 25s."})
    button(f,"Apply filters",826,-253,150,34,function() UI:Apply() end,true)
    self.scanScope=text(f,"",989,-260,146,13,C.muted,"RIGHT")

    local settingsPanel=panel(f,802,-49,330,141,C.surface,C.gold)
    self.settingsPanel=settingsPanel
    settingsPanel:EnableMouse(true)
    settingsPanel:SetFrameLevel(f:GetFrameLevel()+40)
    text(settingsPanel,"Market settings",16,-12,297,18,C.goldBright,"LEFT",true)
    text(settingsPanel,"Ruleset",16,-43,297,13,C.muted)
    self.rulesetButtons={}
    for j,ruleset in ipairs(M.RULESETS) do
        local selected=ruleset
        self.rulesetButtons[selected]=button(settingsPanel,selected,16+(j-1)*102,-62,94,34,function()
            FF:SetRuleset(selected)
            if FF.market and not FF.marketIssue then settingsPanel:Hide() end
        end)
    end
    text(settingsPanel,"Saved separately for each character.",16,-111,298,13,C.muted)
    settingsPanel:Hide()

    local columns={
        {label="Item", x=252, w=232, key="name"},
        {label="Qty", x=489, w=52, key="units"},
        {label="Total cost", x=545, w=113, key="cost"},
        {label="Sell each", x=664, w=108, key="sell"},
        {label="Est. profit", x=778, w=113, key="net"},
        {label="Return", x=896, w=78, key="roi"},
        {label="Activity / day", x=979, w=150, key="daily"},
    }
    self.columns = columns
    local header = panel(f, 242, -305, 893, 32, C.surface)
    for _, col in ipairs(columns) do
        local current = col
        local h = CreateFrame("Button", nil, header)
        h:SetSize(current.w - 6, 28)
        h:SetPoint("TOPLEFT", header, "TOPLEFT", current.x - 242, -1)
        h.label = text(h, current.label, 0, -6, current.w - 6, 14, C.muted)
        h:SetScript("OnClick", function() UI:SortBy(current.key) end)
        h:SetScript("OnEnter", function(self) self.label:SetTextColor(unpack(C.goldBright)) end)
        h:SetScript("OnLeave", function() UI:UpdateSortHeaders() end)
        current.button = h
    end

    self.rows = {}
    for i = 1, 7 do
        local row = CreateFrame("Button", nil, f)
        row:SetPoint("TOPLEFT", f, "TOPLEFT", 242, -340 - (i - 1) * 46)
        row:SetSize(893, 44)
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(unpack(i % 2 == 0 and C.rowAlt or C.row))
        local hi = row:CreateTexture(nil, "HIGHLIGHT")
        hi:SetAllPoints()
        hi:SetColorTexture(unpack(C.hover))
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(36, 36)
        row.icon:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -4)
        row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        row.itemName = text(row, "", 52, -6, 185, 15, C.text)
        row.detail = text(row, "", 52, -25, 185, 12, C.muted)
        row.cells = {}
        for j = 2, #columns do
            local col = columns[j]
            row.cells[j] = text(row, "", col.x - 242, -7, col.w - 5, 15, C.text)
        end
        row.costEach = text(row, "", 545 - 242, -25, 112, 12, C.muted)
        row.activityHour = text(row, "", 979 - 242, -25, 146, 12, C.muted)
        row.cells[5]:SetTextColor(unpack(C.green))
        row.cells[6]:SetTextColor(unpack(C.green))
        row:SetScript("OnEnter", function(self) UI:ShowTradeTooltip(self) end)
        row:SetScript("OnLeave", function() UI:HideTradeTooltip() end)
        row:SetScript("OnClick", function(self)
            local r = self.result
            if not r then return end
            local name = UI:ResolveItem(r, true)
            FF:Print(name .. ": buy " .. r.units .. " for " .. money(r.cost) .. " total (" ..
                money(r.buy) .. " each); sell each at " .. money(r.sell) .. "; estimated profit " .. money(r.net) .. ". Verify live prices.")
        end)
        self.rows[i] = row
    end
    self.empty=text(f,"",258,-405,862,16,C.muted,"CENTER")
    self.pageLabel=text(f,"",881,-674,134,13,C.muted,"CENTER")
    self.prevButton=button(f,"Prev",809,-665,65,28,function()
        UI.page=math.max(1,(UI.page or 1)-1); UI:Render()
    end)
    self.nextButton=button(f,"Next",1021,-665,114,28,function()
        UI.page=math.min(UI.pages or 1,(UI.page or 1)+1); UI:Render()
    end)
    text(f,"Profit after 5% AH fee. Activity is listing reduction, not confirmed sales.",242,-663,555,12,C.muted)
    text(f,"0.4.0-alpha  |  Verify live prices before buying.",242,-696,550,12,C.muted)
    self.page = 1
    local elapsed = 0
    f:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= 1 then elapsed = 0; UI:UpdateScanButton() end
    end)
    f:SetScript("OnHide", function()
        UI.settingsPanel:Hide(); UI:HideTradeTooltip()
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
    local scanning=FF.IsScanning and FF:IsScanning()
    local remaining=FF.GetScanCooldown and FF:GetScanCooldown() or 0
    local latest=FF.market and FF.market.latest
    if scanning then
        self.scanButton:SetText("Stop scan")
        self.scanButton:Enable()
        self.fullButton:SetText("Full scan")
        self.fullButton:Disable()
        self.scanLabel:SetText("Scanning...")
    else
        self.scanButton:SetText("Scan selected")
        if M.CategoryCount(FF.settings.categories)>0 then self.scanButton:Enable() else self.scanButton:Disable() end
        if remaining>0 then
            self.fullButton:SetText(string.format("Full scan in %d:%02d",math.floor(remaining/60),remaining%60))
            self.fullButton:Disable()
        else self.fullButton:SetText("Full scan"); self.fullButton:Enable() end
        local age=latest and math.max(0,math.floor((time()-latest.at)/60))
        self.scanLabel:SetText(age and (age==0 and "Updated just now" or ("Updated "..age.." min ago")) or "No scan yet")
    end
end

function UI:SetStatus(message)
    if self.status then self.status:SetText(message or "") end
    self:UpdateScanButton()
end

function UI:UpdateSortHeaders()
    if not self.columns then return end
    local s = FF.settings
    for _, col in ipairs(self.columns) do
        local selected = s.sortKey == col.key
        col.button.label:SetText(col.label .. (selected and (s.sortAscending and "  ^" or "  v") or ""))
        col.button.label:SetTextColor(unpack(selected and C.goldBright or C.muted))
    end
end

function UI:SortBy(key)
    if not M.SORT_KEYS[key] then return end
    local s = FF.settings
    if s.sortKey == key then s.sortAscending = not s.sortAscending
    else
        s.sortKey = key
        s.sortAscending = key == "name" or key == "cost" or key == "sell"
    end
    M.Sort(self.results or {}, s.sortKey, s.sortAscending)
    self.page = 1
    self:UpdateSortHeaders()
    self:Render()
end

function UI:Refresh(reset)
    if not self.frame then return end
    self.marketName:SetText(FF.marketKey or "Choose your market in Settings")
    local s = FF.settings
    s.categories=M.NormalizeCategories(s.categories,s.category)
    local selected=M.CategoryCount(s.categories)
    self.selectedLabel:SetText(selected.." / "..(#M.CATEGORIES-1).." categories selected")
    for value,b in pairs(self.categoryButtons) do
        b.ffSelected=not not s.categories[value]
        if b.ffSelected then b.ffCheck:Show() else b.ffCheck:Hide() end
        refreshButton(b)
    end
    local latest=FF.market and FF.market.latest
    if latest and latest.scope=="targeted" then
        self.scanScope:SetText(string.format("Checked %d / %d",latest.checked or 0,latest.candidates or 0))
    elseif latest then self.scanScope:SetText("Full snapshot")
    else self.scanScope:SetText("") end
    for ruleset, b in pairs(self.rulesetButtons) do
        local selected = FF.character and FF.character.ruleset == ruleset
        b.ffSelected = selected
        if selected then b:Disable() else b:Enable() end
        refreshButton(b)
    end
    local available = GetMoney()
    self.results = M.Find(FF.market, s, available)
    local best = 0
    for _, r in ipairs(self.results) do if r.net > best then best = r.net end end
    self.bestMetric:SetText(best > 0 and ("+" .. money(best)) or "-")
    self.countMetric:SetText(tostring(#self.results))
    self.goldMetric:SetText(money(available))
    M.Sort(self.results, s.sortKey, s.sortAscending)
    if reset then self.page = 1 end
    self:UpdateSortHeaders()
    self:Render()
    self:UpdateScanButton()
end

local function activityText(rate)
    if rate == nil then return "Learning" end
    if rate > 0 and rate < 1 then return "<1" end
    return string.format("%.0f", rate)
end

function UI:Render()
    self:HideTradeTooltip()
    local results = self.results or {}
    self.pages = math.max(1, math.ceil(#results / #self.rows))
    self.page = math.max(1, math.min(self.page or 1, self.pages))
    self.pageLabel:SetText(string.format("%d / %d  |  %d flips", self.page, self.pages, #results))
    if self.page <= 1 then self.prevButton:Disable() else self.prevButton:Enable() end
    if self.page >= self.pages then self.nextButton:Disable() else self.nextButton:Enable() end
    local first = (self.page - 1) * #self.rows
    for i, row in ipairs(self.rows) do
        local r = results[first + i]
        row.result = r
        if r then
            self:UpdateRowItem(row, true)
            row.itemName:SetTextColor(unpack(C.text))
            if r.quality and r.quality >= 2 and GetItemQualityColor then
                local ok, red, green, blue = pcall(GetItemQualityColor, r.quality)
                if ok and red and green and blue then row.itemName:SetTextColor(red, green, blue) end
            end
            row.cells[2]:SetText(tostring(r.units))
            row.cells[3]:SetText(money(r.cost))
            row.costEach:SetText(money(r.buy) .. " each")
            row.cells[4]:SetText(money(r.sell))
            row.cells[5]:SetText("+" .. money(r.net))
            row.cells[6]:SetText(string.format("%.0f%%", r.roi))
            if M.IsEquipment(r.category) then
                row.cells[7]:SetText("Not measured")
                row.activityHour:SetText("Gear variants")
            else
                row.cells[7]:SetText(activityText(r.daily))
                row.activityHour:SetText(r.hourly and string.format("%.1f / hour", r.hourly) or "No volume yet")
            end
            row:Show()
        else
            row:Hide()
        end
    end
    if #results == 0 then
        local latest = FF.market and FF.market.latest
        local count=M.CategoryCount(FF.settings.categories)
        local message=FF.marketIssue or (latest and "No flips meet these filters. Scan selected categories or adjust your limits."
            or "Select categories and scan the Auction House.")
        if count==0 then message="Select at least one category in the left panel."
        elseif latest and latest.scope=="targeted" then
            message="No matches in the checked items. Repeat the targeted scan to check more candidates."
        elseif latest and latest.scope~="all" and not FF.settings.categories["Trade Goods"] then
            message="Your saved scan contains trade goods only. Scan selected categories."
        end
        self.empty:SetText(message)
        self.empty:Show()
    else self.empty:Hide() end
end

function UI:Show()
    self:Build()
    self:Refresh(true)
    self.frame:SetFrameLevel(150)
    self.frame:Show()
    if FF.character and not M.IsRuleset(FF.character.ruleset) then self.settingsPanel:Show()
    else self.settingsPanel:Hide() end
    if FF.marketIssue then self:SetStatus(FF.marketIssue)
    elseif FF.status then self:SetStatus(FF.status)
    elseif FF.market and FF.market.latest then
        if FF.market.latest.scope == "targeted" then
            local scan=FF.market.latest
            self:SetStatus(string.format("Saved targeted scan: %d / %d candidate items checked.",scan.checked or 0,scan.candidates or 0))
        elseif FF.market.latest.scope ~= "all" then
            self:SetStatus("Saved trade-goods scan. Your next full scan will include other supported categories.")
        else
            self:SetStatus("Saved scan loaded. Verify live prices before buying.")
        end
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
