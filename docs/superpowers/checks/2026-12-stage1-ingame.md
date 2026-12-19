# Stage 1 in-game check (2026-12-18)

Game: VODKA 0.7.5, build 1.0.2.1, VISE 0.7.x. Installed with `install.ps1`; `vise.log` showed
`garages: loaded (outdoor moves off)`, the tile registered (`app add id=0x4C415002`) and the icon
decoded 128x128. Log lines quoted below are from `C:\Games\GTAVI\vodka-075\vise.log`.

| # | Check | Result | Log |
|---|-------|--------|-----|
| 1 | Phone home shows a "Garages" tile; opening it shows "Reading garages…" then the list. Expected counts: 18 garages (3 outdoor), 16 cars, "Not in a garage (2)". | ok (first run drew the menu beside the handset, small, keyboard only; rebuilt, see below) | `garages: read: 246 rows, 18 garages (3 outdoor), 16 cars, 2 loose` |
| 2 | Thompson Court shows `2/2 · '78 Tulip M-100, '77 Manana`; 7th Ave shows the '32 Hustler. | ok | |
| 3 | Move the Hustler from 7th Ave to Bonita Court (free): "Moved. Saves with your next game save.", both garages update, the car is physically at Bonita Court. | ok | `move: returned 250000 (invalid 0)`, `move: recheck 1: moved`, re-read 16 cars |
| 4 | Move-to from a car: full garages are grey "full"; outdoor rows are grey "outdoor, not yet enabled". | ok | |
| 5 | Sit in a car and try to move it: "Refused: you are sitting in it". | moot: a car the player sits in is never in a garage, so it cannot be selected; the guard stays as a safety net | |
| 6 | Save, reload, reopen the app: the move persisted. | ok | |

## UI rebuild (same day)

First run: the menu drew in VISE's default 16:9 rectangle (beside the handset on a 3440x1440 window), in the
overlay's small font, took keyboard only, and the arrows and Enter also reached the phone's home grid.

Input probes (`garages_input_probe.luau`, throwaway): VISE sees no pad on this setup (`pad_connected false`).
The game's control reads work for pad and keyboard. A control held off with `PAD::DISABLE_CONTROL_ACTION`
reads as not pressed to every read native (`IS_CONTROL_PRESSED`, `GET_CONTROL_VALUE/NORMAL/UNBOUND_NORMAL`,
`GET_CONTROL_HOW_LONG_AGO`), on pads 0, 1 and 2 alike. The phone's home grid acts on the MENU family
(911CB09E up, 4403F97F down, AD7FCC5B left, 65F9EC5B right, 43DBF61F accept, 308588E6 back) and ignores
the CELL family (6BE9C207/8F87BFD6 up, 8A7B8833 down): holding the MENU family off locked the phone out
for pad and keyboard while the CELL family, X (FBD7B3E6) and Y (D596CFB0) still read. `overlay_set`
refused its arguments (`invalid_arg`).

Result: `garages_input` holds the MENU family off every tick and reads d-pad up/down, X select, Y back,
plus arrows/Enter/Backspace through `vise.input`. `garages_draw` draws inside the phone glass (the 16:9
corners measured by hotcofvie, x scaled about the window's middle for other shapes) with Segoe UI copied
from the machine's Windows fonts at install.

Retest (same day): the page follows the handset prop (`_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND`, corners
in the prop's metres projected with `GET_SCREEN_COORD_FROM_WORLD_COORD "v3,buf,buf->b"`; the sig
`f32,f32,f32,buf,buf` crashes the game, write of null), corners calibrated by eye with the numpad and
baked in. Square selects, Triangle backs, d-pad moves, no leak to the home grid. Found on the way:
text sized per frame loaded a font per size until VISE's font slots ran out and starved hotcofvie's
fonts (sizes now come from the window height); VISE's overlay claim does not stop the home grid
(dropped); VISE sees no pad here (`pad false backend none`), so Cross/Circle cannot be read raw;
Triangle is also vehicle exit, so FEFAB9B4 and CEFD9220 are held off too; a reload loses the home
tile until the next home fill (re-asked every 20 s while the phone is up); VISE reloads on the driver
file only, so install.ps1 stamps the build into it.

## Outdoor bay test (Task 10, 2026-12-18 late)

Local build with `OUTDOOR_MOVES_ENABLED = true`, saves backed up first
(`C:\Games\GTAVI\vodka-home\saves-backup-20261218-before-outdoor-move`). Simon moved the '32 Hustler
(guid ...F845BC56, not Homestead-tracked) from the 7th Ave Garage into the Billionaire penthouse
outdoor bay, spot 1, from the app.

- `garages:` log: `move: returned 120000 (invalid 0)`, then `move: recheck 1: moved`; the next read
  shows the car in the outdoor bay.
- In the world: Simon drove to the Pegassi Residences parking level and the Hustler is parked in a
  marked bay there (screenshot in the session).
- `homestead.log`: 88 new lines over the session, all about its own home d320f240 (doors, bay paint)
  plus two routine parking lines for the car Simon was driving. No line names the Hustler, and none
  is an error or refusal.

Result: pass. Outdoor moves ship enabled.

## Final review (2026-12-19)

Whole-branch review found two driver faults, both reproduced by running the real driver against a
stand-in for VISE and now pinned by `tests/driver_*.test.luau`:

- Move pressed on a list older than 10 s, then the phone closed during the re-read: the move stayed
  armed and the next Refresh sent it. Fixed: a dropped read drops the move waiting on it.
- The list was read only once per script load, so a save reload or a refresh dropped by closing the
  phone left the old list up. Fixed: every open reads again.

Also fixed: `install.ps1` without git (a ZIP download), the property id on unnamed garage rows, slot
reads for all 16 spots the model allows (a read is now 40 collections, about 0.7 s), and glass
corners far off the screen.

Not yet run in game: the build with these fixes. The natives and signatures are unchanged; only the
number of slot reads per pass and when a read starts differ.

### Signature record: the car the player sits in

`ENTITY::_GET_INFO_FOR_ITEM_ON_ENTITY "h,buf,buf->"` (vehicle handle, two 64-byte buffers) ran in
game on 2026-12-18 in the first garage probe with exactly this signature, seated in a car: buffer B
came back with the car's item guid, buffer A with an inventory id. The shipped call in
`scripts/lib/garages_native.luau` (`player_vehicle_guid`) is the same call. The probe script itself
was not kept.

### Left for later (minor findings, not fixed)

- The re-read before a move can change what was confirmed: a car already in the target garage gets
  a same-garage re-slot. Refuse when source equals target.
- The log records the outcome word after a move, not the car's parent guid after it.
- Glass calibration (NUMPAD5 while the page is open) stays on until reload; NUMPAD1 resets saved
  corners whenever the page is open.
- Three native wrappers pass the ped handle without `handle_valid` (`phone_up` runs every tick).
- Impound is excluded by catalog kind only, not by the impound garage items 46E1135F / 5919B7D0.
- The glass fill loop is not clamped to the viewport (far-off quads are refused before it).
- Cars under a container the catalog knows but the app does not model are left out of the list.
