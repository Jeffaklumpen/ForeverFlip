-- Pure market model. All prices are integer copper per item, rounded up on input.
local _, FF = ...
local M = {}
FF.Market = M

M.MAX_HISTORY = 64
M.MAX_AGE = 7 * 86400
M.MIN_INTERVAL = 5 * 60
M.MAX_INTERVAL = 2 * 3600
M.AH_FEE_PCT = 5 -- Standard faction AH (Horde/Alliance), not neutral Blackwater.

function M.HasName(name, id)
    return type(name) == "string" and name:match("%S") ~= nil
        and name ~= ("Item " .. id) and name ~= ("Item #" .. id)
end

function M.DisplayName(name, id)
    return M.HasName(name, id) and name or ("Item #" .. id)
end

-- Accept 2g, 50s, 1g 25s, 1g25s, 0.5g and copper. Bare numbers
-- use the supplied default unit (s for minimum profit, g for budget).
function M.ParseMoney(input, defaultUnit)
    if type(input) ~= "string" then return nil end
    local cleaned = input:lower():gsub(",", "."):gsub("%s+", "")
    local units = { g = 10000, s = 100, c = 1 }
    local total = 0
    if cleaned:match("^%d*%.?%d+$") then
        local n = tonumber(cleaned)
        if not n or not units[defaultUnit] then return nil end
        total = n * units[defaultUnit]
    else
        local pos, seen = 1, {}
        while pos <= #cleaned do
            local first, last, value, unit = cleaned:find("(%d*%.?%d+)([gsc])", pos)
            if first ~= pos or seen[unit] then return nil end
            local n = tonumber(value)
            if not n then return nil end
            total = total + n * units[unit]
            seen[unit], pos = true, last + 1
        end
        if pos == 1 then return nil end
    end
    if total < 0 or total > 10000000000 or total ~= total then return nil end
    return math.floor(total + 0.5)
end

