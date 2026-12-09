# Changelog

## 0.30.0
- Quick price check when the AH opens (Scan.lua). The items behind the top 12 suggestions (product and reagents of recrafts, the main AH loot of farm and gathering spots; up to 40, each skipped if checked in the last 15 min) are searched by exact name, cheapest first. The price goes into Auctionator's database, so freshness and trust update at once; chat says what changed by 10%+ and what is best now.
- The cheapest 20 listings are kept: for 2 hours a recraft costs its reagents at what buying that many really takes (your own listings left out) instead of the guessed markup.
- Waits while Auctionator searches, scans, posts or has its queue busy; any other search pauses it for 5 s and the item is retried. Stops when the AH closes.
- `/wtd scan` checks by hand, `/wtd scan off|on` turns the automatic check off/on. Without Auctionator its own prices (up to a day old) are used.

## 0.29.0
- Demand beyond price (Market.lua). Only consumables, materials and items a quest asks for are trusted to sell. For gear and the rest, two signals cut the chance and the expected demand:
  - level: the further the item's required level from the median level of the players you see around (target, mouseover, nameplates, group, /who results), the fewer buyers - starter axes and top-end gear hardly sell;
  - glut: many units listed day after day, and more so when the price keeps sliding (sellers undercutting each other).
  Your own sales of the item still move the estimate from there. The tooltip lists the reasons under "Demand".
- Quest items are built in (QuestItems.lua, 2986 items from 3012 quests, extracted from QuestieDB by tools/extract_quest_items.py).

## 0.28.0
- A price spike no longer makes a recipe look great. When an item is listed far above its usual price (the median of its daily lowest prices over the last two weeks of scans), a sale counts at most 1.5x the usual price. Bronze Axe was listed at 4g 45s after weeks at 14-22s and topped the list; it now counts at most ~25s and drops out as unprofitable. Applies to recraft products and farm loot alike; the tooltip says when it happened.

## 0.27.1
- Performance: hovering the minimap button froze the game for a moment - its tooltip worked out every list seven times (every recipe through the 300-scenario model). The activity lists are now cached (two minutes, or until prices, mail, settings, language, scope or shared data change them), the tooltip shows the cached lists without recomputing, and the cache is filled 20 seconds after login.

## 0.27.0
- Fix: Forever passes the AH post buyout per unit, so it is now read per unit unless the market price clearly says per stack. Before, with no market price known, 10 Minor Wizard Oils at 6s each were recorded at 60c each and a 6s sale counted as 10 oils (45 oils "sold" from a batch of 21). Past posts are corrected once, sale units worked out again, and outcomes are capped at what was crafted.
- Fix: mail subjects ending with a count in brackets ("Solid Sharpening Stone (253)") no longer create a separate item record; past records are merged.

## 0.26.0
- Fix: an AH sale mail names the item only, and the game resolves a name only for items you still hold, so most sales (the item had left the bags) were booked without their unit count and never reached their batch (184 Mithril Bars posted, 164 sold for 21g, the batch still closed as "nothing sold"). Item names are now remembered between sessions (from posts, bag scans and every lookup), and at login sales from the last two weeks that missed this are repaired: units from the post prices and the sale added to its batch.

## 0.25.1
- The scope switch is two radio buttons in the title bar instead of buttons next to the tabs; the window is back to its old width.

## 0.25.0
- Scope switch next to the tabs: this character (its own recipes, its free profession slots, and only the gathering it has a profession for) or the whole account (every character, as before). Every tab and the minimap tooltip follow it; the window is a little wider for it.

## 0.24.0
- Where materials came from doesn't matter once the batch sells. A batch is a success when it sold and brought in more than the materials bought for it on the AH (gathered, received or owned materials count as free here); a failure is bought, crafted and sold at a loss, or posted with nothing sold by the deadline. Its profit with owned materials at market value is still shown. Bought and kept: only the purchase price is remembered, as before. Every sale, whatever the source, keeps teaching each item's sell-through and price.

