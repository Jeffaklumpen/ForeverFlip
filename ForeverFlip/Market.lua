-- Pure market model. All prices are integer copper per item, rounded up on input.
local _, FF = ...
local M = {}
FF.Market = M

M.MAX_HISTORY = 64
M.MAX_AGE = 7 * 86400
M.MIN_INTERVAL = 5 * 60
M.MAX_INTERVAL = 2 * 3600
M.AH_FEE_PCT = 5 -- Standard faction AH (Horde/Alliance), not neutral Blackwater.

-- Match the categories in Forever's Buy pane. Related class IDs are grouped
-- deliberately (e.g. quivers with containers and reagents with trade goods).
M.CATEGORIES = { "All items", "Trade Goods", "Consumables", "Weapons", "Armor",
    "Containers", "Ammo", "Recipes", "Quest Items", "Miscellaneous" }
local classCategories = {
    [0]="Consumables", [1]="Containers", [2]="Weapons", [3]="Trade Goods",
    [4]="Armor", [5]="Trade Goods", [6]="Ammo", [7]="Trade Goods",
    [8]="Trade Goods", [9]="Recipes", [11]="Containers", [12]="Quest Items",
    [13]="Miscellaneous", [14]="Miscellaneous", [15]="Miscellaneous",
    [16]="Miscellaneous",
}

function M.CategoryForClass(classID)
    return classCategories[classID]
end

function M.Category(item)
    -- Old snapshots only contained trade goods, so preserve their history.
    return item and item.category or "Trade Goods"
end

function M.IsCategory(category)
    for _, value in ipairs(M.CATEGORIES) do
        if value == category then return true end
    end
    return false
end

-- A selection set is shared by the category scan and the results filter.
function M.NormalizeCategories(selected, legacy)
    local result = {}
    if type(selected) == "table" then
        for _, name in ipairs(M.CATEGORIES) do
            if name ~= "All items" and selected[name] then result[name] = true end
        end
    elseif M.IsCategory(legacy) and legacy ~= "All items" then
        result[legacy] = true
    else
        -- Start with the two most common stackable categories. The player
        -- can select every category explicitly for a wider scan.
        result["Trade Goods"], result.Consumables = true, true
    end
    return result
end

function M.CategoryCount(selection)
    local n = 0
    for _, name in ipairs(M.CATEGORIES) do
        if name ~= "All items" and selection and selection[name] then n = n + 1 end
    end
    return n
end

