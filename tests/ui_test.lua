-- Lightweight mock of frames. This exercises the wiring, not in-game rendering.
local unpack = unpack or table.unpack
local Frame = {}
Frame.__index = Frame
local function new(kind, name, parent)
    local f = setmetatable({kind=kind,name=name,children={},scripts={},shown=true,enabled=true,w=100,h=100,scale=1}, Frame)
    f:SetParent(parent)
    if name then _G[name]=f end
    return f
end
function Frame:SetParent(p)
    if self.parent == p then return end
    if self.parent then
        for i,v in ipairs(self.parent.children) do
            if v==self then table.remove(self.parent.children,i); break end
        end
    end
    self.parent=p
    if p then table.insert(p.children,self) end
end
function Frame:GetParent() return self.parent end
function Frame:GetChildren() return unpack(self.children) end
function Frame:GetName() return self.name end
function Frame:IsObjectType(k) return self.kind==k end
function Frame:SetSize(w,h) self.w,self.h=w,h end
function Frame:SetWidth(w) self.w=w end
function Frame:SetHeight(h) self.h=h end
function Frame:GetWidth() return self.w end
function Frame:GetHeight() return self.h end
function Frame:GetEffectiveScale() return self.scale end
function Frame:GetLeft() return self.left end
function Frame:GetRight() return self.right end
function Frame:GetBottom() return self.bottom end
function Frame:SetFrameLevel(n) self.level=n end
function Frame:GetFrameLevel() return self.level or 1 end
function Frame:SetPoint(...) self.point={...} end
function Frame:ClearAllPoints() self.point=nil end
function Frame:SetScript(name,func) self.scripts[name]=func end
function Frame:HookScript(name,func)
    local prev=self.scripts[name]
    self.scripts[name]=function(...) if prev then prev(...) end; func(...) end
end
function Frame:Run(name,...) local s=self.scripts[name]; if s then s(self,...) end end
function Frame:Show() if not self.shown then self.shown=true; self:Run("OnShow") end end
function Frame:Hide() if self.shown then self.shown=false; self:Run("OnHide") end end
function Frame:IsShown() return self.shown end
function Frame:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Frame:Enable() if not self.enabled then self.enabled=true; self:Run("OnEnable") end end
function Frame:Disable() if self.enabled then self.enabled=false; self:Run("OnDisable") end end
function Frame:IsEnabled() return self.enabled end
function Frame:SetText(s) self.value=s end
function Frame:GetText() return self.value end
function Frame:SetTexture(t) self.texture=t end
function Frame:SetVertexColor(...) self.vertex={...} end
function Frame:SetScale(s) self.scale=s end
function Frame:CreateFontString() return new("FontString",nil,self) end
function Frame:CreateLine() return new("Line",nil,self) end
function Frame:SetThickness(n) self.thickness=n end
function Frame:SetStartPoint(...) self.start={...} end
function Frame:SetEndPoint(...) self.last={...} end
function Frame:CreateTexture() return new("Texture",nil,self) end
for _,method in ipairs({
    "SetBackdrop","SetBackdropColor","SetBackdropBorderColor","SetJustifyH","SetWordWrap","SetFont",
    "SetTextColor","SetAllPoints","SetFontObject","SetTextInsets","SetAutoFocus","SetMaxLetters",
    "ClearFocus","SetFrameStrata","SetClampedToScreen","SetMovable","EnableMouse","RegisterForDrag",
    "StartMoving","StopMovingOrSizing","SetColorTexture","SetTexCoord","RegisterEvent","SetNormalTexture",
    "SetHighlightTexture","SetShadowOffset","RegisterForClicks",
}) do Frame[method]=function() end end
function Frame:EnableMouseWheel(enabled) self.wheel=enabled end
function Frame:SetOrientation(v) self.orientation=v end
function Frame:SetValueStep(v) self.step=v end
function Frame:SetObeyStepOnDrag(v) self.snap=v end
function Frame:SetThumbTexture(t) self.thumb=t end
function Frame:SetMinMaxValues(a,b) self.min,self.max=a,b end
function Frame:SetValue(v)
    v=math.min(self.max,math.max(self.min,v))
    if self.value~=v then self.value=v; self:Run("OnValueChanged",v) end
end
local itemEvents
function Frame:RegisterEvent(event)
    if event=="ITEM_DATA_LOAD_RESULT" then itemEvents=self end
end
UIParent=new("Frame","UIParent")
function CreateFrame(kind,name,parent) return new(kind,name,parent or UIParent) end
GameTooltip=new("Frame","GameTooltip")
for _,method in ipairs({"SetOwner","AddLine"}) do GameTooltip[method]=function() end end
UISpecialFrames={}
local now=100000
function time() return now end
function GetTime() return 200 end
local shiftDown=false
function IsShiftKeyDown() return shiftDown end
function GetMoney() return 1000000 end