## 0.23.0
- Batches are judged only on what went to the AH. Units never posted were kept or used in your own crafts (bars into blacksmithing are tracked as used), so they are no longer counted as unsold failures; a batch never posted closes as "kept" after a week and teaches nothing.
- A sale that comes after its batch closed (within a week) still goes to that batch's outcome.
- Purchases: the invoice's unit count splits a multi-mail purchase exactly; without it, mails are merged only when one mail's units can't be worth the whole price, so two separate buys at the same price stay two.
- Posts: the buyout is read per stack or per unit, whichever is closer to the market price (posting 2 gear items halved their price and doubled the units of their sales).

## 0.22.1
- Batches you craft on your own teach the models too: when a batch starts, model 1's forecast is taken for the product whether WhatToDo suggests it or not (no minimum profit, losing recipes included). The "levelling" mark from 0.22.0 is gone.

## 0.22.0
- Fix: a purchase that arrives as several mails (a stack, then single units) was booked once per mail at the whole price. Mails with the same item and price within a minute are now one purchase. Records from before are rebuilt once from the log, and the remaining purchase lots are scaled down to match; batches open at the time are kept but don't teach the models.
- WhatToDo records your own AH posts (legacy and modern AH), so batches know when they were posted and sales know their unit count even when Auctionator's posting history stays empty.
- Buying a batch climbs the listings: a materials purchase starts from the markup your own materials purchases paid over Auctionator's cheapest listing (1.3 until there are some), and each item's own purchases take over.
- Crafts WhatToDo didn't suggest are marked as levelling: shown in /wtd results, not used to teach model 2.

## 0.21.1
- Yield records only while its window is open unless "Record when Yield is closed" is on. WhatToDo now checks it: a reminder at login, Yield shown in yellow in the status line and the guide, and `/wtd yield` turns it on. README and the guide say so too.

## 0.21.0
- Right-click a recraft row: an Auctionator shopping list for the batch, with what's still to buy and the most worth paying for each (the price now plus a quarter, never more than a craft's whole profit).
- Owned materials count: every character's bags (and bank, once opened) are remembered; a recraft uses them first at what they'd fetch, buys only the rest, and the tooltip says who has them.
- Small samples with no other spot of the same activity to compare with lean on half the spot's own rate.
- Trust model, stage 3: model 2 (logistic regression on your own outcomes) switches on at 50 closed batches (recraft) or checked sessions (farming); recraft shows its chance, farming the mean of both. `/wtd results` adds the calibration: what model 1 predicted vs what happened, and both models' error on the newest outcomes.

## 0.20.0
- A click on a farming, gathering or zone row also highlights the spot on the map: the subzone's own shape (its explored-map overlay) in yellow, and a soft ellipse over where you actually looted (WhatToDo now also notes how spread out your loot points are). The highlight goes when the map closes or shows another zone.
- "Recraft (AFK)" is just "Recraft"; an empty group isn't shown at all.

## 0.19.1
- Tab icons fill the button's height, centred, with equal margins.

## 0.19.0
- New tabs: Overview, By zone, Recraft, Mobs, Resources.
  - Recraft has a second row of tabs, one per profession (essence conversions under Enchanting, smelting as Smelting).
  - Resources has a second row: All, Mining, Herbs, Skinning, Fishing.
  - By zone: one row per zone with mob farming and gathering added up per spot (you mine and skin while you kill); the row shows the zone's best spot, its activities as icons, the tooltip every spot. A click opens the map there.

## 0.18.0
- Small samples no longer top the list on luck. Under an hour of data on a spot, the forecast leans on the typical rate of the same activity at your other spots (12 minutes: 20% the spot's own, 80% typical; at an hour, all its own), and a rare drop seen once or twice there (a gem from a node) counts at its usual chance per gather or kill. The tooltip shows the split.

## 0.17.9
- Status line: Auctionator and Yield are shown by name, green when loaded and red when not.

## 0.17.8
- Smelting icon fixed: taken from the game's Smelting spell (the icon file path didn't exist on Forever, so rows showed no icon).

## 0.17.7
- Smelting recipes show the Smelting icon.

## 0.17.6
- Gathering (mining, herbs, skinning, fishing) on less than an hour of data gets a lower chance of success: about half at 10 minutes, full at an hour.
- Tab icons: 1 pixel lower than centre instead of 1.5.

## 0.17.5
- Tab icons sit centred on their buttons.

## 0.17.4
- The Recraft tab has a gear icon; recraft rows show their profession's own icon.

