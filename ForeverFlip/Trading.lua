-- Pure price guard and confirmed-purchase ledger. All money is copper.
local _, FF = ...
local M=FF.Market
local T={}
FF.Trading=T

local function positive(n) return type(n)=="number" and n>0 and n%1==0 end

-- Rebuild the live plan from complete price tiers. The old scan's price
-- ceiling and resale estimate are hard caps, but quantity and spend are
-- governed by current supply, the player's current max-spend filter and gold.
-- A cheap wall we cannot clear remains a competitor, not fictional profit.
function T.Plan(op,rows,settings,funds)
    if not op or not positive(op.buy) or not positive(op.units) or not positive(op.sell) then return nil,"Invalid scan result." end
    local budget=math.max(0,math.min(settings.maxSpend or 100000,funds or 0))
    local observation={available=0,availableCost=0,cap=op.buy,budget=budget}
    local tiers,prices={},{}
    local function fail(message) return nil,message,observation end
    for _,r in ipairs(rows) do
        if not positive(r.qty) or not positive(r.total) then return nil,"Incomplete live price data." end
        local unit=math.ceil(r.total/r.qty)
        if not tiers[unit] then
            tiers[unit]={qty=0,cost=0,own=0,other=0,stacks={}}
            prices[#prices+1]=unit
        end
        local t=tiers[unit]
        t.qty,t.cost=t.qty+r.qty,t.cost+r.total
        if r.own then t.own=t.own+r.qty else
            t.other=t.other+r.qty
            if unit<=op.buy then
                observation.available=observation.available+r.qty
                observation.availableCost=observation.availableCost+r.total
            end
        end
        if r.id then
            local q,c=r.purchaseQty or r.qty,r.purchaseCost or r.total
            if not positive(q) or not positive(c) or q>r.qty or c>r.total or math.ceil(c/q)~=unit then
                return nil,"Unverified native auction price."
            end
            t.stacks[#t.stacks+1]={id=r.id,qty=q,total=c,unit=unit}
        end
    end
    if observation.available==0 then return fail("No buyable stock remains at the scan price.") end
    table.sort(prices)
    local qty,cost=0,0
    local selected,best={},nil
    local stopped
    for i,unit in ipairs(prices) do
        if unit>op.buy then break end
        local t=tiers[unit]
        if t.own>0 then stopped="Your own stock is at the buy price."; break end
        if cost+t.cost>budget then
            stopped="Cheap stock costs more than your max spend / gold."
            break
        end
        qty,cost=qty+t.qty,cost+t.cost
        for _,stack in ipairs(t.stacks) do selected[#selected+1]=stack end
        local nextPrice=prices[i+1]
        if nextPrice then
            -- Every unbought auction, including our own, sets an upper bound
            -- on the resale price; own listings do not count as market support.
            local sell=math.min(op.sell,nextPrice-1)
            local netEach=sell-math.ceil(sell*M.AH_FEE_PCT/100)
            local proceeds=netEach*qty
            local net=proceeds-cost
            local roi=100*net/cost
            local support=tiers[nextPrice].other
            if netEach<=unit then stopped="The remaining listings leave no profitable price gap."
            elseif not op.historyBased and (sell>prices[1]*2 or support<math.max(2,math.ceil(qty*0.25))) then
                stopped="The live comparison price is too weak."
            elseif net<(settings.minProfit or 1000) or roi<(settings.minROI or 20) then
                stopped="Live stock no longer meets your profit filters."
            else
                if not best or net>best.net then
                    local stacks={}
                    for j,stack in ipairs(selected) do stacks[j]=stack end
                    best={qty=qty,cost=cost,cap=unit,sell=sell,net=net,roi=roi,proceeds=proceeds,stacks=stacks}
                end
            end
        else stopped="No live comparison price remains." end
    end
    if not best then return fail(stopped or "No safe live purchase meets your filters.") end
    table.sort(best.stacks,function(a,b)
        if a.unit~=b.unit then return a.unit<b.unit end
        return a.id<b.id
    end)
    return best,nil,observation
end

-- Persistent data are per character. No inferred sale or failed purchase
-- ever changes confirmed balances.
local L={}
FF.Ledger=L
function L:DB()
    local c=FF.character
    if not c then return end
    if type(c.ledger)~="table" then c.ledger={nextID=1,lots={},pending={}} end
    local d=c.ledger
    d.lots=d.lots or {}; d.pending=d.pending or {}; d.nextID=d.nextID or 1
    return d
end

function L:RecoverPending()
    local d=self:DB()
    if not d then return end
    for _,p in pairs(d.pending) do
        if p.status=="Awaiting confirmation" then p.status="Unconfirmed - verify manually" end
    end
end
function L:Begin(op,qty,cost,kind,auctionID)
    local d=self:DB()
    if not d or not positive(qty) or not positive(cost) then return end
    local id=d.nextID
    d.nextID=id+1
    d.pending[id]={id=id,itemID=op.id,name=op.name,icon=op.icon,qty=qty,cost=cost,
        kind=kind,auctionID=auctionID,at=time(),status="Awaiting confirmation"}
    return id
end
function L:Confirm(id)
    local d=self:DB()
    local p=d and d.pending[id]
    if not p then return end
    d.pending[id]=nil
    p.status="In stock"
    p.soldQty,p.proceeds,p.lostFees=0,0,0
    p.sales,p.auctions={},{}
    table.insert(d.lots,1,p)
    return p
end
function L:Fail(id,uncertain)
    local d=self:DB()
    local p=d and d.pending[id]
    if not p then return end
    if uncertain then p.status="Unconfirmed - verify manually" else d.pending[id]=nil end
end
function L:Remaining(p) return p.qty-(p.soldQty or 0) end
function L:Realized(p)
    local sold=p.soldQty or 0
    return (p.proceeds or 0)-math.floor(p.cost*sold/p.qty)-(p.lostFees or 0)
end
function L:RecordSale(p,qty,net,fee)
    if not p or not positive(qty) or qty>self:Remaining(p) or type(net)~="number" or net<0 or net%1~=0
        or type(fee)~="number" or fee<0 or fee%1~=0 then return false end
    p.soldQty=(p.soldQty or 0)+qty
    p.proceeds=(p.proceeds or 0)+net
    p.lostFees=(p.lostFees or 0)+fee
    p.sales[#p.sales+1]={qty=qty,net=net,fee=fee,at=time(),manual=true}
    return true
end
function L:RecordFee(p,fee)
    if not p or not positive(fee) then return false end
    p.lostFees=(p.lostFees or 0)+fee
    p.sales[#p.sales+1]={qty=0,net=0,fee=fee,at=time(),manual=true}
    return true
end
function L:Status(p)
    if self:Remaining(p)==0 then return "Closed" end
    local active,review,last=false,false,nil
    for _,a in ipairs(p.auctions or {}) do
        if a.status=="Listed" then active=true end
        if a.status=="Sold - record proceeds" or a.status=="Unknown - verify" then review=true end
        last=a.status
    end
    if review then return "Needs review" end
    if active then return "Listed" end
    if last=="Cancelled" or last=="Expired" or last=="Returned (manual)" then return last end
    if p.soldQty and p.soldQty>0 then return "Part sold" end
    return "In stock"
end
function L:FindAuction(id)
    local d=self:DB()
    if not d then return end
    for _,p in ipairs(d.lots) do
        for _,a in ipairs(p.auctions or {}) do if a.id==id then return p,a end end
    end
end
function L:AvailableToLink(p)
    local n=self:Remaining(p)
    for _,a in ipairs(p.auctions or {}) do
        if a.status=="Listed" or a.status=="Sold - record proceeds" or a.status=="Unknown - verify" then n=n-a.qty end
    end
    return math.max(0,n)
end
function L:Link(p,row)
    if not p or not row or not positive(row.auctionID) or not positive(row.quantity)
        or not row.itemKey or row.itemKey.itemID~=p.itemID or (row.itemKey.itemSuffix or 0)~=0
        or row.status~=0 or row.quantity>self:AvailableToLink(p) or self:FindAuction(row.auctionID) then return false end
    p.auctions[#p.auctions+1]={id=row.auctionID,qty=row.quantity,originalQty=row.quantity,status="Listed",at=time()}
    return true
end
function L:AuctionStatus(id,status)
    local p,a=self:FindAuction(id)
    if not a or a.status=="Reconciled" then return false end
    -- Do not let a stale owned list reverse a terminal event.
    if a.status=="Cancelled" or a.status=="Expired" or a.status=="Returned (manual)" or a.status=="Sold - record proceeds" then return false end
    a.status=status
    return true
end
function L:ReconcileAuction(p,id,net,fee,qty)
    local found,a=self:FindAuction(id)
    if found~=p or not a or (a.status~="Sold - record proceeds" and a.status~="Listed" and a.status~="Unknown - verify") then return false end
    qty=qty or a.qty
    if not positive(qty) or qty>a.qty or not self:RecordSale(p,qty,net,fee) then return false end
    a.originalQty=a.originalQty or a.qty
    a.qty=a.qty-qty
    if a.qty==0 then a.status="Reconciled" end
    return true
end
function L:OwnedRows()
    if not C_AuctionHouse or type(C_AuctionHouse.GetOwnedAuctions)~="function" then return {} end
    local ok,rows=pcall(C_AuctionHouse.GetOwnedAuctions)
    return ok and type(rows)=="table" and rows or {}
end
function L:Candidates(p)
    local result={}
    for _,r in ipairs(self:OwnedRows()) do
        if r.itemKey and r.itemKey.itemID==p.itemID and (r.itemKey.itemSuffix or 0)==0
            and r.status==0 and positive(r.quantity) and r.quantity<=self:AvailableToLink(p)
            and not self:FindAuction(r.auctionID) then result[#result+1]=r end
    end
    return result
end
-- Read-only mailbox assistance. Never take attachments or assume that a
-- matching item name belongs to a specific flip; the player confirms.
function L:SaleInvoices(p,expectedQty)
    local matches={}
    if not p or not MailFrame or not MailFrame:IsShown() or not GetInboxNumItems
        or not GetInboxInvoiceInfo or not GetInboxHeaderInfo then return matches end
    local n=GetInboxNumItems()
    if type(n)~="number" then return matches end
    for i=1,n do
        local kind,name,_,_,_,deposit,_,_,_,_,qty=GetInboxInvoiceInfo(i)
        local _,_,_,_,cash=GetInboxHeaderInfo(i)
        if kind=="seller" and name==p.name and positive(qty) and qty<=self:Remaining(p)
            and (not expectedQty or qty==expectedQty) and type(deposit)=="number"
            and deposit>=0 and type(cash)=="number" and cash>0 and cash>=deposit then
            matches[#matches+1]={qty=qty,net=cash-deposit}
        end
    end
    return matches
end
function L:Stats()
    local d=self:DB()
    local s={open=0,closed=0,invested=0,realized=0,pending=0}
    if not d then return s end
    for _,p in ipairs(d.lots) do
        if self:Remaining(p)>0 then s.open=s.open+1 else s.closed=s.closed+1 end
        s.invested=s.invested+p.cost-math.floor(p.cost*(p.soldQty or 0)/p.qty)
        s.realized=s.realized+self:Realized(p)
    end
    for _ in pairs(d.pending) do s.pending=s.pending+1 end
    return s
end

local function refresh() if FF.UI and FF.UI.RefreshLedger then FF.UI:RefreshLedger() end end
local f=CreateFrame("Frame")
for _,e in ipairs({"OWNED_AUCTIONS_UPDATED","AUCTION_CANCELED","AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION"}) do
    pcall(f.RegisterEvent,f,e)
end
f:SetScript("OnEvent",function(_,event,a,b,c)
    local changed=false
    if event=="AUCTION_CANCELED" and a then changed=L:AuctionStatus(a,"Cancelled")
    elseif event=="AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION" and c then
        if a==4 then changed=L:AuctionStatus(c,"Sold - record proceeds")
        elseif a==5 then changed=L:AuctionStatus(c,"Expired") end
    elseif event=="OWNED_AUCTIONS_UPDATED" then
        for _,r in ipairs(L:OwnedRows()) do
            if r.status==1 and positive(r.auctionID) then changed=L:AuctionStatus(r.auctionID,"Sold - record proceeds") or changed end
        end
        -- Missing from the owned list is NOT proof of sale or cancellation.
    end
    if changed or event=="OWNED_AUCTIONS_UPDATED" then refresh() end
end)
