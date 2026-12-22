-- Run from repository root: lua5.1 tests/market_test.lua
local FF = {}
assert(loadfile("ForeverFlip/Market.lua"))("ForeverFlip", FF)
local M = FF.Market
local function equal(actual, expected)
    assert(actual == expected, tostring(actual) .. " ~= " .. tostring(expected))
end
-- Realm names are intentionally not needed. Explicit rulesets separate data.
local key, label, hasRegion = M.MarketIdentity(3, "Normal", "Horde")
equal(key, "Forever:3:Normal:Horde")
equal(label, "EU / Normal / Horde")
equal(hasRegion, true)
assert(M.MarketIdentity(3, "PvP", "Horde") ~= key)
assert(M.MarketIdentity(3, "Normal", "Alliance") ~= key)
assert(M.MarketIdentity(1, "Normal", "Horde") ~= key)
equal(M.MarketIdentity(3, nil, "Horde"), nil)
equal(M.MarketIdentity(3, "Normal", nil), nil)
local unknownKey, unknownLabel, known = M.MarketIdentity(nil, "Normal", "Horde")
equal(unknownKey, "Forever:0:Normal:Horde")
equal(unknownLabel, "Unknown region / Normal / Horde")
equal(known, false)
local function book(low, qty, nextPrice, nextQty)
    local b = {}
    M.Add(b, 1, "Test Ore", qty, low * qty)
    if nextPrice then M.Add(b, 1, "Test Ore", nextQty, nextPrice * nextQty) end
    return b
