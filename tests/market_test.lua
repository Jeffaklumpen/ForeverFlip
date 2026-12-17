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
local settings = { feePct=5, minProfit=0, minROI=20, maxSpend=100000, maxUnits=100 }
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
local limited = { feePct=5, minProfit=0, minROI=20, maxSpend=100000, maxUnits=5 }
equal(#M.Find(market, limited, 100000), 0)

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
result = M.Find(m, settings, 100000)[1]
equal(result.sell, 100)
equal(result.samples, 3)
equal(result.net, 450)
-- Long offline gaps are not included in activity.
M.Record(m, book(50, 5, 201, 60), 113500)
equal(m.history[1][#m.history[1]].seconds, nil)
equal(M.Removed(book(10, 5, 20, 10)[1], book(10, 3, 20, 15)[1]), 2)
equal(M.Median({ 20, 10, 30, 40 }), 25)
print("ForeverFlip market tests passed")
