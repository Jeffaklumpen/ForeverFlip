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
assert(not T.Plan(op,{{qty=11,total=1100},{qty=30,total=6000}},FF.settings,100000)) -- new wall
assert(not T.Plan(op,{{qty=4,total=400},{qty=30,total=3150}},FF.settings,100000)) -- collapsed resale price
assert(not T.Plan(op,{{qty=4,total=400,own=true},{qty=30,total=6000}},FF.settings,100000))
local calls={}
local quotes=0
local liveQty=4
local mode="commodity"
local key={itemID=1,itemLevel=0,itemSuffix=0}
C_AuctionHouse={
    MakeItemKey=function() return key end,
    IsThrottledMessageSystemReady=function() return true end,
    SendSearchQuery=function() calls[#calls+1]="search" end,
    HasFullCommoditySearchResults=function() return true end,
    GetNumCommoditySearchResults=function() return 2 end,
    GetCommoditySearchResultInfo=function(id,i)
        return {itemID=id,quantity=i==1 and liveQty or 30,unitPrice=i==1 and 100 or 200}
    end,
    StartCommoditiesPurchase=function(id,qty) quotes=quotes+1; calls[#calls+1]={"quote",qty} end,
    ConfirmCommoditiesPurchase=function(id,qty) calls[#calls+1]={"confirm",qty} end,
    CancelCommoditiesPurchase=function() calls[#calls+1]="cancel" end,
    GetQuoteDurationRemaining=function() return 5 end,
    HasFullItemSearchResults=function() return true end,
    GetNumItemSearchResults=function() return 2 end,
    GetItemSearchResultInfo=function(k,i)
        return {itemKey=k,auctionID=i,quantity=i==1 and 4 or 30,buyoutAmount=i==1 and 400 or 6000}
    end,
    PlaceBid=function(id,cost) calls[#calls+1]={"bid",id,cost} end,
}
assert(loadfile("ForeverFlip/Buy.lua"))("ForeverFlip",FF)
local B=FF.Buy
local f=frames[#frames]
local function event(e,...) f.scripts.OnEvent(f,e,...) end
local function tick() clock=clock+.3; B:Tick() end
local function review()
    assert(B:Start(op))
    event("COMMODITY_SEARCH_RESULTS_UPDATED",1);tick()
    assert(B.active.phase=="review")
end
review()
assert(B.active.plan.qty==4 and quotes==0 and #L:DB().lots==0)
-- The price book changes again before the user clicks. Update the plan, do not quote or buy.
liveQty=3
assert(not B:Action() and B.active.plan.qty==3 and quotes==0)
assert(B:Action() and B.active.phase=="quote" and quotes==1)
event("COMMODITY_PRICE_UPDATED",101,303)
assert(not B.active and #L:DB().lots==0) -- increased quote rejected
review()
assert(B:Action())
event("COMMODITY_PRICE_UPDATED",100,300)
assert(B.active.phase=="quoted" and #L:DB().lots==0)
assert(B:Action() and B.active.phase=="pending")
event("COMMODITY_PURCHASED",2,3) -- unrelated event
assert(#L:DB().lots==0)
event("COMMODITY_PURCHASED",1,3)
assert(not B.active and #L:DB().lots==1)
local lot=L:DB().lots[1]
assert(lot.qty==3 and lot.cost==300)
event("COMMODITY_PURCHASED",1,3)
assert(#L:DB().lots==1)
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
-- Item auctions send a single exact whole-stack buyout per click.
assert(B:Start(op));event("ITEM_SEARCH_RESULTS_UPDATED",key);tick()
assert(B.active.phase=="review")
assert(B:Action() and calls[#calls][1]=="bid" and calls[#calls][2]==1 and calls[#calls][3]==400)
event("AUCTION_HOUSE_PURCHASE_COMPLETED",1)
assert(#L:DB().lots==2 and L:DB().lots[1].cost==400)
-- Pending actions do not count as purchases and recover after reload.
local id=L:Begin(op,1,100,"commodity")
L:RecoverPending()
assert(L:DB().pending[id].status=="Unconfirmed - verify manually")
assert(L:Stats().pending==1 and L:Stats().closed==1)
print("Live price guard, quote rejection, confirmed buys, auction links and ledger tests passed")
local p=L:DB().lots[1]
assert(L:Link(p,{auctionID=14,itemKey=key,quantity=4,status=0}))
assert(L:ReconcileAuction(p,14,380,0,2))
assert(p.soldQty==2 and p.auctions[1].qty==2 and p.auctions[1].status=="Listed")
assert(L:AuctionStatus(14,"Sold - record proceeds"))
assert(L:ReconcileAuction(p,14,380,0,2))
assert(L:Status(p)=="Closed" and L:Realized(p)==360)
-- A replacement quote while confirmation is visible must not be accepted.
review()
assert(B:Action())
event("COMMODITY_PRICE_UPDATED",100,300)
assert(B.active.phase=="quoted")
event("COMMODITY_PRICE_UPDATED",101,303)
assert(not B.active)
print("Partial sales and quote replacement tests passed")
