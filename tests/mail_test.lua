local now=1000000
function time() return now end
local frames={}
function CreateFrame()
    local f={}
    function f:RegisterEvent() end
    function f:SetScript(which,fn) self[which]=fn; if which=="OnEvent" then self.event=fn end end
    frames[#frames+1]=f
    return f
end
local visible=true
MailFrame={IsShown=function() return visible end}
local inbox={}
function GetInboxNumItems() return #inbox,#inbox end
function GetInboxInvoiceInfo(i)
    local r=inbox[i]
    local qty=r.qty or 1
    if r.noQty then qty=nil end
    return r.kind or "seller",r.name or "Rabbit",nil,r.bid or r.gross,r.gross,r.deposit or 100,r.cut or 895,r.delay or 0,nil,nil,qty
end
function GetInboxHeaderInfo(i)
    local r=inbox[i]
    return nil,nil,"Auction House",nil,r.cash or (r.gross-(r.cut or 895)+(r.deposit or 100)),0,r.daysLeft or (30+(r.arrived-now)/86400)
end
local FF={character={}}
assert(loadfile("ForeverFlip/Market.lua"))("ForeverFlip",FF)
assert(loadfile("ForeverFlip/Trading.lua"))("ForeverFlip",FF)
assert(loadfile("ForeverFlip/Mail.lua"))("ForeverFlip",FF)
local L,Mail=FF.Ledger,FF.MailTracker
local op={id=123,name="Rabbit"}
local uid=0
local function list(qty,gross)
    uid=uid+1
    local p=L:ConfirmedPurchase(op,qty,10000*qty,"item",uid)
    assert(L:Link(p,{auctionID=uid,quantity=qty,buyoutAmount=gross,itemKey={itemID=123},status=0}))
    return p,uid
end
local a,id1=list(1,17900)
local b,id2=list(1,17900)
now=now+600
L:AuctionStatus(id1,"Sold - record proceeds","notification")
L:AuctionStatus(id2,"Sold - record proceeds","notification")
now=now+3600
inbox={{gross=17900,arrived=now},{gross=17900,arrived=now}}
assert(Mail:AutoRecordSales()==2)
assert(a.proceeds==17005 and b.proceeds==17005 and a.soldQty==1 and b.soldQty==1)
assert(a.sales[1].source=="mail" and a.sales[1].auctionID==id1)
assert(Mail:AutoRecordSales()==0 and #Mail:Available()==0)
now=now+100
assert(Mail:AutoRecordSales()==0 and #Mail:Available()==0)
local c,id3=list(1,17900)
local d,id4=list(1,17900)
now=now+600
L:AuctionStatus(id3,"Sold - record proceeds","notification")
L:AuctionStatus(id4,"Sold - record proceeds","notification")
now=now+3600
inbox[#inbox+1]={gross=17900,arrived=now}
assert(Mail:AutoRecordSales()==0 and c.soldQty==0 and d.soldQty==0)
assert(#L:SaleInvoices(c,1)==1)
inbox[#inbox+1]={gross=17900,arrived=now}
frames[2].event()
assert(c.soldQty==1 and d.soldQty==1 and Mail:AutoRecordSales()==0)
now=now+200
local e,id5=list(1,17900)
now=now+120
L:AuctionStatus(id5,"Sold - record proceeds","notification")
now=now+3600
inbox={{gross=17900,arrived=now-7200},{gross=17900,arrived=now,kind="seller_temp_invoice"},
    {gross=18000,arrived=now},{gross=17900,arrived=now,qty=2},
    {gross=17900,arrived=now,cash=17900}}
assert(Mail:AutoRecordSales()==0 and e.soldQty==0)
local f,id6=list(1,20000)
inbox={{gross=20000,arrived=now}}
-- An exact paid invoice establishes an offline sale without an AH event.
assert(Mail:AutoRecordSales()==1 and f.proceeds==19105)
assert(not L:AuctionStatus(id6,"Sold - record proceeds","notification"))
assert(Mail:AutoRecordSales()==0)
-- A manually used invoice remains excluded on the next mailbox update.
inbox={{gross=17900,arrived=now}}
local r=L:SaleInvoices(e,1)[1]
assert(r and r.gross==17900 and r.arrived==now and L:ReconcileAuction(e,id5,r.net,0,1))
Mail:MarkUsed(r)
assert(Mail:IsUsed(r) and #L:SaleInvoices(e,1)==0)
visible=false
for _,row in ipairs(Mail:Available()) do assert(row.id~=r.id) end
print("Paid mailbox imports, identical mail matching, ambiguity, timing, manual deduplication and exact net proceeds passed")

-- Reproduce Open All after login. A saved invoice can be retried after the
-- mail has been removed, without opening the addon or touching the mailbox.
now=now+1000
local offline,offlineID=list(1,27000)
local offline2,offlineID2=list(1,28000)
L:DB().owned={at=now,rows={{id=offlineID,itemID=123,qty=1,buyout=27000},{id=offlineID2,itemID=123,qty=1,buyout=28000}}}
now=now+7200
inbox={{gross=27000,arrived=now-3600},{gross=28000,arrived=now-1800}}
-- MAIL_SHOW can precede MailFrame showing.
frames[2].event(nil,"MAIL_SHOW")
assert(offline.sales[1].observedAt==now-3600 and offline2.sales[1].observedAt==now-1800)
assert(offline.soldQty==1 and offline2.soldQty==1 and offline.proceeds==26105 and offline2.proceeds==27105)
assert(#L:DB().owned.rows==0)
inbox={}
frames[2].event(nil,"MAIL_INBOX_UPDATE")
frames[2].event(nil,"MAIL_CLOSED")
assert(Mail:AutoRecordSales()==0)

-- One of two identical listings sells while offline. Retain the invoice
-- until a refreshed owned-list proves which other auction is still listed.
now=now+1000
local one,oneID=list(1,29000)
local two,twoID=list(1,29000)
now=now+7200
visible=true
inbox={{gross=29000,arrived=now-3600}}
frames[2].event(nil,"MAIL_INBOX_UPDATE")
assert(one.soldQty==0 and two.soldQty==0)
local saved
for _,row in ipairs(Mail:Available()) do if row.gross==29000 then saved=row end end
assert(saved and saved.id)
inbox={}
visible=false
frames[2].event(nil,"MAIL_CLOSED")
assert(Mail:PendingCount()>=1 and not Mail:IsUsed(saved))
-- Simulated reload: the journal is stored in the ledger, not the frame.
assert(loadfile("ForeverFlip/Mail.lua"))("ForeverFlip",FF)
Mail=FF.MailTracker
assert(not Mail:IsUsed(saved))
C_AuctionHouse={GetOwnedAuctions=function() return {{auctionID=twoID,quantity=1,buyoutAmount=29000,itemKey={itemID=123},status=0}} end}
frames[1].event(nil,"OWNED_AUCTIONS_UPDATED")
assert(one.soldQty==1 and two.soldQty==0 and one.proceeds==28105 and Mail:IsUsed(saved))
assert(Mail:AutoRecordSales()==0)
-- A later identical invoice with a distinct arrival is a new sale.
now=now+1000
inbox={{gross=29000,arrived=now}}
visible=true
assert(Mail:AutoRecordSales()==1 and two.soldQty==1 and two.proceeds==28105)
assert(Mail:AutoRecordSales()==0)

-- Do not infer a sale from disappearance, use pending invoices or match
-- an invoice against a cancelled auction.
now=now+2000
local cancelled,cancelID=list(1,31000)
assert(L:AuctionStatus(cancelID,"Cancelled"))
local neverSold=list(1,32000)
inbox={{gross=31000,arrived=now},{gross=32000,kind="seller_temp_invoice",arrived=now}}
assert(Mail:AutoRecordSales()==0 and neverSold.soldQty==0 and cancelled.soldQty==0)
-- A subsequent snapshot still showing an auction blocks auto attribution.
now=now+1000
local live,liveID=list(1,34000)
now=now+600
L:DB().owned={at=now,rows={{id=liveID,itemID=123,qty=1,buyout=34000}}}
inbox={{gross=34000,arrived=now-300}}
assert(Mail:AutoRecordSales()==0 and live.soldQty==0)
-- Delayed mailbox data is captured by polling even if the client doesn't
-- send a new MAIL_INBOX_UPDATE after MAIL_SHOW.
now=now+1000
local delayed=list(1,35000)
local newFrame=frames[#frames]
inbox={}
newFrame.event(nil,"MAIL_SHOW")
inbox={{gross=35000,arrived=now}}
newFrame.OnUpdate(nil,.25)
assert(delayed.soldQty==1)
-- A cached daysLeft value must not create duplicates while polling.
now=now+1000
local static=list(1,37000)
inbox={{gross=37000,arrived=now,daysLeft=30}}
assert(Mail:AutoRecordSales()==1 and static.soldQty==1)
local count=#Mail:Journal().rows
for i=1,10 do
    now=now+10
    newFrame.OnUpdate(nil,.25)
end
assert(#Mail:Journal().rows==count and Mail:AutoRecordSales()==0)
-- A previous-version consumed fingerprint prevents re-import on upgrade.
now=now+1000
local migrated=list(1,36000)
inbox={{gross=36000,arrived=now}}
local old=Mail:ReadInvoices()[1]
local db=L:DB()
db.mailJournal=nil
db.mailUsed={{key=old.key,expires=old.expires}}
assert(Mail:AutoRecordSales()==0 and migrated.soldQty==0)
print("Offline sale recording, Open All, persistent invoice cache, owned refresh, delayed data, legacy deduplication and false-positive guards passed")

-- Deletion must not allow a paid invoice for a forgotten auction to be
-- assigned automatically to another remaining purchase of the same item.
FF.character={}
now=now+1000
local forgotten,forgottenID=list(1,39000)
local retained,retainedID=list(1,39000)
assert(L:DeleteLots({forgotten.id}))
assert(L:IsIgnoredAuction(forgottenID))
now=now+3600
inbox={{gross=39000,arrived=now}}
assert(Mail:AutoRecordSales()==0 and retained.soldQty==0)
-- Once the forgotten listing is known to be cancelled, the exact invoice
-- can belong to the remaining linked listing.
assert(L:AuctionStatus(forgottenID,"Cancelled"))
assert(Mail:AutoRecordSales()==1 and retained.soldQty==1)
assert(L:DeleteLots({retained.id},op.id))
assert(Mail:AutoRecordSales()==0 and #L:Groups()==0)
print("Forgotten listing invoice ambiguity and mail deduplication after deletion passed")

-- Two separate, identical sales, with one letter's gold already taken.
-- The paid seller invoice still contains the exact winning price/cut.
FF.character={}
now=now+1000
local first,firstID=list(1,41000)
local second,secondID=list(1,41000)
now=now+3600
inbox={{gross=41000,arrived=now,cash=0},{gross=41000,arrived=now}}
local f=frames[#frames]
f.event(nil,"MAIL_SHOW")
assert(first.soldQty==1 and second.soldQty==1)
assert(first.proceeds==40105 and second.proceeds==40105)
assert(#Mail:Journal().rows==2)
inbox={{gross=41000,arrived=now,cash=0}}
f.event(nil,"MAIL_INBOX_UPDATE")
inbox={}
f.event(nil,"MAIL_INBOX_UPDATE")
assert(Mail:AutoRecordSales()==0 and #Mail:Journal().rows==2)

-- When the client presents the second identical letter after removing
-- the first (rather than returning both together), don't reuse the first
-- consumed fingerprint. An authoritative empty inbox separates them.
FF.character={}
now=now+1000
local x,xID=list(1,42000)
local y,yID=list(1,42000)
L:AuctionStatus(xID,"Sold - record proceeds","notification")
now=now+3600
f.event(nil,"MAIL_SHOW")
inbox={{gross=42000,arrived=now}}
f.event(nil,"MAIL_INBOX_UPDATE")
assert(x.soldQty==1 and y.soldQty==0)
inbox={}
f.event(nil,"MAIL_INBOX_UPDATE")
assert(Mail:Journal().rows[1].retired)
inbox={{gross=42000,arrived=now}}
f.event(nil,"MAIL_INBOX_UPDATE")
assert(y.soldQty==1 and #Mail:Journal().rows==2)
assert(Mail:AutoRecordSales()==0)

-- Same-price invoices can have different sets of candidate auctions.
-- The complete connected set has an exact assignment, even though
-- the second invoice has two possible matches and the first only one.
FF.character={}
now=now+1000
local older=list(1,43000)
local arrived=now+60
now=now+600
local newer=list(1,43000)
inbox={{gross=43000,arrived=arrived},{gross=43000,arrived=now}}
assert(Mail:AutoRecordSales()==2 and older.soldQty==1 and newer.soldQty==1)
-- A notification delivered after login must not block an earlier paid mail.
FF.character={}
now=now+1000
local late,lateID=list(1,44000)
now=now+7200
L:AuctionStatus(lateID,"Sold - record proceeds","notification")
inbox={{gross=44000,arrived=now-3600}}
assert(Mail:AutoRecordSales()==1 and late.soldQty==1)
-- Missing invoice details survive collection with a reason; no quantity
-- or net proceeds is guessed and no phantom sale is booked.
FF.character={}
now=now+1000
local partial=list(1,45000)
inbox={{gross=45000,arrived=now,noQty=true}}
f.event(nil,"MAIL_INBOX_UPDATE")
assert(partial.soldQty==0 and Mail:PendingCount()==1)
local savedPartial=Mail:Journal().rows[1]
assert(savedPartial.auto==false and savedPartial.reason:find("quantity"))
inbox={}
f.event(nil,"MAIL_INBOX_UPDATE")
f.event(nil,"MAIL_CLOSED")
assert(Mail:PendingCount()==1 and Mail:AutoRecordSales()==0)
assert(not savedPartial.used)

-- Native collection hooks are read-only and installed once. Capture
-- immediately after the normal request, before the simulated removal.
FF.character={}
now=now+1000
local hooked=list(1,46000)
local hooks={}
function TakeInboxMoney() error("addon must not call protected collection") end
function AutoLootMailItem() error("addon must not call protected collection") end
function hooksecurefunc(name,fn) assert(not hooks[name]); hooks[name]=fn end
f.event(nil,"MAIL_SHOW")
assert(hooks.TakeInboxMoney and hooks.AutoLootMailItem)
inbox={{gross=46000,arrived=now}}
hooks.TakeInboxMoney()
inbox={}
f.event(nil,"MAIL_INBOX_UPDATE")
assert(hooked.soldQty==1 and Mail:AutoRecordSales()==0)
print("Identical Open All receipts, cash-already-taken, sequential duplicate fingerprints, asymmetric matching, delayed sales and diagnostic cache passed")

-- Two auctions on a single purchase, only the second receipt arrived.
FF.character={}; visible=true; now=now+1000
local purchase=L:ConfirmedPurchase(op,2,20000,"item",300)
for id,gross in ipairs({40000,22000}) do
    assert(L:Link(purchase,{auctionID=id,quantity=1,buyoutAmount=gross,itemKey={itemID=123},status=0}))
    assert(L:AuctionStatus(id,"Sold - record proceeds"))
end
now=now+600
inbox={{gross=22000,arrived=now,cut=1100}}
assert(#L:SaleInvoices(purchase,1,purchase.auctions[1])==0)
local receipt=L:SaleInvoices(purchase,1,purchase.auctions[2])[1]
assert(receipt and receipt.net==20900 and not L:GroupInvoiceMatches(123,receipt))
assert(not L:ReconcileAuction(purchase,2,0,0,1))
assert(L:SaveManual(123,receipt,function() return L:ReconcileAuction(purchase,2,receipt.net,0,1) end))
assert(Mail:IsUsed(receipt) and purchase.soldQty==1)
assert(L:UndoManual(123) and not L:UndoManual(123))
assert(purchase.soldQty==0 and purchase.auctions[2].status=="Sold - record proceeds")
assert(not Mail:IsUsed(receipt) and Mail:AutoRecordSales()==0)
assert(L:SaleInvoices(purchase,1,purchase.auctions[2])[1]==receipt)
-- Two identical receipts remain distinct on undo.
inbox[2]={gross=22000,arrived=now,cut=1100}
local both=L:SaleInvoices(purchase,1,purchase.auctions[2])
assert(#both==2)
Mail:MarkUsed(both[1])
assert(L:SaveManual(123,both[2],function() return L:ReconcileAuction(purchase,2,20900,0,1) end))
assert(L:UndoManual(123) and Mail:IsUsed(both[1]) and not Mail:IsUsed(both[2]))
assert(#L:DB().mailUsed==1 and L:DB().mailUsed[1].journalID==both[1].id)
-- Undo a split sale together, but never overwrite later automatic changes.
local extra,third=list(1,18000)
assert(L:AuctionStatus(third,"Sold - record proceeds"))
assert(L:SaveManual(123,nil,function() return L:RecordGroupSale(123,3,75000) end))
assert(extra.soldQty==1 and purchase.soldQty==2)
assert(L:UndoManual(123) and extra.soldQty==0 and purchase.soldQty==0)
assert(L:SaveManual(123,nil,function() return L:RecordFee(extra,500) end))
assert(L:ReconcileAuction(extra,third,17100,0,1))
assert(not L:UndoManual(123) and extra.soldQty==1 and extra.lostFees==500)
print("Selected receipt, manual undo, identical mail IDs, split sales and stale undo guards passed")

-- Removed before sold, including a zero-quantity owned row and repeated updates.
FF.character={}
now=now+7200
local pending,auction=list(1,37000)
pending.auctions[1].deposit=100
assert(L:AuctionStatus(auction,"Cancelled") and pending.lostFees==100)
local rows={{auctionID=auction,quantity=0,status=1}}
C_AuctionHouse={GetOwnedAuctions=function() return rows end}
assert(L:SyncOwned(true) and L:SyncOwned(true))
assert(L:GroupByID(123).status=="Sold - awaiting mail")
assert(pending.lostFees==0 and pending.proceeds==0 and #pending.sales==0)
assert(not L:AuctionStatus(auction,"Cancelled"))
now=now+3600
inbox={{gross=37000,arrived=now}}
assert(Mail:AutoRecordSales()==1 and pending.proceeds==36105)
assert(L:SyncOwned(true) and Mail:AutoRecordSales()==0 and L:GroupByID(123).status=="Sold")
local other,otherID=list(1,42000)
assert(L:AuctionStatus(otherID,"Cancelled"))
rows={{auctionID=otherID+100,itemKey={itemID=123},status=1}}
assert(L:SyncOwned(true) and L:GroupByID(123).verifySold and other.soldQty==0)
assert(L:AuctionStatus(otherID,"Sold - record proceeds","notification"))
assert(not other.auctions[1].depositNeedsReview)
print("Sold before mail and unlinked auction tests passed")

local removed,removedID=list(1,43000)
removed.auctions[1].deposit=300
frames[1].event(nil,"AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",1,"removed",removedID)
assert(removed.auctions[1].status=="Unknown - verify" and removed.lostFees==0)
frames[1].event(nil,"AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",4,"sold",removedID)
assert(removed.auctions[1].status=="Sold - record proceeds" and removed.lostFees==0)