function M.ClassFilters(selection)
    local filters = {}
    for classID, name in pairs(classCategories) do
        if selection and selection[name] then filters[#filters + 1] = { classID = classID } end
    end
    table.sort(filters, function(a,b) return a.classID < b.classID end)
    return filters
end

function M.Selected(settings, category)
    if type(settings.categories) == "table" then return not not settings.categories[category] end
    return not settings.category or settings.category == "All items" or settings.category == category
end

function M.IsEquipment(category)
    return category == "Weapons" or category == "Armor"
end

-- Only aggregate gear with an available, unmodified item link. A random
-- suffix, enchant, socket or unfamiliar non-zero modifier could materially
-- change value. Never merge those items into the plain item-ID price book.
function M.EquipmentLinkState(link, id)
    if type(link) ~= "string" then return "unknown" end
    local payload = link:match("|Hitem:([^|]+)|h") or link:match("^item:(.+)$")
    if not payload then return "unknown" end
    local fields = {}
    for field in (payload .. ":"):gmatch("(.-):") do fields[#fields + 1] = field end
    if tonumber(fields[1]) ~= id or #fields < 7 then return "unknown" end
    for i = 2, #fields do
        -- Unique instance ID and link level/spec are not price modifiers.
        if i ~= 8 and i ~= 9 and i ~= 10
            and fields[i] ~= "" and tonumber(fields[i]) ~= 0 then return "variant" end
    end
    -- A bare item ID doesn't confirm that the modifiers were supplied.
    return "plain"
end

function M.IsPlainEquipmentLink(link, id)
    return M.EquipmentLinkState(link, id) == "plain"
end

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

-- Item search results can group identical non-stackable auctions. The displayed
-- buyout belongs to ONE auction, not the available quantity. Replicate rows,
-- by contrast, use actual stack totals. Unknown stack grouping fails closed.
function M.DetailPrice(row, id, commodity)
    local qty = row.quantity
    local price = commodity and row.unitPrice or row.buyoutAmount
    if type(qty) ~= "number" or qty < 1 or qty % 1 ~= 0
        or type(price) ~= "number" or price <= 0 or price % 1 ~= 0 then return end
    if commodity then return qty, price * qty end
    if qty == 1 then return 1, price, 1, price end
    local maxStack
    if C_Item and C_Item.GetItemMaxStackSizeByID then
        local ok, n = pcall(C_Item.GetItemMaxStackSizeByID, id)
        if ok then maxStack = n end
    end
    if not maxStack or maxStack < 1 then
        local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
        if getInfo then
            local ok, _, _, _, _, _, _, _, n = pcall(getInfo, id)
            if ok then maxStack = n end
        end
    end
    if maxStack == 1 then return qty, price * qty, 1, price end
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    -- Grouped vs stack total is not established for stackable noncommodities.
    return nil
end

function M.Add(book, id, name, count, buyout, icon, category, quality)
    if type(id) ~= "number" or type(count) ~= "number" or count < 1
        or type(buyout) ~= "number" or buyout <= 0 then return end
    local price = math.ceil(buyout / count)
    local item = book[id]
    if not item then
        item = { name = M.DisplayName(name, id), icon = icon,
            category = category or "Trade Goods", quality = quality, levels = {} }
        book[id] = item
    elseif not M.HasName(item.name, id) and M.HasName(name, id) then
        item.name = name
    end
    if not item.icon and icon then item.icon = icon end
    if item.quality == nil and quality ~= nil then item.quality = quality end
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

-- Keep a compact, market-specific quote for tracked positions so a
-- subsequent targeted scan of other items does not erase the last check.
-- Missing items in a partial scan are NOT proof of a price change.
local function quote(item,at)
    if not item then return nil end
    local low=M.Prices(item)[1]
    if not low then return nil end
    return {low=low,at=item.observedAt or at,category=M.Category(item),levels=item.levels}
end
function M.UpdateWatch(market,book,now,scope)
    if not FF.Ledger then return end
    local exposure=FF.Ledger:Exposure()
    local previous=market.watch or {}
    local watch={}
    for id,n in pairs(exposure) do
        if n>0 then
            local q=quote(book[id],now)
            if not q and scope=="targeted" then
                q=previous[id] or (market.latest and quote(market.latest.book[id],market.latest.at))
            end
            if q and now-q.at<=86400 then watch[id]=q end
        end
    end
    market.watch=watch
end

-- Compare our recorded listing with the lowest asking price in a recent
-- scan, never treat a stale/other-market or absent quote as live competition.
function M.Watch(market,g,now,key)
    if not g.owned or g.owned.qty<=0 then return {label="Not listed"} end
    local own=g.owned
    if not own.known or not own.min or own.noPrice or own.marketKey~=key or not key then
        return {label="Refresh listings"}
    end
    if not own.at or now-own.at>1800 or own.at>now+60 then return {label="Refresh listings"} end
    local latest=market and market.latest
    local q=latest and quote(latest.book[g.itemID],latest.at)
    if not q and market and market.watch then q=market.watch[g.itemID] end
    if not q then return {label="Not scanned"} end
    if M.IsEquipment(q.category) then return {label="Gear variants"} end
    local age=now-q.at
    local w={low=q.low,at=q.at,age=math.max(0,age),label="Scan out of date"}
    if age< -60 or age>1800 then return w end
    -- A pre-purchase scan may still contain the bargain we bought. Require
    -- an observation after this listing appeared, with our price visible.
    if not own.changedAt or own.changedAt==0 or q.at<=own.changedAt or (q.low<own.min and
        (not q.levels or (q.levels[own.min] or 0)<(own.minQty or 1))) then
        return {label="Rescan item",needsScan=true}
    end
    if q.low<own.min and own.ownLevels then
        -- A cheaper, untracked listing owned by this character alone
        -- is not evidence that a competitor has undercut the selected one.
        for _,price in ipairs(M.Prices(q)) do
            w.low=price
            if price>=own.min or q.levels[price]>(own.ownLevels[price] or 0) then break end
        end
    end
    w.fresh=true
    if w.low<own.min then
        w.label="Undercut"; w.warning=true
        -- Only estimate a complete relist when all remaining stock and
        -- its purchase cost are recorded. No cancellation is performed.
        if g.remaining>0 and own.qty==g.remaining and g.missing==0 and w.low>1 then
            w.relist=math.floor(w.low)-1
            if FF.Demand and FF.Demand.PriceCeiling then
                local ceiling=FF.Demand:PriceCeiling(g.itemID,q.category,key,now)
                if ceiling then w.relist=math.min(w.relist,ceiling) end
            end
            if w.relist>0 then
                w.cancelDeposit=own.cancelDeposit
                w.beforeDeposit=(w.relist-math.ceil(w.relist*M.AH_FEE_PCT/100))*g.remaining-g.remainingCost
                if w.cancelDeposit then w.profit=w.beforeDeposit-w.cancelDeposit end
            end
        end
    elseif w.low==own.min and own.max==own.min then w.label="At market price"
    elseif w.low<=own.max and own.max>own.min then w.label="Mixed prices"
    else w.label="Below scan price" end
    return w
end

-- Count only disappearing units at the cheapest price that also
-- reduced total supply. A cancellation can produce the same pattern.
function M.PossibleSold(previous,current,now)
    if not previous or not previous.lowPrice or previous.hasOwn or M.IsEquipment(M.Category(previous))
        or (previous.lowUntil or 0)<=now+60 then return 0 end
    for price,n in pairs(current and current.levels or {}) do
        if n>0 and price<=previous.lowPrice then return 0 end
    end
    return math.max(0,math.min(M.Total(previous)-M.Total(current),previous.levels[previous.lowPrice] or 0))
end

-- Replicate has no durable ID. Require a partial fill at an unchanged
-- best price, without a newer time band, and corroborating supply loss.
local function partialFills(old,new,now)
    if not new or old.hasOwn or new.hasOwn or not old.lowStacks or not new.lowStacks
        or old.lowPrice~=new.lowPrice or not old.observedAt or not new.observedAt then return 0 end
    local low=old.lowPrice
    local drop=old.levels[low]-new.levels[low]
    if drop<=0 then return 0 end
    local units=0
    for seller,before in pairs(old.lowStacks) do
        local after=new.lowStacks[seller]
        if before and after and before.qty>after.qty and after.qty>0
            and after.minimum<=before.minimum and old.observedAt+before.minimum>now+60 then
            units=units+before.qty-after.qty
        end
    end
    return math.max(0,math.min(units,drop,M.Total(old)-M.Total(new)))
end

-- Keep only positive intervals, independent of the capped price history.
-- If an interval straddles the cutoff, its sales may predate the window.
function M.ScanSales(market,id,now)
    local day,hour=0,0
    local fills=market and market.scanFills
    for _,event in ipairs(fills and fills[id] or {}) do
        if event.finish<=now and event.start>=now-86400 then
            day=day+event.qty
            if event.start>=now-3600 then hour=hour+event.qty end
        end
    end
    return day,hour
end

function M.Record(market, book, now, scope)
    local possibleSales,possibleTotal={},0
    local old = market.latest
    if old and now <= old.at then return false end
    local fills=market.scanFills or {}
    market.scanFills=fills
    for id,events in pairs(fills) do
        while events[1] and events[1].start<now-86400 do table.remove(events,1) end
        if #events==0 then fills[id]=nil end
    end
    local dt = old and (now - old.at) or 0
    local ids = {}
    for id in pairs(book) do ids[id] = true end
    -- A targeted scan checks only some item keys. Missing items are unknown,
    -- not removed auctions. Never infer disappearance from a partial scope.
    if old and scope ~= "targeted" then
        for id, item in pairs(old.book) do
            if scope == "all" or M.Category(item) == "Trade Goods" then ids[id] = true end
        end
    end
    for id in pairs(ids) do
        local current = book[id]
        local previous = old and old.book[id]
        local history = market.history[id] or {}
        market.history[id] = history
        local low = M.Prices(current)[1]
        local row = { at = now, low = low }
        -- Gear with unavailable links can disappear from the observed book
        -- without selling. Do not extrapolate gear activity from that data.
        local actualDt = previous and ((current and current.observedAt or now) - (previous.observedAt or old.at)) or dt
        if previous and actualDt >= M.MIN_INTERVAL and actualDt <= M.MAX_INTERVAL
            and not M.IsEquipment(M.Category(previous)) and (current or scope ~= "targeted") then
            row.removed = M.Removed(previous, current)
            row.seconds = actualDt
            -- A whole low tier vanished before its earliest plausible expiry.
            -- Require a net supply drop and no new cheaper tier. Never book
            -- this as personal income or add it to the external daily volume.
            if scope=="all" and old.scope=="all" then
                local units=partialFills(previous,current,now)
                if units>0 then
                    local events=fills[id] or {}
                    fills[id]=events
                    events[#events+1]={start=previous.observedAt,finish=now,qty=units}
                end
                local n=M.PossibleSold(previous,current,now)
                if n>0 then
                    row.possibleSold=n
                    possibleSales[id]=n
                    possibleTotal=possibleTotal+n
                end
            end
        end
        history[#history + 1] = row
    end
    for id, history in pairs(market.history) do
        while #history > M.MAX_HISTORY or (#history > 0 and history[1].at < now - M.MAX_AGE) do
            table.remove(history, 1)
        end
        if #history == 0 then market.history[id] = nil end
    end
    M.UpdateWatch(market,book,now,scope)
    market.latest = { at = now, book = book, scope = scope or "trade", possibleSales=possibleSales, possibleTotal=possibleTotal }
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

-- Local asks are supporting evidence, not completed sales. Require a
-- sufficiently separated observation window before treating stable prices
-- as strong evidence; compare at most the last three days.
function M.PriceEvidence(history,now)
    local n,first,last,low,high=0,nil,nil,nil,nil
    for _,r in ipairs(history or {}) do
        if type(r.low)=="number" and r.low>0 and r.at<now and r.at>=now-3*86400 then
            n=n+1; first=math.min(first or r.at,r.at); last=math.max(last or r.at,r.at)
            low=math.min(low or r.low,r.low); high=math.max(high or r.low,r.low)
        end
    end
    return {count=n,span=first and (last-first) or 0,spread=low and high/low-1 or nil}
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

-- GetItemInfo's eleventh return is the merchant payout per unit.
-- Unknown or unsellable items never produce a vendor quote.
M.vendorPending={}
function M.VendorPrice(id,noRequest)
    local getter=(C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not getter then return end
    local ok,name,_,_,_,_,_,_,stack,_,_,price=pcall(getter,id)
    if not ok then return end
    if not name then
        if not noRequest and not M.vendorPending[id] and C_Item and C_Item.RequestLoadItemDataByID then
            M.vendorPending[id]=true
            if not pcall(C_Item.RequestLoadItemDataByID,id) then M.vendorPending[id]=nil end
        end
        return
    end
    M.vendorPending[id]=nil
    if type(price)=="number" and price>0 and price%1==0 then return price,stack end
    if price==0 then return nil,nil,true end
end

-- Discover only. Keep the last known quote for this snapshot in memory.
-- Purchase checks and sale confirmation always use VendorPrice directly.
local quoteSnapshot,quotes
local function displayQuotes(latest)
    if quoteSnapshot~=latest then
        quoteSnapshot,quotes=latest,{}
    end
    return quotes
end
function M.UpdateVendorQuote(latest,id,loaded,low)
    local cache=displayQuotes(latest)
    local previous=cache[id]
    local price,stack,unsellable=M.VendorPrice(id,loaded)
    -- Most item loads cannot yield a vendor offer. Skip those redraws.
    if price then
        low=low or M.Prices(latest.book[id])[1]
        if not low or price<=low then price,unsellable=nil,true end
    end
    if price then
        if previous and previous.price==price and previous.stack==stack then return false end
        cache[id]={price=price,stack=stack}
        return true
    elseif unsellable and previous then
        cache[id]=nil
        return true
    end
    return false
end

-- Merchant sales need no competing tier. Stop at the last profitable
-- price, even when only part of its supply fits the budget.
function M.VendorOffer(id,item,prices,cap,minimum,at,latest,background)
    if not prices[1] or prices[1]>cap then return end
    local sell,stack
    if latest then
        if not background then M.UpdateVendorQuote(latest,id,false,prices[1]) end
        local quote=displayQuotes(latest)[id]
        if quote then sell,stack=quote.price,quote.stack end
    else
        sell,stack=M.VendorPrice(id)
    end
    if not sell or sell<=prices[1] then return end
    local qty,cost,ceiling=0,0,nil
    for _,unit in ipairs(prices) do
        if unit>=sell then break end
        local n=math.min(item.levels[unit],math.floor((cap-cost)/unit))
        if n<1 then break end
        if stack==1 or M.IsEquipment(M.Category(item)) then n=1 end
        qty,cost,ceiling=qty+n,cost+n*unit,unit
        if stack==1 or M.IsEquipment(M.Category(item)) then break end
    end
    local net=qty*sell-cost
    if qty==0 or net<=0 or net<minimum then return end
    return {id=id,name=M.DisplayName(item.name,id),icon=item.icon,category=M.Category(item),
        quality=item.quality,vendor=true,sell=sell,units=qty,buy=ceiling,low=prices[1],
        cost=cost,net=net,roi=100*net/cost,observedAt=item.observedAt or at}
end

-- Buy the entire cheapest tier; never pretend a single stack removes a bigger wall.
-- Reference price is capped at the next visible price less 1 copper, and by
-- historical median of previous cheapest prices when 3+ samples exist.
-- Before then, reject unusually large gaps (> 2x estimated sale price relative
-- to buy price) and thin comparison tiers instead of presenting outliers as bargains.
local function fits(settings,n)
    return (settings.maxQuantity or 0)==0 or n<=settings.maxQuantity
end

function M.LiveResult(entry,settings,money,plan,checked)
    local op=entry.op
    if not checked then
        local ceiling=FF.Demand and FF.Demand:PriceCeiling(op.id,op.category,FF.marketKey,time())
        plan=FF.Trading.Plan(op,entry.rows,settings,money,ceiling)
    end
    if not plan or not fits(settings,plan.qty) then return end
    local r,item={},{levels={}}
    for k,v in pairs(op) do r[k]=v end
    for _,row in ipairs(entry.rows) do
        local unit=math.ceil(row.total/row.qty)
        item.levels[unit]=(item.levels[unit] or 0)+row.qty
    end
    r.units,r.cost,r.buy,r.sell,r.net,r.roi=plan.qty,plan.cost,plan.cap,plan.sell,plan.net,plan.roi
    r.low,r.observedAt,r.supply=M.Prices(item)[1],entry.at,M.Total(item)
    r.smartLimit,r.smartReason,r.overLimit,r.held,r.position=plan.smartLimit,plan.smartReason,plan.overLimit,plan.held,plan.position
    if not r.vendor then
        if FF.Demand then FF.Demand:Enrich(r,item,FF.marketKey,time()) end
        if (settings.minSold or 0)>(r.soldPerDay or 0) then return end
    end
    return r
end

function M.Find(market, settings, money, background,live)
    if not market or not market.latest then return {} end
    local latest = market.latest
    local results = {}
    local caution=0
    local fee = M.AH_FEE_PCT
    local cap = math.min(settings.maxSpend or 100000, money or math.huge)
    local exposure=FF.Ledger and FF.Ledger:Exposure() or {}
    local smart=FF.Demand and FF.Demand.QuantityLimit
    local now=time and time() or latest.at
    for id, item in pairs(latest.book) do
        local category = M.Category(item)
        local prices = not item.hasOwn and M.Selected(settings, category) and M.Prices(item) or {}
        local vendor=M.VendorOffer(id,item,prices,cap,settings.minProfit or 1000,latest.at,latest,background)
        if live and live[id] then
            local r=M.LiveResult(live[id],settings,money)
            if r then
                results[#results+1]=r
                if r.overLimit then caution=caution+1 end
            end
        elseif vendor then
            if fits(settings,vendor.units) then results[#results+1]=vendor end
        elseif #prices >= 2 then
            local low, nextPrice = prices[1], prices[2]
            local qty = item.levels[low]
            local cost = qty * low
            local history = market.history[id]
            local ref, samples = M.Reference(history, latest.at)
            local target = nextPrice - 1
            local historyBased = ref and samples >= 3
            if historyBased then target = math.min(target, ref) end
            local askTarget=target
            local saleCeiling,demand
            if FF.Demand and FF.Demand.PriceCeiling then
                saleCeiling,demand=FF.Demand:PriceCeiling(id,category,FF.marketKey,now)
                if saleCeiling then target=math.min(target,saleCeiling) end
            end
            local support = item.levels[nextPrice] or 0
            local plausible = historyBased or
                (target <= low * 2 and support >= math.max(2, math.ceil(qty * 0.25)))
            -- Round the fee upwards per item, conservatively.
            local netUnit = target - math.ceil(target * fee / 100) - low
            local net = netUnit * qty
            local roi = 100 * net / cost
            local limit,reason,position
            local held=exposure[id] or 0
            if smart then limit,reason,position=FF.Demand:QuantityLimit(demand,item.levels,qty,target,held) end
            local eligible=plausible and cost<=cap and net>0 and net>=(settings.minProfit or 1000)
            -- The demand-derived size is advice, not a second hidden
            -- budget. Keep priced opportunities visible and flag them.
            local overLimit=limit~=nil and qty>limit
            if eligible and fits(settings,qty) then
                local hourly, daily, intervals, seconds = M.Activity(history, latest.at)
                local result = {
                    id = id, name = M.DisplayName(item.name, id), icon = item.icon,
                    category = category, quality = item.quality, units = qty, buy = low,
                    nextPrice = nextPrice, sell = target, cost = cost, net = net,
                    roi = roi, ref = ref, samples = samples, historyBased = not not historyBased,
                    support = support,
                    askTarget=askTarget, saleCeiling=saleCeiling, saleCapped=target<askTarget,
                    smartLimit=limit,smartReason=reason,overLimit=overLimit,held=held,position=position,
                    observedAt=item.observedAt or latest.at,
                    priceEvidence=M.PriceEvidence(history,latest.at),
                    supply = M.Total(item), hourly = hourly, daily = daily,
                    intervals = intervals, seconds = seconds,
                }
                if FF.Demand then
                    FF.Demand:Enrich(result, item, FF.marketKey, now)
                end
                local minSold = settings.minSold or 0
                if minSold <= 0 or (result.soldPerDay and result.soldPerDay >= minSold) then
                    results[#results + 1] = result
                    if overLimit then caution=caution+1 end
                end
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
    return results,caution
end

M.SORT_KEYS = { name=true, units=true, cost=true, sell=true, net=true, roi=true, daily=true, soldPerDay=true, flipScore=true }

-- Sort nil activity after measured activity in either direction.
function M.Sort(results, key, ascending)
    if not M.SORT_KEYS[key] then key = "net" end
    table.sort(results, function(a, b)
        if key=="flipScore" and (not not a.vendor)~=(not not b.vendor) then
            if ascending then return not a.vendor end
            return not not a.vendor
        end
        local av, bv = a[key], b[key]
        if key == "name" then av, bv = av:lower(), bv:lower() end
        if av == bv then
            if a.net ~= b.net then return a.net > b.net end
            return a.id < b.id
        end
        if av == nil then return false end
        if bv == nil then return true end
        if ascending then return av < bv end
        return av > bv
    end)
    return results
end
