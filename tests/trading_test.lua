-- Simulated live AH and per-character ledger. No live purchase calls.
local frames={}
function CreateFrame()
    local f={scripts={}}
    function f:RegisterEvent() end
    function f:SetScript(name,func) self.scripts[name]=func end
    frames[#frames+1]=f
    return f
end
local clock=10
function GetTime() return clock end
function time() return 100000+math.floor(clock) end
function GetMoney() return 100000 end
AuctionHouseFrame={IsShown=function() return true end}
local FF={character={},settings={maxSpend=100000,minProfit=100,minROI=10},UI={}}
function FF:IsScanning() return false end
assert(loadfile("ForeverFlip/Market.lua"))("ForeverFlip",FF)
assert(loadfile("ForeverFlip/Trading.lua"))("ForeverFlip",FF)
local M,T,L=FF.Market,FF.Trading,FF.Ledger
local op={id=1,name="Copper",category="Trade Goods",buy=100,units=10,cost=1000,sell=199}
local rows={{qty=4,total=400},{qty=30,total=6000}}
local plan=T.Plan(op,rows,FF.settings,100000)
assert(plan.qty==4 and plan.cost==400 and plan.sell==199 and plan.net>0)
assert(not T.Plan(op,{{qty=30,total=6000}},FF.settings,100000)) -- vanished
local grown,_,seen=T.Plan(op,{{qty=11,total=1100},{qty=30,total=6000}},FF.settings,100000)
assert(grown.qty==11 and grown.cost==1100 and seen.available==11) -- affordable expanded tier
local blocked,why,obs=T.Plan(op,{{qty=11,total=1100},{qty=30,total=6000}},{maxSpend=1000,minProfit=100,minROI=10},100000)
assert(not blocked and why:find("max spend") and obs.available==11 and obs.availableCost==1100)
assert(not T.Plan(op,{{qty=11,total=1100},{qty=30,total=6000}},FF.settings,1000)) -- not enough gold
-- If a cheaper complete tier is profitable against the unbought tier, it
-- can be selected within budget (never buy part of a same-price wall).
local prefix,_,seen=T.Plan(op,{{qty=4,total=200},{qty=30,total=3000},{qty=30,total=6000}},
    {maxSpend=500,minProfit=100,minROI=10},100000)
assert(prefix.qty==4 and prefix.cost==200 and prefix.cap==50 and prefix.sell==99 and seen.available==34)
assert(not T.Plan(op,{{qty=4,total=400},{qty=30,total=3150}},FF.settings,100000)) -- collapsed resale price
assert(not T.Plan(op,{{qty=4,total=400,own=true},{qty=30,total=6000}},FF.settings,100000))
local recipe={id=13497,name="Recipe",category="Recipes",units=2,buy=80000,sell=119999}
C_Item={GetItemMaxStackSizeByID=function() return 1 end}
local rq,rc,nq,nc=M.DetailPrice({quantity=2,buyoutAmount=80000},recipe.id,false)
assert(rq==2 and rc==160000 and nq==1 and nc==80000)
local q2,c2,n2,nc2=M.DetailPrice({quantity=4,buyoutAmount=120000},recipe.id,false)
local exact=T.Plan(recipe,{{qty=rq,total=rc,id=1,purchaseQty=nq,purchaseCost=nc},
    {qty=q2,total=c2,id=2,purchaseQty=n2,purchaseCost=nc2}},
    {maxSpend=300000,minROI=10,minProfit=10000},377286)
assert(exact.qty==2 and exact.cost==160000 and exact.sell==119999 and exact.net==67998)
assert(exact.stacks[1].qty==1 and exact.stacks[1].total==80000)
C_Item.GetItemMaxStackSizeByID=function() return 20 end
assert(not M.DetailPrice({quantity=4,buyoutAmount=120000},recipe.id,false))
local calls={}
local liveQty=4
local nextPrice=200
local selectedQty=0
local selectedCost=0
local selectedAuction
local dialogVisible=false
local key={itemID=1,itemLevel=0,itemSuffix=0}
local mode="commodity"
C_Item={GetItemMaxStackSizeByID=function() return 1 end}
local protectedCalls=0
local function prohibited() protectedCalls=protectedCalls+1;error("Protected purchase API must not be called") end
C_AuctionHouse={
    MakeItemKey=function() return key end,
    IsThrottledMessageSystemReady=function() return true end,
    SendSearchQuery=function() calls[#calls+1]="search" end,
    HasFullCommoditySearchResults=function() return true end,
    GetNumCommoditySearchResults=function() return liveQty>0 and 2 or 1 end,
    GetCommoditySearchResultInfo=function(id,i)
        if liveQty==0 then return {itemID=id,quantity=30,unitPrice=nextPrice} end
        return {itemID=id,quantity=i==1 and liveQty or 30,unitPrice=i==1 and 100 or nextPrice}
    end,
    StartCommoditiesPurchase=prohibited,ConfirmCommoditiesPurchase=prohibited,PlaceBid=prohibited,
    CancelCommoditiesPurchase=function() calls[#calls+1]="cancel" end,
    HasFullItemSearchResults=function() return true end,
    GetNumItemSearchResults=function() return 2 end,
    GetItemSearchResultInfo=function(k,i)
        return {itemKey=k,auctionID=i,quantity=i==1 and 4 or 30,buyoutAmount=i==1 and 100 or 200}
    end,
}
AuctionHouseFrame.CommoditiesBuyFrame={IsShown=function() return mode=="commodity" end,
    BuyDisplay={GetItemID=function() return 1 end,GetQuantitySelected=function() return selectedQty end,
        SetQuantitySelected=function(_,n) selectedQty=n;selectedCost=n*100 end,
        TotalPrice={GetAmount=function() return selectedCost end}}}
AuctionHouseFrame.ItemBuyFrame={IsShown=function() return mode=="item" end,
    ItemList={SetSelectedEntryByCondition=function(_,match) if match({auctionID=1,buyoutAmount=100}) then selectedAuction=1 end end}}
AuctionHouseFrame.BuyDialog={IsShown=function() return dialogVisible end,itemID=1,quantity=3}
function AuctionHouseFrame:SelectBrowseResult(r) assert(r.itemKey.itemID==1);calls[#calls+1]="native" end
assert(loadfile("ForeverFlip/Buy.lua"))("ForeverFlip",FF)
local B=FF.Buy
local f=frames[#frames]
local function event(e,...) f.scripts.OnEvent(f,e,...) end
local function tick() clock=clock+.3; B:Tick() end
local function review()
    dialogVisible=false
    mode="commodity"
    assert(B:Start(op))
    event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
    assert(B.active.phase=="review")
end
local function handoff()
    assert(B:Action() and B.active.phase=="nativeSearch")
    event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
    assert(B.active.phase=="native")
end
review()
assert(B.active.plan.qty==4 and #L:DB().lots==0)
-- The quantity shrinks on the user's click and again during the second search.
liveQty=3
assert(B:Action() and B.active.plan.qty==3)
liveQty=2
event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
assert(B.active.phase=="native" and selectedQty==2 and selectedCost==200 and B.nativeSummary.qty==2)
dialogVisible=true
AuctionHouseFrame.BuyDialog.quantity=2
event("COMMODITY_PRICE_UPDATED",101,202)
assert(B.active.badQuote and calls[#calls]=="cancel" and #L:DB().lots==0)
dialogVisible=false;tick()
assert(not B.active)
-- A native confirmation is tracked only after an exact matching quote and success.
liveQty=3
review();handoff()
assert(selectedQty==3 and selectedCost==300)
dialogVisible=true
AuctionHouseFrame.BuyDialog.quantity=3
event("COMMODITY_PRICE_UPDATED",100,300)
assert(B.active.quote and #L:DB().lots==0)
event("COMMODITY_PURCHASED",2,3) -- unrelated event
assert(#L:DB().lots==0)
event("COMMODITY_PURCHASED",1,3)
assert(not B.active and #L:DB().lots==1)
local lot=L:DB().lots[1]
assert(lot.qty==3 and lot.cost==300)
event("COMMODITY_PURCHASED",1,3)
assert(#L:DB().lots==1)
-- Closing the native panel before the success event used to drop this
-- purchase when the client did not expose a confirmation hook.
local savedCharacter=FF.character
FF.character={}
review();handoff()
dialogVisible=true
event("COMMODITY_PRICE_UPDATED",100,300)
event("AUCTION_HOUSE_CLOSED")
assert(not B.active and #L:DB().lots==0)
event("COMMODITY_PURCHASED",1,3)
event("COMMODITY_PURCHASED",1,3)
assert(#L:DB().lots==1 and L:DB().lots[1].cost==300)
FF.character=savedCharacter
-- Exact owned-auction ID and sale amount, cancellation is not a sale.
assert(L:Link(lot,{auctionID=12,itemKey=key,quantity=3,status=0}))
assert(not L:Link(lot,{auctionID=13,itemKey=key,quantity=1,status=0}))
assert(L:AuctionStatus(12,"Cancelled") and L:Status(lot)=="Cancelled" and L:Remaining(lot)==3)
assert(L:Link(lot,{auctionID=13,itemKey=key,quantity=3,status=0}))
assert(L:AuctionStatus(13,"Sold - record proceeds"))
assert(L:Realized(lot)==0)
assert(L:ReconcileAuction(lot,13,570,10))
assert(L:Status(lot)=="Closed" and L:Realized(lot)==260)
assert(not L:ReconcileAuction(lot,13,570,10))
-- Item auctions select one exact native listing, never call PlaceBid.
dialogVisible=false;mode="item"
assert(B:Start(op));event("ITEM_SEARCH_RESULTS_UPDATED",key);tick()
assert(B.active.phase=="review")
assert(B:Action());event("ITEM_SEARCH_RESULTS_UPDATED",key);tick()
assert(B.active.phase=="native" and selectedAuction==1)
event("AUCTION_HOUSE_PURCHASE_COMPLETED",1)
assert(#L:DB().lots==2 and L:DB().lots[1].cost==100 and L:DB().lots[1].qty==1)
-- Pending actions do not count as purchases and recover after reload.
local id=L:Begin(op,1,100,"commodity")
L:RecoverPending()
assert(L:DB().pending[id].status=="Unconfirmed - verify manually")
assert(L:Stats().pending==1 and L:Stats().closed==1)
print("Live price guard, quote rejection, confirmed buys, auction links and ledger tests passed")
local p=L:Confirm(L:Begin(op,4,400,"commodity"))
assert(L:Link(p,{auctionID=14,itemKey=key,quantity=4,status=0}))
assert(L:ReconcileAuction(p,14,380,0,2))
assert(p.soldQty==2 and p.auctions[1].qty==2 and p.auctions[1].status=="Listed")
assert(L:AuctionStatus(14,"Sold - record proceeds"))
assert(L:ReconcileAuction(p,14,380,0,2))
assert(L:Status(p)=="Closed" and L:Realized(p)==360)
-- A replacement quote while confirmation is visible must not be accepted.
liveQty=3
review();handoff()
dialogVisible=true
AuctionHouseFrame.BuyDialog.quantity=3
event("COMMODITY_PRICE_UPDATED",100,300)
assert(B.active.quote)
event("COMMODITY_PRICE_UPDATED",101,303)
assert(B.active.badQuote and not B.active.quote)
dialogVisible=false;tick()
-- A fresh book with no profitable units must not open the native buy panel.
liveQty=3;review();liveQty=0
assert(not B:Action() and not B.active)
-- Resale price collapses during handoff: do not prepare a purchase.
liveQty=3;nextPrice=200;review();assert(B:Action())
nextPrice=105;event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
assert(not B.active and protectedCalls==0)
-- A Buy button click can automatically open the native panel, but it never spends gold.
liveQty=4;nextPrice=200;dialogVisible=false;mode="commodity"
assert(B:Start(op,true));event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick();tick()
assert(B.active.phase=="nativeSearch")
liveQty=3;event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
assert(B.active.phase=="native" and selectedQty==3)
liveQty=0;event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
assert(not B.active and selectedQty==0 and protectedCalls==0)
-- A direct Buy click no longer loops when the affordable stock grows.
liveQty=18;nextPrice=200;dialogVisible=false;mode="commodity"
assert(B:Start(op,true));event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick();tick()
assert(B.active.phase=="nativeSearch" and B.active.plan.qty==18)
liveQty=15;event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
assert(B.active.phase=="native" and selectedQty==15 and selectedCost==1500)
B:Cancel()
FF.settings.maxSpend=1000
liveQty=18
assert(B:Start(op,true));event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
assert(not B.active and B.observation.available==18 and B.message:find("max spend"))
FF.settings.maxSpend=100000
assert(protectedCalls==0)
print("Expanded affordable stock, budget rejection, smaller complete tiers, live observation and protected API tests passed")
-- Demand-based risk is advisory, never a hidden filter or a direct buy.
FF.character={}
FF.marketKey="EU / Normal / Horde"
assert(loadfile("ForeverFlip/Demand.lua"))("ForeverFlip",FF)
FF.DemandImport={schema=1,key=FF.marketKey,at=time(),items={[1]={sold=20,hours=24,avg=180,sure=15}}}
nextPrice=200;liveQty=18;dialogVisible=false;mode="commodity"
assert(B:Start(op,true));event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick();tick()
assert(B.active.phase=="review" and B.active.plan.overLimit and not B.active.direct)
-- The user has to review an increased quantity again, even if profitable.
liveQty=19
assert(not B:Action() and B.active.phase=="review" and B.active.plan.qty==19)
assert(B:Action() and B.active.phase=="nativeSearch")
-- Fresh native search cannot silently increase the approved risk.
liveQty=20;event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
assert(not B.active and selectedQty==0 and B.message:find("risk changed"))
-- A stable manually-reviewed risk may pass through to the native controls,
-- but deteriorating demand during the quote requires cancellation.
liveQty=18;review();assert(B.active.plan.overLimit);handoff()
assert(selectedQty==18 and B.active.riskApproval and protectedCalls==0)
dialogVisible=true;AuctionHouseFrame.BuyDialog.quantity=18
event("COMMODITY_PRICE_UPDATED",100,1800)
assert(B.active.quote)
FF.DemandImport.items[1].sold=4;FF.DemandImport.items[1].sure=4
event("COMMODITY_PRICE_UPDATED",100,1800)
assert(B.active.badQuote and not B.active.quote and calls[#calls]=="cancel")
dialogVisible=false;tick()
assert(not B.active and #L:DB().lots==0)
-- A initially recommended Buy that becomes risky during the second search
-- cannot select the risky quantity without explicit review.
FF.DemandImport.items[1].sold=20;FF.DemandImport.items[1].sure=15
liveQty=4
assert(B:Start(op,true));event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick();tick()
assert(B.active.phase=="nativeSearch" and not B.active.riskApproval)
liveQty=6;event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
assert(not B.active and selectedQty==0 and protectedCalls==0)
print("Advisory risk review, manual consent, fresh risk changes and commodity quote rejection passed")

-- A confirmed commodity request survives the native UI going away and
-- unrelated purchases. A bare price quote alone never enters the ledger.
FF.character={}
local fish={id=123456,name="Spinefin Halibut"}
B.interested[fish.id]=fish
dialogVisible=true
AuctionHouseFrame.BuyDialog.itemID=fish.id
AuctionHouseFrame.BuyDialog.quantity=6
local function buyFish()
    event("COMMODITY_PRICE_UPDATED",333,1998)
    assert(L:Stats().pending==0)
    B:ObserveCommodityConfirm(fish.id,6)
    assert(L:Stats().pending==1)
    event("AUCTION_HOUSE_CLOSED")
    return B.commodityRequest.pending
end
local first=buyFish()
event("COMMODITY_PURCHASED",999,6)
assert(L:DB().pending[first] and #L:DB().lots==0)
event("COMMODITY_PURCHASED",fish.id,6)
event("COMMODITY_PURCHASED",fish.id,6)
assert(L:Stats().pending==0 and #L:DB().lots==1 and L:DB().lots[1].cost==1998)
local second=buyFish()
clock=clock+9; B:CheckPending()
assert(L:DB().pending[second].status=="Unconfirmed - verify manually")
assert(L:Confirm(second))
event("COMMODITY_PURCHASED",fish.id,6)
assert(#L:DB().lots==2 and L:Stats().pending==0)
buyFish()
event("COMMODITY_PURCHASE_FAILED")
assert(#L:DB().lots==2 and L:Stats().pending==0)
local third=buyFish()
L:RecoverPending()
assert(L:DB().pending[third].status=="Unconfirmed - verify manually")
print("Commodity request recovery, unrelated events, failure and late confirmations passed")

-- Vendor flips do not need a resale tier, local history or demand data.
FF.character={}
local payout=150
C_Item.GetItemInfo=function(id)
    if id==1 and payout then return "Copper",nil,nil,nil,nil,nil,nil,20,nil,nil,payout end
end
local vmarket=M.NewMarket()
local vbook={}
M.Add(vbook,1,"Copper",6,600,1,"Trade Goods")
M.Add(vbook,2,"Unknown",1,100,1,"Trade Goods")
M.Record(vmarket,vbook,time(),"all")
local vs={minSold=99999,minProfit=100,maxSpend=600}
local offers=M.Find(vmarket,vs,600)
assert(#offers==1 and offers[1].vendor and offers[1].net==300 and offers[1].sell==150)
local vop=offers[1]
assert(#M.Find(vmarket,vs,199)==0)
assert(M.Find(vmarket,vs,200)[1].units==2)
vbook[1].hasOwn=true
assert(#M.Find(vmarket,vs,600)==0)
vbook[1].hasOwn=nil
local levels={{qty=6,total=600}}
assert(not T.Plan(vop,{{qty=6,total=600,own=true}},vs,600))
payout=nil
assert(#M.Find(vmarket,vs,600)==1)
assert(not T.Plan(vop,levels,vs,600)) -- no cached price for buying
payout=0
assert(not T.Plan(vop,levels,vs,600))
assert(#M.Find(vmarket,vs,600)==0)
payout=145
assert(not T.Plan(vop,levels,vs,600))
payout=150
local plan=T.Plan(vop,levels,vs,600,30)
assert(plan.qty==6 and plan.net==300 and plan.proceeds==900 and not plan.overLimit)
local one=T.Plan(vop,{{id=54,qty=6,total=600,purchaseQty=1,purchaseCost=100}},{minProfit=50,maxSpend=600},600)
assert(one.qty==1 and one.net==50 and one.stacks[1].id==54)
-- Actual native handoff and server success preserve the route in My Flips.
FF.settings=vs
B.commodityRequest=nil
liveQty=6;nextPrice=200;dialogVisible=false;mode="commodity"
AuctionHouseFrame.BuyDialog.itemID=1;AuctionHouseFrame.BuyDialog.quantity=6
assert(B:Start(vop))
event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
assert(B.active.plan.net==300)
handoff()
assert(B.nativeSummary.net==300)
dialogVisible=true
event("COMMODITY_PRICE_UPDATED",100,600)
assert(B.active.quote)
B:ObserveCommodityConfirm(1,6)
event("COMMODITY_PURCHASED",1,6)
local vendorLot=L:DB().lots[1]
assert(vendorLot.vendorPrice==150 and L:Realized(vendorLot)==0 and protectedCalls==0)
assert(L:RecordVendorSale(1,2,150))
assert(vendorLot.soldQty==2 and vendorLot.proceeds==300 and L:Realized(vendorLot)==100)
assert(vendorLot.sales[1].source=="vendor" and vendorLot.lostFees==0)
assert(not L:RecordVendorSale(1,5,150))
assert(L:UndoManual(1) and L:Remaining(vendorLot)==6)
assert(L:Link(vendorLot,{auctionID=77,itemKey=key,quantity=2,status=0,buyoutAmount=500}))
assert(not L:RecordVendorSale(1,5,150))
assert(L:RecordVendorSale(1,4,150))
assert(L:Realized(vendorLot)==200 and L:Remaining(vendorLot)==2)
assert(not L:RecordVendorSale(1,1,150))
print("Vendor discovery, budget, native purchase, partial sales, fees, undo and listed-stock guards passed")
-- Mixed destinations: link the AH lot even if the vendor lot is older.
FF.character={}
local npc=L:ConfirmedPurchase(vop,3,300,"commodity")
local ah=L:ConfirmedPurchase(op,3,240,"commodity")
C_AuctionHouse.GetOwnedAuctions=function()
    return {{auctionID=1001,itemKey=key,quantity=3,buyoutAmount=210,status=0}}
end
assert(L:SyncOwned(true) and L:FindAuction(1001)==ah)
assert(L:RecordVendorSale(1,3,150))
assert(npc.soldQty==3 and ah.soldQty==0 and L:GroupByID(1).profit==150)
assert(not L:RecordVendorSale(1,1,150))
assert(L:UndoManual(1) and L:FindAuction(1001)==ah)
-- Multiple profitable vendor tiers, budget-limited. Never buy at break-even.
local many={}
M.Add(many,1,"Copper",2,200,1,"Trade Goods")
M.Add(many,1,"Copper",5,600,1,"Trade Goods")
M.Add(many,1,"Copper",20,3000,1,"Trade Goods")
local result=M.VendorOffer(1,many[1],M.Prices(many[1]),445,1,time())
assert(result.units==4 and result.buy==120 and result.cost==440 and result.net==160)
local live=T.Plan(result,{{qty=2,total=200},{qty=5,total=600},{qty=20,total=3000}},vs,445)
assert(live.qty==4 and live.cost==440 and live.net==160)
assert(not T.Plan(result,{{qty=20,total=3000}},vs,445))
print("Mixed AH and vendor stock, live tier limits and break-even guards passed")

-- A cached complete book or another item cannot advance a fresh request.
dialogVisible=false
mode="commodity"
local C=C_AuctionHouse
local allowed=true
C.IsThrottledMessageSystemReady=function() return allowed end
local function advance(dt) clock=clock+dt; B:Tick() end
local start=#calls
allowed=false
assert(B:Start(vop) and B.active.phase=="searchSend")
advance(5)
assert(#calls==start)
allowed=true
tick()
event("COMMODITY_SEARCH_RESULTS_UPDATED",99)
advance(11)
assert(B.active.phase=="search" and #calls==start+1)
allowed=false
advance(2)
assert(#calls==start+1 and B.message:find("Waiting"))
allowed=true
tick()
assert(B.active.retried and #calls==start+2)
advance(13)
assert(not B.active and #calls==start+2)
-- A single retry can recover a missing first event.
assert(B:Start(vop))
advance(13)
event("COMMODITY_SEARCH_RESULTS_RECEIVED",1)
tick()
assert(B.active.phase=="review")
-- Pages keep arriving beyond 20 seconds. One page request per count,
-- even when duplicate notifications arrive. Final event may be missing.
local complete,n,pages=false,1,0
local oldCount=C.GetNumCommoditySearchResults
C.HasFullCommoditySearchResults=function() return complete end
C.GetNumCommoditySearchResults=function() return complete and oldCount() or n end
C.RequestMoreCommoditySearchResults=function(id) assert(id==1); pages=pages+1 end
assert(B:Start(vop))
event("COMMODITY_SEARCH_RESULTS_UPDATED",1)
tick()
for i=2,4 do
    event("COMMODITY_SEARCH_RESULTS_ADDED",1)
    advance(4)
    assert(pages==i-1)
    n=i
    advance(5)
    assert(pages==i and not B.active.retried)
end
complete=true
tick()
assert(B.active.phase=="review")
-- Already requested by the native frame: do not send a duplicate.
function hooksecurefunc(t,name,hook)
    local original=t[name]
    t[name]=function(...) original(...); hook(...) end
end
assert(B:Start(vop))
event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
function AuctionHouseFrame:SelectBrowseResult(r) C.SendSearchQuery(r.itemKey,{},false) end
start=#calls
assert(B:Action() and #calls==start+1)
advance(13)
assert(#calls==start+2 and B.active.phase=="nativeSearch")
event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
assert(B.active.phase=="native" and selectedQty==6)
assert(B:Start(vop))
event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
assert(B:Action())
start=#calls
dialogVisible=true
advance(13)
assert(not B.active and #calls==start and protectedCalls==0)
dialogVisible=false
assert(B:Start(vop))
event("AUCTION_HOUSE_CLOSED")
advance(15)
assert(not B.active and #calls==start+1)
print("Throttling, bounded retry, late pages, native search reuse and cancellation passed")

mode="item"
FF.settings={minSold=0,minProfit=1,maxSpend=100000,minROI=5}
assert(B:Start(vop))
advance(13)
event("ITEM_SEARCH_RESULTS_UPDATED",{itemID=1,itemSuffix=5})
tick()
assert(B.active.phase=="search")
event("ITEM_SEARCH_RESULTS_UPDATED",key)
tick()
assert(B.active.phase=="review")
assert(B:Action())
AuctionHouseFrame.ItemBuyFrame.itemKey={itemID=2}
start=#calls
advance(13)
assert(not B.active and #calls==start and protectedCalls==0)
print("Item retry, mismatched key and native panel change passed")

-- A completed review updates the table. Timeouts must not erase a row.
local updates=0
FF.UI.LiveReview=function(self,op,rows,plan)
    updates=updates+1
    self.lastPlan=plan
end
FF.market={latest={scope="all",book={[1]={levels={[100]=6,[200]=30},lowPrice=100,lowUntil=time()+3600}}}}
mode="commodity";liveQty=8;dialogVisible=false
assert(B:Start(vop))
event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
assert(updates==1 and FF.UI.lastPlan.qty==8)
FF.settings.maxQuantity=7
assert(B:Start(vop))
event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
assert(not B.active and updates==2 and not FF.UI.lastPlan)
FF.settings.maxQuantity=0
liveQty=0
assert(B:Start(vop))
event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
assert(updates==3 and not FF.UI.lastPlan and B.observation.possibleSold==6)
assert(B:Start(vop));advance(13);advance(13)
assert(not B.active and updates==3)
print("Live review notifications, quantity limit and early low-tier disappearance passed")

do
    FF.character={}
    FF.marketKey="EU / Normal / Horde"
    local p={itemID=55,qty=12,sales={},auctions={{id=77,qty=6,status="Listed"}}}
    L:DB().lots[1]=p
    local at=time()
    assert(L:AuctionStatus(77,"Sold - record proceeds","owned"))
    assert(L:AuctionStatus(77,"Sold - record proceeds","notification"))
    assert(L:ReconcileAuction(p,77,100,0,2))
    assert(L:RecordSale(p,1,100,0))
    local day,hour=L:ObservedSales(55,at+3599)
    assert(day==6 and hour==6)
    assert(L:ReconcileAuction(p,77,200,0,4))
    day,hour=L:ObservedSales(55,at+3600)
    assert(day==6 and hour==0)
    assert(L:ObservedSales(55,at+86400)==0)
    FF.marketKey="US / Normal / Horde"
    assert(L:ObservedSales(55,at)==0)
end
