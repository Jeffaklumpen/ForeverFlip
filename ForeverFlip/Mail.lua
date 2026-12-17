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
    if not (self.open or (MailFrame and MailFrame:IsShown())) or not GetInboxNumItems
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
                r.observedDaysLeft=daysLeft
                r.expires=math.floor(now+daysLeft*DAY+0.5)
                r.arrived=r.expires-30*DAY
                if r.arrived<=now+120 then
                    r.key=table.concat({name,qty,buyout,deposit,cut},string.char(31))
                end
            end
            rows[#rows+1]=r
        end
    end
    return rows
end
-- Keep a per-character journal of actual paid invoices, independently of
-- UI visibility. A captured invoice survives collection, closing the
-- mailbox and /reload. A fingerprint is approximate; never treat inbox
-- index (which changes during Open All) as identity.
local function same(a,b)
    if not a.key or not b.key or a.key~=b.key
        or type(a.expires)~="number" or type(b.expires)~="number" then return false end
    if math.abs(a.expires-b.expires)<=(b.legacy and 90 or 5) then return true end
    -- Some clients cache daysLeft until the next inbox refresh. Re-reading
    -- an unchanged header must not create another sale as local time moves.
    return a.observedDaysLeft and b.observedDaysLeft
        and math.abs(a.observedDaysLeft-b.observedDaysLeft)*DAY<.5
        and b.lastSeenAt and time()-b.lastSeenAt<=120
end
function Mail:Journal()
    local d=L:DB()
    if not d then return end
    if type(d.mailJournal)~="table" then
        d.mailJournal={nextID=1,rows={}}
        -- Old releases only stored consumed fingerprints. Preserve those
        -- as used entries, so installing an update cannot re-import them.
        for _,m in ipairs(d.mailUsed or {}) do
            if m.key and type(m.expires)=="number" then
                local j=d.mailJournal
                j.rows[#j.rows+1]={id=j.nextID,key=m.key,expires=m.expires,used=true,legacy=true}
                j.nextID=j.nextID+1
            end
        end
    end
    return d.mailJournal
end
function Mail:Capture()
    local journal=self:Journal()
    if not journal then return {},false end
    local now=time()
    for i=#journal.rows,1,-1 do
        local r=journal.rows[i]
        -- Keep unresolved evidence for a further 30 days after expiry.
        if r.expires<now-(r.used and 120 or 30*DAY) then table.remove(journal.rows,i) end
    end
    local d=L:DB()
    for i=#(d.mailUsed or {}),1,-1 do
        if d.mailUsed[i].expires<now-120 then table.remove(d.mailUsed,i) end
    end
    local matched,manual,changed={},{},false
    for _,r in ipairs(self:ReadInvoices()) do
        if not r.key then
            -- Incomplete invoices remain manual and are not persisted.
            manual[#manual+1]=r
        else
            local best,distance
            for _,old in ipairs(journal.rows) do
                if not matched[old.id] and same(r,old) then
                    local delta=math.abs(r.expires-old.expires)
                    if not distance or delta<distance then best,distance=old,delta end
                end
            end
            if best then
                matched[best.id]=true
                best.lastSeenAt=now
                best.observedDaysLeft=r.observedDaysLeft
            else
                r.id=journal.nextID; journal.nextID=journal.nextID+1
                r.capturedAt=now; r.lastSeenAt=now
                journal.rows[#journal.rows+1]=r
                matched[r.id]=true
                changed=true
            end
        end
    end
    return manual,changed
end
function Mail:MarkUsed(r)
    if not r or not r.key then return end
    local journal=self:Journal()
    if not journal then return end
    for _,m in ipairs(journal.rows) do
        if (r.id and m.id==r.id) or (not r.id and not m.used and same(r,m)) then
            if not m.used then
                m.used=true
                local d=L:DB()
                d.mailUsed=d.mailUsed or {}
                -- Retain the old format as a downgrade guard.
                d.mailUsed[#d.mailUsed+1]={key=m.key,expires=m.expires}
            end
            return
        end
    end
end
function Mail:IsUsed(r)
    if not r or not r.key then return false end
    local journal=self:Journal()
    for _,m in ipairs(journal and journal.rows or {}) do
        if (r.id and m.id==r.id) or (not r.id and same(r,m) and m.used) then return not not m.used end
    end
    return false
end
function Mail:Available()
    local manual=self:Capture()
    local journal=self:Journal()
    local out={}
    for _,r in ipairs(journal and journal.rows or {}) do
        if not r.used then out[#out+1]=r end
    end
    for _,r in ipairs(manual) do out[#out+1]=r end
    return out
end
function Mail:PendingCount()
    local journal=self:Journal()
    local d=L:DB()
    local names={}
    for _,p in ipairs(d and d.lots or {}) do
        if L:Remaining(p)>0 then
            local prior=names[p.name]
            names[p.name]={at=math.min(prior and prior.at or math.huge,p.at or 0),
                qty=(prior and prior.qty or 0)+L:Remaining(p)}
        end
    end
    local n=0
    for _,r in ipairs(journal and journal.rows or {}) do
        local stock=names[r.name]
        if not r.used and stock and r.arrived>=stock.at-5 and r.qty<=stock.qty then n=n+1 end
    end
    return n
end
local function matches(a,r)
    if not a.at or a.buyout~=r.gross or (a.originalQty or a.qty)~=r.qty then return false end
    -- A paid, arithmetically validated invoice can establish a sale that
    -- happened offline. Never infer a sale from a missing owned row alone.
    if r.arrived<a.at-5 or r.arrived>time()+120 then return false end
    local seen=a.soldAt or a.soldSeenAt
    if seen and r.arrived>seen+7200 then return false end
    if a.soldAt and r.arrived<a.soldAt-120 then return false end
    return true
end
function Mail:AvailableInvoices(p,expectedQty)
    local out={}
    if not p then return out end
    for _,r in ipairs(self:Available()) do
        if r.name==p.name and r.qty<=L:Remaining(p) and (not expectedQty or r.qty==expectedQty)
            and (not r.arrived or not p.at or r.arrived>=p.at-5) then
            local eligible=true
            -- When filling a particular linked auction, don't suggest
            -- another captured sale at a different price or time.
            if expectedQty and r.key and p.auctions and #p.auctions>0 then
                eligible=false
                for _,a in ipairs(p.auctions) do
                    if a.status~="Reconciled" and a.status~="Cancelled" and a.status~="Expired"
                        and a.status~="Returned (manual)" and matches(a,r) then eligible=true; break end
                end
            end
            if eligible then out[#out+1]=r end
        end
    end
    return out
end
local function stillListed(d,a,r)
    local owned=d and d.owned
    -- An older snapshot is not contrary evidence. A subsequent owned
    -- snapshot containing this ID is evidence it was not this invoice.
    if not owned or not owned.at or owned.at<=r.arrived+5 then return false end
    for _,row in ipairs(owned.rows or {}) do if row.id==a.id then return true end end
    return false
end
local function deletedMatch(d,r)
    -- Same-name, same-price paid mail could belong to an intentionally
    -- forgotten auction. Keep ambiguous mail manual, never reassign it.
    for _,a in pairs(d and d.ignoredAuctions or {}) do
        if a.name==r.name and not a.imported and a.status~="Cancelled" and a.status~="Expired"
            and a.status~="Returned (manual)" and r.arrived<=(a.removedAt or r.arrived)+7*DAY
            and matches(a,r) and not stillListed(d,a,r) then return true end
    end
    for _,sale in ipairs(d and d.ignoredManualSales or {}) do
        if sale.name==r.name and sale.qty==r.qty and sale.net==r.net
            and sale.at and sale.at>=r.arrived-120 then return true end
    end
    return false
end
function Mail:AutoRecordSales()
    local rows=self:Available()
    if #rows==0 then return 0 end
    local groups=L:Groups()
    local d=L:DB()
    local edges,degree={},{}
    for _,r in ipairs(rows) do
        if r.key then
            local choices,blocked={},deletedMatch(d,r)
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
                                elseif a.status=="Sold - record proceeds" or a.status=="Listed" or a.status=="Unknown - verify" then
                                    if a.status~="Sold - record proceeds" and stillListed(d,a,r) then
                                        -- A current matching live row rules out this particular auction.
                                    elseif g.missing==0 and r.qty<=L:Remaining(p) and a.qty==r.qty then
                                        choices[#choices+1]={p=p,a=a}
                                    else blocked=true end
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
        s.manual=false; s.source="mail"; s.mailJournalID=r.id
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
-- Capture as soon as the inbox loads, and on every inbox change. Also
-- poll while the mailbox is open for clients that deliver data just after
-- MAIL_SHOW or miss an inbox update during rapid collection.
function Mail:Process()
    if self.processing then return 0 end
    self.processing=true
    local ok,n=pcall(self.AutoRecordSales,self)
    self.processing=false
    if not ok then
        -- Preserve any invoices already captured and allow another attempt.
        if FF.Print and self.lastError~=n then FF:Print("Mail tracking error: "..tostring(n)) end
        self.lastError=n
        return 0
    end
    self.lastError=nil
    if n>0 then
        local d=L:DB()
        if d then
            local last=d.lastMailImport
            local count=last and time()-last.at<3600 and last.count or 0
            d.lastMailImport={at=time(),count=count+n}
        end
        if FF.Print then FF:Print(n.." sale(s) recorded from your mailbox.") end
    end
    if FF.UI and FF.UI.RefreshLedger then
        local pending=self:PendingCount()
        if n>0 or pending~=self.lastPending then FF.UI:RefreshLedger() end
        self.lastPending=pending
    end
    return n
end
local f=CreateFrame("Frame")
for _,e in ipairs({"MAIL_SHOW","MAIL_INBOX_UPDATE","MAIL_CLOSED","PLAYER_LOGIN"}) do pcall(f.RegisterEvent,f,e) end
f:SetScript("OnEvent",function(_,event)
    if event=="MAIL_SHOW" then Mail.open=true
    elseif event=="MAIL_CLOSED" then Mail.open=false end
    Mail:Process()
end)
local elapsed=0
f:SetScript("OnUpdate",function(_,dt)
    if not Mail.open and not (MailFrame and MailFrame:IsShown()) then elapsed=0; return end
    elapsed=elapsed+(dt or 0)
    if elapsed>=.25 then
        elapsed=0
        local _,changed=Mail:Capture()
        if changed then Mail:Process() end
    end
end)
