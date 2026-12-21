-- Simulate the asynchronous browse + item detail APIs, not the live server.
local lastFrame
function CreateFrame()
    local f={scripts={}}
    function f:RegisterEvent() end
    function f:SetScript(name,func) self.scripts[name]=func end
    lastFrame=f
    return f
end
local clock=10
function GetTime() return clock end
function time() return 100000+math.floor(clock) end
function GetItemInfoInstant(id) return id,nil,nil,nil,1000+id,({[1]=7,[2]=0,[3]=4})[id] end
C_Item={GetItemMaxStackSizeByID=function() return 1 end,GetItemNameByID=function(id) return "Test "..id end}
local FF={UI={frame=true,Refresh=function() end}}
function FF:SetStatus(msg) self.status=msg end
function FF:Print(msg) self.message=msg end
assert(loadfile("ForeverFlip/Market.lua"))("ForeverFlip",FF)
local M=FF.Market
local keys={{itemID=1,itemLevel=0,itemSuffix=0},{itemID=2,itemLevel=0,itemSuffix=0},{itemID=3,itemLevel=0,itemSuffix=0}}
local browseFull=false
local itemFull=false
local current
local requests={}
local pageRequested=false
local function call(name,args) requests[#requests+1]={name,args} end
C_AuctionHouse={
    IsThrottledMessageSystemReady=function() return true end,
    SendBrowseQuery=function(q) call("browse",q) end,
    HasFullBrowseResults=function() return browseFull end,
    RequestMoreBrowseResults=function() call("moreBrowse"); browseFull=true end,
    GetBrowseResults=function() return {
        {itemKey=keys[1],minPrice=100,totalQuantity=20},
        {itemKey=keys[2],minPrice=100,totalQuantity=20},
        {itemKey=keys[3],minPrice=100,totalQuantity=20}, -- excluded category
    } end,
    SendSearchQuery=function(key) current=key; call("search",key); itemFull=false end,
    GetNumItemSearchResults=function() return 2 end,
    GetItemSearchResultInfo=function(key,index)
        return {itemKey=key,quantity=10,buyoutAmount=index==1 and 100 or 200}
    end,
    HasFullItemSearchResults=function() return itemFull end,
    RequestMoreItemSearchResults=function() pageRequested=true; itemFull=true end,
    HasFullCommoditySearchResults=function() return true end,
    GetNumCommoditySearchResults=function() return 2 end,
    GetCommoditySearchResultInfo=function(id,index) return {itemID=id,quantity=10,unitPrice=index==1 and 100 or 200} end,
}
assert(loadfile("ForeverFlip/Targeted.lua"))("ForeverFlip",FF)
local T=FF.Targeted
local f=lastFrame
local function tick() clock=clock+0.9; if T.active then T:Tick(T.active) end end
local function event(name,arg) f.scripts.OnEvent(f,name,arg) end
local market=M.NewMarket()
assert(T:Start(market,{["Trade Goods"]=true,Consumables=true},100000))
tick()
assert(requests[1][1]=="browse")
local classSet={}
for _,v in ipairs(requests[1][2].itemClassFilters) do classSet[v.classID]=true end
assert(classSet[0] and classSet[7] and not classSet[4])
assert(#requests[1][2].filters==6 and requests[1][2].filters[1]==6)
event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
tick()
assert(requests[2][1]=="moreBrowse")
event("AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
tick()
assert(#T.active.queue==2)
tick()
assert(current.itemID==1)
event("ITEM_SEARCH_RESULTS_UPDATED",keys[3])
tick()
assert(not pageRequested)
event("ITEM_SEARCH_RESULTS_UPDATED",keys[1])
tick()
assert(pageRequested and not T.active.book[1])
event("ITEM_SEARCH_RESULTS_ADDED",keys[1])
tick()
assert(T.active.book[1].levels[100]==10)
tick()
assert(current.itemID==2)
event("COMMODITY_SEARCH_RESULTS_UPDATED",2)
tick()
tick()
assert(not T.active and market.latest.scope=="targeted")
assert(market.latest.checked==2 and market.latest.book[1] and market.latest.book[2] and not market.latest.book[3])
assert(#M.Find(market,{categories={["Trade Goods"]=true,Consumables=true},minROI=10,minProfit=0,maxSpend=100000},100000)==2)
assert(market.latest.book[2].levels[200]==10)
local old=market.latest
T:Start(market,{["Trade Goods"]=true},100000)
tick()
event("AUCTION_HOUSE_CLOSED")
assert(not T.active and market.latest==old)
assert(not T:Start(market,{},100000))
-- Real client category metadata: use only the selected class/subclass.
AuctionCategories={{filters={{classID=7,subClassID=1},{classID=7,subClassID=2}}},{filters={{classID=0,subClassID=0}}}}
AUCTION_HOUSE_DEFAULT_FILTERS={[6]=true,[7]=true,[8]=true,[9]=true,[10]=true,[11]=true,[2]=false}
assert(T:Start(market,{["Trade Goods"]=true},100000))
local q=requests[#requests][2]
assert(#q.itemClassFilters==2 and q.itemClassFilters[1].classID==7 and q.itemClassFilters[2].classID==7)
assert(q.itemClassFilters[1].subClassID==1 and q.itemClassFilters[2].subClassID==2)
event("AUCTION_HOUSE_NEW_RESULTS_RECEIVED",nil)
tick()
assert(#T.active.queue==1 and T.active.queue[1].id==1)
T:Abort("test")
-- Never remain silently waiting if the throttled search API isn't ready.
C_AuctionHouse.IsThrottledMessageSystemReady=function() return false end
assert(T:Start(market,{["Trade Goods"]=true},100000))
clock=clock+16
tick()
assert(not T.active and FF.status:find("busy"))
print("Targeted browse, native quality/category filters, pagination, depth, scope, cancellation and throttle tests passed")
-- Tracked items in selected categories are checked before ordinary
-- candidates, even when their current asking price is above the buy budget.
FF.Ledger={Exposure=function() return {[2]=5} end}
C_AuctionHouse.IsThrottledMessageSystemReady=function() return true end
C_AuctionHouse.GetBrowseResults=function() return {
    {itemKey=keys[1],minPrice=100,totalQuantity=20},
    {itemKey=keys[2],minPrice=300,totalQuantity=5}
} end
C_AuctionHouse.GetCommoditySearchResultInfo=function(id,index)
    return {itemID=id,quantity=10,unitPrice=index==1 and 300 or 400,containsOwnerItem=index==2}
end
assert(T:Start(market,{["Trade Goods"]=true,Consumables=true},100))
event("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
tick()
assert(T.active.queue[1].id==2 and T.active.queue[1].tracked)
tick()
assert(current.itemID==2)
event("COMMODITY_SEARCH_RESULTS_UPDATED",2)
tick()
assert(T.active.book[2].hasOwn and T.active.book[2].levels[300]==10)
T:Finish(true)
assert(market.latest.book[2].hasOwn and market.watch[2].low==300)
assert(#M.Find(market,{maxSpend=100000,minProfit=1},100000)==0)
print("Tracked item priority, over-budget watch checks, own-auction quote retention and buy exclusion passed")
-- Even a single auction can be a vendor opportunity.
FF.Ledger=nil
C_Item.GetItemInfo=function(id)
    if id==1 then return "Ore",nil,nil,nil,nil,nil,nil,20,nil,nil,180 end
end
local targeted={categories={["Trade Goods"]=true,Consumables=true},market=market,budget=150}
local single={{itemKey=keys[1],minPrice=100,totalQuantity=1},{itemKey=keys[2],minPrice=90,totalQuantity=1}}
local candidates=T:BuildQueue(targeted,single)
assert(#candidates==1 and candidates[1].vendor and candidates[1].id==1)
single[1].minPrice=180; targeted.budget=200
assert(#T:BuildQueue(targeted,single)==0)
print("Single-unit targeted vendor screening passed")
