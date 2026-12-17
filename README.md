# ForeverFlip

An experimental Auction House flip finder for World of Warcraft: Forever, covering multiple item categories with local price history.

**Version 0.7.5-alpha — automatic matching of paid sale mail to tracked auctions, plus more conservative resale estimates based on recent market sales.** All purchases require native WoW confirmation. No background purchases.


## My Flips

- Click an item to see all its purchases together: number bought/listed/sold, total spent, average buy price, listing price, actual profit earned and estimated profit if all remaining units sell. The estimate uses the actual listed buyouts minus the AH fee and remaining purchase cost; it is hidden for missing purchase costs or partially listed stock. **Record sale** opens a simple quantity and received-gold form; the player confirms actual proceeds, and the ledger allocates them across matching purchase lots, prioritizing server-confirmed sold auctions. The form refuses active listings that cannot be matched to a sale. Use sale mail to fill a unique matching invoice, or enter the real amount manually. **More options** contains the individual auction/purchase linking, lost fees and other advanced corrections. Existing data are preserved.
- Open the native Auctions tab or use **Refresh listings** to load the actual owned auctions. **Listed** shows the active quantity and **Listed each** shows buyout price per unit (a range if prices differ). The snapshot time is displayed. The listings may include stock of the same item acquired outside ForeverFlip.
- Native buyout and commodity confirmation hooks observe purchases of items already being flipped, even after the ForeverFlip buy review closes. A purchase is added only when matching server confirmation arrives; item buyout IDs are deduplicated. No protected buy call is made.
- Missing old purchases cannot be reconstructed from current listings. If more units are listed than the recorded remaining purchases, click the item and **Add missing items**, then enter the actual total paid for the extra units. No cost is invented. Owned auction IDs are linked to matching recorded lots oldest-first when quantities fit; auctions that span purchase lots remain visible in the summary but cannot be auto-linked to a single lot. Mail proceeds still require confirmation before they affect realized profit.
- The minimum return percentage and Return column have been removed. Max spend, minimum gold profit and minimum sales/day remain; old min-return settings are ignored.

## Sales speed (optional, Windows)

1. Install the entire inner `ForeverFlip` folder, including `DemandData.lua`, `Update Demand.cmd` and `UpdateDemand.ps1`, into your AddOns folder.
2. With the game closed, double-click **Update Demand.cmd** in the installed folder. Press Enter for EU / Normal / Horde, or select your market. No account or API key is needed. If Windows blocks the downloaded script, review its contents and use file Properties > Unblock on the script if you trust it; no global execution-policy change is needed.
3. Restart WoW. Discover ranks by **Score (0-100)**, highest first. Each score is labeled Strong (80+), Promising (65-79), Caution (40-64), High risk (0-39), or Unknown when data is insufficient. Hover to see estimated daily sales, recent average sale price and the main risk factor. Set **Min sold / day** to exclude items without sufficient recent sales estimates, or use 0 to include unknowns. Click a column heading to change the sort order.
4. Repeat the updater when needed (at most once per hour; data older than 24h is not used). It replaces only the external dataset for the selected market, not your scans or flip ledger. Switching markets requires updating for the new market. Normal/PvP EU/US are supported; RP mapping is not confirmed, so external demand is disabled there.

