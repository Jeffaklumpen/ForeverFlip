-- User-click-only purchase review. There is deliberately no auto-buy loop.
local _,FF=...
local M,T,L=FF.Market,FF.Trading,FF.Ledger
local B={}
FF.Buy=B
local frame=CreateFrame("Frame")
local searchEvents={ITEM_SEARCH_RESULTS_UPDATED=true,ITEM_SEARCH_RESULTS_ADDED=true,
    COMMODITY_SEARCH_RESULTS_UPDATED=true,COMMODITY_SEARCH_RESULTS_ADDED=true}
local function ready()
    return C_AuctionHouse and C_AuctionHouse.IsThrottledMessageSystemReady
        and C_AuctionHouse.IsThrottledMessageSystemReady()
end
local function house()
    return (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown())
end
local function keyEquals(a,b)
    return type(a)=="table" and type(b)=="table" and a.itemID==b.itemID
        and (a.itemLevel or 0)==(b.itemLevel or 0) and (a.itemSuffix or 0)==(b.itemSuffix or 0)
        and (a.battlePetSpeciesID or 0)==(b.battlePetSpeciesID or 0)
end
local function notify()
    if FF.UI and FF.UI.RefreshReview then FF.UI:RefreshReview() end
    if FF.UI and FF.UI.RefreshLedger then FF.UI:RefreshLedger() end
end
function B:End(message,uncertain)
    local s=self.active
    if s and s.pending then L:Fail(s.pending,uncertain==true) end
    self.active=nil
    self.message=message
    notify()
end
function B:Cancel()
    local s=self.active
    if not s then return end
    if s.phase=="pending" then self:End("Purchase was sent; verify the unconfirmed entry in My Flips.",true)
    else
        if s.kind=="commodity" and (s.phase=="quote" or s.phase=="quoted") and C_AuctionHouse.CancelCommoditiesPurchase then
            s.phase="canceling"
            self.sending=true; pcall(C_AuctionHouse.CancelCommoditiesPurchase); self.sending=false
        end
        self:End("Review closed.")
    end
end
local function send(method,...)
    if type(C_AuctionHouse[method])~="function" then B:End("Required auction API unavailable."); return false end
    B.sending=true
    local ok,err=pcall(C_AuctionHouse[method],...)
    B.sending=false
    if not ok then
        B:End("Auction request rejected. No confirmed purchase.",B.active and B.active.pending~=nil)
        if FF.Print then FF:Print(tostring(err)) end
    end
    return ok
end
local function hookQueries()
    if B.hooked or not hooksecurefunc or not C_AuctionHouse then return end
    B.hooked=true
    for _,method in ipairs({"SendBrowseQuery","SendSearchQuery","SendSellSearchQuery",
        "SearchForItemKeys","SearchForFavorites","ReplicateItems","StartCommoditiesPurchase",
        "ConfirmCommoditiesPurchase","PlaceBid","CancelCommoditiesPurchase","RefreshItemSearchResults",
        "RefreshCommoditySearchResults","RequestMoreBrowseResults","RequestMoreItemSearchResults","RequestMoreCommoditySearchResults"}) do
        if type(C_AuctionHouse[method])=="function" then pcall(hooksecurefunc,C_AuctionHouse,method,function()
            if B.active and not B.sending then
                B:End("Another auction action interrupted review.",B.active.phase=="pending")
            end
        end) end
    end
