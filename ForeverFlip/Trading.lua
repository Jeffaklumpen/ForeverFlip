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
function T.Plan(op,rows,settings,funds,saleCeiling)
    if not op or not positive(op.buy) or not positive(op.units) or not positive(op.sell) then return nil,"Invalid scan result." end
    local budget=math.max(0,math.min(settings.maxSpend or 100000,funds or 0))
    local observation={available=0,availableCost=0,cap=op.buy,budget=budget}
    local tiers,prices,levels={},{},{}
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
        levels[unit]=t.qty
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
    if op.vendor then
        local sell=M.VendorPrice(op.id)
        if not sell or sell~=op.sell then return fail("Vendor price unavailable or changed. Scan again.") end
        local qty,cost,cap,stacks=0,0,nil,{}
        for _,unit in ipairs(prices) do
            local t=tiers[unit]
            if unit>op.buy or unit>=sell or t.own>0 then break end
            if #t.stacks>0 then
                -- WoW confirms a single item auction at a time.
                table.sort(t.stacks,function(x,y) return x.id<y.id end)
                local stack=t.stacks[1]
                if stack.qty<=op.units and stack.total<=budget then
                    stacks[1]=stack
                    qty,cost,cap=stack.qty,stack.total,unit
                end
                break
            end
            local take=math.min(t.qty,math.floor((budget-cost)/unit))
            if take<=0 then break end
            qty,cost,cap=qty+take,cost+take*unit,unit
        end
        local net=qty*sell-cost
        if qty==0 or net<=0 or net<(settings.minProfit or 1000) then
            return fail("Live vendor profit is below your minimum or exceeds your budget.")
        end
        return {vendor=true,qty=qty,cost=cost,cap=cap,sell=sell,net=net,roi=100*net/cost,
            proceeds=qty*sell,stacks=stacks},nil,observation
    end
    local demand,held
    local smart=FF.Demand and FF.Demand.QuantityLimit
    if smart then
        demand=FF.Demand:Lookup(op.id,op.category,FF.marketKey,time())
        local exposure=FF.Ledger and FF.Ledger:Exposure() or {}
        held=exposure[op.id] or 0
    end
    local qty,cost=0,0
    local selected,best,bestRisk={},nil,nil
    local stopped
    for i,unit in ipairs(prices) do
        if unit>op.buy or i>5 then break end
        local t=tiers[unit]
        if t.own>0 then stopped="Your own stock is at the buy price."; break end
        if cost+t.cost>budget then
            stopped="Cheap stock costs more than your max spend / gold."
            break
        end
        qty,cost=qty+t.qty,cost+t.cost
        for _,stack in ipairs(t.stacks) do selected[#selected+1]=stack end
        if (settings.maxQuantity or 0)>0 and qty>settings.maxQuantity then
            stopped="Live quantity exceeds your Max quantity filter."
            break
        end
        local nextPrice=prices[i+1]
        if nextPrice then
            -- Every unbought auction, including our own, sets an upper bound
            -- on the resale price; own listings do not count as market support.
            local sell=math.min(op.sell,nextPrice-1,saleCeiling or math.huge)
            local netEach=sell-math.ceil(sell*M.AH_FEE_PCT/100)
            local proceeds=netEach*qty
            local net=proceeds-cost
            local roi=100*net/cost
            local support=tiers[nextPrice].other
            local limit,why,position
            if smart then
                limit,why,position=FF.Demand:QuantityLimit(demand,levels,qty,sell,held)
                if op.smartLimit and op.smartLimit<limit then
                    limit=op.smartLimit; why="Scan quantity cap reached."
                end
                observation.smartLimit=limit
                observation.held=held
                observation.smartReason=why
            end
            local overLimit=limit~=nil and qty>limit
            if netEach<=unit then stopped="The remaining listings leave no profitable price gap."
            elseif not op.historyBased and (sell>prices[1]*2 or support<math.max(2,math.ceil(qty*0.25))) then
                stopped="The live comparison price is too weak."
            elseif net<(settings.minProfit or 1000) then
                stopped="Live stock no longer meets your profit filters."
            else
                -- Prefer a complete profitable tier within the recommended
                -- size. A larger tier is an explicit-risk review alternative
                -- only, never silently preferred over the smaller safe plan.
                local previous=overLimit and bestRisk or (not overLimit and best)
                if not previous or net>previous.net then
                    local stacks={}
                    for j,stack in ipairs(selected) do stacks[j]=stack end
                    local candidate={qty=qty,cost=cost,cap=unit,sell=sell,net=net,roi=roi,proceeds=proceeds,stacks=stacks,
                        smartLimit=limit,smartReason=why,overLimit=overLimit,held=held,position=position}
                    if overLimit then bestRisk=candidate else best=candidate end
                end
            end
        else stopped="No live comparison price remains." end
    end
    best=best or bestRisk
    if not best then return fail(stopped or "No profitable live purchase meets your filters.") end
    observation.smartLimit=best.smartLimit
    observation.smartReason=best.smartReason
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

-- Removing a flip is a bookkeeping operation only. Keep minimal listing
-- identities so a later owned-auction refresh or sale mail cannot recreate
-- the deleted flip or attach its auctions to another purchase.
function L:IsIgnoredAuction(id)
    local d=self:DB()
    return d and d.ignoredAuctions and d.ignoredAuctions[id]~=nil or false
end
function L:DeleteLots(ids,groupItemID)
    local d=self:DB()
    if not d or type(ids)~="table" or #ids==0 then return false,"No flip selected." end
    local wanted,found={},{}
    for _,id in ipairs(ids) do
        if not positive(id) or wanted[id] then return false,"Invalid purchase selection." end
        wanted[id]=true
    end
    for _,p in ipairs(d.lots) do
        if wanted[p.id] then
            if groupItemID and p.itemID~=groupItemID then return false,"The flip changed. Reopen it." end
            found[p.id]=p
        elseif groupItemID and p.itemID==groupItemID then
            return false,"The flip changed. Reopen it before deleting."
        end
    end
    for id in pairs(wanted) do
        if not found[id] then return false,"The purchase no longer exists." end
    end
    d.ignoredAuctions=d.ignoredAuctions or {}
    d.ignoredPurchases=d.ignoredPurchases or {}
    d.ignoredManualSales=d.ignoredManualSales or {}
    local removedAt=time()
    local name,firstAt
    for _,p in pairs(found) do
        name=p.name; firstAt=math.min(firstAt or removedAt,p.at or removedAt)
        if p.kind=="item" and p.auctionID then d.ignoredPurchases[p.auctionID]=true end
        for _,a in ipairs(p.auctions or {}) do
            local imported=false
            for _,sale in ipairs(p.sales or {}) do
                if sale.auctionID==a.id and sale.source=="mail" then imported=true end
            end
            d.ignoredAuctions[a.id]={id=a.id,name=p.name,itemID=p.itemID,
                qty=a.qty,originalQty=a.originalQty or a.qty,buyout=a.buyout,
                at=a.at,status=a.status,soldAt=a.soldAt,soldSeenAt=a.soldSeenAt,
                imported=imported and a.status=="Reconciled",removedAt=removedAt}
        end
        for _,sale in ipairs(p.sales or {}) do
            if sale.manual and sale.source~="vendor" and positive(sale.qty) then
                d.ignoredManualSales[#d.ignoredManualSales+1]={name=p.name,qty=sale.qty,net=sale.net,at=sale.at}
            end
        end
    end
    if groupItemID then
        -- Also forget current unlinked listings for this entire item group.
        -- Retain the physical owned snapshot for purchase-risk calculations.
        for _,r in ipairs(d.owned and d.owned.rows or {}) do
            if r.itemID==groupItemID and not d.ignoredAuctions[r.id] then
                d.ignoredAuctions[r.id]={id=r.id,name=name,itemID=groupItemID,qty=r.qty,
                    originalQty=r.qty,buyout=r.buyout,at=firstAt,status="Listed",removedAt=removedAt}
            end
        end
    end
    for i=#d.lots,1,-1 do
        if wanted[d.lots[i].id] then table.remove(d.lots,i) end
    end
    if self.undo then for _,p in pairs(found) do self.undo[p.itemID]=nil end end
    return true,#ids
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
        vendorPrice=op.vendor and op.sell or nil,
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
function L:HasOpenItem(itemID)
    local d=self:DB()
    if not d then return end
    for _,p in ipairs(d.lots) do
        if p.itemID==itemID and self:Remaining(p)>0 then return p end
    end
end
function L:ConfirmedPurchase(op,qty,cost,kind,auctionID)
    local d=self:DB()
    if not d then return end
    if kind=="item" and auctionID then
        if d.ignoredPurchases and d.ignoredPurchases[auctionID] then return nil end
        for _,p in ipairs(d.lots) do
            if p.kind=="item" and p.auctionID==auctionID then return nil end
        end
    end
    local id=self:Begin(op,qty,cost,kind,auctionID)
    return id and self:Confirm(id)
end
-- Recheck the exact row shown to the player. A resort or refresh must
-- never silently change which auction an action selects.
function L:LiveListing(choice)
    if not choice or choice.marketKey~=FF.marketKey or self:IsIgnoredAuction(choice.id) then return end
    local ah=C_AuctionHouse
    if ah and ah.HasFullOwnedAuctionResults then
        local ok,full=pcall(ah.HasFullOwnedAuctionResults)
        if not ok or not full then return end
    end
    for _,r in ipairs(self:OwnedRows()) do
        local k=r.itemKey
        if r.auctionID==choice.id and r.status==0 and k and k.itemID==choice.itemID
            and (k.itemSuffix or 0)==0 and (k.battlePetSpeciesID or 0)==0
            and r.quantity==choice.qty and r.buyoutAmount==choice.buyout then return r end
    end
end
-- A listing can corroborate the quantity but never the original purchase cost.
-- Offer a link only when there is a single unallocated match on this market.
function L:PendingListing(p)
    local d=self:DB()
    local snap=d and d.owned
    if not p or not snap or d.pending[p.id]~=p or p.status=="Awaiting confirmation"
        or snap.marketKey~=FF.marketKey or not FF.marketKey or not snap.at or not p.at or snap.at<p.at then return end
    for _,other in pairs(d.pending) do
        if other~=p and other.itemID==p.itemID and other.qty==p.qty then return end
    end
    local match
    for _,r in ipairs(snap.rows) do
        if r.itemID==p.itemID and r.qty==p.qty and positive(r.buyout) and (r.seenAt or snap.at)>=p.at
            and not self:IsIgnoredAuction(r.id) and not self:FindAuction(r.id) then
            if match then return end
            match={id=r.id,itemID=r.itemID,qty=r.qty,buyout=r.buyout,marketKey=snap.marketKey}
        end
    end
    return match
end

function L:VerifyPending(p,choice)
    local d=self:DB()
    if not d or not p or d.pending[p.id]~=p or p.status=="Awaiting confirmation" then return end
    local row
    if choice then
        local match=self:PendingListing(p)
        if not match or match.id~=choice.id or match.buyout~=choice.buyout then return end
        row=self:LiveListing(match)
        if not row then return end
    end
    local status=p.status
    local lot=self:Confirm(p.id)
    if row and not self:Link(lot,row) then
        table.remove(d.lots,1)
        p.status=status
        d.pending[p.id]=p
        return
    end
    lot.manualConfirmation=true
    if row then lot.explicitListing=true end
    self:SyncOwned(false)
    return lot
end

function L:AddManualPurchase(op,qty,cost,choice)
    local row
    if choice then
        row=self:LiveListing(choice)
        if not row or choice.itemID~=op.id or choice.qty>qty or self:FindAuction(choice.id) then return end
    end
    local p=self:ConfirmedPurchase(op,qty,cost,"manual")
    if p then
        if row and not self:Link(p,row) then table.remove(self:DB().lots,1); return end
        p.manualConfirmation=true
        if row then p.explicitListing=true end
        self:SyncOwned(false)
    end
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
    if not p or not positive(qty) or qty>self:Remaining(p) or type(net)~="number" or net<=0 or net%1~=0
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
-- A lost deposit belongs to a particular listing, not a new purchase.
-- Its amount is charged only on a verified terminal return/cancel/expiry.
local function returned(a)
    return a.status=="Cancelled" or a.status=="Expired" or a.status=="Returned (manual)"
end
function L:RecordAuctionFee(p,id,amount,source)
    local lot,a=self:FindAuction(id)
    if lot~=p or not a or not returned(a) or a.depositRecorded
        or type(amount)~="number" or amount<0 or amount%1~=0 then return false end
    if amount==0 and source~="auto" then return false end
    a.depositRecorded=true; a.lostDeposit=amount
    a.depositNeedsReview=nil
    if amount>0 then
        p.lostFees=(p.lostFees or 0)+amount
        p.sales[#p.sales+1]={qty=0,net=0,fee=amount,at=time(),
            manual=source~="auto",source=source or "manual",auctionID=id,kind="deposit"}
    end
    return true
end
local function depositFor(a,remaining)
    if not a or a.deposit==nil then return nil end
    if remaining==(a.originalQty or a.qty) then return a.deposit end
    if a.depositUnit then return a.depositUnit*remaining end
end
function L:RecordLostDeposit(p,a)
    if not p or not a or not returned(a) or a.depositRecorded then return false end
    local amount=depositFor(a,math.min(a.qty,a.lastOwnedQty or a.qty))
    if amount==nil then a.depositNeedsReview=true; return false end
    return self:RecordAuctionFee(p,a.id,amount,"auto")
end
function L:AttachDeposit(p,a,quote)
    if not p or not a or not quote or quote.itemID~=p.itemID
        or quote.qty~=(a.originalQty or a.qty) or quote.buyout~=a.buyout
        or type(quote.amount)~="number" or quote.amount<0 or quote.amount%1~=0 then return false end
    if a.deposit==nil then
        a.deposit=quote.amount
        if quote.unit and quote.unit*quote.qty==quote.amount then a.depositUnit=quote.unit end
        a.depositSource="native"
    end
    self:RecordLostDeposit(p,a)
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
        or row.status~=0 or row.quantity>self:AvailableToLink(p) or self:IsIgnoredAuction(row.auctionID)
        or self:FindAuction(row.auctionID) then return false end
    local a={id=row.auctionID,qty=row.quantity,originalQty=row.quantity,lastOwnedQty=row.quantity,status="Listed",at=time(),buyout=row.buyoutAmount}
    p.auctions[#p.auctions+1]=a
    local d=self:DB()
    if d and d.depositQuotes then self:AttachDeposit(p,a,d.depositQuotes[a.id]) end
    return true
end
function L:AuctionStatus(id,status,origin)
    local p,a=self:FindAuction(id)
    if not a then
        local d=self:DB()
        a=d and d.ignoredAuctions and d.ignoredAuctions[id]
    end
    if not a or a.status=="Reconciled" then return false end
    -- A removal event can precede the sold row. Require the exact ID
    -- and preserve manual returns, partial returns and reallocated stock.
    if returned(a) then
        if status~="Sold - record proceeds" or a.status=="Returned (manual)"
            or a.qty~=(a.originalQty or a.qty) or (a.lastOwnedQty or a.qty)<a.qty
            or (p and self:AvailableToLink(p)<a.qty) then return false end
        if p then
            for i=#p.sales,1,-1 do
                local entry=p.sales[i]
                if entry.auctionID==id and entry.kind=="deposit" and entry.source=="auto" then
                    p.lostFees=math.max(0,p.lostFees-entry.fee)
                    table.remove(p.sales,i)
                    a.lostDeposit,a.depositRecorded=nil,nil
                end
            end
        end
        a.depositNeedsReview=nil
    end
    if a.status=="Sold - record proceeds" and status~=a.status then return false end
    if status=="Sold - record proceeds" then
        a.soldSeenAt=a.soldSeenAt or time()
        if origin=="notification" then a.soldAt=a.soldAt or time() end
    end
    a.status=status
    if p and returned(a) then self:RecordLostDeposit(p,a) end
    local d=self:DB()
    if status~="Listed" and d and d.owned then
        for i=#d.owned.rows,1,-1 do if d.owned.rows[i].id==id then table.remove(d.owned.rows,i) end end
    end
    return true
end
function L:ReconcileAuction(p,id,net,fee,qty)
    local found,a=self:FindAuction(id)
    if found~=p or not a or (a.status~="Sold - record proceeds" and a.status~="Listed" and a.status~="Unknown - verify") then return false end
    qty=qty or a.qty
    if not positive(qty) or qty>a.qty or not self:RecordSale(p,qty,net,fee) then return false end
    p.sales[#p.sales].auctionID=id
    a.originalQty=a.originalQty or a.qty
    a.qty=a.qty-qty
    if a.qty==0 then
        a.status="Reconciled"
        -- Paid sale mail may be the first sale evidence after an offline
        -- transaction. Remove the obsolete listing from the local snapshot.
        local d=self:DB()
        if d and d.owned then
            for i=#d.owned.rows,1,-1 do
                if d.owned.rows[i].id==id then table.remove(d.owned.rows,i) end
            end
        end
    end
    return true
end
function L:OwnedRows()
    if not C_AuctionHouse or type(C_AuctionHouse.GetOwnedAuctions)~="function" then return {},false end
    local ok,rows=pcall(C_AuctionHouse.GetOwnedAuctions)
    if not ok or type(rows)~="table" then return {},false end
    -- Forever reports the unit ask on owned commodity rows. Other ledger
    -- code (including paid invoices) uses stack totals. Normalize once at
    -- this boundary, without mutating Blizzard's cached tables.
    local normalized={}
    for i,r in ipairs(rows) do
        local n=r.quantity
        local unit=r.unitPrice
        if positive(n) and n>1 and not positive(unit) and r.isCommodity~=false then
            local commodity=r.isCommodity
            local ah=C_AuctionHouse
            local values=Enum and Enum.ItemCommodityStatus
            if commodity==nil and values and ah.GetItemCommodityStatus and r.itemKey then
                local valid,status=pcall(ah.GetItemCommodityStatus,r.itemKey.itemID)
                if valid and status~=nil and status==values.Item then commodity=false end
            end
            if commodity~=false then unit=r.buyoutAmount end
        end
        if positive(unit) and positive(n) then
            local row={}
            for k,v in pairs(r) do row[k]=v end
            row.buyoutAmount=unit*n
            row.unitPrice=unit
            normalized[i]=row
        else normalized[i]=r end
    end
    return normalized,true
end
-- Snapshot owned rows independently from the purchase guard. Old snapshots
-- are kept when the AH is closed; absence is not proof of a sale.
function L:SyncOwned(authoritative)
    local d=self:DB()
    if not d then return false end
    local rows,ok=self:OwnedRows()
    if not ok then return false end
    if C_AuctionHouse.HasFullOwnedAuctionResults then
        local valid,complete=pcall(C_AuctionHouse.HasFullOwnedAuctionResults)
        if not valid or not complete then return false end
    end
    if not authoritative and #rows==0 then return false end
    local byItem,owned,unlinkedSold={},{},{}
    local previous={}
    if d.owned and d.owned.marketKey==FF.marketKey then
        for _,r in ipairs(d.owned.rows or {}) do previous[r.id]=r end
    end
    for _,r in ipairs(rows) do
        if positive(r.auctionID) and r.status==1 then
            -- Sold rows can have zero remaining quantity or no item key.
            local lot=self:FindAuction(r.auctionID)
            if lot or self:IsIgnoredAuction(r.auctionID) then
                self:AuctionStatus(r.auctionID,"Sold - record proceeds","owned")
            elseif r.itemKey and positive(r.itemKey.itemID) and (r.itemKey.itemSuffix or 0)==0
                and (r.itemKey.battlePetSpeciesID or 0)==0 then
                unlinkedSold[r.itemKey.itemID]=true
            end
        elseif positive(r.auctionID) and positive(r.quantity) and r.itemKey and positive(r.itemKey.itemID)
            and (r.itemKey.itemSuffix or 0)==0 and (r.itemKey.battlePetSpeciesID or 0)==0 then
            local id=r.itemKey.itemID
            local p,a=self:FindAuction(r.auctionID)
            if a then
                if r.status==0 then a.lastOwnedQty=math.min(a.lastOwnedQty or r.quantity,r.quantity) end
                if positive(r.buyoutAmount) and a.status=="Listed" then
                    a.buyout=r.unitPrice and r.unitPrice*(a.originalQty or a.qty) or r.buyoutAmount
                end
            end
            if r.status==0 then
                local old=previous[r.auctionID]
                local unchanged=old and old.itemID==id and old.qty==r.quantity and old.buyout==r.buyoutAmount
                owned[#owned+1]={id=r.auctionID,itemID=id,qty=r.quantity,buyout=r.buyoutAmount,
                    seenAt=unchanged and old.seenAt or time()}
                if not self:IsIgnoredAuction(r.auctionID) then
                    byItem[id]=byItem[id] or {}; byItem[id][#byItem[id]+1]=r
                end
            end
        end
    end
    d.owned={at=time(),rows=owned,unlinkedSold=unlinkedSold,marketKey=FF.marketKey}
    -- Match by item ID, preferring AH purchases, oldest first. Never allocate more
    -- than the recorded remaining stock, or arbitrarily split one auction
    -- between purchase lots. If extra native stock exists, show it separately.
    for id,items in pairs(byItem) do
        local lots,capacity,unlinked={},0,0
        for i=#d.lots,1,-1 do
            local p=d.lots[i]
            if p.itemID==id and self:Remaining(p)>0 then
                lots[#lots+1]=p; capacity=capacity+self:AvailableToLink(p)
            end
        end
        table.sort(lots,function(a,b)
            if (a.vendorPrice~=nil)~=(b.vendorPrice~=nil) then return a.vendorPrice==nil end
            return a.id<b.id
        end)
        for _,r in ipairs(items) do if not self:FindAuction(r.auctionID) then unlinked=unlinked+r.quantity end end
        if unlinked<=capacity then
            table.sort(items,function(a,b) return a.auctionID<b.auctionID end)
            for _,r in ipairs(items) do
                if not self:FindAuction(r.auctionID) then
                    for _,p in ipairs(lots) do
                        if self:Link(p,r) then break end
                    end
                end
            end
        end
    end
    if FF.Deposits then FF.Deposits:Resolve(rows) end
    return true
end
function L:OwnedSummary(itemID,byAuction,linkedOnly)
    local d=self:DB(); local snap=d and d.owned
    if linkedOnly==nil then
        for _,p in ipairs(d and d.lots or {}) do
            if p.itemID==itemID and p.explicitListing then linkedOnly=true; break end
        end
    end
    local s={qty=0,count=0,ownLevels={},cancelDeposit=0,known=snap~=nil,at=snap and snap.at,marketKey=snap and snap.marketKey,gross=0,netEstimate=0}
    for _,r in ipairs(snap and snap.rows or {}) do
        if r.itemID==itemID and positive(r.buyout) then
            local unit=r.buyout/r.qty
            s.ownLevels[unit]=(s.ownLevels[unit] or 0)+r.qty
        end
        if r.itemID==itemID and not self:IsIgnoredAuction(r.id)
            and (not linkedOnly or (byAuction and byAuction[r.id]) or (not byAuction and self:FindAuction(r.id))) then
            local a=byAuction and byAuction[r.id]
            if not byAuction then a=select(2,self:FindAuction(r.id)) end
            s.changedAt=math.max(s.changedAt or 0,r.seenAt or 0)
            local fee=a and a.status=="Listed" and depositFor(a,r.qty)
            if fee and s.cancelDeposit then s.cancelDeposit=s.cancelDeposit+fee
            else s.cancelDeposit=nil end
            s.qty=s.qty+r.qty; s.count=s.count+1
            if positive(r.buyout) then
                -- Snapshot amounts are normalized stack totals.
                local unit=r.buyout/r.qty
                if not s.min or unit<s.min then s.minQty=r.qty
                elseif unit==s.min then s.minQty=s.minQty+r.qty end
                s.min=math.min(s.min or unit,unit); s.max=math.max(s.max or unit,unit)
                s.gross=s.gross+r.buyout
                s.netEstimate=s.netEstimate+math.max(0,r.buyout-math.ceil(unit*M.AH_FEE_PCT/100)*r.qty)
            else s.noPrice=true end
        end
    end
    return s
end
function L:Exposure()
    local d=self:DB()
    local remaining,listed,ignored={},{},{}
    if not d then return remaining end
    for _,p in ipairs(d.lots) do
        remaining[p.itemID]=(remaining[p.itemID] or 0)+math.max(0,self:Remaining(p))
    end
    for _,r in ipairs(d.owned and d.owned.rows or {}) do
        local target=self:IsIgnoredAuction(r.id) and ignored or listed
        target[r.itemID]=(target[r.itemID] or 0)+r.qty
    end
    for id,n in pairs(listed) do remaining[id]=math.max(n,remaining[id] or 0) end
    for id,n in pairs(ignored) do remaining[id]=(remaining[id] or 0)+n end
    -- Unconfirmed requests may already be purchases. Reserve their
    -- quantities until the player resolves them.
    for _,p in pairs(d.pending) do
        remaining[p.itemID]=(remaining[p.itemID] or 0)+p.qty
    end
    return remaining
end
function L:Groups()
    local d=self:DB(); local list,byID,byAuction={},{},{}
    for _,p in ipairs(d and d.lots or {}) do
        local g=byID[p.itemID]
        if not g then
            g={itemID=p.itemID,name=p.name,icon=p.icon,at=p.at,lots={},qty=0,cost=0,sold=0,proceeds=0,profit=0,remaining=0,remainingCost=0,lostFees=0,depositReview=0}
            byID[p.itemID]=g; list[#list+1]=g
        end
        g.explicitListing=g.explicitListing or p.explicitListing or false
        g.lots[#g.lots+1]=p
        for _,sale in ipairs(p.sales or {}) do
            if sale.source=="vendor" then g.vendorSold=(g.vendorSold or 0)+sale.qty end
        end
        if p.vendorPrice then
            g.vendorQty=(g.vendorQty or 0)+self:AvailableToLink(p)
        end
        g.qty=g.qty+p.qty; g.cost=g.cost+p.cost; g.sold=g.sold+(p.soldQty or 0)
        g.proceeds=g.proceeds+(p.proceeds or 0); g.profit=g.profit+self:Realized(p)
        g.lostFees=g.lostFees+(p.lostFees or 0)
        for _,a in ipairs(p.auctions or {}) do
            byAuction[a.id]=a
            if a.status=="Sold - record proceeds" and positive(a.qty) then g.awaiting=(g.awaiting or 0)+a.qty end
            if a.depositNeedsReview and not a.depositRecorded then g.depositReview=g.depositReview+1 end
        end
        g.remaining=g.remaining+self:Remaining(p)
        g.remainingCost=g.remainingCost+p.cost-math.floor(p.cost*(p.soldQty or 0)/p.qty)
    end
    for _,g in ipairs(list) do
        g.vendor=(g.vendorQty or 0)>0 or (g.vendorSold or 0)>0
        g.owned=self:OwnedSummary(g.itemID,byAuction,g.explicitListing)
        g.missing=math.max(0,g.owned.qty-g.remaining)
        g.notListed=g.owned.known and math.max(0,g.remaining-g.owned.qty) or nil
        -- Only estimate all outstanding stock when every tracked remaining
        -- item is listed and all buyout prices are known. Not actual earnings.
        if g.remaining>0 and g.owned.known and g.owned.qty==g.remaining and not g.owned.noPrice then
            g.expectedListedProfit=g.owned.netEstimate-g.remainingCost
        end
        g.status=g.missing>0 and (g.missing.." not tracked") or (g.owned.qty>0 and "Listed" or
            (g.remaining==0 and "Sold" or (g.owned.known and "In stock" or "Not checked")))
        local snapshot=d.owned
        if g.awaiting and g.remaining>0 then
            g.status=g.awaiting==g.remaining and "Sold - awaiting mail" or (g.awaiting.." sold - mail pending")
        elseif g.remaining>g.owned.qty and snapshot and snapshot.unlinkedSold
            and snapshot.unlinkedSold[g.itemID] and not g.vendor and not g.explicitListing then
            g.verifySold=true
            g.status="AH sale - verify"
        elseif g.missing==0 then
            local check,listed,returned=false,false,false
            for _,p in ipairs(g.lots) do
                local st=self:Status(p)
                if st=="Needs review" then check=true end
                if st=="Listed" then listed=true end
                if st=="Cancelled" or st=="Expired" or st=="Returned (manual)" then returned=true end
            end
            if check then g.status="Check sales"
            elseif g.vendorQty and g.vendorQty>0 and g.owned.qty==0 and g.vendorQty==g.remaining then g.status="Sell to vendor"
            elseif g.remaining>0 and g.owned.qty==0 then
                if listed then g.status="Check listings"
                elseif returned then g.status="Returned" end
            end
        end
    end
    for _,g in ipairs(list) do g.watch=M.Watch(FF.market,g,time(),FF.marketKey) end
    return list
end
function L:GroupByID(itemID)
    for _,g in ipairs(self:Groups()) do if g.itemID==itemID then return g end end
end

-- Only allocate unlisted stock. Prefer explicitly marked vendor buys
-- when the same item was also purchased for AH resale.
function L:VendorStock(g)
    local free=0
    for _,p in ipairs(g.lots) do free=free+self:AvailableToLink(p) end
    return math.max(0,math.min(free,g.remaining-g.owned.qty))
end
function L:RecordVendorSale(id,qty,price)
    local g=self:GroupByID(id)
    if not g or not positive(qty) or qty>self:VendorStock(g) then
        return false,"Check the quantity. Only unlisted stock can be sold to a vendor."
    end
    if not positive(price) or price~=M.VendorPrice(id) then return false,"Vendor price changed. Reopen this sale." end
    return self:SaveManual(id,nil,function()
        local remaining=qty
        for pass=1,2 do
            for i=#g.lots,1,-1 do
                local p=g.lots[i]
                if (p.vendorPrice~=nil)==(pass==1) then
                    local n=math.min(remaining,self:AvailableToLink(p))
                    if n>0 then
                        self:RecordSale(p,n,n*price,0)
                        p.sales[#p.sales].source="vendor"
                        remaining=remaining-n
                        if remaining==0 then return true end
                    end
                end
            end
        end
    end)
end

-- The simple sale form works on an item, not an individual purchase lot.
-- Confirmed auction sales get first priority; absent listings and unlisted
-- inventory may be used only after the player confirms actual sale proceeds.
-- Never treat a missing listing as a sale by itself.
function L:GroupSalePlan(itemID,qty)
    local g=self:GroupByID(itemID)
    if not g or not positive(qty) or qty>g.remaining then return nil,"Check the number sold." end
    if g.missing>0 then return nil,"Record the missing purchases first." end
    local d=self:DB()
    local snapshot=d and d.owned
    local live={}
    for _,r in ipairs(snapshot and snapshot.rows or {}) do live[r.id]=true end
    local plan,remaining={},qty
    local used={}
    local function take(p,a,n)
        local capacity=self:Remaining(p)-(used[p] or 0)
        n=math.min(remaining,n,capacity)
        if n>0 then
            plan[#plan+1]={p=p,auction=a,qty=n}
            remaining=remaining-n
            used[p]=(used[p] or 0)+n
        end
    end
    -- Server-confirmed sold auctions first, even if a cached owned snapshot
    -- has not caught up yet. Other matches require a refreshed owned list.
    for i=#g.lots,1,-1 do
        local p=g.lots[i]
        for _,a in ipairs(p.auctions or {}) do
            if a.status=="Sold - record proceeds" then take(p,a,a.qty) end
        end
    end
    if remaining>0 then
        local confirmed=qty-remaining
        local notListed=snapshot and math.max(0,g.remaining-g.owned.qty) or 0
        if not snapshot or qty>math.max(confirmed,notListed) then
            return nil,"Refresh your auctions first. The sale cannot be matched to items no longer listed."
        end
        for i=#g.lots,1,-1 do
            local p=g.lots[i]
            for _,a in ipairs(p.auctions or {}) do
                if (a.status=="Listed" or a.status=="Unknown - verify") and not live[a.id] and snapshot.at>=(a.at or 0) then take(p,a,a.qty) end
            end
        end
        -- Explicit AH sales draw from AH purchases before vendor stock.
        for pass=1,2 do
            for i=#g.lots,1,-1 do
                local p=g.lots[i]
                if (p.vendorPrice~=nil)==(pass==2) then take(p,nil,self:AvailableToLink(p)) end
            end
        end
    end
    if remaining>0 then return nil,"Could not match these units. Check the listing details in More options." end
    return plan
end
-- A group receipt must match the purchase and auction that the sale
-- planner will actually debit. Ambiguous split receipts require review.
function L:GroupInvoiceMatches(itemID,r)
    local plan=self:GroupSalePlan(itemID,r.qty)
    if not plan or #plan~=1 then return false end
    local part=plan[1]
    if part.auction then return FF.MailTracker:MatchesSelected(part.auction,r) end
    return not part.p.at or (r.arrived and r.arrived>=part.p.at-5)
end
function L:RecordGroupSale(itemID,qty,net)
    if not positive(qty) or not positive(net) or net<qty then return false,"Enter the actual number sold and sale income." end
    local plan,message=self:GroupSalePlan(itemID,qty)
    if not plan then return false,message end
    local recorded,paid=0,0
    for _,part in ipairs(plan) do
        recorded=recorded+part.qty
        -- Allocate copper exactly once, including rounding remainders.
        local cumulative=math.floor(net*recorded/qty)
        local amount=cumulative-paid
        paid=cumulative
        if part.auction then
            assert(self:ReconcileAuction(part.p,part.auction.id,amount,0,part.qty))
        else
            assert(self:RecordSale(part.p,part.qty,amount,0))
        end
    end
    return true
end
-- One session-local undo per item. Snapshot only this item's ledger and
-- refuse stale restores after any other change to its purchases or listings.
local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
local function equal(a,b)
    if a==b then return true end
    if type(a)~="table" or type(b)~="table" then return false end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function itemState(d,id)
    local lots,rows={},{}
    for _,p in ipairs(d.lots) do if p.itemID==id then lots[p.id]=p end end
    for _,r in ipairs(d.owned and d.owned.rows or {}) do
        if r.itemID==id then rows[r.id]=r end
    end
    return {lots=lots,rows=rows}
end
function L:SaveManual(id,invoice,write)
    local d=self:DB()
    local pending=false
    if invoice then
        for _,r in ipairs(d.mailJournal and d.mailJournal.rows or {}) do
            if r==invoice and not r.used then pending=true end
        end
    end
    if invoice and (not pending or not FF.MailTracker or not invoice.id) then
        return false,"Check the sale mail again."
    end
    local before=copy(itemState(d,id))
    local ok,why=write()
    if not ok then return false,why end
    if invoice then FF.MailTracker:MarkUsed(invoice) end
    self.undo=self.undo or {}
    self.undo[id]={db=d,before=before,after=copy(itemState(d,id)),owned=d.owned,mailID=invoice and invoice.id}
    return true
end
function L:UndoManual(id)
    local u=self.undo and self.undo[id]
    local d=self:DB()
    if not u or u.db~=d or not equal(itemState(d,id),u.after) then return false end
    local mail
    if u.mailID then
        for _,r in ipairs(d.mailJournal.rows) do if r.id==u.mailID then mail=r end end
        if not mail or not mail.used then return false end
    end
    for _,p in ipairs(d.lots) do
        local old=u.before.lots[p.id]
        if old and not equal(old,u.after.lots[p.id]) then
            p.soldQty,p.proceeds,p.lostFees=old.soldQty,old.proceeds,old.lostFees
            p.sales,p.auctions=old.sales,old.auctions
        end
    end
    -- Never resurrect a removed row over a newer server snapshot.
    if d.owned and d.owned==u.owned then
        for key,row in pairs(u.before.rows) do
            if not u.after.rows[key] then table.insert(d.owned.rows,row) end
        end
    end
    if mail then
        mail.used=nil
        mail.manualOnly=true
        mail.reason="Undone sale. Check manually."
        for i=#d.mailUsed,1,-1 do
            if d.mailUsed[i].journalID==mail.id then table.remove(d.mailUsed,i) end
        end
    end
    self.undo[id]=nil
    return true
end
-- Replacing a link is safe only while its full unsold quantity remains.
local function replaceable(a)
    return a and a.status=="Listed" and not a.depositRecorded and not a.soldSeenAt
        and a.qty==(a.originalQty or a.qty) and a.qty==(a.lastOwnedQty or a.qty)
end
function L:Candidates(p,current)
    local result={}
    local free=self:AvailableToLink(p)
    for _,r in ipairs(self:OwnedRows()) do
        local k=r.itemKey
        if k and k.itemID==p.itemID and (k.itemSuffix or 0)==0 and (k.battlePetSpeciesID or 0)==0
            and r.status==0 and positive(r.auctionID) and positive(r.quantity)
            and not self:IsIgnoredAuction(r.auctionID) then
            local _,linked=self:FindAuction(r.auctionID)
            local same=current and linked==current
            local replace=r.quantity>free or same
            if (not linked or same) and (not replace or (replaceable(current) and r.quantity<=free+current.qty)) then
                result[#result+1]={id=r.auctionID,itemID=p.itemID,qty=r.quantity,buyout=r.buyoutAmount,
                    marketKey=FF.marketKey,replaceID=replace and current.id or nil,same=same}
            end
        end
    end
    table.sort(result,function(a,b) return a.id<b.id end)
    return result
end
function L:ChooseListing(p,choice)
    local row=self:LiveListing(choice)
    if not row or not p or choice.itemID~=p.itemID then return false end
    local old,index
    if choice.replaceID then
        for i,a in ipairs(p.auctions) do if a.id==choice.replaceID then old,index=a,i end end
        if not replaceable(old) then return false end
    end
    if old and old.id==choice.id then
        if old.qty~=choice.qty then return false end
    else
        if self:FindAuction(choice.id) then return false end
        if old then table.remove(p.auctions,index) end
        if not self:Link(p,row) then
            if old then table.insert(p.auctions,index,old) end
            return false
        end
        index=#p.auctions
    end
    p.explicitListing=true
    self:SyncOwned(false)
    return true,index
end
-- Read-only mailbox assistance. Never take attachments or assume that a
-- matching item name belongs to a specific flip; the player confirms.
function L:SaleInvoices(p,expectedQty,selected)
    if FF.MailTracker then return FF.MailTracker:AvailableInvoices(p,expectedQty,selected) end
    local matches={}
    if selected then return matches end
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
-- Attribute cost as units sell, using exactly the rounding in Realized.
-- Sale and fee records are the source of truth, so Undo also fixes the chart.
function L:ProfitSeries(now,days)
    local events,first={},now
    local db=self:DB()
    for _,p in ipairs(db and db.lots or {}) do
        local sold,allocated=0,0
        for _,entry in ipairs(p.sales or {}) do
            sold=sold+(entry.qty or 0)
            local cost=math.floor(p.cost*sold/p.qty)
            local at=entry.at or p.at or now
            events[#events+1]={at=at,net=(entry.net or 0)-(entry.fee or 0)-(cost-allocated),qty=entry.qty or 0}
            allocated=cost
            first=math.min(first,at)
        end
    end
    -- Walk local calendar dates via noon so a DST change never duplicates
    -- or skips a day. The fallback is for headless tests without WoW date.
    local function day(at)
        if not date then return math.floor(at/86400)*86400 end
        local t=date("*t",at)
        t.hour,t.min,t.sec,t.isdst=12,0,0,nil
        return time(t)
    end
    local totals={}
    for _,e in ipairs(events) do
        if e.at<=now then
            local key=day(e.at)
            local point=totals[key] or {at=key,change=0,qty=0,count=0}
            totals[key]=point
            point.change=point.change+e.net
            point.qty=point.qty+e.qty
            point.count=point.count+1
        end
    end
    local series={total=0,qty=0,count=0}
    local keys,at,oldest={},day(now),day(first)
    repeat
        keys[#keys+1]=at
        at=day(at-86400)
    until (days and #keys>=days) or (not days and at<oldest)
    for i=#keys,1,-1 do
        local key=keys[i]
        local point=totals[key] or {at=key,change=0,qty=0,count=0}
        series.total=series.total+point.change
        series.qty=series.qty+point.qty
        series.count=series.count+point.count
        point.value=series.total
        series[#series+1]=point
    end
    return series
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
-- Some clients only report AuctionRemoved. That alone may be a sale.
-- Require a native cancel request for the same ID as well. A secure
-- post-hook can run after a synchronous notification. Never persist intent.
local cancels,removals={},{}
local function cancelEvidence(id,seen,other)
    local now=GetTime and GetTime() or time()
    for _,events in ipairs({cancels,removals}) do
        for key,at in pairs(events) do if now-at>10 then events[key]=nil end end
    end
    local p,a=L:FindAuction(id)
    if not p or not a or (a.status~="Listed" and a.status~="Unknown - verify") then return false end
    if other[id] then
        seen[id],other[id]=nil,nil
        return L:AuctionStatus(id,"Cancelled")
    end
    seen[id]=now
    return false
end
function L:ObserveCancel(id)
    if cancelEvidence(id,cancels,removals) then refresh() end
end
local f=CreateFrame("Frame")
for _,e in ipairs({"OWNED_AUCTIONS_UPDATED","AUCTION_CANCELED","AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION"}) do
    pcall(f.RegisterEvent,f,e)
end
f:SetScript("OnEvent",function(_,event,a,b,c)
    local changed=false
    if event=="AUCTION_CANCELED" and a then
        cancels[a],removals[a]=nil,nil
        changed=L:AuctionStatus(a,"Cancelled")
    elseif event=="AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION" and c then
        if a==4 then changed=L:AuctionStatus(c,"Sold - record proceeds","notification")
        elseif a==5 then changed=L:AuctionStatus(c,"Expired")
        elseif a==1 then
            -- Removal alone does not distinguish a cancellation from a sale.
            changed=cancelEvidence(c,removals,cancels) or L:AuctionStatus(c,"Unknown - verify")
        end
    elseif event=="OWNED_AUCTIONS_UPDATED" then
        changed=L:SyncOwned(true)
        -- Missing from the owned list is NOT proof of sale or cancellation.
    end
    if changed or event=="OWNED_AUCTIONS_UPDATED" then
        -- An invoice may already have been collected and cached before the
        -- auction update arrived. Retry with newly available evidence.
        if FF.MailTracker then FF.MailTracker:Process() end
        refresh()
    end
end)
