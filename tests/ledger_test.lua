-- Simulate native item buyouts, owned-auction snapshots and old missing buys.
local frames,hooks={},{}
function CreateFrame()
    local f={scripts={}}
    function f:RegisterEvent() end
    function f:SetScript(name,func) self.scripts[name]=func end
    frames[#frames+1]=f
    return f
end
function hooksecurefunc(obj,name,fn) hooks[name]=fn end
local now=100000
function time() return now end
function GetTime() return now-99990 end
local key={itemID=13497,itemSuffix=0,itemLevel=0}
local owned={}
local selected
C_Item={GetItemMaxStackSizeByID=function() return 1 end}
C_AuctionHouse={
    PlaceBid=function() error("must not be called by addon") end,
    ConfirmCommoditiesPurchase=function() error("must not be called by addon") end,
    GetOwnedAuctions=function() return owned end,
    HasFullOwnedAuctionResults=function() return true end,
    GetNumItemSearchResults=function() return 1 end,
    GetItemSearchResultInfo=function() return selected end
}
AuctionHouseFrame={IsShown=function() return true end,
    ItemBuyFrame={IsShown=function() return true end,itemKey=key,ItemList={GetSelectedEntry=function() return selected end}}}
local FF={character={},settings={},UI={}}
assert(loadfile("ForeverFlip/Market.lua"))("ForeverFlip",FF)
assert(loadfile("ForeverFlip/Trading.lua"))("ForeverFlip",FF)
assert(loadfile("ForeverFlip/Buy.lua"))("ForeverFlip",FF)
local L,B=FF.Ledger,FF.Buy
local ledgerFrame,buyFrame=frames[1],frames[2]
local op={id=13497,name="Recipe: Greater Arcane Protection Potion",category="Recipes"}
local function event(e,...) buyFrame.scripts.OnEvent(buyFrame,e,...) end
event("AUCTION_HOUSE_SHOW")
assert(hooks.PlaceBid and hooks.ConfirmCommoditiesPurchase)
B.interested[op.id]=op
for i=1,5 do
    selected={itemKey=key,auctionID=i,quantity=6,buyoutAmount=80000}
    hooks.PlaceBid(i,80000)
    assert(#L:DB().lots==i-1)
    event("AUCTION_HOUSE_PURCHASE_COMPLETED",i)
    event("AUCTION_HOUSE_PURCHASE_COMPLETED",i) -- duplicate ignored
    assert(#L:DB().lots==i and L:DB().lots[1].qty==1 and L:DB().lots[1].cost==80000)
end
for i=1,5 do owned[i]={auctionID=100+i,itemKey=key,quantity=1,status=0,buyoutAmount=120000} end
ledgerFrame.scripts.OnEvent(ledgerFrame,"OWNED_AUCTIONS_UPDATED")
local g=L:Groups()[1]
assert(g.qty==5 and g.cost==400000 and g.owned.qty==5 and g.owned.min==120000 and g.owned.max==120000)
assert(g.status=="Listed" and g.missing==0 and #g.lots==5)
for _,lot in ipairs(g.lots) do assert(#lot.auctions==1 and lot.auctions[1].buyout==120000) end
-- Reproduce the screenshot from older builds: only two buys recorded.
FF.character={}; L:ConfirmedPurchase(op,1,80000,"item",50); L:ConfirmedPurchase(op,1,80000,"item",51)
L:SyncOwned(true); g=L:Groups()[1]
assert(g.qty==2 and g.cost==160000 and g.owned.qty==5 and g.missing==3 and g.status=="3 not tracked")
assert(L:AddManualPurchase(op,3,240000))
g=L:Groups()[1]
assert(g.qty==5 and g.cost==400000 and g.missing==0 and g.owned.qty==5)
-- Listing prices are not realized profit. Snapshot failure cannot erase prior data.
assert(g.profit==0)
C_AuctionHouse.HasFullOwnedAuctionResults=function() return false end
owned={}
assert(not L:SyncOwned(true) and L:Groups()[1].owned.qty==5)
-- Gold-profit filter no longer has a hidden percentage setting.
local M=FF.Market
local book={}
M.Add(book,1,"Copper",1,100); M.Add(book,1,"Copper",10,1500)
local market=M.NewMarket(); M.Record(market,book,time(),"all")
assert(#M.Find(market,{maxSpend=1000,minProfit=1,minROI=99999},1000)==1)
-- Screenshot: six Rabbit Crates bought at 1g each, listed at 1g79s.
FF.character={}
local rabbit={id=555,name="Rabbit Crate (Snowshoe)",category="Miscellaneous"}
owned={}
C_AuctionHouse.HasFullOwnedAuctionResults=function() return true end
for i=1,6 do
    L:ConfirmedPurchase(rabbit,1,10000,"item",300+i)
    owned[i]={auctionID=400+i,itemKey={itemID=rabbit.id},quantity=1,status=0,buyoutAmount=17900}
end
L:SyncOwned(true); g=L:Groups()[1]
assert(g.qty==6 and g.cost==60000 and g.owned.qty==6 and g.sold==0 and g.profit==0)
assert(g.expectedListedProfit==42030)
-- Actual proceeds may be recorded only for items no longer listed or with a
-- recorded server sale, and the total is split exactly across purchase lots.
assert(not L:RecordGroupSale(rabbit.id,1,17005))
assert(L:AuctionStatus(401,"Sold - record proceeds") and L:AuctionStatus(402,"Sold - record proceeds"))
assert(L:RecordGroupSale(rabbit.id,2,34010))
g=L:Groups()[1]
assert(g.sold==2 and g.proceeds==34010 and g.profit==14010 and g.remaining==4)
assert(g.owned.qty==4 and g.expectedListedProfit==28020)
assert(not L:RecordGroupSale(rabbit.id,1,17005))
-- A disappeared listing is not automatically a sale. The user can confirm
-- the actual amount for it after a complete snapshot.
owned={owned[4],owned[5],owned[6]}
L:SyncOwned(true)
g=L:Groups()[1]
assert(g.sold==2 and g.notListed==1 and g.expectedListedProfit==nil)
assert(L:RecordGroupSale(rabbit.id,1,17005))
g=L:Groups()[1]
assert(g.sold==3 and g.profit==21015 and g.expectedListedProfit==21015)
print("Five native purchases, deduplication, accurate listing prices, legacy purchase recovery and removal of return filter passed")

-- Deleting a purchase or group removes only local history and preserves
-- the actual owned snapshot as well as unrelated/unconfirmed records.
FF.character={}
local deleted=L:ConfirmedPurchase(rabbit,1,10000,"item",900)
local keep=L:ConfirmedPurchase(rabbit,1,12000,"item",901)
local other=L:ConfirmedPurchase(op,1,80000,"item",902)
local pending=L:Begin(rabbit,1,10000,"item",903)
owned={
    {auctionID=910,itemKey={itemID=rabbit.id},quantity=1,status=0,buyoutAmount=17900},
    {auctionID=911,itemKey={itemID=rabbit.id},quantity=1,status=0,buyoutAmount=17900},
}
assert(L:SyncOwned(true))
local removedAuction=deleted.auctions[1].id
local retainedAuction=keep.auctions[1].id
-- Reject incomplete or stale group confirmations atomically.
assert(not L:DeleteLots({deleted.id},rabbit.id))
assert(not L:DeleteLots({deleted.id,9999}))
assert(#L:DB().lots==3)
assert(L:DeleteLots({deleted.id}))
assert(L:GroupByID(rabbit.id).qty==1 and L:GroupByID(rabbit.id).cost==12000)
assert(L:IsIgnoredAuction(removedAuction) and L:FindAuction(retainedAuction)==keep)
assert(not L:FindAuction(removedAuction) and #L:DB().owned.rows==2)
assert(L:OwnedSummary(rabbit.id).qty==1 and L:Exposure()[rabbit.id]==3) -- includes ignored listing and pending
assert(L:SyncOwned(true) and L:GroupByID(rabbit.id).owned.qty==1)
assert(not L:ConfirmedPurchase(rabbit,1,10000,"item",900))
local fresh=L:ConfirmedPurchase(rabbit,1,13000,"item",904)
assert(L:SyncOwned(true) and #fresh.auctions==0 and #L:Candidates(fresh)==0)
assert(not L:Link(fresh,owned[1]) and not L:Link(fresh,owned[2]))
assert(L:AuctionStatus(retainedAuction,"Sold - record proceeds"))
assert(L:ReconcileAuction(keep,retainedAuction,17005,0,1))
assert(L:Stats().realized==5005)
assert(L:DeleteLots({keep.id,fresh.id},rabbit.id))
assert(not L:GroupByID(rabbit.id) and L:GroupByID(op.id).qty==other.qty)
assert(L:Stats().realized==0 and L:Stats().invested==other.cost and L:DB().pending[pending])
assert(L:SyncOwned(true) and not L:GroupByID(rabbit.id))
print("Safe individual and group deletion, totals, pending purchases, duplicate events and ignored auction refresh passed")
