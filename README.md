# ForeverFlip

An experimental Auction House flip finder for World of Warcraft: Forever, covering multiple item categories with local price history.

**Version 0.9.0-alpha** adds daily profit bars, a cumulative line view and resale searches across up to five complete price tiers. Discover now accounts for the time since the last sale at import, weighted competition, falling prices and recent partial fills.

ForeverFlip tracks posting deposits while a purchase awaits verification. A confirmed cancellation deducts the known lost deposit once. A native cancel request paired with a removal for the same auction within 10 seconds also qualifies. A request or removal alone does not. **Fee unknown** or an asterisk beside profit flags a missing fee. Open the flip and check **Lost fees**.

- **Minimize** returns to the underlying game window. Click the small **ForeverFlip** button at the top to resume.
- **Max quantity** hides AH and vendor plans above your limit. Zero or blank disables the filter. Review rechecks complete live listings and updates or removes the row until a new full scan. Incomplete searches leave the row intact.
- **Profit** shows realized net profit for this character over 7 days, 30 days or all recorded history. **Daily** shows a green bar for a gain and a red bar for a loss. Empty dates remain on the axis. **Cumulative** starts at zero for the selected period and tracks the running total. Both views use local calendar dates, including today, based on when the ledger recorded each sale or fee. Hover for daily net and units sold. All time shows up to 60 dates per page with Older and Newer controls. The summary always includes all-time profit. Purchases are charged as units sell. Undoing or deleting an entry updates the graph.
- **Confirmed sold (24h)** shows the provider’s raw high-confidence count, with coverage in parentheses for incomplete days.
- **Scan sales (1h)** counts likely partial purchases observed between consecutive Full Scans within the last 60 minutes. A dash means no qualifying observation. It does not imply zero market activity. The count is never extrapolated and works without an API import.
- Scans at least 5 minutes apart within the hour must show one stack from the same identifiable seller at the same lowest unit price shrinking before possible expiry. The remaining time band cannot increase. The count is capped by both the drop at that price and the total supply drop. Ambiguous stacks, the current character, gear and missing timing data are excluded. There is no persistent auction ID, so a cancellation followed by a similar listing can still look like a sale. These observations can increase the demand score but never add to confirmed sales or personal income.
- **Est. sold / day** shows the original daily sales estimate alongside the confirmed daily count and local hourly observations. Fast estimates show **Uncertain** when confirmation is weak, data is over 12 hours old or no sale was reported during the last six hours of imported data.
- **Possibly sold** is a separate local estimate. The entire cheapest price tier must disappear before its earliest plausible expiry, with lower total supply and no cheaper replacement. The count is capped by the net supply drop. This requires usable time bands and comparable scans or a complete live check. A cancellation can look the same. These units never increase imported totals, Score or My Flips income.

Discover and My Flips support scrolling. Each page contains up to 50 entries. Use the mouse wheel to move three rows at a time or drag the gold scrollbar. Prev and Next switch pages. The indicator shows the current page and total pages.

Discover keeps vendor offers stable while browsing. Discover remembers confirmed vendor prices for the current scan if item data temporarily becomes unavailable. Late arrivals update the list at the top of page one once hovering and purchase checks have finished. Buying and recording a vendor sale still require a live price.

Discover shows **Past profit** for profitable items. Hover over the row to see the number of units sold and total realized net profit for that item on this character. The marker uses the current My Flips history across AH and vendor sales, including recorded losses and fees. Pending mail and estimated resale values do not count. Neither the score nor the sort order changes.

Buy and Review wait for the Auction House when it is busy. Each price check can retry the search once after 12 seconds without progress. Additional listings extend the wait up to 60 seconds per phase. A matching response and a complete price list are required. The addon reuses a matching search started by the native panel when detected. You still confirm every purchase in WoW.

Full scan sits above a wider Discover list. Both tables use subtle column dividers. More options separates **Manage listing** from **Sale or fee**.

A linked auction marked sold appears as **Sold - awaiting mail**. Sold counts include these units. Profit and sale income update once a paid invoice matches or you record the actual amount manually. **AH sale - verify** means an unlinked sale of the same item needs checking. Refresh listings on the Auctions tab to update older entries.

