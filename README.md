# Auctionator Price History (WoW: Forever)

Charts the price history Auctionator already records from your scans, and adds a trend line and a 7-day forecast.

## Install
1. Unzip into `World of Warcraft\_forever_\Interface\AddOns\` (use whatever folder your Forever client lives in). You should end up with `AddOns\AuctionatorPriceHistory\AuctionatorPriceHistory.toc`.
2. Auctionator must be installed and enabled.
3. If the client says the addon is out of date after a patch, tick "Load out of date AddOns" or change `## Interface:` in the .toc.

## Use
- **At the auction house:** the window opens docked to the right of the AH and closes with it. It follows whatever item you search or click in Auctionator (Shopping, Selling) or the Blizzard AH. Untick "Follow AH" in the footer to pin the current item, or "Open with AH" to stop it auto-opening.
- **Tabs:** *Price Chart* (history, trend, forecast), *By Weekday* (which days are cheapest/priciest, plus current-price insights), *Daily Prices* (every scanned day, newest first; scroll with the mouse wheel).
- `/aph` while hovering an item: opens its chart.
- `/aph <item link or name>`: opens a specific item.
- In the window, shift-click an item into the box, or drag an item from your bags onto the window.
- Key Bindings > AddOns > "Show price history (hovered item)".
- `/aph auto`, `/aph follow`, `/aph dock`: toggle auto-open, follow and docking. `/aph reset` re-centers the window.
- `/aph tooltip` turns the tooltip lines on or off. **Options** (footer button, `/aph options`, or *Settings → AddOns*) also lets you show them only while holding Shift.
- **Chart appearance** (Options → right column, or *Settings → AddOns*): pick a preset (**Game** or **Scientific**, a dark take on R/ggplot2's theme_bw) or set each part yourself: background shade, gridlines, colours (Classic, Okabe-Ito, Viridis), line width, data-point markers, forecast range as shading or lines, legend, chart font (bundled Liberation Sans), panel border, tick marks, shading under the price line, and axis titles with a caption.
- **Profit tab:** two views, for 7 / 30 / 90 days or all time. **Overview** has your totals (spent, sales, AH cut, deposits paid and refunded, lost deposits, profit), a cumulative-profit chart and a table of every item you've traded. **This item** shows one item's averages, margin, units on hand and value, plus every individual trade. Click a row in the Overview table to open that item; "< Overview" takes you back. Purchases are recorded when you buy, deposits when an auction is created, and sales when you collect the gold from your mailbox. Old entries are folded into per-item totals so the saved file stays small.
- **Supply strip and weekly reset:** bars along the bottom of the chart show how many were listed each day (from Auctionator's scans), and dashed lines mark each weekly reset using the game's own reset time for your region. Both can be turned off under Options → Appearance.
- **Select stats:** the button above the stats column opens a checklist beside the window, so you can choose which numbers are shown.
- **Character filter:** the Profit tab can show everyone or one character. Trades are tagged with the character from 1.8.0 on; earlier purchases are filled in from your purchase records, and earlier sales and deposits appear under "Before tracking".
- **Live prices:** clicking an item at the auction house records the lowest current listing from the search results. The chart shows it as a "live" point and the stats and Profit tab use it for 30 minutes. Live prices are kept for this session only and never saved.
- **Your purchases:** every auction house buyout you make (commodities and single auctions) is recorded with its date, price each and quantity, and shown on the chart as a cyan marker with a line at the last price you paid. The stats panel and tooltips show your last buy and how today's price compares. Purchases are only recorded from when this version is installed; the game has no record of older ones. `/aph buys` shows the count, `/aph buys clear` deletes them.
- **Launcher:** the addon shows up with its own icon in the AddOns list and in the minimap add-on menu (the compartment button). On clients without that menu a minimap button appears instead; `/aph minimap` toggles it either way, and you can drag it around the minimap.
- **Efficiency (1.4.0):** item tooltips use a tiny per-item summary instead of the full history (memory stays bounded however many items you hover), bursts of auction house search events are merged into one update, and everything derived from a price history is computed once and reused across redraws and tabs.
- **Performance readout:** the footer shows CPU (ms per frame, from the game's add-on profiler), memory and the time the last redraw took, updated every second while the window is open. Hover it for session average, peak frame, share of all add-ons and the last ARIMA fit time. They show the price 7 days ago with the % change, the 30-day trend and the +7d forecast.
- Range buttons: 7d / 14d / 30d / 90d / All. The trend and forecast are fitted to the range you pick.

## What the numbers mean
- **Price**: the lowest buyout Auctionator saw that day.
- **Price 7 days ago**: the latest scan on or before that date.
- **Week-over-week avg**: the average over the last 7 days compared with the 7 days before that.
- **Trend**: a least-squares fit on log(price), so it reads as % per week. "Weak" means R² < 0.3, so the line doesn't explain much of the movement.
- **Chart toolbar**: RANGE (7D / 14D / 30D / 90D / All), AVG (toggle 7, 14, 30 and 90-day moving averages, each in its own colour), FORECAST (Linear or ARIMA). The dashed grey line and grey axis tag show the average price over the selected range; the gold tag is the latest price.
- **Linear forecast**: a straight-line trend on log price over the selected range, projected 7 days ahead with a 95% prediction band.
- **ARIMA forecast**: auto-selected ARIMA(p,d,q) on log price. Differencing (d) is chosen with a KPSS stationarity test, then p = 0..2, q = 0..1, with or without drift, are fitted by conditional least squares and the best is picked by AICc. Days you didn't scan are interpolated. It needs 14+ days; with a shorter range it fits on all your data, and below 14 days it falls back to linear (marked with *). The 95% band widens with the horizon, as it should. Neither model knows about patch days, resets or someone resetting the market.
- **By Weekday**: each scan is divided by the average of scans within 3 days of it, then averaged per weekday. That removes the overall trend, so a rising market doesn't make later weekdays look pricey. Confidence is "good" once every weekday has 3+ samples.
- **Cheaper than X% of days**: where the current price ranks among every scanned day. The signal says "good time to buy" when the price is 10%+ under the 30-day average and in the cheapest 30% of days (reverse for sell).
- **Volatility**: standard deviation divided by mean within the range.

You only get history for days you (or Auctionator) actually scanned. Auctionator also prunes old history, and the number of days it keeps can be changed in its settings.

## Credits
Liberation Sans font: copyright (c) 2010 Google Corporation and (c) 2012 Red Hat, Inc., under the SIL Open Font License 1.1 (see Media/LiberationSans-LICENSE.txt).
