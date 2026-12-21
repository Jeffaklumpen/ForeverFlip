-- Observe native posting and its confirmation; never post/cancel anything.
-- OwnedAuctionInfo does not expose a deposit. Capture the game's deposit
-- quote at posting and associate it only with a server-created auction ID
-- and an actual matching owned row.
local _,FF=...
local L=FF.Ledger
local D={requests={},created={},previews={},hooks={}}
FF.Deposits=D
local function copper(n) return type(n)=="number" and n>=0 and n%1==0 and n<math.huge end
local function positive(n) return copper(n) and n>0 end
local function clock() return GetTime and GetTime() or time() end
local function call(fn,...)
    if type(fn)~="function" then return end
    local ok,v=pcall(fn,...)
    if ok then return v end
end
local function itemID(item)
    return C_Item and call(C_Item.GetItemID,item)
end
-- A player can repost before the purchase event arrives or before
-- manually verifying the cost. Save the quote without confirming a buy.
local function tracked(id)
    if L:HasOpenItem(id) then return true end
    local db=L:DB()
    for _,pending in pairs(db and db.pending or {}) do
        if pending.itemID==id then return true end
    end
    return false
end
local function locationKey(item)
    if type(item)=="table" and type(item.GetBagAndSlot)=="function" then
        local ok,bag,slot=pcall(item.GetBagAndSlot,item)
        if ok and type(bag)=="number" and type(slot)=="number" then return bag..":"..slot end
    end
    return item
end
function D:Quote(kind,item,id,duration,qty)
    local ah=C_AuctionHouse
    if not ah or not positive(qty) or not positive(id) or not positive(duration) then return end
    local fn=kind=="commodity" and ah.CalculateCommodityDeposit or ah.CalculateItemDeposit
    local argument=kind=="commodity" and id or item
    if self.reading then return end
    self.reading=true
    local total=call(fn,argument,duration,qty)
    local unit=qty==1 and total or call(fn,argument,duration,1)
    self.reading=false
    if not copper(total) then return end
    -- Never prorate a minimum/rounded deposit unless both native quotes
    -- establish an exact per-unit amount for the requested quantity.
    if not copper(unit) or unit*qty~=total then unit=nil end
    return total,unit
end
function D:Preview(item,duration,qty)
    if self.reading then return end
    local id=itemID(item)
    if not positive(id) or not tracked(id) then return end
    local key=locationKey(item)
    if not key then return end
    local total,unit=self:Quote("item",item,id,duration,qty)
    if total~=nil then
        self.previews[key]={id=id,duration=duration,qty=qty,total=total,unit=unit,at=clock()}
    end
end
function D:Prune()
    local now=clock()
    for i=#self.requests,1,-1 do if now-self.requests[i].at>120 then table.remove(self.requests,i) end end
    for id,at in pairs(self.created) do if now-at>120 then self.created[id]=nil end end
    for key,p in pairs(self.previews) do if now-p.at>20 then self.previews[key]=nil end end
end
function D:Observe(kind,source,item,duration,qty,bid,buyout)
    self:Prune()
    if not positive(qty) or not positive(duration) then return end
    if kind=="commodity" then buyout=bid; bid=nil end
    -- Require a known buyout to identify the resulting listing; bid-only
    -- posts are not guessed. All amounts are the native values in copper.
    if not positive(buyout) then return end
    local id=itemID(item)
    local total,unit
    if positive(id) and tracked(id) then
        total,unit=self:Quote(kind,item,id,duration,qty)
    end
    -- A normal post hook runs after the call. If the item left the bag,
    -- a recent exact native item-deposit preview for that location is a
    -- fallback, never a generic vendor-price estimate.
    if total==nil and kind=="item" then
        local preview=self.previews[locationKey(item)]
        if preview and (not positive(id) or id==preview.id) and preview.duration==duration
            and preview.qty==qty and clock()-preview.at<=15 then
            id,total,unit=preview.id,preview.total,preview.unit
        end
    end
    -- Commodity deposit previews use an item ID, so they remain usable
    -- when the post hook can no longer read the original bag slot.
    if total==nil and kind=="commodity" then
        local preview=self.commodityPreview
        if preview and (not positive(id) or id==preview.id) and preview.duration==duration
            and preview.qty==qty and clock()-preview.at<=15 then
            id,total,unit=preview.id,preview.total,preview.unit
        end
    end
    if not positive(id) or not tracked(id) or not copper(total) then return end
    -- PostItem may open a native confirmation dialog. ConfirmPostItem is
    -- the same request, not another deposit. Identical ordinary posts are
    -- retained separately because users can send several in a row.
    if source=="confirm" then
        for i=#self.requests,1,-1 do
            local q=self.requests[i]
            if q.source=="post" and q.kind==kind and q.id==id and q.duration==duration
                and q.qty==qty and q.buyout==buyout and q.bid==bid and q.remaining==q.qty then
                table.remove(self.requests,i); break
            end
        end
    end
    self.requests[#self.requests+1]={kind=kind,source=source,id=id,duration=duration,
        qty=qty,remaining=qty,bid=bid,buyout=buyout,total=total,unit=unit,at=clock()}
    if self:Resolve(L:OwnedRows()) then L:SyncOwned(false) end
end
local function match(q,row)
    if not row.itemKey or row.itemKey.itemID~=q.id or row.status~=0
        or (row.itemKey.itemSuffix or 0)~=0 or (row.itemKey.battlePetSpeciesID or 0)~=0
        or not positive(row.quantity) or row.quantity>q.remaining then return end
    local qty=row.quantity
    if q.kind=="commodity" then
        if row.buyoutAmount~=q.buyout*qty then return end
    elseif row.buyoutAmount~=q.buyout and row.buyoutAmount~=q.buyout*qty then return end
    if qty==q.qty and q.remaining==q.qty then return q.total end
    if q.unit~=nil then return q.unit*qty end
