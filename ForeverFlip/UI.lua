local _, FF = ...
local M = FF.Market
local UI = { requested = {} }
FF.UI = UI

-- Original illustrated merchant theme extracted from the approved design.
-- Every label/value is a real widget; none of the reference's mock data is baked in.
local C = {
    root = {0.032, 0.051, 0.045, 1},
    surface = {0.066, 0.090, 0.076, 1},
    field = {0.045, 0.065, 0.055, 1},
    line = {0.29, 0.30, 0.22, 1},
    row = {0.057, 0.077, 0.066, 1},
    rowAlt = {0.069, 0.090, 0.075, 1},
    hover = {0.70, 0.51, 0.17, 0.20},
    gold = {0.87, 0.68, 0.32, 1},
    goldBright = {1, 0.88, 0.59, 1},
    muted = {0.75, 0.77, 0.70, 1},
    text = {0.98, 0.96, 0.88, 1},
    green = {0.51, 0.96, 0.42, 1},
    warning = {1, 0.71, 0.40, 1},
    risk = {1, 0.43, 0.35, 1},
    ink = {0.10, 0.075, 0.025, 1},
    disabled = {0.12, 0.15, 0.13, 1},
}
local unpack = unpack or table.unpack
local WHITE="Interface\\Buttons\\WHITE8X8"
local ART="Interface\\AddOns\\ForeverFlip\\Art\\Theme\\"
local function money(copper)
    if copper==nil then return "-" end
    return M.MoneyInput(copper)
end

-- Nine-slice textures preserve the reference's bevels and rounded corners
-- regardless of how wide a button/card is. All assets use a 16 px border
-- in a 128 px texture and keep their original aspect at the corners.
local function skin(frame,style,corner,tint)
    corner=math.min(corner or 11,frame:GetWidth()/2,frame:GetHeight()/2)
    if not frame.ffSkin then
        local pieces={}
        local cuts={0,0.125,0.875,1}
        for y=1,3 do
            for x=1,3 do
                local t=frame:CreateTexture(nil,"BACKGROUND",nil,2)
                t.ffUV={cuts[x],cuts[x+1],cuts[y],cuts[y+1]}
                local top=y==1; local bottom=y==3
                if x==1 then
                    t:SetWidth(corner)
                    if top then t:SetHeight(corner); t:SetPoint("TOPLEFT",frame,"TOPLEFT",0,0)
                    elseif bottom then t:SetHeight(corner); t:SetPoint("BOTTOMLEFT",frame,"BOTTOMLEFT",0,0)
                    else t:SetPoint("TOPLEFT",frame,"TOPLEFT",0,-corner); t:SetPoint("BOTTOMLEFT",frame,"BOTTOMLEFT",0,corner) end
                elseif x==3 then
                    t:SetWidth(corner)
                    if top then t:SetHeight(corner); t:SetPoint("TOPRIGHT",frame,"TOPRIGHT",0,0)
                    elseif bottom then t:SetHeight(corner); t:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",0,0)
                    else t:SetPoint("TOPRIGHT",frame,"TOPRIGHT",0,-corner); t:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",0,corner) end
                else
                    if top then
                        t:SetHeight(corner); t:SetPoint("TOPLEFT",frame,"TOPLEFT",corner,0); t:SetPoint("TOPRIGHT",frame,"TOPRIGHT",-corner,0)
                    elseif bottom then
                        t:SetHeight(corner); t:SetPoint("BOTTOMLEFT",frame,"BOTTOMLEFT",corner,0); t:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-corner,0)
                    else
                        t:SetPoint("TOPLEFT",frame,"TOPLEFT",corner,-corner); t:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-corner,corner)
                    end
                end
                pieces[#pieces+1]=t
            end
        end
        frame.ffSkin=pieces
    end
    if frame.ffSkinStyle~=style then
        for _,t in ipairs(frame.ffSkin) do
            t:SetTexture(ART..style)
            t:SetTexCoord(unpack(t.ffUV))
        end
        frame.ffSkinStyle=style
    end
    tint=tint or 1
    for _,t in ipairs(frame.ffSkin) do
        if t.SetVertexColor then t:SetVertexColor(tint,tint,tint,1) end
        t:Show()
    end
end
local function skinVisible(frame,shown)
    for _,t in ipairs(frame.ffSkin or {}) do if shown then t:Show() else t:Hide() end end
end
local function divider(parent,x,y,w)
    local t=parent:CreateTexture(nil,"ARTWORK")
    t:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y); t:SetSize(w,1)
    t:SetColorTexture(0.55,0.43,0.21,0.76)
    return t
end
-- Short inset rules keep the row highlights and the table border clear.
local function columnRule(parent,x,height,header)
    local line=parent:CreateTexture(nil,"ARTWORK")
    line:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-9)
    line:SetSize(1,height-18)
    line:SetColorTexture(.74,.64,.41,header and .38 or .21)
end
local function artwork(parent,name,x,y,w,h,layer)
    local t=parent:CreateTexture(nil,layer or "ARTWORK")
    t:SetSize(w,h); t:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y);t:SetTexture(ART..name)
    return t
end

local function surface(frame,fill,border,style)
    -- Native backdrop is only a dark fallback; the actual appearance is
    -- furnished by the artwork, which includes edge highlights and shading.
    frame:SetBackdrop({bgFile=WHITE,edgeFile=WHITE,edgeSize=1})
    frame:SetBackdropColor(fill[1],fill[2],fill[3],0)
    frame:SetBackdropBorderColor(0,0,0,0)
    style=style or (border==C.gold and "Ornate" or (fill==C.field and "Input" or "Card"))
    skin(frame,style,style=="Outer" and 15 or 11)
end
local function panel(parent,x,y,w,h,fill,border,style)
    local p=CreateFrame("Frame",nil,parent,"BackdropTemplate")
    p:SetSize(w,h);p:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y)
    surface(p,fill or C.surface,border,style)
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
    local enabled=b:IsEnabled()
    local style,fg,tint="ButtonDark",C.text,1
    if not enabled then
        fg=C.muted; tint=0.61
        if b.ffSelected then style="ButtonSelected"; fg=C.goldBright; tint=0.82 end
    elseif b.ffPrimary then
        style="ButtonGold"; fg=C.ink; tint=b.ffHover and 1 or 0.94
    elseif b.ffSelected or b.ffHover then
        style="ButtonSelected"; fg=C.goldBright; tint=b.ffHover and 1 or 0.90
    elseif b.ffTab then
        style="Quiet"
    end
    if b.ffPressed and enabled then tint=tint*0.73 end
    skin(b,style,10,tint)
    b.ffLabel:SetTextColor(unpack(fg))
end

local function button(parent,label,x,y,width,height,func,primary)
    local b=CreateFrame("Button",nil,parent,"BackdropTemplate")
    b:SetSize(width,height);b:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y)
    b.ffPrimary=primary
    b.ffLabel=text(b,label,0,0,width-10,primary and 17 or 15,C.text,"CENTER",true)
    b.ffLabel:ClearAllPoints();b.ffLabel:SetPoint("CENTER",b,"CENTER",0,0)
    if b.ffLabel.SetShadowColor then b.ffLabel:SetShadowColor(0,0,0,primary and 0.4 or 0.85) end
    if b.ffLabel.SetShadowOffset then b.ffLabel:SetShadowOffset(0,-1) end
    function b:SetText(value) self.ffLabel:SetText(value) end
    function b:GetText() return self.ffLabel:GetText() end
    b:SetScript("OnClick",func)
    b:SetScript("OnEnter",function(self) self.ffHover=true;refreshButton(self) end)
    b:SetScript("OnLeave",function(self) self.ffHover=false;self.ffPressed=false;refreshButton(self) end)
    b:SetScript("OnMouseDown",function(self) self.ffPressed=true;refreshButton(self) end)
    b:SetScript("OnMouseUp",function(self) self.ffPressed=false;refreshButton(self) end)
    b:SetScript("OnEnable",refreshButton);b:SetScript("OnDisable",refreshButton)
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
    text(parent, label, x, y + 22, width + 8, 14, C.muted)
    local box = panel(parent, x, y, width, 38, C.field)
    local e = CreateFrame("EditBox", nil, box)
    e:SetAllPoints(box)
    e:SetFontObject(GameFontHighlight)
    if e.SetFont then pcall(e.SetFont, e, STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 16, "") end
    e:SetTextColor(unpack(C.text))
    e:SetTextInsets(10, 8, 0, 0)
    e:SetAutoFocus(false)
    e:SetMaxLetters(24)
    e:SetText(tostring(value))
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus(); UI:Apply() end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEditFocusGained", function() skin(box,"ButtonSelected",11,0.9) end)
    e:SetScript("OnEditFocusLost", function() skin(box,"Input",11) end)
    tooltip(e, label, help)
    return e
end

local function metric(parent,x,y,width,label,initial,color,icon)
    local card=panel(parent,x,y,width,84,C.surface,nil,"Card")
    local shift=icon and 66 or 17
    if icon then artwork(card,icon,18,-22,35,35) end
    text(card,label,shift,-14,width-shift-12,15,C.muted)
    return text(card,initial,shift,-35,width-shift-10,25,color or C.text,"LEFT",true)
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

function UI:UpdateProfitMarker(row)
    local history=row.result and self.profitHistory and self.profitHistory[row.result.id]
    row.detail:SetWidth(history and 155 or 245)
    if history then row.pastProfit:Show() else row.pastProfit:Hide() end
end

function UI:UpdateRowItem(row, request)
    local r = row.result
    if not r then return end
    local name, icon = self:ResolveItem(r, request)
    self:UpdateProfitMarker(row)
    row.itemName:SetText(name)
    row.icon:SetTexture(icon)
    row.detail:SetText((r.vendor and "VENDOR" or "AH").."  |  "..r.category)
    row.detail:SetTextColor(unpack(r.vendor and C.goldBright or C.muted))
end

local function tooltipValue(parent, label, y, color)
    local width=parent:GetWidth()
    local split=math.floor(width*0.54)
    text(parent,label,16,y,split-14,15,C.muted)
    return text(parent,"",split,y,width-split-16,16,color or C.text,"RIGHT",true)
end

function UI:BuildTradeTooltip()
    if self.tradeTooltip then return self.tradeTooltip end
    local f=CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
    f:SetSize(390,518)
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
    text(f,"BUY",16,-141,150,13,C.goldBright)
    f.quantity=tooltipValue(f,"Quantity", -160)
    f.buy=tooltipValue(f,"Buy each", -181)
    f.cost=tooltipValue(f,"Total cost", -202)
    text(f,"SELL",16,-231,150,13,C.goldBright)
    f.sell=tooltipValue(f,"Suggested each", -250)
    text(f,"RISK & DEMAND",16,-278,245,13,C.goldBright)
    f.score=tooltipValue(f,"Score", -298)
    f.summary=text(f,"",16,-322,358,14,C.text)
    f.summary:SetWordWrap(true); f.summary:SetHeight(38)
    f.outlook=tooltipValue(f,"Selling speed",-366)
    f.avg=tooltipValue(f,"Avg. AH sale price",-389)
    f.confirmed=tooltipValue(f,"Confirmed sold (24h)",-412,C.goldBright)
    f.scanHour=tooltipValue(f,"Scan sales (1h)",-435,C.goldBright)
    f.activity=tooltipValue(f,"Est. sold / day",-458)
    f.localSales=text(f,"",16,-483,358,13,C.muted)
    f.history=text(f,"",16,-483,358,14,C.green,"LEFT",true)
    f.footer=text(f,"",16,-509,358,12,C.goldBright)
    f:Hide()
    self.tradeTooltip=f
    return f
end

local function shortReason(r)
    if r.vendor then return "Sell to a vendor. AH demand does not affect profit." end
    local d,t=r.demand,r.scoreBreakdown
    if not d then return "Too little recent data to judge demand." end
    if d.daily==0 then return "No recent sales were detected." end
    if d.priceRisk then return "Recent buyers paid much less than this price." end
    if r.overLimit then
        if (r.held or 0)>0 and r.smartLimit==0 then return "You may already hold enough for recent demand." end
        if t and t.rivals and t.rivals>d.daily then return "Heavy competition could leave your stock unsold." end
        return "You may struggle to sell this many."
    end
    if d.age>43200 then return "The sales data is over 12 hours old." end
    if d.last and time()-d.age-d.last>=21600 then return "No sale in the final six hours of imported data." end
    if not d.avg then return "No recent sale price to compare against." end
    if t and t.components then
        local c=t.components
        if r.observedAt and time()-r.observedAt>7200 then return "The scan is old. Prices may have changed." end
        if d.sold<3 then return "Too few recent sales to judge demand." end
        if c[2].points<10 then return "A small price cut could wipe out the profit." end
        if t.days>1 then return "There is a lot of stock for the current demand." end
        if c[3].points<9 then return "Prices vary widely or your target is high." end
        if d.nc or not d.sure or d.sure==0 then return "Sales are estimated only. Demand is uncertain." end
        if d.sure<d.sold*.25 then return "Few of the estimated sales are confirmed." end
        if c[1].points>=32 and c[2].points>=20 then return "Strong demand and room to lower your price." end
        if c[2].points>=20 then return "Good margin, but selling may take time." end
        return "Demand looks reasonable, but watch the margin."
    end
    return "Check recent prices before buying."
end

local function capText(reason)
    if reason:find("ROI") then return "Small profit margin" end
    if reason:find("recommended") or reason:find("Quantity") then return "Too many units for demand" end
    if reason:find("Price spread") then return "Prices have moved sharply" end
    if reason:find("would not cover") then return "Loss at the average sale price" end
    return reason
end

function UI:BuildScoreTooltip()
    if self.scoreTooltip then return self.scoreTooltip end
    local f=CreateFrame("Frame",nil,UIParent,"BackdropTemplate")
    f:SetSize(470,380); f:SetFrameStrata("TOOLTIP"); f:SetClampedToScreen(true); f:EnableMouse(false)
    surface(f,C.root,C.gold,"Ornate")
    f.itemName=text(f,"",18,-14,434,18,C.goldBright,"LEFT",true)
    f.total=text(f,"",18,-43,434,20,C.green,"LEFT",true)
    f.factors=CreateFrame("Frame",nil,f); f.factors:SetAllPoints(f)
    f.parts={}
    for i,label in ipairs({"Demand & competition","Profit margin","Price stability","Sales evidence"}) do
        local y=-78-(i-1)*60
        divider(f.factors,18,y+4,434)
        text(f.factors,label,18,y-3,305,16,C.text,"LEFT",true)
        f.parts[i]={points=text(f.factors,"",323,y-3,129,16,C.goldBright,"RIGHT",true),
            detail=text(f.factors,"",18,y-26,434,14,C.muted)}
    end
    f.limit=text(f.factors,"",18,-322,434,14,C.warning)
    f.limit:SetWordWrap(true); f.limit:SetHeight(40)
    f.notice=text(f,"",18,-78,434,15,C.muted)
    f.notice:SetWordWrap(true); f.notice:SetHeight(52)
    self.scoreTooltip=f
    return f
end