## Vendor flips

The line below each item shows **VENDOR** or **AH** and the category. A VENDOR offer uses the NPC sell price reported by the game. It takes precedence if both routes qualify. Vendor flips sort first by descending Score without a numeric AH score. Budget, available gold and minimum total profit still apply. Min sold/day only applies to AH resales.

Full scan can find a single listing or multiple commodity price levels below the NPC price. Confirmed item auctions are bought one at a time. The live check revalidates the payout, price and quantity. Unavailable or zero payouts are skipped. Always check the native buy total and the actual merchant offer.

After buying, collect your mail and sell the items yourself to an NPC. Open **My Flips → item → Sold to vendor**, check the quantity and payout, then **Confirm sale**. This records a sale without AH fees. It never sells items for you. Partial sales work and **More options → Undo last entry** can reverse a mistaken entry in the same session. For mixed stock, unlisted vendor purchases are allocated first, oldest first. Only confirm amounts you actually received.

## Auction linking

Open Auctions and refresh listings after upgrading to replace cached prices. Then run **Full scan**. **Rescan item** means the quote predates your current listing or cannot confirm your price level.

For an existing purchase, open **My Flips → More options**. Choose the purchase if there is more than one, then open **Manage listing**. Use **Next auction** to switch between linked auctions. **Next listing** cycles through active candidates by auction ID, quantity, unit price and total. **Link listing** adds a link, **Use listing** confirms an existing link and **Replace link** replaces an unsold link. Only linked auctions contribute to that item's tracked price once a listing is explicitly chosen. These controls do not post, cancel or reprice anything in WoW.

If a purchase is missing, check **My Flips** for an unconfirmed request first. Use **Refresh listings** at the AH. If one unlinked listing matches the item and quantity, click **Verify purchase**, check the original total paid and the listing price, then choose **Confirm purchase & link**. A listing does not prove a purchase. If no match is shown, verify delivery and cost before choosing **I verified the purchase**. For a missing first purchase, open Auctions, **Refresh listings**, then **Add purchase**. Cycle through individual untracked listings with **Next listing** or enter the item ID. Verify the name and quantity, then enter the original total paid including units such as `1g 5s`. Owned quantities are suggestions only. If a purchase already exists, use its **More options** menu instead.


## My Flips

- Bare sale amounts and fees use gold. Type `25s` for silver or `2g 50s` for mixed amounts. Blank optional fees mean no extra charge. Sales and standalone manual fees require positive amounts. Switching auctions clears the form.
- **More options → Undo last entry** reverses the most recent manual sale or fee for this item during this session. A split sale is reversed together. Further changes to the item's purchases or listings can prevent undo. The original receipt becomes available for manual review and will not be automatically reapplied. Undo does not affect the actual auction house or mailbox.
- **Last scan** is green for less than 15 minutes, amber from 15 minutes and red from 30 minutes. This is the age of the latest scan.