end
function D:Resolve(rows)
    self:Prune()
    local d=L:DB()
    if not d or type(rows)~="table" then return false end
    d.depositQuotes=d.depositQuotes or {}
    local changed=false
    -- Both a creation event and an actual owned row must exist. Never
    -- attach a quote to a pre-upgrade listing or a failed post request.
    local ordered={}
    for _,row in ipairs(rows) do
        if self.created[row.auctionID] and positive(row.auctionID) then ordered[#ordered+1]=row end
    end
    table.sort(ordered,function(a,b)
        local x,y=self.created[a.auctionID],self.created[b.auctionID]
        if x==y then return a.auctionID<b.auctionID end
        return x<y
    end)
    for _,row in ipairs(ordered) do
        local id=row.auctionID
        if not d.depositQuotes[id] and not L:IsIgnoredAuction(id) then
            local chosen,amount,ambiguous
            for _,q in ipairs(self.requests) do
                local value=match(q,row)
                -- Allow a synchronous creation notification just before
                -- the secure post hook, never match against an old event.
                if value~=nil and self.created[id]>=q.at-2 and self.created[id]<=q.at+120 then
                    if not chosen then chosen,amount=q,value
                    elseif value~=amount or q.unit~=chosen.unit then ambiguous=true end
                end
            end
            if chosen and not ambiguous then
                local quote={itemID=chosen.id,qty=row.quantity,buyout=row.buyoutAmount,
                    amount=amount,unit=chosen.unit,at=time(),duration=chosen.duration}
                d.depositQuotes[id]=quote
                chosen.remaining=chosen.remaining-row.quantity
                self.created[id]=nil
                local p,a=L:FindAuction(id)
                if p and a then L:AttachDeposit(p,a,quote) end
                changed=true
            end
        end
    end
    for i=#self.requests,1,-1 do if self.requests[i].remaining==0 then table.remove(self.requests,i) end end
    if changed and FF.UI and FF.UI.RefreshLedger then FF.UI:RefreshLedger() end
    return changed
end
function D:RefreshAfterPost()
    if self.refreshScheduled or not C_Timer or not C_Timer.After then return end
    self.refreshScheduled=true
    C_Timer.After(1,function()
        self.refreshScheduled=false
        if not next(self.created) or #self.requests==0 then return end
        if self:Resolve(L:OwnedRows()) then L:SyncOwned(false) end
        if not next(self.created) or #self.requests==0 then return end
        local ah=C_AuctionHouse
        local house=AuctionHouseFrame or AuctionFrame
        if not house or not house:IsShown() or not ah or not ah.QueryOwnedAuctions
            or not ah.IsThrottledMessageSystemReady
            or (FF.IsScanning and FF:IsScanning()) or (FF.Buy and FF.Buy.active) then return end
        if call(ah.IsThrottledMessageSystemReady) then
            pcall(ah.QueryOwnedAuctions,{{sortOrder=0,reverseSort=false}})
        end
    end)
end
function D:Hook()
    if not hooksecurefunc or not C_AuctionHouse then return end
    local ah=C_AuctionHouse
    local function install(name,fn)
        if self.hooks[name] or type(ah[name])~="function" then return end
        local ok=pcall(hooksecurefunc,ah,name,function(...) pcall(fn,...) end)
        if ok then self.hooks[name]=true end
    end
    install("CancelAuction",function(id)
        if positive(id) then L:ObserveCancel(id) end
    end)
    install("CalculateCommodityDeposit",function(id,duration,qty)
        if self.reading then return end
        self.commodityPreview=nil
        if not positive(id) or not tracked(id) then return end
        local total,unit=self:Quote("commodity",nil,id,duration,qty)
        if total~=nil then
            self.commodityPreview={id=id,duration=duration,qty=qty,total=total,unit=unit,at=clock()}
        end
    end)
    install("CalculateItemDeposit",function(...) self:Preview(...) end)
    install("PostItem",function(...) self:Observe("item","post",...) end)
    install("ConfirmPostItem",function(...) self:Observe("item","confirm",...) end)
    install("PostCommodity",function(...) self:Observe("commodity","post",...) end)
    install("ConfirmPostCommodity",function(...) self:Observe("commodity","confirm",...) end)
end
local f=CreateFrame("Frame")
for _,e in ipairs({"PLAYER_LOGIN","AUCTION_HOUSE_SHOW","AUCTION_HOUSE_AUCTION_CREATED","OWNED_AUCTIONS_UPDATED","AUCTION_HOUSE_CLOSED"}) do
    pcall(f.RegisterEvent,f,e)
end
f:SetScript("OnEvent",function(_,event,id)
    if event=="PLAYER_LOGIN" or event=="AUCTION_HOUSE_SHOW" then D:Hook()
    elseif event=="AUCTION_HOUSE_AUCTION_CREATED" and positive(id) then
        D.created[id]=clock()
        if D:Resolve(L:OwnedRows()) then L:SyncOwned(false) end
        D:RefreshAfterPost()
    elseif event=="OWNED_AUCTIONS_UPDATED" then
        local rows,ok=L:OwnedRows()
        if ok then D:Resolve(rows) end
    elseif event=="AUCTION_HOUSE_CLOSED" then D:Prune() end
end)