function UI:ShowScoreTooltip(row)
    local r=row.result
    local f=self:BuildScoreTooltip()
    local name=self:ResolveItem(r,true)
    f.itemName:SetText(name)
    local score,label,tone=FF.Demand.ScorePresentation(r)
    f.total:SetText(score=="-" and "Score: Unknown" or (score.."/100  |  "..label))
    f.total:SetTextColor(unpack(C[tone] or C.muted))
    local t,d=r.scoreBreakdown,r.demand
    if t and t.kind=="scored" then
        f.factors:Show(); f.notice:Hide()
        local e=r.priceEvidence or {}
        local reasons={
            string.format("%s/day  |  Buy %d  |  Held %d  |  Rivals %.1f",FF.Demand.Rate(d.daily),r.units,r.held or 0,t.rivals)..((t.scanBonus or 0)>0 and string.format("  |  Scan +%.2f",t.scanBonus) or ""),
            string.format("%.1f%% profit after fees using the lower sale price",t.buffer*100),
            t.priceFit<t.historical and (d.avg and "Target above recent sales" or "No average sale price")
                or (e.spread and string.format("%.1f%% price range across %d scans",e.spread*100,e.count) or "Limited price history"),
            string.format("%g hours tracked, %s, %.1fh old",d.hours,not d.nc and d.sure and (d.sure.."/"..d.sold.." confirmed") or "estimates only",d.age/3600)}
        for i,part in ipairs(t.components) do
            f.parts[i].points:SetText(string.format("%.2f / %g",part.points,part.max))
            f.parts[i].detail:SetText(reasons[i])
        end
        local why
        for _,cap in ipairs(t.caps) do if cap.lost>0 then why=capText(cap.reason) end end
        f.limit:SetText(why and (t.base.." points, capped at "..t.final.."   |   "..why) or "")
        f:SetHeight(why and 376 or 329)
    else
        f.factors:Hide(); f.notice:Show()
        f.notice:SetText(t and t.reason or shortReason(r)); f:SetHeight(146)
    end
    f:SetScale(math.min(1,(UIParent:GetHeight()-24)/f:GetHeight(),(UIParent:GetWidth()-24)/470))
    f:ClearAllPoints(); f:SetPoint("BOTTOMLEFT",row,"TOPLEFT",42,5); f:Show()
end

function UI:UpdateTradeTooltipMode(force)
    local row=self.hoverRow
    if not row then return end
    if not row.result or not row:IsShown() then self:HideTradeTooltip(); return end
    local shift=not row.result.vendor and not not (IsShiftKeyDown and IsShiftKeyDown())
    if not force and shift==self.hoverShift then return end
    self.hoverShift=shift
    if shift then
        self.tradeTooltip:Hide()
        self:ShowScoreTooltip(row)
    else
        if self.scoreTooltip then self.scoreTooltip:Hide() end
        self.tradeTooltip:Show()
    end
end

function UI:ShowTradeTooltip(row)
    local r=row.result
    if not r then return end
    local f=self:BuildTradeTooltip()
    local name,icon=self:ResolveItem(r,true)
    f.itemName:SetText(name)
    f.itemIcon:SetTexture(icon)
    f.itemMeta:SetText("AH  |  "..(r.category or ""))
    local history=self.profitHistory and self.profitHistory[r.id]
    local possible=FF.market and FF.market.latest and FF.market.latest.possibleSales
    local localQty=possible and possible[r.id]
    local extra=localQty and 23 or 0
    f.history:ClearAllPoints()
    f.history:SetPoint("TOPLEFT",f,"TOPLEFT",16,-483-extra)
    if history then extra=extra+23 end
    f.footer:ClearAllPoints()
    f.footer:SetPoint("TOPLEFT",f,"TOPLEFT",16,-487-extra)
    f:SetHeight(518+extra)
    f:SetScale(math.min(1,(UIParent:GetHeight()-24)/f:GetHeight(),(UIParent:GetWidth()-24)/390))
    if history then
        f.history:SetText("My Flips   |   "..history.sold.." sold   |   +"..money(history.profit).." net")
        f.history:Show()
    else f.history:Hide() end
    f.net:SetText("+"..money(r.net))
    f.quantity:SetText(tostring(r.units).." units")
    f.summary:SetText(shortReason(r))
    f.footer:SetText(r.vendor and "Click to check live prices" or "Hold Shift: score details  |  Click: live prices")
    f.buy:SetText(r.low and r.low~=r.buy and (money(r.low).." - "..money(r.buy)) or money(r.buy))
    f.cost:SetText(money(r.cost))
    f.sell:SetText(money(r.sell))
    local d=r.demand or (r.vendor and FF.Demand:Lookup(r.id,r.category,FF.marketKey,time()))
    local outlook,tone=FF.Demand.Presentation(r)
    local score,label,scoreTone=FF.Demand.ScorePresentation(r)
    f.score:SetText(score=="-" and "Unknown" or score.."/100  "..label)
    f.score:SetTextColor(unpack(C[scoreTone] or C.muted))
    f.outlook:SetText(outlook)
    f.outlook:SetTextColor(unpack(C[tone] or C.muted))
    f.avg:SetText(d and d.avg and money(d.avg) or "-")
    local now=time()
    local day,coverage=FF.Demand:Confirmed(r.id,r.category,FF.marketKey,now)
    local scanHour=M.ScanSales(FF.market,r.id,now)
    if day and coverage<24 then day=day.." ("..coverage.."h)" end
    f.confirmed:SetText(tostring(day or "-"))
    f.scanHour:SetText(scanHour>0 and tostring(scanHour) or "-")
    f.activity:SetText(d and FF.Demand.Rate(d.daily) or "-")
    f.localSales:SetText(localQty and ("Possibly sold since prior scan: "..localQty) or "")
    if r.vendor then
        f.itemMeta:SetText("VENDOR  |  "..r.category)
        f.score:SetText("N/A")
    end
    f:ClearAllPoints()
    f:SetPoint("BOTTOMLEFT",row,"TOPLEFT",42,5)
    self.hoverRow=row
    self:UpdateTradeTooltipMode(true)
end

function UI:HideTradeTooltip()
    self.hoverRow,self.hoverShift=nil,nil
    if self.tradeTooltip then self.tradeTooltip:Hide() end
    if self.scoreTooltip then self.scoreTooltip:Hide() end
end

