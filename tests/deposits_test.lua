-- Simulate native posting quotes, server-created IDs, owned-list updates
-- and cancelled/expired events. Protected calls must never be invoked.
local now=100000
function time() return now end
function GetTime() return now-100000 end
local frames,hooks={},{}
function CreateFrame()
    local f={}
    function f:RegisterEvent() end
    function f:SetScript(name,fn) self[name]=fn end
    frames[#frames+1]=f
    return f
end
function hooksecurefunc(obj,name,fn) hooks[name]=fn end
local owned={}
local item={id=123,GetBagAndSlot=function() return 0,1 end}
C_Item={GetItemID=function(loc) return loc.id end}
C_AuctionHouse={
    CalculateItemDeposit=function(loc,duration,qty) return duration*500*qty end,
    CalculateCommodityDeposit=function(id,duration,qty) return duration*100*qty end,
    PostItem=function() error("must not post") end,
    ConfirmPostItem=function() error("must not post") end,
    PostCommodity=function() error("must not post") end,
    ConfirmPostCommodity=function() error("must not post") end,
    CancelAuction=function() error("must not cancel") end,
    GetOwnedAuctions=function() return owned end,
    HasFullOwnedAuctionResults=function() return true end,
}
local FF={character={}}
assert(loadfile("ForeverFlip/Market.lua"))("ForeverFlip",FF)
assert(loadfile("ForeverFlip/Trading.lua"))("ForeverFlip",FF)
assert(loadfile("ForeverFlip/Deposits.lua"))("ForeverFlip",FF)
local L,D=FF.Ledger,FF.Deposits
local ledger,deposit=frames[1],frames[2]
deposit.OnEvent(nil,"AUCTION_HOUSE_SHOW")
assert(hooks.PostItem and hooks.ConfirmPostItem and hooks.PostCommodity and hooks.CalculateItemDeposit)
local op={id=123,name="Test item"}
local p=L:ConfirmedPurchase(op,5,100000,"manual")
local function row(id,qty,gross)
    return {auctionID=id,itemKey={itemID=123},quantity=qty,buyoutAmount=gross,status=0}
end
local function sync(rows)
    owned=rows
    ledger.OnEvent(nil,"OWNED_AUCTIONS_UPDATED")
    deposit.OnEvent(nil,"OWNED_AUCTIONS_UPDATED")
end
local function create(id)
    deposit.OnEvent(nil,"AUCTION_HOUSE_AUCTION_CREATED",id)
end
hooks.PostItem(item,1,5,30000,30000)
-- All five separate listing IDs can be attributed precisely because the
-- native quote for 5 agrees with five separately quoted deposits.
for i=1,5 do owned[#owned+1]=row(i,1,30000); create(i) end
sync(owned)
assert(#p.auctions==5)
for _,a in ipairs(p.auctions) do assert(a.deposit==500) end
assert(L:Realized(p)==0)
assert(L:ReconcileAuction(p,1,28500,0,1) and L:ReconcileAuction(p,2,28500,0,1))
assert(L:Realized(p)==17000 and p.lostFees==0)
-- Cancel three for undercutting; duplicate notifications cannot double debit.
for i=3,5 do
    ledger.OnEvent(nil,"AUCTION_CANCELED",i)
    ledger.OnEvent(nil,"AUCTION_CANCELED",i)
    ledger.OnEvent(nil,"AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",1,"removed",i)
end
assert(L:Realized(p)==15500 and p.lostFees==1500 and L:Remaining(p)==3)
assert(not L:RecordAuctionFee(p,3,500,"manual"))
-- Relist same lot, with new IDs and a new duration/deposit, same original cost.
owned={}
now=now+10
hooks.PostItem(item,2,3,25000,25000)
for i=6,8 do owned[#owned+1]=row(i,1,25000); create(i) end
sync(owned)
assert(#p.auctions==8 and p.cost==100000 and L:Remaining(p)==3)
for i=6,8 do local _,a=L:FindAuction(i); assert(a.deposit==1000) end
local g=L:GroupByID(123)
assert(g.profit==15500 and g.lostFees==1500 and g.expectedListedProfit==11250)
-- Reload preserves quote on the linked auction. An expiry charges only
-- this latest posting, and a successful sale never charges its deposit.
assert(loadfile("ForeverFlip/Deposits.lua"))("ForeverFlip",FF)
D=FF.Deposits; deposit=frames[#frames]
ledger.OnEvent(nil,"AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",5,"expired",6)
ledger.OnEvent(nil,"AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",5,"expired",6)
assert(p.lostFees==2500 and L:Remaining(p)==3)
assert(L:ReconcileAuction(p,7,23750,0,1) and L:ReconcileAuction(p,8,23750,0,1))
assert(p.lostFees==2500 and L:Remaining(p)==1)
-- Unknown, pre-update or unmatched deposits remain manual.
local old=row(9,1,25000); sync({old})
assert(L:FindAuction(9))
L:AuctionStatus(9,"Cancelled")
local _,unknown=L:FindAuction(9)
assert(unknown.depositNeedsReview and not unknown.depositRecorded and p.lostFees==2500)
assert(not L:RecordAuctionFee(p,9,0,"manual") and unknown.depositNeedsReview)
assert(L:SaveManual(p.itemID,nil,function() return L:RecordAuctionFee(p,9,175,"manual") end))
assert(L:UndoManual(p.itemID) and p.lostFees==2500)
local _,restored=L:FindAuction(9)
assert(restored.depositNeedsReview and not restored.depositRecorded)
assert(L:RecordAuctionFee(p,9,175,"manual"))
assert(not L:RecordAuctionFee(p,9,175,"manual") and p.lostFees==2675)
-- A failed listing, an active listing, and a disappearance alone never
-- increase lost fees. Partial commodity cancellations charge only the
-- unsold units when a linear native quote supports that allocation.
FF.character={}; owned={}; D.requests={}; D.created={}
local commodity=L:ConfirmedPurchase(op,5,1000,"manual")
D:Observe("commodity","post",item,1,5,500)
owned={row(20,5,500)}; create(20); sync(owned)
local _,a=L:FindAuction(20)
assert(a and a.deposit==500 and a.depositUnit==100)
assert(L:ReconcileAuction(commodity,20,950,0,2))
sync({row(20,3,500)})
assert(commodity.lostFees==0 and a.lastOwnedQty==3)
assert(L:AuctionStatus(20,"Cancelled") and commodity.lostFees==300)
assert(not L:AuctionStatus(20,"Cancelled"))
-- No created event means a quote cannot be assigned to an old listing.
D:Observe("commodity","post",item,1,3,600)
sync({row(21,3,600)})
local _,unmatched=L:FindAuction(21)
assert(unmatched and unmatched.deposit==nil)
sync({})
assert(commodity.lostFees==300)
-- Non-linear deposits cannot safely be prorated after a partial sale.
FF.character={}; owned={}; D.requests={}; D.created={}
C_AuctionHouse.CalculateCommodityDeposit=function(id,duration,qty) return qty==1 and 100 or 250 end
local nonlinear=L:ConfirmedPurchase(op,3,900,"manual")
D:Observe("commodity","post",item,1,3,500)
owned={row(22,3,500)}; create(22); sync(owned)
local _,nl=L:FindAuction(22)
assert(nl.deposit==250 and not nl.depositUnit)
assert(L:ReconcileAuction(nonlinear,22,475,0,1))
sync({row(22,2,500)})
L:AuctionStatus(22,"Cancelled")
assert(nonlinear.lostFees==0 and nl.depositNeedsReview)
-- Failed or unresolved posts with different possible deposit amounts
-- must not be assigned arbitrarily to a matching auction.
FF.character={}; owned={}; D.requests={}; D.created={}
local ambiguous=L:ConfirmedPurchase(op,1,1000,"manual")
D:Observe("item","post",item,1,1,30000,30000)
D:Observe("item","post",item,2,1,30000,30000)
owned={row(30,1,30000)}; create(30); sync(owned)
local _,amb=L:FindAuction(30)
assert(amb and amb.deposit==nil)
L:AuctionStatus(30,"Expired")
assert(ambiguous.lostFees==0 and amb.depositNeedsReview)
-- Native confirmation replaces its draft, not a second posting. A recent
-- native deposit preview can survive an item being removed from its bag.
FF.character={}; owned={}; D.requests={}; D.created={}; D.previews={}
local previewLot=L:ConfirmedPurchase(op,1,1000,"manual")
D:Preview(item,1,1)
D:Observe("item","post",item,1,1,30000,30000)
item.id=nil
D:Observe("item","confirm",item,1,1,30000,30000)
assert(#D.requests==1)
owned={row(40,1,30000)}; create(40); sync(owned)
local _,pv=L:FindAuction(40)
assert(pv and pv.deposit==500 and #D.requests==0)
L:AuctionStatus(40,"Cancelled")
assert(previewLot.lostFees==500)
item.id=123
-- Zero-cost posts are known fees, not missing information.
FF.character={}; owned={}; D.requests={}; D.created={}; D.previews={}
C_AuctionHouse.CalculateItemDeposit=function() return 0 end
local free=L:ConfirmedPurchase(op,1,1000,"manual")
D:Observe("item","post",item,1,1,30000,30000)
owned={row(41,1,30000)}; create(41); sync(owned)
L:AuctionStatus(41,"Expired")
local _,zero=L:FindAuction(41)
assert(zero.depositRecorded and zero.lostDeposit==0 and free.lostFees==0 and not zero.depositNeedsReview)
print("Native deposit capture, separate listings, relisting, partial sales, offline expiry, duplicate events, missing data and manual review passed")

-- Repost while the buy request still needs verification. Commodity preview
-- survives an emptied bag slot, and only the auction ID receives its quote.
FF.character={}; FF.marketKey="EU / Normal / Horde"
owned={}; D.requests={}; D.created={}
deposit.OnEvent(nil,"AUCTION_HOUSE_SHOW")
C_AuctionHouse.CalculateCommodityDeposit=function(id,duration,qty) return duration*100*qty end
local pending=L:Begin(op,13,39000,"commodity")
L:Fail(pending,true)
hooks.CalculateCommodityDeposit(123,1,13)
item.id=nil
hooks.PostCommodity(item,1,13,5626)
item.id=123
owned={row(51,13,5626)}
create(51); sync(owned)
local request=L:DB().pending[pending]
assert(request and not L:FindAuction(51))
local lot=L:VerifyPending(request,assert(L:PendingListing(request)))
assert(lot.auctions[1].deposit==1300 and L:Realized(lot)==0)
hooks.CancelAuction(51)
assert(L:Realized(lot)==0)
ledger.OnEvent(nil,"AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",1,"removed",51)
assert(L:Realized(lot)==-1300 and L:ProfitSeries(now,7).total==-1300)
ledger.OnEvent(nil,"AUCTION_CANCELED",51)
assert(#lot.sales==1 and L:GroupByID(123).profit==-1300)
sync({})
now=now+20
hooks.PostCommodity(item,2,13,5000)
owned={row(52,13,5000)}
create(52)
assert(L:FindAuction(52)==lot and lot.cost==39000)
ledger.OnEvent(nil,"AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",1,"removed",52)
assert(L:Realized(lot)==-1300)
hooks.CancelAuction(52)
assert(L:Realized(lot)==-3900 and L:Stats().realized==-3900)
sync({})
hooks.PostCommodity(item,1,13,5000)
owned={row(53,13,5000)}
create(53)
hooks.CancelAuction(53)
now=now+11
ledger.OnEvent(nil,"AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",1,"removed",53)
assert(L:Realized(lot)==-3900)
ledger.OnEvent(nil,"AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",4,"sold",53)
assert(L:Realized(lot)==-3900)
print("Pending repost, native cancellation, reverse event order and failed cancellation passed")
