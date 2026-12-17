# ForeverFlip

An experimental Auction House flip finder for World of Warcraft: Forever, covering multiple item categories with local price history.

**Version 0.3.0-alpha — modernized UI, category filters and launcher fixes; in-game verification required.** No automatic buying, posting or cancelling, no external data connection, and no account credentials.

## Install on Windows

1. On GitHub, choose **Code → Download ZIP** and extract the archive.
2. Open the extracted repository folder (usually ForeverFlip-main).
3. Copy the inner **ForeverFlip** folder containing ForeverFlip.toc into your WoW Forever AddOns folder, usually:
   `World of Warcraft\_forever_\Interface\AddOns\ForeverFlip\`
4. Check the final paths: `AddOns\ForeverFlip\ForeverFlip.toc`, `Market.lua`, `UI.lua`, `Scanner.lua`, `Launchers.lua` must be together.
5. Restart WoW completely for a new addon folder. Enable ForeverFlip in the AddOns menu if needed.

If the addon is marked out of date, send the result of `/run print(GetBuildInfo())`. The current TOC includes 16001 and 16002; support for those builds has not been verified in-game yet.

## First test

1. Log in and open a regular faction auctioneer. Click **ForeverFlip** in the Auction House (beside Mastercraft when space permits, otherwise in the upper-right header), or the coin icon on the minimap / your OneForAll button collector. `/fflip` and `/foreverflip` still work.
2. Select your ruleset (**Normal**, **PvP**, or **RP**) in ForeverFlip's **Settings** once per character, then click **Scan Auction House**. The client hides realm names, so they are not used; the selected ruleset, client region and faction keep separate histories. If region is unavailable, the history stays character-local. Data from the previous realm-key format is retained but not merged automatically.
3. Wait for the scan to finish. Select a category in the main window, or use All items. Changing categories does not start a new scan. If no results appear, lower the filters or increase max spend within your available gold; no results may also mean no qualifying flips exist.
4. Hover over the rows to see total spend, current supply, the next price level and history. Clicking a row prints the purchase plan to chat. Search for the item manually in the Auction House and verify the current prices before buying.
5. Repeat at least two more times after the server's full-scan cooldown (typically 15 minutes). Log out normally or use /reload so SavedVariables can be written. Restart and check that the history remains.

For errors, run `/console scriptErrors 1` then `/reload`. Send a screenshot of the error, the scan status and `/run print(GetBuildInfo())`. If a full scan is blocked, we will test the Forever-compatible paginated API next.

## Updating from earlier versions

Exit WoW or log out normally first to save your settings. Replace the old addon folder with the new inner ForeverFlip folder, keeping the WTF folder untouched. Open the game again. Select your ruleset once to initialize your market. The native minimap button has the name ForeverFlipMinimapButton and a visible FF label, specifically for minimap-frame collectors such as OneForAll - Forever. The auction launcher is parented to the actual auction window and uses its scale. It appears just left of Mastercraft when that position is within the bottom bar; otherwise it falls back to the upper-right header so it does not cover the AH tabs. The ForeverFlip window is drawn above the launcher. If OneForAll 6.17.0 has collected the minimap button but hidden it, ForeverFlip restores its own button when the collector opens, without modifying OneForAll. Both launchers are independent of the market scanner. If missing, open the Auction House and type /fflip debug: it prints frame names, visibility, parents and any launcher errors. External collector behavior still needs in-game testing.

## What the alpha does

- Manual full scans via C_AuctionHouse.ReplicateItems. No scan if the AH is closed. A local countdown mirrors the documented full-scan throttle of about 15 minutes. A request to an already-throttled server may still have to time out. Applying filters uses the saved snapshot immediately and does not request another scan.
- Saves price levels for supported categories and a limited seven-day history (up to 64 observations per item), separated by client region, chosen ruleset and faction. An older trade-goods-only scan remains usable until the next successful full scan.
- Categories: All items, Trade Goods, Consumables, Weapons, Armor, Containers, Ammo, Recipes, Quest Items and Miscellaneous. These filters operate on the saved full scan, not separate server requests. Equipment is included only when the item link identifies a plain, unmodified version; links with unknown/modified variants are excluded from price comparisons. AH activity is not estimated for gear because link coverage can vary.
- A redesigned native window includes a best-profit summary, matching flip count, available gold, scan status, category selector, sortable columns and larger item rows with in-game icons.
- Finds the cheapest complete price tier and the gap to the next tier. Suggested sell price is one copper below the next tier, capped at the median previous cheapest price once at least three history samples exist. Without that history, gaps above twice the buy price and comparison tiers with fewer than two units or fewer than one quarter of the intended purchase quantity are excluded to avoid implausible outliers.
- Calculates estimated total net profit after the standard faction Auction House fee of 5%. The neutral Blackwater auction house is not supported. Lost deposits, auction competition and unsold stock are not included. Unit buy prices are rounded up to whole copper, making cost estimates conservative.
- Filters by minimum return, minimum total estimated profit and maximum total spend per flip. Gold/silver fields accept flexible entries like 1g 25s or 50s. The old quantity cap and fee settings are removed. A candidate is only shown when the full cheapest tier is within the spend limit and available gold; buying a fraction would not clear that tier. Opportunities are ranked by estimated total net profit by default; click a column heading to change the sort order.
- Tracks visible listing reductions per price level and extrapolates recent observed intervals into AH activity/day and activity/hour only after at least two valid intervals totaling 30 minutes. Intervals longer than two hours or shorter than five minutes are ignored. These are **activity proxies, not verified sales**: cancellations, expiration, repricing, new listings and changes between scans can skew them substantially.
- Items have game-client icons and names, loaded by ID when necessary even from old snapshots. First-scan opportunities are labelled Early estimate. Check live prices; neither displayed profits nor activity estimates are guaranteed.
- If data is unreadable or incomplete, the scan is discarded rather than writing misleading history.

## Roadmap

- Use live client feedback to confirm the scanner and TOC.
- Improve the market reference and validate measured activity.
- Investigate targeted category scans through the browse API; the current full snapshot remains the data source for all category filters.
- Investigate external player-sourced auctionhouse.fyi data via a permitted companion/import workflow (the addon itself cannot call web APIs).
- Track confirmed personal sales, purchase costs and relist outcomes.
- Build a Flip Score after sufficient data and validation.

## Tests

Pure market calculations: `lua5.1 tests/market_test.lua` (from the repo root).
Mocked UI and launcher wiring: `lua5.1 tests/ui_test.lua`.
These tests also run with texlua (Lua 5.3). The mock covers category selection, sorting, filters, scan countdown and launcher positioning/visibility; it does not reproduce actual WoW rendering, OneForAll internals or the live Auction House API.

## Privacy

SavedVariables are local; no networking or seller identity collection. This repository contains source code only. No account-specific market information is uploaded.
