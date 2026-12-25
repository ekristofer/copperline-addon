# Copperline

Lightweight World of Warcraft: Forever addon for following auction house prices, built on Goldwright's data.

![The watchlist with a price chart](docs/watchlist.png)

Needs Goldwright and its data pack for your region and realm type. Copperline only reads their tables; no Goldwright code or data is included.

## What it does

### Home
Where the window opens. A line across the whole page shows what an hour in your best zone was worth on each of the last days, from your own runs at each day's prices; click another zone to compare. Below it:
- **What stands out:** a map of the items that are High or Low. Larger means more gold in it, brighter means further from normal.
- **Sell now:** what is in your bags that is High, and what it brings in.
- **Best time to post:** a 24-hour clock with the hours when the fewest are listed.
- **Your watchlist:** the first five items.

### Watchlist
Follow the items you care about, with price charts for 7, 30 or 90 days, or everything Copperline has saved. It keeps its own history of your items beyond Goldwright's 30 days. Drag to reorder.

Each price is compared with its average over the 7 days before: **High** is more than 30% above, **Low** at least 15% below.

Stop watching an item and its price history is kept, in case you add it again.

### Scanner
Every item that sells at least 50 a day and is High or Low now, with sales per day and days of stock. Click one for its chart, or + to add it to your watchlist. A hint about where to look, not advice on what to buy.

![The Scanner](docs/scanner.png)

### Plan
What to do with each thing in your bags: list it and at what price, keep it for a craft, disenchant it, or sell it to a vendor. The same list shows in a small box while the auction house is open. Next to it are bargains from your last scan, such as things listed for less than a vendor pays.

At the top: the cooldowns of transmutes, Mooncloth and refined salt on all your characters. Copperline tells you when one is ready and which materials you still need. Open your profession window once on each character so it knows what they can make.

### Tracker
See what a farming run is worth. Press Start, and everything you pick up that sells is counted, looted coins included: how many, what it is worth after the auction house cut, and gold an hour. Green gear counts at what disenchanting it gives. A small box on screen shows the most valuable finds while you run around. Leave items out with a click, or count only the ones on your own list. The clock stops when the game marks you as away, and carries on when you are back.

Runs are saved with their zone. Open one to see what you got, and switch all of them between the prices of that day and today's to see which farm pays best now.

### Almanac
What each zone gives an hour, added up from your own runs. Look up a zone to see what you find there, or an item to see where you find most of it. Herbs, mining, skinning and mobs are kept apart, and gold is shown at that day's prices or today's.

### Sales
What you earned and spent at the auction house, day by day and item by item, and how your prices compare with the market that day. What you bought and haven't sold yet is listed with its break-even price. It uses the record Goldwright keeps of your auction mail, so open your mailbox now and then.

### Best time to post
Prices and units listed by hour of the day, in your own time, with the four quietest hours marked.

![Best time to post](docs/best-time-to-post.png)

### Widget
The first items of your watchlist on screen (five unless you change it), as a small list with charts or a one-line strip. Click an item to open its chart; Shift-drag to move.

![The widget as a list with charts](docs/widget-charts.png)

![The widget as a strip](docs/widget-strip.png)

### Settings
The page the window opens on, the size of everything, how many items the widget shows, the levels for High and Low, what the Scanner and the Tracker count, reminders, and what is saved on your computer. Open it at the top right of the window, or right-click the minimap button.

### Export and import
Your watchlist, price history, runs and cooldowns as one code, in Settings. Paste it on another computer to add what is missing there, or keep it as a backup.

## Install
Copy the `Copperline` folder to `World of Warcraft/_forever_/Interface/AddOns` and restart the game.

## Commands
| Command | Does |
|---|---|
| `/cpl` or `/copperline` | open or close |
| `/cpl <item name>` | watch an item |
| `/cpl home` | the Home page |
| `/cpl plan` | the Plan page |
| `/cpl scan` | the Scanner |
| `/cpl tracker` | the Tracker |
| `/cpl almanac` | the Almanac |
| `/cpl sales` | the Sales page |
| `/cpl settings` | the settings |
| `/cpl export` or `import` | your data as a code |
| `/cpl start`, `pause` or `stop` | control a run |
| `/cpl widget charts`, `strip` or `off` | the widget on screen |
| `/cpl minimap` | hide or show the minimap button |

## Tests
The tests run in a fake game client, on real Goldwright files. Put these in `goldwright-data/` (ignored by git): `Data.lua`, `Items1.lua`, `Items2.lua`, `Hist1.lua` and `Hours1.lua` from `GoldwrightData_EU_PvP`, `Names.lua` from `GoldwrightData_Names_enUS`, and the saved `Goldwright.lua` from `WTF/Account/<account>/SavedVariables`. They were written against the 5 December 2026 pack and a scan from 22 December 2026, so some fail on other data.

```
pip install lupa pillow
python3 tests/run_tests.py goldwright-data
python3 tests/preview.py goldwright-data window.png
```
