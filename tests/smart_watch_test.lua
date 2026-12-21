local now=100000
function time() return now end
function CreateFrame() return {RegisterEvent=function() end,SetScript=function() end} end
local FF={marketKey="EU / Normal / Horde",character={}}
for _,file in ipairs({"Market","Demand","Trading"}) do assert(loadfile("ForeverFlip/"..file..".lua"))("ForeverFlip",FF) end
local M,D,L,T=FF.Market,FF.Demand,FF.Ledger,FF.Trading
local key=FF.marketKey
local offers={id=1,name="Cloth",category="Trade Goods"}
FF.DemandImport={schema=1,key=key,at=now,items={
    [1]={sold=80,hours=24,avg=180,sure=70},
    [2]={sold=0,hours=24,avg=180},
    [3]={sold=80,hours=24,avg=180,sure=70},
    [5]={sold=80,hours=24,avg=180,nc=1},
}}
local d=D:Lookup(1,"Trade Goods",key,now)
assert(D:QuantityLimit(d,{[100]=20,[200]=10},20,180,0)==20)
assert(D:QuantityLimit(d,{[100]=20,[180]=80},20,180,0)==10)
assert(D:QuantityLimit(d,{[100]=20,[180]=240},20,180,0)==0)
assert(D:QuantityLimit(d,{[100]=20,[200]=10},20,180,15)==5)
assert(D:QuantityLimit(nil,{},1,180,0)==3)
assert(D:QuantityLimit(D:Lookup(2,"Trade Goods",key,now),{},1,180,0)==0)
assert(D:QuantityLimit(D:Lookup(5,"Trade Goods",key,now),{},1,180,0)==8)
local function bookFor(n,other)
    local book={}
    M.Add(book,1,"Cloth",n,100*n,1,"Trade Goods")
    M.Add(book,1,"Cloth",other,200*other,1,"Trade Goods")
    return book