- To remove an item group, open the row in **My Flips**, click **Delete flip**, and confirm. To remove just one purchase from that group, use **More options**, navigate to the correct purchase, and click **Delete purchase**. Deletion permanently removes the selected purchase(s), sales, and realized profit from the ledger, and immediately updates totals. It never cancels AH listings, takes mail, changes bags, or refunds gold. Known deleted listing/purchase IDs and minimal mail-matching markers are retained to prevent automatic re-import or incorrect relinking; physical owned listings still count for purchase-risk calculations. Pending purchase requests can be discarded separately after verification.
- Click an item to see all its purchases together: number bought/listed/sold, total spent, average buy price, listing price, actual profit earned and estimated profit if all remaining units sell. The estimate uses the actual listed buyouts minus the AH fee and remaining purchase cost; it is hidden for missing purchase costs or partially listed stock. **Record sale** opens a simple quantity and received-gold form; the player confirms actual proceeds, and the ledger allocates them across matching purchase lots, prioritizing server-confirmed sold auctions. The form refuses active listings that cannot be matched to a sale. Use sale mail to fill a unique matching invoice, or enter the real amount manually. **More options** contains the individual auction/purchase linking, lost fees and other advanced corrections. Existing data are preserved.
- Open the native Auctions tab or use **Refresh listings** to load the actual owned auctions. **Listed** shows the active quantity and **Listed each** shows buyout price per unit (a range if prices differ). The snapshot time is displayed. Until you explicitly select a listing, the summary may include stock of the same item acquired outside ForeverFlip.
- Native buyout and commodity confirmation hooks observe purchases of items already being flipped, even after the ForeverFlip buy review closes. A purchase is added only when matching server confirmation arrives; item buyout IDs are deduplicated. No protected buy call is made.
- Missing old purchases cannot be reconstructed from current listings. If more units are listed than the recorded remaining purchases, click the item and **Add missing items**, then enter the actual total paid for the extra units. No cost is invented. Owned auction IDs are linked to matching recorded lots oldest-first when quantities fit; auctions that span purchase lots remain visible in the summary but cannot be auto-linked to a single lot. Paid sale invoices are recorded automatically only when reliably matched; uncertain cases require confirmation.
- The minimum return percentage and Return column have been removed. Max spend, minimum gold profit and minimum sales/day remain; old min-return settings are ignored.
- My Flips now compares your listing price with the lowest asking price from the latest usable market scan. **Undercut** means all currently recorded listings for that item are priced above the scanned low; **At market price** is a price match, not proof of a sale. Mixed listing prices are shown separately. Open an item for the scanned low, age, status, suggested new price and estimated profit if all remaining stock is repriced. For fully listed tracked stock, the estimate deducts the deposit lost on cancellation. If any deposit is unknown, the estimate is labeled **Profit before deposit**. Projected costs do not change realized profit. Nothing is cancelled or relisted automatically. Run **Refresh listings** and **Full scan** to refresh the two snapshots. Comparisons older than 30 minutes or from a different selected market are not presented as current, and missing/ambiguous/gear prices do not create alerts.

## Sales speed (optional, Windows)

1. Install the entire inner `ForeverFlip` folder, including `DemandData.lua`, `Update Demand.cmd` and `UpdateDemand.ps1`, into your AddOns folder.
2. With the game closed, double-click **Update Demand.cmd** in the installed folder. Press Enter for EU / Normal / Horde, or select your market. No account or API key is needed. If Windows blocks the downloaded script, review its contents and use file Properties > Unblock on the script if you trust it; no global execution-policy change is needed.
3. Restart WoW. Discover ranks by **Score (0-100)**, highest first. Each score is labeled Strong (80+), Promising (65-79), Caution (40-64), High risk (0-39), or Unknown when data is insufficient. Hover to see confirmed daily sales and hourly scan observations, recent average sale price and the main risk factor. Set **Min sold / day** to exclude items without sufficient recent sales estimates, or use 0 to include unknown demand (large positions require explicit review). Click a column heading to change the sort order.
4. Repeat the updater when needed (at most once per hour; data older than 24h is not used). It replaces only the external dataset for the selected market, not your scans or flip ledger. Switching markets requires updating for the new market. Normal/PvP EU/US are supported; RP mapping is not confirmed, so external demand is disabled there.

The updater requests the market overview once and skips individual item histories. The game makes no web requests.