External data: [auctionhouse.tk.gg/data](https://auctionhouse.tk.gg/data/). The public API compares hourly auction snapshots; sales are a mix of inferred and confirmed units, and non-commodity sales are inferred only. The addon requires at least 18 hours of comparable observations, extrapolates units to 24h, and distinguishes missing data from zero observed sales. Gear variants are not scored. Market time is an illustrative volume-based estimate, not the expected time of an individual sale, and is omitted when suggested price materially exceeds recent estimated sale price. The safety score is a relative heuristic, not a probability. It weighs volume relative to the intended purchase and near-price competition (35%), conservative profit buffer after AH fee (25%), recent price fit, local asking-price stability and comparable supply (20%), quality and freshness of sales evidence (15%), and gold committed (5%). Explicit caps prevent high scores for unrealistic prices, unconfirmed/non-commodity evidence, stale scans, low turnover, volatile prices or very large purchases. A large theoretical profit alone cannot improve the score. Unknown sales data is sorted after scored items. This data does not supply or override live purchase prices.

**Price correction:** grouped non-stackable auctions are priced per individual listing, not per displayed availability group. The live plan shows the whole profitable tier but selects one actual item at the verified buyout for native confirmation. Ambiguous stackable item rows are skipped. Existing targeted snapshots and related price history from prior versions are discarded once; unaffected full scans and the My Flips ledger are retained.




## Install on Windows

1. On GitHub, choose **Code → Download ZIP** and extract the archive.
2. Open the extracted repository folder (usually ForeverFlip-main).
3. Copy the inner **ForeverFlip** folder containing ForeverFlip.toc into your WoW Forever AddOns folder, usually:
   `World of Warcraft\_forever_\Interface\AddOns\ForeverFlip\`
4. Check the final paths: `AddOns\ForeverFlip\ForeverFlip.toc`, `Market.lua`, `Trading.lua`, `Buy.lua`, `UI.lua`, `Targeted.lua`, `Scanner.lua`, `Launchers.lua` must be together, with the bundled `Art/Theme/` textures. Keep the entire inner ForeverFlip folder intact.
5. Restart WoW completely for a new addon folder. Enable ForeverFlip in the AddOns menu if needed.

If the addon is marked out of date, send the result of `/run print(GetBuildInfo())`. The current TOC includes 16001 and 16002; support for those builds has not been verified in-game yet.

## First test

1. Log in and open a regular faction auctioneer. Click **ForeverFlip** in the Auction House (beside Mastercraft when space permits, otherwise in the upper-right header), or the coin icon on the minimap / your OneForAll button collector. `/fflip` and `/foreverflip` still work.
2. Select your ruleset (**Normal**, **PvP**, or **RP**) in ForeverFlip's **Settings** once per character, then tick one or more categories on the left and click **Scan selected** (or **Full scan** for a complete market snapshot). The client hides realm names, so they are not used; the selected ruleset, client region and faction keep separate histories. If region is unavailable, the history stays character-local. Data from the previous realm-key format is retained but not merged automatically.
3. Wait for the scan to finish. The checkboxes select the server-side categories for the next targeted scan and also filter the displayed snapshot. The targeted scan screens the selected categories, then checks up to 120 candidate item price books or four minutes per run. It is not a full scan and can be repeated independently of the full-scan cooldown; normal search throttling applies. Scan start, progress, timeouts and API errors are visible in the add-on or chat. If no results appear, lower the filters or increase max spend within your available gold; no results may also mean no qualifying flips exist.
4. Hover over a row to see the illustrated interface's purchase/sale plan: estimated net gold profit, quantity, buy each, total cost, suggested sell each, next price with supporting quantity, and recent AH activity. Click a row to review the plan on the right, or click Buy to check live listings and automatically prepare the ordinary WoW buy panel. ForeverFlip never calls protected purchase functions. Verify the native quote and explicitly confirm only the matching quantity and total.
5. Repeat selected-category scans to cover additional candidates, or repeat full scans after the server's full-scan cooldown (typically 15 minutes). Repeated complete price-book observations are required for an activity estimate. Log out normally or use /reload so SavedVariables can be written. Restart and check that the history remains.

For errors, run `/console scriptErrors 1` then `/reload`. Send a screenshot of the error, the scan status and `/run print(GetBuildInfo())`. The targeted API is experimental; if it is blocked or times out, preserve the saved snapshot and use Full scan.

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

- Confirmed buy lots, quantity, total cost, sold quantity, actual net proceeds, realized P/L, open inventory cost and status are stored separately per character.
- After posting from the normal Auction House, open its Auctions tab or use Refresh listings. Matching active listings are linked to tracked purchases when sufficient tracked quantity exists. More options allows manual linking if needed. The ledger monitors exact auction IDs for available sold, cancelled and expired notifications. A missing auction is not treated as sold.
- Open the mailbox before collecting sale mail. ForeverFlip automatically records paid seller invoices only when a server-reported sold listing can be matched by item name, exact quantity, total buyout, invoice proceeds and plausible timing. Matching sets of identical listings can be imported together. Returned deposits are excluded; the AH fee is already deducted. The mailbox is read-only and no attachments are taken. Used invoices are remembered locally using a fingerprint and approximate expiry (the API does not expose a mail ID). Uncertain, older, missing, already collected or conflicting mails may require manual recording using the simple sale form; Use sale mail can fill it when one unused invoice matches. Realized profit is updated only after recording, not from asking prices. Live compatibility and timing still need in-game verification.
- Partial sales and returned/relisted inventory remain open. Record fee only records actual lost deposits or additional fees. Mark returned is a manual bookkeeping action; it does not cancel an auction. Realized P/L deducts proportional purchase cost and logged lost fees.
- Purchases made outside ForeverFlip are not automatically attributed to flips. A linked listing's state is tracked when the client emits an identifiable event; offline or ambiguous outcomes need manual reconciliation.

## What the alpha does

- Manual full scans via C_AuctionHouse.ReplicateItems. No scan if the AH is closed. A local countdown mirrors the documented full-scan throttle of about 15 minutes. A request to an already-throttled server may still have to time out. Applying filters uses the saved snapshot immediately and does not request another scan.
- Experimental targeted mode: uses C_AuctionHouse.SendBrowseQuery with the selected class filters and retrieves all available browse pages before screening items. Browse summaries do not provide price depth, so the addon issues sequential, throttled item/commodity search queries and requires complete price-book responses. It checks up to 120 candidates per run (or four minutes), prioritizes items checked least recently, and reports the number checked versus eligible candidates. Some candidates can be skipped, e.g. for ambiguous item keys, owner listings or unreadable gear links. Each targeted result set contains only price books checked in that run; it is not a comprehensive snapshot of the categories. Unchecked items are not treated as sold. Avoid native or other addon auction searches during the scan; shared query-state changes abort it. Stop scan retains completed checks; closing AH or API errors preserve the earlier snapshot. The category search path does not invoke ReplicateItems or incur the local full-scan cooldown.
- Saves price levels for supported categories and a limited seven-day history (up to 64 observations per item), separated by client region, chosen ruleset and faction. An older trade-goods-only scan remains usable until the next successful full scan.
- Categories: Trade Goods, Consumables, Weapons, Armor, Containers, Ammo, Recipes, Quest Items and Miscellaneous. Select any combination using the persistent sidebar checkboxes (All/None shortcuts). The dedicated category scanner uses Forever’s native quality flags and available class/subclass filters; the Full scan button still downloads the whole auction house. Previous single-category settings are migrated; the initial selection for older All items settings is Trade Goods + Consumables. Equipment is included only when the item link identifies a plain, unmodified version; links with unknown/modified variants are excluded from price comparisons. AH activity is not estimated for gear because link coverage can vary.
- The redesigned native window follows the approved merchant concept: dimensional brass and dark jade button textures with normal, hover, pressed and disabled states, textured frames, inset inputs, gold emblem icons, a persistent category sidebar, summary cards, sortable results with in-game item icons, and a dedicated purchase review panel. Discover and My Flips share the same design. The natural window size is 1360×850 with proportional scaling on smaller screens. Item tooltips use a custom purchase/sale/market layout without modifying the game's global tooltip styles.
- Finds the cheapest complete price tier and the gap to the next tier. Suggested sell price is one copper below the next tier, capped at the median previous cheapest price once at least three history samples exist. When a recent, same-market demand import has sufficient coverage and a positive estimated average sale price, that average is another ceiling for the sell price and profit estimate. The live purchase check reapplies these bounds. This can hide otherwise plausible opportunities; the estimated average is not a guaranteed sale price. Without that history, gaps above twice the buy price and comparison tiers with fewer than two units or fewer than one quarter of the intended purchase quantity are excluded to avoid implausible outliers.
- Calculates estimated total net profit after the standard faction Auction House fee of 5%. The neutral Blackwater auction house is not supported. Lost deposits, auction competition and unsold stock are not included. Unit buy prices are rounded up to whole copper, making cost estimates conservative.
- Filters by minimum total estimated profit and maximum total spend per flip. Gold/silver fields accept flexible entries like 1g 25s or 50s. The old quantity cap and fee settings are removed. A candidate is only shown when the full cheapest tier is within the spend limit and available gold; buying a fraction would not clear that tier. Opportunities are ranked by safety score by default; click a column heading to change the sort order.
- Tracks visible listing reductions per price level and extrapolates recent observed intervals into AH activity/day and activity/hour only after at least two valid intervals totaling 30 minutes. Intervals longer than two hours or shorter than five minutes are ignored. These are **activity proxies, not verified sales**: cancellations, expiration, repricing, new listings and changes between scans can skew them substantially.
- Items have game-client icons and names, loaded by ID when necessary even from old snapshots. First-scan opportunities are labelled Early estimate. Check live prices; neither displayed profits nor activity estimates are guaranteed.
- If data is unreadable or incomplete, the scan is discarded rather than writing misleading history.

## Roadmap

- Use live client feedback to confirm the scanner and TOC.
- Improve the market reference and validate measured activity.
- Verify targeted browse/item query support, throttling and event behavior in the live Forever client; tune the candidate cap based on observed performance.
- Investigate external player-sourced auctionhouse.fyi data via a permitted companion/import workflow (the addon itself cannot call web APIs).
- Verify purchase events and ownership reconciliation in the live client; improve safe mailbox reconciliation and automatic listing attribution without guessing.
- Validate the risk score against actual completed sales over time.

## Tests

Pure market calculations: `lua5.1 tests/market_test.lua` (from the repo root).
Mocked UI and launcher wiring: `lua5.1 tests/ui_test.lua`.
Mocked targeted query state machine: `lua5.1 tests/targeted_test.lua`.
Mocked native purchase handoff and ledger guard: `lua5.1 tests/trading_test.lua`.
Mocked paid-sale mailbox matching and deduplication: `lua5.1 tests/mail_test.lua`.
Demand and estimated resale price ceilings: `lua5.1 tests/demand_test.lua`.
These tests also run with texlua (Lua 5.3). The mocks cover multi-category selection, sorting, filters, the custom tooltip, separate scan buttons, launcher positioning/visibility, browse pagination, category-scoped queries, complete item/commodity price levels and cancellation, shrinking or growing quantities, budget bounds, live stock on rejection, native selection/total verification, quote cancellation, absence of protected purchase calls, duplicate/unrelated purchase events, partial sales, linked cancellations and realized P/L. They do not reproduce the live client, actual rendering, OneForAll internals or server throttling.

## Original visual assets

The approved original generated UI concept is saved as `Design/Concept.jpg`. It is an illustrative design reference, not a live game screenshot; the example values in it are not used by the addon. `scripts/build_theme.py` extracts and prepares its text-free design elements (Pillow required only to rebuild assets) as the bundled power-of-two, uncompressed TGA files in `ForeverFlip/Art/Theme/`.

The native Lua UI uses nine-slice textured frames and buttons to preserve the illustrated corners, bevels and shadows while adapting to differently sized controls. Item icons, labels, prices, filters, selected categories and review contents remain dynamic native widgets. The bundled original `Art/Merchant.tga` from the preceding design is retained but no longer used by the main window. The actual texture and font rendering still needs verification in the Forever client; there is no runtime network dependency.

## Privacy

SavedVariables are local; no networking or seller identity collection. This repository contains source code only. No account-specific market information is uploaded.
