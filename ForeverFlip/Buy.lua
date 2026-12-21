-- Forever blocks protected purchase functions in addon code. This module
-- only searches, calculates, prepares the native buy UI and monitors quotes.
-- It never calls PlaceBid, StartCommoditiesPurchase or ConfirmCommoditiesPurchase.
local _,FF=...
local M,T,L=FF.Market,FF.Trading,FF.Ledger
local B={}
FF.Buy=B
local frame=CreateFrame("Frame")
local IDLE,MAX_SEARCH=12,60
local searchEvents={ITEM_SEARCH_RESULTS_RECEIVED=true,COMMODITY_SEARCH_RESULTS_RECEIVED=true,
    ITEM_SEARCH_RESULTS_UPDATED=true,ITEM_SEARCH_RESULTS_ADDED=true,
    COMMODITY_SEARCH_RESULTS_UPDATED=true,COMMODITY_SEARCH_RESULTS_ADDED=true}
local function ready()
    return C_AuctionHouse and C_AuctionHouse.IsThrottledMessageSystemReady
        and C_AuctionHouse.IsThrottledMessageSystemReady()
end
local function house()
    if AuctionHouseFrame and AuctionHouseFrame:IsShown() then return AuctionHouseFrame end
    if AuctionFrame and AuctionFrame:IsShown() then return AuctionFrame end
end
local function keyEquals(a,b)
    return type(a)=="table" and type(b)=="table" and a.itemID==b.itemID
        and (a.itemLevel or 0)==(b.itemLevel or 0) and (a.itemSuffix or 0)==(b.itemSuffix or 0)
        and (a.battlePetSpeciesID or 0)==(b.battlePetSpeciesID or 0)
end
local function notify()
    if FF.UI and FF.UI.RefreshReview then FF.UI:RefreshReview() end
    if FF.UI and FF.UI.RefreshNativeGuard then FF.UI:RefreshNativeGuard() end
    if FF.UI and FF.UI.RefreshLedger then FF.UI:RefreshLedger() end
end
function B:End(message)
    self.active=nil
    self.nativeSummary=nil
    self.message=message
    notify()
end
function B:Cancel()
    self:End("Review closed.")
end
local function send(method,...)
    if not C_AuctionHouse or type(C_AuctionHouse[method])~="function" then B:End("Required auction API unavailable: "..method); return false end
    B.sending=true
    local ok,err=pcall(C_AuctionHouse[method],...)
    B.sending=false
    if not ok then
        B:End("Auction search rejected: "..method)
        if FF.Print then FF:Print(tostring(err)) end
    end
    return ok
end
local function hookQueries()
    if B.hooked or not hooksecurefunc or not C_AuctionHouse then return end
    B.hooked=true
    for _,method in ipairs({"SendBrowseQuery","SendSearchQuery","SendSellSearchQuery",
        "SearchForItemKeys","SearchForFavorites","ReplicateItems"}) do
        if type(C_AuctionHouse[method])=="function" then pcall(hooksecurefunc,C_AuctionHouse,method,function(...)
            if B.opening and method=="SendSearchQuery" and keyEquals((...),B.opening.key) then
                B.opening.nativeRequested=true
            end
            if B.active and not B.sending then
                B:End("Another auction search started. Recheck before buying.")
            end
        end) end
    end
end
-- Observe the native user's buyout; do not invoke or replace protected
-- functions. Unlike the safety guard, the purchase journal survives closing
-- the review so additional copies bought in WoW are still recorded.
B.itemRequests={}
B.interested={}
local function purchaseItem(id)
    local p=L:HasOpenItem(id)
    return B.interested[id] or (p and {id=id,name=p.name,icon=p.icon})
end
function B:ObserveItemBid(auctionID,amount)
    local h=house()
    local f=h and h.ItemBuyFrame
    local k=f and f:IsShown() and f.itemKey
    if not k or type(k.itemID)~="number" or (k.itemSuffix or 0)~=0 then return end
    local op=purchaseItem(k.itemID)
    if not op then return end
    local r=f.ItemList and f.ItemList.GetSelectedEntry and f.ItemList:GetSelectedEntry()
    if not r or r.auctionID~=auctionID then
        r=nil
        local C=C_AuctionHouse
        if not C.GetNumItemSearchResults or not C.GetItemSearchResultInfo then return end
        for i=1,C.GetNumItemSearchResults(k) do
            local row=C.GetItemSearchResultInfo(k,i)
            if row and row.auctionID==auctionID then r=row; break end
        end
    end
    if not r or not keyEquals(r.itemKey,k) or r.buyoutAmount~=amount or r.containsOwnerItem or r.containsAccountItem then return end
    local _,_,qty,cost=M.DetailPrice(r,k.itemID,false)
    if qty and cost==amount then self.itemRequests[auctionID]={op=op,qty=qty,cost=cost,at=GetTime()} end
    for id,q in pairs(self.itemRequests) do if GetTime()-q.at>120 then self.itemRequests[id]=nil end end