local FF={}
assert(loadfile("ForeverFlip/Market.lua"))("ForeverFlip",FF)
local M=FF.Market
assert(loadfile("ForeverFlip/Demand.lua"))("ForeverFlip",FF)
FF.DemandImport={schema=1,key="EU / Normal / Horde",at=time()-3600,items={
    [1]={sold=80,hours=24,avg=200,sure=70},[2]={sold=1,hours=24,avg=110}
}}
FF.settings={maxSpend=100000,minProfit=0,minROI=5,category="All items",sortKey="flipScore",sortAscending=false}
FF.character={ruleset="Normal"}
FF.market=M.NewMarket()
FF.marketKey="EU / Normal / Horde"
FF.db={minimap={}}
function FF:Print(s) self.message=s end
function FF:ToggleWindow(fromAH) self.fromAH=fromAH end
function FF:GetScanCooldown() return self.cooldown or 0 end
function FF:IsScanning() return self.scanning or false end
function FF:StartScan(mode) self.mode=mode end
function FF:StopScan() self.scanning=false end
local book={}
M.Add(book,1,"Copper Ore",10,1000,123,"Trade Goods",1)
M.Add(book,1,"Copper Ore",30,6000,123,"Trade Goods",1)
M.Add(book,2,"Healing Potion",1,100,456,"Consumables",1)
M.Add(book,2,"Healing Potion",30,6000,456,"Consumables",1)
M.Record(FF.market,book,time(),"all")
assert(loadfile("ForeverFlip/Trading.lua"))("ForeverFlip",FF)
FF.Buy={Start=function(self,r) self.op=r;self.message="Checking live listings..." end}
assert(loadfile("ForeverFlip/UI.lua"))("ForeverFlip",FF)
local U=FF.UI
U:Show()
assert(U.frame:IsShown() and #U.results==2)
assert(U.frame:GetWidth()==1360 and U.frame:GetHeight()==850)
assert(U.frame.ffSkinStyle=="Outer")
U.settingsTab:Run("OnEnter")
assert(U.settingsTab:GetFrameLevel()>U.frame:GetFrameLevel() and #U.settingsTab.ffSkin==9)
assert(U.settingsTab.ffSkinStyle=="ButtonSelected")
U.settingsTab:Run("OnLeave")
assert(U.settingsTab.ffSkinStyle~="ButtonSelected")
assert(U.fullButton.ffSkinStyle=="ButtonGold" and #U.fullButton.ffSkin==9)
U.fullButton:Run("OnMouseDown")
assert(U.fullButton.ffPressed and U.fullButton.ffSkin[1].vertex[1]<0.8)
U.fullButton:Run("OnMouseUp")
assert(not U.fullButton.ffPressed)
assert(U.reviewPanel:GetParent()==U.discover and not U.reviewAction:IsEnabled())
assert(U.rows[1].reviewButton and U.rows[1].reviewButton:GetText()=="Buy")
assert(not U.headerDividers and not U.rows[1].dividers)
assert(not U.roi and #U.columns==6)
assert(U.minSold and U.demandStatus:GetText():find("auctionhouse.tk.gg"))
assert(U.columns[6].key=="flipScore" and U.columns[6].label=="Score")
assert(U.results[1].id==1 and U.results[1].flipScore>=80)
assert(U.rows[1].cells[6]:GetText()==U.results[1].flipScore.."/100")
assert(U.rows[1].scoreLabel:GetText()=="Strong")
assert(not U.bestPicks and FF.settings.sortKey=="flipScore")
assert(U.reviewBuyQty:GetText()=="-")
assert(U.countMetric:GetText()=="2")
assert(U.rows[1].itemName:GetText()~="" and U.rows[1].icon.texture)
assert(not U.categoryButtons and not U.scanButton and U.rows[1]:GetWidth()==983)
FF.settings.categories={Consumables=true}
U:Refresh(true)
assert(#U.results==2 and FF.settings.categories==nil)
U:SortBy("flipScore")
assert(U.results[1].id==2)
local _,riskLabel=FF.Demand.ScorePresentation(U.results[1])
assert(U.rows[1].scoreLabel:GetText()==riskLabel and U.results[1].flipScore<65)
U.rows[1]:Run("OnEnter")
assert(U.tradeTooltip:IsShown() and U.tradeTooltip.quantity:GetText()=="1 units")
assert(U.tradeTooltip.cost:GetText()=="1s")
assert(U.tradeTooltip.outlook:GetText()=="Likely steady")
assert(not U.tradeTooltip.minute and not U.tradeTooltip.hour)
assert(U.tradeTooltip.avg:GetText()=="1s 10c")
assert(not U.tradeTooltip.stockLimit and not U.tradeTooltip.source)
assert(U.tradeTooltip.confirmed:GetText()=="-")
assert(U.tradeTooltip.activity:GetText()=="~1")
assert(#U.tradeTooltip.summary:GetText()<80)
assert(U.tradeTooltip.score:GetText():find(U.rows[1].scoreLabel:GetText()))
local hovered=U.rows[1].result
local t=hovered.scoreBreakdown
shiftDown=true; U.frame:Run("OnUpdate",.01)
assert(not U.tradeTooltip:IsShown() and U.scoreTooltip:IsShown())
assert(U.scoreTooltip.total:GetText():find(hovered.flipScore.."/100",1,true))
assert(#U.scoreTooltip.parts==4 and not U.scoreTooltip.calculation)
for i,part in ipairs(t.components) do
    assert(not U.scoreTooltip.parts[i].formula and #U.scoreTooltip.parts[i].detail:GetText()<80)
    assert(U.scoreTooltip.parts[i].points:GetText()==string.format("%.2f / %g",part.points,part.max))
end
if t.base>t.final then assert(U.scoreTooltip.limit:GetText():find("capped at "..t.final)) end
shiftDown=false; U.frame:Run("OnUpdate",.01)
assert(U.tradeTooltip:IsShown() and not U.scoreTooltip:IsShown())
-- Holding Shift before entering also opens the detail tooltip; leaving
-- or hiding the main window clears the hover state.
U.rows[1]:Run("OnLeave")
shiftDown=true; U.rows[1]:Run("OnEnter")
assert(U.scoreTooltip:IsShown() and not U.tradeTooltip:IsShown())
U.rows[1]:Run("OnLeave")
assert(not U.tradeTooltip:IsShown() and not U.scoreTooltip:IsShown() and not U.hoverRow)
-- Unknown and zero sales use explanatory messages instead of fake factors.
local mock={}
for k,v in pairs(hovered) do mock[k]=v end
mock.id=99999
FF.Demand:Enrich(mock,{levels={}},FF.marketKey,time())
U.rows[1].result=mock; U.rows[1]:Run("OnEnter")
assert(U.scoreTooltip:IsShown() and not U.scoreTooltip.factors:IsShown() and U.scoreTooltip.notice:IsShown())
assert(U.scoreTooltip.total:GetText():find("Unknown",1,true))
mock.id=2; local savedDemand=FF.DemandImport.items[2]
FF.DemandImport.items[2]={sold=0,hours=24,avg=110}
FF.Demand:Enrich(mock,{levels={}},FF.marketKey,time())
U:ShowTradeTooltip(U.rows[1])
assert(U.scoreTooltip.total:GetText():find("0/100",1,true))
assert(U.scoreTooltip.notice:GetText():find("No recent sales"))
FF.DemandImport.items[2]=savedDemand
U.rows[1]:Run("OnLeave"); U.rows[1].result=hovered; shiftDown=false
assert(not U.tradeTooltip:IsShown() and not U.scoreTooltip:IsShown())
U.rows[1].reviewButton:Run("OnClick")
assert(U.reviewPanel:IsShown() and FF.Buy.op.id==2 and U.rows[1].reviewButton.ffSelected)
FF.Buy.observation={available=72,availableCost=7200,budget=5000}
FF.Buy.message="Cheap stock costs more than your max spend / gold."
U:RefreshReview()
assert(U.reviewQty:GetText()=="72 units" and U.reviewBuyQty:GetText()=="0")
assert(U.reviewStatus:GetText():find("max spend") and U.reviewNote:GetText():find("Budget"))
FF.Buy.observation=nil
U:CloseReview()
assert(U.reviewPanel:IsShown() and U.reviewName:GetText()=="Select an item" and not U.reviewAction:IsEnabled())
local id=FF.Ledger:Begin({id=2,name="Healing Potion",icon=456},5,500,"commodity")
local lot=FF.Ledger:Confirm(id)
U.ledgerTab:Run("OnClick")
assert(U.ledgerPanel:IsShown() and not U.discover:IsShown())
assert(U.ledgerRows[1].lot==lot and U.ledgerRows[1].values[3]:GetText()=="5s")
U.ledgerRows[1]:Run("OnClick")
assert(U.ledgerDetail:IsShown() and U.ledgerDetailName:GetText()=="Healing Potion")
assert(U.ledgerOverview:IsShown() and not U.ledgerDetailBody:IsShown())
assert(U.ledgerOverviewBought:GetText()=="5" and U.ledgerOverviewListed:GetText()=="-")
U.ledgerOverviewMore:Run("OnClick")
assert(U.optionsMenu:IsShown() and not U.saleTools:IsShown() and not U.listingTools:IsShown())
assert(not U.ledgerPrevLot:IsShown() and not U.ledgerDeletePurchase:IsShown() and not U.undoManual:IsShown())
assert(U.ledgerDetailBody:IsShown() and not U.ledgerOverview:IsShown())
U.ledgerBackToOverview:Run("OnClick")
assert(U.ledgerOverview:IsShown() and not U.ledgerDetailBody:IsShown())
-- Screenshot regression: two purchases, five posted at 12g each.
local recipe={id=13497,name="Recipe: Greater Arcane Protection Potion",icon=123}
FF.Ledger:ConfirmedPurchase(recipe,1,80000,"item",51)
FF.Ledger:ConfirmedPurchase(recipe,1,80000,"item",52)
local owned={}
for i=1,5 do owned[i]={auctionID=100+i,itemKey={itemID=recipe.id},quantity=1,status=0,buyoutAmount=120000} end
C_AuctionHouse={GetOwnedAuctions=function() return owned end,HasFullOwnedAuctionResults=function() return true end}
FF.Ledger:SyncOwned(true); U:RefreshLedger()
local rr=U.ledgerRows[1]
assert(rr.group.itemID==recipe.id and rr.values[2]:GetText()=="2" and rr.values[3]:GetText()=="16g")
assert(rr.values[5]:GetText()=="5" and rr.values[6]:GetText()=="12g" and rr.values[9]:GetText()=="3 not tracked")
rr:Run("OnClick")
assert(U.ledgerOverviewAdd:IsShown() and U.ledgerOverviewAdd:GetText()=="Add 3 missing items")
U.ledgerOverviewAdd:Run("OnClick")
assert(U.addPurchasePanel:IsShown() and U.addPurchaseQty:GetText()=="3")
U.addPurchaseCost:SetText("24g")
U.addPurchaseSave:Run("OnClick")
assert(not U.addPurchasePanel:IsShown())
assert(rr.values[2]:GetText()=="5" and rr.values[3]:GetText()=="40g" and rr.values[9]:GetText()=="Listed")
assert(U.ledgerOverviewBought:GetText()=="5" and U.ledgerOverviewListed:GetText()=="5")
assert(U.ledgerOverviewCost:GetText()=="40g" and U.ledgerOverviewPrice:GetText()=="12g")
assert(U.ledgerOverviewExpected:GetText()=="+17g" and U.ledgerOverviewEarned:GetText()=="+0s")
assert(not U.ledgerOverviewAdd:IsShown() and U.ledgerOverview:IsShown() and not U.ledgerDetailBody:IsShown())
now=now+1
local withRecipe={[1]=book[1],[2]=book[2]}
M.Add(withRecipe,recipe.id,recipe.name,1,100000,123,"Recipes")
M.Add(withRecipe,recipe.id,recipe.name,5,600000,123,"Recipes")
assert(M.Record(FF.market,withRecipe,now,"all"))
U:Refresh(true)
assert(rr.values[9]:GetText()=="Undercut")
assert(U.ledgerOverviewWatch:GetText()=="Undercut")
assert(U.ledgerOverviewMarket:GetText()=="10g | 0m ago")
assert(U.ledgerOverviewNewPrice:GetText()=="9g 99s 99c")
assert(U.ledgerOverviewRelist:GetText()=="+7g 49s 95c")
assert(U.ledgerCancelCost:GetText()=="Unknown" and U.relistLabel:GetText()=="Profit before deposit")
for id=101,105 do local _,a=FF.Ledger:FindAuction(id); a.deposit=1000 end
U:RefreshLedger()
assert(U.ledgerCancelCost:GetText()=="50s" and U.ledgerOverviewRelist:GetText()=="+6g 99s 95c")
assert(U.relistLabel:GetText()=="Profit after relisting")
U.ledgerOverviewMore:Run("OnClick")
U.manageSale:Run("OnClick")
assert(U.saleTools:IsShown() and not U.listingTools:IsShown())
assert(not U.ledgerRecordSale:IsEnabled())
U.ledgerRecordSale:Run("OnClick")
assert(FF.Ledger:GroupByID(recipe.id).sold==0)
U.ledgerProceeds:SetText("11"); U.ledgerProceeds:Run("OnTextChanged")
assert(U.ledgerRecordSale:IsEnabled())
U.ledgerFees:SetText("1"); U.ledgerAuctionNav:Run("OnClick")
assert(U.ledgerProceeds:GetText()=="" and U.ledgerFees:GetText()=="" and not U.ledgerRecordSale:IsEnabled())
U.ledgerProceeds:SetText("11"); U.ledgerRecordSale:Run("OnClick")
assert(FF.Ledger:GroupByID(recipe.id).profit==30000)
U.saleBack:Run("OnClick")
assert(U.undoManual:IsShown())
U.undoManual:Run("OnClick")
assert(FF.Ledger:GroupByID(recipe.id).sold==0 and FF.Ledger:GroupByID(recipe.id).owned.qty==5)
U.manageSale:Run("OnClick")
U.ledgerFees:SetText("1"); U.ledgerRecordFee:Run("OnClick")
assert(FF.Ledger:GroupByID(recipe.id).lostFees==10000)
U.saleBack:Run("OnClick")
assert(U.undoManual:IsShown())
U.undoManual:Run("OnClick")
assert(FF.Ledger:GroupByID(recipe.id).lostFees==0)
U.ledgerBackToOverview:Run("OnClick")
-- Record one confirmed sale from the group without touching purchase/auction navigation.
FF.Ledger:AuctionStatus(101,"Sold - record proceeds")
U:RefreshLedger()
assert(rr.values[9]:GetText():find("mail pending") and rr.values[4]:GetText()=="1")
U.ledgerOverviewSale:Run("OnClick")
assert(U.groupSalePanel:IsShown() and not U.groupSaleSave:IsEnabled())
U.groupSaleQty:SetText("1"); U.groupSaleIncome:SetText("11g 40s")
U.groupSaleIncome:Run("OnTextChanged")
assert(U.groupSaleSave:IsEnabled())
U.groupSaleSave:Run("OnClick")
assert(not U.groupSalePanel:IsShown() and U.ledgerOverviewSold:GetText()=="1")
assert(U.ledgerOverviewEarned:GetText()=="+3g 40s")
U.discoverTab:Run("OnClick")
assert(U.discover:IsShown() and not U.ledgerPanel:IsShown())
U:Refresh(true)
U:SortBy("flipScore")
assert(#U.results==3 and U.results[1].id==1 and U.results[2].overLimit) -- already holding enough potions: review, not hidden
assert(U.rows[2].reviewButton:GetText()=="Review" and U.scanScope:GetText()=="2 need quantity review")
assert(U.rows[2].scoreLabel:GetText()=="High risk")
FF.DemandImport.items[2]={sold=100,hours=24,avg=110,sure=90}
U:Refresh(true)
assert(#U.results==3)
U:SortBy("name")
assert(U.results[1].id==1)
U:SortBy("name")
assert(U.results[1].id==recipe.id)
U.budget:SetText("1g 25s")
U.profit:SetText("10s")
assert(U:Apply() and FF.settings.maxSpend==12500 and FF.settings.minProfit==1000)
FF.cooldown=585
U:UpdateScanButton()
assert(U.fullButton:GetText()=="Full scan in 9:45" and not U.fullButton:IsEnabled())
FF.cooldown=0
U:UpdateScanButton()
assert(U.fullButton:IsEnabled() and U.fullButton:GetText()=="Full scan")
U.fullButton:Run("OnClick")
assert(FF.mode=="full")
FF.scanning=true
U:UpdateScanButton()
assert(U.fullButton:GetText()=="Stop scan")
U.fullButton:Run("OnClick")
assert(not FF.scanning)
-- Remove either a specific purchase or the whole item group, but only
-- after clicking the separate confirmation button.
local removable={id=123456,name="Test deletion"}
local removeFirst=FF.Ledger:ConfirmedPurchase(removable,2,2000,"item",2000)
local removeSecond=FF.Ledger:ConfirmedPurchase(removable,1,1000,"item",2001)
U.ledgerTab:Run("OnClick")
assert(U.ledgerRows[1].group.itemID==removable.id)
U.ledgerRows[1]:Run("OnClick")
U.ledgerDeleteGroup:Run("OnClick")
assert(U.ledgerDeletePanel:IsShown() and U.ledgerDeleteConfirm:GetText()=="Delete flip")
assert(FF.Ledger:GroupByID(removable.id).qty==3)
U.ledgerDeleteCancel:Run("OnClick")
assert(not U.ledgerDeletePanel:IsShown() and FF.Ledger:GroupByID(removable.id).qty==3)
U.ledgerOverviewMore:Run("OnClick")
U.ledgerDeletePurchase:Run("OnClick")
assert(U.ledgerDeletePanel:IsShown() and U.ledgerDeleteConfirm:GetText()=="Delete purchase")
U.ledgerDeleteConfirm:Run("OnClick")
assert(not U.ledgerDetail:IsShown() and FF.Ledger:GroupByID(removable.id).qty==removeFirst.qty)
U.ledgerRows[1]:Run("OnClick")
U.ledgerDeleteGroup:Run("OnClick")
U.ledgerDeleteConfirm:Run("OnClick")
assert(not FF.Ledger:GroupByID(removable.id) and FF.Ledger:GroupByID(recipe.id))
assert(not U.ledgerDetail:IsShown() and not U.ledgerDeletePanel:IsShown())
U.frame:Hide()
assert(not U.tradeTooltip:IsShown())
print("UI mock tests passed")

AuctionHouseFrame=CreateFrame("Frame","AuctionHouseFrame",UIParent)
AuctionHouseFrame.right=800
AuctionHouseFrame.bottom=100
AuctionHouseFrame.w=800
AuctionHouseFrame.scale=0.8
local mc=CreateFrame("Button",nil,AuctionHouseFrame)
mc:SetText("Mastercraft")
mc.left=700
mc.bottom=108
mc.h=22
mc.scale=0.8
Minimap=CreateFrame("Frame","Minimap",UIParent)
assert(loadfile("ForeverFlip/Launchers.lua"))("ForeverFlip",FF)
local L=FF.Launchers
L:RefreshAuction()
assert(L.auctionButton:GetParent()==AuctionHouseFrame)
assert(L.auctionButton.point[1]=="BOTTOMRIGHT" and L.auctionButton.point[5]>0)
L.auctionButton:Run("OnClick")
assert(FF.fromAH==true)
mc.bottom=75
L:RefreshAuction()
assert(L.auctionButton.point[1]=="TOPRIGHT")
AuctionHouseFrame:Hide()
L:RefreshAuction()
assert(not L.auctionButton:IsShown())
L:RefreshMinimap()
local b=L.minimapButton
assert(b:GetParent()==Minimap and b:IsShown())
local collector=CreateFrame("Frame","OneForAllMinimapCollectorBar",UIParent)
collector:Hide()
b:SetParent(collector)
b:Hide()
L:RefreshMinimap()
assert(not b:IsShown())
collector:Show()
L:RefreshMinimap()
assert(b:IsVisible() and b:GetParent()==collector)
print("Launcher mock tests passed")

-- Recover a first purchase after reposting it. Use the actual cost, never
-- the new listing's buyout. Existing or pending purchases block a second save.
local fish=123456
C_Item={GetItemNameByID=function(id) if id==fish then return "Spinefin Halibut" end end}
owned={{auctionID=450,itemKey={itemID=fish},quantity=6,status=0,buyoutAmount=5626}}
assert(FF.Ledger:SyncOwned(true))
U:SwitchTab("ledger")
U.recoverPurchase:Run("OnClick")
assert(U.recovery:IsShown() and U.recoveryItem:GetText()==tostring(fish))
assert(U.recoveryQty:GetText()=="6" and U.recoveryCost:GetText()=="")
U.recoveryCost:SetText("19s 98c")
local pending=FF.Ledger:Begin({id=fish,name="Spinefin Halibut"},6,1998,"commodity")
U.recoverySave:Run("OnClick")
assert(U.recovery:IsShown() and not FF.Ledger:GroupByID(fish))
FF.Ledger:Fail(pending,false)
U.recoverySave:Run("OnClick")
local recovered=FF.Ledger:GroupByID(fish)
assert(recovered.qty==6 and recovered.cost==1998 and recovered.owned.qty==6 and recovered.missing==0)
assert(FF.Ledger:FindAuction(450)==recovered.lots[1] and not U.recovery:IsShown())
U.recoverPurchase:Run("OnClick")
U.recoveryItem:SetText(tostring(fish)); U.recoveryQty:SetText("6"); U.recoveryCost:SetText("19s 98c")
U.recoverySave:Run("OnClick")
assert(FF.Ledger:GroupByID(fish).qty==6 and U.recovery:IsShown())
print("First purchase recovered from active listing, duplicate and pending guards passed")
-- Forever reports 5626 copper per fish on a six-unit owned listing.
local ledger=FF.Ledger
local fishGroup=ledger:GroupByID(fish)
assert(fishGroup.owned.min==5626 and fishGroup.owned.gross==33756)
assert(fishGroup.lots[1].auctions[1].buyout==33756)
assert(owned[1].buyoutAmount==5626)
U.recovery:Hide()
U:OpenLedgerGroup(fishGroup)
assert(U.ledgerOverviewPrice:GetText()=="56s 26c")
local function scanFish(low,showOwn)
    local book={}
    if low then M.Add(book,fish,"Fish",1,low,1,"Trade Goods") end
    if showOwn then M.Add(book,fish,"Fish",6,33756,1,"Trade Goods") end
    assert(M.Record(FF.market,book,now,"all"))
    return ledger:GroupByID(fish).watch
end
now=now+1
assert(scanFish(nil,true).label=="At market price")
now=now+1
assert(scanFish(333,false).label=="Rescan item")
now=now+1
assert(scanFish(5625,true).label=="Undercut")
-- New listing at the same price invalidates the previously valid low.
now=now+1
owned[2]={auctionID=451,itemKey={itemID=fish},quantity=6,status=0,buyoutAmount=5800}
ledger:SyncOwned(true); U:RefreshLedger()
U.ledgerOverviewMore:Run("OnClick")
U.manageListing:Run("OnClick")
assert(U.listingTools:IsShown() and not U.saleTools:IsShown())
U.ledgerCandidate:Run("OnClick")
assert(U.displayedListing.id==451 and U.ledgerLink:GetText()=="Replace link")
owned[2].buyoutAmount=5626
U.ledgerLink:Run("OnClick")
assert(ledger:FindAuction(450) and not ledger:FindAuction(451))
U:RefreshLedger()
owned[1],owned[2]=owned[2],owned[1]
U.ledgerLink:Run("OnClick")
assert(ledger:FindAuction(451) and not ledger:FindAuction(450))
local switched=ledger:GroupByID(fish)
assert(switched.owned.qty==6 and switched.cost==1998 and switched.watch.label=="Rescan item")
assert(ledger:Exposure()[fish]==12)
owned[2].buyoutAmount=4000
ledger:SyncOwned(true)
assert(ledger:GroupByID(fish).owned.min==5626)
-- Select the second of two separate listings when recovering a new purchase.
FF.character={}
ledger:SyncOwned(true)
U.recoverPurchase:Run("OnClick")
assert(U.recoveryQty:GetText()=="6" and U.recoveryInfo:GetText():find("#450"))
U.recoveryNext:Run("OnClick")
assert(U.recoveryInfo:GetText():find("#451") and U.recoveryInfo:GetText():find("56s 26c"))
U.recoveryCost:SetText("19s 98c")
U.recoverySave:Run("OnClick")
assert(ledger:FindAuction(451) and not ledger:FindAuction(450))
assert(ledger:GroupByID(fish).owned.gross==33756)
print("Six fish, exact unit price, stale and fresh undercuts, listing selection and replacement passed")

now=now+1
assert(scanFish(4000,true).label=="At market price")
local before=ledger:GroupByID(fish)
assert(before.owned.min==5626 and before.owned.max==5626)
assert(before.expectedListedProfit== (5626-282)*6-1998)
local _,linked=ledger:FindAuction(451)
assert(not ledger:ChooseListing(before.lots[1],{id=450,itemID=fish,qty=6,buyout=24000,marketKey="wrong market",replaceID=451}))
assert(ledger:ReconcileAuction(before.lots[1],451,5344,0,1))
assert(#ledger:Candidates(before.lots[1],linked)==0)
assert(not ledger:ChooseListing(before.lots[1],{id=450,itemID=fish,qty=6,buyout=24000,marketKey=FF.marketKey,replaceID=451}))
assert(ledger:FindAuction(451))
print("Own cheaper auction, fee calculation and partial-sale replacement guards passed")

-- Route replaces the scan count. A vendor sale requires explicit confirmation.
FF.character={}; FF.market=M.NewMarket()
FF.settings.categories={["Trade Goods"]=true}
FF.settings.minProfit=1; FF.settings.minSold=0; FF.settings.maxSpend=99999
FF.settings.sortKey="flipScore"; FF.settings.sortAscending=false
C_Item.GetItemInfo=function(id)
    if id==12 then return "Stone",nil,nil,nil,nil,nil,nil,20,nil,nil,150 end
end
local mixed={}
M.Add(mixed,12,"Stone",3,300,1,"Trade Goods")
M.Add(mixed,1,"Copper",1,100,1,"Trade Goods")
M.Add(mixed,1,"Copper",3,600,1,"Trade Goods")
now=now+1;M.Record(FF.market,mixed,now,"all")
U:SwitchTab("discover"); U:Refresh(true)
assert(U.rows[1].detail:GetText()=="VENDOR  |  Trade Goods")
assert(U.rows[2].detail:GetText()=="AH  |  Trade Goods")
U.rows[1]:Run("OnEnter")
assert(U.tradeTooltip.itemMeta:GetText():find("VENDOR") and U.tradeTooltip.net:GetText()=="+1s 50c")
U.rows[1]:Run("OnLeave")
local vlot=ledger:ConfirmedPurchase(U.results[1],3,300,"commodity")
U:SwitchTab("ledger")
assert(U.ledgerRows[1].date:GetText():find("VENDOR"))
U.ledgerRows[1]:Run("OnClick")
assert(U.vendorSaleButton:IsShown() and U.ledgerOverviewExpected:GetText()=="+1s 50c")
U.vendorSaleButton:Run("OnClick")
assert(U.vendorSaleQty:GetText()=="3" and vlot.soldQty==0)
U.vendorSaleQty:SetText("2"); U.vendorSaleQty:Run("OnTextChanged")
assert(U.vendorSaleTotal:GetText()=="3s received")
U.vendorSave:Run("OnClick")
assert(vlot.soldQty==2 and ledger:Realized(vlot)==100 and not U.vendorSalePanel:IsShown())
U.vendorSaleButton:Run("OnClick"); U.vendorSave:Run("OnClick")
assert(ledger:Realized(vlot)==150 and not U.vendorSaleButton:IsShown())
print("Vendor and AH route labels, expected and realized NPC profit passed")

U:SwitchTab("discover")
assert(U.rows[1].pastProfit:IsShown() and not U.rows[2].pastProfit:IsShown())
U.rows[1]:Run("OnEnter")
assert(U.tradeTooltip.history:GetText()=="My Flips   |   3 sold   |   +1s 50c net")
assert(ledger:UndoManual(12))
U:RefreshLedger()
assert(U.tradeTooltip.history:GetText()=="My Flips   |   2 sold   |   +1s net")
local loss=ledger:ConfirmedPurchase({id=12,name="Stone"},1,200,"item")
assert(ledger:RecordSale(loss,1,100,0))
U:RefreshLedger()
assert(not U.rows[1].pastProfit:IsShown() and not U.tradeTooltip.history:IsShown())
U.rows[1]:Run("OnLeave")
local ahLot=ledger:ConfirmedPurchase({id=1,name="Copper"},2,200,"commodity")
assert(ledger:RecordSale(ahLot,1,180,10))
U:RefreshLedger()
assert(U.rows[2].pastProfit:IsShown())
U:SortBy("name")
assert(U.rows[1].result.id==1 and U.rows[1].pastProfit:IsShown() and not U.rows[2].pastProfit:IsShown())
U.rows[1]:Run("OnEnter")
assert(U.tradeTooltip.history:GetText():find("+70c net",1,true))
U.rows[1]:Run("OnLeave")
print("Realized profit badges, fees, undo, partial sales and reused rows passed")

-- A late item load must not reshuffle the scrolled list or start a cache reload loop.
FF.character={}; FF.market=M.NewMarket()
FF.settings.sortKey="flipScore"; FF.settings.sortAscending=false
local available,book,requests={},{},0
C_Item.GetItemInfo=function(id)
    if available[id] then return "Stone "..id,nil,nil,nil,nil,nil,nil,20,nil,nil,available[id] end
end
C_Item.RequestLoadItemDataByID=function() requests=requests+1 end
for id=201,210 do
    M.Add(book,id,"Stone "..id,1,100,123,"Trade Goods")
    if id<210 then available[id]=200 end
end
now=now+1; M.Record(FF.market,book,now,"all"); U:Refresh(true)
assert(#U.results==9 and M.vendorPending[210])
U.rows[1]:Run("OnMouseWheel",-1)
assert(U.page==1 and U.rows[1].result.id==203)
available[208]=nil
available[210]=500
itemEvents:Run("OnEvent","ITEM_DATA_LOAD_RESULT",210,true)
available[210]=nil
local before=requests
U.frame:Run("OnUpdate",2)
assert(U.page==1 and U.rows[1].result.id==203 and #U.results==9)
U.rows[1]:Run("OnMouseWheel",1)
U.frame:Run("OnUpdate",2)
assert(#U.results==10 and U.rows[1].result.id==210 and not U.vendorDirty)
U.rows[1]:Run("OnMouseWheel",-1)
assert(U.rows[6].result.id==208 and U.rows[6].result.vendor)
assert(requests==before)
U:Refresh(false)
assert(#U.results==10)
available[208]=0
itemEvents:Run("OnEvent","ITEM_DATA_LOAD_RESULT",208,true)
U.rows[1]:Run("OnMouseWheel",1); U.frame:Run("OnUpdate",2)
assert(#U.results==9)
now=now+1; M.Record(FF.market,book,now,"all"); U:Refresh(true)
assert(#U.results==8)
print("Stable vendor paging, late load, temporary eviction, zero price and fresh snapshot passed")

-- Cross both 50-entry boundaries, hover, drag and select a recycled row.
local many={}
for id=301,403 do
    M.Add(many,id,"Test "..id,1,100,123,"Trade Goods")
    available[id]=200
    ledger:ConfirmedPurchase({id=id,name="Test "..id},1,100,"item")
end
now=now+1; M.Record(FF.market,many,now,"all"); U:Refresh(true)
assert(U.pageLabel:GetText()=="1 / 3" and not U.prevButton:IsEnabled())
assert(U.discoverScroll:IsShown() and U.discoverScroll.limit==43)
U.rows[1]:Run("OnEnter")
U.rows[1]:Run("OnMouseWheel",-1)
assert(U.rows[1].result.id==304 and U.tradeTooltip.itemName:GetText()=="Test 304")
U.rows[1]:Run("OnLeave")
U.rows[1].reviewButton:Run("OnMouseWheel",-1)
assert(U.rows[1].result.id==307)
U.discoverScroll:SetValue(43)
assert(U.rows[7].result.id==350)
U.nextButton:Run("OnClick")
assert(U.rows[1].result.id==351 and U.pageLabel:GetText()=="2 / 3")
U.discoverScroll:SetValue(43)
assert(U.rows[7].result.id==400)
U.nextButton:Run("OnClick")
assert(U.rows[1].result.id==401 and not U.rows[4]:IsShown() and not U.discoverScroll:IsShown())
assert(not U.nextButton:IsEnabled() and U.pageLabel:GetText()=="3 / 3")
U.prevButton:Run("OnClick")
U:SortBy("name")
assert(U.page==1 and U.discoverScroll.offset==0)
U:SwitchTab("ledger")
assert(U.ledgerPageLabel:GetText()=="1 / 3" and not U.ledgerPrev:IsEnabled())
U.ledgerRows[1]:Run("OnMouseWheel",-1)
assert(U.ledgerRows[1].lot==U.ledgerEntries[4].p)
U.ledgerScroll:SetValue(43)
assert(U.ledgerRows[7].lot==U.ledgerEntries[50].p)
U.ledgerNext:Run("OnClick")
assert(U.ledgerRows[1].lot==U.ledgerEntries[51].p and U.ledgerScroll.offset==0)
U.ledgerRows[2]:Run("OnMouseWheel",-1)
U.ledgerRows[2]:Run("OnClick")
assert(U.ledgerSelected==U.ledgerEntries[55].p)
U.ledgerDetail:Hide()
U:RefreshLedger()
assert(U.ledgerScroll.offset==3)
U.ledgerNext:Run("OnClick")
assert(not U.ledgerScroll:IsShown() and not U.ledgerNext:IsEnabled() and not U.ledgerRows[4]:IsShown())
FF.character={}
U:RefreshLedger()
assert(U.ledgerPageLabel:GetText()=="1 / 1" and not U.ledgerRows[1]:IsShown())
print("Scrolling, page boundaries, hover, ledger selections and page clamping passed")

-- Profit uses realized cost, including uneven lots, partial sales and fees.
local lot=ledger:ConfirmedPurchase({id=890,name="Profit test"},3,101,"commodity")
assert(ledger:RecordSale(lot,1,80,2))
now=now+8*86400
assert(ledger:RecordSale(lot,2,100,0))
assert(ledger:RecordFee(lot,40))
local period=ledger:ProfitSeries(now,7)
assert(period.total==-8 and period.qty==2)
local all=ledger:ProfitSeries(now)
assert(all.total==37 and all.total==ledger:Stats().realized)
U.profitTab:Run("OnClick")
assert(U.profitPanel:IsShown() and not U.ledgerPanel:IsShown() and not U.discover:IsShown())
assert(U.profitMode=="Daily" and not U.plot.lines[1])
assert(#all==9 and all[1].change==45 and all[8].change==0 and all[9].change==-8)
assert(U.plot.dots[30].day.change==-8 and not U.plot.dots[29].mark:IsShown())
assert(U.profitAll:GetText()=="+37c")
U.profitModes.Cumulative:Run("OnClick")
assert(U.profitTotal:GetText()=="+37c" and U.plot.lines[30]:IsShown())
U.periodButtons[7]:Run("OnClick")
assert(U.profitTotal:GetText()=="-8c" and not U.plot.lines[8]:IsShown())
U.periodButtons[0]:Run("OnClick")
assert(U.profitTotal:GetText()==U.profitAll:GetText())
assert(U.plot.dots[9].day.value==37)
U.profitModes.Daily:Run("OnClick")
assert(not U.plot.lines[1]:IsShown() and U.plot.dots[9].day.change==-8)
now=now+70*86400;U:RefreshProfit()
assert(U.older:IsShown() and not U.newer:IsEnabled())
U.older:Run("OnClick")
assert(U.plot.dots[1].day.change==45 and U.newer:IsEnabled())
U.newer:Run("OnClick")
now=now-70*86400;U:RefreshProfit()
U.minimize:Run("OnClick")
assert(not U.frame:IsShown() and U.restore:IsShown())
U.restore:Run("OnClick")
assert(U.frame:IsShown() and U.currentTab=="profit" and not U.restore:IsShown())
U:SwitchTab("discover")
local reviewBook={}
M.Add(reviewBook,1,"Copper",2,200,1,"Trade Goods")
M.Add(reviewBook,1,"Copper",30,6000,1,"Trade Goods")
now=now+1
FF.DemandImport.at=now
FF.DemandImport.items[1]={sold=240,hours=24,avg=200,sure=200,sure1=7}
M.Record(FF.market,reviewBook,now,"all")
U.budget:SetText("10g");U.profit:SetText("1c");U.maxQty:SetText("70")
assert(U:Apply() and U.results[1].units==2)
U.rows[1]:Run("OnEnter")
assert(U.tradeTooltip.activity:GetText()=="~240")
assert(U.tradeTooltip.confirmed:GetText()=="200" and U.tradeTooltip.scanHour:GetText()=="-")
U.rows[1]:Run("OnLeave")
FF.market.scanFills={[1]={{start=now-900,finish=now,qty=3},{start=now-7200,finish=now-6000,qty=4}}}
U.rows[1]:Run("OnEnter")
assert(U.tradeTooltip.confirmed:GetText()=="200" and U.tradeTooltip.scanHour:GetText()=="3")
U.rows[1]:Run("OnLeave")
local savedImport=FF.DemandImport
FF.DemandImport=nil
U.rows[1]:Run("OnEnter")
assert(U.tradeTooltip.confirmed:GetText()=="-" and U.tradeTooltip.scanHour:GetText()=="3")
FF.DemandImport=savedImport
FF.market.scanFills=nil
U.rows[1]:Run("OnLeave")
local op=U.results[1]
local live={{qty=70,total=7000},{qty=30,total=6000}}
local plan=assert(FF.Trading.Plan(op,live,FF.settings,GetMoney()))
U:LiveReview(op,live,plan)
assert(U.results[1].units==70 and U.results[1].net==plan.net and U.results[1].cost==7000)
U.maxQty:SetText("69");assert(U:Apply() and #U.results==0)
U.maxQty:SetText("0");assert(U:Apply() and U.results[1].units==70)
U:LiveReview(op,{},nil);U:Refresh(false)
assert(#U.results==0 and reviewBook[1].levels[100]==2)
now=now+1;M.Record(FF.market,reviewBook,now,"all");U:Refresh(true)
assert(U.results[1].units==2)
print("Profit periods, fees, minimize, sales rates, live review and quantity filter passed")

-- A relisted commodity can be visible even when the buy event was missed.
do
    FF.character={}
    U:SwitchTab("ledger")
    local op={id=12808,name="Essence of Undeath"}
    local id=ledger:Begin(op,13,39000,"commodity")
    local pending=ledger:DB().pending[id]
    local row={auctionID=9191,itemKey={itemID=op.id},quantity=13,status=0,buyoutAmount=5626}
    owned={row}
    assert(ledger:SyncOwned(true) and not ledger:PendingListing(pending))
    ledger:Fail(id,true)
    local duplicate=ledger:Begin(op,13,40000,"commodity")
    assert(not ledger:PendingListing(pending))
    ledger:Fail(duplicate,false)
    owned[2]={auctionID=9192,itemKey=row.itemKey,quantity=13,status=0,buyoutAmount=5626}
    assert(ledger:SyncOwned(true) and not ledger:PendingListing(pending))
    owned[2]=nil
    assert(ledger:SyncOwned(true))
    U:RefreshLedger()
    local r=U.ledgerRows[1]
    assert(r.values[5]:GetText()=="13" and r.values[6]:GetText()=="56s 26c")
    assert(r.values[9]:GetText()=="Verify purchase" and not ledger:GroupByID(op.id))
    r:Run("OnClick")
    assert(U.pendingConfirm:GetText()=="Confirm purchase & link")
    row.buyoutAmount=5627
    U.pendingConfirm:Run("OnClick")
    assert(ledger:DB().pending[id]==pending and not ledger:FindAuction(9191))
    assert(U.pendingHint:GetText():find("56s 27c"))
    U.pendingConfirm:Run("OnClick")
    local lot,auction=ledger:FindAuction(9191)
    assert(lot==pending and lot.cost==39000 and lot.qty==13 and auction.buyout==5627*13)
    assert(ledger:Stats().pending==0 and not ledger:Confirm(id) and #ledger:DB().lots==1)
    assert(U.ledgerOverviewListed:GetText()=="13" and not U.pendingBody:IsShown())
    print("Pending purchase, duplicate listings, repricing and exact listing link passed")
end

do
    local lot,auction=ledger:FindAuction(9191)
    auction.deposit=1300
    assert(ledger:AuctionStatus(9191,"Cancelled"))
    owned={}
    U:RefreshLedger()
    assert(U.ledgerRows[1].values[8]:GetText()=="-13s")
    assert(U.ledgerOverviewEarned:GetText()=="-13s")
    assert(U.ledgerOverviewLost:GetText()=="13s")
    assert(ledger:Link(lot,{auctionID=9192,itemKey={itemID=lot.itemID},quantity=13,status=0,buyoutAmount=42000}))
    assert(ledger:AuctionStatus(9192,"Cancelled"))
    U:RefreshLedger()
    assert(U.ledgerRows[1].values[8]:GetText()=="-13s *")
    assert(U.ledgerOverviewLost:GetText()=="13s + ?")
end
