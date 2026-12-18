--!strict
local H = require("./harness")
local Codec = require("./_stage/garages_codec")
local Log = require("./_stage/garages_log")
local Move = require("./_stage/garages_move")

local BASE = 0x7FF876DC0000
local HASH_HEX = "8770F4BA ED8B559D"
local CAR_GUID = "80000000-00000000-D38E6C71-F845BC56"
local GARAGE_GUID = "80000000-00000000-D38E6C71-F50BA0A7"
local PROBE_REQUEST = "8EF1CB7C F87F0000 00000000 00000000 | 00000000 00000080 00000000 716C8ED3 | 56BC45F8 00000080 00000000 716C8ED3 | A7A00BF5 35FA5522 01000000 00000000"

local function bytes_of(hex: string): buffer
    local clean = string.gsub(string.gsub(hex, "|", ""), " ", "")
    local b = buffer.create(#clean / 2)
    for i = 0, #clean / 2 - 1 do
        buffer.writeu8(b, i, tonumber(string.sub(clean, i * 2 + 1, i * 2 + 2), 16) :: number)
    end
    return b
end

local function u64_bytes(v: number): buffer
    local b = buffer.create(8)
    Codec.write_u64(b, 0, v)
    return b
end

-- A scripted Native. mem: address -> buffer; item: guid -> row; move_tx: value move_item returns.
local function fake(opts: { object: number?, mem: { [number]: buffer }?, item: any?, move_tx: number?, invalid: number? })
    local n: any = { calls = {} }
    n.stored_states_object = function(_): number
        return opts.object or 0x284240000
    end
    n.mem_read = function(_, addr: number, len: number): buffer?
        if opts.invalid ~= nil and addr == BASE + Move.INVALID_TX_RVA then
            local b = buffer.create(4)
            buffer.writeu32(b, 0, opts.invalid)
            return b
        end
        return opts.mem and opts.mem[addr] or nil
    end
    n.move_item = function(_, inv: number, req: buffer): number?
        n.calls[#n.calls + 1] = { inv = inv, req = req }
        return opts.move_tx
    end
    n.item_by_guid = function(_, inv: number, guid: string): any
        return opts.item
    end
    return n
end

local function good_mem(): { [number]: buffer }
    return {
        [0x284240000] = u64_bytes(0x7FF881984750),
        [BASE + Move.TYPE_BYTES_RVA] = bytes_of(HASH_HEX),
    }
end

local function car(): any
    return { guid = CAR_GUID, item = 0xCA1CB05D, name = "'32 Hustler", parent = "80000000-00000000-D38E6C71-5DB68174", slot = 0x2255FA35, inv = 0xC0000002 }
end

local function garage(kind: string, property_kind: string?): any
    return { property = 0xD11302F8, name = "7th Ave Garage", kind = kind, property_kind = property_kind or "garage", guid = GARAGE_GUID,
        container_guid = "80000000-00000000-D38E6C71-F50BA0A6", capacity = 1, occupied = 0,
        spots = { { index = 0, slot = 0x2255FA35, car = nil } } }
end

local function logger()
    local lines = {}
    return lines, Log.new(function(l: string)
        lines[#lines + 1] = l
    end)
end

local function request(n: any, g: any, spot: any, outdoor: boolean?)
    local lines, log = logger()
    local res = Move.request(n, log, 0xC0000002, car(), g, spot, { outdoor_enabled = outdoor or false })
    log:drain()
    return res, lines
end

H.run({
    encode_matches_probe = function()
        local req = Move.encode(0x7FF87CCBF18E, CAR_GUID, GARAGE_GUID, 0x2255FA35)
        H.eq(Codec.hex(req, 64), PROBE_REQUEST)
    end,
    base_via_first_rva = function()
        local base, reason = Move.image_base(fake({ mem = good_mem() }))
        H.eq(base, BASE, tostring(reason))
    end,
    base_via_second_rva = function()
        local mem = good_mem()
        mem[0x284240000] = u64_bytes(BASE + 0x6DF6160)
        local base = Move.image_base(fake({ mem = mem }))
        H.eq(base, BASE)
    end,
    base_refuses_bad_bytes = function()
        local mem = good_mem()
        mem[BASE + Move.TYPE_BYTES_RVA] = bytes_of("00000000 00000000")
        local base, reason = Move.image_base(fake({ mem = mem }))
        H.eq(base, nil)
        H.truthy(string.find(reason :: string, "mismatch"), reason)
    end,
    base_refuses_unaligned = function()
        local mem = good_mem()
        mem[0x284240000] = u64_bytes(0x7FF881984751)
        local base, reason = Move.image_base(fake({ mem = mem }))
        H.eq(base, nil)
        H.truthy(string.find(reason :: string, "aligned"), reason)
    end,
    base_refuses_no_object = function()
        local base, reason = Move.image_base(fake({ object = 0 }))
        H.eq(base, nil)
        H.truthy(string.find(reason :: string, "array object"), reason)
    end,
    request_refuses_taken_spot = function()
        local g = garage("indoor")
        local res = request(fake({}), g, { index = 0, slot = 0x2255FA35, car = car() })
        H.eq(res.ok, false)
        H.eq(res.reason, "spot taken")
    end,
    request_refuses_impound = function()
        local g = garage("indoor", "impound")
        local res = request(fake({}), g, g.spots[1])
        H.eq(res.ok, false)
        H.eq(res.reason, "impound")
    end,
    request_refuses_outdoor_when_disabled = function()
        local g = garage("outdoor")
        local res = request(fake({}), g, g.spots[1], false)
        H.eq(res.ok, false)
        H.eq(res.reason, "outdoor moves disabled")
    end,
    request_refuses_bad_base = function()
        local g = garage("indoor")
        local res, lines = request(fake({ object = 0 }), g, g.spots[1])
        H.eq(res.ok, false)
        H.truthy(string.find(res.reason :: string, "^image base: "), res.reason)
        H.truthy(string.find(lines[#lines], "refused"), lines[#lines])
    end,
    request_refuses_missing_car = function()
        local g = garage("indoor")
        local res = request(fake({ mem = good_mem(), item = nil }), g, g.spots[1])
        H.eq(res.ok, false)
        H.eq(res.reason, "car not found by guid")
    end,
    request_invalid_tx = function()
        local g = garage("indoor")
        local res = request(fake({ mem = good_mem(), item = car(), move_tx = 7, invalid = 7 }), g, g.spots[1])
        H.eq(res.ok, false)
        H.eq(res.reason, "invalid transaction id")
        H.eq(res.tx, 7)
    end,
    request_native_nil = function()
        local g = garage("indoor")
        local res = request(fake({ mem = good_mem(), item = car(), move_tx = nil, invalid = 0xFFFFFFFF }), g, g.spots[1])
        H.eq(res.ok, false)
        H.eq(res.reason, "native returned nil")
    end,
    request_ok = function()
        local g = garage("indoor")
        local n = fake({ mem = good_mem(), item = car(), move_tx = 0x130000, invalid = 0xFFFFFFFF })
        local res, lines = request(n, g, g.spots[1])
        H.eq(res.ok, true, tostring(res.reason))
        H.eq(res.tx, 0x130000)
        H.eq(res.invalid_tx, 0xFFFFFFFF)
        H.eq(#n.calls, 1)
        H.eq(n.calls[1].inv, 0xC0000002)
        H.eq(Codec.hex(n.calls[1].req, 64), PROBE_REQUEST)
        H.truthy(string.find(lines[1], "move: '32 Hustler " .. CAR_GUID, 1, true), lines[1])
        H.truthy(string.find(lines[2], "move: request " .. PROBE_REQUEST, 1, true), lines[2])
        H.truthy(string.find(lines[3], "move: returned 130000 (invalid FFFFFFFF)", 1, true), lines[3])
    end,
    outcome_moved = function()
        local row = car()
        row.parent = GARAGE_GUID
        H.eq(Move.outcome(fake({ item = row }), 0xC0000002, car(), garage("indoor")), "moved")
    end,
    outcome_unchanged = function()
        H.eq(Move.outcome(fake({ item = car() }), 0xC0000002, car(), garage("indoor")), "unchanged")
    end,
    outcome_elsewhere = function()
        local row = car()
        row.parent = "80000000-00000000-D38E6C71-3066FC99"
        H.eq(Move.outcome(fake({ item = row }), 0xC0000002, car(), garage("indoor")), "elsewhere")
    end,
    outcome_missing = function()
        H.eq(Move.outcome(fake({ item = nil }), 0xC0000002, car(), garage("indoor")), "missing")
    end,
})
