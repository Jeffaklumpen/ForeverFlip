-- Targeted scan: category browse summaries, then throttled full item detail
-- searches. Never call ReplicateItems here or interpret summary prices as depth.
local _, FF = ...
local M, UI = FF.Market, FF.UI
local T = { LIMIT = 120 }
FF.Targeted = T
local frame = CreateFrame("Frame")
local browseEvents={AUCTION_HOUSE_BROWSE_RESULTS_UPDATED=true,AUCTION_HOUSE_BROWSE_RESULTS_ADDED=true}
local itemEvents={ITEM_SEARCH_RESULTS_UPDATED=true,ITEM_SEARCH_RESULTS_ADDED=true}
local commodityEvents={COMMODITY_SEARCH_RESULTS_UPDATED=true,COMMODITY_SEARCH_RESULTS_ADDED=true}
local methods={"SendBrowseQuery","GetBrowseResults","HasFullBrowseResults","RequestMoreBrowseResults",
    "SendSearchQuery","GetNumItemSearchResults","GetItemSearchResultInfo","HasFullItemSearchResults",
    "RequestMoreItemSearchResults","IsThrottledMessageSystemReady"}
local sorts={{sortOrder=0,reverseSort=false},{sortOrder=1,reverseSort=false}}
local hookQueries
-- Use the native Forever quality filters, not Enum.AuctionHouseFilter.None.
-- The latter is not a request for all qualities on this client.
local function qualityFilters()
    local filters={}
    for id,enabled in pairs(AUCTION_HOUSE_DEFAULT_FILTERS or {}) do
        if enabled and type(id)=="number" then filters[#filters+1]=id end
    end
    if #filters==0 then
        local e=Enum and Enum.AuctionHouseFilter
        for i,name in ipairs({"PoorQuality","CommonQuality","UncommonQuality","RareQuality","EpicQuality","LegendaryQuality"}) do
            filters[#filters+1]=e and e[name] or i+5
        end
    end
    table.sort(filters)
    return filters
end
-- Camelot/Forever defines real category and subclass filters in AuctionCategories.
-- Copy only entries belonging to the selected categories, never an empty/unscoped query.
local function classFilters(categories)
    local result,seen={},{}
    for _,category in ipairs(AuctionCategories or {}) do
        for _,f in ipairs(category.filters or {}) do
            local name=M.CategoryForClass(f.classID)
            if name and categories[name] then
                local key=table.concat({f.classID,f.subClassID or "-",f.inventoryType or "-"},":")
                if not seen[key] then
                    seen[key]=true
                    result[#result+1]={classID=f.classID,subClassID=f.subClassID,inventoryType=f.inventoryType}
                end
            end
        end
    end
    if #result==0 then
        -- Before the native categories are initialized, use only the actual
        -- primary class IDs present in Forever's nine browse categories.
        local primary={["Consumables"]=0,["Containers"]=1,["Weapons"]=2,["Armor"]=4,
            ["Ammo"]=6,["Trade Goods"]=7,["Recipes"]=9,["Quest Items"]=12,["Miscellaneous"]=15}
        for name,id in pairs(primary) do
            if categories[name] then result[#result+1]={classID=id} end
        end
        table.sort(result,function(a,b) return a.classID<b.classID end)
    end
    return result
end
local function keyEquals(a,b)
    return type(a)=="table" and type(b)=="table" and a.itemID==b.itemID
        and (a.itemLevel or 0)==(b.itemLevel or 0) and (a.itemSuffix or 0)==(b.itemSuffix or 0)
        and (a.battlePetSpeciesID or 0)==(b.battlePetSpeciesID or 0)
end

function T:Supported()
    if not C_AuctionHouse then return false,"C_AuctionHouse" end
    for _,m in ipairs(methods) do if type(C_AuctionHouse[m])~="function" then return false,m end end
    return true
end

local function status(message) FF:SetStatus(message) end
function T:Abort(message)
    self.active=nil
    local msg=message or "Targeted scan stopped. Previous scan preserved."
    status(msg); FF:Print(msg)
    if UI.frame then UI:Refresh(false) end
end

local function ready(s)
    return GetTime()>=s.nextSend and C_AuctionHouse.IsThrottledMessageSystemReady()
end
local function request(s,method,phase,...)
    -- Set phase before sending: some clients fire synchronous result events.
    s.phase, s.sentAt, s.nextSend, s.eventAt = phase, GetTime(), GetTime()+0.75, nil
    T.sending=true
    local ok,err=pcall(C_AuctionHouse[method],...)
    T.sending=false
    if not ok then
        T:Abort("Category query rejected ("..method.."). See chat for details.")
        FF:Print(tostring(err))
    end
    return ok
end

local function metadata(id)
    local instant=(C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not instant then return end
    local _,_,_,_,icon,class=instant(id)
    local cat=M.CategoryForClass(class)
    if not cat then return end
    local name=C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    return cat,icon,name
end

-- Track existing positions first, then vendor opportunities (including
-- single units), then ordinary price-gap candidates.
-- Browse summaries alone never turn into recommendations or history rows.
function T:BuildQueue(s,results)
    local entries,seen,ambiguous={}, {}, {}
    local exposure=FF.Ledger and FF.Ledger:Exposure() or {}
    for _,r in ipairs(results) do
        local k=r.itemKey
        if k and type(k.itemID)=="number" and k.itemID>0 then
            local cat,icon,name=metadata(k.itemID)
            if cat and s.categories[cat] then
                -- Item IDs with multiple keys are unsafe to combine. Gear
                -- with suffixes never participates; plain gear must also
                -- pass detail-link validation.
                if (k.itemSuffix or 0)==0 and (k.battlePetSpeciesID or 0)==0 then
                    if seen[k.itemID] and not keyEquals(seen[k.itemID],k) then
                        ambiguous[k.itemID]=true
                    elseif not seen[k.itemID] then
                        seen[k.itemID]=k
                        local tracked=(exposure[k.itemID] or 0)>0
                        local payout=M.VendorPrice(k.itemID)
                        local vendor=payout and type(r.minPrice)=="number" and r.minPrice<payout or false
                        if type(r.totalQuantity)=="number" and r.totalQuantity>=((tracked or vendor) and 1 or 2)
                            and type(r.minPrice)=="number" and r.minPrice>0 and (tracked or r.minPrice<=s.budget) then
                            entries[#entries+1]={key=k,id=k.itemID,category=cat,icon=icon,name=name,min=r.minPrice,tracked=tracked,vendor=vendor}
                        end
                    end
                end
            end
        end
    end
    local queue={}
    for _,e in ipairs(entries) do if not ambiguous[e.id] then queue[#queue+1]=e end end
    local checked=s.market.targetChecked or {}
    table.sort(queue,function(a,b)
        if a.tracked~=b.tracked then return a.tracked end
        if a.vendor~=b.vendor then return a.vendor end
        local at,bt=checked[a.id] or 0,checked[b.id] or 0
        if at~=bt then return at<bt end
        local ar=M.Reference(s.market.history[a.id],time())
        local br=M.Reference(s.market.history[b.id],time())
        local ad=ar and ar/a.min or 1
        local bd=br and br/b.min or 1
        if ad~=bd then return ad>bd end
        return a.id<b.id
    end)
    return queue
end

function T:Finish(stopped)
    local s=self.active
    if not s then return end
    if not s.queue then self:Abort("Targeted scan stopped before browsing finished. Previous scan preserved."); return end
    if s.checked==0 and #s.queue>0 then self:Abort("No complete price checks yet. Previous scan preserved."); return end
    if s.checked==0 and s.skipped>0 then self:Abort("No complete price checks received. Try Full scan."); return end
    self.active=nil
    if not M.Record(s.market,s.book,time(),"targeted") then
        status("Duplicate snapshot ignored."); UI:Refresh(true); return
    end
    for id in pairs(s.checkedAt) do
        if s.market.watch and not s.book[id] then s.market.watch[id]=nil end
    end
    s.market.latest.categories=s.categories
    s.market.latest.checked=s.checked
    s.market.latest.candidates=#s.queue
    s.market.latest.browseCount=s.browseCount
    s.market.latest.skipped=s.skipped
    s.market.targetChecked=s.market.targetChecked or {}
    for id,at in pairs(s.checkedAt) do s.market.targetChecked[id]=at end
    local label=stopped and "Stopped" or "Targeted scan"
    local suffix=(s.checked+s.skipped<#s.queue) and " Repeat to cover more." or ""
    local msg=string.format("%s: %d / %d candidate items checked; %d skipped.%s",label,s.checked,#s.queue,s.skipped,suffix)
    status(msg); FF:Print(msg)
    UI:Refresh(true)
end
function T:Start(market,categories,budget)
    local supported,missing=self:Supported()
    if not supported then self:Abort("Category search API unavailable: "..tostring(missing)); return false end
    local filters=classFilters(categories)
    if #filters==0 then status("Select at least one category to scan."); return false end
    self.active={market=market,categories=M.NormalizeCategories(categories),budget=budget,filters=filters,
        phase="browseSend",started=GetTime(),nextSend=GetTime(),book={},checkedAt={},checked=0,skipped=0,quality=qualityFilters()}
    hookQueries()
    local names={}
    for _,name in ipairs(M.CATEGORIES) do if categories[name] then names[#names+1]=name end end
    local msg="Scanning: "..table.concat(names,", ")
    status(msg); FF:Print(msg)
    -- Issue the first permitted query immediately on the player's click.
    local ok,err=pcall(self.Tick,self,self.active)
    if not ok then self:Abort("Category scan could not start: "..tostring(err)); return false end
    return self.active~=nil
end

local function advance(s,skipped)
    if skipped then s.skipped=s.skipped+1 else s.checked=s.checked+1 end
    -- Rotate past unsupported keys as well, so they cannot starve the queue.
    s.checkedAt[s.current.id]=time()
    s.current=nil
    s.index=s.index+1
    s.phase="detailSend"
    s.nextSend=GetTime()+0.75
end

-- Consume only complete search responses, never a partial page. Verify
-- that each item key matches the requested item and omit ambiguous gear.
function T:ReadDetail(s)
    local e=s.current
    local k=e.key
    local isCommodity=s.kind=="commodity"
    local n=isCommodity and C_AuctionHouse.GetNumCommoditySearchResults(k.itemID) or C_AuctionHouse.GetNumItemSearchResults(k)
    if type(n)~="number" or n<0 then return false end
    local book={}
    local hasOwn=false
    for i=1,n do
        local r
        if isCommodity then r=C_AuctionHouse.GetCommoditySearchResultInfo(k.itemID,i)
        else r=C_AuctionHouse.GetItemSearchResultInfo(k,i) end
        if not r then return false end
        if isCommodity then
            if r.itemID~=k.itemID then return false end
        elseif not keyEquals(r.itemKey,k) then return false end
        local qty=r.quantity
        local price=isCommodity and r.unitPrice or r.buyoutAmount
        if price and price>0 then
            if type(qty)~="number" or qty<1 then return false end
            -- Preserve the complete market for watching, but never offer
            -- a targeted purchase for items with our own auctions.
            if r.containsOwnerItem or r.containsAccountItem then hasOwn=true end
            if M.IsEquipment(e.category) and not M.IsPlainEquipmentLink(r.itemLink,e.id) then return false end
            local count,total=M.DetailPrice(r,e.id,isCommodity)
            if not count then return false end
            M.Add(book,e.id,e.name,count,total,e.icon,e.category)
        end
    end
    if book[e.id] then
        book[e.id].observedAt=time()
        book[e.id].hasOwn=hasOwn
        s.book[e.id]=book[e.id]
    end
    return true
end

function T:Tick(s)
    local now=GetTime()
    -- Bound work and allow the player to stop, retaining completed checks.
    if now-s.started>240 then self:Finish(true); return end
    if s.phase=="browseSend" then
        if ready(s) then request(s,"SendBrowseQuery","browseWait",{
            searchString="",minLevel=0,maxLevel=0,sorts=sorts,filters=s.quality,itemClassFilters=s.filters})
        elseif now-s.started>15 then self:Abort("Auction search is busy. Close other AH search tabs and try again.")
        else status("Waiting for auction search to be ready...") end
    elseif s.phase=="browseWait" then
        if now-s.sentAt>25 then self:Abort("Category browse timed out; no complete results. Try again."); return end
        if s.eventAt and now>=s.eventAt+0.15 then
            if C_AuctionHouse.HasFullBrowseResults() then
                local results=C_AuctionHouse.GetBrowseResults()
                if type(results)~="table" then self:Abort("Category browse returned unreadable data."); return end
                s.browseCount=#results
                s.queue=self:BuildQueue(s,results)
                s.index=1
                s.phase="detailSend"
                status(string.format("%d items found; checking up to %d price books...",#results,math.min(#s.queue,self.LIMIT)))
            elseif ready(s) then request(s,"RequestMoreBrowseResults","browseWait") end
        end
    elseif s.phase=="detailSend" then
        if s.index>#s.queue or s.index>self.LIMIT then self:Finish(false); return end
        if now-s.nextSend>20 then self:Finish(true); return end
        if ready(s) then
            s.current=s.queue[s.index]; s.kind=nil
            status(string.format("Checking prices: %d / %d (of %d candidates)",s.index,math.min(#s.queue,self.LIMIT),#s.queue))
            request(s,"SendSearchQuery","detailWait",s.current.key,sorts,true)
        end
    elseif s.phase=="detailWait" then
        if now-s.sentAt>20 then self:Finish(true); return end
        if s.eventAt and now>=s.eventAt+0.15 then
            local k=s.current.key
            local full
            if s.kind=="commodity" then
                if not C_AuctionHouse.HasFullCommoditySearchResults or not C_AuctionHouse.GetCommoditySearchResultInfo then advance(s,true); return end
                full=C_AuctionHouse.HasFullCommoditySearchResults(k.itemID)
            else full=C_AuctionHouse.HasFullItemSearchResults(k) end
            if full then advance(s,self:ReadDetail(s)==false)
            elseif ready(s) then
                if s.kind=="commodity" then request(s,"RequestMoreCommoditySearchResults","detailWait",k.itemID)
                else request(s,"RequestMoreItemSearchResults","detailWait",k) end
            end
        elseif now-s.sentAt>15 then
            -- Abort on timeout rather than letting late responses leak into
            -- the next request or issuing a flood of queries.
            self:Finish(true)
        end
    end
end

-- Stop if another addon/native search replaces the shared AH query state.
-- Our own calls set a guard; never modify another addon's frames or hooks.
hookQueries=function()
    if T.hooked or not hooksecurefunc or not C_AuctionHouse then return end
    T.hooked=true
    for _,method in ipairs({"SendBrowseQuery","SendSearchQuery","SendSellSearchQuery",
        "SearchForItemKeys","SearchForFavorites","ReplicateItems"}) do
        if type(C_AuctionHouse[method])=="function" then
            pcall(hooksecurefunc,C_AuctionHouse,method,function()
                if T.active and not T.sending then T:Abort("Another AH search started. Targeted scan discarded; try again.") end
            end)
        end
    end
end
frame:RegisterEvent("AUCTION_HOUSE_SHOW")
frame:RegisterEvent("AUCTION_HOUSE_CLOSED")
pcall(frame.RegisterEvent,frame,"AUCTION_HOUSE_BROWSE_FAILURE")
pcall(frame.RegisterEvent,frame,"AUCTION_HOUSE_NEW_RESULTS_RECEIVED")
pcall(frame.RegisterEvent,frame,"ADDON_ACTION_BLOCKED")
for e in pairs(browseEvents) do frame:RegisterEvent(e) end
for e in pairs(itemEvents) do frame:RegisterEvent(e) end
for e in pairs(commodityEvents) do frame:RegisterEvent(e) end
frame:SetScript("OnEvent",function(_,event,arg)
    if event=="AUCTION_HOUSE_SHOW" then hookQueries(); return end
    local s=T.active
    if not s then return end
    if event=="ADDON_ACTION_BLOCKED" and arg=="ForeverFlip" then
        T:Abort("WoW blocked a targeted query. Send /fflip debug output.")
    elseif event=="AUCTION_HOUSE_CLOSED" or event=="AUCTION_HOUSE_BROWSE_FAILURE" then
        T:Abort("Auction search ended. Previous scan preserved.")
    elseif s.phase=="browseWait" and (browseEvents[event] or (event=="AUCTION_HOUSE_NEW_RESULTS_RECEIVED" and arg==nil)) then s.eventAt=GetTime()
    elseif s.phase=="detailWait" and s.current then
        if itemEvents[event] and keyEquals(arg,s.current.key) then
            s.kind="item"; s.eventAt=GetTime()
        elseif commodityEvents[event] and arg==s.current.id then
            s.kind="commodity"; s.eventAt=GetTime()
        end
    end
end)
local elapsed=0
frame:SetScript("OnUpdate",function(_,dt)
    if not T.active then return end
    elapsed=elapsed+dt
    if elapsed<0.10 then return end
    elapsed=0
    local ok,err=pcall(T.Tick,T,T.active)
    if not ok then T:Abort("Targeted scan error. Previous scan preserved."); FF:Print(tostring(err)) end
end)
