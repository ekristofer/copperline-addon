# Copperline

Lightweight World of Warcraft: Forever addon for following auction house prices, built on Goldwright's data.

- **Watchlist** with price history charts, the best time to post, and drag to reorder.
- **Widget** on screen with the first five items, as a small list with charts or a one-line strip.
- **High and Low**: each price against its average over the 7 days before.
- **Scanner**: every fast-selling item that is High or Low now.

Needs Goldwright and its data pack for your region and realm type. Copperline only reads their tables; no Goldwright code or data is included.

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
