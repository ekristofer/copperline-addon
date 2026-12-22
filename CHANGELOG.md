# Changelog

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
