local _,FF=...
local L=FF.Ledger
local Mail={}
FF.MailTracker=Mail
local DAY=86400
local function integer(n) return type(n)=="number" and n>=0 and n%1==0 end
local function positive(n) return integer(n) and n>0 end

-- Read only. Paid seller invoices are not the same as pending payment
-- notices. The inbox exposes no stable mail ID; use a fingerprint and
-- estimated absolute expiry, not a mutable inbox index.
function Mail:ReadInvoices()
    local rows={}
    if not MailFrame or not MailFrame:IsShown() or not GetInboxNumItems
        or not GetInboxInvoiceInfo or not GetInboxHeaderInfo then return rows end
    local ok,n=pcall(GetInboxNumItems)
    if not ok or not integer(n) then return rows end
    local now=time()
    for i=1,n do
        local valid,kind,name,_,bid,buyout,deposit,cut,delay,_,_,qty=pcall(GetInboxInvoiceInfo,i)
        local header,_,_,_,_,cash,_,daysLeft=pcall(GetInboxHeaderInfo,i)
        if valid and header and kind=="seller" and type(name)=="string" and name~=""
            and positive(qty) and integer(deposit) and positive(cash) and cash>deposit then
            local r={name=name,qty=qty,net=cash-deposit}
            if integer(cut) and positive(buyout) and r.net+cut==buyout
                and (delay==nil or delay==0) and type(daysLeft)=="number"
                and daysLeft>0 and daysLeft<=30.001 then
                r.gross=buyout
                r.expires=math.floor(now+daysLeft*DAY+0.5)
                r.arrived=r.expires-30*DAY
                r.key=table.concat({name,qty,buyout,deposit,cut},string.char(31))
            end
            rows[#rows+1]=r
        end
    end
    return rows
end
local function same(a,b)
    return a.key and b.key and a.key==b.key and math.abs(a.expires-b.expires)<=90
end
function Mail:MarkUsed(r)
    local d=L:DB()
    if not d or not r or not r.key then return end
    d.mailUsed=d.mailUsed or {}
    d.mailUsed[#d.mailUsed+1]={key=r.key,expires=r.expires}
end
function Mail:IsUsed(r)
    local d=L:DB()
    for _,m in ipairs(d and d.mailUsed or {}) do if same(r,m) then return true end end
    return false
end
function Mail:Available()
    local d=L:DB()
    if not d then return {} end
    d.mailUsed=d.mailUsed or {}
    for i=#d.mailUsed,1,-1 do
        if d.mailUsed[i].expires<time()-120 then table.remove(d.mailUsed,i) end
    end
    local rows=self:ReadInvoices()
    local used={}
    local out={}
    -- One stored marker consumes at most one matching invoice. Identical
    -- messages received together are a multiset rather than a unique ID.
    for _,r in ipairs(rows) do
        local hit
        for i,m in ipairs(d.mailUsed) do
            if not used[i] and same(r,m) then hit=i; break end
        end
        if hit then used[hit]=true else out[#out+1]=r end
    end
    return out
end
function Mail:AvailableInvoices(p,expectedQty)
    local out={}
    if not p then return out end
    for _,r in ipairs(self:Available()) do
        if r.name==p.name and r.qty<=L:Remaining(p) and (not expectedQty or r.qty==expectedQty) then
            out[#out+1]=r
        end
    end
    return out
end
local function matches(a,r)
    local seen=a.soldAt or a.soldSeenAt
    if not seen or not a.at or a.buyout~=r.gross or (a.originalQty or a.qty)~=r.qty then return false end
    -- Require plausible chronology. Never infer a sale from a missing row.
    local earliest=math.max(a.at-120,a.soldAt and a.soldAt-120 or -math.huge)
    return r.arrived>=earliest and r.arrived<=seen+7200 and r.arrived<=time()+120
end
function Mail:AutoRecordSales()
    local rows=self:Available()
    if #rows==0 then return 0 end
    local groups=L:Groups()
    local edges,degree={},{}
    for _,r in ipairs(rows) do
        if r.key then
            local choices,blocked={},false
            for _,g in ipairs(groups) do
                if g.name==r.name then
                    for _,p in ipairs(g.lots) do
                        for _,a in ipairs(p.auctions or {}) do
                            if matches(a,r) then
                                if a.status=="Reconciled" or (a.status=="Sold - record proceeds" and a.qty~=r.qty) then
                                    -- May be the mail for a sale already entered manually.
                                    -- A previously imported mail was removed above.
                                    local imported=false
                                    for _,s in ipairs(p.sales or {}) do
                                        if s.auctionID==a.id and s.source=="mail" then imported=true end
                                    end
                                    if not imported then blocked=true end
                                elseif a.status=="Sold - record proceeds" and g.missing==0
                                    and r.qty<=L:Remaining(p) and a.qty==r.qty then
                                    choices[#choices+1]={p=p,a=a}
                                elseif a.status=="Sold - record proceeds" then blocked=true
                                end
                            end
                        end
                        for _,s in ipairs(p.sales or {}) do
                            if s.manual and s.qty==r.qty and s.net==r.net
                                and s.at and s.at>=r.arrived-120 then blocked=true end
                        end
                    end
                end
            end
            if not blocked and #choices>0 then
                edges[r]=choices
                for _,c in ipairs(choices) do degree[c.a]=(degree[c.a] or 0)+1 end
            end
        end
    end
    local done,count={},0
    local function record(r,c)
        if not L:ReconcileAuction(c.p,c.a.id,r.net,0,r.qty) then return end
        local s=c.p.sales[#c.p.sales]
        s.manual=false; s.source="mail"
        self:MarkUsed(r)
        count=count+1
    end
    for _,r in ipairs(rows) do
        local choices=edges[r]
        if choices and not done[r] then
            -- For identical lots of an identical item, recording the entire
            -- complete matching set gives the same proceeds and inventory.
            -- Any partial or conflicting set remains manual.
            local set={}
            for _,c in ipairs(choices) do set[c.a]=true end
            local peers={}
            for _,other in ipairs(rows) do
                local links=edges[other]
                if not done[other] and links and #links==#choices and other.net==r.net then
                    local equal=true
                    for _,c in ipairs(links) do if not set[c.a] then equal=false; break end end
                    if equal then peers[#peers+1]=other end
                end
            end
            local safe=#peers==#choices
            local capacities={}
            for _,c in ipairs(choices) do
                capacities[c.p]=(capacities[c.p] or 0)+c.a.qty
                if degree[c.a]~=#peers or c.p.itemID~=choices[1].p.itemID
                    or capacities[c.p]>L:Remaining(c.p) then safe=false end
            end
            if safe then
                table.sort(choices,function(a,b) return a.a.id<b.a.id end)
                for i,other in ipairs(peers) do
                    done[other]=true; record(other,choices[i])
                end
            end
        end
    end
    return count
end
local f=CreateFrame("Frame")
for _,e in ipairs({"MAIL_SHOW","MAIL_INBOX_UPDATE"}) do pcall(f.RegisterEvent,f,e) end
f:SetScript("OnEvent",function()
    local n=Mail:AutoRecordSales()
    if n>0 then
        local d=L:DB()
        if d then d.lastMailImport={at=time(),count=n} end
        if FF.Print then FF:Print(n.." sale(s) recorded from your mailbox.") end
        if FF.UI and FF.UI.RefreshLedger then FF.UI:RefreshLedger() end
    end
end)