-- Only rebind the seven visible rows while scrolling a 50-entry page.
local PAGE_SIZE,VISIBLE=50,7
local function listScroll(parent,x,y,height,rows,render)
    local bar=CreateFrame("Slider",nil,parent)
    bar:SetSize(14,height)
    bar:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y)
    bar:SetOrientation("VERTICAL")
    bar:SetValueStep(1)
    if bar.SetObeyStepOnDrag then bar:SetObeyStepOnDrag(true) end
    local track=bar:CreateTexture(nil,"BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(unpack(C.field))
    local thumb=bar:CreateTexture(nil,"ARTWORK")
    thumb:SetColorTexture(unpack(C.gold))
    thumb:SetSize(10,48)
    bar:SetThumbTexture(thumb)
    bar.offset,bar.limit=0,0
    local function move(value)
        if bar.syncing then return end
        local offset=math.max(0,math.min(bar.limit,math.floor(value+.5)))
        if offset==bar.offset then return end
        bar.offset=offset
        local hover=UI.hoverRow
        render()
        if hover and rows==UI.rows and hover.result and hover:IsShown() then UI:ShowTradeTooltip(hover) end
    end
    bar:SetScript("OnValueChanged",function(_,value) move(value) end)
    local function wheel(_,delta) move(bar.offset-delta*3) end
    local function bind(frame)
        frame:EnableMouseWheel(true)
        frame:SetScript("OnMouseWheel",wheel)
    end
    bind(parent); bind(bar)
    for _,row in ipairs(rows) do
        bind(row)
        if row.reviewButton then bind(row.reviewButton) end
    end
    function bar:Window(count,page,label,prev,nextButton)
        local pages=math.max(1,math.ceil(count/PAGE_SIZE))
        page=math.max(1,math.min(page or 1,pages))
        if self.page~=page then self.offset=0 end
        self.page=page
        local start=(page-1)*PAGE_SIZE
        local length=math.min(PAGE_SIZE,count-start)
        self.limit=math.max(0,length-VISIBLE)
        self.offset=math.min(self.offset,self.limit)
        self.syncing=true
        self:SetMinMaxValues(0,math.max(1,self.limit))
        self:SetValue(self.offset)
        self.syncing=nil
        if self.limit>0 then
            thumb:SetHeight(math.floor(height*VISIBLE/length))
            self:Show()
        else self:Hide() end
        label:SetText(page.." / "..pages)
        if page>1 then prev:Enable() else prev:Disable() end
        if page<pages then nextButton:Enable() else nextButton:Disable() end
        return page,pages,start+self.offset
    end
    return bar
end

function UI:Build()
    if self.frame then return end
    local f = CreateFrame("Frame", "ForeverFlipWindow", UIParent, "BackdropTemplate")
    self.frame = f
    f:SetSize(1360,850)
    -- Same 16:10 composition as the concept. Shrink only when the client's
    -- effective UI dimensions do not fit the natural design size.
    if f.SetScale and UIParent and UIParent.GetWidth and UIParent.GetHeight then
        local w,h=UIParent:GetWidth(),UIParent:GetHeight()
        if w and h and w>100 and h>100 then f:SetScale(math.min(1,(w-32)/1360,(h-32)/850)) end
    end
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(150)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",f.StartMoving)
    f:SetScript("OnDragStop",f.StopMovingOrSizing)
    surface(f,C.root,C.gold,"Outer")
    if UISpecialFrames then table.insert(UISpecialFrames,"ForeverFlipWindow") end
    -- Actual reference illustration and merchant mark, independent of the
    -- functional tabs. No text or example prices in the background art.
    local hero=CreateFrame("Frame",nil,f)
    hero:SetFrameLevel(f:GetFrameLevel()+1)
    hero:SetSize(1354,118);hero:SetPoint("TOPLEFT",f,"TOPLEFT",3,-3)
    local dark=hero:CreateTexture(nil,"BACKGROUND")
    dark:SetAllPoints();dark:SetColorTexture(0.026,0.043,0.037,0.85)
    self.heroTexture=artwork(hero,"Header",831,0,523,118)
    artwork(hero,"Brand",18,-12,112,98)
    local vertical=hero:CreateTexture(nil,"ARTWORK")
    vertical:SetPoint("TOPLEFT",hero,"TOPLEFT",141,-24);vertical:SetSize(1,70)
    vertical:SetColorTexture(.67,.53,.27,.85)
    text(hero,"ForeverFlip",162,-18,270,37,C.goldBright,"LEFT",true)
    self.marketName=text(hero,"",164,-71,275,16,C.text)
    self.status=text(hero,"",422,-88,525,13,C.muted)
    self.status:SetWordWrap(true);self.status:SetHeight(31)
    divider(f,3,-122,1354)
    self.discoverTab=button(f,"Discover",417,-38,144,46,function() UI:SwitchTab("discover") end)
    self.ledgerTab=button(f,"My Flips",573,-38,136,46,function() UI:SwitchTab("ledger") end)
    self.profitTab=button(f,"Profit",719,-38,119,46,function() UI:SwitchTab("profit") end)
    self.settingsTab=button(f,"Settings",848,-38,126,46,function()
        if UI.settingsPanel:IsShown() then UI.settingsPanel:Hide()
        else UI.settingsPanel:SetFrameLevel(f:GetFrameLevel()+40);UI.settingsPanel:Show() end
    end)
    self.discoverTab.ffTab=true;self.ledgerTab.ffTab=true;self.profitTab.ffTab=true;self.settingsTab.ffTab=true
    refreshButton(self.settingsTab)
    self.minimize=button(f,"Minimize",1183,-13,130,32,function()
        UI.minimized=true
        f:Hide()
        UI.restore:Show()
    end)
    -- The header artwork overlaps Settings. Draw all button slices above it.
    for _,tab in ipairs({self.discoverTab,self.ledgerTab,self.profitTab,self.settingsTab,self.minimize}) do
        tab:SetFrameLevel(hero:GetFrameLevel()+2)
    end
    tooltip(self.minimize,"Minimize",{"Return to the Auction House. Click ForeverFlip to resume."})
    self.restore=button(UIParent,"ForeverFlip",0,0,142,38,function() UI:Show() end,true)
    self.restore:ClearAllPoints()
    self.restore:SetPoint("TOP",UIParent,"TOP",0,-36)
    self.restore:SetFrameStrata("DIALOG")
    self.restore:Hide()
    button(f,"X",1322,-13,28,30,function() f:Hide() end)
    local discover=CreateFrame("Frame",nil,f)
    discover:SetAllPoints(f)
    self.discover=discover

    self.fullButton=button(discover,"Full scan",15,-148,225,56,function()
        if FF:IsScanning() then FF:StopScan()
        elseif UI:Apply() then FF:StartScan("full") end
    end,true)
    tooltip(self.fullButton,"Full scan",{"Checks all supported categories in one snapshot.","The server limits how often you can scan."})
    self.scanLabel=text(discover,"",15,-211,225,13,C.muted,"CENTER")

    self.bestMetric=metric(discover,260,-148,245,"Best est. profit","-",C.green,"Profit")
    self.countMetric=metric(discover,518,-148,245,"Matching flips","0",C.text,"Tag")
    self.goldMetric=metric(discover,776,-148,245,"Available gold",money(GetMoney()),C.goldBright,"Gold")

    local s=FF.settings
    self.budget=edit(discover,"Max spend / flip",15,-276,190,M.MoneyInput(s.maxSpend),
        {"Maximum total cost of one flip.","Examples: 2g, 50s, 1g 25s. A bare number means gold."})
    self.profit=edit(discover,"Minimum profit",220,-276,180,M.MoneyInput(s.minProfit),
        {"Minimum estimated total net profit.","Examples: 50s, 2g, 1g 25s. A bare number means silver."})
    self.minSold=edit(discover,"Min sold / day",415,-276,175,s.minSold or 0,
        {"AH flips only. Vendor sales do not depend on demand.","Enter 0 to allow unknown sales data, or e.g. 10 to require at least 10 estimated sales per day."})
    self.maxQty=edit(discover,"Max quantity",605,-276,176,s.maxQuantity or 0,
        {"Hide flips above this quantity. Use 0 for no limit."})
    button(discover,"Apply filters",796,-274,225,42,function() UI:Apply() end,true)
    self.demandStatus=text(discover,"",15,-323,735,12,C.muted)
    self.scanScope=text(discover,"",760,-323,255,12,C.muted,"RIGHT")

    local settingsPanel=panel(f,719,-88,330,141,C.surface,C.gold,"Ornate")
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

    -- Dedicated table and dedicated review panel: never cover the buttons
    -- or hide live result columns behind the purchase confirmation.
    local tablePane=panel(discover,15,-342,1006,437,C.root,C.line,"Table")
    local columns={
        {label="Item", x=10, w=303, key="name"},
        {label="Qty", x=320, w=60, key="units"},
        {label="Total cost", x=380, w=139, key="cost"},
        {label="Sell each", x=519, w=135, key="sell"},
        {label="Est. profit", x=654, w=140, key="net"},
        {label="Score", x=794, w=106, key="flipScore"},
    }
    self.columns=columns
    local header=panel(tablePane,1,-1,1004,44,C.surface,nil,"Card")
    for j,col in ipairs(columns) do
        if j>1 then columnRule(header,col.x-9,44,true) end
        local current=col
        local h=CreateFrame("Button",nil,header)
        h:SetSize(current.w-3,42)
        h:SetPoint("TOPLEFT",header,"TOPLEFT",current.x,-1)
        h.label=text(h,current.label,0,-12,current.w-13,15,C.muted)
        h:SetScript("OnClick",function() UI:SortBy(current.key) end)
        h:SetScript("OnEnter",function(self) self.label:SetTextColor(unpack(C.goldBright)) end)
        h:SetScript("OnLeave",function() UI:UpdateSortHeaders() end)
        if current.key=="units" then tooltip(h,"Quantity",{"Units in this flip. Set Max quantity to hide larger flips."}) end
        if current.key=="flipScore" then tooltip(h,"Safety score (0-100)",{
            "Vendor flips have no AH score and appear first in descending score order.",
            "Demand & competition 40p | Margin 25p | Price stability 20p | Sales reliability 15p.",
            "80+ Strong | 65-79 Promising | 40-64 Caution | 0-39 High risk.",
            "Unknown means there is not enough recent sales data. The score is not a guarantee."
        }) end
        current.button=h
    end
    self.rows={}
    for i=1,VISIBLE do
        local row=CreateFrame("Button",nil,tablePane)
        row:SetPoint("TOPLEFT",tablePane,"TOPLEFT",2,-47-(i-1)*54)
        row:SetSize(983,52)
        local bg=row:CreateTexture(nil,"BACKGROUND",nil,0)
        bg:SetAllPoints();bg:SetColorTexture(unpack(i%2==0 and C.rowAlt or C.row))
        skin(row,"ButtonSelected",10,0.82);skinVisible(row,false)
        local hi=row:CreateTexture(nil,"HIGHLIGHT")
        hi:SetAllPoints();hi:SetColorTexture(unpack(C.hover))
        divider(row,8,-51,967):SetColorTexture(.24,.29,.21,.65)
        local iconFrame=artwork(row,"ButtonDark",8,-5,43,43)
        row.icon=row:CreateTexture(nil,"ARTWORK",nil,1)
        row.icon:SetSize(37,37)
        row.icon:SetPoint("TOPLEFT",row,"TOPLEFT",11,-8)
        row.icon:SetTexCoord(.07,.93,.07,.93)
        row.itemName=text(row,"",58,-8,245,15,C.text)
        row.detail=text(row,"",58,-29,245,12,C.muted)
        row.pastProfit=text(row,"Past profit",215,-29,88,12,C.green,"RIGHT",true)
        row.cells={}
        for j=2,#columns do
            local col=columns[j]
            columnRule(row,col.x-10,52)
            row.cells[j]=text(row,"",col.x-1,-10,col.w-15,j==#columns and 18 or 15,C.text,"LEFT",j==#columns)
        end
        row.costEach=text(row,"",379,-30,124,12,C.muted)
        row.scoreLabel=text(row,"",793,-30,91,12,C.muted)
        row.cells[5]:SetTextColor(unpack(C.green))
        local function open(direct)
            local r=row.result
            if not r then return end
            UI:HideTradeTooltip()
            if FF.Buy then UI:OpenReview(r,direct and not r.overLimit) else FF:Print("Purchase review unavailable.") end
        end
        row.reviewButton=button(row,"Buy",899,-9,77,34,function() open(true) end)
        row:SetScript("OnEnter",function(self) UI:ShowTradeTooltip(self) end)
        row:SetScript("OnLeave",function() UI:HideTradeTooltip() end)
        row:SetScript("OnClick",function() open(false) end)
        self.rows[i]=row
    end
    self.discoverScroll=listScroll(tablePane,988,-47,376,self.rows,function() UI:Render() end)
    self.empty=text(tablePane,"",24,-140,958,16,C.muted,"CENTER")
    self.empty:SetWordWrap(true);self.empty:SetHeight(70)
    self.pageLabel=text(discover,"",1130,-811,95,14,C.muted,"CENTER")
    self.prevButton=button(discover,"Prev",1040,-800,82,35,function()
        UI.page=math.max(1,(UI.page or 1)-1);UI:Render()
    end)
    self.nextButton=button(discover,"Next",1230,-800,115,35,function()
        UI.page=math.min(UI.pages or 1,(UI.page or 1)+1);UI:Render()
    end)
    divider(f,16,-791,1328):SetColorTexture(.26,.30,.23,.75)
    text(f,"0.9.0-alpha",29,-810,260,14,C.muted)
    self:BuildReview(discover)
    self:BuildLedger(f)
    self:BuildProfit(f)
    self:SwitchTab("discover")
    self.page = 1
    local elapsed,watchElapsed = 0,0
    f:SetScript("OnUpdate", function(_, dt)
        if UI.hoverRow then UI:UpdateTradeTooltipMode() end
        elapsed = elapsed + dt
        watchElapsed=watchElapsed+dt
        if elapsed >= 1 then
            elapsed=0; UI:UpdateScanButton()
            if UI.vendorDirty and UI.page==1 and UI.discoverScroll.offset==0 and UI.currentTab=="discover" and not FF:IsScanning()
                and not UI.hoverRow and not (FF.Buy and FF.Buy.active) then
                UI:Refresh(false,true)
            end
        end
        if watchElapsed>=30 then
            watchElapsed=0
            if UI.currentTab=="ledger" then UI:RefreshLedger() end
        end
    end)
    f:SetScript("OnHide", function()
        UI.settingsPanel:Hide(); UI:HideTradeTooltip(); if not UI.handoffHide then UI:CloseReview() end; if UI.ledgerDetail then UI.ledgerDetail:Hide() end
    end)
    f:Hide()
end

function UI:Apply()
    local budget = M.ParseMoney(self.budget:GetText(), "g")
    local profit = M.ParseMoney(self.profit:GetText(), "s")
    local input=self.maxQty:GetText():gsub("%s","")
    local maximum=tonumber(input=="" and "0" or input)
    if not maximum or maximum<0 or maximum>1000000000 or maximum%1~=0 then
        FF:Print("Max quantity must be a whole number. Use 0 for no limit.")
        return false
    end
    local minSold = tonumber((self.minSold:GetText():gsub(",", ".")))
    if not budget or not profit or not minSold or minSold<0 or minSold>1000000000 or minSold~=minSold then
        FF:Print("Enter amounts like 1g 25s, 50s or 2g. Minimum sold/day must be a non-negative number.")
        return false
    end
    local s = FF.settings
    s.maxQuantity=maximum
    self.maxQty:SetText(tostring(maximum)); self.maxQty:ClearFocus()
    s.minProfit, s.maxSpend, s.minSold = profit, budget, minSold
    self.minSold:SetText(tostring(minSold))
    self.minSold:ClearFocus()
    self.profit:SetText(M.MoneyInput(s.minProfit))
    self.budget:SetText(M.MoneyInput(s.maxSpend))
    self.profit:ClearFocus()
    self.budget:ClearFocus()
    self:Refresh(true)
    return true
end

function UI:UpdateScanButton()
    if not self.fullButton then return end
    local remaining=FF.GetScanCooldown and FF:GetScanCooldown() or 0
    local latest=FF.market and FF.market.latest
    if FF:IsScanning() then
        self.fullButton:SetText("Stop scan")
        self.fullButton:Enable()
        self.scanLabel:SetTextColor(unpack(C.muted))
        self.scanLabel:SetText("Scanning...")
    else
        if remaining>0 then
            self.fullButton:SetText(string.format("Full scan in %d:%02d",math.floor(remaining/60),remaining%60))
            self.fullButton:Disable()
        else self.fullButton:SetText("Full scan"); self.fullButton:Enable() end
        local age=latest and math.max(0,math.floor((time()-latest.at)/60))
        local tone=not age and C.muted or (age<15 and C.green or (age<30 and C.warning or C.risk))
        self.scanLabel:SetTextColor(unpack(tone))
        self.scanLabel:SetText(age and ("Last scan "..age.." min ago") or "No scan yet")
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
    self.discoverScroll.offset=0
    self:UpdateSortHeaders()
    self:Render()
end

function UI:Refresh(reset,background)
    if not self.frame then return end
    self.vendorDirty=nil
    self.marketName:SetText(FF.marketKey or "Choose your market in Settings")
    local s = FF.settings
    s.categories,s.category=nil,nil
    self.demandStatus:SetText(FF.Demand and FF.Demand:Status(FF.marketKey,time()) or "No sales data")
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
    if self.liveSnapshot~=latest then self.liveSnapshot,self.liveRows=latest,{} end
    self.results,self.smartCaution = M.Find(FF.market, s, available, background,self.liveRows)
    self:RankResults(reset)
    self:UpdateScanButton()
    if self.ledgerPanel then self:RefreshLedger() end
end

-- Keep live reviews separate from saved full scans and price history.
function UI:LiveReview(op,rows,plan)
    if not self.frame or not FF.market or not FF.market.latest or self.liveSnapshot~=FF.market.latest or not self.liveRows then return end
    local entry={op=op,rows=rows,at=time()}
    self.liveRows[op.id]=entry
    for i,r in ipairs(self.results) do
        if r.id==op.id then table.remove(self.results,i); break end
    end
    local r=M.LiveResult(entry,FF.settings,GetMoney(),plan,true)
    if r then self.results[#self.results+1]=r end
    self.smartCaution=0
    for _,v in ipairs(self.results) do if v.overLimit then self.smartCaution=self.smartCaution+1 end end
    self.scanScope:SetText("Live prices checked")
    self:RankResults(false)
end

function UI:RankResults(reset)
    local s,available=FF.settings,GetMoney()
    if (self.smartCaution or 0)>0 then
        self.scanScope:SetText(self.smartCaution.." need quantity review")
    end
    local best = 0
    for _, r in ipairs(self.results) do if r.net > best then best = r.net end end
    self.bestMetric:SetText(best > 0 and ("+" .. money(best)) or "-")
    self.countMetric:SetText(tostring(#self.results))
    self.goldMetric:SetText(money(available))
    M.Sort(self.results, s.sortKey, s.sortAscending)
    if reset then self.page=1; self.discoverScroll.offset=0 end
    self:UpdateSortHeaders()
    self:Render()
end

function UI:Render()
    self:HideTradeTooltip()
    local results = self.results or {}
    local first
    self.page,self.pages,first=self.discoverScroll:Window(#results,self.page,self.pageLabel,self.prevButton,self.nextButton)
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
            row.cells[2]:SetTextColor(unpack(r.overLimit and C.warning or C.text))
            row.reviewButton:SetText(r.overLimit and "Review" or "Buy")
            row.cells[3]:SetText(money(r.cost))
            row.costEach:SetText(money(r.buy) .. (r.low and r.low~=r.buy and " max" or " each"))
            row.cells[4]:SetText(money(r.sell))
            row.cells[5]:SetText("+" .. money(r.net))
            local score,label,tone=FF.Demand.ScorePresentation(r)
            row.cells[6]:SetText(score~="-" and score.."/100" or "-")
            row.cells[6]:SetTextColor(unpack(C[tone] or C.muted))
            row.scoreLabel:SetText(label)
            row.scoreLabel:SetTextColor(unpack(C[tone] or C.muted))
            local selected=self.reviewOp and self.reviewOp.id==r.id
            skinVisible(row,not not selected)
            row.reviewButton.ffSelected=not not selected
            refreshButton(row.reviewButton)
            row:Show()
        else
            row:Hide()
        end
    end
    if #results == 0 then
        local latest = FF.market and FF.market.latest
        local message=FF.marketIssue or (latest and "No matches. Check your filters or run a new full scan."
            or "Open the Auction House and click Full scan.")
        self.empty:SetText(message)
        self.empty:Show()
    else self.empty:Hide() end
end

function UI:Show()
    if self.nativeGuard and self.nativeGuard:IsShown() then
        self.nativeGuard:Hide()
        if FF.Buy and FF.Buy.active then FF.Buy:Cancel() end
    end
    self:Build()
    self.restore:Hide()
    local resume=self.minimized
    self.minimized=nil
    if FF.MailTracker then FF.MailTracker:Process() end
    self:Refresh(not resume)
    self.frame:SetFrameLevel(150)
    self.frame:Show()
    if FF.character and not M.IsRuleset(FF.character.ruleset) then self.settingsPanel:Show()
    else self.settingsPanel:Hide() end
    if FF.marketIssue then self:SetStatus(FF.marketIssue)
    elseif FF.status then self:SetStatus(FF.status)
    elseif FF.market and FF.market.latest then
        if FF.market.latest.scope ~= "all" then
            self:SetStatus("Saved partial scan. Click Full scan to check all supported items.")
        else
            self:SetStatus("Saved scan loaded. Verify live prices before buying.")
        end
    else self:SetStatus("Ready to scan.") end
end

local itemEvents = CreateFrame("Frame")
itemEvents:RegisterEvent("ITEM_DATA_LOAD_RESULT")
itemEvents:SetScript("OnEvent", function(_, event, id, success)
    if M.vendorPending[id] then
        M.vendorPending[id]=nil
        local latest=FF.market and FF.market.latest
        -- Capture only this arrival. Re-querying every item on each event
        -- can evict other prices and start another load/refresh cycle.
        if success and latest and latest.book[id] and M.UpdateVendorQuote(latest,id,true) then
            UI.vendorDirty=true
        end
        if success and UI.ledgerSelected and UI.ledgerSelected.itemID==id and UI.ledgerDetail and UI.ledgerDetail:IsShown() then
            UI:RefreshLedgerDetail()
        end
    end
    if not UI.rows or not success then return end
    for _, row in ipairs(UI.rows) do
        if row.result and row.result.id == id then UI:UpdateRowItem(row, false) end
    end
end)

-- Compact purchase review: a row click NEVER spends gold. Explicit button
-- clicks request the quote or purchase exactly the verified single stack.
function UI:BuildReview(parent)
    local p=panel(parent,1040,-166,305,575,C.surface,C.gold,"Ornate")
    self.reviewPanel=p
    p:EnableMouse(true)
    text(p,"Review purchase",17,-16,247,21,C.goldBright,"LEFT",true)
    button(p,"X",266,-11,25,29,function() UI:CloseReview() end)
    divider(p,17,-52,271)
    self.reviewIconFrame=artwork(p,"ButtonDark",17,-65,53,53)
    self.reviewIcon=p:CreateTexture(nil,"ARTWORK",nil,1)
    self.reviewIcon:SetSize(45,45);self.reviewIcon:SetPoint("TOPLEFT",p,"TOPLEFT",21,-69)
    self.reviewIcon:SetTexCoord(.07,.93,.07,.93)
    self.reviewName=text(p,"Select an item",81,-67,207,18,C.goldBright,"LEFT",true)
    self.reviewName:SetWordWrap(true);self.reviewName:SetHeight(43)
    self.reviewMeta=text(p,"",81,-112,205,13,C.muted)
    divider(p,17,-137,271)
    self.reviewQty=tooltipValue(p,"At scan price",-150)
    divider(p,17,-180,271):SetColorTexture(.38,.34,.23,.55)
    self.reviewBuyQty=tooltipValue(p,"Buy quantity",-189,C.goldBright)
    divider(p,17,-219,271):SetColorTexture(.38,.34,.23,.55)
    self.reviewCap=tooltipValue(p,"Max price each",-228)
    divider(p,17,-258,271):SetColorTexture(.38,.34,.23,.55)
    self.reviewCost=tooltipValue(p,"Total cost",-267)
    divider(p,17,-297,271):SetColorTexture(.38,.34,.23,.55)
    self.reviewSell=tooltipValue(p,"Suggested sell each",-306)
    divider(p,17,-336,271):SetColorTexture(.38,.34,.23,.55)
    self.reviewNet=tooltipValue(p,"Estimated profit",-345,C.green)
    divider(p,17,-379,271)
    self.reviewStatus=text(p,"",17,-390,271,15,C.muted)
    self.reviewStatus:SetWordWrap(true);self.reviewStatus:SetHeight(59)
    self.reviewNote=text(p,"",17,-453,271,13,C.muted)
    self.reviewNote:SetWordWrap(true);self.reviewNote:SetHeight(52)
    self.reviewAction=button(p,"Check live prices",17,-514,271,44,function()
        if not FF.Buy then return end
        if FF.Buy.active then FF.Buy:Action()
        elseif UI.reviewOp then FF.Buy:Start(UI.reviewOp) end
    end,true)
    self:RefreshReview()
end
function UI:OpenReview(op,direct)
    if FF.Buy.active and FF.Buy.active.phase=="native" then
        op=FF.Buy.active.op
        self.reviewOp=op;self:RefreshReview();self:Render();return
    end
    self.reviewOp=op
    FF.Buy:Start(op,direct)
    self:RefreshReview()
    self:Render()
end
function UI:CloseReview()
    self.reviewOp=nil
    if FF.Buy and FF.Buy.active and FF.Buy.active.phase~="native" then FF.Buy:Cancel() end
    if self.reviewPanel then self:RefreshReview() end
    if self.rows and self.page then self:Render() end
end
function UI:RefreshReview()
    local b=FF.Buy
    if not self.reviewPanel then return end
    local op=self.reviewOp
    local s=b and b.active
    if not op or not b then
        self.reviewName:SetText("Select an item")
        self.reviewMeta:SetText("")
        self.reviewIconFrame:Hide();self.reviewIcon:Hide()
        self.reviewQty:SetText("-");self.reviewBuyQty:SetText("-");self.reviewCap:SetText("-");self.reviewCost:SetText("-")
        self.reviewSell:SetText("-");self.reviewNet:SetText("-")
        self.reviewStatus:SetText("Click a row to review, or Buy to prepare the native purchase.")
        self.reviewStatus:SetTextColor(unpack(C.muted))
        self.reviewNote:SetText("")
        self.reviewAction:SetText("Check live prices");self.reviewAction:Disable()
        return
    end
    local name,icon=self:ResolveItem(op,true)
    self.reviewName:SetText(name or "")
    local p=s and s.plan
    local d=op.demand
    local outlook,tone=FF.Demand.Presentation(op)
    if p and d and d.avg and d.daily>0 then
        if p.sell>d.avg*1.25 then outlook,tone="High sell price","warning"
        elseif d.priceRisk then outlook,tone="Check sell price","gold" end
    end
    local overLimit=p and p.overLimit or (not p and op.overLimit)
    if overLimit then outlook,tone="High quantity risk","warning" end
    self.reviewMeta:SetText(op.vendor and "VENDOR  |  No AH fee" or ((op.category or "").." | "..outlook))
    self.reviewMeta:SetTextColor(unpack(C[tone] or C.muted))
    self.reviewIcon:SetTexture(icon);self.reviewIconFrame:Show();self.reviewIcon:Show()
    self.reviewStatus:SetText(b.message or "")
    self.reviewStatus:SetTextColor(unpack(overLimit and C.warning or (s and s.phase=="review" and C.green) or (not s and b.observation and {1,.56,.42,1} or C.muted)))
    local q=s and s.quote
    local observation=b.op and b.op.id==op.id and b.observation
    self.reviewQty:SetText(observation and (observation.available.." units") or (s and "Checking..." or "Unavailable"))
    self.reviewBuyQty:SetText(p and (p.qty.." units") or (observation and "0" or "-"))
    self.reviewCap:SetText(money(p and p.cap or op.buy))
    self.reviewCost:SetText(p and money(q and q.total or p.cost) or "-")
    self.reviewSell:SetText(p and money(p.sell) or "-")
    self.reviewNet:SetText(p and ("+"..money(q and p.proceeds-q.total or p.net)) or "-")
    if s and s.phase=="review" then
        local stack=s.kind=="item" and p.stacks[1]
        local qty=stack and stack.qty or p.qty
        self.reviewNote:SetText(stack and ("Next buy: "..stack.qty.." for "..money(stack.total)..". Profit assumes whole plan bought. Confirm in WoW.")
            or "Opens WoW's buy panel and fills the verified quantity. You confirm there.")
        if op.vendor then self.reviewNote:SetText("Sell to an NPC for "..money(p.sell).." each. Confirm the purchase in WoW.") end
        if p.smartLimit then
            local note=(stack and ("Next stack: "..stack.qty.." for "..money(stack.total)..". ") or "").."Recommended: "..p.smartLimit.." units."
            if p.overLimit then note=note.." This plan may sell slowly." else note=note.." Confirm in WoW." end
            self.reviewNote:SetText(note)
        end
        self.reviewAction:SetText(p.overLimit and ("Open AH anyway - "..qty) or ("Open AH - "..qty.." units"))
        self.reviewAction:Enable()
    elseif s then
        self.reviewNote:SetText("Keep the Auction House open.")
        self.reviewAction:SetText("Waiting...")
        self.reviewAction:Disable()
    else
        if observation then
            if (observation.possibleSold or 0)>0 then
                self.reviewNote:SetText("Possibly sold: "..observation.possibleSold.." at the lowest price. Cancellations are possible.")
            elseif observation.smartLimit then
                self.reviewNote:SetText("Recommended: "..observation.smartLimit.." units. Budget: "..money(observation.budget)..".")
            else self.reviewNote:SetText("Live stock: "..money(observation.availableCost).." at scan price. Budget: "..money(observation.budget)..".") end
        else self.reviewNote:SetText("WoW requires its own purchase confirmation.") end
        self.reviewAction:SetText("Check live prices again")
        self.reviewAction:Enable()
    end
end

-- An independent read-only companion beside the native AH window. It does
-- not sit over the protected buy button or modify the native confirmation.
function UI:BuildNativeGuard()
    if self.nativeGuard then return end
    local h=AuctionHouseFrame or AuctionFrame
    if not h then return end
    local p=CreateFrame("Frame","ForeverFlipNativeGuard",UIParent,"BackdropTemplate")
    p:SetSize(330,226);p:SetPoint("TOPLEFT",h,"TOPRIGHT",8,0)
    p:SetFrameStrata("DIALOG");p:SetFrameLevel(170);p:SetClampedToScreen(true)
    p:EnableMouse(true);p:SetMovable(true);p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart",p.StartMoving);p:SetScript("OnDragStop",p.StopMovingOrSizing)
    surface(p,C.surface,C.gold,"Ornate")
    self.nativeGuard=p
    text(p,"ForeverFlip · Buy check",16,-12,288,19,C.goldBright,"LEFT",true)
    button(p,"X",298,-9,23,26,function() p:Hide(); FF.Buy:Cancel() end)
    divider(p,15,-42,300)
    self.nativeName=text(p,"",16,-50,298,16,C.text)
    self.nativeQuantity=text(p,"",16,-77,298,15,C.goldBright)
    self.nativeCost=text(p,"",16,-98,298,15,C.goldBright)
    self.nativeProfit=text(p,"",16,-119,298,15,C.green)
    self.nativeStatus=text(p,"",16,-144,298,13,C.muted)
    self.nativeStatus:SetWordWrap(true);self.nativeStatus:SetHeight(46)
    button(p,"Back to ForeverFlip",15,-193,300,27,function()
        local op=FF.Buy.op
        p:Hide();FF.Buy:Cancel();UI:Show()
        if op then UI:OpenReview(op) end
    end)
    p:Hide()
end
function UI:ShowNativeGuard()
    self:BuildNativeGuard()
    if not self.nativeGuard then return end
    self.nativeGuard:Show()
    self:RefreshNativeGuard()
    self.handoffHide=true
    self.frame:Hide()
    self.handoffHide=false
end
function UI:RefreshNativeGuard()
    local g=self.nativeGuard
    if not g or not g:IsShown() then return end
    local b=FF.Buy
    local p=b and b.nativeSummary
    if p then
        self.nativeName:SetText(M.DisplayName(p.op.name,p.op.id))
        self.nativeQuantity:SetText(p.qty.." units · max "..money(p.cap).." each")
        self.nativeCost:SetText("Exact total: "..money(p.cost))
        self.nativeProfit:SetText((p.op.vendor and "Vendor profit: +" or "Estimated profit: +")..money(p.net))
        self.nativeProfit:SetTextColor(unpack(p.overLimit and C.warning or C.green))
    else
        self.nativeName:SetText(b and b.message and b.message:find("^Bought") and "Purchase completed" or "No verified purchase")
        self.nativeQuantity:SetText("");self.nativeCost:SetText("");self.nativeProfit:SetText("")
    end
    local ok=b and b.active and not b.active.badQuote
    local warning=ok and p and p.overLimit
    local message=b and b.message or ""
    if warning and not message:find("High quantity risk",1,true) then message="High quantity risk. "..message end
    self.nativeStatus:SetText(message)
    self.nativeStatus:SetTextColor(unpack(warning and C.warning or (ok and C.goldBright) or (b and b.message and b.message:find("^Bought") and C.green or {1,.42,.32,1})))
    if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) and not (AuctionFrame and AuctionFrame:IsShown()) then g:Hide() end
end

local function signedMoney(n)
    if n==nil then return "-" end
    return (n>=0 and "+" or "-")..money(math.abs(n))
end
local function ledgerProfit(g)
    if not g then return "-",C.text end
    if (g.depositReview or 0)>0 then
        return g.profit==0 and "Fee unknown" or signedMoney(g.profit).." *",C.warning
    end
    return signedMoney(g.profit),g.profit<0 and C.warning or C.green
end
function UI:BuildProfit(parent)
    local pane=panel(parent,15,-149,1330,630,C.root,C.line,"Table")
    self.profitPanel=pane
    self.profitDays=30
    self.profitTotal=metric(pane,16,-14,392,"Net profit in period","-",C.green,"Profit")
    self.profitUnits=metric(pane,424,-14,342,"Units sold","0",C.text,"Tag")
    self.profitAll=metric(pane,782,-14,532,"All-time profit","-",C.goldBright,"Gold")
    self.profitPage=0
    self.profitModes={}
    for i,key in ipairs({"Daily","Cumulative"}) do
        local mode=key
        self.profitModes[mode]=button(pane,mode,17+(i-1)*147,-115,139,38,function()
            UI.profitMode=mode
            UI:RefreshProfit()
        end)
    end
    self.profitMode="Daily"
    self.older=button(pane,"< Older",345,-115,104,38,function()
        UI.profitPage=UI.profitPage+1; UI:RefreshProfit()
    end)
    self.pageDates=text(pane,"",453,-125,302,15,C.muted,"CENTER")
    self.newer=button(pane,"Newer >",760,-115,104,38,function()
        UI.profitPage=UI.profitPage-1; UI:RefreshProfit()
    end)
    self.periodButtons={}
    for i,n in ipairs({7,30,0}) do
        local days=n
        local b=button(pane,n==0 and "All time" or n.." days",936+(i-1)*127,-115,119,38,function()
            UI.profitDays=days; UI.profitPage=0; UI:RefreshProfit()
        end)
        self.periodButtons[n]=b
    end
    local plot=panel(pane,17,-169,1296,416,C.surface,C.line,"Card")
    self.plot=plot
    plot.lines,plot.dots,plot.labels,plot.axis={},{},{},{}
    for i=0,4 do
        divider(plot,155,-35-i*82,1100):SetColorTexture(.38,.43,.34,.32)
        plot.axis[i]=text(plot,"",8,-25-i*82,132,14,C.muted,"RIGHT")
    end
    plot.zero=divider(plot,155,0,1100)
    for i=1,7 do plot.labels[i]=text(plot,"",0,0,76,13,C.muted,"CENTER") end
    plot.empty=text(plot,"No sales or fees recorded for this period.",200,-175,900,20,C.muted,"CENTER")
    self.profitHint=text(pane,"",32,-595,1260,15,C.muted)
    pane:Hide()
end

local function chartDate(at)
    return date and date("%d %b",at) or tostring(math.floor(at/86400))
end
function UI:RefreshProfit()
    local l=FF.Ledger
    if not l or not self.plot then return end
    local days,plot=self.profitDays,self.plot
    local series=l:ProfitSeries(time(),days>0 and days or nil)
    self.profitTotal:SetText(signedMoney(series.total))
    self.profitTotal:SetTextColor(unpack(series.total>=0 and C.green or C.risk))
    self.profitUnits:SetText(tostring(series.qty))
    self.profitAll:SetText(signedMoney(l:Stats().realized))
    for n,b in pairs(self.periodButtons) do b.ffSelected=n==days;refreshButton(b) end
    local daily=self.profitMode=="Daily"
    for mode,b in pairs(self.profitModes) do b.ffSelected=mode==self.profitMode; refreshButton(b) end
    self.profitHint:SetText((daily and "Daily net" or "Running net for the selected period")..
        " after costs and lost fees. Local dates by ledger entry. Hover for details.")
    -- Limit frame count without merging older days into multi-day bars.
    local pages=math.ceil(#series/60)
    self.profitPage=math.max(0,math.min(pages-1,self.profitPage))
    local last=#series-self.profitPage*60
    local first=math.max(1,last-59)
    if pages>1 then
        self.older:Show(); self.newer:Show()
        if first>1 then self.older:Enable() else self.older:Disable() end
        if last<#series then self.newer:Enable() else self.newer:Disable() end
    else self.older:Hide(); self.newer:Hide() end
    local function stamp(at) return date and date("%d %b %Y",at) or chartDate(at) end
    self.pageDates:SetText(stamp(series[first].at).."  -  "..stamp(series[last].at))
    local opening=first>1 and series[first-1].value or 0
    local low,high=0,0
    if not daily then low,high=math.min(0,opening),math.max(0,opening) end
    for i=first,last do
        local v=daily and series[i].change or series[i].value
        low,high=math.min(low,v),math.max(high,v)
    end
    if low==high then low,high=-1,1 end
    local function y(value) return -35-328*(high-value)/(high-low) end
    plot.zero:ClearAllPoints(); plot.zero:SetPoint("TOPLEFT",plot,"TOPLEFT",155,y(0))
    for i=0,4 do
        local value=math.floor(high-(high-low)*i/4+.5)
        plot.axis[i]:SetText((value<0 and "-" or "")..money(math.abs(value)))
    end
    for _,line in ipairs(plot.lines) do line:Hide() end
    for _,dot in ipairs(plot.dots) do dot:Hide() end
    for _,label in ipairs(plot.labels) do label:Hide() end
    if series.count==0 then plot.empty:Show(); return end
    plot.empty:Hide()
    local n=last-first+1
    local step=1100/n
    local function center(i) return 155+step*(i-.5) end
    local prevX,prevY=155,y(opening)
    for i=1,n do
        local point=series[first+i-1]
        local x=center(i)
        local dot=plot.dots[i]
        if not dot then
            dot=CreateFrame("Frame",nil,plot)
            dot:EnableMouse(true)
            dot.mark=dot:CreateTexture(nil,"OVERLAY")
            dot:SetScript("OnEnter",function(self)
                GameTooltip:SetOwner(self,"ANCHOR_TOP"); GameTooltip:SetText(self.stamp)
                GameTooltip:AddLine("Daily net   "..signedMoney(self.day.change))
                GameTooltip:AddLine("Units sold   "..self.day.qty)
                if self.cumulative then GameTooltip:AddLine("Running net   "..signedMoney(self.day.value)) end
                GameTooltip:Show()
            end)
            dot:SetScript("OnLeave",function() GameTooltip:Hide() end)
            plot.dots[i]=dot
        end
        dot.day,dot.stamp,dot.cumulative=point,stamp(point.at),not daily
        dot:ClearAllPoints()
        dot:SetSize(step,328)
        dot:SetPoint("TOP",plot,"TOPLEFT",x,-35)
        local mark=dot.mark
        mark:ClearAllPoints()
        if daily then
            local top=math.max(y(point.change),y(0))
            mark:SetPoint("TOP",dot,"TOP",0,top+35)
            mark:SetSize(math.min(78,step*.73),math.max(1,math.abs(y(point.change)-y(0))))
            mark:SetColorTexture(unpack(point.change<0 and C.risk or C.green))
            if point.change==0 then mark:Hide() else mark:Show() end
        else
            local line=plot.lines[i] or plot:CreateLine(nil,"ARTWORK")
            plot.lines[i]=line
            line:SetThickness(3)
            line:SetColorTexture(unpack(point.change<0 and C.risk or C.green))
            line:SetStartPoint("TOPLEFT",plot,prevX,prevY)
            line:SetEndPoint("TOPLEFT",plot,x,y(point.value))
            line:Show()
            prevX,prevY=x,y(point.value)
            mark:SetSize(6,6); mark:SetPoint("CENTER",dot,"TOP",0,y(point.value)+35)
            mark:SetColorTexture(unpack(C.goldBright)); mark:Show()
        end
        dot:Show()
    end
    local divisions=math.min(6,n-1)
    for i=0,divisions do
        local label=plot.labels[i+1]
        local index=1+math.floor((n-1)*i/math.max(1,divisions)+.5)
        label:ClearAllPoints();label:SetPoint("TOP",plot,"TOPLEFT",center(index),-381)
        label:SetText(chartDate(series[first+index-1].at));label:Show()
    end
end

function UI:SwitchTab(tab)
    self.currentTab=tab
    self.discoverTab.ffSelected=tab=="discover"
    self.ledgerTab.ffSelected=tab=="ledger"
    self.profitTab.ffSelected=tab=="profit"
    refreshButton(self.discoverTab); refreshButton(self.ledgerTab); refreshButton(self.profitTab)
    if self.profitPanel then self.profitPanel:Hide() end
    if self.recovery then self.recovery:Hide() end
    if tab=="ledger" then
        self:CloseReview()
        self:HideTradeTooltip()
        self.discover:Hide()
        if self.ledgerPanel then
            self.ledgerPanel:Show()
            if FF.Ledger and ((AuctionHouseFrame and AuctionHouseFrame:IsShown()) or
                (AuctionFrame and AuctionFrame:IsShown())) then FF.Ledger:SyncOwned(false) end
            if FF.MailTracker then FF.MailTracker:Process() end
            self:RefreshLedger()
        end
    else
        if self.ledgerPanel then self.ledgerPanel:Hide() end
        if self.ledgerDetail then self.ledgerDetail:Hide() end
        if tab=="profit" then
            self:CloseReview(); self:HideTradeTooltip(); self.discover:Hide()
            self.profitPanel:Show(); self:RefreshProfit()
        else self.discover:Show() end
    end
end

-- Recovery is opt-in. Ordinary owned listings never become purchases
-- merely because they appear in the auction house.
local function listingText(id,qty,total)
    local each=total and money(math.floor(total/qty)) or "?"
    return "#"..id.."  |  "..qty.." x "..each.."  |  "..(total and money(total) or "?").." total"
end
function UI:BuildPurchaseRecovery(pane)
    local box=panel(pane,415,-115,500,370,C.root,C.gold,"Ornate")
    self.recovery=box
    box:SetFrameLevel(pane:GetFrameLevel()+50); box:EnableMouse(true)
    text(box,"Add purchase",18,-16,460,20,C.goldBright)
    local item=edit(box,"Item ID or drag from bags",18,-80,260,"",{"Select a listing, enter an item ID or drag an item here."})
    local name=text(box,"",18,-128,460,16,C.goldBright)
    local qty=edit(box,"Quantity",18,-190,130,"1",{"How many units did you buy?"})
    local paid=edit(box,"Total paid (g)",165,-190,310,"",{"Total purchase cost for all units. Include s or c for silver or copper."})
    local info=text(box,"",18,-237,460,14,C.muted)
    info:SetWordWrap(true); info:SetHeight(58)
    self.recoveryItem,self.recoveryQty,self.recoveryCost=item,qty,paid
    self.recoveryInfo=info
    local function resolve()
        local id=tonumber(item:GetText())
        if not id or id<1 or id%1~=0 or id>2147483647 then return end
        local op={id=id}
        local display,_,ready=UI:ResolveItem(op,true)
        name:SetText(display)
        if ready then return op end
    end
    local selected
    local function selectItem(id,n)
        selected=nil
        item:SetText(id and tostring(id) or "")
        qty:SetText(tostring(n or 1)); paid:SetText("")
        name:SetText(""); resolve()
        info:SetText("Check My Flips first. Enter the original purchase cost for these units, excluding any already recorded.")
    end
    item:SetScript("OnTextChanged",function()
        selected=nil; info:SetText("Enter the original total paid for the purchased units.")
        name:SetText(""); paid:SetText(""); qty:SetText("1"); resolve()
    end)
    item:SetScript("OnReceiveDrag",function()
        local kind,id=GetCursorInfo()
        if kind=="item" and id then ClearCursor(); selectItem(id) end
    end)
    for _,field in ipairs({item,qty,paid}) do field:SetScript("OnEnterPressed",function(e) e:ClearFocus(); resolve() end) end
    local choices,index
    local function nextListing()
        if #choices==0 then return end
        index=index%#choices+1
        local choice=choices[index]
        selectItem(choice.itemID,choice.qty)
        selected=choice
        info:SetText("Link listing "..index.."/"..#choices.."  "..listingText(choice.id,choice.qty,choice.buyout).."\nEnter the original total paid above.")
    end
    self.recoveryNext=button(box,"Next listing",292,-80,183,38,nextListing)
    self.recoverySave=button(box,"Save purchase",18,-306,218,40,function()
        if not box:IsShown() then return end
        local op=resolve()
        local n=tonumber(qty:GetText())
        local cost=M.ParseMoney(paid:GetText(),"g")
        if not op then info:SetText("Check the item ID or wait for the item name to load."); return end
        if not n or n<1 or n%1~=0 or not cost or cost<n then
            info:SetText("Enter the quantity and total paid. Example: 1g 20s 5c."); return
        end
        local l=FF.Ledger
        local d=l:DB()
        if not d then return end
        for _,q in pairs(d.pending) do
            if q.itemID==op.id then info:SetText("Resolve this item's unconfirmed purchase in My Flips first."); return end
        end
        if l:GroupByID(op.id) then
            info:SetText("Already in My Flips. Check Bought and use More options > Add purchase for extra units."); return
        end
        if selected and (op.id~=selected.itemID or n<selected.qty) then
            info:SetText("The selected listing must fit this purchase. Check item and quantity."); return
        end
        local lot=l:AddManualPurchase(op,n,cost,selected)
        if not lot then info:SetText("Listing changed. Refresh listings and select it again."); return end
        if lot then
            box:Hide(); UI.ledgerPage=1; UI.ledgerScroll.offset=0; UI:RefreshLedger(); UI:OpenLedgerDetail(lot,false)
        end
    end,true)
    button(box,"Cancel",253,-306,222,40,function() box:Hide() end)
    box:Hide()
    self.recoverPurchase=button(pane,"Add purchase",18,-582,180,36,function()
        UI.ledgerDetail:Hide()
        local l=FF.Ledger
        local d=l:DB()
        if not d then return end
        local skip={}
        choices,index={},0
        for _,lot in ipairs(d.lots) do skip[lot.itemID]=true end
        for _,q in pairs(d.pending) do skip[q.itemID]=true end
        for _,row in ipairs(d.owned and d.owned.marketKey==FF.marketKey and d.owned.rows or {}) do
            if not skip[row.itemID] and not l:IsIgnoredAuction(row.id) then
                choices[#choices+1]={id=row.id,itemID=row.itemID,qty=row.qty,buyout=row.buyout,marketKey=d.owned.marketKey}
            end
        end
        table.sort(choices,function(a,b) return a.id<b.id end)
        if #choices>1 then UI.recoveryNext:Enable() else UI.recoveryNext:Disable() end
        if #choices>0 then nextListing() else
            selectItem(nil)
            info:SetText("Refresh listings for active auctions, drag an item from your bags or enter its ID.")
        end
        box:Show()
    end)
end
function UI:BuildLedger(parent)
    local pane=panel(parent,15,-149,1330,630,C.root,C.line,"Table")
    self.ledgerPanel=pane
    self.ledgerStats={
        metric(pane,12,-12,316,"Items remaining","0",C.text,"Tag"),
        metric(pane,340,-12,316,"Gold tied up","0s",C.goldBright,"Gold"),
        metric(pane,668,-12,316,"Profit earned","0s",C.green,"Profit"),
        metric(pane,996,-12,322,"Items sold","0",C.text,"Tag"),
    }
    text(pane,"My Flips",18,-115,400,23,C.goldBright,"LEFT",true)
    self.ledgerPending=text(pane,"",340,-120,740,14,C.muted,"RIGHT")
    self.ledgerSync=button(pane,"Refresh listings",1090,-110,228,33,function()
        if FF:IsScanning() or (FF.Buy and FF.Buy.active) then FF:Print("Finish the current AH operation first."); return end
        if C_AuctionHouse and C_AuctionHouse.QueryOwnedAuctions and C_AuctionHouse.IsThrottledMessageSystemReady
            and C_AuctionHouse.IsThrottledMessageSystemReady() and AuctionHouseFrame and AuctionHouseFrame:IsShown() then
            local ok=pcall(C_AuctionHouse.QueryOwnedAuctions,{{sortOrder=0,reverseSort=false}})
            if not ok then FF:Print("Open the Auctions tab to load your listings.") end
        else FF:Print("Open the Auction House Auctions tab to refresh listings.") end
    end)
    local h=panel(pane,12,-151,1306,42,C.surface,nil,"Card")
    local cols={{"Item",14,280},{"Bought",300,75},{"Total cost",378,120},{"Sold",501,65},
        {"Listed",570,72},{"Listed each",646,169},{"Sale income",820,145},{"Profit earned",969,124},{"Status",1100,188}}
    for j,col in ipairs(cols) do
        if j>1 then columnRule(h,col[2]-8,42,true) end
        text(h,col[1],col[2],-10,col[3]-10,16,C.muted)
    end
    self.ledgerRows={}
    for i=1,VISIBLE do
        local row=CreateFrame("Button",nil,pane)
        row:SetSize(1287,51); row:SetPoint("TOPLEFT",pane,"TOPLEFT",12,-196-(i-1)*53)
        local bg=row:CreateTexture(nil,"BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(unpack(i%2==0 and C.rowAlt or C.row))
        local hilite=row:CreateTexture(nil,"HIGHLIGHT"); hilite:SetAllPoints(); hilite:SetColorTexture(unpack(C.hover))
        row.icon=row:CreateTexture(nil,"ARTWORK"); row.icon:SetSize(39,39); row.icon:SetPoint("TOPLEFT",row,"TOPLEFT",9,-6)
        row.name=text(row,"",60,-7,225,17,C.text)
        row.date=text(row,"",60,-29,225,13,C.muted)
        row.values={}
        for j=2,#cols do
            columnRule(row,cols[j][2]-8,51)
            row.values[j]=text(row,"",cols[j][2],-14,cols[j][3]-10,16,C.text)
        end
        row:SetScript("OnClick",function(self)
            if self.group then UI:OpenLedgerGroup(self.group)
            elseif self.lot then UI:OpenLedgerDetail(self.lot,self.pending) end
        end)
        self.ledgerRows[i]=row
    end
    self.ledgerScroll=listScroll(pane,1303,-196,369,self.ledgerRows,function() UI:RenderLedgerRows() end)
    self.ledgerEmpty=text(pane,"No confirmed flips yet. Use Add purchase below to recover a missing purchase.",20,-288,1290,18,C.muted,"CENTER")
    self.ledgerPage=1
    self.ledgerPageLabel=text(pane,"",1080,-589,100,14,C.muted,"CENTER")
    self.ledgerPrev=button(pane,"Prev",990,-582,82,36,function() UI.ledgerPage=math.max(1,UI.ledgerPage-1); UI:RenderLedgerRows() end)
    self.ledgerNext=button(pane,"Next",1190,-582,128,36,function() UI.ledgerPage=math.min(UI.ledgerPages or 1,UI.ledgerPage+1); UI:RenderLedgerRows() end)
    text(pane,"Open mailbox to capture sale mail. /fflip mail shows unmatched receipts.",215,-589,760,14,C.muted)
    self:BuildPurchaseRecovery(pane)
    self:BuildLedgerDetail(parent)
    pane:Hide()
end
function UI:RefreshLedger()
    local l=FF.Ledger
    if not self.ledgerPanel or not l then return end
    local d=l:DB()
    if self.currentTab=="profit" then self:RefreshProfit() end
    local stats=l:Stats()
    local groups=l:Groups()
    local remaining,sold,missing=0,0,0
    -- Use the same realized net as My Flips, across all lots and both routes.
    self.profitHistory={}
    for _,g in ipairs(groups) do
        remaining=remaining+g.remaining-(g.awaiting or 0)
        sold=sold+g.sold+(g.awaiting or 0)
        missing=missing+g.missing
        if g.sold>0 and g.profit>0 then
            self.profitHistory[g.itemID]={sold=g.sold,profit=g.profit}
        end
    end
    for _,row in ipairs(self.rows or {}) do self:UpdateProfitMarker(row) end
    if self.hoverRow then self:ShowTradeTooltip(self.hoverRow) end
    self.ledgerStats[1]:SetText(tostring(remaining))
    self.ledgerStats[2]:SetText(money(stats.invested))
    self.ledgerStats[3]:SetText(signedMoney(stats.realized))
    self.ledgerStats[3]:SetTextColor(unpack(stats.realized>=0 and C.green or C.goldBright))
    self.ledgerStats[4]:SetText(tostring(sold))
    local note=missing>0 and (missing.." listed items lack recorded purchases") or (stats.pending>0 and (stats.pending.." unconfirmed purchases") or "")
    if d and d.owned and d.owned.at then
        note=note..(note~="" and " | " or "").."Listings checked "..(date and date("%H:%M",d.owned.at) or "recently")
    end
    if d and d.lastMailImport and time()-d.lastMailImport.at<3600 then
        note=note..(note~="" and " | " or "")..d.lastMailImport.count.." sale(s) recorded from mail"
    end
    local pendingMail=FF.MailTracker and FF.MailTracker:PendingCount() or 0
    if pendingMail>0 then
        note=note..(note~="" and " | " or "")..pendingMail.." saved sale mail(s) | /fflip mail"
    end
    self.ledgerPending:SetText(note)
    local list={}
    if d then
        for _,p in pairs(d.pending) do list[#list+1]={p=p,pending=true} end
        table.sort(list,function(a,b) return a.p.id>b.p.id end)
        for _,g in ipairs(groups) do list[#list+1]={p=g.lots[1],group=g} end
    end
    self.ledgerEntries=list
    self:RenderLedgerRows()
    if self.ledgerDetail and self.ledgerDetail:IsShown() then self:RefreshLedgerDetail() end
end
function UI:RenderLedgerRows()
    local list=self.ledgerEntries or {}
    local first
    self.ledgerPage,self.ledgerPages,first=self.ledgerScroll:Window(#list,self.ledgerPage,self.ledgerPageLabel,self.ledgerPrev,self.ledgerNext)
    for i,row in ipairs(self.ledgerRows) do
        local e=list[first+i]
        if e then
            local p,g=e.p,e.group
            local match=e.pending and FF.Ledger:PendingListing(p)
            row.lot,row.pending,row.group=p,e.pending,g
            row.name:SetText(p.name or ("Item #"..p.itemID))
            row.icon:SetTexture(p.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            local route=""
            if g and g.vendor then
                local mixed=(g.vendorQty or 0)+(g.vendorSold or 0)<g.qty
                route=mixed and "AH + VENDOR  |  " or "VENDOR  |  "
            elseif not g and p.vendorPrice then route="VENDOR  |  " end
            row.date:SetText(route..(g and (date and ("Last buy: "..date("%d %b %H:%M",g.at)) or "") or (match and "Listing found | Click to verify" or "Purchase pending")))
            row.date:SetTextColor(unpack(route~="" and C.goldBright or C.muted))
            row.values[2]:SetText(tostring(g and g.qty or p.qty))
            row.values[3]:SetText(money(g and g.cost or p.cost))
            row.values[3]:SetTextColor(unpack(g and g.missing>0 and C.warning or C.text))
            row.values[4]:SetText(g and tostring(g.sold+(g.awaiting or 0)) or "-")
            local owned=g and g.owned
            if match then
                local unit=match.buyout/match.qty
                owned={known=true,qty=match.qty,min=unit,max=unit}
            end
            row.values[5]:SetText(owned and owned.known and tostring(owned.qty) or "-")
            local price="-"
            if owned and owned.min then
                price=money(math.floor(owned.min))
                if owned.min~=owned.max then price=price.." - "..money(math.ceil(owned.max)) end
                if owned.noPrice then price=price.."*" end
            end
            row.values[6]:SetText(price)
            row.values[7]:SetText(g and money(g.proceeds) or "-")
            local profit,profitColor=ledgerProfit(g)
            row.values[8]:SetText(profit)
            local watch=g and g.watch
            local watchStatus=g and g.status=="Listed" and watch and (watch.fresh or watch.needsScan)
            row.values[9]:SetText(watchStatus and watch.label or (g and g.status or (match and "Verify purchase" or p.status)))
            row.values[8]:SetTextColor(unpack(profitColor))
            row.values[9]:SetTextColor(unpack((g and g.missing>0 or watchStatus and watch.warning) and C.warning or (watchStatus and watch.label=="At market price" and C.green or C.text)))
            row:Show()
        else row.lot=nil; row.group=nil; row:Hide() end
    end
    if #list==0 then self.ledgerEmpty:Show() else self.ledgerEmpty:Hide() end
end
function UI:BuildLedgerDetail(parent)
    local p=panel(parent,850,-215,495,553,C.surface,C.gold,"Ornate")
    self.ledgerDetail=p
    p:SetFrameLevel(parent:GetFrameLevel()+45); p:EnableMouse(true)
    self.ledgerDetailName=text(p,"",15,-13,415,19,C.goldBright,"LEFT",true)
    self.ledgerDetailName:SetWordWrap(true); self.ledgerDetailName:SetHeight(41)
    button(p,"X",448,-9,31,31,function() p:Hide() end)
    self.ledgerDetailInfo=text(p,"",15,-57,447,14,C.muted)
    self.ledgerDetailMessage=text(p,"",15,-77,447,13,C.text)
    self.ledgerDetailMessage:SetWordWrap(true); self.ledgerDetailMessage:SetHeight(52)
    local overview=CreateFrame("Frame",nil,p); overview:SetPoint("TOPLEFT",p,"TOPLEFT",0,0); overview:SetSize(495,599)
    self.ledgerOverview=overview
    local function countCard(label,x)
        local card=panel(overview,x,-91,145,65,C.surface,nil,"Card")
        text(card,label,12,-9,121,13,C.muted,"CENTER")
        return text(card,"-",12,-28,121,23,C.goldBright,"CENTER",true)
    end
    self.ledgerOverviewBought=countCard("Bought",15)
    self.ledgerOverviewListed=countCard("Listed",175)
    self.ledgerOverviewSold=countCard("Sold",335)
    self.ledgerOverviewCost=tooltipValue(overview,"Total spent", -172)
    self.ledgerOverviewBuy=tooltipValue(overview,"Average buy price", -194)
    self.ledgerOverviewPrice=tooltipValue(overview,"Listed price each", -216)
    self.ledgerOverviewLost=tooltipValue(overview,"Lost fees", -238,C.warning)
    self.ledgerOverviewEarned=tooltipValue(overview,"Profit earned", -260,C.green)
    local expected=panel(overview,15,-280,465,78,C.surface,C.gold,"Card")
    self.expectedTitle=text(expected,"Additional profit if all sell",15,-10,435,14,C.muted)
    self.ledgerOverviewExpected=text(expected,"-",15,-33,225,25,C.green,"LEFT",true)
    self.ledgerOverviewHint=text(expected,"",240,-31,208,13,C.muted)
    self.ledgerOverviewHint:SetWordWrap(true); self.ledgerOverviewHint:SetHeight(38)
    local watchPanel=panel(overview,15,-362,465,125,C.surface,nil,"Card")
    self.ledgerOverviewMarket=tooltipValue(watchPanel,"Lowest scanned price", -9)
    self.ledgerOverviewWatch=tooltipValue(watchPanel,"Market status", -33)
    self.ledgerOverviewNewPrice=tooltipValue(watchPanel,"Suggested new price each", -57)
    self.ledgerCancelCost=tooltipValue(watchPanel,"Deposit lost if cancelled", -79)
    self.relistLabel=text(watchPanel,"Profit after relisting",16,-101,234,15,C.muted)
    self.ledgerOverviewRelist=text(watchPanel,"",251,-101,198,16,C.text,"RIGHT",true)
    self.ledgerOverviewSale=button(overview,"Record sale",15,-492,222,39,function() UI:ShowGroupSale() end,true)
    self.ledgerOverviewMore=button(overview,"More options",248,-492,232,39,function()
        UI.ledgerSection=nil; UI.ledgerAdvanced=true; UI.ledgerDetailMessage:SetText(""); UI:RefreshLedgerDetail()
    end)
    self.ledgerOverviewAdd=button(overview,"Add missing purchases",15,-540,222,36,function() UI:ShowAddPurchase() end,true)
    self.ledgerOverviewAdd:Hide()
    self.vendorSaleButton=button(overview,"Sold to vendor",15,-540,222,36,function()
        local g=UI:CurrentLedgerGroup()
        if not g then return end
        local price=M.VendorPrice(g.itemID)
        if not price then UI:RefreshLedger(); return end
        UI.vendorSaleID,UI.vendorUnit=g.itemID,price
        local n=math.min(FF.Ledger:VendorStock(g),g.vendorQty and g.vendorQty>0 and g.vendorQty or g.remaining)
        UI.vendorSaleQty:SetText(tostring(n))
        UI:UpdateVendorTotal()
        UI.vendorSalePanel:Show()
    end,true)
    local vendor=panel(p,10,-92,475,295,C.root,C.gold,"Ornate")
    self.vendorSalePanel=vendor
    vendor:SetFrameLevel(p:GetFrameLevel()+22); vendor:EnableMouse(true)
    text(vendor,"Record vendor sale",15,-15,435,20,C.goldBright)
    self.vendorSaleQty=edit(vendor,"Number sold",15,-85,140,"1",{"Enter how many units you actually sold to the NPC."})
    self.vendorSaleTotal=text(vendor,"",172,-94,290,16,C.green)
    self.vendorSaleMessage=text(vendor,"",15,-143,440,14,C.muted)
    self.vendorSaleMessage:SetWordWrap(true); self.vendorSaleMessage:SetHeight(60)
    self.vendorSave=button(vendor,"Confirm sale",15,-222,215,42,function()
        local g=UI:CurrentLedgerGroup()
        if not vendor:IsShown() or not g or g.itemID~=UI.vendorSaleID then return end
        local n=tonumber(UI.vendorSaleQty:GetText())
        local ok,why=FF.Ledger:RecordVendorSale(g.itemID,n,UI.vendorUnit)
        if ok then vendor:Hide(); UI:RefreshLedger()
        else UI.vendorSaleMessage:SetText(why) end
    end,true)
    button(vendor,"Cancel",245,-222,215,42,function() vendor:Hide() end)
    self.vendorSaleQty:SetScript("OnEnterPressed",function(e) e:ClearFocus() end)
    self.vendorSaleQty:SetScript("OnTextChanged",function() UI:UpdateVendorTotal() end)
    vendor:Hide()
    self.ledgerDeleteGroup=button(overview,"Delete flip",248,-540,232,36,function() UI:ShowDeleteFlip(true) end)
    overview:Hide()

    self.ledgerDetailBody=CreateFrame("Frame",nil,p); self.ledgerDetailBody:SetAllPoints(p)
    local body=self.ledgerDetailBody
    local function section()
        local page=CreateFrame("Frame",nil,body)
        page:SetAllPoints(body)
        return page
    end
    local menu,listing,sale=section(),section(),section()
    self.optionsMenu,self.listingTools,self.saleTools=menu,listing,sale
    local function openSection(page)
        UI.ledgerSection=page
        UI.ledgerDetailMessage:SetText("")
        UI:ResetSaleFields()
        UI.editLot=nil
        UI:RefreshLedgerDetail()
    end
    self.manageListing=button(menu,"Manage listing",15,-220,222,39,function() openSection(listing) end)
    self.manageSale=button(menu,"Sale or fee",248,-220,222,39,function() openSection(sale) end)
    button(listing,"Back to options",15,-368,455,37,function() openSection(nil) end)
    self.saleBack=button(sale,"Back to options",15,-399,455,37,function() openSection(nil) end)
    text(body,"Linked auction",15,-127,255,16,C.goldBright)
    self.ledgerAuctionLabel=text(body,"",15,-151,450,14,C.text)
    function UI:ResetSaleFields()
        self.ledgerMailInvoice=nil
        self.ledgerQty:SetText("1"); self.ledgerProceeds:SetText(""); self.ledgerFees:SetText("")
        self.ledgerRecordSale:Disable()
    end
    self.ledgerAuctionNav=button(body,"Next auction",325,-120,145,31,function()
        UI.editAuction=nil; UI:ResetSaleFields(); UI.ledgerDetailMessage:SetText(""); UI.ledgerAuctionIndex=(UI.ledgerAuctionIndex or 1)+1; UI:RefreshLedgerDetail()
    end)
    self.ledgerLink=button(listing,"Link listing",15,-253,222,31,function()
        local l=FF.Ledger; local lot=UI.ledgerSelected
        local candidate=UI.displayedListing
        if not candidate or not lot then return end
        local ok,index=l:ChooseListing(lot,candidate)
        if ok then
            UI.ledgerDetailMessage:SetText("Linked auction #"..candidate.id..".")
            UI:ResetSaleFields()
            UI.ledgerAuctionIndex=index
            UI.ledgerCandidateIndex=1
            UI:RefreshLedger()
        else UI.ledgerDetailMessage:SetText("Listing changed. Refresh owned listings and choose again.") end
    end)
    self.ledgerCandidate=button(listing,"Next listing",248,-253,222,31,function()
        UI.ledgerCandidateIndex=(UI.ledgerCandidateIndex or 1)+1; UI:RefreshLedgerDetail()
    end)
    self.ledgerCandidateLabel=text(listing,"",15,-215,447,13,C.muted)
    self.ledgerAuctionDeposit=text(body,"",15,-177,447,13,C.muted)
    self.ledgerQty=edit(sale,"Units sold",15,-270,100,"1",{"Record only units that have actually sold."})
    self.ledgerProceeds=edit(sale,"Net proceeds (g)",126,-270,170,"",{"Enter actual sale proceeds after auction house fee; exclude returned deposits."})
    self.ledgerFees=edit(sale,"Lost fees (g)",306,-270,159,"",{"Enter any lost deposits or additional fees. Do not double-count the auction fee."})
    text(sale,"Use actual proceeds from your mailbox, excluding returned deposits.",15,-315,447,13,C.muted)
    self.ledgerRecordSale=button(sale,"Record sale",15,-341,222,35,function()
        local lot=UI.ledgerSelected; local l=FF.Ledger
        local qty=tonumber(UI.ledgerQty:GetText())
        local proceeds=M.ParseMoney(UI.ledgerProceeds:GetText(),"g")
        local fees=M.ParseMoney(UI.ledgerFees:GetText(),"g")
        local a=lot and lot.auctions[UI.ledgerAuctionIndex or 1]
        local ok=false
        local invoice=UI.ledgerMailInvoice
        if invoice and FF.MailTracker:IsUsed(invoice) then
            UI.ledgerDetailMessage:SetText("This mail has already been recorded. Check your history."); return
        end
        if invoice and (invoice.qty~=qty or invoice.net~=proceeds or (a and not FF.MailTracker:MatchesSelected(a,invoice))) then
            UI.ledgerDetailMessage:SetText("Mail values changed. Reopen this purchase to enter a manual sale."); return
        end
        if UI.ledgerFees:GetText()=="" then fees=0 end
        if proceeds and proceeds>0 and fees and lot and qty then
            ok=l:SaveManual(lot.itemID,invoice,function()
                if a and (a.status=="Sold - record proceeds" or a.status=="Listed" or a.status=="Unknown - verify") then
                    return l:ReconcileAuction(lot,a.id,proceeds,fees,qty)
                elseif not invoice or not a then
                    return l:AvailableToLink(lot)>=qty and l:RecordSale(lot,qty,proceeds,fees)
                end
            end)
        end
        UI.ledgerDetailMessage:SetText(ok and "Sale recorded." or "Check units, proceeds and linked auction status.")
        if ok then UI:ResetSaleFields(); UI:RefreshLedger() end
    end,true)
    local function validateSale()
        local n=tonumber(UI.ledgerQty:GetText())
        local amount=M.ParseMoney(UI.ledgerProceeds:GetText(),"g")
        local fees=UI.ledgerFees:GetText()
        if n and n>0 and n%1==0 and amount and amount>0 and (fees=="" or M.ParseMoney(fees,"g")) then
            UI.ledgerRecordSale:Enable()
        else UI.ledgerRecordSale:Disable() end
    end
    for _,field in ipairs({self.ledgerQty,self.ledgerProceeds,self.ledgerFees}) do
        field:SetScript("OnTextChanged",validateSale)
        field:SetScript("OnEnterPressed",function(e) e:ClearFocus() end)
    end
    self.ledgerRecordSale:Disable()
    self.ledgerRecordFee=button(sale,"Record fee only",248,-341,222,35,function()
        local fee=M.ParseMoney(UI.ledgerFees:GetText(),"g")
        local lot=UI.ledgerSelected
        local a=lot and lot.auctions[UI.ledgerAuctionIndex or 1]
        local returned=a and (a.status=="Cancelled" or a.status=="Expired" or a.status=="Returned (manual)")
        if returned and a.depositRecorded then
            UI.ledgerDetailMessage:SetText("This listing's lost deposit is already recorded."); return
        end
        local ok
        if lot and fee and fee>0 then
            ok=FF.Ledger:SaveManual(lot.itemID,nil,function()
                if returned then return FF.Ledger:RecordAuctionFee(lot,a.id,fee,"manual") end
                return FF.Ledger:RecordFee(lot,fee)
            end)
        end
        UI.ledgerDetailMessage:SetText(ok and "Lost fee recorded." or "Enter the actual lost fee first.")
        if ok then UI.ledgerFees:SetText(""); UI:RefreshLedger() end
    end)
    self.markReturned=button(listing,"Mark returned",248,-303,222,35,function()
        local lot=UI.ledgerSelected; local a=lot and lot.auctions[UI.ledgerAuctionIndex or 1]
        if a and (a.status=="Listed" or a.status=="Unknown - verify") then
            FF.Ledger:AuctionStatus(a.id,"Returned (manual)"); a.manual=true
            UI.ledgerDetailMessage:SetText("Marked returned manually. No sale recorded."); UI:RefreshLedger()
        else UI.ledgerDetailMessage:SetText("Select a linked auction that was actually cancelled or returned.") end
    end)
    button(listing,"Refresh listings",15,-303,222,34,function()
        if FF:IsScanning() or (FF.Buy and FF.Buy.active) then UI.ledgerDetailMessage:SetText("Finish the current AH operation first."); return end
        if C_AuctionHouse and C_AuctionHouse.QueryOwnedAuctions and C_AuctionHouse.IsThrottledMessageSystemReady
            and C_AuctionHouse.IsThrottledMessageSystemReady() then
            local ok=pcall(C_AuctionHouse.QueryOwnedAuctions,{{sortOrder=0,reverseSort=false}})
            UI.ledgerDetailMessage:SetText(ok and "Requested owned auctions. Select a matching listing." or "Open the Auctions tab to load owned listings.")
        else UI.ledgerDetailMessage:SetText("Open the Auctions tab and try again.") end
    end)
    self.ledgerFillMail=button(sale,"Fill from sale mail",15,-204,455,34,function()
        local lot=UI.ledgerSelected
        local a=lot and lot.auctions[UI.ledgerAuctionIndex or 1]
        local expected=a and a.status=="Sold - record proceeds" and a.qty or nil
        local candidates=FF.Ledger:SaleInvoices(lot,expected,a)
        UI:ResetSaleFields()
        if #candidates==1 then
            UI.ledgerMailInvoice=FF.MailTracker and candidates[1] or nil
            UI.ledgerQty:SetText(tostring(candidates[1].qty))
            UI.ledgerProceeds:SetText(money(candidates[1].net))
            UI.ledgerFees:SetText("")
            validateSale()
            UI.ledgerDetailMessage:SetText("Filled from matching mail. Verify this is the correct sale, then click Record sale.")
        else
            UI.ledgerDetailMessage:SetText(#candidates>1 and "Multiple matching sales. Enter the correct amount manually." or "No unique saved or inbox invoice found. Open your mailbox or enter proceeds manually.")
        end
    end)
    self.ledgerPrevLot=button(menu,"Next purchase",15,-317,222,34,function()
        local group=UI:CurrentLedgerGroup()
        if not group or #group.lots<2 then return end
        local idx=1
        for i,lot in ipairs(group.lots) do if lot==UI.ledgerSelected then idx=i; break end end
        UI:OpenLedgerDetail(group.lots[idx%#group.lots+1],false,true)
    end)
    self.ledgerAddPurchase=button(menu,"Add purchase",15,-269,222,34,function() UI:ShowAddPurchase() end,true)
    self.ledgerBackToOverview=button(menu,"Back to overview",15,-371,455,34,function()
        UI.ledgerAdvanced=false; UI.ledgerDetailMessage:SetText(""); UI:RefreshLedgerDetail()
    end)
    self.ledgerDeletePurchase=button(menu,"Delete purchase",248,-317,222,34,function() UI:ShowDeleteFlip(false) end)
    self.undoManual=button(menu,"Undo last entry",248,-269,222,34,function()
        local lot=UI.ledgerSelected
        if lot and FF.Ledger:UndoManual(lot.itemID) then
            UI:ResetSaleFields(); UI:RefreshLedger()
            UI.ledgerDetailMessage:SetText("Last manual entry undone for this item.")
        else UI.ledgerDetailMessage:SetText("The ledger changed. Undo is unavailable.") end
    end)
    tooltip(self.undoManual,"Undo last entry",{"Reverses this item's last manual sale or fee this session, including all purchases in a split sale."})
    local add=panel(p,10,-100,475,315,C.root,C.gold,"Ornate")
    self.addPurchasePanel=add; add:SetFrameLevel(p:GetFrameLevel()+15); add:EnableMouse(true)
    text(add,"Add missing purchase",15,-15,400,20,C.goldBright)
    self.addPurchaseQty=edit(add,"Quantity",15,-83,130,"1",{"Actual purchased units not yet recorded."})
    self.addPurchaseCost=edit(add,"Total amount paid",160,-83,285,"",{"Actual combined purchase cost, e.g. 24g for three items.","Do not enter the sell price."})
    self.addPurchaseQty:SetScript("OnEnterPressed",function(e) e:ClearFocus() end)
    self.addPurchaseCost:SetScript("OnEnterPressed",function(e) e:ClearFocus() end)
    self.addPurchaseMessage=text(add,"",15,-145,438,14,C.text)
    self.addPurchaseMessage:SetWordWrap(true); self.addPurchaseMessage:SetHeight(65)
    self.addPurchaseSave=button(add,"Save purchase",15,-232,220,40,function()
        local group=UI:CurrentLedgerGroup()
        local n=tonumber(UI.addPurchaseQty:GetText())
        local cost=M.ParseMoney(UI.addPurchaseCost:GetText(),"g")
        if not group or not n or n<1 or n%1~=0 or not cost or cost<=0 then
            UI.addPurchaseMessage:SetText("Enter a whole quantity and the actual total cost."); return
        end
        local lot=FF.Ledger:AddManualPurchase({id=group.itemID,name=group.name,icon=group.icon},n,cost)
        if lot then add:Hide(); UI:OpenLedgerDetail(lot,false); UI:RefreshLedger() end
    end,true)
    button(add,"Cancel",250,-232,195,40,function() add:Hide() end)
    add:Hide()
    local sale=panel(p,10,-92,475,333,C.root,C.gold,"Ornate")
    self.groupSalePanel=sale; sale:SetFrameLevel(p:GetFrameLevel()+16); sale:EnableMouse(true)
    text(sale,"Record a sale",15,-15,400,20,C.goldBright,"LEFT",true)
    self.groupSaleQty=edit(sale,"Number sold",15,-83,130,"1",{"Only enter items that have actually sold."})
    self.groupSaleIncome=edit(sale,"Gold received",160,-83,285,"",{"Actual total from the sale mail after AH fee, excluding returned deposits."})
    self.groupSaleQty:SetScript("OnEnterPressed",function(e) e:ClearFocus() end)
    self.groupSaleIncome:SetScript("OnEnterPressed",function(e) e:ClearFocus() end)
    self.groupSaleMessage=text(sale,"",15,-130,440,14,C.muted)
    self.groupSaleMessage:SetWordWrap(true); self.groupSaleMessage:SetHeight(65)
    self.groupSaleMail=button(sale,"Use sale mail",15,-202,445,34,function()
        local g=UI:CurrentLedgerGroup()
        if not g then return end
        local candidates=FF.Ledger:SaleInvoices({name=g.name,qty=g.remaining,soldQty=0})
        UI.groupMailInvoice=nil
        UI.groupSaleIncome:SetText("")
        if FF.MailTracker then
            for i=#candidates,1,-1 do
                if not FF.Ledger:GroupInvoiceMatches(g.itemID,candidates[i]) then table.remove(candidates,i) end
            end
        end
        if #candidates==1 then
            UI.groupMailInvoice=FF.MailTracker and candidates[1] or nil
            UI.groupSaleQty:SetText(tostring(candidates[1].qty))
            UI.groupSaleIncome:SetText(money(candidates[1].net))
            UI.groupSaleMessage:SetText("Found one matching sale mail. Check the amount before saving.")
        else
            UI.groupSaleMessage:SetText(#candidates>1 and "Several matching mails. Enter the amount for the sale you want to record." or "No matching saved or inbox sale mail. Enter the received gold manually.")
        end
    end)
    self.groupSaleSave=button(sale,"Save sale",15,-250,215,42,function()
        local g=UI:CurrentLedgerGroup()
        local n=tonumber(UI.groupSaleQty:GetText())
        local income=M.ParseMoney(UI.groupSaleIncome:GetText(),"g")
        local ok,why=false,"Select the item first."
        local invoice=UI.groupMailInvoice
        if invoice and FF.MailTracker:IsUsed(invoice) then
            UI.groupSaleMessage:SetText("This mail has already been recorded. Check your history."); return
        end
        if invoice and (invoice.qty~=n or invoice.net~=income or not g or not FF.Ledger:GroupInvoiceMatches(g.itemID,invoice)) then
            UI.groupSaleMessage:SetText("Mail values changed. Reopen the form to enter a manual sale."); return
        end
        if g then
            ok,why=FF.Ledger:SaveManual(g.itemID,invoice,function()
                return FF.Ledger:RecordGroupSale(g.itemID,n,income)
            end)
        end
        if ok then
            UI.groupMailInvoice=nil
            sale:Hide(); UI:RefreshLedger()
        else UI.groupSaleMessage:SetText(why or "Check the amount and number sold.") end
    end,true)
    local function validateGroupSale()
        local qty=tonumber(UI.groupSaleQty:GetText())
        local net=M.ParseMoney(UI.groupSaleIncome:GetText(),"g")
        if qty and qty>0 and qty%1==0 and net and net>=qty then UI.groupSaleSave:Enable()
        else UI.groupSaleSave:Disable() end
    end
    self.groupSaleIncome:SetScript("OnTextChanged",validateGroupSale)
    self.groupSaleQty:SetScript("OnTextChanged",validateGroupSale)
    self.groupSaleSave:Disable()
    button(sale,"Cancel",245,-250,215,42,function() sale:Hide() end)
    sale:Hide()
    self.pendingBody=CreateFrame("Frame",nil,p); self.pendingBody:SetAllPoints(p)
    self.pendingHint=text(self.pendingBody,"",15,-145,465,16,C.goldBright)
    text(self.pendingBody,"Check the quantity and total paid before confirming.",15,-176,465,14,C.muted)
    self.pendingConfirm=button(self.pendingBody,"I verified the purchase",15,-230,220,36,function()
        local lot=UI.ledgerSelected
        if not UI.ledgerSelectedPending or not lot then return end
        if lot.status=="Awaiting confirmation" then UI.ledgerDetailMessage:SetText("Wait for the purchase response first."); return end
        local verified=FF.Ledger:VerifyPending(lot,UI.pendingChoice)
        if verified then
            UI:OpenLedgerDetail(verified,false)
        else
            FF.Ledger:SyncOwned(true)
            UI.ledgerDetailMessage:SetText("Listing changed. Check the details again before confirming.")
        end
        UI:RefreshLedger()
    end,true)
    button(self.pendingBody,"Discard request",245,-230,220,36,function()
        local lot=UI.ledgerSelected
        if lot and lot.status~="Awaiting confirmation" then FF.Ledger:Fail(lot.id,false); UI.ledgerDetail:Hide(); UI:RefreshLedger()
        else UI.ledgerDetailMessage:SetText("Wait for the purchase response first.") end
    end)
    local deletion=panel(p,0,0,495,599,C.root,C.gold,"Ornate")
    self.ledgerDeletePanel=deletion
    deletion:SetFrameLevel(p:GetFrameLevel()+25); deletion:EnableMouse(true)
    self.ledgerDeleteTitle=text(deletion,"Delete flip?",20,-24,455,23,C.goldBright,"LEFT",true)
    self.ledgerDeleteName=text(deletion,"",20,-64,455,18,C.text)
    self.ledgerDeleteName:SetWordWrap(true); self.ledgerDeleteName:SetHeight(49)
    self.ledgerDeleteSummary=text(deletion,"",20,-125,455,16,C.text)
    self.ledgerDeleteSummary:SetWordWrap(true); self.ledgerDeleteSummary:SetHeight(64)
    local warn=text(deletion,"This removes the recorded purchases, sales and profit from My Flips. It does not cancel auctions or change your inventory or gold. This cannot be undone.",20,-201,455,16,C.warning)
    warn:SetWordWrap(true); warn:SetHeight(96)
    self.ledgerDeleteMessage=text(deletion,"",20,-305,455,14,C.warning)
    self.ledgerDeleteMessage:SetWordWrap(true); self.ledgerDeleteMessage:SetHeight(54)
    self.ledgerDeleteCancel=button(deletion,"Cancel",20,-374,218,42,function()
        UI.ledgerDeleteSelection=nil; deletion:Hide()
    end)
    self.ledgerDeleteConfirm=button(deletion,"Delete",247,-374,228,42,function() UI:ConfirmDeleteFlip() end,true)
    deletion:Hide()
    p:HookScript("OnHide",function()
        UI.ledgerDeleteSelection=nil
        deletion:Hide()
    end)
    p:Hide()
end
function UI:ShowDeleteFlip(entireGroup)
    local lot=self.ledgerSelected
    local group=self:CurrentLedgerGroup()
    if not lot or not group or self.ledgerSelectedPending then return end
    local ids={}
    local count,units,cost=0,0,0
    for _,p in ipairs(entireGroup and group.lots or {lot}) do
        ids[#ids+1]=p.id
        count=count+1; units=units+p.qty; cost=cost+p.cost
    end
    self.ledgerDeleteSelection={ids=ids,groupItemID=entireGroup and group.itemID or nil}
    self.ledgerDeleteTitle:SetText(entireGroup and "Delete this flip?" or "Delete this purchase?")
    self.ledgerDeleteName:SetText(group.name)
    self.ledgerDeleteSummary:SetText(string.format("%d purchase(s) | %d units | %s spent",count,units,money(cost)))
    self.ledgerDeleteMessage:SetText("")
    self.ledgerDeleteConfirm:SetText(entireGroup and "Delete flip" or "Delete purchase")
    self.ledgerDeletePanel:SetHeight(self.ledgerDetail:GetHeight())
    self.ledgerDeletePanel:Show()
end
function UI:ConfirmDeleteFlip()
    local selected=self.ledgerDeleteSelection
    if not selected or not self.ledgerDeletePanel:IsShown() then return end
    local ok,result=FF.Ledger:DeleteLots(selected.ids,selected.groupItemID)
    if not ok then
        self.ledgerDeleteMessage:SetText(result or "Could not delete the purchase.")
        return
    end
    self.ledgerDeleteSelection=nil
    self.ledgerMailInvoice=nil; self.groupMailInvoice=nil
    self.ledgerDeletePanel:Hide()
    self.ledgerDetail:Hide()
    self.ledgerSelected=nil; self.ledgerSelectedPending=nil
    if FF.Print then FF:Print(result.." purchase record(s) removed from My Flips.") end
    -- Recompute both accounting totals and the Discover stock/score advice.
    self:Refresh(true)
end
function UI:CurrentLedgerGroup()
    local id=self.ledgerSelected and self.ledgerSelected.itemID
    return id and FF.Ledger:GroupByID(id)
end
function UI:ShowAddPurchase()
    local group=self:CurrentLedgerGroup()
    if not group then return end
    if self.groupSalePanel then self.groupSalePanel:Hide() end
    self.addPurchaseQty:SetText(tostring(math.max(1,group.missing)))
    self.addPurchaseCost:SetText("")
    self.addPurchaseMessage:SetText("Enter what you actually paid for the extra items.")
    self.addPurchasePanel:Show()
end
function UI:UpdateVendorTotal()
    local n=tonumber(self.vendorSaleQty:GetText())
    local g=self:CurrentLedgerGroup()
    if g and g.itemID==self.vendorSaleID and n and n>0 and n%1==0 and n<=FF.Ledger:VendorStock(g) then
        self.vendorSaleTotal:SetText(money(self.vendorUnit*n).." received")
        self.vendorSaleMessage:SetText("Confirm only after selling to an NPC for "..money(self.vendorUnit).." each. This records the sale in My Flips.")
        self.vendorSave:Enable()
    else
        self.vendorSaleTotal:SetText("-"); self.vendorSave:Disable()
        self.vendorSaleMessage:SetText("Enter a whole number within your unlisted stock.")
    end
end
function UI:ShowGroupSale()
    self.groupMailInvoice=nil
    local group=self:CurrentLedgerGroup()
    if not group or group.remaining<=0 then return end
    if self.addPurchasePanel then self.addPurchasePanel:Hide() end
    self.groupSaleQty:SetText("1"); self.groupSaleIncome:SetText(""); self.groupSaleSave:Disable()
    self.groupSaleMessage:SetText("Enter actual gold received, excluding any returned auction deposit. Only record items you know have sold.")
    self.groupSalePanel:Show()
end
function UI:OpenLedgerGroup(group)
    self:OpenLedgerDetail(group.lots[1],false,false)
end
function UI:OpenLedgerDetail(p,pending,advanced)
    if self.recovery then self.recovery:Hide() end
    self.ledgerMailInvoice=nil; self.groupMailInvoice=nil
    self.ledgerDeleteSelection=nil
    if self.ledgerDeletePanel then self.ledgerDeletePanel:Hide() end
    if self.addPurchasePanel then self.addPurchasePanel:Hide() end
    if self.groupSalePanel then self.groupSalePanel:Hide() end
    self.vendorSalePanel:Hide()
    self.ledgerSelected,self.ledgerSelectedPending=p,pending
    self.ledgerSection=nil
    self.ledgerAdvanced=advanced==true
    self.editAuction,self.editLot=nil,nil
    self.ledgerAuctionIndex,self.ledgerCandidateIndex=1,1
    self.ledgerDetailMessage:SetText("")
    self:ResetSaleFields()
    self.ledgerDetail:Show()
    self:RefreshLedgerDetail()
end
function UI:RefreshLedgerOverview(g)
    if not g then return end
    local known=g.owned.known
    local status
    if g.missing>0 then status=g.missing.." purchases missing from history"
    elseif g.remaining==0 then status="All recorded items sold"
    elseif not known then status="Open Auctions to check active listings"
    elseif g.owned.qty==g.remaining then status="All remaining items listed"
    else status=g.owned.qty.." listed  |  "..g.notListed.." not currently listed" end
    if g.status=="Check sales" then status="Sale needs recording" end
    if (g.depositReview or 0)>0 then status=g.depositReview.." lost deposit(s) need review - More options" end
    if g.awaiting then status=g.awaiting.." sold on AH. Waiting for sale mail."
    elseif g.verifySold then status="Unlinked AH sale for this item. Check your mail." end
    if g.vendorSold then status=status.."  |  "..g.vendorSold.." sold to vendor" end
    self.ledgerDetailInfo:SetText(status)
    self.ledgerDetailInfo:SetTextColor(unpack((g.missing>0 or (g.depositReview or 0)>0) and C.warning or C.muted))
    self.ledgerOverviewBought:SetText(tostring(g.qty))
    self.ledgerOverviewListed:SetText(known and tostring(g.owned.qty) or "-")
    self.ledgerOverviewSold:SetText(tostring(g.sold+(g.awaiting or 0)))
    self.ledgerOverviewCost:SetText(money(g.cost))
    local avg=g.cost/math.max(1,g.qty)
    self.ledgerOverviewBuy:SetText((avg%1~=0 and "~" or "")..money(math.floor(avg)))
    local price="-"
    if g.owned.min then
        price=money(math.floor(g.owned.min))
        if g.owned.min~=g.owned.max then price=price.." - "..money(math.ceil(g.owned.max)) end
        if g.owned.noPrice then price=price.."*" end
    end
    self.ledgerOverviewPrice:SetText(price)
    local unknownFee=(g.depositReview or 0)>0
    self.ledgerOverviewLost:SetText(unknownFee and (g.lostFees==0 and "Unknown" or money(g.lostFees).." + ?") or money(g.lostFees or 0))
    local earned,earnedColor=ledgerProfit(g)
    self.ledgerOverviewEarned:SetText(earned)
    self.ledgerOverviewEarned:SetTextColor(unpack(earnedColor))
    self.ledgerOverviewExpected:SetText(g.expectedListedProfit~=nil and signedMoney(g.expectedListedProfit) or "-")
    self.ledgerOverviewExpected:SetTextColor(unpack(g.expectedListedProfit and (g.expectedListedProfit>=0 and C.green or C.warning) or C.muted))
    self.ledgerOverviewHint:SetText(g.awaiting and "Profit updates when sale mail is matched." or g.expectedListedProfit~=nil and ("Total profit: "..signedMoney(g.profit+g.expectedListedProfit)) or
        (g.remaining==0 and "Nothing left to sell." or (g.missing>0 and "Missing purchase cost." or "Available when all remaining items are listed.")))
    local w=g.watch or {}
    self.ledgerOverviewMarket:SetText(w.low and (money(w.low).." | "..math.floor((w.age or 0)/60).."m ago") or "-")
    self.ledgerOverviewWatch:SetText(w.label or "Not checked")
    self.ledgerOverviewWatch:SetTextColor(unpack(w.warning and C.warning or (w.label=="At market price" and C.green or C.muted)))
    self.ledgerOverviewNewPrice:SetText(w.relist and money(w.relist) or "-")
    self.ledgerCancelCost:SetText(w.cancelDeposit and money(w.cancelDeposit) or (w.beforeDeposit and "Unknown" or "-"))
    self.relistLabel:SetText(w.beforeDeposit and not w.cancelDeposit and "Profit before deposit" or "Profit after relisting")
    self.ledgerOverviewRelist:SetText(w.beforeDeposit and signedMoney(w.profit or w.beforeDeposit) or "-")
    self.ledgerOverviewRelist:SetTextColor(unpack(w.profit~=nil and (w.profit>=0 and C.green or C.warning) or C.muted))
    local vendorPrice=M.VendorPrice(g.itemID)
    local free=FF.Ledger:VendorStock(g)
    local vendorOnly=g.vendor and vendorPrice and free>0 and free==g.remaining and g.vendorQty==free
    self.expectedTitle:SetText(vendorOnly and "Additional profit at vendor" or "Additional profit if all sell")
    self.vendorSaleButton:Hide()
    self.ledgerOverviewSale:SetText(vendorPrice and free>0 and "Record AH sale" or "Record sale")
    if vendorOnly then
        self.ledgerDetailInfo:SetText("VENDOR  |  "..free.." ready to sell at "..money(vendorPrice).." each")
        local profit=vendorPrice*free-g.remainingCost
        self.ledgerOverviewExpected:SetText(signedMoney(profit))
        self.ledgerOverviewExpected:SetTextColor(unpack(profit>=0 and C.green or C.warning))
        self.ledgerOverviewHint:SetText("Total profit: "..signedMoney(g.profit+profit))
    end
    if g.missing>0 then
        self.ledgerOverviewAdd:SetText("Add "..g.missing.." missing items")
        self.ledgerOverviewAdd:Show()
        self.ledgerDetail:SetHeight(599)
    else
        self.ledgerOverviewAdd:Hide()
        if vendorPrice and free>0 then self.vendorSaleButton:Show() end
        self.ledgerDetail:SetHeight(599)
    end
    if g.remaining<=0 or g.missing>0 then self.ledgerOverviewSale:Disable() else self.ledgerOverviewSale:Enable() end
end
function UI:RefreshLedgerDetail()
    local p,l=self.ledgerSelected,FF.Ledger
    if not p or not l then return end
    self.ledgerDetailName:SetText(p.name or "")
    local group=self:CurrentLedgerGroup()
    if self.ledgerSelectedPending then
        local db=l:DB()
        if not db or db.pending[p.id]~=p then
            if p.auctions then self:OpenLedgerDetail(p,false) else self.ledgerDetail:Hide() end
            return
        end
        self.pendingChoice=l:PendingListing(p)
        local match=self.pendingChoice
        self.pendingHint:SetText(match and ("Listing found: "..match.qty.." at "..money(math.floor(match.buyout/match.qty)).." each")
            or "WoW has not confirmed this purchase.")
        self.pendingConfirm:SetText(match and "Confirm purchase & link" or "I verified the purchase")
        self.ledgerDetail:SetHeight(305)
        self.ledgerDetailInfo:SetText("Purchase: "..p.qty.." for "..money(p.cost).." total")
        self.ledgerDetailInfo:SetTextColor(unpack(C.muted))
        self.ledgerDetailMessage:Show()
        self.pendingBody:Show(); self.ledgerDetailBody:Hide(); self.ledgerOverview:Hide(); return
    end
    self.pendingBody:Hide()
    if not self.ledgerAdvanced then
        self.ledgerDetailBody:Hide(); self.ledgerOverview:Show(); self.ledgerDetailMessage:Hide()
        self:RefreshLedgerOverview(group)
        return
    end
    local function visible(control,show)
        if show then control:Show() else control:Hide() end
    end
    local multiple=group and #group.lots>1
    self.ledgerDetail:SetHeight((multiple or self.ledgerSection) and 455 or 423)
    self.ledgerBackToOverview:ClearAllPoints()
    self.ledgerBackToOverview:SetPoint("TOPLEFT",self.optionsMenu,"TOPLEFT",15,multiple and -371 or -319)
    visible(self.optionsMenu,not self.ledgerSection)
    visible(self.listingTools,self.ledgerSection==self.listingTools)
    visible(self.saleTools,self.ledgerSection==self.saleTools)
    visible(self.undoManual,l.undo and l.undo[p.itemID])
    visible(self.ledgerPrevLot,multiple)
    visible(self.ledgerDeletePurchase,multiple)
    self.ledgerOverview:Hide(); self.ledgerDetailBody:Show(); self.ledgerDetailMessage:Show()
    self.ledgerDetailInfo:SetText(p.qty.." bought for "..money(p.cost).."  |  "..l:Remaining(p).." remaining")
    self.ledgerDetailInfo:SetTextColor(unpack(C.muted))
    if group then
        local index=1; for i,lot in ipairs(group.lots) do if lot==p then index=i; break end end
        self.ledgerPrevLot:SetText("Purchase "..index.."/"..#group.lots.." - next")
        if group.missing>0 then self.ledgerAddPurchase:SetText("Add "..group.missing.." missing items") else self.ledgerAddPurchase:SetText("Add purchase") end
    end
    local auctions=p.auctions or {}
    self.ledgerAuctionIndex=math.max(1,((self.ledgerAuctionIndex or 1)-1)%math.max(1,#auctions)+1)
    local a=auctions[self.ledgerAuctionIndex]
    visible(self.ledgerAuctionNav,self.ledgerSection and #auctions>1)
    visible(self.markReturned,a and (a.status=="Listed" or a.status=="Unknown - verify"))
    local label=a and (a.status=="Sold - record proceeds" and "Sold - awaiting mail" or a.status)
    self.ledgerAuctionLabel:SetText(a and (label.."  "..listingText(a.id,a.originalQty or math.max(a.qty,1),a.buyout)) or "No listing linked yet")
    local depositText="Deposit: not known"
    if a and a.depositRecorded then depositText="Lost deposit recorded: "..money(a.lostDeposit or 0)
    elseif a and a.depositNeedsReview then depositText="Lost deposit unknown - enter actual fee"
    elseif a and a.deposit~=nil then depositText="Posting deposit: "..money(a.deposit) end
    self.ledgerAuctionDeposit:SetText(a and depositText or "")
    self.ledgerAuctionDeposit:SetTextColor(unpack(a and a.depositNeedsReview and C.warning or C.muted))
    if self.editAuction~=a or self.editLot~=p or self.editStatus~=(a and a.status) then
        self.editStatus=a and a.status
        self.editAuction,self.editLot=a,p
        self:ResetSaleFields()
        if a and a.status=="Sold - record proceeds" then self.ledgerQty:SetText(tostring(a.qty)) end
    end
    local candidates=l:Candidates(p,a)
    self.ledgerCandidateIndex=((self.ledgerCandidateIndex or 1)-1)%math.max(1,#candidates)+1
    local c=candidates[self.ledgerCandidateIndex]
    self.displayedListing=c
    self.ledgerLink:SetText(c and (c.same and "Use listing" or (c.replaceID and "Replace link" or "Link listing")) or "Link listing")
    self.ledgerCandidateLabel:SetText(c and (self.ledgerCandidateIndex.."/"..#candidates.."  "..listingText(c.id,c.qty,c.buyout)) or "No matching listing. Refresh owned listings.")
    visible(self.ledgerCandidate,#candidates>1)
    visible(self.ledgerLink,c)
    if c then self.ledgerLink:Enable() else self.ledgerLink:Disable() end
end
