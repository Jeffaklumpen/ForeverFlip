local FF={}
function time() return 100000 end
assert(loadfile("ForeverFlip/Market.lua"))("ForeverFlip",FF)
assert(loadfile("ForeverFlip/DemandData.lua"))("ForeverFlip",FF)
assert(loadfile("ForeverFlip/Demand.lua"))("ForeverFlip",FF)
local M,D=FF.Market,FF.Demand
local market="EU / Normal / Horde"
FF.marketKey=market
assert(not D:Lookup(1,"Trade Goods",market,time()))
FF.DemandImport={schema=1,key=market,at=time()-3600,items={
    [1]={sold=75,hours=20,sure=50,avg=180,last=time()-7200},
    [2]={sold=0,hours=24,nc=1},
    [3]={sold=9,hours=2},
    [4]={hours=24},
    [5]={sold=24,hours=24,avg=90,nc=1}
}}
local d=D:Lookup(1,"Trade Goods",market,time())
assert(d.daily==90 and d.sure==50 and d.hours==20)
assert(D:Lookup(2,"Recipes",market,time()).daily==0)
assert(not D:Lookup(3,"Trade Goods",market,time()))
assert(not D:Lookup(4,"Trade Goods",market,time()))
assert(not D:Lookup(1,"Armor",market,time()))
assert(not D:Lookup(1,"Trade Goods","EU / PvP / Horde",time()))
assert(not D:Lookup(1,"Trade Goods",market,time()+86400))
local book={}
for i=1,5 do
    local qty=(i==3 or i==4) and 3 or 10
    M.Add(book,i,"Item "..i,qty,qty*100,1,"Trade Goods")
    M.Add(book,i,"Item "..i,30,6000,1,"Trade Goods")
