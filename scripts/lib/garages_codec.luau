--!strict
-- Byte codecs for the inventory natives: guids, 64-bit addresses, the collection filter and
-- the item struct the collection natives fill. Pure; no vise access.

local Codec = {}

-- Item struct the collection and lookup natives write (verified 2026-12-18 in game):
-- +0x00 guid (16)  +0x10 item id  +0x14 parent guid (16)  +0x24 slot hash  +0x28 flag
-- +0x30 quantity (i64)  +0x38 child count on containers and garage items
export type ItemRow = {
    guid: string,
    item: number,
    parent: string,
    slot: number,
    flag: number,
    qty: number,
    count: number,
    inv: number?,
}

Codec.OUT_BYTES = 256

local TWO32 = 4294967296

function Codec.guid_text(b: buffer, off: number): string
    return string.format("%08X-%08X-%08X-%08X", buffer.readu32(b, off), buffer.readu32(b, off + 4),
        buffer.readu32(b, off + 8), buffer.readu32(b, off + 12))
end

function Codec.guid_bytes(text: string): buffer
    local b = buffer.create(16)
    local i = 0
    for word in string.gmatch(text, "%x+") do
        if i < 4 then
            buffer.writeu32(b, i * 4, tonumber(word, 16) :: number)
        end
        i += 1
    end
    return b
end

function Codec.read_u64(b: buffer, off: number): number
    return buffer.readu32(b, off) + buffer.readu32(b, off + 4) * TWO32
end

function Codec.write_u64(b: buffer, off: number, v: number)
    local hi = math.floor(v / TWO32)
    buffer.writeu32(b, off, v - hi * TWO32)
    buffer.writeu32(b, off + 4, hi)
end

function Codec.addr_text(v: number): string
    local hi = math.floor(v / TWO32)
    return string.format("0x%08X%08X", hi, v - hi * TWO32)
end

function Codec.hex(b: buffer, n: number, from: number?): string
    local parts = {}
    local start = from or 0
    local len = math.min(n, buffer.len(b) - start)
    for i = 0, len - 1 do
        parts[#parts + 1] = string.format("%02X", buffer.readu8(b, start + i))
        if i % 4 == 3 and i < len - 1 then
            parts[#parts + 1] = " "
        end
        if i % 16 == 15 and i < len - 1 then
            parts[#parts + 1] = "| "
        end
    end
    return table.concat(parts)
end

-- Collection filter: sixteen int32 fields, -1 = ignore; int[1] = slot hash; parent guid at
-- 0x24..0x33, all zero = ignore.
function Codec.make_filter(slot_hash: number?): buffer
    local f = buffer.create(64)
    for i = 0, 15 do
        buffer.writei32(f, i * 4, -1)
    end
    if slot_hash ~= nil then
        buffer.writeu32(f, 4, slot_hash)
    end
    buffer.fill(f, 0x24, 0, 16)
    return f
end

function Codec.decode_item(out: buffer): ItemRow
    return {
        guid = Codec.guid_text(out, 0x00),
        item = buffer.readu32(out, 0x10),
        parent = Codec.guid_text(out, 0x14),
        slot = buffer.readu32(out, 0x24),
        flag = buffer.readu32(out, 0x28),
        qty = buffer.readi32(out, 0x30),
        count = buffer.readu32(out, 0x38),
    }
end

return Codec