end
function B:Start(op)
    if self.active then
        if self.active.phase=="pending" then return false,"Wait for the purchase result." end
        self:Cancel()
    end
    self.op=op
    if not op or not house() then self.message="Open the Auction House first."; notify(); return false end
    if FF:IsScanning() then self.message="Stop the scan before reviewing a purchase."; notify(); return false end
    if M.IsEquipment(op.category) then self.message="Gear requires manual purchase until exact variants are supported."; notify(); return false end
    if not ready() or not C_AuctionHouse.MakeItemKey or not C_AuctionHouse.SendSearchQuery then
        self.message="Auction searches are busy or unavailable. Try again."; notify(); return false
    end
    if not L:DB() then self.message="Character ledger unavailable."; notify(); return false end
    hookQueries()
    local key=C_AuctionHouse.MakeItemKey(op.id)
    self.active={op=op,key=key,phase="search",at=GetTime()}
    self.message="Checking live listings..."
    notify()
    return send("SendSearchQuery",key,{{sortOrder=0,reverseSort=false},{sortOrder=1,reverseSort=false}},false)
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
                if type(r.auctionID)~="number" then return end
                out[#out+1]={qty=r.quantity,total=r.buyoutAmount,id=r.auctionID,own=r.containsOwnerItem or r.containsAccountItem}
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
    if not full(s) then return nil,"Live price results are incomplete. Review again." end
    local list=rows(s)
    if not list then return nil,"Incomplete live listings. Try again." end
    return T.Plan(s.op,list,FF.settings,GetMoney())
end
local function same(a,b)
    if not a or not b or a.qty~=b.qty or a.cost~=b.cost or a.sell~=b.sell or a.net~=b.net then return false end
    if #a.stacks~=#b.stacks then return false end
    for i,x in ipairs(a.stacks) do local y=b.stacks[i]; if x.id~=y.id or x.qty~=y.qty or x.total~=y.total then return false end end
    return true
end
function B:Action()
    local s=self.active
    if not s or not house() or not ready() then return false end
    if s.phase=="review" then
        if GetTime()-s.at>10 then self:End("Review expired. Check live prices again."); return false end
        local p,err=build(s)
        if not p then self:End(err); return false end
        if not same(p,s.plan) then
            s.plan,s.at=p,GetTime(); self.message="Listings changed. Review the updated plan."; notify(); return false
        end
        if s.kind=="commodity" then
            s.phase,s.at="quote",GetTime()
            self.message="Requesting a server price quote..."
            notify()
            return send("StartCommoditiesPurchase",s.op.id,p.qty)
        else
            local stack=p.stacks[1]
            if not stack or stack.total>GetMoney() then self:End("No affordable stack remains."); return false end
            -- Each auction uses a single real click; never attempt multiple
            -- protected purchases from one click or from an event callback.
            s.stack=stack
            s.pending=L:Begin(s.op,stack.qty,stack.total,"item",stack.id)
            if not s.pending then self:End("Ledger entry could not be prepared."); return false end
            s.phase,s.at="pending",GetTime()
            self.message="Buying verified stack. Waiting for confirmation..."
            notify()
            return send("PlaceBid",stack.id,stack.total)
        end
    elseif s.phase=="quoted" then
        local p=s.plan
        local q=s.quote
        local duration=C_AuctionHouse.GetQuoteDurationRemaining and C_AuctionHouse.GetQuoteDurationRemaining()
        -- Require the server's non-expired quote and recheck all monetary limits.
        if type(duration)~="number" or duration<=0 or GetTime()-s.at>8 or not q
            or q.total>p.cost or q.unit>p.cap or q.total>GetMoney()
            or q.total>FF.settings.maxSpend or p.proceeds-q.total<FF.settings.minProfit
            or 100*(p.proceeds-q.total)/q.total<FF.settings.minROI then
            self:Cancel(); self.message="Quote expired or price changed. Review again."; notify(); return false
        end
        s.pending=L:Begin(s.op,p.qty,q.total,"commodity")
        if not s.pending then self:End("Ledger entry could not be prepared."); return false end
        s.phase,s.at="pending",GetTime(); self.message="Confirming quoted purchase..."
        notify()
        return send("ConfirmCommoditiesPurchase",s.op.id,p.qty)
    end
    return false
end
function B:Success()
    local s=self.active
    if not s or not s.pending then return end
    local lot=L:Confirm(s.pending)
    s.pending=nil
    self.active=nil
    self.message=lot and ("Bought "..lot.qty.." units. Saved in My Flips.") or "Purchase confirmed; ledger unavailable."
    notify()
end
function B:Tick()
    local s=self.active
    if not s then return end
    local now=GetTime()
    if s.phase=="search" then
        if now-s.at>20 then self:End("Live search timed out. Try again."); return end
        if s.eventAt and now-s.eventAt>=0.15 then
            if full(s) then
                local p,err=build(s)
                if not p then self:End(err); return end
                s.plan,s.phase,s.at=p,"review",now
                self.message="Live prices checked. Review before buying."
                notify()
            elseif ready() then
                s.eventAt=nil
                if s.kind=="commodity" then send("RequestMoreCommoditySearchResults",s.op.id)
                else send("RequestMoreItemSearchResults",s.key) end
            end
        end
    elseif s.phase=="review" and now-s.at>10 then self:End("Review expired. Check live prices again.")
    elseif s.phase=="quote" and now-s.at>10 then self:Cancel(); self.message="Server quote timed out. Review again."; notify()
    elseif s.phase=="quoted" and now-s.at>8 then self:Cancel(); self.message="Quote expired. Review again."; notify()
    elseif s.phase=="pending" and now-s.at>15 then self:End("No matching confirmation received. Check My Flips.",true) end
end
for event in pairs(searchEvents) do pcall(frame.RegisterEvent,frame,event) end
for _,event in ipairs({"AUCTION_HOUSE_CLOSED","COMMODITY_PRICE_UPDATED","COMMODITY_PRICE_UNAVAILABLE",
    "COMMODITY_PURCHASE_FAILED","COMMODITY_PURCHASED","AUCTION_HOUSE_PURCHASE_COMPLETED",
    "AUCTION_HOUSE_SHOW_ERROR"}) do pcall(frame.RegisterEvent,frame,event) end
frame:SetScript("OnEvent",function(_,event,a,b)
    local s=B.active
    if not s then return end
    if event=="AUCTION_HOUSE_CLOSED" then B:End("Auction House closed.",s.phase=="pending")
    elseif searchEvents[event] and s.phase=="search" then
        if event:find("COMMODITY",1,true) and a==s.op.id then s.kind="commodity"; s.eventAt=GetTime()
        elseif event:find("ITEM",1,true) and keyEquals(a,s.key) then s.kind="item"; s.eventAt=GetTime() end
    elseif event=="COMMODITY_PRICE_UPDATED" and (s.phase=="quote" or s.phase=="quoted") then
        -- The server quotes total and displayed unit price, not a per-auction
        -- breakdown. Never accept a total above the freshly reviewed book.
        if type(a)=="number" and type(b)=="number" and a>0 and b>0 and a<=s.plan.cap and b<=s.plan.cost
            and b<=GetMoney() then
            s.quote={unit=a,total=b}; s.phase,s.at="quoted",GetTime()
            B.message="Server price verified. Confirm the quoted total."; notify()
        else B:Cancel(); B.message="The server quote increased. Nothing purchased."; notify() end
    elseif event=="COMMODITY_PRICE_UNAVAILABLE" and (s.phase=="quote" or s.phase=="quoted") then
        B:Cancel(); B.message="Quantity or price is no longer available."; notify()
    elseif event=="COMMODITY_PURCHASE_FAILED" and s.phase=="pending" and s.kind=="commodity" then B:End("Purchase failed. Nothing recorded.")
    elseif event=="COMMODITY_PURCHASED" and s.phase=="pending" and s.kind=="commodity" and a==s.op.id and b==s.plan.qty then B:Success()
    elseif event=="AUCTION_HOUSE_PURCHASE_COMPLETED" and s.phase=="pending" and s.kind=="item" and s.stack and a==s.stack.id then B:Success()
    elseif event=="AUCTION_HOUSE_SHOW_ERROR" and s.phase=="pending" then B:End("Auction error. Verify the unconfirmed entry.",true) end
end)
local elapsed=0
frame:SetScript("OnUpdate",function(_,dt)
    if not B.active then return end
    elapsed=elapsed+dt
    if elapsed<.15 then return end
    elapsed=0
    local ok,err=pcall(B.Tick,B)
    if not ok then B:End("Review error. No further purchases.",B.active and B.active.phase=="pending"); if FF.Print then FF:Print(tostring(err)) end end
end)
