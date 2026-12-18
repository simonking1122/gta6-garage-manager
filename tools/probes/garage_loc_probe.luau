--!strict
-- Probe 2: what do the game's estate natives hold for an owned garage? Not shipped; install.ps1
-- removes it. NUMPAD3 runs it once. One native call per step, logged BEFORE it is made.
-- Signatures are VISE's own ABI notes (sdk/luau/vise.d.luau): plain u32 arguments, pointer or
-- 16-byte returns. Memory behind a returned pointer is read with vise.memory.read, which is
-- checked and cannot fault. The dumps are read offline for coordinates.
-- Probe 1 (blip for location, _SYNC_GET_PROPERTY_COORDS) found nothing for these ids.

local IDS: { { id: number, name: string } } = {
    { id = 0x72254FB4, name = "ThompsonCourt" },
    { id = 0x1D2920C4, name = "BonitaCourt" },
    { id = 0x3CE76600, name = "MitchelAuto" },
    { id = 0xD11302F8, name = "7thAve" },
    { id = 0x25797657, name = "AtlanticCourt" },
    { id = 0x03A8C82A, name = "DelRio" },
    { id = 0x01C675FB, name = "Penthouse" },
}

local function say(fmt: string, ...: any)
    vise.log("locprobe: " .. string.format(fmt, ...))
end

local function hex_of_string(s: string): string
    local out = {}
    for i = 1, #s do
        out[i] = string.format("%02X", string.byte(s, i))
    end
    return table.concat(out)
end

local function dump(tag: string, b: buffer, n: number)
    local off = 0
    while off < n do
        local parts = {}
        local stop = math.min(off + 32, n)
        for i = off, stop - 1 do
            parts[#parts + 1] = string.format("%02X", buffer.readu8(b, i))
        end
        say("D %s +%03X %s", tag, off, table.concat(parts))
        off = stop
    end
end

-- Reads `n` bytes at `addr` and dumps them; then follows the first `follow` qwords that look
-- like heap pointers and dumps 128 bytes behind each.
local function dump_at(tag: string, addr: string, n: number, follow: number)
    local b = vise.memory.read(addr, n)
    if b == nil then
        say("D %s unreadable at %s", tag, addr)
        return
    end
    dump(tag, b, n)
    for q = 0, follow - 1 do
        local lo, hi = buffer.readu32(b, q * 8), buffer.readu32(b, q * 8 + 4)
        if hi > 0 and hi < 0x8000 then
            local child = string.format("0x%08X%08X", hi, lo)
            local cb = vise.memory.read(child, 128)
            if cb ~= nil then
                dump(string.format("%s>q%d", tag, q), cb, 128)
            end
        end
    end
end

local function ptr_call(tag: string, name: string, sig: string, ...: any)
    say("C %s: calling %s", tag, name)
    local res = { pcall(vise.native.call, name, sig, ...) }
    say("C %s: ok=%s ret=%s", tag, tostring(res[1]), tostring(res[2]))
    if res[1] and type(res[2]) == "string" and res[2] ~= "0x0" then
        dump_at(tag, res[2] :: string, 256, 4)
    end
end

local function struct_call(tag: string, name: string, id: number)
    say("C %s: calling %s", tag, name)
    local ok, h = pcall(vise.native.call, name, "u32->h", id)
    if not ok or type(h) ~= "string" then
        say("C %s: ok=%s ret=%s", tag, tostring(ok), tostring(h))
        return
    end
    local raw = h :: string
    say("C %s: ok=true bytes=%s entity=%s", tag, hex_of_string(raw), tostring(vise.native.handle_valid(raw)))
    if #raw >= 8 then
        local b = buffer.fromstring(raw)
        local lo, hi = buffer.readu32(b, 0), buffer.readu32(b, 4)
        if hi > 0 and hi < 0x8000 then
            dump_at(tag, string.format("0x%08X%08X", hi, lo), 128, 2)
        end
    end
    if vise.native.handle_valid(raw) then
        local cok, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", raw, true)
        say("C %s: entity coords ok=%s %s %s %s", tag, tostring(cok), tostring(x), tostring(y), tostring(z))
    end
end

local steps: { () -> () } = {}
local wait = 0
local was_down = false
local ran = false
local status = "NUMPAD3: run (about 15 s)"

local function queue()
    steps[#steps + 1] = function()
        local ok, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
        if ok then
            local cok, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
            say("player ok=%s %s %s %s", tostring(cok), tostring(x), tostring(y), tostring(z))
        end
    end
    steps[#steps + 1] = function()
        ptr_call("owned", "MISC::_GET_CURRENT_OWNED_ESTATES", "->u64")
    end
    steps[#steps + 1] = function()
        ptr_call("rehashes", "MISC::_GET_REAL_ESTATE_HASHES", "->u64")
    end
    for _, p in ipairs(IDS) do
        steps[#steps + 1] = function()
            ptr_call("data:" .. p.name, "MISC::_GET_ESTATE_ENTITY_DATA", "u32->u64", p.id)
        end
        steps[#steps + 1] = function()
            struct_call("entry:" .. p.name, "MISC::_GET_ESTATE_ENTRY_ENTITIES", p.id)
        end
        steps[#steps + 1] = function()
            struct_call("reentries:" .. p.name, "MISC::_GET_REAL_ESTATE_ENTRIES", p.id)
        end
        steps[#steps + 1] = function()
            struct_call("relots:" .. p.name, "MISC::_GET_REAL_ESTATE_LOTS", p.id)
        end
        steps[#steps + 1] = function()
            struct_call("guid:" .. p.name, "MISC::_GET_ESTATE_GUID", p.id)
        end
    end
end

vise.on_tick(function(dt: number)
    if not vise.native.available() then
        return
    end
    if #steps > 0 then
        wait -= dt
        if wait <= 0 then
            local step = table.remove(steps, 1) :: () -> ()
            step()
            wait = 0.3
            if #steps == 0 then
                status = "done, see vise.log"
                say("probe 2 done")
            end
        end
        return
    end
    local down = vise.input.is_down("NUMPAD3")
    if down and not was_down and not ran then
        ran = true
        queue()
        status = "running..."
    end
    was_down = down
end)

vise.ui.on_hud(function()
    vise.ui.draw_rect(20, 20, 460, 34, 0, 0, 0, 0.7, 4)
    vise.ui.draw_text(30, 27, "locprobe 2  " .. status, 1, 1, 1, 1)
end)

say("probe 2 loaded; NUMPAD3 runs it")