end
FF.market=M.NewMarket()
local settings={maxSpend=100000,minProfit=1}
M.Record(FF.market,bookFor(20,50),now,"all")
local results,caution=M.Find(FF.market,settings,100000)
assert(#results==1 and results[1].units==20 and results[1].smartLimit==20 and caution==0)
local op=results[1]
now=now+1
M.Record(FF.market,bookFor(200,100),now,"all")
results,caution=M.Find(FF.market,settings,100000)
assert(#results==1 and results[1].overLimit and results[1].flipScore<=39 and caution==1)
-- A live price tier that is too big must not be partially bought.
local plan,err,obs=T.Plan(op,{{qty=21,total=2100},{qty=50,total=10000}},settings,100000,180)
assert(plan and plan.overLimit and plan.qty==21 and obs.smartLimit==20 and not err)
-- Smaller live supply can still be purchased profitably.
plan=T.Plan(op,{{qty=8,total=800},{qty=50,total=10000}},settings,100000,180)
assert(plan and plan.qty==8 and plan.net==568)
-- A new cheaper complete tier can be taken when it leaves a genuinely
-- profitable resale gap and the later full tier would exceed the cap.
plan=T.Plan(op,{{qty=5,total=250},{qty=40,total=4000},{qty=50,total=10000}},settings,100000,180)
assert(plan and plan.qty==5 and plan.sell==99)
-- Already-owned stock and pending requests count once, not again when listed.
local lot=L:ConfirmedPurchase(offers,15,1500,"commodity")
local owned={{auctionID=11,quantity=15,itemKey={itemID=1},status=0,buyoutAmount=2700}}
C_AuctionHouse={GetOwnedAuctions=function() return owned end,HasFullOwnedAuctionResults=function() return true end}
assert(L:SyncOwned(true))
assert(L:Exposure()[1]==15)
local pending=L:Begin(offers,2,200,"commodity")
assert(L:Exposure()[1]==17)
plan=T.Plan(op,{{qty=4,total=400},{qty=50,total=10000}},settings,100000,180)
assert(plan and plan.overLimit and plan.smartLimit==3 and plan.held==17)
L:Fail(pending,false)
plan=T.Plan(op,{{qty=4,total=400},{qty=50,total=10000}},settings,100000,180)
assert(plan and not plan.overLimit and plan.qty==4 and plan.held==15 and plan.smartLimit==5)
-- Fresh full scan shows competing auctions below owned price of 180c.
local marketBook={}
M.Add(marketBook,1,"Cloth",10,1500,1,"Trade Goods")
M.Add(marketBook,1,"Cloth",15,2700,1,"Trade Goods")
now=now+1
M.Record(FF.market,marketBook,now,"all")
local g=L:GroupByID(1)
assert(g.watch.label=="Undercut" and g.watch.low==150 and g.watch.relist==149)
assert(g.watch.profit==nil and g.watch.beforeDeposit==615 and g.expectedListedProfit==1065 and g.profit==0)
lot.auctions[1].deposit=100
g=L:GroupByID(1)
assert(g.watch.profit==515 and g.watch.cancelDeposit==100 and g.profit==0)
-- Other targeted categories do not erase a valid tracked market quote.
now=now+10
M.Record(FF.market,{},now,"targeted")
assert(L:GroupByID(1).watch.label=="Undercut")
-- Fresh matched prices are distinguished from undercut, missing and stale.
now=now+10
local match={}
M.Add(match,1,"Cloth",15,2700,1,"Trade Goods")
M.Record(FF.market,match,now,"all")
assert(L:GroupByID(1).watch.label=="At market price")
M.Add(match,1,"Cloth",1,100,1,"Trade Goods")
now=now+1
M.Record(FF.market,match,now,"all")
assert(L:GroupByID(1).watch.profit<0)
FF.marketKey="EU / PvP / Horde"
assert(L:GroupByID(1).watch.label=="Refresh listings")
FF.marketKey=key
now=now+1801
assert(L:GroupByID(1).watch.label=="Refresh listings")
L:SyncOwned(true)
assert(L:GroupByID(1).watch.label=="Scan out of date")
M.Record(FF.market,{},now+1,"all")
assert(L:GroupByID(1).watch.label=="Not scanned")
print("Smart quantity, market crowding, exposure, fresh live tier checks, watch/undercut, relist loss, partial scan retention and stale/other market guards passed")
-- Regression for the reported 60g max spend / 50s min profit case:
-- profitable large and unknown-data positions remain discoverable as
-- caution rows; low-priced but unprofitable or over-budget positions do not.
FF.character={}
FF.DemandImport={schema=1,key=key,at=now,items={
    [20]={sold=80,hours=24,avg=1800,sure=70},
    [21]={sold=80,hours=24,avg=1800,sure=70},
    [23]={sold=0,hours=24,avg=1800},
}}
local bigBook={}
local function add(id,qty,low,other)
    M.Add(bigBook,id,"Item "..id,qty,qty*low,1,"Trade Goods")
    M.Add(bigBook,id,"Item "..id,math.max(100,qty),math.max(100,qty)*other,1,"Trade Goods")
end
add(20,10,1000,2000) -- recommended
add(21,200,1000,2000) -- oversized
add(22,50,1000,1800) -- no sales data
add(23,50,1000,2000) -- no recent sales
add(24,5,1000,1010) -- insufficient margin
add(25,650,1000,1800) -- over budget
local bigMarket=M.NewMarket()
M.Record(bigMarket,bigBook,now,"all")
local opts={maxSpend=600000,minProfit=5000,minSold=0}
local flips,risky=M.Find(bigMarket,opts,600000)
assert(#flips==4 and risky==3)
M.Sort(flips,"flipScore",false)
assert(flips[1].id==20 and not flips[1].overLimit)
for i=2,#flips do
    assert(flips[i].overLimit and (flips[i].flipScore==nil or flips[i].flipScore<=39))
end
assert(#M.Find(bigMarket,{maxSpend=600000,minProfit=5000,minSold=1},600000)==2)
assert(#M.Find(bigMarket,opts,5000)==0) -- actual gold is a hard limit
print("60g / 50s regression: larger or unknown demand flips visible, score caution, min sales, cost and profit filters remain strict")
