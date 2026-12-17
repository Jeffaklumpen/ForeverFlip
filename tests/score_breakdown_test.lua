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
    assert(t.kind=="scored" and #t.components==10 and t.final==score)
    local sum,max,missing=0,0,0
    for _,p in ipairs(t.components) do
        assert(p.points>=0 and p.points<=p.max and p.label and p.detail)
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
local expected={35/(1+7.5/200),25,9,5*(1-.08/.65),6,5.25,5.25,3*.75,1.5*(1-1/24),4.5}
for i,p in ipairs(trace.components) do near(p.points,expected[i]) end
assert(score==97 and #trace.caps==0)
-- Multiple active caps are shown with incremental, non-duplicated loss.
demand.nc=true; demand.age=13*3600
op.observedAt=time()-9*3600;op.fundShare=.9
score,_,trace=D:SafetyScore(op,item,demand,time())
check(trace,score)
assert(score==39 and #trace.caps==4)
assert(trace.caps[1].max==79 and trace.caps[1].lost>0)
assert(trace.caps[2].max==49 and trace.caps[2].lost==30)
assert(trace.caps[3].max==39 and trace.caps[3].lost==10)
assert(trace.caps[4].max==59 and trace.caps[4].lost==0)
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
