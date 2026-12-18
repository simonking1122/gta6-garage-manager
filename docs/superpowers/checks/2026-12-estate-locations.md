# Where the garages are (2026-12-18)

Question (Simon): set a waypoint to a garage from the app, without him marking each one by hand.

## What was tried

Four throwaway probes (`tools/probes/garage_loc_probe.luau`, one key press each, every native call
logged before it is made). None faulted.

1. `MAP::_GET_OR_CREATE_BLIP_FOR_LOCATION(property id)` gives blip 0, and
   `SCRIPT::_SYNC_GET_PROPERTY_COORDS(property id, buf)` gives false, for every owned garage.
   A property id is not a map location.
2. The estate natives, with the signatures VISE's own typings note (`sdk/luau/vise.d.luau`):
   `MISC::_GET_REAL_ESTATE_HASHES "->u64"` points at a script array (count at +8, element size at
   +16, data pointer at +0x20, elements inline from +0x28) of 27 hashes. They are a different key
   space from the inventory's property ids; asked with a property id, every per-estate native
   answers with an empty array.
3. Asked with those 27 hashes, `MISC::_GET_REAL_ESTATE_LOTS "u32->h"` returns
   `{pointer, count u32, element size u32}` with 64-byte lots:

   | offset | field |
   |---|---|
   | +0 | lot kind hash; `slotid_vehicle_0..3` (2255FA35, 1142580E, A772847C, D6AA62EB) are parking spots |
   | +4 | unit hash (one per garage unit; 0 for the estate's own lots) |
   | +16 | position x, y, z (f32) |
   | +32 | heading (f32) |
   | +36 | model or type hash |

   `MISC::_GET_REAL_ESTATE_ENTRIES` gives 16-byte entries, `MISC::_GET_ESTATE_GUID` a guid that is
   not the inventory's. Record 6EDEA84D has one parking spot at -978.62, 1378.79, 3.83; Simon stood
   at -978.40, 1382.10 at the Del Rio Boulevard Garage.
4. Nothing in a record names the property id: not the activation hashes
   (`_GET_REAL_ESTATE_ACTIVATION_HASHES`), the owners (`_GET_ESTATE_OWNER_CHARACTERS`: the two
   character hashes), or the owned lists. `MISC::_GET_PLAYER_OWNED_ITEMS` lists the 15 owned
   real-estate hashes. `MISC::_GET_CURRENT_OWNED_ESTATES` lists the estate the player is standing at
   (empty away from one).

## The link

A real-estate hash is the hash of the record's text key, and Save Garage's `engine/textlabels.py`
(the game's on-screen text for ids seen in saves) names 21 of the 27: Thompson Court Garage, Bonita
Court Garage, 7th Avenue Garage, Pegassi Residences Garage and so on. Matching those names to the
catalog's property names gives the table in `tools/catalog_overrides.json` (`locations`: vehicle
lot 0 of each record), which `tools/gen_catalog.py` writes into `Catalog.LOCATIONS`. Del Rio is not
in the label table; it is matched by Simon standing there.

The shipped script calls no estate native: the positions are data, fixed for build 1.0.2.1.

## Not matched yet

| Real-estate record | Lots | Owned by Simon | Candidates |
|---|---|---|---|
| 667C948F Big House Storage Inc, 23901020 Y Hotel, 4FDF20E8 Jason's Keys House | no parking lots in the first 7 | no | |
| 0C91DAF5, 299521C5, 85091AD9, D831FCBC, F4B14CD5 | 1 each | no | no text label seen in a save |

## Settled by elimination

The driver logs every garage it reads with its property id (`read: garage ...`). Simon's list left
two owned properties without a location, BB1C2BF6 (two spots) and 4B6DC92F (one spot), and two
owned records without a property: 42185437 NE 15th Street Garage (two parking spots at -348.79,
1708.18, 2.84) and C00677C7 Store n' Bolt (one at -2924.00, 4213.85, 22.62). The spot counts pair
them: BB1C2BF6 is NE 15th Street Garage (Save Garage called it "Stockyard garage" after its
resource name `property_stockyard_garage`), 4B6DC92F is Store n' Bolt. Both now carry the game's
name and a location in the overrides.

Simon confirmed in game that the waypoint lands on the garage (Del Rio Boulevard, 7th Ave).

Raw probe output: `docs/superpowers/checks/data/2026-12-18-estate-probe3.txt`, `...probe4.txt`.
