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
it, 0 saves (VISE storage) and prints the values, 1 resets to the defaults.

Screens: garages, then a garage's spots, then a car, then "Move to…", then a confirm screen. The
move is applied by the game asynchronously; the result screen re-checks after 0.5 s and 2 s.
Outdoor bays take moves too: the supervised test passed on 2026-12-18 (`OUTDOOR_MOVES_ENABLED` at
the top of `scripts/garages.luau` turns them off again). The in-game checklist and its
results live in `docs/superpowers/checks/`.

A garage's screen ends with **Set waypoint** when the catalog knows where the garage is. The
position is the garage's first parking spot, read once from the game's own real-estate records
(see `docs/superpowers/checks/2026-12-estate-locations.md`). Garages the catalog cannot place yet
have no such row.

## Back up your saves first

The move writes the game's own inventory through its own natives, and the game saves it with your
next save. Before the first use, copy the saves folder somewhere safe:

```powershell
Copy-Item -Recurse C:\Games\GTAVI\vodka-home\data\7952987A\saves C:\Games\GTAVI\vodka-home\saves-backup-$(Get-Date -Format yyyyMMdd)
```

(The folder under `data\` is your profile id; yours may differ.) The backup taken before the first
in-game move on 2026-12-18 is `C:\Games\GTAVI\vodka-home\saves-backup-20261218-before-garage-move\`.

## Known limits (stage 1)

- Built for game build 1.0.2.1. The move request carries a pointer into the game's code (rva
  `0x5EFF19E`, checked against known bytes before every move); a game update turns that check into a
  refusal, never a write, until the rvas are refreshed in `scripts/lib/garages_move.luau`.
- Both characters see every car. Which character owns a car is in the save but not yet read from
  the item struct.
- Homestead's own parking is not known to the app. Moving a car Homestead has registered may
  desync its reservation; stage 2 will read Homestead's bays.
- Property names come from a catalog (Save Garage's tables plus `tools/catalog_overrides.json`);
  the game's own label natives take pointers the app does not fabricate
  (`docs/superpowers/checks/2026-12-property-names.md`). An unknown garage shows as
  "Garage (n spots)" with its property id in the row's detail.
- Outdoor bays: one supervised move passed (penthouse bay). Other outdoor bays are untested.
- Moves were tested with the player away from both garages. A move made while standing at the
  source or target garage is untested.
- The list is read again every time the app opens and before a move from a list older than 10 s.
  A save loaded with the page open shows the old list until Refresh or the next open.
- The controller's Cross/Circle cannot be read while the phone's own controls are held off, so
  Square/Triangle select and back. VISE's own pad layer would read them raw, but it reports no pad on
  the development machine.

## Next stages

- **Stage 2, Homestead:** its bays are coordinates in `mods\Homestead\parking.tsv`, its
  reservations TSVs Luau cannot read; a move into a bay is a different operation (place the car in
  the world), to be designed with what stage 1 learned about live entities.
- **Stage 3, own garages:** new properties need the game's property and garage items (stage 1 knows
  their shapes); whether `_INVENTORY_ADD_ITEM`-style natives can create them is unknown.

## Tests

```powershell
powershell -ExecutionPolicy Bypass -File tools/get-luau.ps1   # once: Luau CLI into tools/luau/
powershell -ExecutionPolicy Bypass -File tests/run.ps1
```

`tests/driver_*.test.luau` run the real driver against a stand-in for VISE (`tests/driver/`).
`tests/test_install.ps1` installs from a copy without git into a temp folder (needs a VISE install
for its two bundled libraries).

Pure modules run under the Luau CLI with no game (tests/stage.ps1 copies scripts/lib into tests/_stage with `require("name")` rewritten to `require("./name")`, since VISE takes bare names and the CLI needs a prefix). The native adapter and the driver are checked
in game with the checklist in the plan.

## License

GPL-3. The catalog is generated from Save Garage's tables (GPL-3).
