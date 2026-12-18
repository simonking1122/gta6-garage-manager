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
