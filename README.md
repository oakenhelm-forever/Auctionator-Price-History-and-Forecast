# Auctionator Price History (WoW: Forever)

Price-history charts, forecasts and a profit tracker built on the prices [Auctionator](https://www.curseforge.com/wow/addons/auctionator) records when you scan.

> **Disclosure:** this addon was built with AI. Nothing tracked price history and what I'd paid well, so I made a simple tool that does.

**Requires:** Auctionator. Pure Lua and the WoW API; no other libraries.

## Install
1. Unzip into `World of Warcraft\_forever_\Interface\AddOns\`, so you end up with `AddOns\AuctionatorPriceHistory\AuctionatorPriceHistory.toc`.
2. Restart the game. If it shows as out of date after a patch, tick **Load out of date AddOns**.

## Features
- **Chart:** daily lowest buyout, 7/14/30/90-day averages, trend line, 7-day forecast (Linear or ARIMA) with a 95% range, supply strip, weekly reset markers and your purchases.
- **Live prices:** clicking an item at the AH updates the current price, signal and stats from the live listings.
- **Insights:** buy/sell signal, price rank vs. history, weekday patterns, daily price log.
- **Profit tab:** spent, sales, AH cut, deposits and profit, with a cumulative chart, per item and per character.
- **AH integration:** docks beside the auction house and follows what you view in Auctionator or the standard AH.
- **Tooltips:** price 7 days ago, trend, forecast, your last buy (optional, or Shift-only).
- **Customisable:** Game or Scientific chart styles, colour-blind-safe palettes, pick-your-own stats.
- **Lightweight:** work only runs when you change item, range or tab, and a CPU/memory readout shows the cost.

## Commands
| Command | What it does |
|---|---|
| `/aph` | Open the chart for the hovered item, or toggle the window |
| `/aph <item>` | Open an item by name or link |
| `/aph options` | Settings (also under *Settings → AddOns*) |
| `/aph auto` · `follow` · `dock` · `tooltip` · `minimap` | Toggle each option |
| `/aph buys` · `buys clear` | Count or delete recorded purchases |
| `/aph reset` | Re-centre the window |

A keybinding is available under *Key Bindings → AddOns*.

## How the numbers work
- **Price:** the lowest buyout Auctionator saw that day; history exists only for days that were scanned.
- **Trend / Linear forecast:** least-squares fit on log price over the selected range, reported as % per week; "weak" means R² < 0.3.
- **ARIMA:** p ∈ 0–2, q ∈ 0–1, d chosen by a KPSS test, fitted by conditional least squares and selected by AICc; needs 14+ days, otherwise falls back to Linear.
- **Weekday pattern:** each scan relative to the average of scans within ±3 days, averaged per weekday, so overall trends don't masquerade as weekday effects.
- **Signal:** "buy" when the price is 10%+ under its 30-day average and in the cheapest 30% of days; "sell" is the reverse.
- **Profit:** sales minus AH cut, purchases and lost deposits. Sales count when you collect the gold from the mailbox; unsold stock counts as spent.

## Your data
Everything is stored locally in `WTF\Account\<account>\SavedVariables\AuctionatorPriceHistory.lua`. Updating the addon keeps it, and nothing is sent anywhere. Purchases, sales and deposits are recorded only from the version that added them onward.

## License & credits
MIT License. Bundled font: Liberation Sans, © 2010 Google Corporation and © 2012 Red Hat, Inc., under the SIL Open Font License 1.1 (see `Media/LiberationSans-LICENSE.txt`).