function M.MoneyInput(copper)
    copper = math.max(0, math.floor(copper or 0))
    local parts = {}
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 then parts[#parts + 1] = c .. "c" end
    if #parts == 0 then return "0s" end
    return table.concat(parts, " ")
end

M.RULESETS = { "Normal", "PvP", "RP" }
local regions = { [1]="US", [2]="KR", [3]="EU", [4]="TW", [5]="CN",
    [41]="US", [42]="KR", [43]="EU", [44]="TW", [45]="CN",
    [81]="US", [82]="KR", [83]="EU", [84]="TW", [85]="CN" }

function M.IsRuleset(ruleset)
    return ruleset == "Normal" or ruleset == "PvP" or ruleset == "RP"
end

-- Forever deliberately hides realm names. Never try to reconstruct them.
-- The player selects a ruleset once per character; faction and region come
-- from public client APIs. Unknown region histories remain character-local.
function M.MarketIdentity(region, ruleset, faction)
    if not M.IsRuleset(ruleset) then
        return nil, "Choose Normal, PvP or RP before scanning."
    end
    if faction ~= "Alliance" and faction ~= "Horde" then
        return nil, "Faction unavailable. Log in to a Horde or Alliance character."
    end
    region = tonumber(region) or 0
    local hasRegion = region > 0
    local regionLabel = hasRegion and (regions[region] or ("Region " .. region)) or "Unknown region"
    local key = "Forever:" .. region .. ":" .. ruleset .. ":" .. faction
    return key, regionLabel .. " / " .. ruleset .. " / " .. faction, hasRegion
end

function M.Add(book, id, name, count, buyout, icon)
    if type(id) ~= "number" or type(count) ~= "number" or count < 1
        or type(buyout) ~= "number" or buyout <= 0 then return end
    local price = math.ceil(buyout / count)
    local item = book[id]
    if not item then
        item = { name = M.DisplayName(name, id), icon = icon, levels = {} }
        book[id] = item
    elseif not M.HasName(item.name, id) and M.HasName(name, id) then
        item.name = name
    end
    if not item.icon and icon then item.icon = icon end
    item.levels[price] = (item.levels[price] or 0) + count
end

function M.Prices(item)
    local prices = {}
    if item then
        for price, qty in pairs(item.levels) do
            if qty > 0 then prices[#prices + 1] = price end
        end
    end
    table.sort(prices)
    return prices
end

function M.Total(item)
    local n = 0
    if item then
        for _, qty in pairs(item.levels) do n = n + qty end
    end
    return n
end

function M.Median(values)
    local n = #values
    if n == 0 then return nil end
    table.sort(values)
    if n % 2 == 1 then return values[(n + 1) / 2] end
    return math.floor((values[n / 2] + values[n / 2 + 1]) / 2)
end

-- Activity is visible units removed from price levels, NOT verified sales.
-- Cancellations, expired auctions, relisting and unseen transactions all affect it.
function M.Removed(old, new)
    local n = 0
    if old then
        for price, qty in pairs(old.levels) do
            n = n + math.max(0, qty - ((new and new.levels[price]) or 0))
        end
    end
    return n
end

function M.NewMarket()
    return { history = {}, latest = nil, scans = 0 }
end

function M.Record(market, book, now)
    local old = market.latest
    if old and now <= old.at then return false end
    local dt = old and (now - old.at) or 0
    local validInterval = dt >= M.MIN_INTERVAL and dt <= M.MAX_INTERVAL
    local ids = {}
    for id in pairs(book) do ids[id] = true end
    if old then for id in pairs(old.book) do ids[id] = true end end
    for id in pairs(ids) do
        local current = book[id]
        local previous = old and old.book[id]
        local history = market.history[id] or {}
        market.history[id] = history
        local low = M.Prices(current)[1]
        local row = { at = now, low = low }
        if validInterval and previous then
            row.removed = M.Removed(previous, current)
            row.seconds = dt
        end
        history[#history + 1] = row
    end
    for id, history in pairs(market.history) do
        while #history > M.MAX_HISTORY or (#history > 0 and history[1].at < now - M.MAX_AGE) do
            table.remove(history, 1)
        end
        if #history == 0 then market.history[id] = nil end
    end
    market.latest = { at = now, book = book }
    market.scans = (market.scans or 0) + 1
    return true
end

function M.Reference(history, now)
    local values = {}
    for _, row in ipairs(history or {}) do
        -- Exclude current snapshot from the historical reference.
        if row.low and row.at < now and row.at >= now - M.MAX_AGE then
            values[#values + 1] = row.low
        end
    end
    return M.Median(values), #values
end

function M.Activity(history, now)
    local n, secs, samples = 0, 0, 0
    -- Use observed, recent intervals only; never count idle/offline time.
    for _, row in ipairs(history or {}) do
        if row.seconds and row.at >= now - 86400 then
            n = n + row.removed
            secs = secs + row.seconds
            samples = samples + 1
        end
    end
    if samples < 2 or secs < 1800 then return nil, nil, samples, secs end
    return n * 3600 / secs, n * 86400 / secs, samples, secs
end

-- Buy the entire cheapest tier; never pretend a single stack removes a bigger wall.
-- Reference price is capped at the next visible price less 1 copper, and by
-- historical median of previous cheapest prices when 3+ samples exist.
-- Before then, reject unusually large gaps (> 2x estimated sale price relative
-- to buy price) and thin comparison tiers instead of presenting outliers as bargains.
function M.Find(market, settings, money)
    if not market or not market.latest then return {} end
    local latest = market.latest
    local results = {}
    local fee = M.AH_FEE_PCT
    local cap = math.min(settings.maxSpend or 100000, money or math.huge)
    for id, item in pairs(latest.book) do
        local prices = M.Prices(item)
        if #prices >= 2 then
            local low, nextPrice = prices[1], prices[2]
            local qty = item.levels[low]
            local cost = qty * low
            local history = market.history[id]
            local ref, samples = M.Reference(history, latest.at)
            local target = nextPrice - 1
            local historyBased = ref and samples >= 3
            if historyBased then target = math.min(target, ref) end
            local support = item.levels[nextPrice] or 0
            local plausible = historyBased or
                (target <= low * 2 and support >= math.max(2, math.ceil(qty * 0.25)))
            -- Round the fee upwards per item, conservatively.
            local netUnit = target - math.ceil(target * fee / 100) - low
            local net = netUnit * qty
            local roi = 100 * net / cost
            if plausible and cost <= cap
                and net > 0 and net >= (settings.minProfit or 1000)
                and roi >= (settings.minROI or 20) then
                local hourly, daily, intervals, seconds = M.Activity(history, latest.at)
                results[#results + 1] = {
                    id = id, name = M.DisplayName(item.name, id), icon = item.icon, units = qty, buy = low,
                    nextPrice = nextPrice, sell = target, cost = cost, net = net,
                    roi = roi, ref = ref, samples = samples, historyBased = not not historyBased,
                    support = support,
                    supply = M.Total(item), hourly = hourly, daily = daily,
                    intervals = intervals, seconds = seconds,
                }
            end
        end
    end
    table.sort(results, function(a, b)
        if a.net == b.net then
            if a.roi == b.roi then return a.id < b.id end
            return a.roi > b.roi
        end
        return a.net > b.net
    end)
    return results
end
