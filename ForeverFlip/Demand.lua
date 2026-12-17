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
function D:Enrich(op,item,key,now)
    local d,why=self:Lookup(op.id,op.category,key,now)
    op.demand,op.demandState=d,why
    if not d then return end
    op.soldPerDay=d.daily
    if d.daily==0 then d.label="No sales"; op.flipScore=0; return end
    local competing=0
    for price,qty in pairs(item.levels or {}) do
        if price<=op.sell then competing=competing+qty end
    end
    -- Existing listings ahead of us plus our planned quantity; no new supply
    -- or price elasticity in this rough market-volume estimate.
    competing=math.max(0,competing-op.units)
    d.marketHours=(op.units+competing)/d.daily*24
    d.priceRisk=d.avg and op.sell>d.avg*1.25 or false
    d.label=d.priceRisk and "Price risk" or (d.marketHours<=6 and "Fast" or (d.marketHours<=24 and "Medium" or "Slow"))
    local liquidity=1/(1+d.marketHours/24)
    local profit=math.max(0,op.net or 0)
    local margin=profit/(profit+10000) -- absolute estimated gold profit; one gold is the midpoint
    local coverage=d.hours/24
    local confidence=d.nc and .7 or 1
    local score=math.floor(100*(.65*liquidity+.20*margin+.15*coverage)*confidence+.5)
    op.flipScore=d.priceRisk and math.min(25,score) or score
    if d.priceRisk then d.marketHours=nil end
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
