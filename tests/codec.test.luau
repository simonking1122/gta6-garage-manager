--!strict
local H = require("./harness")
local Codec = require("../scripts/lib/garages_codec")

local function hustler_out(): buffer
    local out = buffer.create(256)
    buffer.copy(out, 0x00, H.guid("80000000-00000000-D38E6C71-F845BC56"), 0, 16)
    buffer.writeu32(out, 0x10, 0xCA1CB05D)
    buffer.copy(out, 0x14, H.guid("80000000-00000000-D38E6C71-5DB68174"), 0, 16)
    buffer.writeu32(out, 0x24, 0x2255FA35)
    buffer.writeu32(out, 0x28, 0)
    buffer.writei32(out, 0x30, 1)
    buffer.writeu32(out, 0x38, 21)
    return out
end

H.run({
    decode_hustler_row = function()
        local r = Codec.decode_item(hustler_out())
        H.eq(r.guid, "80000000-00000000-D38E6C71-F845BC56")
        H.eq(r.item, 0xCA1CB05D)
        H.eq(r.parent, "80000000-00000000-D38E6C71-5DB68174")
        H.eq(r.slot, 0x2255FA35)
        H.eq(r.flag, 0)
        H.eq(r.qty, 1)
        H.eq(r.count, 21)
    end,
    filter_layout = function()
        local f = Codec.make_filter(0x48C26615)
        H.eq(buffer.len(f), 64)
        H.eq(buffer.readi32(f, 0), -1)
        H.eq(buffer.readu32(f, 4), 0x48C26615)
        H.eq(buffer.readi32(f, 8), -1)
        for i = 0x24, 0x33 do
            H.eq(buffer.readu8(f, i), 0, "byte " .. i)
        end
    end,
    filter_any = function()
        H.eq(buffer.readi32(Codec.make_filter(nil), 4), -1)
    end,
    u64_roundtrip = function()
        local b = buffer.create(16)
        Codec.write_u64(b, 4, 0x7FF876DC0000)
        H.eq(Codec.read_u64(b, 4), 0x7FF876DC0000)
        H.eq(buffer.readu32(b, 4), 0x76DC0000)
        H.eq(buffer.readu32(b, 8), 0x7FF8)
        H.eq(Codec.addr_text(0x7FF876DC0000), "0x00007FF876DC0000")
    end,
    guid_text_matches_probe = function()
        local text = "80000000-00000000-D38E6C71-F845BC56"
        H.eq(Codec.guid_text(Codec.guid_bytes(text), 0), text)
        H.eq(H.hex(Codec.guid_bytes(text), 16), "00000080 00000000 716C8ED3 56BC45F8")
    end,
    hex_groups = function()
        local b = buffer.create(20)
        for i = 0, 19 do
            buffer.writeu8(b, i, i)
        end
        H.eq(Codec.hex(b, 20), "00010203 04050607 08090A0B 0C0D0E0F | 10111213")
        H.eq(Codec.hex(b, 4, 16), "10111213")
    end,
})
