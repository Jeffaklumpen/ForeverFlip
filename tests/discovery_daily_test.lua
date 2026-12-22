-- Run with TZ=Europe/Stockholm to exercise 23/25 hour dates.
local FF={marketKey="EU / Normal / Horde",character={}}
function CreateFrame() return {SetScript=function() end,RegisterEvent=function() end} end
local now=2000000
function time(t) if t then return os.time(t) end return now end
date=os.date
for _,file in ipairs({"Market","Demand","Trading"}) do
    assert(loadfile("ForeverFlip/"..file..".lua"))("ForeverFlip",FF)
end
local M,D,T,L=FF.Market,FF.Demand,FF.Trading,FF.Ledger
local rec={hours=24,sold=100,sure=90,avg=15000,last=now}
FF.DemandImport={schema=1,key=FF.marketKey,at=now,items={[1]=rec}}
local m=M.NewMarket()
FF.market=m
local item={name="Sample",levels={[10000]=2,[10100]=3,[15001]=20}}
local h={}
for i=5,1,-1 do h[#h+1]={at=now-i*7200,low=15000} end
m.history[1]=h
m.latest={at=now,book={[1]=item}}
local settings={minProfit=5000,maxSpend=600000}
local function discover() return M.Find(m,settings,600000,true)[1] end
local op=discover()
assert(op.buy==10100 and op.low==10000 and op.units==5 and op.cost==50300 and op.net==20950)
local rows={{qty=2,total=20000},{qty=3,total=30300},{qty=20,total=300020}}
local p=T.Plan(op,rows,settings,600000,15000)
assert(p.qty==5 and p.net==op.net and p.cost==op.cost and not p.overLimit)
settings.maxQuantity=4
assert(not discover() and not T.Plan(op,rows,settings,600000,15000))
settings.maxQuantity=0
assert(not T.Plan(op,rows,settings,600000,10600)) -- last tier loses after fee
settings.maxSpend=50299
assert(not discover())
settings.maxSpend=600000
item.levels={[10000]=1,[10001]=1,[10002]=1,[10003]=1,[10004]=1,[10005]=1,[15001]=20}
assert(not discover())
item.levels[10005]=nil
assert(discover().units==5)
item.levels={[10000]=2,[15001]=2}
for _,case in ipairs({{2,89},{4,79},{6,59},{8,59},{12,59},{13,39}}) do
    rec.last=now-case[1]*3600
    assert(discover().flipScore==case[2])
end
FF.DemandImport.at=now-7*3600
assert(discover().flipScore==59)
rec.last=FF.DemandImport.at-3600
assert(discover().flipScore>89)
FF.DemandImport.at=now; rec.last=now
for _,price in ipairs({15750,15751}) do
    item.levels={[10000]=2,[15001]=2,[price]=1000}
    assert(discover().flipScore<=39)
end
assert(D.Competition({[105]=10,[110]=10,[115]=10,[120]=10},0,100)==17.5)
item.levels={[10000]=10,[15001]=10}
local baseline=discover()
m.scanFills={[1]={{start=now-900,finish=now,qty=10}}}
local boosted=discover()
assert(boosted.flipScore>baseline.flipScore and boosted.scoreBreakdown.scanBonus<=5)
assert(boosted.soldPerDay==100 and boosted.demand.sure==90)
m.scanFills[1][1].start=now-3601
assert(discover().flipScore==baseline.flipScore)
local history={}
for i=1,6 do history[i]={at=now-(7-i)*26000,low=i<=3 and 17000 or 13000} end
local ref,n,trusted=M.Reference(history,now)
assert(trusted and n==6 and ref==13000)
print("Tier discovery, price guards, weighted stock, demand caps and local scan bonus passed")

local function stamp(month,day,hour,min)
    return time({year=2026,month=month,day=day,hour=hour,min=min,sec=0})
end
for _,transition in ipairs({{3,29},{10,25}}) do
    local month,d=transition[1],transition[2]
    now=stamp(month,d+1,1,0)
    local lot={qty=2,cost=200,sales={
        {at=stamp(month,d-1,23,59),net=150,qty=1},
        {at=stamp(month,d,0,0),net=120,qty=1},
        {at=stamp(month,d,23,59),fee=40,qty=0}}}
    L:DB().lots={lot}
    local series=L:ProfitSeries(now)
    assert(#series==3 and series[1].change==50 and series[2].change==-20)
    assert(series[3].change==0 and series[3].value==30 and series.total==30)
    assert(#L:ProfitSeries(now,7)==7 and L:ProfitSeries(now,2).total==-20)
    lot.sales[3]=nil
    assert(L:ProfitSeries(now)[2].change==20)
end
print("Local midnight, DST, zero days, lost fees, undo and running balance passed")