end
local settings = { minProfit=0, minROI=20, maxSpend=100000 }
equal(M.ParseMoney("1g 25s", "s"), 12500)
equal(M.ParseMoney("1g25s", "g"), 12500)
equal(M.ParseMoney("50s", "g"), 5000)
equal(M.ParseMoney("2g", "s"), 20000)
equal(M.ParseMoney("1,5g", "s"), 15000)
equal(M.ParseMoney("20", "s"), 2000)
equal(M.ParseMoney("20", "g"), 200000)
equal(M.ParseMoney("1g 2g", "s"), nil)
equal(M.ParseMoney("abc", "s"), nil)
equal(M.ParseMoney("", "s"), nil)
equal(M.MoneyInput(12500), "1g 25s")
equal(M.MoneyInput(0), "0s")
local unnamed = {}
M.Add(unnamed, 123, "", 2, 200, 456)
equal(unnamed[123].name, "Item #123")
equal(unnamed[123].icon, 456)
M.Add(unnamed, 123, "Copper Ore", 1, 100)
equal(unnamed[123].name, "Copper Ore")
local market = M.NewMarket()
local a = book(100, 10, 201, 60)
M.Add(a, 2, "Fractional unit price", 3, 10)
equal(a[2].levels[4], 3)
assert(M.Record(market, a, 100000))
local result = M.Find(market, settings, 100000)[1]
equal(result.id, 1)
equal(result.units, 10)
equal(result.cost, 1000)
equal(result.sell, 200)
equal(result.net, 900)
equal(result.roi, 90)
equal(result.samples, 0)
equal(result.hourly, nil)
equal(#M.Find(market, settings, 999), 0)
equal(M.Record(market, a, 100000), false)
local limited = { minProfit=0, minROI=20, maxSpend=999 }
equal(#M.Find(market, limited, 100000), 0)
local enough = { minProfit=0, minROI=20, maxSpend=1000, maxUnits=1, feePct=0 }
equal(#M.Find(market, enough, 100000), 1)
equal(M.Find(market, enough, 100000)[1].net, 900) -- ignore old unit/fee settings
local big = M.NewMarket()
M.Record(big, book(100, 150, 201, 60), 100000)
equal(M.Find(big, settings, 100000)[1].units, 150)
local outlier = M.NewMarket()
M.Record(outlier, book(100, 10, 240000, 10), 100000)
equal(#M.Find(outlier, settings, 100000), 0)
local thin = M.NewMarket()
M.Record(thin, book(100, 10, 151, 1), 100000)
equal(#M.Find(thin, settings, 100000), 0)

-- A cheap tier that shrinks by five units over two 15-minute intervals.
local m = M.NewMarket()
M.Record(m, book(100, 15, 201, 60), 100000)
M.Record(m, book(100, 12, 201, 60), 100900)
M.Record(m, book(100, 10, 201, 60), 101800)
local hourly, daily, samples, seconds = M.Activity(m.history[1], 101800)
equal(hourly, 10)
equal(daily, 240)
equal(samples, 2)
equal(seconds, 1800)
-- Once previous observations are sufficient the reference caps the target.
M.Record(m, book(50, 10, 201, 60), 102700)
equal(#M.Find(m,settings,100000),0) -- three closely spaced scans cannot validate a large gap
M.Record(m,book(50,10,201,60),107201)
M.Record(m,book(50,10,201,60),108101)
result = M.Find(m, settings, 100000)[1]
equal(result.sell, 100)
equal(result.samples, 5)
equal(result.net, 450)
-- Long offline gaps are not included in activity.
M.Record(m, book(50, 5, 201, 60), 123500)
equal(m.history[1][#m.history[1]].seconds, nil)
equal(M.Removed(book(10, 5, 20, 10)[1], book(10, 3, 20, 15)[1]), 2)
equal(M.Median({ 20, 10, 30, 40 }), 25)
print("ForeverFlip market tests passed")
-- Expanded categories, backward-compatible trade-goods snapshots, and gear safety.
equal(M.CategoryForClass(0), "Consumables")
equal(M.CategoryForClass(1), "Containers")
equal(M.CategoryForClass(2), "Weapons")
equal(M.CategoryForClass(4), "Armor")
equal(M.CategoryForClass(6), "Ammo")
equal(M.CategoryForClass(7), "Trade Goods")
equal(M.CategoryForClass(9), "Recipes")
equal(M.CategoryForClass(12), "Quest Items")
equal(M.CategoryForClass(15), "Miscellaneous")
equal(M.CategoryForClass(18), nil)
equal(M.Category({}), "Trade Goods")
equal(M.EquipmentLinkState("|Hitem:123:::::::100:60:::::::::|h[Plain weapon]|h", 123), "plain")
equal(M.EquipmentLinkState("|Hitem:123::::::776:100:60:::::::::|h[Random suffix]|h", 123), "variant")
equal(M.EquipmentLinkState("item:123:1::::::100:60", 123), "variant")
equal(M.EquipmentLinkState("item:123", 123), "unknown")
equal(M.EquipmentLinkState(nil, 123), "unknown")
local all = book(100, 10, 201, 60)
M.Add(all, 3, "Potion", 5, 500, 101, "Consumables", 1)
M.Add(all, 3, "Potion", 20, 4000, 101, "Consumables", 1)
M.Add(all, 4, "Plain Sword", 2, 200, 102, "Weapons", 2)
M.Add(all, 4, "Plain Sword", 5, 1000, 102, "Weapons", 2)
local expanded = M.NewMarket()
M.Record(expanded, all, 100000, "all")
equal(expanded.latest.scope, "all")
equal(#M.Find(expanded, settings, 100000), 3)
local catSettings = { category="Consumables", minProfit=0, minROI=20, maxSpend=100000 }
local only = M.Find(expanded, catSettings, 100000)
equal(#only, 1)
equal(only[1].category, "Consumables")
equal(only[1].id, 3)
local sorted = M.Find(expanded, settings, 100000)
M.Sort(sorted, "cost", true)
equal(sorted[1].id, 4)
M.Sort(sorted, "net", false)
equal(sorted[1].id, 1)
M.Sort(sorted, "name", true)
equal(sorted[1].id, 4)
local mixed = {{id=1, net=100, daily=nil},{id=2, net=10, daily=10},{id=3, net=5, daily=0}}
M.Sort(mixed, "daily", true)
equal(mixed[1].id, 3); equal(mixed[3].id, 1)
M.Sort(mixed, "daily", false)
equal(mixed[1].id, 2); equal(mixed[3].id, 1)
M.Record(expanded, all, 100900, "all")
equal(expanded.history[4][2].seconds, nil) -- equipment activity is intentionally not measured
print("Category, equipment, and sorting tests passed")

-- Multiple selections produce the actual server class filter list.
local selection=M.NormalizeCategories({["Trade Goods"]=true,Consumables=true,Recipes=false})
equal(M.CategoryCount(selection),2)
local classes=M.ClassFilters(selection)
local classSet={}
for _,v in ipairs(classes) do classSet[v.classID]=true end
assert(classSet[0] and classSet[7] and not classSet[4] and not classSet[9])
assert(M.Selected({categories=selection},"Consumables"))
assert(not M.Selected({categories=selection},"Weapons"))
local partial=M.NewMarket()
local old={}
M.Add(old,1,"Copper",5,500)
M.Add(old,2,"Ore",5,500)
M.Record(partial,old,10000,"all")
local current={}
M.Add(current,1,"Copper",3,300)
M.Record(partial,current,11000,"targeted")
equal(#partial.history[2],1) -- unchecked is not vanished
equal(partial.history[1][2].removed,2)
print("Multi-category scope and missing item tests passed")

local function possible(untilAt,remaining,high,scope)
    local market=M.NewMarket()
    local first,second={},{}
    M.Add(first,1,"Ore",6,600,1,"Trade Goods")
    M.Add(first,1,"Ore",10,2000,1,"Trade Goods")
    first[1].lowPrice,first[1].lowUntil=100,untilAt
    if remaining>0 then M.Add(second,1,"Ore",remaining,remaining*100,1,"Trade Goods") end
    if high>0 then M.Add(second,1,"Ore",high,high*200,1,"Trade Goods") end
    M.Record(market,first,10000,"all")
    M.Record(market,second,11000,scope or "all")
    return market.latest.possibleTotal
end
equal(possible(13000,0,10),6)
equal(possible(13000,0,12),4)
equal(possible(13000,0,16),0)
equal(possible(13000,1,10),0)
equal(possible(11000,0,10),0)
equal(possible(nil,0,10),0)
equal(possible(13000,0,10,"targeted"),0)
print("Possible low-tier sales exclude expiry, relisting and incomplete scans")

-- Exercise the full scan event path with an expiring tier, a missing time
-- API, and two listings sharing a price with different durations.
do
    local now,frame,rows=500000,nil,{}
    function time() return now end
    function GetTime() return now end
    function UnitFactionGroup() return "Horde" end
    function UnitName() return "Player" end
    function GetCurrentRegion() return 3 end
    function CreateFrame()
        frame={RegisterEvent=function() end,SetScript=function(self,k,v) self[k]=v end}
        return frame
    end
    SlashCmdList={}
    local function noop() end
    local app={Market=M,UI={SetStatus=noop,Refresh=noop,UpdateScanButton=noop,results={}}}
    ForeverFlipCharacterDB={ruleset="Normal"}
    C_Item={GetItemInfoInstant=function() return 1,nil,nil,nil,1,7 end}
    C_AuctionHouse={
        ReplicateItems=noop,GetNumReplicateItems=function() return #rows end,
        GetReplicateItemInfo=function(i)
            local r=rows[i+1]
            return "Ore",nil,r[3] or 1,1,nil,nil,nil,nil,nil,r[1]*(r[3] or 1),nil,nil,nil,r[4],r[5],0,42,r[6]
        end,
        GetReplicateItemTimeLeft=function(i) return rows[i+1][2] end,
        GetTimeLeftBandInfo=function(b) return ({1800,7200,43200})[b] end
    }
    assert(loadfile("ForeverFlip/Scanner.lua"))("ForeverFlip",app)
    frame:OnEvent("ADDON_LOADED","ForeverFlip")
    frame:OnEvent("AUCTION_HOUSE_SHOW")
    local function scan(input)
        rows=input;now=now+901
        app:StartScan("full")
        frame:OnEvent("REPLICATE_ITEM_LIST_UPDATE")
        now=now+1;frame:OnUpdate()
        assert(not app:IsScanning() and app.market.latest.at==now)
        return app.market.latest.possibleTotal
    end
    equal(scan({{100,3},{100,1},{200,2}}),0)
    equal(scan({{200,3},{300,2}}),0)
    equal(scan({{300,2}}),1)
    scan({{100,3,100,"Seller"},{200,2}})
    local first=now-1
    scan({{100,3,73,"Seller"},{200,2}})
    equal(M.ScanSales(app.market,42,now),27)
    scan({{100,3,70,"Seller"},{200,2}})
    equal(M.ScanSales(app.market,42,now),30)
    equal(M.ScanSales(app.market,42,first+3600),30)
    equal(M.ScanSales(app.market,42,first+3601),3)
    equal(M.ScanSales(app.market,42,first+4600),0)
    scan({{100,3,65,"Other"}})
    scan({{100,4,50,"Other"}})
    scan({{100,4,30,"Other"},{100,4,10,"Other"}})
    scan({{100,4,20,"Other"}})
    scan({{100,4,19,"Other"},{300,4,10,"Third"}})
    scan({{100,4,18,"Player","Player-Realm"}})
    scan({{100,4,16,"Player","Player-Realm"}})
    scan({{100,4,16,"Unknown"}})
    scan({{100,4,15,"Unknown"}})
    scan({{100,4,15}})
    scan({{100,4,14}})
    scan({{100,4,13,"Seller"}})
    scan({{100,4,12,"Seller",nil,false}})
    scan({{100,4,11,"Seller"}})
    scan({{200,4,10,"Seller"}})
    equal(M.ScanSales(app.market,42,now),0)
    assert(not app.market.scanFills[42])
    scan({{200,4,10,"Seller"}})
    equal(M.ScanSales(app.market,42,now),0)
    C_AuctionHouse.GetReplicateItemTimeLeft=nil
    scan({{200,4,9,"Seller"}})
    equal(M.ScanSales(app.market,42,now),0)
    equal(scan({{100,3},{200,3}}),0)
    equal(scan({{200,3}}),0)
end