end
-- Record the user's actual confirmation separately from the transient
-- review. A quote alone never creates a purchase or a pending entry.
function B:ObserveCommodityConfirm(id,qty)
    local q=self.observedQuote
    self.observedQuote=nil
    if not q or q.op.id~=id or q.qty~=qty or GetTime()-q.at>30 then return end
    if self.commodityRequest then L:Fail(self.commodityRequest.pending,true) end
    q.at=GetTime()
    q.pending=L:Begin(q.op,qty,q.cost,"commodity")
    if not q.pending then return end
    self.commodityRequest=q
    self.verifiedQuote=nil
    if FF.UI then
        FF.UI.ledgerPage=1
        if FF.UI.ledgerScroll then FF.UI.ledgerScroll.offset=0 end
    end
    notify()
end
function B:CheckPending()
    local q=self.commodityRequest
    if not q then return end
    local age=GetTime()-q.at
    if age>=8 and not q.warned then
        q.warned=true
        local d=L:DB()
        if d and d.pending[q.pending] then
            L:Fail(q.pending,true)
            if FF.Print then FF:Print("Purchase not confirmed. Check delivery and total paid, then click the purchase in My Flips.") end
            notify()
        end
    end
    if age>120 then self.commodityRequest=nil end
end
local function hookPurchases()
    if B.purchaseHooked or not hooksecurefunc or not C_AuctionHouse then return end
    B.purchaseHooked=true
    if type(C_AuctionHouse.PlaceBid)=="function" then
        pcall(hooksecurefunc,C_AuctionHouse,"PlaceBid",function(id,amount)
            pcall(B.ObserveItemBid,B,id,amount)
        end)
    end
    if type(C_AuctionHouse.ConfirmCommoditiesPurchase)=="function" then
        pcall(hooksecurefunc,C_AuctionHouse,"ConfirmCommoditiesPurchase",function(id,qty)
            pcall(B.ObserveCommodityConfirm,B,id,qty)
        end)
    end
end
local function searchMessage(message)
    if B.message==message then return end
    B.message=message
    if FF.UI and FF.UI.RefreshReview then FF.UI:RefreshReview() end
end
local function query(s,now)
    s.at,s.eventAt,s.pageCount,s.progressCount=now,nil,nil,nil
    s.started=s.started or now
    return send("SendSearchQuery",s.key,{{sortOrder=0,reverseSort=false},{sortOrder=1,reverseSort=false}},s.phase=="search")
end
function B:Start(op,direct)
    if self.active then self:Cancel() end
    self.nativeSummary=nil
    self.observation=nil
    self.op=op
    if not op or not house() then self:End("Open the Auction House first."); return false end
    if FF:IsScanning() then self:End("Stop the scan before reviewing a purchase."); return false end
    if M.IsEquipment(op.category) and not op.vendor then self:End("Gear requires manual purchase until exact variants are supported."); return false end
    if not C_AuctionHouse or not C_AuctionHouse.MakeItemKey or not C_AuctionHouse.SendSearchQuery then
        self:End("Auction searches unavailable."); return false
    end
    hookQueries(); hookPurchases()
    self.interested[op.id]=op
    local key=C_AuctionHouse.MakeItemKey(op.id)
    self.active={op=op,key=key,snapshot=FF.market and FF.market.latest,phase="searchSend",at=GetTime(),direct=direct==true and not op.overLimit}
    local canSearch=ready()
    self.message=canSearch and "Checking live listings..." or "Waiting for Auction House..."
    notify()
    if canSearch then
        self.active.phase="search"
        return query(self.active,GetTime())
    end
    return true -- wait briefly for permitted search API
