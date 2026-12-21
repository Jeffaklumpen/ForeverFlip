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
        or not GetInboxInvoiceInfo or not GetInboxHeaderInfo then return rows,false end
    local ok,n,total=pcall(GetInboxNumItems)
    if not ok or not integer(n) then return rows,false end
    local now=time()
    local complete=integer(total) and n==total
    for i=1,n do
        local valid,kind,name,_,bid,buyout,deposit,cut,delay,_,_,qty=pcall(GetInboxInvoiceInfo,i)
        local header,_,_,_,_,cash,_,daysLeft=pcall(GetInboxHeaderInfo,i)
        if not valid or not header then complete=false end
        if valid and header and kind=="seller" and type(name)=="string" and name~=""
            and integer(cash) and (delay==nil or delay==0) then
            local r={name=name,qty=positive(qty) and qty or nil,rawCash=cash,
                deposit=deposit,cut=cut,bid=bid,buyout=buyout,auto=false}
            if type(daysLeft)=="number" and daysLeft>0 and daysLeft<=30.001 then
                r.observedDaysLeft=daysLeft
                r.expires=math.floor(now+daysLeft*DAY+0.5)
                r.arrived=r.expires-30*DAY
                if r.arrived>now+120 then r.arrived=nil end
            end
            if positive(cash) and integer(deposit) and cash>deposit then
                r.net=cash-deposit
                if integer(cut) then
                    local gross=r.net+cut
                    -- A completed bid may differ from the original buyout.
                    if positive(gross) and (gross==buyout or gross==bid) then r.gross=gross end
                end
            elseif cash==0 and integer(cut) and integer(deposit) then
                -- Open All can remove the money before the letter itself
                -- disappears. A paid seller invoice still proves the sale
                -- if the winning amount is unambiguous. Pending invoices
                -- are a different kind and never enter this branch.
                local gross=bid
                if positive(gross) and (not positive(buyout) or buyout==gross)
                    and gross>cut then
                    r.gross=gross; r.net=gross-cut
                end
            end
            if r.qty and positive(r.net) and r.gross and r.arrived and integer(deposit) and integer(cut) then
                r.auto=true
                -- Keep existing fingerprints compatible across versions.
                r.key=table.concat({name,r.qty,r.gross,deposit,cut},string.char(31))
            else
                r.reason=not r.qty and "Invoice has no item quantity" or
                    (not r.net and "Invoice has no verified net proceeds" or
                    (not r.gross and "Invoice price/fee fields do not agree" or "Invoice date could not be verified"))
                -- Incomplete seller receipts are saved too, not silently
                -- lost when Open All removes the mail. Never auto-record.
                r.key=table.concat({"partial",name,tostring(r.qty),tostring(cash),tostring(deposit),
                    tostring(cut),tostring(bid),tostring(buyout)},string.char(31))
                r.expires=r.expires or now+30*DAY
            end
            rows[#rows+1]=r
        end
    end
    return rows,complete,n
end
-- Keep a per-character journal of actual paid invoices, independently of
-- UI visibility. A captured invoice survives collection, closing the
-- mailbox and /reload. A fingerprint is approximate; never treat inbox
-- index (which changes during Open All) as identity.
local function same(a,b)
    if not a.key or not b.key or b.retired then return false end
    if a.key~=b.key then
        -- A partially loaded receipt may gain fields or lose its attached
        -- gold during collection. Merge only compatible observations.
        if a.name~=b.name or (a.auto~=false and b.auto~=false)
            or (a.qty and b.qty and a.qty~=b.qty)
            or (a.net and b.net and a.net~=b.net)
            or (a.gross and b.gross and a.gross~=b.gross)
            or (a.buyout and b.buyout and a.buyout~=b.buyout)
            or (a.bid and b.bid and a.bid~=b.bid)
            or (a.deposit and b.deposit and a.deposit~=b.deposit)
            or (a.cut and b.cut and a.cut~=b.cut) then return false end
    end
    if type(a.expires)~="number" or type(b.expires)~="number" then return false end
    if math.abs(a.expires-b.expires)<=(b.legacy and 90 or 5) then return true end
    -- Some clients cache daysLeft until the next inbox refresh. Only
    -- compare a recently observed, not-confirmed-removed message.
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
function Mail:Capture(authoritative)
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
    local matched,changed={},false
    local rows,complete,n=self:ReadInvoices()
    -- Match a multiset, including mail whose money has already been
    -- taken. Repeated reads of one letter do not create new receipts.
    for _,r in ipairs(rows) do
        local best,distance
        for _,old in ipairs(journal.rows) do
            if not matched[old.id] and same(r,old) then
                local delta=math.abs(r.expires-old.expires)
                -- Prefer exact fingerprint over an incomplete match.
                if r.key~=old.key then delta=delta+1000 end
                if not distance or delta<distance then best,distance=old,delta end
            end
        end
        if best then
            matched[best.id]=true
            best.lastSeenAt=now
            best.observedDaysLeft=r.observedDaysLeft
            if best.auto==false and r.auto then
                local id,used,capturedAt=best.id,best.used,best.capturedAt
                for k,v in pairs(r) do best[k]=v end
                best.id,best.used,best.capturedAt=id,used,capturedAt
                best.reason=nil
                changed=true
            end
        else
            r.id=journal.nextID; journal.nextID=journal.nextID+1
            r.capturedAt=now; r.lastSeenAt=now
            journal.rows[#journal.rows+1]=r
            matched[r.id]=true
            changed=true
        end
    end
    -- Only a complete, updated inbox whose count actually decreased is
    -- evidence that a letter disappeared. Do not retire rows on close,
    -- paging, or an initial empty/partially loaded inbox. A later
    -- identical letter gets its own ID after a removal was observed.
    if authoritative and complete then
        if self.lastFullCount and n<self.lastFullCount then
            for _,old in ipairs(journal.rows) do
                if self.lastVisible and self.lastVisible[old.id] and not matched[old.id] then
                    old.retired=true
                end
            end
        end
        self.lastFullCount=n
        self.lastVisible=matched
    elseif complete and not self.lastFullCount then
        self.lastFullCount=n; self.lastVisible=matched
    elseif complete and n>=self.lastFullCount then
        self.lastFullCount=n; self.lastVisible=matched
    end
    return {},changed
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
                d.mailUsed[#d.mailUsed+1]={key=m.key,expires=m.expires,journalID=m.id}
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
        if not r.used and stock and (not r.arrived or r.arrived>=stock.at-120)
            and (not r.qty or r.qty<=stock.qty) then n=n+1 end
    end
    return n
end
local function matches(a,r)
    if not a.at or a.buyout~=r.gross or (a.originalQty or a.qty)~=r.qty then return false end
    -- A paid, arithmetically validated invoice can establish a sale that
    -- happened offline. Never infer a sale from a missing owned row alone.
    if not r.arrived or r.arrived<a.at-120 or r.arrived>time()+120 then return false end
    local seen=a.soldAt or a.soldSeenAt
    -- A sale notification may be delivered at login, after the paid
    -- letter already arrived. The observation time is not the sale time.
    if seen and r.arrived>seen+2*DAY then return false end
    return true
end
function Mail:MatchesSelected(a,r)
    return a.qty==r.qty and (a.status=="Listed" or a.status=="Unknown - verify"
        or a.status=="Sold - record proceeds") and matches(a,r)
end
function Mail:AvailableInvoices(p,expectedQty,selected)
    local out={}
    if not p then return out end
    for _,r in ipairs(self:Available()) do
        if r.name==p.name and positive(r.qty) and positive(r.net) and r.qty<=L:Remaining(p) and (not expectedQty or r.qty==expectedQty)
            and (not r.arrived or not p.at or r.arrived>=p.at-5) then
            local eligible=true
            -- When filling a particular linked auction, don't suggest
            -- another captured sale at a different price or time.
            if selected then
                eligible=self:MatchesSelected(selected,r)
            elseif expectedQty and r.key and p.auctions and #p.auctions>0 then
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
    local edges={}
    for _,r in ipairs(rows) do
        if r.key and not r.manualOnly and r.auto~=false and positive(r.qty) and positive(r.net) and r.gross and r.arrived then
            local choices,blocked={},deletedMatch(d,r)
            local named,exact,active=false,false,false
            for _,g in ipairs(groups) do
                if g.name==r.name then
                    named=true
                    for _,p in ipairs(g.lots) do
                        for _,a in ipairs(p.auctions or {}) do
                            if (not p.at or r.arrived>=p.at-5) and matches(a,r) then
                                exact=true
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
                                        active=true
                                    elseif g.missing==0 and r.qty<=L:Remaining(p) and a.qty==r.qty then
                                        choices[#choices+1]={p=p,a=a}
                                    else blocked=true end
                                end
                            end
                        end
                        for _,s in ipairs(p.sales or {}) do
                            if s.manual and s.source~="vendor" and s.qty==r.qty and s.net==r.net
                                and s.at and s.at>=r.arrived-120 then blocked=true end
                        end
                    end
                end
            end
            if not blocked and #choices>0 then
                edges[r]=choices
                r.reason="Waiting for an unambiguous listing match"
            else
                r.reason=blocked and "Conflicting or already recorded sale" or
                    (not named and "No tracked purchase" or (active and "Matching listing still appears active" or
                    (exact and "No eligible linked auction" or "No linked auction at this quantity and price")))
            end
        end
    end
    local done,count={},0
    local function record(r,c)
        if not L:ReconcileAuction(c.p,c.a.id,r.net,0,r.qty) then return end
        local sale=c.p.sales[#c.p.sales]
        sale.manual=false; sale.source="mail"; sale.mailJournalID=r.id
        sale.observedAt=sale.observedAt or math.min(time(),r.arrived)
        self:MarkUsed(r)
        r.reason="Recorded"
        count=count+1
    end
    -- Resolve whole connected matching sets rather than requiring every
    -- invoice to have precisely the same candidate list. Two identical
    -- sales can have different eligible links (e.g. delayed timestamps).
    -- Only settle a complete set or a complete server-confirmed subset.
    local byAuction={}
    for r,choices in pairs(edges) do
        for _,c in ipairs(choices) do
            byAuction[c.a]=byAuction[c.a] or {}
            table.insert(byAuction[c.a],r)
        end
    end
    for _,first in ipairs(rows) do
        if edges[first] and not done[first] then
            local component,auctionMap={first},{}
            done[first]=true
            local i=1
            while i<=#component do
                local r=component[i]; i=i+1
                for _,c in ipairs(edges[r]) do
                    if not auctionMap[c.a] then
                        auctionMap[c.a]=c
                        for _,other in ipairs(byAuction[c.a]) do
                            if not done[other] then done[other]=true; component[#component+1]=other end
                        end
                    end
                end
            end
            local all,confirmed=0,0
            for a in pairs(auctionMap) do
                all=all+1
                if a.status=="Sold - record proceeds" then confirmed=confirmed+1 end
            end
            local confirmedOnly=all>#component and confirmed==#component
            local safe=all==#component or confirmedOnly
            local capacities,itemID={},nil
            local function eligible(a) return not confirmedOnly or a.status=="Sold - record proceeds" end
            for a,c in pairs(auctionMap) do
                if eligible(a) then
                    capacities[c.p]=(capacities[c.p] or 0)+a.qty
                    itemID=itemID or c.p.itemID
                    if c.p.itemID~=itemID or capacities[c.p]>L:Remaining(c.p) then safe=false end
                end
            end
            -- A standard augmenting-path assignment handles asymmetric
            -- but fully resolvable matches without depending on inbox order.
            local assigned={}
            local function assign(r,visited)
                table.sort(edges[r],function(x,y) return x.a.id<y.a.id end)
                for _,c in ipairs(edges[r]) do
                    if eligible(c.a) and not visited[c.a] then
                        visited[c.a]=true
                        if not assigned[c.a] or assign(assigned[c.a],visited) then
                            assigned[c.a]=r
                            return true
                        end
                    end
                end
                return false
            end
            if safe then
                for _,r in ipairs(component) do if not assign(r,{}) then safe=false; break end end
            end
            if safe then
                local plan={}
                for a,r in pairs(assigned) do plan[#plan+1]={a=a,r=r} end
                table.sort(plan,function(x,y) return x.a.id<y.a.id end)
                for _,x in ipairs(plan) do record(x.r,auctionMap[x.a]) end
            else
                for _,r in ipairs(component) do
                    r.reason=string.format("Ambiguous: %d paid letter(s), %d possible listings. Refresh listings.",
                        #component,all)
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
    local pending=self:PendingCount()
    if pending>(self.lastPending or 0) and FF.Print then
        FF:Print(pending.." sale mail(s) saved for review. Type /fflip mail to see why.")
    end
    if FF.UI and FF.UI.RefreshLedger and (n>0 or pending~=self.lastPending) then FF.UI:RefreshLedger() end
    self.lastPending=pending
    return n
end
function Mail:Debug()
    self:Process()
    local j=self:Journal()
    if not FF.Print or not j then return end
    local rows=j.rows
    local used,pending=0,0
    for _,r in ipairs(rows) do if r.used then used=used+1 else pending=pending+1 end end
    FF:Print(string.format("Mail journal: %d recorded/used, %d waiting (%d tracked).",used,pending,self:PendingCount()))
    for i=math.max(1,#rows-11),#rows do
        local r=rows[i]
        if r.name then
            FF:Print(string.format("#%d %s x%s | net %s | %s",r.id,r.name,tostring(r.qty or "?"),
                r.net and FF.Market.MoneyInput(r.net) or "?",r.used and "Recorded" or (r.reason or "Waiting")))
        end
    end
end
function Mail:HookCollection()
    if not hooksecurefunc then return end
    self.collectionHooks=self.collectionHooks or {}
    for _,name in ipairs({"TakeInboxMoney","AutoLootMailItem"}) do
        if not self.collectionHooks[name] and type(_G[name])=="function" then
            -- Observation only. Never invoke or replace a protected API.
            -- WoW normally processes the removal asynchronously, so this
            -- can see a receipt before MAIL_INBOX_UPDATE removes it.
            local ok=pcall(hooksecurefunc,name,function() Mail:Process() end)
            if ok then self.collectionHooks[name]=true end
        end
    end
end
local f=CreateFrame("Frame")
for _,e in ipairs({"MAIL_SHOW","MAIL_INBOX_UPDATE","MAIL_CLOSED","PLAYER_LOGIN"}) do pcall(f.RegisterEvent,f,e) end
f:SetScript("OnEvent",function(_,event)
    if event=="MAIL_SHOW" then
        Mail.open=true; Mail.lastFullCount=nil; Mail.lastVisible=nil; Mail:HookCollection()
    elseif event=="MAIL_CLOSED" then
        Mail.open=false; Mail.lastFullCount=nil; Mail.lastVisible=nil
    elseif event=="MAIL_INBOX_UPDATE" then Mail:Capture(true)
    elseif event=="PLAYER_LOGIN" then Mail:HookCollection() end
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