## 0.17.3
- A click on a farming or gathering row opens the world map on its zone and pins the spot (WhatToDo notes where you loot; spots farmed before this version get a point after the next loot there).
- Mob farming has a paw icon; the tab icons are smaller.

## 0.17.2
- The "All" tab is one list, best first, instead of a section per activity; every row has its activity's icon (the same icons are on the tabs and in the tooltip).

## 0.17.1
- "Recraft if learned" no longer suggests a profession that one of your characters already has.

## 0.17.0
- Trust model, stage 2 (model 1). Rows show a range (8 cases in 10) and the chance of success instead of one number and "trust":
  - recraft: item groups with their own starting assumptions (gear: little sells and the price swings; consumables steady; materials steadiest), refined by real sales (friends' at half weight) and closed batches; the batch is capped at what the market takes in 2 days; 300 scenarios per suggestion (units sold, price, unsold at vendor price, active time); success = in profit. Suggestions whose optimistic case still loses are hidden (`/wtd check` says why).
  - farming: next session = the spot's rate times a spread learned from checked sessions, time behind the spot, price age and gear share; success = at least half the forecast.
  - tooltips: median, batch profit range, when the money is back, what makes it uncertain.

## 0.16.1
- Mob levels are built in (MobLevels.lua, ~9900 hostile and neutral NPCs extracted from QuestieDB's Forever data), so Questie is no longer needed. Levels seen in game still widen and complete them.

## 0.16.0
- Mob farming spots are left out when their mobs are more than 2 levels above the current character (levels from Questie, else seen on targets / mouseover / nameplates).
- "If learned" respects the character level a trainer requires: rank 75+ from level 10, 150+ from 20, 225+ from 35.

## 0.15.0
- Trust model, stage 1: collecting outcomes. Recraft batches (cost from purchase lots first-in-first-out, active time with the AH, mail and profession windows, posts, sales, returns; closed when all sold or 2 days after posting, unsold at vendor price; success = profit). Farm sessions checked against earlier sessions at the same spot (success = at least half the forecast), including sessions recorded before. `/wtd results`, batch line in recraft tooltips.

## 0.14.0
- Sharing checks the data format, not the addon version: copies with different versions can share as long as the format of the shared data is the same. The format (shown by `/wtd version`) changes only when the shared data's structure or meaning changes. Sharing with 0.12-0.13 is not possible (they demand an identical version).

## 0.13.2
- Fix: "WhatToDo has been blocked from an action only available to the Blizzard UI". The StaticPopupDialogs global was reassigned, which tainted every Blizzard popup.

## 0.13.1
- Repository: `release/WhatToDo.zip` and `release/VERSION`, README with install/update steps for AI agents.
- "?" next to the share button: tooltip and a sharing guide page.

## 0.13.0
- Guide window (dependencies with live status, features, first steps, commands), shown once on first login. UA/EN.

## 0.12.0
- Share data with a targeted group member on request: same version, nearby, the receiver must accept. Received data is kept apart: friends' sales weigh half, a friend's price is used only when fresher, friends' farm spots are added.

## 0.11.0
- Ukrainian / English switch (EN/UA button, `/wtd lang`).

## 0.10.0
- Version check between players (guild, group, online friends) with an update notice.

## 0.9.0
- Trust = 40% price freshness + 60% evidence of real gold. Never done: 40% at most.

## 0.8.0
- Trust level from price freshness: exact scan times via Auctionator; up to 6 h full, 6-12 h falling, over 12 h unreliable.

## 0.7.0
- WoW Forever support: skills via C_SkillInfo, recipes via C_TradeSkillUI. `/wtd check`, `/wtd debug`.
- Click a recraft row to open its recipe in the profession window.

## 0.6.0
- Minimap button.

## 0.5.0
- Gathering split into Mining, Herbalism, Skinning and Fishing tabs.

## 0.4.0
- Account-wide ledger of real AH sales, returns, purchases and craft times; forecasts corrected by it.

## 0.3.0
- Recraft across all characters by their professions and ranks; built-in catalog of trainer recrafts; "if learned" section.

## 0.2.0
- Separate recraft and farm sections.

## 0.1.0
- First version: farm spots from Yield and AH recrafts from Auctionator ranked by gold per hour.
