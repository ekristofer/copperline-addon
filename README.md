# Copperline

Lightweight World of Warcraft: Forever addon for following auction house prices, built on Goldwright's data.

![The watchlist with a price chart](docs/watchlist.png)

Needs Goldwright and its data pack for your region and realm type. Copperline only reads their tables; no Goldwright code or data is included.

## What it does

### Watchlist
Follow the items you care about, with price charts for 7, 30 or 90 days, or everything Copperline has saved. It keeps its own history of your items beyond Goldwright's 30 days. Drag to reorder.

Each price is compared with its average over the 7 days before: **High** is more than 30% above, **Low** at least 15% below.

### Scanner
Every item that sells at least 50 a day and is High or Low now, with sales per day and days of stock. Click one for its chart, or + to add it to your watchlist. A hint about where to look, not advice on what to buy.

![The Scanner](docs/scanner.png)

### Best time to post
Prices and units listed by hour of the day, in your own time, with the four quietest hours marked.

![Best time to post](docs/best-time-to-post.png)

### Widget
The first five items of your watchlist on screen, as a small list with charts or a one-line strip. Click an item to open its chart; Shift-drag to move.

![The widget as a list with charts](docs/widget-charts.png)

![The widget as a strip](docs/widget-strip.png)

## Install
Copy the `Copperline` folder to `World of Warcraft/_forever_/Interface/AddOns` and restart the game.

## Commands
| Command | Does |
|---|---|
| `/cpl` or `/copperline` | open or close |
| `/cpl <item name>` | watch an item |
| `/cpl scan` | the Scanner |
| `/cpl widget charts`, `strip` or `off` | the widget on screen |
| `/cpl minimap` | hide or show the minimap button |

## Tests
The tests run in a fake game client, on real Goldwright files. Put these in `goldwright-data/` (ignored by git): `Data.lua`, `Items1.lua`, `Items2.lua`, `Hist1.lua` and `Hours1.lua` from `GoldwrightData_EU_PvP`, `Names.lua` from `GoldwrightData_Names_enUS`, and the saved `Goldwright.lua` from `WTF/Account/<account>/SavedVariables`. They were written against the 5 December 2026 pack and a scan from 22 December 2026, so some fail on other data.

```
pip install lupa pillow
python3 tests/run_tests.py goldwright-data
python3 tests/preview.py goldwright-data window.png
```
