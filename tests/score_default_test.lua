-- Upgrade saved settings without discarding market history or My Flips.
local frame
function CreateFrame()
    frame={scripts={}}
    function frame:RegisterEvent() end
    function frame:SetScript(name,func) self.scripts[name]=func end
    return frame
end
SlashCmdList={}
local FF={UI={}}
assert(loadfile("ForeverFlip/Market.lua"))("ForeverFlip",FF)
local savedLatest={at=95000,scope="all",book={}}
local ledger={lots={{itemID=12,qty=5,cost=500}}}
ForeverFlipDB={schema=7,settings={sortKey="net",sortAscending=true,minSold=5,minProfit=1000},markets={test={latest=savedLatest,history={}}}}
ForeverFlipCharacterDB={schema=7,ruleset="Normal",ledger=ledger}
assert(loadfile("ForeverFlip/Scanner.lua"))("ForeverFlip",FF)
frame.scripts.OnEvent(frame,"ADDON_LOADED","ForeverFlip")
assert(FF.settings.sortKey=="flipScore" and FF.settings.sortAscending==false)
assert(FF.settings.minSold==5 and FF.settings.minProfit==1000)
assert(FF.db.markets.test.latest==savedLatest and FF.character.ledger==ledger)
-- If the player deliberately clicks a different heading, preserve it until
-- they select Score again. New installs and upgrades start score-first.
FF.settings.sortKey="cost"; FF.settings.sortAscending=true
frame.scripts.OnEvent(frame,"ADDON_LOADED","ForeverFlip")
assert(FF.settings.sortKey=="cost" and FF.settings.sortAscending)
print("Score-first default and preservation of existing market data and ledger passed")
