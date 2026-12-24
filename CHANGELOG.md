# Changelog

## 0.5.0-beta1
- Settings (top right, `/cpl settings`, or right-click the minimap button): the page the window opens on; size of the window, the widget and the Tracker box; items in the widget; the levels for High and Low; what the Scanner and the Tracker count; and what is saved. Point at a setting to see its standard value.
- Export and import (in Settings, `/cpl export`, `/cpl import`): your watchlist, price history, runs and the Tracker's lists as one code, for another computer or as a backup. Importing only adds what is missing.
- A run pauses when the game marks you as away, takes off the minutes you stood still before that, and carries on when you are back. Can be turned off in Settings.
- The price history of an item is kept when you stop watching it, and is back when you add it again. Settings can delete it.
- Deleting a saved run takes a second click.
- The window opens on Home every time; choose Last page in Settings to come back to where you were.
- Home page, shown first. Large: your best farm at today's prices, with a line for what an hour there was worth on each of the last days; click another zone to compare. Below: a map of what is High and Low (larger = more gold in it, brighter = further from normal), Sell now, a 24-hour clock with the best time to post, and the first five items of your watchlist.
- Sell now: what is in your bags that is High, and what it brings in after the auction house cut.
- The farm on Home comes from your own runs. Slow sellers count less, and rare finds aren't counted on.
- The widget buttons moved to the bottom of the watchlist.
- Tracker (`/cpl tracker`): press Start and see what you pick up, what it is worth and how much that is an hour. Start, pause and stop on the page, in a small box on screen (Shift-drag to move) or with `/cpl start`, `/cpl pause` and `/cpl stop`.
- Everything worth 1 silver or more counts, and so do looted coins. Leave an item out with its x (and take it back under Left out), or choose Only my list.
- Prices are the latest ones after the 5% auction house cut. Items that sell fewer than 10 a day count at the vendor price, unless they are on your list and Only my list is on.
- Only what you get during the run counts, not what comes from the mail, a vendor, the auction house, the bank or a trade.
- The box shows the five most valuable items and sums up the rest.
- Almanac (`/cpl almanac`): what each zone gives an hour, added up from your saved runs, by zone and by item. Herbs, mining, skinning and mobs are kept apart, and gold is shown at that day's prices or today's.
- A run through several zones is counted zone by zone.
- Stopped runs are saved (the last 300). Click one to see what you got.
- Switch all saved runs between the prices of that day and today's, to compare farms at current prices. Click An hour to put the best runs first.
- A run where one find made more than half of it is marked. When you start, you see what you made last time in the same zone.
- What you craft during a run doesn't count: it is made of things that were counted already. The box says "not counting" while a profession, mail, vendor or other such window is open.
- Fixed: dates were a day behind just after midnight.
- Fixed: a name the game doesn't know could make the open window refresh over and over.
- Fixed: if the game hides the realm's rules, the choice you made in Goldwright is used.

## 0.4.0
- High and Low: every item is compared with its average over the 7 days before. High = more than 30% above, Low = at least 15% below. Shown in the list, the widget and above the chart.
- Scanner (`/cpl scan`): all items that sell at least 50 a day and are High or Low now, with sales per day and days of stock. Click one to see its chart; + adds it to the watchlist.
- Listed also shows how many days of sales the listings are.

## 0.3.0
- A widget on screen with the first five items of the watchlist, in two styles: Charts (name, small chart, price) or Strip (one row with price and change). Choose at the top right of the window, or with `/cpl widget charts|strip|off`. Click an item to open its chart; Shift-drag to move. Each style remembers its own place.
- Reorder the watchlist: drag an item by the dots on its left; right-click the dots to put it first.

## 0.2.0
- New chart, Best time to post: units listed and price by hour of day in your own time, with the four quietest hours marked.
- Next to it: price against normal, the 7-day normal price and the cheapest listing in the other two houses.
- Fixed: Sold per day shows confirmed sales when Goldwright has them, the same number as Goldwright.
- Fixed: the round icon in the window's corner was empty.

## 0.1.0
- Watchlist with a small chart, price and change per item.
- Large chart (7, 30, 90 days, all) with low, average, high, cheapest listing, units listed and sold per day.
- Add items by name, shift-click or drag. Keeps its own daily history of watched items beyond Goldwright's 30 days.
