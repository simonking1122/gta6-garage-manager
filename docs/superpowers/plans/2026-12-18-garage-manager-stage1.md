# Garage Manager stage 1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A VISE Luau phone app "Garages" for GTA VI (VODKA 1.0.2.1) that lists every owned base-game garage with its cars and moves a car to a free spot in another garage through the game's own inventory natives.

**Architecture:** Pure Luau modules (log pacing, catalog, buffer codecs, tree model, move request, screen rows) take their dependencies as arguments so they run under the Luau command-line runtime with a stubbed `vise`; one thin driver script (`garages.luau`) wires them to VISE natives, the phone-app library and the tick. Natives are called only from `vise.on_tick`; every move verifies the fabricated type-descriptor pointer bytes before the call and re-reads the tree afterwards.

**Tech Stack:** Luau (VISE `vise-luau.asi`, `--!strict`), `scripts/lib/phone_app.luau` and `game_ui.luau` from the VISE bundle, Python 3 for the catalog generator and the VISE validator, Luau CLI (`luau.exe`) for tests, PowerShell for install.

**Spec:** `docs/superpowers/specs/2026-12-18-garage-manager-stage1-design.md`

## Global Constraints

- Every shipped `.luau` file starts with `--!strict` and passes `python -I tools/validate-luau-scripts.py <file> --strict` with 0 errors, 0 warnings.
- Natives (`vise.native.call`) only inside `vise.on_tick`; never during load, UI callbacks or `vise.ui.on_hud`.
- No file I/O, no networking; `vise.storage` is the only persistence.
- Logging only through `garages_log`; at most 12 lines flushed per tick; prefix `garages: `.
- Shipped script names: `scripts/garages.luau`, `scripts/lib/garages_*.luau`, icon `scripts/garages/icon.png`. Nothing else is copied into the game folder.
- No swap, no move into an occupied spot, no move into a property of kind `impound`, no move into an outdoor (`_ambient`) bay while `OUTDOOR_MOVES_ENABLED` is false.
- Move struct: `+0x00` descriptor pointer = image base + `0x5EFF18E`; verify the 8 bytes at image base + `0x5EFF19E` equal `87 70 F4 BA ED 8B 55 9D` before every call; `+0x0C` zero; `+0x14` item guid; `+0x24` garage item guid; `+0x34` slot hash; `+0x38` i64 1. Signature `"i32,sbuf->i32"`.
- Image base = first qword of the array object from `VEHICLE::_GET_ALL_STORED_VEHICLE_STATES(buf, true)` minus `0xABC4750`, else minus `0x6DF6160`; must be a multiple of 65536.
- Slot hashes: `slotid_property` 0xE99F1E83, `slotid_garage_container` 0x8D67A626, `slotid_garage_container_ambient` 0xBBAA729F, `slotid_garage` 0x48C26615, `slotid_vehicle_N` = joaat(`"slotid_vehicle_" .. N`) (N=0 is 0x2255FA35, 1 is 0x1142580E, 2 is 0xA772847C).
- Garage item capacities: 0xB614395B (`garage_01`) 1, 0x87D55CDE 2, 0xFB904456 3; unknown items: max(child count at `+0x38`, highest occupied spot index + 1, 1).
- Inventories: Lucia 0xC0000002, Jason 0xC0000003; moves use the inventory the row was read from, Lucia's when both have it.
- License GPL-3 (catalog data derives from Save Garage, GPL-3).

## Review Focus

1. Phone closed, save reloaded or character switched while a multi-tick tree read is in flight: the app must drop the partial read and start over, never show a half tree. Test in Task 5 (`collect` reset).
2. A garage with more spots than three (future DLC or an unknown garage item): spot N must map to joaat(`slotid_vehicle_N`), and the free-spot picker must offer the lowest free index. Test in Task 5 (`capacity 4` fixture).
3. A car or property id missing from the catalog: the row shows `Car 1A2B3C4D` / `Garage (n spots)` with the hex id in the detail, never errors. Test in Task 3 (catalog lookups) and Task 7 (row builders).
4. The move native returns the game's invalid transaction id or the descriptor bytes differ (a game update): the app refuses or reports "not applied", logs both reads, and nothing else changes. Test in Task 6.
5. After a move the re-read finds the car neither under the source nor the target garage: the result screen says so with the parent guid, and the Garages screen refreshes from a full read rather than the stale model. Test in Task 7 (result rows from a "somewhere else" outcome).

---

### Task 1: Repo scaffold and Luau test runner

**Files:**
- Create: `README.md`, `LICENSE` (GPL-3 text), `.gitignore` (`tools/luau/`, `__pycache__/`, `*.pyc`)
- Create: `tools/get-luau.ps1`, `tests/run.ps1`, `tests/harness.luau`, `tests/harness.test.luau`
- Copy: `tools/validate-luau-scripts.py` from `C:\Games\GTAVI\vodka-075\tools\validate-luau-scripts.py`

