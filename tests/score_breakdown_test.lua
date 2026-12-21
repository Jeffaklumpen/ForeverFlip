local FF={}
function time() return 100000 end
assert(loadfile("ForeverFlip/Market.lua"))("ForeverFlip",FF)
assert(loadfile("ForeverFlip/Demand.lua"))("ForeverFlip",FF)
local D=FF.Demand
local op={id=1,category="Trade Goods",units=5,buy=1000,cost=5000,sell=1600,net=2600,support=10,historyBased=true,
    priceEvidence={count=6,span=21600,spread=.08},observedAt=time(),fundShare=.1}
local item={levels={[1000]=5,[1650]=10}}
local demand={daily=200,sold=200,hours=24,sure=150,avg=1650,age=3600}
local function near(a,b) assert(math.abs(a-b)<1e-8,("%g != %g"):format(a,b)) end
local function check(t,score)
    assert(t.kind=="scored" and #t.components==4 and t.final==score)
    local sum,max,missing=0,0,0
    for _,p in ipairs(t.components) do
        assert(p.points>=0 and p.points<=p.max and p.label and p.detail and p.meaning and p.formula)
        sum=sum+p.points; max=max+p.max; missing=missing+p.max-p.points
    end
    near(max,100); near(sum,t.raw); near(missing,100-t.raw)
    assert(math.floor(sum+.5)==t.base)
    local running=t.base
    for _,c in ipairs(t.caps) do
        assert(c.lost==math.max(0,running-c.max) and c.reason)
        running=running-c.lost
    end
    assert(running==score)
end
local score,_,trace=D:SafetyScore(op,item,demand,time())
check(trace,score)
local expected={40/(1+7.5/200),25,20*(1-.08/.65),4+4+4*.75+3*(1-1/24)}
for i,p in ipairs(trace.components) do near(p.points,expected[i]) end
assert(score==95 and #trace.caps==0)
-- Price tier backing and gold share are not score factors.
local initial=score
op.fundShare=.99; op.support=1
assert(D:SafetyScore(op,item,demand,time())==initial)
-- Wider price spreads, less history and higher held stock lower the
-- relevant factor; a price already capped at average yields no bonus.
local function copy(t) local r={} for k,v in pairs(t) do r[k]=v end return r end
local changed=copy(op); changed.held=100
local _,_,heldTrace=D:SafetyScore(changed,item,demand,time())
assert(heldTrace.components[1].points<trace.components[1].points)
near(heldTrace.days,107.5/200)
changed=copy(op); changed.priceEvidence={count=6,span=21600,spread=.40}
local _,_,volatile=D:SafetyScore(changed,item,demand,time())
assert(volatile.components[3].points<trace.components[3].points)
changed.priceEvidence={}
local _,_,missingHistory=D:SafetyScore(changed,item,demand,time())
near(missingHistory.components[3].points,10)
local inferred=copy(demand); inferred.nc=true
local _,_,inferredTrace=D:SafetyScore(op,item,inferred,time())
near(inferredTrace.components[4].points,4+4+3*(1-1/24))

-- Multiple active caps are shown with incremental, non-duplicated loss.
demand.nc=true; demand.age=13*3600
op.observedAt=time()-9*3600;op.fundShare=.9
score,_,trace=D:SafetyScore(op,item,demand,time())
check(trace,score)
assert(score==39 and #trace.caps==2)
assert(trace.caps[1].max==49 and trace.caps[1].lost==trace.base-49)
assert(trace.caps[2].max==39 and trace.caps[2].lost==10)
-- Enrich's advisory quantity cap must be in the actual trace, too.
local key="EU / Normal / Horde"
FF.DemandImport={schema=1,key=key,at=time()-3600,items={[1]={sold=200,hours=24,sure=150,avg=1650}}}
op.observedAt=time();op.fundShare=.1;op.overLimit=true;op.smartLimit=2;op.smartReason="Quantity limited by recent sales."
D:Enrich(op,item,key,time())
check(op.scoreBreakdown,op.flipScore)
assert(op.flipScore==39 and #op.scoreBreakdown.caps==1 and op.scoreBreakdown.caps[1].lost==op.scoreBreakdown.base-39)
assert(op.scoreBreakdown.caps[1].reason:find("5 vs 2 recommended",1,true))
-- Unknown is not a fabricated numeric score, and zero sales use the
-- existing early-return rule instead of invented missing components.
D:Enrich(op,item,"Other",time())
assert(op.flipScore==nil and op.scoreBreakdown.kind=="unknown")
FF.DemandImport.items[1].sold=0
D:Enrich(op,item,key,time())
assert(op.flipScore==0 and op.scoreBreakdown.kind=="zero" and op.scoreBreakdown.final==0)
print("Exact score contributions, unearned points, sequential cap deductions, advisory quantity cap, unknown and zero cases passed")

-- Boundaries apply after rounding and never raise a weaker base score.
local sample={daily=200,sold=200,hours=24,sure=200,avg=20000,age=0}
local proof={count=5,span=21600,spread=0}
local trade={units=1,cost=10000,sell=16000,priceEvidence=proof}
local function ceiling(want)
    local v,_,t=D:SafetyScore(trade,{levels={}},sample,time())
    check(t,v)
    assert(#t.caps==(want and 1 or 0))
    if want then assert(t.caps[1].max==want and v==math.min(t.base,want)) end
end
for _,pair in ipairs({{0,69},{1,74},{19,74},{20,79},{49,79},{50,89},{99,89},{100}}) do
    sample.sure=pair[1]; ceiling(pair[2])
end
sample.sure=200
for _,pair in ipairs({{.1999},{1.2-1,89},{.3499,89},{.35,79},{.4999,79},{.50,69}}) do
    proof.spread=pair[1]; ceiling(pair[2])
end
proof.count=4; ceiling(nil)
proof.count=5; proof.span=21599; ceiling(nil)
proof.span=21600; proof.spread=0
for _,pair in ipairs({{299,59},{300,69},{499,69},{500,79},{999,79},{1000}}) do
    trade.sell=math.ceil((10000+pair[1])*100/95)
    ceiling(pair[2])
end
proof.spread=.55; sample.sure=1; trade.sell=10800
local combined,_,details=D:SafetyScore(trade,{levels={}},sample,time())
check(details,combined)
assert(#details.caps==3 and combined<=59)
print("Confirmed share, price history and net ROI boundaries passed")