end
local m=M.NewMarket()
M.Record(m,book,time(),"all")
local s={minSold=0,minROI=10,minProfit=0,maxSpend=100000}
local results=M.Find(m,s,100000)
assert(#results==4)
M.Sort(results,"soldPerDay",false)
assert(results[1].id==1 and results[1].soldPerDay==90)
assert(results[1].demand.marketHours==10/90*24 and results[1].demand.label=="Fast")
-- Changing available gold does not alter a score if the same purchase fits.
local smallerWallet=M.Find(m,s,1000)
local sameFlip=false
for _,r in ipairs(smallerWallet) do
    if r.id==1 then
        sameFlip=true
        assert(r.flipScore==results[1].flipScore and r.fundShare==nil)
    end
end
assert(sameFlip)
for _,r in ipairs(M.Find(m,s,999)) do assert(r.id~=1) end
assert(results[1].saleCapped and results[1].sell==180 and results[1].askTarget==199 and results[1].net==710)
assert(results[2].id==2 and results[2].flipScore==0 and results[2].overLimit)
assert(results[3].id==3 and not results[3].flipScore)
for _,r in ipairs(results) do assert(r.id~=5) end
local label,tone=D.Presentation(results[1])
assert(label=="Likely fast" and tone=="green")
label,tone=D.Presentation({demand={daily=0}})
assert(label=="No sales seen" and tone=="warning")
label,tone=D.Presentation({demandState="No data"})
assert(label=="No sales data" and tone=="muted")
assert(D.Presentation({demandState="Stale data"})=="Update data")
assert(D.Presentation({demandState="Limited data"})=="Too little data")
assert(D.Rate(0)=="0" and D.Rate(.07)=="<1")
s.minSold=20
results=M.Find(m,s,100000)
assert(#results==1)
s.minSold=100
assert(#M.Find(m,s,100000)==0)
-- Strong safety ratings need realistic prices, recent data, market volume,
-- a margin buffer and reliable data. A huge paper profit is not safe.
local op={units=5,buy=1000,cost=5000,sell=1600,net=2600,support=10,historyBased=true,
    priceEvidence={count=6,span=21600,spread=.08},observedAt=time(),fundShare=.1}
local item={levels={[1000]=5,[1650]=10}}
local demand={daily=200,sold=200,hours=24,sure=150,avg=1650,age=3600}
local high=D:SafetyScore(op,item,demand,time())
assert(high>=80 and high<=100)
local function copy(t) local r={} for k,v in pairs(t) do r[k]=v end return r end
local expensive=copy(op); expensive.sell=5000; expensive.net=100000
local wrongPrice=copy(demand); wrongPrice.avg=1000
assert(D:SafetyScore(expensive,item,wrongPrice,time())<=15)
local scarce=copy(demand); scarce.daily=.5; scarce.sold=1
assert(D:SafetyScore(op,item,scarce,time())<=59 and D:SafetyScore(op,item,scarce,time())<high)
local stale=copy(op); stale.observedAt=time()-9*3600
assert(D:SafetyScore(stale,item,demand,time())<=39)
local oldSales=copy(demand); oldSales.age=13*3600
assert(D:SafetyScore(op,item,oldSales,time())<=49)
local unconfirmed=copy(demand); unconfirmed.sure=0; unconfirmed.nc=true
assert(D:SafetyScore(op,item,unconfirmed,time())<=79)
local missingAvg=copy(demand); missingAvg.avg=nil
assert(D:SafetyScore(op,item,missingAvg,time())<=49)
local bigSpend=copy(op); bigSpend.fundShare=.9
assert(D:SafetyScore(bigSpend,item,demand,time())==high)
local noSpend=copy(op); noSpend.fundShare=nil
assert(D:SafetyScore(noSpend,item,demand,time())==high)
assert(D:SafetyScore(op,item,{daily=0},time())==0)
local sorted={{id=1,net=500000,flipScore=15},{id=2,net=1,flipScore=high},{id=3,net=999999}}
M.Sort(sorted,"flipScore",false)
assert(sorted[1].id==2 and sorted[2].id==1 and sorted[3].id==3)
assert(D.ScorePresentation({flipScore=high})==tostring(high))
local label,classification,tone=D.ScorePresentation({flipScore=15})
assert(label=="15" and classification=="High risk" and tone=="risk")
assert(D.ScorePresentation({})=="-")
print("External demand, price risk, market/time isolation, missing vs zero, scores and filter passed")
-- Recent estimated sale prices lower the actual sell/profit estimate, not
-- merely the score, for both discovery and the subsequent live buy guard.
function CreateFrame()
    return {RegisterEvent=function() end,SetScript=function() end}
end
assert(loadfile("ForeverFlip/Trading.lua"))("ForeverFlip",FF)
FF.DemandImport.items[6]={sold=15,hours=24,avg=80000,sure=12}
local example={}
M.Add(example,6,"Example",1,50000,1,"Trade Goods")
M.Add(example,6,"Example",3,450000,1,"Trade Goods")
local bookMarket=M.NewMarket()
M.Record(bookMarket,example,time(),"all")
local opts={maxSpend=100000,minProfit=1}
local r=M.Find(bookMarket,opts,100000)[1]
assert(r and r.sell==80000 and r.askTarget==149999 and r.net==26000 and r.saleCapped)
local live={{qty=1,total=50000},{qty=3,total=450000}}
local plan=FF.Trading.Plan(r,live,opts,100000,70000)
assert(plan and plan.sell==70000 and plan.net==16500)
plan=FF.Trading.Plan(r,live,opts,100000,100000)
assert(plan and plan.sell==80000 and plan.net==26000)
assert(not FF.Trading.Plan(r,live,opts,100000,51000))
assert(#M.Find(bookMarket,{maxSpend=100000,minProfit=26001},100000)==0)
assert(not D:PriceCeiling(6,"Trade Goods","EU / PvP / Horde",time()))
assert(not D:PriceCeiling(6,"Trade Goods",market,time()+86400))
print("Recent sale ceiling, realistic discovery profit and live purchase recheck passed")

local weak={id=1,units=1,sell=169,cost=100,category="Trade Goods"}
FF.DemandImport.at=time()
FF.DemandImport.key=market
FF.DemandImport.items[1]={sold=900,hours=24,avg=180,sure=1}
D:Enrich(weak,{levels={[100]=1}},market,time())
assert(D.Presentation(weak)=="Uncertain")
FF.DemandImport.items[1].sure=500
FF.DemandImport.items[1].last=time()-7*3600
D:Enrich(weak,{levels={[100]=1}},market,time())
assert(D.Presentation(weak)=="Uncertain")

do
    local r={hours=20,sold=77,sure=50,sure1=9}
    FF.DemandImport={schema=1,key=market,at=time(),items={[42]=r}}
    local function read(age) return D:Confirmed(42,"Trade Goods",market,time()+age) end
    local day,hour,coverage=read(3599)
    assert(day==50 and hour==9 and coverage==20)
    assert(select(2,read(3600))==nil and read(3600)==50)
    r.sure1=0
    assert(select(2,read(0))==0)
    r.sure1=51
    assert(select(2,read(0))==nil)
    r.sure1=nil
    assert(select(2,read(0))==nil)
    r.nc=1
    assert(read(0)==nil)
end