**Interfaces:**
- Produces: `tests/harness.luau` returning `H` with `H.eq(got, want, msg: string?)`, `H.truthy(v, msg)`, `H.err(fn, pattern: string?)`, `H.hex(buf: buffer, n: number): string` (same format as the probe: `"%02X"` bytes, space every 4, `"| "` every 16), `H.joaat(s: string): number` (Jenkins one-at-a-time over the lowercased string, 32-bit), `H.guid(text: string): buffer` (parses `"AAAAAAAA-BBBBBBBB-CCCCCCCC-DDDDDDDD"` into 16 bytes, each word little-endian), `H.run(cases: { [string]: () -> () })` printing `ok <name>` / `FAIL <name>: <err>` and exiting 1 on any failure.
- Produces: `tests/run.ps1` which runs `tools\luau\luau.exe` on every `tests\*.test.luau` and fails on the first non-zero exit.

- [ ] **Step 1: Write `tools/get-luau.ps1`** that downloads the latest `luau-windows.zip` release asset from `https://github.com/luau-lang/luau/releases/latest` into `tools/luau/` and prints the path of `luau.exe`. Downloading is a user-approved action: the implementer asks Simon before running it, stating file name, source and size.

- [ ] **Step 2: Run it**

Run: `powershell -ExecutionPolicy Bypass -File tools/get-luau.ps1` then `tools\luau\luau.exe --version`
Expected: a version string (0.6xx or newer; `require` by relative path needs that).

- [ ] **Step 3: Write `tests/harness.test.luau`** (the failing test for the harness itself):

```lua
--!strict
local H = require("./harness")
H.run({
    joaat_known_slot = function() H.eq(H.joaat("slotid_vehicle_0"), 0x2255FA35) end,
    joaat_known_slot_2 = function() H.eq(H.joaat("slotid_vehicle_2"), 0xA772847C) end,
    guid_roundtrip = function()
        local b = H.guid("80000000-00000000-D38E6C71-F845BC56")
        H.eq(buffer.readu32(b, 12), 0xF845BC56)
        H.eq(H.hex(b, 16), "00000080 00000000 716C8ED3 56BC45F8")
    end,
    err_catches = function() H.err(function() error("boom") end, "boom") end,
})
```

- [ ] **Step 4: Run it to see it fail**

Run: `tools\luau\luau.exe tests\harness.test.luau`
Expected: error, `harness` module not found.

- [ ] **Step 5: Implement `tests/harness.luau`** with the functions in Interfaces. `H.run` iterates names in sorted order so output is stable.

- [ ] **Step 6: Run it to see it pass**, then `tests/run.ps1`

Expected: four `ok` lines, exit 0. `tests/run.ps1` prints the file names it ran and exits 0.

- [ ] **Step 7: Write `README.md`** (what the mod does, the three stages, install, test, the design and plan paths) and commit

```bash
git add README.md LICENSE .gitignore tools/get-luau.ps1 tools/validate-luau-scripts.py tests/run.ps1 tests/harness.luau tests/harness.test.luau
git commit -m "Scaffold repo with Luau test harness"
```

---

### Task 2: Paced logger

**Files:**
- Create: `scripts/lib/garages_log.luau`, `tests/log.test.luau`

**Interfaces:**
- Produces: `Log.new(sink: (string) -> (), prefix: string?, per_tick: number?) -> Logger` (defaults `"garages: "`, 12); `Logger:log(fmt: string, ...any)`, `Logger:flush()` (sends at most `per_tick` queued lines to `sink`, oldest first), `Logger:pending(): number`, `Logger:drain()` (sends everything; for `vise.on_unload`).

- [ ] **Step 1: Write `tests/log.test.luau`**

