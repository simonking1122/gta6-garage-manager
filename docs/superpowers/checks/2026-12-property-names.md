# Property-name probe (Task 9, 2026-12-18)

Question: can the game name its properties, so the app need not carry a catalog?

Budget: one probe iteration, one in-game run. Spent.

What was tried (`scripts/name_probe.luau`, throwaway, deleted): for every property in the catalog plus
0x4B6DC92F, `MISC::_GET_PROPERTY_LABEL_HASH "u32->u32"` with the property hash, then
`VISE::_GET_TEXT_LABEL` (`u32->str`, then `u32,buf,i32->b`) on the result, and
`HUD::DOES_TEXT_LABEL_EXIST "u32->b"`.

Outcome: `_GET_PROPERTY_LABEL_HASH` takes a pointer, not a hash. Every call faulted in the game's
image (`EXCEPTION_ACCESS_VIOLATION reading 0x00000000DF585731`, the hash itself read as an address)
and the game stopped ticking, then died (only the launcher process was left). VISE's trampoline logged the faults, but the run was over. The text
label route was never reached.

Decision: the catalog stays the source of names. The one-spot garage 0x4B6DC92F keeps the fallback
"Garage (1 spot)" until Simon names it (then `tools/catalog_overrides.json`, regenerate).

Not tried, for a later pass with a disassembler rather than guesses: `_GET_PROPERTY_INFO` (likely a
struct out-pointer), `_GET_REAL_ESTATE_HASHES "->u64"` (array pointer, readable with `vise.memory.read`),
and the localized-text natives (`u64` handles).

Later the same day: 0x4B6DC92F is "Store n' Bolt". The game's names turned out to be reachable after
all, through the real-estate records, whose hashes are text keys named in Save Garage's label table.
See `2026-12-estate-locations.md`.