end
local function rows(s)
    local C=C_AuctionHouse
    local n=s.kind=="commodity" and C.GetNumCommoditySearchResults(s.op.id) or C.GetNumItemSearchResults(s.key)
    if type(n)~="number" or n<0 then return end
    local out={}
    for i=1,n do
        local r
        if s.kind=="commodity" then
            r=C.GetCommoditySearchResultInfo(s.op.id,i)
            if not r or r.itemID~=s.op.id then return end
            if type(r.unitPrice)~="number" or type(r.quantity)~="number" then return end
            if r.unitPrice>0 then out[#out+1]={qty=r.quantity,total=r.unitPrice*r.quantity,own=r.containsOwnerItem or r.containsAccountItem} end
        else
            r=C.GetItemSearchResultInfo(s.key,i)
            if not r or not keyEquals(r.itemKey,s.key) then return end
            if r.buyoutAmount and r.buyoutAmount>0 then
                if M.IsEquipment(s.op.category) and not M.IsPlainEquipmentLink(r.itemLink,s.op.id) then return end
                if type(r.auctionID)~="number" then return end
                local qty,total,purchaseQty,purchaseCost=M.DetailPrice(r,s.op.id,false)
                if not qty then return nil end
                out[#out+1]={qty=qty,total=total,id=r.auctionID,purchaseQty=purchaseQty,purchaseCost=purchaseCost,own=r.containsOwnerItem or r.containsAccountItem}
            end
        end
    end
    return out
end
local function full(s)
    if s.kind=="commodity" then return C_AuctionHouse.HasFullCommoditySearchResults and C_AuctionHouse.HasFullCommoditySearchResults(s.op.id) end
    return C_AuctionHouse.HasFullItemSearchResults and C_AuctionHouse.HasFullItemSearchResults(s.key)
end
local function build(s)
    B.observation=nil
    if not full(s) then return nil,"Live price results are incomplete. Review again." end
    local list=rows(s)
    if not list then return nil,"Incomplete live listings. Try again." end
    if not s.op.vendor and (FF.settings.minSold or 0)>0 then
        local d=FF.Demand and FF.Demand:Lookup(s.op.id,s.op.category,FF.marketKey,time())
        if not d or d.daily<FF.settings.minSold then return nil,"Sales data no longer meets your minimum sold/day." end
    end
    local ceiling=FF.Demand and FF.Demand:PriceCeiling(s.op.id,s.op.category,FF.marketKey,time())
    local p,err,observation=T.Plan(s.op,list,FF.settings,GetMoney(),ceiling)
    B.observation=observation
    local latest=FF.market and FF.market.latest
    if observation and observation.available==0 and latest and latest.scope=="all" and s.snapshot==latest then
        local current={levels={}}
        for _,r in ipairs(list) do
            local unit=math.ceil(r.total/r.qty)
            current.levels[unit]=(current.levels[unit] or 0)+r.qty
        end
        observation.possibleSold=M.PossibleSold(latest.book[s.op.id],current,time())
    end
    if p and (FF.settings.maxQuantity or 0)>0 and p.qty>FF.settings.maxQuantity then
        p,err=nil,"Live quantity exceeds your Max quantity filter."
    end
    if observation and s.snapshot==latest and FF.UI and FF.UI.LiveReview then
        FF.UI:LiveReview(s.op,list,p)
    end
    return p,err
end
local function nativeFrame(s)
    local h=house()
    if not h then return end
    return s.kind=="commodity" and h.CommoditiesBuyFrame or h.ItemBuyFrame
end
local function panelMatches(s)
    local f=nativeFrame(s)
    if not f or not f:IsShown() then return false end
    if s.kind=="commodity" then
        return f.BuyDisplay and f.BuyDisplay.GetItemID and f.BuyDisplay:GetItemID()==s.op.id
    end
    return not f.itemKey or keyEquals(f.itemKey,s.key)
end
local function dialog(s)
    local h=house()
    local d=h and h.BuyDialog
    if d and d:IsShown() and d.itemID==s.op.id then return d end
end
local function summary(s,p)
    local stack=s.kind=="item" and p.stacks[1]
    if s.kind=="item" and not stack then return nil end
    local qty=stack and stack.qty or p.qty
    local cost=stack and stack.total or p.cost
    local net=(p.sell-(s.op.vendor and 0 or math.ceil(p.sell*M.AH_FEE_PCT/100)))*qty-cost
    if net<=0 then return nil end
    return {op=s.op,qty=qty,cost=cost,cap=p.cap,sell=p.sell,net=net,stack=stack,overLimit=p.overLimit}
end
-- Populate only the ordinary native quantity/selection UI. Do not invoke
-- its secure buy button, the dialog's buy method, or any protected API.
local function setNativeSelection(s,p)
    local h=house()
    local f=nativeFrame(s)
    local plan=summary(s,p)
    if not f or not f:IsShown() or not plan then return false,"Native buy panel unavailable." end
    if s.kind=="commodity" then
        local d=f.BuyDisplay
        if not d or not d.GetItemID or d:GetItemID()~=s.op.id or not d.SetQuantitySelected
            or not d.GetQuantitySelected or not d.TotalPrice or not d.TotalPrice.GetAmount then
            return false,"Native quantity field unavailable. Enter the verified quantity yourself."
        end
        -- Use the same non-purchasing selection event as the ordinary native
        -- price list and quantity field. It keeps both displays synchronized.
        local ev=AuctionHouseFrameMixin and AuctionHouseFrameMixin.Event and AuctionHouseFrameMixin.Event.CommoditiesQuantitySelectionChanged
        if h.TriggerEvent and ev then h:TriggerEvent(ev,plan.qty)
        else d:SetQuantitySelected(plan.qty) end
        if d:GetQuantitySelected()~=plan.qty or d.TotalPrice:GetAmount()~=plan.cost then
            return false,"Native quantity/total does not match the live plan. Do not buy."
        end
    else
        local list=f.ItemList
        if not list or not list.SetSelectedEntryByCondition or not plan.stack then return false,"Select the verified auction stack manually." end
        list:SetSelectedEntryByCondition(function(r) return r.auctionID==plan.stack.id and r.buyoutAmount==plan.stack.total end,true)
    end
    s.plan=p
    B.nativeSummary=plan
    return true
end
-- An advisory-risk exception is accepted only from a review click.
-- Rechecking may shrink a plan, but it may not increase its quantity,
-- cost or risk (or lower its resale estimate) without a new review.
local function coveredBy(approval,p)
    if not p.overLimit then return true end
    return approval and approval.overLimit and p.qty<=approval.qty and p.cost<=approval.cost
        and p.sell>=approval.sell and p.smartLimit>=approval.smartLimit
        and p.smartReason==approval.smartReason
end
local function riskMessage(p)
    return (p.smartReason or "Large purchase.").." Review before buying."
end
local function clearPrepared(s)
    local f=nativeFrame(s)
    if s.kind=="commodity" and f and f.BuyDisplay and f.BuyDisplay.SetQuantitySelected then
        pcall(f.BuyDisplay.SetQuantitySelected,f.BuyDisplay,0)
    end
end

function B:Action(auto)
    local s=self.active
    if not s or s.phase~="review" or not house() then return false end
    -- Recompute immediately on click; shrinking a still-profitable tier
    -- does not require an additional review click.
    local p,err=build(s)
    if not p then self:End(err); return false end
    if p.overLimit and (auto or not coveredBy(s.plan,p)) then
        s.plan,s.direct,s.at=p,nil,GetTime()
        self.message=riskMessage(p)
        notify()
        return false
    end
    s.riskApproval=p.overLimit and p or nil
    local h=house()
    if not h.SelectBrowseResult then self:End("Native buy panel unavailable. Search this item manually."); return false end
    if not ready() then self.message="Auction searches busy. Click again when ready."; notify(); return false end
    s.phase,s.at,s.eventAt,s.plan="nativeSearch",GetTime(),nil,p
    s.started,s.retried,s.pageCount,s.progressCount=s.at,nil,nil,nil
    self.message="Verifying the native buy panel..."
    self.opening=s
    self.sending=true
    local ok,why=pcall(h.SelectBrowseResult,h,{itemKey=s.key,minPrice=p.cap,totalQuantity=p.qty})
    self.opening=nil
    self.sending=false
    if not ok then self:End("Could not open the native buy panel."); if FF.Print then FF:Print(tostring(why)) end; return false end
    if not nativeFrame(s) then self:End("Native buy panel unavailable."); return false end
    self.nativeSummary=summary(s,p)
    notify()
    -- SelectBrowseResult may already have requested this exact key.
    if s.nativeRequested or s.eventAt then return true end
    if ready() then return query(s,GetTime()) end
    s.waitingNative=true
    searchMessage("Waiting for Auction House...")
    return true
end
local function abortQuote(s,message)
    if s.badQuote then return end
    -- Cancel only a known, matching native dialog's price reservation.
    -- This is a cancellation, NOT a purchase or a protected-button click.
    -- The player must still cancel the visible Blizzard dialog.
    s.quote=nil
    B.observedQuote=nil
    s.badQuote=true
    B.message=message.." Cancel the WoW dialog; do not confirm."
    if dialog(s) and C_AuctionHouse.CancelCommoditiesPurchase then
        local ok=pcall(C_AuctionHouse.CancelCommoditiesPurchase)
        if not ok then B.message=message.." Cancel manually immediately." end
    end
    if FF.Print then FF:Print(B.message) end
    notify()
end
function B:Tick()
    local s=self.active
    if not s then return end
    local now=GetTime()
    if s.phase=="searchSend" then
        if now-s.at>15 then self:End("Auction search busy. Try again."); return end
        if ready() then
            s.phase,s.at="search",now
            searchMessage("Checking live listings...")
            query(s,now)
        end
    elseif s.phase=="search" or s.phase=="nativeSearch" then
        local native=s.phase=="nativeSearch"
        if not house() or (native and (dialog(s) or (now-s.started>3 and not panelMatches(s)))) then
            self:End("Buy panel changed. Recheck before buying."); return
        end
        if now-s.started>=MAX_SEARCH then
            self:End("Live results still incomplete. Recheck before buying."); return
        end
        if s.waitingNative and not s.eventAt then
            if ready() then
                s.waitingNative=nil
                searchMessage("Verifying the native buy panel...")
                query(s,now)
            elseif now-s.at>=15 then self:End("Auction House busy. Try again.") end
            return
        end
        -- Never trust a cached result before a matching response for this phase.
        -- After that, poll the result count in case a page event is missed.
        if s.eventAt and now-s.eventAt>=0.25 then
            if full(s) then
                if native and not panelMatches(s) then return end
                local p,err=build(s)
                if not p then self:End(err); return end
                if s.phase=="search" then
                    s.plan,s.phase,s.at=p,"review",now
                    if p.overLimit then
                        s.direct=nil
                        self.message=riskMessage(p)
                    elseif p.qty~=s.op.units then
                        self.message=string.format("Live quantity updated: %d to %d units.",s.op.units,p.qty)
                    else self.message="Live prices checked. Continue to the WoW buy panel." end
                    notify()
                else
                    if not coveredBy(s.riskApproval,p) then
                        clearPrepared(s)
                        self:End("Purchase risk changed. Recheck in ForeverFlip before buying."); return
                    end
                    local ok,msg=setNativeSelection(s,p)
                    if not ok then
                        self.message=msg
                        s.selectAt=s.selectAt or now
                        if now-s.selectAt>3 then self:End(msg) else notify() end
                        return
                    end
                    s.phase,s.at,s.eventAt="native",now,nil
                    self.message=string.format("Prepared %d live units. Confirm only the exact WoW total.",self.nativeSummary.qty)
                    notify()
                    if FF.UI and FF.UI.ShowNativeGuard then FF.UI:ShowNativeGuard() end
                end
                return
            end
            local C=C_AuctionHouse
            local count=s.kind=="commodity" and C.GetNumCommoditySearchResults(s.op.id) or C.GetNumItemSearchResults(s.key)
            if count and (not s.progressCount or count>s.progressCount) then
                s.progressCount,s.at=count,now
            end
            if count and (not s.pageCount or count>s.pageCount) then
                if ready() then
                    s.pageCount=count
                    searchMessage("Loading more listings ("..count.." received)...")
                    if s.kind=="commodity" then send("RequestMoreCommoditySearchResults",s.op.id)
                    else send("RequestMoreItemSearchResults",s.key) end
                    return
                end
                searchMessage("Waiting for Auction House...")
            end
        end
        if now-s.at>=IDLE then
            if s.retried then
                self:End(native and "WoW buy panel did not update. Check prices again." or "No complete live prices after retry. Try again.")
            elseif ready() then
                s.retried=true
                searchMessage("Checking live prices again (1/1)...")
                query(s,now)
            elseif now-s.at>=IDLE+15 then self:End("Auction House busy. Try again.")
            else searchMessage("Waiting for Auction House...") end
        end
    elseif s.phase=="review" then
        if now-s.at>30 then self:End("Review expired. Check live prices again.")
        elseif s.direct and ready() then s.direct=nil; self:Action(true) end
    elseif s.phase=="native" then
        if not panelMatches(s) then
            self:End("Native panel changed. Recheck before buying."); return
        end
        if s.quote and not dialog(s) and s.quote.at and now-s.quote.at>15 then s.quote=nil end
        if s.badQuote and not dialog(s) then
            self:End("Quote cancelled. Recheck live prices before trying again."); return
        end
        if not dialog(s) and s.eventAt and now-s.eventAt>=0.25 then
            s.eventAt=nil
            s.quote=nil
            s.badQuote=nil
            local p,err=build(s)
            if not p then
                -- Clear our own previously prepared quantity when no profitable
                -- units remain; do not touch protected buy buttons.
                clearPrepared(s)
                self:End(err.." Do not buy."); return
            end
            if not coveredBy(s.riskApproval,p) then
                clearPrepared(s)
                self:End("Purchase risk changed. Recheck in ForeverFlip before buying."); return
            end
            local ok,msg=setNativeSelection(s,p)
            if not ok then self:End(msg);return end
            self.message="Live quantity updated. Check the WoW total."
            notify()
        end
    end
end
for event in pairs(searchEvents) do pcall(frame.RegisterEvent,frame,event) end
for _,event in ipairs({"AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","COMMODITY_PRICE_UPDATED","COMMODITY_PRICE_UNAVAILABLE",
    "COMMODITY_PURCHASE_FAILED","COMMODITY_PURCHASED","AUCTION_HOUSE_PURCHASE_COMPLETED",
    "ADDON_ACTION_BLOCKED"}) do pcall(frame.RegisterEvent,frame,event) end
frame:SetScript("OnEvent",function(_,event,a,b)
    local s=B.active
    if event=="COMMODITY_PURCHASED" or event=="AUCTION_HOUSE_PURCHASE_COMPLETED" then
        if FF.UI then
            FF.UI.ledgerPage=1
            if FF.UI.ledgerScroll then FF.UI.ledgerScroll.offset=0 end
        end
        if event=="COMMODITY_PURCHASED" and B.observedQuote and B.observedQuote.op.id==a then B.observedQuote=nil end
    end
    if event=="AUCTION_HOUSE_SHOW" then hookPurchases(); return end
    if event=="COMMODITY_PRICE_UPDATED" then
        B.verifiedQuote=nil
        local h=house(); local d=h and h.BuyDialog
        local op=d and d:IsShown() and purchaseItem(d.itemID)
        if op and type(d.quantity)=="number" and d.quantity>0 and type(b)=="number" and b>0 then
            B.observedQuote={op=op,qty=d.quantity,cost=b,at=GetTime()}
        else B.observedQuote=nil end
    elseif event=="COMMODITY_PURCHASE_FAILED" or event=="COMMODITY_PRICE_UNAVAILABLE" then
        B.observedQuote=nil; B.verifiedQuote=nil
        if event=="COMMODITY_PURCHASE_FAILED" and B.commodityRequest then
            local q=B.commodityRequest
            B.commodityRequest=nil
            L:Fail(q.pending,GetTime()-q.at>=8)
            notify()
        end
    elseif event=="AUCTION_HOUSE_PURCHASE_COMPLETED" then
        local q=B.itemRequests[a]; B.itemRequests[a]=nil
        if q and GetTime()-q.at<=120 then
            local lot=L:ConfirmedPurchase(q.op,q.qty,q.cost,"item",a)
            if s and s.op.id==q.op.id then B:End(lot and ("Bought "..q.qty..". Saved in My Flips.") or "Purchase already recorded.")
            else notify() end
            return
        end
    elseif event=="COMMODITY_PURCHASED" then
        local q=B.commodityRequest
        if q and q.op.id==a and q.qty==b and GetTime()-q.at<=120 then
            B.commodityRequest=nil; B.verifiedQuote=nil
            -- A late response after manual confirmation/discard must not
            -- create another lot. Consume only the original request ID.
            local lot=L:Confirm(q.pending)
            -- A listing refresh may have arrived before the purchase event.
            if lot and q.warned then L:SyncOwned(false) end
            if s and s.op.id==a then B:End(lot and ("Bought "..b.." units. Saved in My Flips.") or "Purchase confirmed.")
            else notify() end
            return
        end
        -- Some clients do not expose the confirmation hook. Keep the
        -- verified quote briefly if the native panel closes before success.
        local verified=B.verifiedQuote
        if verified and verified.op.id==a and verified.qty==b and GetTime()-verified.at<=15 then
            B.verifiedQuote=nil
            local lot=L:ConfirmedPurchase(verified.op,b,verified.cost,"commodity")
            if s and s.op.id==a then B:End(lot and ("Bought "..b.." units. Saved in My Flips.") or "Check My Flips.")
            else notify() end
            return
        end
    end
    if not s then return end
    if event=="AUCTION_HOUSE_CLOSED" then
        B:End("Auction House closed.")
        if FF.UI and FF.UI.nativeGuard then FF.UI.nativeGuard:Hide() end
    elseif event=="ADDON_ACTION_BLOCKED" and a=="ForeverFlip" then
        B:End(s.phase=="native" and "WoW blocked quote cancellation. Cancel the native dialog manually. Do NOT confirm."
            or "WoW blocked an action. Do not buy until verified.")
    elseif searchEvents[event] and (s.phase=="search" or s.phase=="nativeSearch" or s.phase=="native") then
        local kind
        if event:find("COMMODITY",1,true) and a==s.op.id then kind="commodity"
        elseif event:find("ITEM",1,true) and keyEquals(a,s.key) then kind="item" end
        if kind and (not s.kind or kind==s.kind) then
            s.kind=kind
            s.waitingNative=nil
            if s.phase=="native" then s.eventAt=GetTime()
            elseif not s.eventAt then s.eventAt=GetTime(); s.at=s.eventAt end
        end
    elseif s.phase=="native" and s.kind=="commodity" and event=="COMMODITY_PRICE_UPDATED" then
        local d=dialog(s)
        if not d then return end -- quote not associated with this handoff
        local p=build(s)
        local plan=B.nativeSummary
        -- Fail closed on any price/quantity change; the native quote exposes
        -- totals/average, not individual allocations. It is not a price lock
        -- on resale. Never approve a different quantity or more expensive quote.
        if not s.badQuote and p and plan and coveredBy(s.riskApproval,p) and d.quantity==plan.qty and p.qty==plan.qty
            and type(a)=="number" and type(b)=="number" and a>0 and b>0
            and a<=math.min(plan.cap,p.cap) and b==plan.cost and b==p.cost and b<=GetMoney()
            and b<=FF.settings.maxSpend then
            s.quote={qty=plan.qty,total=b,at=GetTime()}
            B.verifiedQuote=B.observedQuote
            B.message=p.overLimit and "High quantity risk. Quote matches. Confirm only this exact total."
                or "Quote matches the verified plan. Confirm only this exact total in WoW."
            notify()
        else abortQuote(s,"Price or quantity changed.") end
    elseif s.phase=="native" and event=="COMMODITY_PRICE_UNAVAILABLE" and dialog(s) then
        abortQuote(s,"The profitable quantity is no longer available.")
    elseif s.phase=="native" and event=="COMMODITY_PURCHASE_FAILED" and s.kind=="commodity" then
        B:End("WoW reported the purchase failed.")
    elseif s.phase=="native" and event=="COMMODITY_PURCHASED" and s.kind=="commodity" and a==s.op.id then
        local q=s.quote
        if not s.badQuote and q and b==q.qty and GetTime()-q.at<=15 then
            local lot=L:ConfirmedPurchase(s.op,b,q.total,"commodity")
            B:End(lot and ("Bought "..b.." units. Saved in My Flips.") or "Purchase confirmed; ledger unavailable.")
        else B:End("Purchase received without a matching verified quote. Check your mail manually.") end
    elseif s.phase=="native" and s.kind=="item" and event=="AUCTION_HOUSE_PURCHASE_COMPLETED" then
        local plan=B.nativeSummary
        if plan and plan.stack and a==plan.stack.id then
            local lot=L:ConfirmedPurchase(s.op,plan.qty,plan.cost,"item",a)
            B:End(lot and ("Bought "..plan.qty.." units. Saved in My Flips.") or "Purchase confirmed; ledger unavailable.")
        end
    end
end)
local elapsed=0
frame:SetScript("OnUpdate",function(_,dt)
    if not B.active and not B.commodityRequest then return end
    elapsed=elapsed+dt
    if elapsed<.15 then return end
    elapsed=0
    B:CheckPending()
    if not B.active then return end
    local ok,err=pcall(B.Tick,B)
    if not ok then B:End("Review error. Do not buy until verified."); if FF.Print then FF:Print(tostring(err)) end end
end)
