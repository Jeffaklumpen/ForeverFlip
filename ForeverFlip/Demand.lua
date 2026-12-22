-- External demand never supplies purchase prices. No network calls in WoW.
local _, FF = ...
local D={}
FF.Demand=D
local M=FF.Market
local function number(n) return type(n)=="number" and n==n and n>=0 and n<math.huge end
function D:Data(key,now)
    local data=FF.DemandImport
    if not key then return nil,"Choose market" end
    if not data or data.schema~=1 then return nil,"No data" end
    if data.key~=key then return nil,"Other market" end
    if not number(data.at) or not number(now) or data.at>now+300 or now-data.at>86400 then return nil,"Stale data" end
    if type(data.items)~="table" then return nil,"No data" end
    return data
end
function D:Status(key,now)
    local data,why=self:Data(key,now)
    if not data then return why.." - run Update Demand.cmd" end
    local age=math.max(0,now-data.at)
    return string.format("Sales: %dh old | auctionhouse.tk.gg",math.floor(age/3600))
end
-- Raw snapshot counts only. Never scale partial coverage or divide sure24.
function D:Confirmed(id,category,key,now)
    if M.IsEquipment(category) then return end
    local data=self:Data(key,now)
    local r=data and data.items[id]
    if not r or r.nc==1 or not number(r.hours) or r.hours<1 or r.hours>24
        or not number(r.sold) or not number(r.sure) or r.sure%1~=0 or r.sure>r.sold then return end
    return r.sure,r.hours
end
function D:Lookup(id,category,key,now)
    if M.IsEquipment(category) then return nil,"Gear variants" end
    local data,why=self:Data(key,now)
    if not data then return nil,why end
    local r=data.items[id]
    if not r or not number(r.sold) or not number(r.hours) then return nil,"No data" end
    if r.hours<18 or r.hours>24 then return nil,"Limited data" end
    local daily=r.sold*24/r.hours
    return {daily=daily,sold=r.sold,hours=r.hours,nc=r.nc==1,
        sure=number(r.sure) and r.sure<=r.sold and r.sure or nil,
        avg=number(r.avg) and r.avg>0 and r.avg or nil,
        last=number(r.last) and r.last<=now and r.last or nil,
        age=math.max(0,now-data.at)}
end
-- Recent estimated completed-sale prices may LOWER an asking-price
-- based estimate, but never raise it or alter an actual purchase price.
-- Lookup already rejects wrong-market, expired and low-coverage datasets.
function D:PriceCeiling(id,category,key,now)
    local d=self:Lookup(id,category,key,now)
    if d and d.sold>0 and d.avg then return math.floor(d.avg),d end
    return nil,d
end
-- Count the full near-price stock, then taper to half at +10%
-- and zero at +20%. Use the same burden for size and score.
function D.Competition(levels,qty,sell)
    local total=0
    for price,n in pairs(levels or {}) do
        local weight=1
        if price*100>sell*110 then
            weight=math.max(0,(120*sell-100*price)/(20*sell))
        elseif price*100>sell*105 then
            weight=(115*sell-100*price)/(10*sell)
        end
        total=total+n*weight
    end
    return math.max(0,total-qty)
end

-- Conservative position sizing. Demand is estimated market-wide turnover,
-- not the share we are guaranteed to sell. Buy at most a fraction of a
-- day's estimated sales, reduced by competing supply and tracked stock.
-- With no usable data allow only a very small test position.
function D:QuantityLimit(d,levels,qty,sell,held)
    held=math.max(0,held or 0)
    if not d then
        local limit=math.max(0,3-held)
        return limit,"No recent sales data; small test purchase only.",3
    end
    if d.daily<=0 then return 0,"No recent sales detected.",0 end
    local competing=D.Competition(levels,qty,sell)
    local crowd=competing/d.daily
    if crowd>=3 then return 0,"Too much competing stock for recent demand.",0 end
    local share=.25
    if d.nc or not d.sure or d.sure<math.max(3,d.sold*.25) or d.sold<10 or d.age>12*3600 or not d.avg then share=.10 end
    local position=math.max(1,math.floor(d.daily*share/(1+crowd)))
    local limit=math.max(0,position-held)
    local reason
    if held>=position then reason="You already hold enough of this item."
    elseif crowd>=1 then reason="Competition limits the recommended quantity."
    else reason="Quantity limited by recent sales." end
    return limit,reason,position
