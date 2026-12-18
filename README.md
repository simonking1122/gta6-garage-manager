# GTA VI Garage Manager

A phone app for GTA VI on PC (VODKA + VISE) that lists every garage you own, the cars in each,
and moves a car to a free spot in another garage through the game's own inventory natives. No
save-file editing.

Stages:

1. **Base-game garages** (this repo's current scope).
2. Homestead parking bays.
3. Our own purchasable garages around the map.

Design: `docs/superpowers/specs/2026-12-18-garage-manager-stage1-design.md`.
Plan: `docs/superpowers/plans/2026-12-18-garage-manager-stage1.md`.

## Install

```powershell
powershell -ExecutionPolicy Bypass -File install.ps1
```

Copies `scripts/garages.luau`, `scripts/lib/garages_*.luau` and `scripts/garages/icon.png` into
`C:\Games\GTAVI\vodka-075\scripts\` (override with `-GameScripts`). VISE hot-loads them while
the game runs. Log lines start with `garages:` in `vise.log`.

In game: phone home, "Garages" tile. D-pad up/down or arrows move, Square/X or Enter selects,
Triangle/Y or Backspace goes back. Cross/Circle (A/B) are the phone's own accept and back: the app
holds those off so the home grid stays still, and the game then reports them as not pressed, so the
twins on Square and Triangle drive the app (docs/superpowers/checks has the probe findings). With the
app open, the numpad calibrates the page to the handset's glass: 5 picks a corner, 4/6 8/2 7/9 move
it, 0 saves (VISE storage) and prints the values, 1 resets to the defaults. Garages, then a garage's spots, then a car, then "Move to…", then a confirm screen. The
move is applied by the game asynchronously; the result screen re-checks after 0.5 s and 2 s.
Outdoor bays are listed but moves into them stay off until one supervised test passes
(`OUTDOOR_MOVES_ENABLED` at the top of `scripts/garages.luau`). The in-game checklist and its
results live in `docs/superpowers/checks/`.

## Tests

```powershell
powershell -ExecutionPolicy Bypass -File tools/get-luau.ps1   # once: Luau CLI into tools/luau/
powershell -ExecutionPolicy Bypass -File tests/run.ps1
```

Pure modules run under the Luau CLI with no game (tests/stage.ps1 copies scripts/lib into tests/_stage with `require("name")` rewritten to `require("./name")`, since VISE takes bare names and the CLI needs a prefix). The native adapter and the driver are checked
in game with the checklist in the plan.

## License

GPL-3. The catalog is generated from Save Garage's tables (GPL-3).
