# Garage Manager, stage 1: base-game garages

Date: 2026-12-18. Status: reviewed by builder check; awaiting Simon's approval.

## Intent

Simon plays GTA VI on PC through VODKA (the Xbox Series compatibility layer, game build
1.0.2.1, install `C:\Games\GTAVI\vodka-075`) with the VISE mod loader and the Homestead mod. He
wants to see every garage he owns, the cars parked in each, and move a car from one garage to
another without driving it there. From a phone app in the game, not from a save editor on the desktop.

Three stages, in this order, each its own design:

1. **Base-game garages** (this document): the garages the game itself sells or gives.
2. Homestead support: the parking bays Homestead adds at bought homes.
3. Our own purchasable garages placed around the map.

Simon's words: "its important to me to be able to mange the base game garages so work on that
first and then we will impliment homesteed support then we can do our own".

## Goals

- A phone app, "Garages", that lists owned garages with their occupancy and the cars in each.
- Move a car to a free spot in another owned garage, from that app, while playing.
- Moves use the game's own inventory machinery, so the game saves them like any other change.
- Works for both characters' inventories (they see one shared tree; see Findings).

## Non-goals (stage 1)

- Homestead bays and reservations (stage 2). The app must not touch them.
- Buying, selling or adding garages (stage 3).
- Swapping two cars, moving into an occupied spot, or moving into impound properties.
- Editing the save file. Nothing here reads or writes `vodka-home`.
- Touching cars that are not in a garage (the two rows under the uncollected root, see Findings).
  Stage 1 lists them read-only under "Not in a garage" if cheap, else leaves them out.

## Anti-goals

- Losing a car. A PS5 cross-garage edit in Save Garage once lost one; that is the failure this
  must never reproduce. Every move is a single re-parent of one item into a verified-free spot.
- Crashing the game. The probe's first move attempt crashed it (wrong struct layout). The move
  path must verify every pointer it fabricates before the native call and refuse on any doubt.
- Silent writes. Every move is logged with before and after state.

## Constraints

- **Platform**: VISE Luau script (`scripts/*.luau`, hot-loaded while `enable_luau_watch=true`).
  No DLL build. GPL-3 (Save Garage data is GPL-3; VODKA is GPL-3).
- **Luau sandbox**: natives only inside `vise.on_tick`; no file I/O; no networking;
  `vise.memory.read` only (no write); `vise.storage` is the only persistence.
- **Log rate**: VISE drops lines over 16 per tick per script. All logging goes through a paced queue.
- **Keys**: F9 and F10 belong to `auto_tracker.luau`; F7 and F10 are VODKA's. Phone-app
  navigation uses the game's phone controls, so no global hotkey is needed in stage 1.
- **Names**: Luau cannot read Save Garage's tables at run time, so item id to display name mapping
  must be baked into a generated Luau module.
- **Moves apply asynchronously**: the native returns a transaction id and the tree changes a frame
  or so later. The UI must re-read before showing a result.

## Findings the design rests on (verified in game on 2026-12-18)

Inventory tree, read with `INVENTORY::_INVENTORY_CREATE_ITEM_COLLECTION_WITH_FILTER` /
`_INVENTORY_GET_ITEM_FROM_COLLECTION_INDEX` / `_INVENTORY_RELEASE_ITEM_COLLECTION`:

- Inventory ids: Lucia `0xC0000002`, Jason `0xC0000003` (`_INVENTORY_GET_INVENTORY_OF_CHARACTER`
  with joaat `player_lucia` / `player_jason`). Both return the same property tree.
- Filter struct: 64 bytes, sixteen int32 fields set to -1 (ignore), `int[1]` = slot hash, bytes
  `0x24..0x33` = parent guid, all zero = ignore.
- Item struct returned per row (256-byte buffer, 64 used): `+0x00` guid (16), `+0x10` item id
  (u32), `+0x14` parent guid (16), `+0x24` slot hash (u32), `+0x28` u32 flag (1 on the two
  not-in-garage cars), `+0x30` quantity (i64), `+0x38` u32 = child count on containers and garage
  items (occupancy), something else on cars.