end
local function clamp(n) return math.max(0,math.min(1,n)) end
-- The score explanation is produced by the actual scoring pass, not a
-- second approximation in the UI. Caps report their incremental effect
-- on the running integer score, including active caps with zero effect.
local function applyCap(trace,maxScore,reason)
    local before=trace.final
    trace.final=math.min(before,maxScore)
    trace.caps[#trace.caps+1]={max=maxScore,reason=reason,lost=before-trace.final}
end
local function component(label,max,ratio,meaning,detail,formula)
    return {label=label,max=max,points=max*ratio,meaning=meaning,detail=detail,formula=formula}
end
-- Risk-first, deliberately not a sale probability. These four factors
-- sum to 100. A critical risk ceiling is a guard, not another weight.
function D:SafetyScore(op,item,d,now)
    if d.daily==0 then
        local reason="No recent sales detected."
        return 0,reason,{kind="zero",final=0,reason=reason}
    end
    local qty=math.max(1,op.units)
    local costEach=op.cost/qty
    local average=d.avg
    local typicalSell=math.min(op.sell,average or op.sell)
    local netEach=typicalSell-math.ceil(typicalSell*M.AH_FEE_PCT/100)
    local buffer=(netEach-costEach)/math.max(1,costEach)
    local held=math.max(0,op.held or 0)
    local rivals=D.Competition(item.levels,qty,op.sell)
    local marketUnits=qty+held+rivals*.25
    local days=marketUnits/d.daily
    local baseDemand=40/(1+days)
    -- Likely partial fills supplement, but never replace, imported demand.
    local bonus=math.min(40-baseDemand,5*clamp((op.scanSales or 0)/qty))
    local liquidity=(baseDemand+bonus)/40
    local cushion=clamp(buffer/.18)
    -- Historical price stability is blended toward neutral when local
    -- observations are sparse. Price fit never awards separate points:
    -- it only limits this factor if the proposed sale price is too high.
    local e=op.priceEvidence or {}
    local stable=e.spread and clamp(1-e.spread/.65) or .5
    local localEvidence=e.spread and clamp((e.count or 0)/5)*clamp((e.span or 0)/21600) or 0
    local historical=.5+(stable-.5)*localEvidence
    local priceFit=average and clamp(1-math.max(0,op.sell/average-1)*3) or .5
    local priceQuality=math.min(historical,priceFit)
    local sampleEvidence=clamp(d.sold/15)
    local confirmed=not d.nc and d.sure and clamp(d.sure/math.max(1,d.sold)) or 0
    local coverage=clamp(d.hours/24)
    local freshness=1-clamp(d.age/86400)
    local evidencePoints=4*coverage+4*sampleEvidence+4*confirmed+3*freshness
    local function money(v) return v==math.floor(v) and M.MoneyInput(v) or string.format("%.2fc",v) end
    local priceDetails=string.format("%s; %d scans over %.1fh. %s",
        e.spread and string.format("Past lowest asks varied %.1f%%",100*e.spread) or "No prior ask history",
        e.count or 0,(e.span or 0)/3600,
        average and string.format("Sell: %.1f%% of recent average (limit = 100%% - 3x premium)",100*op.sell/average) or "No recent average")
    local priceFormula=string.format("History: 50%% + (%.1f%% stability - 50%%) x %.1f%% confidence (scans/5 x span/6h, each capped at 1). Price limit %.1f%%. Lower value x 20.",
        stable*100,localEvidence*100,priceFit*100)
    local components={
        component("1. Demand & competition",40,liquidity,
            "How much stock must move compared with daily market sales?",
            string.format("%g buy + %g held + 25%% of %.2f weighted rival units = %.2f units. %.2f sold/day. Rival weight fades from +5%% to +20%%.",qty,held,rivals,marketUnits,d.daily),
            string.format("40 / (1 + %.4f days) + %.2f scan bonus = %.2f points",days,bonus,40*liquidity)),
        component("2. Profit margin",25,cushion,
            "Can the price fall without losing money? Uses profit after the 5% AH fee.",
            string.format("Each: cost %s; conservative sell %s; after fee %s. Net profit / cost = %.2f%% (18%% earns full points).",money(costEach),money(typicalSell),money(netEach),buffer*100),
            string.format("25 x %.2f%% of full margin target = %.2f points",cushion*100,25*cushion)),
        component("3. Price stability & realism",20,priceQuality,
            "Past 3 days: spread = highest / lowest cheapest ask - 1. Stability = 1 - spread / 65% (min 0).",
            priceDetails,priceFormula),
        component("4. Sales data reliability",15,evidencePoints/15,
            "Coverage (4p), sample size (4p), confirmed share (4p), freshness (3p).",
            string.format("%.1f/24h observed; %g/15 units; %s; %.1f/24h old.",d.hours,d.sold,
                d.nc and "inferred sales (0 confirmed points)" or (d.sure and string.format("%g/%g confirmed",d.sure,d.sold) or "no confirmed count"),d.age/3600),
            string.format("Coverage %.2f + sample %.2f + confirmed %.2f + freshness %.2f points. Freshness falls from full at 0h to zero at 24h.",
                4*coverage,4*sampleEvidence,4*confirmed,3*freshness)),
    }
    local raw=0
    for _,part in ipairs(components) do raw=raw+part.points end
    local score=math.floor(raw+.5)
    local trace={kind="scored",raw=raw,base=score,final=score,caps={},components=components,days=days,scanBonus=bonus,rivals=rivals,buffer=buffer,priceFit=priceFit,historical=historical}
    local cap,reason=100,nil
    local function limit(n,why)
        applyCap(trace,n,why)
        if n<cap then cap,reason=n,why end
    end
    if average and buffer<=0 then limit(15,"Recent sale price would not cover purchase cost and AH fee.")
    elseif average and op.sell>average*1.25 then limit(25,"Suggested price is over 25% above recent sales.")
    elseif not average then limit(49,"Missing recent average sale price.") end
    if d.age>12*3600 then limit(49,"Sales data is over 12 hours old.")
    elseif d.sold<3 then limit(59,"Fewer than 3 recent sales detected.")
    elseif confirmed==0 then limit(69,"No confirmed sales.")
    elseif confirmed<.10 then limit(74,"Under 10% of sales confirmed.")
    elseif confirmed<.25 then limit(79,"Under 25% of sales confirmed.")
    elseif confirmed<.50 then limit(89,"Under 50% of sales confirmed.") end
    -- Only count inactivity observable at import time. Import staleness
    -- already has its own independent penalty above.
    if d.last then
        local hours=(now-d.age-d.last)/3600
        if hours>12 then limit(39,"No sale in last 12h of data.")
        elseif hours>=6 then limit(59,"No sale in last 6h of data.")
        elseif hours>=4 then limit(79,"No sale in last 4h of data.")
        elseif hours>=2 then limit(89,"No sale in last 2h of data.") end
    end
    -- Apply spread ceilings only once the history factor has full confidence.
    -- Allow for subtraction noise in highest / lowest - 1.
    if localEvidence==1 then
        local spread=e.spread+1e-10
        if spread>=.50 then limit(69,"Price spread at least 50%.")
        elseif spread>=.35 then limit(79,"Price spread at least 35%.")
        elseif spread>=.20 then limit(89,"Price spread at least 20%.") end
    end
    if buffer<.03 then limit(59,"Under 3% ROI after AH fee.")
    elseif buffer<.05 then limit(69,"Under 5% ROI after AH fee.")
    elseif buffer<.10 then limit(79,"Under 10% ROI after AH fee.") end
    if op.observedAt then
        local age=math.max(0,now-op.observedAt)
        if age>8*3600 then limit(39,"Auction scan is over 8 hours old.")
        elseif age>2*3600 then limit(59,"Auction scan is over 2 hours old.") end
    end
    score=trace.final
    if not reason or score<cap then
        local largest=0
        local priceHint=localEvidence<1 and "Limited price history." or string.format("Price spread: %.1f%%.",100*(e.spread or 0))
        if priceFit<historical then priceHint=average and "Above the recent average sale price." or "Missing average sale price." end
        local hints={string.format("Stock and competition: %.2f days of sales.",days),
            string.format("ROI after AH fee: %.1f%%.",buffer*100),priceHint,"Limited sales evidence."}
        for i,part in ipairs(components) do
            local loss=part.max-part.points
            if loss>largest then largest=loss; reason=hints[i] end
        end
        if largest<1 then reason="Strong demand, stable price and good sales evidence." end
    end
    return score,reason,trace
end
function D:Enrich(op,item,key,now)
    local d,why=self:Lookup(op.id,op.category,key,now)
    op.demand,op.demandState=d,why
    op.flipScore,op.scoreReason,op.scoreBreakdown,op.soldPerDay=nil,nil,nil,nil
    if not d then
        if op.overLimit then op.scoreReason=op.smartReason end
        local _,_,hint=self.Presentation(op)
        op.scoreBreakdown={kind="unknown",reason=hint,note=op.overLimit and op.smartReason or nil}
        return
    end
    op.soldPerDay=d.daily
    if d.daily==0 then
        d.label="No sales"
        op.flipScore,op.scoreReason,op.scoreBreakdown=self:SafetyScore(op,item,d,now)
        return
    end
    op.flipScore,op.scoreReason,op.scoreBreakdown=self:SafetyScore(op,item,d,now)
    d.marketHours=op.scoreBreakdown.days*24
    d.priceRisk=d.avg and op.sell>d.avg*1.25 or false
    d.uncertain=d.nc or not d.sure or d.sure<math.max(3,d.sold*.25) or d.age>43200 or (d.last and now-d.age-d.last>=21600)
    d.label=d.priceRisk and "Price risk" or (d.marketHours<=6 and "Fast" or (d.marketHours<=24 and "Medium" or "Slow"))
    if op.overLimit then
        -- Never let an oversized speculative purchase rank with the
        -- recommended positions, even if its paper profit is large.
        local reason=op.smartReason or "Quantity exceeds the recommended amount."
        applyCap(op.scoreBreakdown,39,reason..(op.smartLimit and string.format(" (%g vs %g recommended)",op.units,op.smartLimit) or ""))
        op.flipScore=op.scoreBreakdown.final
        op.scoreReason=reason
    end
    if d.priceRisk then d.marketHours=nil end
end
-- Stable, easily read labels. Unknown is never mistaken for a score of zero.
function D.ScorePresentation(op)
    if op.vendor then return "-","Vendor","goldBright" end
    local v=op.flipScore
    if v==nil then
        if op.overLimit then return "-","High risk","risk" end
        return "-","Unknown","muted"
    end
    if v>=80 then return tostring(v),"Strong","green" end
    if v>=65 then return tostring(v),"Promising","gold" end
    if v>=40 then return tostring(v),"Caution","warning" end
    return tostring(v),"High risk","risk"
end
-- Presentation is deliberately independent of the ranking score. The
-- player should be able to understand a row without knowing the formula.
function D.Presentation(op)
    if op.vendor then return "Instant NPC sale","goldBright","No AH demand required." end
    local d=op.demand
    if not d then
        local state=op.demandState
        if state=="Stale data" then return "Update data","muted","Sales data is out of date. Run Update Demand.cmd."
        elseif state=="Other market" then return "No sales data","muted","Update sales data for this market."
        elseif state=="Gear variants" then return "Not rated","muted","Different versions of this item make sales estimates unreliable."
        elseif state=="Limited data" then return "Too little data","muted","Not enough recent sales information to estimate speed."
        else return "No sales data","muted","No reliable sales estimate is available for this item." end
    end
    if d.daily==0 then return "No sales seen","warning","No sales were detected in the recent market data."
    elseif d.priceRisk then return "High sell price","warning","Your suggested price is much higher than recent sales. It may be hard to sell."
    elseif d.label=="Fast" and d.uncertain then return "Uncertain","warning","Limited recent evidence of frequent sales."
    elseif d.label=="Fast" then return "Likely fast","green","Market demand looks strong for the planned quantity."
    elseif d.label=="Medium" then return "Likely steady","gold","Market demand looks reasonable for the planned quantity."
    else return "Likely slow","warning","The planned quantity is large compared with recent market demand." end
end
function D.Rate(n)
    if n==0 then return "0" end
    if n>=10000 then return string.format("~%.0fk",n/1000) end
    if n>=1000 then return string.format("~%.1fk",n/1000) end
    if n<1 then return "<1" end
    return string.format("~%.0f",n)
end
function D.Time(h)
    if not h then return "-" end
    if h<1 then return "~<1h" end
    if h<24 then return string.format("~%.0fh",h) end
    return string.format("~%.1fd",h/24)
end