```lua
local Log = require("../scripts/lib/garages_log")
-- queue_30_flush_12: log 30 lines, flush, sink got 12 lines, pending() == 18; three flushes empty it
-- prefix_and_format: log("car %08X", 0xCA1CB05D) -> sink line == "garages: car CA1CB05D"
-- drain_sends_all: 40 lines, drain(), sink got 40
```
(write each as a case with `H.eq` on the sink's collected table).

- [ ] **Step 2: Run, expect failure** (module not found).

- [ ] **Step 3: Implement `garages_log.luau`** with a table queue and `table.move` compaction (same shape as the probe's `flush_log`).

- [ ] **Step 4: Run tests and the validator** (`python -I tools/validate-luau-scripts.py scripts/lib/garages_log.luau --strict`), expect pass and `0 error(s), 0 warning(s)`.

- [ ] **Step 5: Commit** `git add scripts/lib/garages_log.luau tests/log.test.luau && git commit -m "Add paced logger"`

---

### Task 3: Catalog generator and catalog module

**Files:**
- Create: `tools/gen_catalog.py`, `tools/catalog_overrides.json`, `scripts/lib/garages_catalog.luau` (generated, committed), `tests/catalog.test.luau`, `tests/test_gen_catalog.py`

**Interfaces:**
- Consumes: Save Garage `engine/garagedata.py` at `C:\Claude\save-garage` (path given with `--save-garage`), tuples `MODELS[i] = (model, model_hash, item_id, label, class, ...)` and `PROPERTIES[i] = (id, kind, name, label, storage_item, containers, ...)` with `containers = ((container_item, container_slot, _, garage_item, _), ...)`, kinds `edition | garage | impound | safehouse | story | unavailable`.
- Produces (generated module): `Catalog.CARS: { [number]: string }` item id → label; `Catalog.PROPERTIES: { [number]: { name: string, kind: string } }`; `Catalog.car_name(item: number): string` (label, else `string.format("Car %08X", item)`); `Catalog.property_name(id: number, spots: number?): string` (name, else `"Garage (n spots)"` / `"Garage"`); `Catalog.property_kind(id: number): string` (`"unknown"` when absent); `Catalog.GARAGE_CAPACITY: { [number]: number }` = `{ [0xB614395B]=1, [0x87D55CDE]=2, [0xFB904456]=3 }`.
- `tools/catalog_overrides.json`: `{ "properties": { "0x72254FB4": { "name": "Thompson Court Garage", "kind": "garage" } }, "cars": {} }`; overrides win over Save Garage rows; a property only in overrides is added.

- [ ] **Step 1: Write `tests/test_gen_catalog.py`** (pytest or plain asserts, run with `python -I`): generating into a temp file yields a module containing `[0xCA1CB05D] = "'32 Hustler"`, `[0x72254FB4] = { name = "Thompson Court Garage", kind = "garage" }`, `[0x01C675FB] = { name = "Billionaire penthouse", kind = "safehouse" }`, `[0xDF585731] = { ..., kind = "impound" }`, and that a label with a `"` or `\` is escaped (`string.format("%q")`-style output).

- [ ] **Step 2: Run, expect failure** (no generator).

- [ ] **Step 3: Implement `tools/gen_catalog.py --save-garage <repo> --overrides tools/catalog_overrides.json --out scripts/lib/garages_catalog.luau`**: imports `garagedata` with `sys.path`, writes a `--!strict` module with a `-- GENERATED by tools/gen_catalog.py from Save Garage garagedata.py; do not edit` header, keys as `[0x%08X]`, sorted. Unnamed properties (empty label) still get a kind entry with `name = ""`.

- [ ] **Step 4: Generate and run both test files**

Run: `python -I tools/gen_catalog.py --save-garage C:\Claude\save-garage --overrides tools/catalog_overrides.json --out scripts/lib/garages_catalog.luau`, `python -I tests/test_gen_catalog.py`, then `tests\catalog.test.luau` with cases: `hustler_named` (`car_name(0xCA1CB05D) == "'32 Hustler"`), `unknown_car_hex` (`car_name(0x12345678) == "Car 12345678"`), `thompson_override`, `unnamed_property_label` (`property_name(0x4B6DC92F, 1) == "Garage (1 spot)"`, `property_name(0x4B6DC92F, 2) == "Garage (2 spots)"`, `property_name(0x4B6DC92F) == "Garage"`), `impound_kind` (`property_kind(0xDF585731) == "impound"`), `unknown_kind`.
Expected: all pass; validator clean on the generated file.

- [ ] **Step 5: Commit** generator, overrides, generated module, tests: `git commit -m "Add catalog generated from Save Garage data"`

---

### Task 4: Buffer codecs and native adapter

**Files:**
- Create: `scripts/lib/garages_codec.luau`, `scripts/lib/garages_native.luau`, `tests/codec.test.luau`

**Interfaces:**
- Produces (`garages_codec`, pure): `Codec.guid_text(b: buffer, off: number): string` (four `%08X` words joined by `-`, same as the probe); `Codec.guid_bytes(text: string): buffer`; `Codec.read_u64(b, off): number`; `Codec.write_u64(b, off, v: number)`; `Codec.addr_text(v: number): string` (`"0x%016X"` built from hi/lo words); `Codec.hex(b: buffer, n: number, from: number?): string`; `Codec.make_filter(slot_hash: number?): buffer` (64 bytes, int32 -1 ×16, `int[1]` = slot, bytes 0x24..0x33 zero); `Codec.decode_item(out: buffer): ItemRow` where `ItemRow = { guid: string, item: number, parent: string, slot: number, flag: number, qty: number, count: number }` from offsets `+0`, `+0x10`, `+0x14`, `+0x24`, `+0x28`, `+0x30`, `+0x38`.
- Produces (`garages_native`): `Native.new(vise_like: any, log: Logger) -> Native` with methods that wrap exact native names and signatures: `inventory_of(char_hash: number): number?` (`INVENTORY::_INVENTORY_GET_INVENTORY_OF_CHARACTER "u32->i32"`, nil for 0/-1), `collection_open(inv, slot_hash?): (coll: number?, count: number)` (`_INVENTORY_CREATE_ITEM_COLLECTION_WITH_FILTER "i32,buf,buf->i32"`), `collection_row(coll, index): ItemRow?` (`_INVENTORY_GET_ITEM_FROM_COLLECTION_INDEX "i32,i32,buf->b"` with a 256-byte out), `collection_close(coll)` (`_INVENTORY_RELEASE_ITEM_COLLECTION "i32->"`), `item_by_guid(inv, guid_text): ItemRow?` (`INVENTORY::INVENTORY_GET_INVENTORY_ITEM "i32,buf,buf,b->b"`, last arg false), `stored_states_object(): number` (`VEHICLE::_GET_ALL_STORED_VEHICLE_STATES "buf,b->"` with a 16-byte buffer and `true`, returns the qword at 0), `mem_read(addr: number, n: number): buffer?` (`vise.memory.read(Codec.addr_text(addr), n)`, string results converted with `buffer.fromstring`), `move_item(inv, req: buffer): number?` (`INVENTORY::_INVENTORY_MOVE_INVENTORY_ITEM "i32,sbuf->i32"`), `player_vehicle_guid(): string?` (`PLAYER::PLAYER_PED_ID "->h"`, `PED::GET_VEHICLE_PED_IS_USING "h,b->h"` with false, `ENTITY::_GET_INFO_FOR_ITEM_ON_ENTITY "h,buf,buf->"`, guid = `Codec.guid_text(B, 0)`; nil when no valid vehicle). Every method `pcall`s the call and logs `"native X failed: err"` on failure, returning nil.

- [ ] **Step 1: Write `tests/codec.test.luau`** using the probe's recorded bytes:

```lua
-- decode_hustler_row: out buffer built from
--   guid 80000000-00000000-D38E6C71-F845BC56, item 0xCA1CB05D at +0x10,
--   parent 80000000-00000000-D38E6C71-5DB68174 at +0x14, slot 0x2255FA35 at +0x24,
--   +0x28 = 0, +0x30 = 1, +0x38 = 21
--   -> decode_item gives exactly those fields
-- filter_layout: make_filter(0x48C26615): readi32 at 0 == -1, readu32 at 4 == 0x48C26615,
--   readi32 at 8 == -1, bytes 0x24..0x33 all zero, len 64
-- filter_any: make_filter(nil) has readi32 at 4 == -1
-- u64_roundtrip: write_u64 then read_u64 of 0x7FF876DC0000 equals; addr_text == "0x00007FF876DC0000"
-- guid_text_matches_probe: guid_text(guid_bytes("80000000-00000000-D38E6C71-F845BC56"), 0) == same text
```

- [ ] **Step 2: Run, expect failure.**

- [ ] **Step 3: Implement `garages_codec.luau`** (bodies are the probe's helpers) and `garages_native.luau` (no test in CLI; its correctness is covered by the in-game checklist in Task 8).

- [ ] **Step 4: Run tests and the validator on both files**, expect pass and clean.

- [ ] **Step 5: Commit** `git commit -m "Add buffer codecs and native adapter"`

---

### Task 5: Tree model

**Files:**
- Create: `scripts/lib/garages_tree.luau`, `tests/tree.test.luau`, `tests/fixtures/rows.luau`

**Interfaces:**
- Consumes: `ItemRow`, `Catalog`, `Native` (Task 3, 4).
- Produces: `Tree.build(rows: { ItemRow }, catalog: Catalog, joaat: (string) -> number) -> Model` (pure) where
  ```
  Model = { garages: { Garage }, loose: { Car }, cars: number, read_at: number? }
  Garage = { property: number, name: string, kind: "indoor" | "outdoor", property_kind: string,
             guid: string, container_guid: string, capacity: number, occupied: number,
             spots: { Spot } }           -- spots[i] is spot index i-1
  Spot = { index: number, slot: number, car: Car? }
  Car = { guid: string, item: number, name: string, parent: string, slot: number, inv: number? }
  ```
  Rules: garages sorted by `name` then `kind` (indoor first); properties of kind `impound` excluded; a garage item under a `slotid_garage_container_ambient` container is `kind = "outdoor"`; capacity per Global Constraints; a car whose parent is no garage item goes to `loose`; `cars` = total cars (spots + loose); `Car.inv` is the inventory the row was read from, and when the same guid was read from both inventories, Lucia's (0xC0000002).
- Produces: `Tree.free_spot(g: Garage): Spot?` (lowest index with no car); `Tree.find_car(m: Model, guid: string): (Car?, Garage?)`; `Tree.targets(m: Model, from: Garage, outdoor_enabled: boolean): { Garage }` (garages ≠ `from` with a free spot, `property_kind ~= "impound"`, outdoor only when enabled).
- Produces: `Tree.collector(native: Native, inv_ids: { number }, slots: { number }) -> Collector` with `Collector:step(): boolean` (opens one (inv, slot) collection per call, reads all its rows, closes it, returns true when every pair is done), `Collector:rows(): { ItemRow }` (each row carries `inv`), `Collector:reset()`. Slots list = `{ property, container, ambient, garage, slotid_vehicle_0 .. slotid_vehicle_7 }`.

- [ ] **Step 1: Write `tests/fixtures/rows.luau`** returning the rows below as `ItemRow`s (guids as text, numbers as hex):

| row | guid (last word) | item | parent (last word) | slot | count |
|---|---|---|---|---|---|
| Thompson Court property | D38E6C71-5B07C8E8 | 72254FB4 | D38E6C71-3066FC9C | E99F1E83 | 1 |
| its container | 5B07C8E9 | 6DBB8EDF | 5B07C8E8 | 8D67A626 | 1 |
| its garage_02 | 5B07C8EA | 87D55CDE | 5B07C8E9 | 48C26615 | 2 |
| '78 Tulip M-100 | F48CF155 | 69F6929E | 5B07C8EA | 2255FA35 (spot 0) | 38 |
| '77 Manana | 7537ED14 | E74AD09B | 5B07C8EA | 1142580E (spot 1) | 33 |
| Penthouse property | 25767611-E9FB4C9A | 01C675FB | 3066FC9C | E99F1E83 | 1 |
| ambient container | E9FB4C9B | 29A5F3A0 | E9FB4C9A | BBAA729F | 1 |
| outdoor garage_03 | E9FB4C9C | FB904456 | E9FB4C9B | 48C26615 | 0 |
| indoor container | E9FB4C9D | 39A4CA32 | E9FB4C9A | 8D67A626 | 1 |
| indoor garage_03 | E9FB4C9E | FB904456 | E9FB4C9D | 48C26615 | 3 |
| '65 Chino / Schafter S / Growler | 4BA92136 / F50FB695 / 704331EF | 7A0C9E46 / 308367B5 / FD5F2FCB | E9FB4C9E | spots 0 / 1 / 2 | |
| Impound property | 3066FCDA | DF585731 | 3066FC9D | E99F1E83 | 1 |
| its container / garage | 3066FCDB / 3066FCDC | 7BCB4ABA / 46E1135F | 3066FCDA / 3066FCDB | 8D67A626 / 48C26615 | |
| '95 Cheetah (loose) | 895E2E5B-EBF39F89 | E318F7DF | D38E6C71-3066FC99 | 2255FA35 | flag 1 |
| 4-spot test garage (invented) | AAAA0001 | 12345678 | AAAA0000 (container of property 4B6DC92F) | 48C26615 | 1 |
| car in its spot 3 | AAAA0002 | CA1CB05D | AAAA0001 | joaat("slotid_vehicle_3") | |

(Guids share the prefix `80000000-00000000-` unless shown.)

- [ ] **Step 2: Write `tests/tree.test.luau`** cases: `counts` (3 garages visible: Thompson Court indoor, penthouse indoor, penthouse outdoor, plus the 4-spot one = 4; impound absent; `cars == 7`, `#loose == 1`); `thompson_full` (capacity 2, occupied 2, `free_spot == nil`, spot names in order Tulip then Manana); `penthouse_kinds` (one `indoor` with occupied 3, one `outdoor` with occupied 0 and capacity 3); `four_spot_capacity` (capacity 4, `free_spot().index == 0`, spot 3 holds the Hustler with slot == joaat("slotid_vehicle_3")); `unnamed_property_label` (name `"Garage (4 spots)"`); `targets_indoor_only` (from Thompson Court, outdoor disabled → only the 4-spot garage, not penthouse indoor (full), not outdoor); `targets_outdoor_enabled` (adds penthouse outdoor); `sorted_by_name`; `find_car_hustler` returns garage with property 0x4B6DC92F; `collector_reset` (a fake Native whose `collection_open` counts calls: after 2 steps `reset()` then `rows()` is empty and the next step reopens pair 1).

- [ ] **Step 3: Run, expect failure.**

- [ ] **Step 4: Implement `garages_tree.luau`.** Build: index rows by guid; for each row with slot `slotid_garage`, walk parent → container → property; skip when the property kind is `impound`; capacity from `Catalog.GARAGE_CAPACITY` else the rule; spots filled from rows whose parent is the garage guid, index = the N whose joaat matches (precompute 0..15); leftover cars (slot is a vehicle slot, parent not a garage) → `loose`.

- [ ] **Step 5: Run tests and the validator**, expect pass and clean.

- [ ] **Step 6: Commit** `git commit -m "Add garage tree model and collector"`

---

### Task 6: Move request

**Files:**
- Create: `scripts/lib/garages_move.luau`, `tests/move.test.luau`

**Interfaces:**
- Consumes: `Native`, `Codec`, `Car`, `Garage`, `Spot`, `Logger`.
- Produces: `Move.image_base(native: Native): (number?, string?)` (array object → first qword → try rvas `0xABC4750` then `0x6DF6160`; alignment and hash-byte checks; the reason string lists what failed); `Move.encode(type_ptr: number, car_guid: string, garage_guid: string, slot: number): buffer` (64 bytes per Global Constraints); `Move.request(native: Native, log: Logger, inv: number, car: Car, garage: Garage, spot: Spot, opts: { outdoor_enabled: boolean }): MoveResult` where `MoveResult = { ok: boolean, reason: string?, tx: number?, invalid_tx: number? }`; `Move.outcome(native, inv, car: Car, garage: Garage): "moved" | "unchanged" | "elsewhere" | "missing"` (re-read by guid and compare parent). Constants `Move.TYPE_BYTES_RVA = 0x5EFF19E`, `Move.INVALID_TX_RVA = 0xAB3CD80`, `Move.HASH_BYTES`.
- Refusals (in this order, each with its reason text): `"spot taken"` when `spot.car ~= nil`; `"impound"`; `"outdoor moves disabled"` when `garage.kind == "outdoor"` and `opts.outdoor_enabled` is false; `"image base: <detail>"`; `"car not found by guid"` when `item_by_guid` returns nil; `"native returned nil"`; `"invalid transaction id"` when `tx == invalid_tx`.

- [ ] **Step 1: Write `tests/move.test.luau`** with a fake `Native` table (functions returning scripted values) and cases:
  - `encode_matches_probe`: `Move.encode(0x7FF87CCBF18E, "80000000-00000000-D38E6C71-F845BC56", "80000000-00000000-D38E6C71-F50BA0A7", 0x2255FA35)` hex equals `"8EF1CB7C F87F0000 00000000 00000000 | 00000000 00000080 00000000 716C8ED3 | 56BC45F8 00000080 00000000 716C8ED3 | A7A00BF5 35FA5522 01000000 00000000"`.
  - `base_via_first_rva`: fake `stored_states_object` → 0x284240000; `mem_read(0x284240000, 8)` → bytes of 0x7FF881984750; `mem_read(0x7FF876DC0000 + 0x5EFF19E, 8)` → hash bytes; result 0x7FF876DC0000.
  - `base_refuses_bad_bytes`: same but the 8 bytes differ → nil, reason contains `"mismatch"`.
  - `base_refuses_unaligned`: first qword 0x7FF881984751 → nil, reason contains `"aligned"`.
  - `request_refuses_taken_spot`, `request_refuses_outdoor_when_disabled`, `request_refuses_impound`, `request_invalid_tx` (fake `move_item` returns 7, `mem_read` of invalid id returns 7 → `ok == false`, reason `"invalid transaction id"`), `request_ok` (returns 0x130000, invalid 0xFFFFFFFF → `ok == true`, `tx == 0x130000`; the fake records the buffer passed and the test checks its hex equals the encode result).
  - `outcome_moved` / `outcome_unchanged` / `outcome_missing` from a fake `item_by_guid`.

- [ ] **Step 2: Run, expect failure.**

- [ ] **Step 3: Implement `garages_move.luau`.** `request` logs, in order: `"move: <car name> <guid> from <parent> -> <garage name> <guid> spot <n> slot <hash>"`, `"move: request <hex>"`, `"move: returned <tx> (invalid <id>)"`, or `"move: refused: <reason>"`.

- [ ] **Step 4: Run tests and the validator**, expect pass and clean.

- [ ] **Step 5: Commit** `git commit -m "Add move request with descriptor verification"`

---

### Task 7: Screens (pure row builders)

**Files:**
- Create: `scripts/lib/garages_screens.luau`, `tests/screens.test.luau`

**Interfaces:**
- Consumes: `Model`, `Garage`, `Car`, `Spot`, `MoveResult`, outcome strings (Tasks 5, 6); `AppRow` shape from `phone_app.luau`: `{ kind, label, detail?, on_select? }`.
- Produces: `Screens.garages(m: Model, a: Actions): { AppRow }`; `Screens.garage(g: Garage, a): { AppRow }`; `Screens.car(c: Car, g: Garage, a): { AppRow }`; `Screens.move_to(m: Model, from: Garage, outdoor_enabled: boolean, a): { AppRow }`; `Screens.confirm(c: Car, from: Garage, to: Garage, spot: Spot, a): { AppRow }`; `Screens.result(state: "moving" | "moved" | "unchanged" | "elsewhere" | "missing" | "refused", detail: string?, a): { AppRow }`; `Screens.loading(): { AppRow }`. `Actions = { open_garage: (Garage) -> (), open_car: (Car, Garage) -> (), open_move_to: (Car, Garage) -> (), confirm: (Car, Garage, Garage, Spot) -> (), do_move: () -> (), cancel: () -> (), back: () -> (), refresh: () -> () }`.
- Copy pinned by the spec: garage row label = name, detail = `"n/cap · car, car"` (`"n/cap · empty"` when none); outdoor garages append `" (outdoor)"` to the label; in `move_to`, garages without a free spot are `kind = "info"` rows with detail `"full"`; outdoor garages while disabled are `info` rows with detail `"outdoor, not yet enabled"`; confirm rows: `info` `"Move <car>"`, `info` `"from <A> to <B>, spot <k+1>"`, `action` `"Move"`, `action` `"Cancel"`; result: `"Moving…"`, `"Moved. Saves with your next game save."`, `"The game did not apply the move."`, `"The car is somewhere else now: <detail>"`, `"The car was not found: <detail>"`, `"Refused: <detail>"`; a `"Not in a garage (n)"` header with one info row per loose car when `#loose > 0`; `"Refresh"` action last.

- [ ] **Step 1: Write `tests/screens.test.luau`** against the Task 5 fixture model: `garages_rows` (first row label `"Billionaire penthouse"`, detail `"3/3 · '65 Chino, Schafter S, Growler"`; the outdoor row label ends with `"(outdoor)"` and detail `"0/3 · empty"`; last action is `"Refresh"`; a `"Not in a garage (1)"` header present); `move_to_rows` (from Thompson Court, outdoor disabled: penthouse indoor is `info` `"full"`, penthouse outdoor is `info` `"outdoor, not yet enabled"`, the 4-spot garage is `action`); `confirm_rows` (exact four rows); `result_rows` for every state; `unknown_car_hex_in_rows` (a car with item 0x12345678 shows `"Car 12345678"`).

- [ ] **Step 2: Run, expect failure.**

- [ ] **Step 3: Implement `garages_screens.luau`** (pure; `on_select` closures call `Actions`).

- [ ] **Step 4: Run tests and the validator**, expect pass and clean.

- [ ] **Step 5: Commit** `git commit -m "Add phone app screens"`

---

### Task 8: Driver script, icon, install, in-game check

**Files:**
- Create: `scripts/garages.luau`, `tools/gen_icon.py`, `scripts/garages/icon.png`, `install.ps1`
- Modify: `README.md` (install and in-game checklist)

**Interfaces:**
- Consumes: everything above; `PhoneApp.create_app`, `PhoneApp.register_home`, `app:set_rows`, `app:handle_input`, `app:draw`, `app.visible`, `GameUI.update()` from `scripts/lib/game_ui.luau`, `vise.gameui.phone.is_open()`.
- Produces: the shipped mod. Constants at the top: `OUTDOOR_MOVES_ENABLED = false`, `READ_STALE_S = 10`, `RECHECK_S = { 0.5, 2.0 }`, `CHARACTERS = { lucia = 0xD058819F, jason = 0x072B3FF4 }`.

- [ ] **Step 1: Write `tools/gen_icon.py`** producing a 128×128 PNG (a car silhouette or the letter G on a dark round square; pure Python with `zlib` + `struct`, no PIL) to `scripts/garages/icon.png`; run it; commit the PNG.

- [ ] **Step 2: Write `scripts/garages.luau`**:
  - On load: `require` the libs (`garages_log`, `garages_codec`, `garages_native`, `garages_catalog`, `garages_tree`, `garages_move`, `garages_screens`, `phone_app`, `game_ui`), create `Log.new(vise.log)`, `app = PhoneApp.create_app({ id = "garages", title = "Garages", rows = Screens.loading(), on_back = ... })`, `PhoneApp.register_home({ id = "garages", label = "Garages", icon_path = "garages/icon.png", on_open = function() app.visible = true; request_read() end })`.
  - Tick: `log:flush()`; `GameUI.update()`; if `vise.native.available()` and the app is visible: resolve inventories once (`inventory_of` for both characters), step the `Collector` (one step per tick) until done, then `Tree.build` → model → `Screens.garages`; `app:handle_input()`; run pending rechecks (`Move.outcome` at `RECHECK_S` offsets, then `Screens.result`, then a fresh read); hide the app when `vise.gameui.phone.is_open()` turns false; `on_back` walks screens Garages ← Garage ← Car ← Move-to ← Confirm.
  - Move: one move in flight at a time (`do_move` is ignored while a move or its rechecks are pending); before `do_move`, if the model is older than `READ_STALE_S`, re-read first and re-check the spot; if `native:player_vehicle_guid()` equals the car's guid, show `result("refused", "you are sitting in it")`; log `"move: made with the player at an unknown distance from both garages"` (the spec's warning line).
  - `vise.ui.on_hud`: `app:draw()` when visible. `vise.on_unload`: `log:drain()`.

- [ ] **Step 3: Validate** `python -I tools/validate-luau-scripts.py scripts/garages.luau --strict` and every `scripts/lib/garages_*.luau`; expected `0 error(s), 0 warning(s)`.

- [ ] **Step 4: Write `install.ps1`**: validates every shipped file (fails on any error), copies `scripts/garages.luau`, `scripts/lib/garages_*.luau`, `scripts/garages/icon.png` into `C:\Games\GTAVI\vodka-075\scripts\` (parameter `-GameScripts` with that default), deletes `garage_probe.luau` there if present, prints what it copied.

- [ ] **Step 5: Run `install.ps1`** with the game running (VISE hot-loads). Read `C:\Games\GTAVI\vodka-075\vise.log` for `garages:` lines and any `[ERROR]`/`[WARN]` naming `garages.luau`. Expected: a `garages: loaded` line, no errors, no dropped-line warning.

- [ ] **Step 6: In-game checklist** (Simon, with the log read after each line):
  1. Phone home shows a "Garages" tile; opening it shows "Loading…" then the garage list; counts: 15 garage properties, 18 garage items of which 5 outdoor, 16 cars (+ "Not in a garage (2)").
  2. Thompson Court shows `2/2 · '78 Tulip M-100, '77 Manana`; 7th Ave shows the '32 Hustler.
  3. Move the Hustler back from 7th Ave to Bonita Court (free): result "Moved…", both garages update, the car is physically at Bonita Court.
  4. Open Move-to from a car in a full-everything situation: full garages are grey "full"; outdoor rows are grey "outdoor, not yet enabled".
  5. Sit in a car and try to move it: "Refused: you are sitting in it".
  6. Save the game, reload, reopen the app: the move persisted.
  Record each result in `docs/superpowers/checks/2026-12-stage1-ingame.md` with the log lines.

- [ ] **Step 7: Commit** `git add scripts/garages.luau scripts/garages/icon.png tools/gen_icon.py install.ps1 README.md docs/superpowers/checks && git commit -m "Add Garages phone app driver and installer"`

---

### Task 9: Property-name probe (time-boxed)

**Files:**
- Create: `docs/superpowers/checks/2026-12-property-names.md`; maybe modify `scripts/lib/garages_native.luau`, `scripts/lib/garages_tree.luau`, `tools/catalog_overrides.json`

Budget: one probe script iteration plus one in-game run. Stop at the budget either way.

- [ ] **Step 1: Write a throwaway `scripts/name_probe.luau`** (paced log, F8 to run) that, for each property row, tries in order and logs what comes back: (a) `HUD::DOES_TEXT_LABEL_EXIST "str->b"` + `VISE::_GET_TEXT_LABEL "u32,buf,i32"` with the property `name` from the catalog (for example `property_starlet_garage`, and that name with `_NAME`, `_TITLE` suffixes); (b) `MISC::_GET_REAL_ESTATE_HASHES` array → for each hash try the same label forms with the hash; (c) any native in `profiles/natives.1.0.2.1.json` whose name contains `ESTATE` and `NAME` or `LABEL` with the signatures `u32->str`, `u32->u32`. Log a summary line per property: `names: <id> <best text or none>`.

- [ ] **Step 2: Run in game**, read the log, write the outcome file: which native/label form produced "Thompson Court Garage" for 0x72254FB4 and a name for 0x4B6DC92F, or that none did.

- [ ] **Step 3a (works):** add `Native.property_name(id: number): string?` with the winning calls, make `Tree.build` take an optional `names: { [number]: string }` map that wins over the catalog, fill it in the driver during the read; add a tree test for the override map. Commit `"Read property names from the game"`.

- [ ] **Step 3b (fails):** add 0x4B6DC92F to `tools/catalog_overrides.json` with the name Simon gives (ask him; keep `"Garage (1 spot)"` until he does), regenerate the catalog, commit `"Record property-name probe outcome"`.

- [ ] **Step 4:** delete `scripts/name_probe.luau` from the game folder and the repo.

---

### Task 10: Outdoor bay test and enablement

**Files:**
- Modify: `scripts/garages.luau` (`OUTDOOR_MOVES_ENABLED`), `docs/superpowers/checks/2026-12-stage1-ingame.md`

- [ ] **Step 1:** With Simon present, temporarily set `OUTDOOR_MOVES_ENABLED = true` via a local edit (not committed), install, move one car that is not Homestead-tracked (pick from the app) into the penthouse outdoor bay spot 0, read the log, have Simon check the car is physically in the outdoor bay and that `homestead.log` has no new complaint about it.

- [ ] **Step 2 (passed):** commit `OUTDOOR_MOVES_ENABLED = true` with the check record: `"Enable outdoor bay moves after supervised test"`.

- [ ] **Step 2 (failed):** keep `false`, record what happened (log lines, where the car ended up), and move the car back if it moved; commit the record only.

---

### Task 11: Backups and stage-1 wrap

- [ ] **Step 1:** Add to `README.md` the save backup habit (copy `C:\Games\GTAVI\vodka-home\data\7952987A\saves` before first use; the 2026-12-18 backup path), the known limits from the spec's Risks section, and the stage 2 / 3 pointers.
- [ ] **Step 2:** Run `tests/run.ps1`, `python -I tests/test_gen_catalog.py`, and the validator over `scripts/`; all green.
- [ ] **Step 3:** Commit `"Document stage 1 limits and backups"`; create the GitHub repository `simonking1122/gta6-garage-manager` (Simon's account; ask before pushing) and push `main`.
