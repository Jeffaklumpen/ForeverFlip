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
    local competing=0
    for price,n in pairs(levels or {}) do
        if price<=sell*1.05 then competing=competing+n end
    end
    competing=math.max(0,competing-qty)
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
-- Risk-first, deliberately not a sale probability. Do not reward large paper
-- profits: use realistic margin buffer, demand and evidence quality instead.
function D:SafetyScore(op,item,d,now)
    if d.daily==0 then return 0,"No recent sales detected." end
    local qty=math.max(1,op.units)
    local costEach=op.cost/qty
    local average=d.avg
    local typicalSell=math.min(op.sell,average or op.sell)
    local netEach=typicalSell-math.ceil(typicalSell*M.AH_FEE_PCT/100)
    local buffer=(netEach-costEach)/math.max(1,costEach)
    local nearby=0
    for price,n in pairs(item.levels or {}) do
        if price<=op.sell*1.05 then nearby=nearby+n end
    end
    -- Cheap tier is being bought. Similar-priced inventory still competes
    -- with the intended resale; model a portion as additional selling pressure.
    local marketUnits=qty+math.max(0,nearby-qty)*.25
    local days=marketUnits/d.daily
    local liquidity=1/(1+days)
    local cushion=clamp(buffer/.18)
    local priceFit=average and clamp(1-math.max(0,op.sell/average-1)*3) or .3
    local e=op.priceEvidence or {}
    local stable=e.spread and clamp(1-e.spread/.65) or .35
    local localEvidence=clamp((e.count or 0)/5)*clamp((e.span or 0)/21600)
    local backing=clamp((op.support or 0)/math.max(2,qty))
    local priceEvidence=.45*priceFit+.25*stable*localEvidence+.30*backing
    local sampleEvidence=clamp(d.sold/15)
    local confirmed=d.sure and clamp(d.sure/math.max(1,d.sold)) or 0
    local coverage=clamp(d.hours/24)
    local evidence=.35*coverage+.35*sampleEvidence+.20*confirmed+.10*(1-clamp(d.age/86400))
    local capital=op.fundShare and clamp(1-op.fundShare) or .65
    local score=math.floor(100*(.35*liquidity+.25*cushion+.20*priceEvidence+.15*evidence+.05*capital)+.5)
    local cap,reason=100,nil
    local function limit(n,why)
        if n<cap then cap,reason=n,why end
    end
    if not average then limit(49,"Missing recent sale price.") end
    if average and buffer<=0 then limit(15,"Recent sale price would not cover purchase cost and AH fee.") end
    if average and op.sell>average*1.25 then limit(25,"Suggested price is far above recent sales.")
    elseif average and op.sell>average*1.10 then limit(59,"Suggested price is above recent sales.") end
    if buffer<.03 then limit(59,"Very little room for a price drop.") end
    if days>3 then limit(39,"Large quantity compared with recent market sales.")
    elseif days>1 then limit(64,"Likely slow to clear planned stock.") end
    if d.sold<3 then limit(44,"Very few recent sales detected.")
    elseif d.sold<10 then limit(69,"Limited recent sale evidence.") end
    if d.nc then limit(79,"Sales of this item are inferred, not confirmed.")
    elseif not d.sure or d.sure<=0 then limit(79,"No confirmed sales in the data window.") end
    if not op.historyBased or localEvidence<.5 then limit(84,"Limited independent price scan history.") end
    if e.spread and e.spread>.50 and (e.count or 0)>=3 then limit(65,"Recent asking prices vary considerably.") end
    if d.age>12*3600 then limit(49,"Sales data is over 12 hours old.")
    elseif d.age>4*3600 then limit(74,"Recent sales data is getting old.") end
    if op.observedAt then
        local age=math.max(0,now-op.observedAt)
        if age>8*3600 then limit(39,"Auction scan is over 8 hours old.")
        elseif age>2*3600 then limit(59,"Auction scan is over 2 hours old.") end
    end
    if op.fundShare and op.fundShare>.75 then limit(59,"This purchase ties up most of your gold.")
    elseif op.fundShare and op.fundShare>.5 then limit(79,"This purchase ties up over half your gold.") end
    score=math.min(score,cap)
    if score>=80 then reason="Strong demand, realistic price and good sales evidence."
    elseif not reason then
        if score>=65 then reason="Useful sales evidence and a reasonable price buffer."
        elseif days>1 then reason="Demand is limited compared with planned stock."
        elseif cushion<.5 then reason="A smaller price drop could erase the estimated profit."
        else reason="Market evidence is useful but not conclusive." end
    end
    return score,reason
end
function D:Enrich(op,item,key,now)
    local d,why=self:Lookup(op.id,op.category,key,now)
    op.demand,op.demandState=d,why
    op.flipScore,op.scoreReason=nil,nil
    if not d then
        if op.overLimit then op.scoreReason=op.smartReason end
        return
    end
    op.soldPerDay=d.daily
    if d.daily==0 then d.label="No sales"; op.flipScore=0; op.scoreReason="No recent sales detected."; return end
    local competing=0
    for price,qty in pairs(item.levels or {}) do
        if price<=op.sell then competing=competing+qty end
    end
    competing=math.max(0,competing-op.units)
    d.marketHours=(op.units+competing)/d.daily*24
    d.priceRisk=d.avg and op.sell>d.avg*1.25 or false
    d.label=d.priceRisk and "Price risk" or (d.marketHours<=6 and "Fast" or (d.marketHours<=24 and "Medium" or "Slow"))
    op.flipScore,op.scoreReason=self:SafetyScore(op,item,d,now)
    if op.overLimit then
        -- Never let an oversized speculative purchase rank with the
        -- recommended positions, even if its paper profit is large.
        op.flipScore=math.min(op.flipScore,39)
        op.scoreReason=op.smartReason or "Quantity exceeds the recommended amount."
    end
    if d.priceRisk then d.marketHours=nil end
end
-- Stable, easily read labels. Unknown is never mistaken for a score of zero.
function D.ScorePresentation(op)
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
