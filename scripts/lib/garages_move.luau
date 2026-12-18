--!strict
-- The move: INVENTORY::_INVENTORY_MOVE_INVENTORY_ITEM(inv, struct) re-parents one item into a
-- garage spot. The struct's first qword must point at a type descriptor whose +0x10 holds
-- 0x9D558BEDBAF47087. No static descriptor exists in build 1.0.2.1; the hash bytes sit in code
-- at rva 0x5EFF19E, so the pointer is image base + 0x5EFF18E, verified by reading the bytes back
-- before every call. The native's worker reads nothing else through that pointer (disassembly,
-- 2026-12-18). Wrong struct = game crash, so every check here refuses rather than guesses.

local Codec = require("garages_codec")

local Move = {}

Move.TYPE_BYTES_RVA = 0x5EFF19E
Move.INVALID_TX_RVA = 0xAB3CD80
Move.HASH_BYTES = { 0x87, 0x70, 0xF4, 0xBA, 0xED, 0x8B, 0x55, 0x9D }
Move.VTABLE_RVAS = { 0xABC4750, 0x6DF6160 }
Move.ALIGN = 65536

export type MoveResult = { ok: boolean, reason: string?, tx: number?, invalid_tx: number? }
export type Outcome = "moved" | "unchanged" | "elsewhere" | "missing"

type Car = { guid: string, item: number, name: string, parent: string, slot: number, inv: number? }
type Spot = { index: number, slot: number, car: any? }
type Garage = { name: string, kind: string, property_kind: string, guid: string, spots: { Spot } }

local function bytes_match(b: buffer, want: { number }): boolean
    if buffer.len(b) < #want then
        return false
    end
    for i = 1, #want do
        if buffer.readu8(b, i - 1) ~= want[i] then
            return false
        end
    end
    return true
end

function Move.image_base(native: any): (number?, string?)
    local obj = native:stored_states_object()
    if obj == 0 then
        return nil, "no array object from _GET_ALL_STORED_VEHICLE_STATES"
    end
    local head = native:mem_read(obj, 8)
    if head == nil then
        return nil, string.format("array object %s unreadable", Codec.addr_text(obj))
    end
    local first = Codec.read_u64(head, 0)
    local reasons = {}
    for _, rva in ipairs(Move.VTABLE_RVAS) do
        local base = first - rva
        if base <= 0 or base % Move.ALIGN ~= 0 then
            reasons[#reasons + 1] = string.format("rva %X: base %s not 64 KiB aligned", rva, Codec.addr_text(base))
        else
            local probe = native:mem_read(base + Move.TYPE_BYTES_RVA, 8)
            if probe == nil then
                reasons[#reasons + 1] = string.format("rva %X: type bytes unreadable", rva)
            elseif bytes_match(probe, Move.HASH_BYTES) then
                return base, nil
            else
                reasons[#reasons + 1] = string.format("rva %X: type bytes mismatch %s", rva, Codec.hex(probe, 8))
            end
        end
    end
    return nil, table.concat(reasons, "; ")
end

function Move.encode(type_ptr: number, car_guid: string, garage_guid: string, slot: number): buffer
    local req = buffer.create(64)
    Codec.write_u64(req, 0x00, type_ptr)
    buffer.copy(req, 0x14, Codec.guid_bytes(car_guid), 0, 16)
    buffer.copy(req, 0x24, Codec.guid_bytes(garage_guid), 0, 16)
    buffer.writeu32(req, 0x34, slot)
    buffer.writei32(req, 0x38, 1)
    return req
end

local function refuse(log: any, reason: string): MoveResult
    log:log("move: refused: %s", reason)
    return { ok = false, reason = reason }
end

function Move.request(native: any, log: any, inv: number, car: Car, garage: Garage, spot: Spot, opts: { outdoor_enabled: boolean }): MoveResult
    if spot.car ~= nil then
        return refuse(log, "spot taken")
    end
    if garage.property_kind == "impound" then
        return refuse(log, "impound")
    end
    if garage.kind == "outdoor" and not opts.outdoor_enabled then
        return refuse(log, "outdoor moves disabled")
    end
    local base, berr = Move.image_base(native)
    if base == nil then
        return refuse(log, "image base: " .. tostring(berr))
    end
    local row = native:item_by_guid(inv, car.guid)
    if row == nil then
        return refuse(log, "car not found by guid")
    end
    log:log("move: %s %s from %s -> %s %s spot %d slot %08X", car.name, car.guid, row.parent, garage.name, garage.guid, spot.index, spot.slot)
    local req = Move.encode(base + Move.TYPE_BYTES_RVA - 0x10, car.guid, garage.guid, spot.slot)
    log:log("move: request %s", Codec.hex(req, 64))
    local invalid_buf = native:mem_read(base + Move.INVALID_TX_RVA, 4)
    local invalid = if invalid_buf ~= nil then buffer.readu32(invalid_buf, 0) else nil
    local tx = native:move_item(inv, req)
    log:log("move: returned %s (invalid %s)", if tx then string.format("%X", tx) else "nil", if invalid then string.format("%X", invalid) else "?")
    if tx == nil then
        return { ok = false, reason = "native returned nil", invalid_tx = invalid }
    end
    if invalid ~= nil and tx == invalid then
        return { ok = false, reason = "invalid transaction id", tx = tx, invalid_tx = invalid }
    end
    return { ok = true, tx = tx, invalid_tx = invalid }
end

function Move.outcome(native: any, inv: number, car: Car, garage: Garage): Outcome
    local row = native:item_by_guid(inv, car.guid)
    if row == nil then
        return "missing"
    end
    if row.parent == garage.guid then
        return "moved"
    end
    if row.parent == car.parent then
        return "unchanged"
    end
    return "elsewhere"
end

return Move
