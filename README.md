# Auctionator Price History (WoW: Forever)

Price-history charts, forecasts and a profit tracker built on the prices [Auctionator](https://www.curseforge.com/wow/addons/auctionator) records when you scan.

> **Disclosure:** this addon was built with AI. Nothing tracked price history and what I'd paid well, so I made a simple tool that does.

**Requires:** Auctionator. Pure Lua and the WoW API; no libraries bundled. Fonts from SharedMedia are offered if another addon already provides it.

## Install
1. Unzip into `World of Warcraft\_forever_\Interface\AddOns\`. You get two folders: `AuctionatorPriceHistory` and `AuctionatorPriceHistory_Options`. Keep both; the options folder only loads when you open Options, so it costs no memory until then.
2. Restart the game. If it shows as out of date after a patch, tick **Load out of date AddOns**.

## Features
- **Chart:** daily lowest buyout, 7/14/30/90-day averages, trend line, 7-day forecast (Linear or ARIMA) with a 95% range, supply strip, weekly reset markers and your purchases.
- **Live prices:** clicking an item at the AH updates the current price, signal and stats from the live listings.
- **Stats column:** buy/sell signal plus up to 18 stats you pick, including price rank vs. history, median, all-time low/high and listings vs last week.
- **Trade Deals tab:** one full AH scan (the game allows one every 15 minutes per account), ranked against each item's 14-day median from Auctionator: up to 100 **trade goods** (herbs, ore, cloth, leather, elemental and other crafting materials) listed 20%+ under their usual price, with estimated resale profit. Auctionator's own Full Scan is picked up too; click a deal to search for it.
- **Profit tab:** spent, sales, AH cut, deposits and profit, with a cumulative chart, per item and per character.
- **AH integration:** docks beside the auction house and follows what you view in Auctionator or the standard AH.
- **Tooltips:** price 7 days ago, trend, forecast, your last buy (optional, or Shift-only).
- **Customisable** (Options has General, Window, Text and Chart sections): Game, Dark or Glass window skin, background opacity, window size, the chart's range on open, minimap icon, font (game fonts, Liberation Sans or SharedMedia), text size, money format (12g 40s, 12.4g or coin icons), date format (Dec 28, 12/28 or 28/12), Game or Scientific chart styles, colour-blind-safe palettes, your own colours per line, and pick-your-own stats.
- **Lightweight:** work only runs when you change item, range or tab, and a CPU/memory readout shows the cost.

## Commands
| Command | What it does |
|---|---|
| `/aph` | Open the chart for the hovered item, or toggle the window |
| `/aph <item>` | Open an item by name or link |
| `/aph options` | Settings (also under *Settings → AddOns*) |
| `/aph auto` · `follow` · `dock` · `tooltip` · `minimap` | Toggle each option |
| `/aph buys` · `buys clear` | Count or delete recorded purchases |
| `/aph live` | Show the live price the addon is using for the current item, its max stack size, and the raw listings the auction house returned |
| `/aph size 60-150` | Window size in percent (or drag the bottom-right corner grip; right-click it for 100%) |
| `/aph reset` | Re-centre the window at normal size |

A keybinding is available under *Key Bindings → AddOns*.

## How the numbers work
- **Price:** the lowest buyout Auctionator saw that day; history exists only for days that were scanned.
- **Trend / Linear forecast:** least-squares fit on log price over the selected range, reported as % per week; "weak" means R² < 0.3.
- **ARIMA:** p ∈ 0–2, q ∈ 0–1, d chosen by a KPSS test, fitted by conditional least squares and selected by AICc; needs 14+ days, otherwise falls back to Linear.
- **Trade deals:** trade goods listed at least 15% under their 14-day median lowest buyout (5+ days of history), ranked by profit if resold at the median after the 5% AH cut. Other categories, recipes included, are skipped by an instant item-class check before any price work, and your own auctions and deals worth under 1g are left out. Each deal shows its 14-day trend; "Skip falling markets" (on by default) hides items whose price is sliding.
- **Signal:** price level ("cheap" = 10%+ under its 30-day average and in the cheapest 30% of days; "pricey" is the reverse) plus direction: a log-linear line through the daily lows of the last 14 and 7 days. "Falling" or "rising" means 8%+ over 14 days with a line fit of r² ≥ 0.3. Cheap and falling reads "Cheap, but falling: cautious"; cheap after a fall that has levelled off this week reads "Cheap, may have bottomed"; pricey and 8%+ off this week's peak reads "Pricey, starting to drop: sell now". Hover the signal for both trend figures.
- **Profit:** sales minus AH cut, purchases and lost deposits. Sales count when you collect the gold from the mailbox; unsold stock counts as spent.

## Your data
Everything is stored locally in `WTF\Account\<account>\SavedVariables\AuctionatorPriceHistory.lua`. Updating the addon keeps it, and nothing is sent anywhere. Purchases, sales and deposits are recorded only from the version that added them onward.

## License & credits
MIT License. Bundled font: Liberation Sans, © 2010 Google Corporation and © 2012 Red Hat, Inc., under the SIL Open Font License 1.1 (see `Media/LiberationSans-LICENSE.txt`).
