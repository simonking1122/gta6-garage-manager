--!strict
-- Probe 3: the game's real-estate records. Not shipped; install.ps1 removes it. NUMPAD3 runs it.
-- Probe 2 showed MISC::_GET_REAL_ESTATE_HASHES gives 27 hashes (a different key space from the
-- inventory's property ids) and that the per-estate natives return {pointer, count, element
-- size}: entries are 16 bytes each, lots 64 bytes each, entry entities 4. This probe asks each
-- of the 27 for its entries, lots, entry entities, guid and data, and dumps the arrays.
-- Signatures are VISE's own ABI notes; memory is read with vise.memory.read (checked).

local function say(fmt: string, ...: any)
    vise.log("locprobe: " .. string.format(fmt, ...))
end

local function hex(b: buffer, from: number, n: number): string
    local parts = {}
    for i = from, from + n - 1 do
        parts[#parts + 1] = string.format("%02X", buffer.readu8(b, i))
    end
    return table.concat(parts)
end

local function dump(tag: string, b: buffer, n: number)
    local off = 0
    while off < n do
        local len = math.min(32, n - off)
        say("D %s +%03X %s", tag, off, hex(b, off, len))
        off += len
    end
end

local function addr_at(b: buffer, off: number): string?
    local lo, hi = buffer.readu32(b, off), buffer.readu32(b, off + 4)
    if hi > 0 and hi < 0x8000 then
        return string.format("0x%08X%08X", hi, lo)
    end
    return nil
end

-- A 16-byte {pointer, count, element size} return: logs it and dumps the elements.
local function array_call(tag: string, name: string, id: number)
    say("C %s: calling %s(%08X)", tag, name, id)
    local ok, h = pcall(vise.native.call, name, "u32->h", id)
    if not ok or type(h) ~= "string" or #(h :: string) < 16 then
        say("C %s: ok=%s ret=%s", tag, tostring(ok), tostring(h))
        return
    end
    local b = buffer.fromstring(h :: string)
    local count, size = buffer.readu32(b, 8), buffer.readu32(b, 12)
    say("C %s: bytes=%s count=%d size=%d", tag, hex(b, 0, 16), count, size)
    local at = addr_at(b, 0)
    if at ~= nil and count > 0 and count < 64 and size > 0 and size <= 256 then
        local n = math.min(count * size, 512)
        local data = vise.memory.read(at, n)
        if data == nil then
            say("D %s unreadable at %s", tag, at)
        else
            dump(tag, data, n)
        end
    end
end

local function ptr_call(tag: string, name: string, id: number)
    say("C %s: calling %s(%08X)", tag, name, id)
    local ok, r = pcall(vise.native.call, name, "u32->u64", id)
    say("C %s: ok=%s ret=%s", tag, tostring(ok), tostring(r))
    if ok and type(r) == "string" then
        local data = vise.memory.read(r :: string, 256)
        if data ~= nil then
            dump(tag, data, 256)
        end
    end
end

local steps: { () -> () } = {}
local wait = 0
local was_down = false
local ran = false
local status = "NUMPAD3: run (about a minute)"

local function queue_estate(hash: number)
    local t = string.format("%08X", hash)
    steps[#steps + 1] = function()
        array_call("entries:" .. t, "MISC::_GET_REAL_ESTATE_ENTRIES", hash)
    end
    steps[#steps + 1] = function()
        array_call("lots:" .. t, "MISC::_GET_REAL_ESTATE_LOTS", hash)
    end
    steps[#steps + 1] = function()
        array_call("doors:" .. t, "MISC::_GET_ESTATE_ENTRY_ENTITIES", hash)
    end
    steps[#steps + 1] = function()
        array_call("guid:" .. t, "MISC::_GET_ESTATE_GUID", hash)
    end
    steps[#steps + 1] = function()
        ptr_call("data:" .. t, "MISC::_GET_ESTATE_ENTITY_DATA", hash)
    end
end

local function start()
    steps[#steps + 1] = function()
        local ok, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
        if ok then
            local cok, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
            say("player ok=%s %s %s %s", tostring(cok), tostring(x), tostring(y), tostring(z))
        end
    end
    steps[#steps + 1] = function()
        say("C hashes: calling MISC::_GET_REAL_ESTATE_HASHES")
        local ok, r = pcall(vise.native.call, "MISC::_GET_REAL_ESTATE_HASHES", "->u64")
        say("C hashes: ok=%s ret=%s", tostring(ok), tostring(r))
        if not ok or type(r) ~= "string" then
            return
        end
        local head = vise.memory.read(r :: string, 0x28 + 64 * 4)
        if head == nil then
            say("hashes unreadable")
            return
        end
        local count = math.min(buffer.readu32(head, 8), 64)
        say("hashes count=%d", count)
        for i = 0, count - 1 do
            queue_estate(buffer.readu32(head, 0x28 + i * 4))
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
            wait = 0.25
            status = string.format("running, %d steps left", #steps)
            if #steps == 0 then
                status = "done, see vise.log"
                say("probe 3 done")
            end
        end
        return
    end
    local down = vise.input.is_down("NUMPAD3")
    if down and not was_down and not ran then
        ran = true
        start()
        status = "running..."
    end
    was_down = down
end)

vise.ui.on_hud(function()
    vise.ui.draw_rect(20, 20, 460, 34, 0, 0, 0, 0.7, 4)
    vise.ui.draw_text(30, 27, "locprobe 3  " .. status, 1, 1, 1, 1)
end)

say("probe 3 loaded; NUMPAD3 runs it")
