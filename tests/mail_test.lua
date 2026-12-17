local now=1000000
function time() return now end
local frames={}
function CreateFrame()
    local f={}
    function f:RegisterEvent() end
    function f:SetScript(_,fn) self.event=fn end
    frames[#frames+1]=f
    return f
end
local visible=true
MailFrame={IsShown=function() return visible end}
local inbox={}
function GetInboxNumItems() return #inbox end
function GetInboxInvoiceInfo(i)
    local r=inbox[i]
    return r.kind or "seller",r.name or "Rabbit",nil,r.gross,r.gross,r.deposit or 100,r.cut or 895,0,nil,nil,r.qty or 1
end
function GetInboxHeaderInfo(i)
    local r=inbox[i]
    return nil,nil,"Auction House",nil,r.cash or (r.gross-(r.cut or 895)+(r.deposit or 100)),0,30+(r.arrived-now)/86400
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
assert(Mail:AutoRecordSales()==0 and f.soldQty==0)
L:AuctionStatus(id6,"Sold - record proceeds","notification")
assert(Mail:AutoRecordSales()==1 and f.proceeds==19105)
-- A manually used invoice remains excluded on the next mailbox update.
inbox={{gross=17900,arrived=now}}
local r=L:SaleInvoices(e,1)[1]
assert(r and L:ReconcileAuction(e,id5,r.net,0,1))
Mail:MarkUsed(r)
assert(Mail:IsUsed(r) and #L:SaleInvoices({name="Rabbit",qty=1,soldQty=0})==0)
visible=false
assert(#Mail:Available()==0)
print("Paid mailbox imports, identical mail matching, ambiguity, timing, manual deduplication and exact net proceeds passed")