- Slot hashes (joaat): `slotid_property` E99F1E83, `slotid_garage_container` 8D67A626,
  `slotid_garage_container_ambient` BBAA729F, `slotid_garage` 48C26615, `slotid_vehicle_0/1/2`
  2255FA35 / 1142580E / A772847C. Spots beyond 2 are `slotid_vehicle_N` computed with `vise.joaat`.
- Chain: car (slot `slotid_vehicle_N`) → garage item (`garage_01`=B614395B 1 spot, `garage_02`=
  87D55CDE 2 spots, `garage_03`=FB904456 3 spots) → container (`slotid_garage_container`, or
  `_ambient` for the penthouse's outdoor bays) → property (`slotid_property`). Impound properties
  use garage items 46E1135F and 5919B7D0; they are excluded.
- Simon's save: 27 properties, 26 containers, 40 garage items, 16 cars in spots. Two cars
  ('95 Cheetah, Sultan) sit under a root guid no slot filter returns, with the `+0x28` flag set.
- Image base: an array object from `VEHICLE::_GET_ALL_STORED_VEHICLE_STATES(buf, true)` holds a
  static address at `+0`; base = that minus rva `0xABC4750` (or `0x6DF6160` for the other array
  flavour). Base is 64 KiB aligned.

Move, `INVENTORY::_INVENTORY_MOVE_INVENTORY_ITEM(int inv, struct*) -> int transaction id`,
signature `"i32,sbuf->i32"`:

- `+0x00` pointer to a type descriptor whose `+0x10` is `0x9D558BEDBAF47087`. No static
  descriptor exists in the game image; the hash bytes sit in code at rva `0x5EFF19E`, so the
  pointer is `base + 0x5EFF18E`, and the 8 bytes at `base + 0x5EFF19E` must be read back and
  compared before the call. The worker uses the pointer for nothing else (disassembly of the
  worker at rva 0x3EA6630).
- `+0x0C` 8 bytes, left zero. `+0x14` item guid. `+0x24` target parent guid (the garage item's
  guid). `+0x34` slot hash of the target spot. `+0x38` i64 quantity 1.
- Reason is fixed inside the native (joaat `moved`, DFADCFB3). Returned id 0x00130000 on the
  successful test. The game's invalid id lives at rva `0xAB3CD80` (read it to compare).
- Test: '32 Hustler moved Bonita Court → 7th Ave spot 0. Tree re-read showed the new parent;
  Simon found the car physically at 7th Ave.

Other natives in hand: `ENTITY::_GET_INFO_FOR_ITEM_ON_ENTITY(veh, outA, outB)` writes the
inventory id to A and the car's item guid to B (maps the car you sit in to a row);
`VEHICLE::GET_DISPLAY_NAME_FROM_VEHICLE_MODEL` / `GET_MAKE_NAME_FROM_VEHICLE_MODEL` exist for
names once a model hash is known (`_GET_VEHICLE_MODEL_FROM_ITEM` returned 0 with signature
`u32->u64`, unresolved).

## Approaches considered

1. **In-game natives from a VISE Luau script** (chosen). Reads and writes the live inventory
   through the same natives the game's scripts use. Phone app via `scripts/lib/phone_app.luau`.
   Trade-offs: typed-struct natives need the fabricated descriptor pointer; Luau sandbox means
   baked-in name tables; moves are only as persistent as the game's next save. Proven by the probe.
2. **Save-file editing** with Save Garage's engine behind a phone-reachable web page. Trade-offs:
   only works between sessions (quit, edit, reload), Save Garage itself refuses cross-garage moves
   after the PS5 loss, and VODKA's save folder would be edited while the game may autosave.
   Rejected: not "while playing", and the one known data-loss case lives there.
3. **Native DLL mod** (C++ like Homestead). Full memory access, could call game functions
   directly. Trade-offs: toolchain, crashes take the game down with no sandbox, nothing reusable
   from the Luau phone-app library, slower iteration than hot-loaded Luau. Rejected for stage 1;
   revisit only if Luau hits a wall (for example stage 3 needing memory writes).

## Design

### Shape

One VISE script `scripts/garages.luau` plus library modules in `scripts/lib/garages_*.luau`
(loaded with `require`, as hotcofvie does). Modules:

- `garages_tree`: reads the inventory into a model: list of garages (property id, name, container
  guid, garage item guid, capacity, spots[] each free or holding a car), list of not-in-garage
  cars. Pure data out; natives in.
- `garages_move`: the move request. Finds the image base, verifies descriptor bytes, encodes the
  request, calls the native, returns the transaction id. Refuses with a reason string on any check
  failing.
- `garages_catalog`: generated. Maps car item ids to display names (make + model) and property ids
  to garage names and kinds (garage / safehouse / impound / edition). Generated by
  `tools/gen_catalog.py` from Save Garage's `engine/garagedata.py` (MODELS and PROPERTIES tables).
  Regenerate when Save Garage updates; commit the output.
- `garages_log`: paced logger (queue, ≤12 lines per tick, flushed on unload) with prefix
  `garages:`.
- `garages.luau`: phone app screens and the tick driver.

### Phone app

Built on `PhoneApp.create_app` rows (kinds: header, info, action). Screens, each a row set the
app swaps in:

1. **Garages**: one row per garage, label = garage name, detail = `n/cap` and the car names, in
   a fixed order (name). Footer rows: "Not in a garage (2)" if present, "Refresh".
2. **Garage**: header with name and `n/cap`; one row per spot: car name, or "free". Selecting a
   car opens Car.
3. **Car**: header with car name and where it is; action "Move to…"; back.
4. **Move to**: one row per other garage that has a free spot, detail = `free/cap`. Garages
   with no free spot are listed as info rows (greyed) so the user sees why they cannot pick them.
   Selecting one opens Confirm.
5. **Confirm**: info rows "Move <car> from <A> to <B> spot <k>?", actions "Move" and "Cancel".
   "Move" runs the move and shows Result.
6. **Result**: "Moving…" until the re-read (0.5 s, then 2 s) shows the car under the target, then
   "Moved. Saves with your next game save." On failure: the refusal reason or "The game did not
   apply the move" with both reads logged. Back returns to Garages, refreshed.

The tree is read when the app opens and after every move. Reading all slots is ~1,300 rows; do
it across a few ticks (one slot filter per tick) to keep a tick cheap, with a "Loading…" row.

### Move rules

- Stage 1 offers indoor spots only until the outdoor test passes (see Outdoor bays).
- Target spot must be free in a tree read no older than the current screen (re-read right before
  the call if older than 10 s).
- Target spot is the lowest free `slotid_vehicle_N` in the target garage.
- One move in flight at a time. The app ignores "Move" while one is pending.
- Call only when: image base found and 64 KiB aligned, descriptor bytes equal the hash, item guid
  found by `INVENTORY_GET_INVENTORY_ITEM` in the chosen inventory, target garage guid found in the
  tree.
- Inventory passed: the one the car row came from (both work; use Lucia's `0xC0000002` when the
  row appears in both).
- The car the player is sitting in (matched through `_GET_INFO_FOR_ITEM_ON_ENTITY` guid) is not
  offered for moving. Other cars may be moved from anywhere; the app logs a warning line when a
  move is made, since being parked at the source or destination while it applies is untested.
  No proximity check in stage 1 (my call: it needs property coordinates no verified native gives
  yet; the one test move was made away from both garages and worked).
- After: re-read the car by guid at +0.5 s and +2 s. Compare returned id to the game's invalid id.
  Log request bytes, returned id, before and after parents.

### Install and run

- Repo `C:\Claude\gta6-garage-manager`. `install.ps1` copies `scripts/garages.luau`,
  `scripts/lib/garages_*.luau` into `C:\Games\GTAVI\vodka-075\scripts\` (and removes the
  throwaway `garage_probe.luau`). VISE hot-loads them.
- `tools/validate-luau-scripts.py --strict` from the VISE bundle runs on every script before
  install (copy the validator into `tools/` or call the one in `vodka-075`).
- Logging to `vodka-075\vise.log` under prefix `garages:`.

### Testing

- Pure modules (`garages_tree` model building from row structs, free-spot selection, request
  encoding, catalog lookups) take plain tables or buffers and are testable without the game. If a
  Luau command-line runtime is available, write tests there; otherwise the builder stubs `vise`
  in a tiny harness. Which, is left to the plan.
- In-game checklist per release: open app, counts match the probe (16 cars, 15 garage
  properties, 18 garage items of which 5 outdoor), move a
  car to a free spot and find it there, try a full garage (not offered), reload save and confirm
  the move persisted after a game save.

### Outdoor bays (Simon's decision 2026-12-18)

The penthouse, Shore Court and Paradise Garage each carry an `_ambient` container with outdoor
spots beside the indoor garage (penthouse: 3 outdoor, all free in Simon's save). The app lists
them like garages, marked "outdoor". Moving into an outdoor bay is untested: the first such move
is a supervised one-off test (same shape as the Hustler test, logged and read back, Simon checks
the car is there) before the Move-to screen offers outdoor spots. Until then they are listed
and greyed with "outdoor, not yet enabled". The tree model carries `kind = indoor | outdoor`
per garage item.

### Garage names (Simon's decision 2026-12-18)

Two garages have no name in Save Garage's tables: property 72254FB4 (2 spots, holds the '78 Tulip
M-100 and '77 Manana) and 4B6DC92F (1 spot, empty). Simon's in-game map names the first one
**Thompson Court Garage** (map blip card: "Parking Full", '77 Manana, '78 Tulip M-100), so the
catalog gets that name as an override now. The map card itself proves the game holds a display
name and a car list per property, which is what the name probe below goes looking for. The plan budgets a small probe to pull
property display names from the game (candidates: real-estate natives in MISC, text labels via
`HUD::DOES_TEXT_LABEL_EXIST` / `VISE::_GET_TEXT_LABEL` from a label derived from the property
id). If that works it becomes the primary name source with the catalog as fallback; if it fails
within the probe's budget, these two show as "Garage (2 spots)" / "Garage (1 spot)" with the
hex id in the detail line, and the catalog generator gains an overrides table Simon can fill.

## Left to the builder

- Exact row layout and theme of the phone app; how "Not in a garage" is shown.
- Whether to resolve names via game natives (model hash from item id) or the catalog only. The
  catalog is required either way as the fallback.
- How to compute `slotid_vehicle_N` beyond 2 and the capacity of unknown garage items (use the
  child-count field and the highest seen spot index).
- Tick budgeting of the tree read.
- Whether the streamed-in car at the old garage needs deleting (Simon's test found the car at the
  destination; the source was not checked while loaded). Check it in game; if a stale car sits at
  the source, delete that entity when its guid matches a moved row and it is not occupied.

## Risks and open items

- The fabricated descriptor pointer depends on build 1.0.2.1 code bytes (rva `0x5EFF19E`) and the
  static address rvas. A game update breaks the move until the rvas are refreshed; the byte check
  makes that a refusal, not a crash.
- Jason/Lucia ownership of cars is a column in the save (Owners) but not yet identified in the
  item struct. Stage 1 shows all cars to both characters.
- Homestead watches "personal" cars it has registered. Moving such a car with this app may desync
  its reservation. Stage 1 does not know which cars Homestead tracks; stage 2 will.

## Stage 2 and 3 pointers (not designed here)

- Homestead: its bays are coordinates in `mods\Homestead\parking.tsv`; its reservations are TSVs
  Luau cannot read. A move "to a Homestead bay" is a different operation (place the car), to be
  designed with what stage 1 learned about live entities.
- Own garages: new properties need the game's property and garage items (stage 1 knows the
  shapes); whether `_INVENTORY_ADD_ITEM`-style natives can create them is unknown.