External data: [auctionhouse.tk.gg/data](https://auctionhouse.tk.gg/data/). The public API compares hourly auction snapshots; sales are a mix of inferred and confirmed units, and non-commodity sales are inferred only. The addon requires at least 18 hours of comparable observations, extrapolates units to 24h, and distinguishes missing data from zero observed sales. Gear variants are not scored. Market time is an illustrative volume-based estimate, not the expected time of an individual sale, and is omitted when suggested price materially exceeds recent estimated sale price. The safety score is a relative heuristic, not a probability. It weighs demand and competition (40%), conservative profit buffer after AH fee (25%), recent price stability and realism (20%), and quality of sales evidence (15%). There is no gold-share term or higher-price-tier bonus. The available gold and max-spend budget still limit the actual purchase. Unknown sales data is sorted after scored items. This data does not supply or override live purchase prices.

## Score breakdown (Shift)

Hover over a Discover item and hold **Shift** to show points earned in each of four groups and a short explanation. Release Shift to return to the overview. The detailed view is generated by the actual scoring pass, not an independent estimate.

- **Demand & competition (40 points):** workload = planned units + tracked held units + 25% of weighted competing units. Count listings in full through 105% of the proposed sell price. Their weight drops linearly to half at 110% and then to zero at 120%. Days = workload / estimated market sales per day. Points = 40 / (1 + days) plus up to five points from likely partial fills in the last hour (5 × observed units / planned units, capped at five). The category stays capped at 40 and all risk ceilings still apply. The estimated speed uses the same workload; this is market turnover, not a personal sale-time prediction.
- **Profit margin (25 points):** conservative sale price = lower of proposed price and recent average, when available. Subtract the 5% AH fee (rounded up per item) and the unit purchase cost. Divide net profit per unit by unit cost. Points = 25 × clamp(net return / 18%, 0, 1). The margin measures price-drop tolerance, not absolute gold profit; minimum profit is still a separate filter.
- **Price stability (20 points):** compare prior cheapest asks from the last 3 days. Spread = highest / lowest - 1; stability = clamp(1 - spread / 65%, 0, 1). History confidence = min(scans / 5, 1) × min(hours spanned / 6, 1). Blend stability with a neutral 50% baseline using that confidence; without history use 50%. The proposed price does not earn extra points for fitting the average. A price above the recent average instead limits this factor to clamp(1 - 3 × premium, 0, 1) (50% if no average). Points = 20 × the lower of the blended history value and price-fit limit.
- **Sales data reliability (15 points):** up to 4 points for observation hours / 24, 4 for observed units / 15, 4 for confirmed units / observed units (zero if inferred-only or unknown), and 3 for freshness = 1 - age in hours / 24. All four ratios are clamped to 0–1.

Sum the four factors and round to the nearest integer. The lowest applicable ceiling wins. Shift shows the binding limit when it reduces the score. No detected sales gives 0. Missing usable data gives Unknown.

| Risk | Score ceiling |
| --- | --- |
| Confirmed share of observed sales | 0% or unknown → 69, above 0% to below 10% → 74, 10% to below 25% → 79, 25% to below 50% → 89 |
| Spread over at least five observations spanning at least six hours | ≥20% → 89, ≥35% → 79, ≥50% → 69 |
| ROI after AH fee | <3% → 59, <5% → 69, <10% → 79 |
| Price risk | Loss or break-even at recent average → 15, suggested price over 25% above average → 25, missing average → 49 |
| Sales sample | Over 12 hours old → 49, fewer than three sales → 59 |
| Time from last known sale to import | ≥2h → 89, ≥4h → 79, ≥6h → 59, >12h → 39 |
| Scan age | Over two hours → 59, over eight hours → 39 |
| Above recommended quantity | 39 |


## Smart buy quantities

Discover and the live buy guard now use the same conservative position-sizing rule. With adequate recent sale evidence, the initial recommended position is 25% of estimated total market sales per day; with weaker, mostly inferred, missing-average or older evidence it is 10%. The same weighted competition reduces the target further. Three days or more of nearby market supply sets the recommended position to zero. The limit is rounded down (at least one unit for positive demand without excessive competition). No observed sales means a recommended position of zero. With no usable data the fallback recommendation is three units.

The addon subtracts your remaining tracked purchases (or current owned listing quantity, whichever is greater) plus unresolved purchase requests. Untracked bag inventory is not counted. The gold budget, minimum-profit filter and complete-price-tier checks also apply. Discover keeps otherwise eligible complete price tiers visible and marks amounts above the recommendation as High risk (known scores capped at 39; unknown demand remains unrated). Their row button changes to Review, not direct Buy. The number requiring quantity review is shown; the tooltip shows the recommended quantity. Live checks prefer a genuinely profitable complete tier within the recommendation, falling back to a larger profitable plan only for explicit review. The live recommended cap never exceeds the scan recommendation, and a risky plan cannot move to the native panel without a separate review click. Further increase in risk, cost or quantity or a lower resale estimate invalidates that approval. Actual budget, price, minimum-profit and minimum sales filters remain hard limits, and WoW confirmation is required. These are conservative heuristics, not an estimate of your personal share of market sales.

**Price correction:** grouped non-stackable auctions are priced per individual listing, not per displayed availability group. The live plan shows the whole profitable tier but selects one actual item at the verified buyout for native confirmation. Ambiguous stackable item rows are skipped. Existing targeted snapshots and related price history from prior versions are discarded once; unaffected full scans and the My Flips ledger are retained.




## Install on Windows

1. On GitHub, choose **Code → Download ZIP** and extract the archive.
2. Open the extracted repository folder (usually ForeverFlip-main).
3. Copy the inner **ForeverFlip** folder containing ForeverFlip.toc into your WoW Forever AddOns folder, usually:
   `World of Warcraft\_forever_\Interface\AddOns\ForeverFlip\`
4. Check the final paths: `AddOns\ForeverFlip\ForeverFlip.toc`, `Market.lua`, `Trading.lua`, `Buy.lua`, `UI.lua`, `Scanner.lua`, `Launchers.lua` must be together, with the bundled `Art/Theme/` textures. Keep the entire inner ForeverFlip folder intact.
5. Restart WoW completely for a new addon folder. Enable ForeverFlip in the AddOns menu if needed.

If the addon is marked out of date, send the result of `/run print(GetBuildInfo())`. The current TOC includes 16001 and 16002; support for those builds has not been verified in-game yet.

## First test

1. Log in and open a regular faction auctioneer. Click **ForeverFlip** in the Auction House (beside Mastercraft when space permits, otherwise in the upper-right header), or the coin icon on the minimap / your OneForAll button collector. `/fflip` and `/foreverflip` still work.
2. Select your ruleset (**Normal**, **PvP**, or **RP**) in ForeverFlip's **Settings** once per character, then click **Full scan**. The client hides realm names, so they are not used; the selected ruleset, client region and faction keep separate histories. If region is unavailable, the history stays character-local. Data from the previous realm-key format is retained but not merged automatically.
3. Wait for the scan to finish. Adjust maximum spend, minimum profit or minimum daily sales and click **Apply filters** to update the list immediately.
4. Hover over a row to see the illustrated interface's purchase/sale plan: estimated net gold profit, quantity, buy each, total cost, suggested sell each, next price with supporting quantity, and recent AH activity. Click a row to review the plan on the right, or click Buy to check live listings and automatically prepare the ordinary WoW buy panel. ForeverFlip never calls protected purchase functions. Verify the native quote and explicitly confirm only the matching quantity and total.
5. Repeat full scans after the server's full-scan cooldown (typically 15 minutes). Repeated complete price-book observations are required for an activity estimate. Log out normally or use /reload so SavedVariables can be written. Restart and check that the history remains.

For errors, run `/console scriptErrors 1` then `/reload`. Send a screenshot of the error, the scan status and `/run print(GetBuildInfo())`.

## Updating from earlier versions

Exit WoW or log out normally first to save your settings. Replace the old addon folder with the new inner ForeverFlip folder, keeping the WTF folder untouched. Open the game again. Select your ruleset once to initialize your market. The native minimap button has the name ForeverFlipMinimapButton and a visible FF label, specifically for minimap-frame collectors such as OneForAll - Forever. The auction launcher is parented to the actual auction window and uses its scale. It appears just left of Mastercraft when that position is within the bottom bar; otherwise it falls back to the upper-right header so it does not cover the AH tabs. The ForeverFlip window is drawn above the launcher. If OneForAll 6.17.0 has collected the minimap button but hidden it, ForeverFlip restores its own button when the collector opens, without modifying OneForAll. Both launchers are independent of the market scanner. If missing, open the Auction House and type /fflip debug: it prints frame names, visibility, parents and any launcher errors. External collector behavior still needs in-game testing.

## Buy a flip

1. Open a regular faction auctioneer and stop any active scan. Click **Buy** on a candidate row to check complete live listings and prepare the native WoW buy panel. Clicking the row instead opens the optional review.
2. ForeverFlip recalculates quantity, exact cost, price ceiling, comparison price and estimated margin. The original scan unit-price ceiling, sale estimate, current max spend, available gold and profit filters remain bounds. Quantity and total cost are recalculated from the complete live price book. If fewer cheap items remain (for example 37 becomes 23), the plan shrinks; if more cheap stock appears, the plan can grow within the current budget, with explicit confirmation in the native UI. It can select a cheaper complete tier if that is independently profitable against the first unbought price tier. If no complete profitable tier fits the budget, the plan stops and the review shows live units at/below the scan price and zero buy quantity.
3. The native panel is opened and a second fresh item search performed. For commodities the addon fills the verified quantity through the native non-purchasing selection control and checks that the displayed total equals the plan. For indivisible item auctions it selects one exact verified stack, where supported. The small Buy check panel shows the exact expected quantity and cost.
4. The player **must** use WoW's own Buy and confirmation controls. The 0.6.0 direct purchase call was blocked by the live Forever client (ADDON_ACTION_BLOCKED); this version never invokes StartCommoditiesPurchase, ConfirmCommoditiesPurchase or PlaceBid. It does not simulate clicks or bypass protection.
5. The addon monitors matching commodity price quotes when the native dialog is open. If quantity or cost changes, it attempts to cancel the server reservation and warns the player to cancel the native dialog. If no profitable stock remains, it clears the prepared quantity when possible. The client can deny cancellation, and the addon cannot guarantee an atomic per-unit cap in the native UI: **never confirm a different quantity, higher total, or any quote marked unsafe**. Resale profit is an estimate, not guaranteed. Manual item buyouts require checking the exact stack and buyout.
6. Only a matching success event with an identified, verified quote or auction stack is recorded automatically in My Flips. Any uncertain purchase must be checked manually. Gear variants remain manual.

The native handoff and quote cancellation are tested in mocks; actual native UI behavior, pricing races and event delivery require in-game testing. If native controls do not match the verified plan, abandon the purchase. Avoid using other auction addon searches while the check is active.

## My Flips

- Bare sale amounts and fees use gold. Type `25s` for silver or `2g 50s` for mixed amounts. Blank optional fees mean no extra charge. Sales and standalone manual fees require positive amounts. Switching auctions clears the form.
- **More options → Undo last entry** reverses the most recent manual sale or fee for this item during this session. A split sale is reversed together. Further changes to the item's purchases or listings can prevent undo. The original receipt becomes available for manual review and will not be automatically reapplied. Undo does not affect the actual auction house or mailbox.
- **Last scan** is green for less than 15 minutes, amber from 15 minutes and red from 30 minutes. This is the age of the latest scan.

- Confirmed buy lots, quantity, total cost, sold quantity, actual net proceeds, realized P/L, open inventory cost and status are stored separately per character.
- After posting from the normal Auction House, open its Auctions tab or use Refresh listings. Matching active listings are linked to tracked purchases when sufficient tracked quantity exists. **More options → Manage listing** allows manual linking if needed. The ledger monitors exact auction IDs for available sold, cancelled and expired notifications. A missing auction is not treated as sold.
- Open your mailbox and allow it to load before using Open All. ForeverFlip captures paid seller receipts immediately, on inbox updates, around native collection requests (read-only secure hooks), and periodically while the mailbox is open. It preserves a valid paid receipt even if the attached gold was just collected but the seller invoice still exposes the unambiguous winning bid and fee. Incomplete seller receipts are also saved for review rather than silently discarded. Captured receipts are saved per character and survive collection, closing the mailbox and normal logout/reload. Identical receipts are a multiset; a complete inbox update showing removal separates a later identical receipt from an already-recorded one. A unique matching linked auction can be reconciled even if the sale notification was delayed until login. Matching requires item name, exact quantity, total sale price, verified net proceeds (excluding returned deposit), plausible timing and no conflicting records. Connected sets with a complete matching assignment can be reconciled even when candidate lists differ; explicit sold links can resolve an otherwise ambiguous set. A fresh owned-auction snapshot can resolve remaining uncertainty. Opening My Flips or receiving updated auction information retries saved mail. An absent auction alone is never treated as proof of a sale. Unknown or conflicting invoices remain available for manual review, and missing linked purchases are never invented. Type **/fflip mail** to see saved/recorded receipts and exact reasons for unmatched ones. The mailbox is read-only: the addon never takes attachments. Approximate fingerprints and multiset matching prevent repeated imports, including after reload and upgrading older saved data. The API does not expose a stable mail ID, so indistinguishable invoices never observed or separated by a complete update and mail removed before the first readable snapshot may still need manual recording. Mail already collected before this version cannot be reconstructed if it was never saved. Live compatibility and timing still need in-game verification.
- Partial sales and returned/relisted inventory remain open. For newly posted tracked auctions, ForeverFlip observes the native deposit quote and matches it to a confirmed auction ID and owned listing. Active or successfully sold listings do not incur a lost-deposit charge. A confirmed cancellation or expiry deducts the known lost deposit once; relisting uses a new auction ID and deposit without changing the original purchase cost. Missing or ambiguous quotes/events are not guessed; older listings and unverified outcomes may need manual review. For a known partial return, the addon only prorates when native quotes establish an exact per-unit deposit. My Flips shows lost fees, profit earned, additional profit if remaining listings sell, and the total projected profit. Use **More options → Sale or fee → Record fee only** to enter an unknown actual lost deposit on its returned auction. Mark returned is a manual bookkeeping action; it does not cancel an auction. This observes native posting only, never posts or cancels an auction. Native event timing and availability require in-game verification.
- Purchases made outside ForeverFlip are not automatically attributed to flips. A linked listing's state is tracked when the client emits an identifiable event; offline or ambiguous outcomes need manual reconciliation.

## What the alpha does

- Manual full scans via C_AuctionHouse.ReplicateItems. No scan if the AH is closed. A local countdown mirrors the documented full-scan throttle of about 15 minutes. A request to an already-throttled server may still have to time out. Applying filters uses the saved snapshot immediately and does not request another scan.
- Saves price levels for supported categories and a limited seven-day history (up to 64 observations per item), separated by client region, chosen ruleset and faction. An older trade-goods-only scan remains usable until the next successful full scan.
- Categories: Trade Goods, Consumables, Weapons, Armor, Containers, Ammo, Recipes, Quest Items and Miscellaneous. Equipment is included only when the item link identifies a plain, unmodified version; links with unknown/modified variants are excluded from price comparisons. AH activity is not estimated for gear because link coverage can vary.
- The redesigned native window follows the approved merchant concept: dimensional brass and dark jade button textures with normal, hover, pressed and disabled states, textured frames, inset inputs, gold emblem icons, summary cards, sortable results with in-game item icons, and a dedicated purchase review panel. Discover and My Flips share the same design. The natural window size is 1360×850 with proportional scaling on smaller screens. Item tooltips use a custom purchase/sale/market layout without modifying the game's global tooltip styles.
- Compares purchases clearing the first one to five complete price tiers. Each tier must be profitable after fees. Prefers plans within the recommended quantity, then higher net profit. The buy column shows the maximum unit price for a mixed purchase. Suggested sell price is one copper below the next tier, capped at the median previous cheapest price once three or more prior samples span at least two hours. If both the last 24 hours and the older history have at least three samples and the recent median is lower, it can further reduce the target. When a recent, same-market demand import has sufficient coverage and a positive estimated average sale price, that average is another ceiling for the sell price and profit estimate. The live purchase check reapplies these bounds. This can hide otherwise plausible opportunities; the estimated average is not a guaranteed sale price. Without that history, gaps above twice the buy price and comparison tiers with fewer than two units or fewer than one quarter of the intended purchase quantity are excluded to avoid implausible outliers.
- For AH resales, calculates estimated total net profit after the standard faction Auction House fee of 5%. The neutral Blackwater auction house is not supported. Future lost deposits, auction competition and unsold stock are not included in Discover estimates. Known lost fees on tracked flips are included in realized profit in My Flips. Unit buy prices are rounded up to whole copper, making cost estimates conservative.
- Filters by minimum total estimated profit, maximum quantity and maximum total spend per flip. Gold/silver fields accept flexible entries like 1g 25s or 50s. The quantity filter is separate from the suggested purchase size used for risk assessment. A candidate is only shown when the full cheapest tier is within the spend limit and available gold; buying a fraction would not clear that tier. Opportunities are ranked by safety score by default; click a column heading to change the sort order.
- Tracks visible listing reductions per price level and extrapolates recent observed intervals into AH activity/day and activity/hour only after at least two valid intervals totaling 30 minutes. Intervals longer than two hours or shorter than five minutes are ignored. These are **activity proxies, not verified sales**: cancellations, expiration, repricing, new listings and changes between scans can skew them substantially.
- Items have game-client icons and names, loaded by ID when necessary even from old snapshots. First-scan opportunities are labelled Early estimate. Check live prices; neither displayed profits nor activity estimates are guaranteed.
- If data is unreadable or incomplete, the scan is discarded rather than writing misleading history.

## Roadmap

- Use live client feedback to confirm the scanner and TOC.
- Improve the market reference and validate measured activity.
- Investigate external player-sourced auctionhouse.fyi data via a permitted companion/import workflow (the addon itself cannot call web APIs).
- Verify purchase events and ownership reconciliation in the live client; improve safe mailbox reconciliation and automatic listing attribution without guessing.
- Validate the risk score against actual completed sales over time.

## Tests

Deposit tracking and fee reversal: `lua5.1 tests/deposits_test.lua`.
Multi-tier discovery, score rules and local calendar dates across DST changes: `TZ=Europe/Stockholm lua5.1 tests/discovery_daily_test.lua`.

Pure market calculations: `lua5.1 tests/market_test.lua` (from the repo root).
Mocked UI and launcher wiring: `lua5.1 tests/ui_test.lua`.
Legacy targeted query tests (module no longer loaded): `lua5.1 tests/targeted_test.lua`.
Mocked native purchase handoff and ledger guard: `lua5.1 tests/trading_test.lua`.
Mocked paid-sale mailbox matching and deduplication: `lua5.1 tests/mail_test.lua`.
Demand and estimated resale price ceilings: `lua5.1 tests/demand_test.lua`.
Exact scores and risk deductions: `lua5.1 tests/score_breakdown_test.lua`.
Position sizing and market watch: `lua5.1 tests/smart_watch_test.lua`.
These tests also run with texlua (Lua 5.3). The mocks cover multiple categories, sorting, filters, the custom tooltip, the full scan button, launcher positioning/visibility, browse pagination, category-scoped queries, complete item/commodity price levels and cancellation, shrinking or growing quantities, budget bounds, live stock on rejection, native selection/total verification, quote cancellation, absence of protected purchase calls, duplicate/unrelated purchase events, partial sales, linked cancellations and realized P/L. They do not reproduce the live client, actual rendering, OneForAll internals or server throttling.

## Original visual assets

The approved original generated UI concept is saved as `Design/Concept.jpg`. It is an illustrative design reference, not a live game screenshot; the example values in it are not used by the addon. `scripts/build_theme.py` extracts and prepares its text-free design elements (Pillow required only to rebuild assets) as the bundled power-of-two, uncompressed TGA files in `ForeverFlip/Art/Theme/`.

The native Lua UI uses nine-slice textured frames and buttons to preserve the illustrated corners, bevels and shadows while adapting to differently sized controls. Item icons, labels, prices, filters and review contents remain dynamic native widgets. The bundled original `Art/Merchant.tga` from the preceding design is retained but no longer used by the main window. The actual texture and font rendering still needs verification in the Forever client; there is no runtime network dependency.

## Privacy

SavedVariables are local; no networking or seller identity collection. This repository contains source code only. No account-specific market information is uploaded.
