# Stage 1 in-game check (2026-12-18)

Game: VODKA 0.7.5, build 1.0.2.1, VISE 0.7.x. Installed with `install.ps1`; `vise.log` showed
`garages: loaded (outdoor moves off)`, the tile registered (`app add id=0x4C415002`) and the icon
decoded 128x128. Log lines quoted below are from `C:\Games\GTAVI\vodka-075\vise.log`.

| # | Check | Result | Log |
|---|-------|--------|-----|
| 1 | Phone home shows a "Garages" tile; opening it shows "Reading garages…" then the list. Expected counts: 18 garages (5 outdoor), 16 cars, "Not in a garage (2)". | pending | |
| 2 | Thompson Court shows `2/2 · '78 Tulip M-100, '77 Manana`; 7th Ave shows the '32 Hustler. | pending | |
| 3 | Move the Hustler from 7th Ave to Bonita Court (free): "Moved. Saves with your next game save.", both garages update, the car is physically at Bonita Court. | pending | |
| 4 | Move-to from a car: full garages are grey "full"; outdoor rows are grey "outdoor, not yet enabled". | pending | |
| 5 | Sit in a car and try to move it: "Refused: you are sitting in it". | pending | |
| 6 | Save, reload, reopen the app: the move persisted. | pending | |
