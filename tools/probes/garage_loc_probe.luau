--!strict
-- Probe 4: which real-estate record is which garage? Probe 3 found the positions: every record
-- lists its lots (64 bytes each: kind hash, unit hash, position at +16, heading at +32), and the
-- vehicle lots are the parking spots. Nothing in them names the inventory's property id, so this
-- pass asks for each record's activation hashes and owners, and for the owned-item lists.
-- (Probe 3 header follows.) The game's real-estate records. Not shipped; install.ps1 removes it. NUMPAD3 runs it.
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
        local n = math.min(count * size, 2048)
        local data = vise.memory.read(at, n)
        if data == nil then
            say("D %s unreadable at %s", tag, at)
        else
            dump(tag, data, n)
        end
    end
end

-- A pointer to a script array {?, count @8, capacity @12, element size @16, data pointer @0x20,
-- inline data @0x28}: dumps the header, the inline elements and what the data pointer holds.
local function list_call(tag: string, name: string, sig: string, ...: any)
    say("C %s: calling %s", tag, name)
    local res = { pcall(vise.native.call, name, sig, ...) }
    say("C %s: ok=%s ret=%s", tag, tostring(res[1]), tostring(res[2]))
    if not res[1] or type(res[2]) ~= "string" then
        return
    end
    local head = vise.memory.read(res[2] :: string, 0x28)
    if head == nil then
        return
    end
    local count, size = buffer.readu32(head, 8), buffer.readu32(head, 16)
    say("C %s: head=%s count=%d size=%d", tag, hex(head, 0, 0x28), count, size)
    if count == 0 or count > 512 or size == 0 or size > 256 then
        return
    end
    local n = math.min(count * size, 2048)
    local inline = vise.memory.read(string.format("0x%X", (tonumber(res[2] :: string) :: number) + 0x28), n)
    if inline ~= nil then
        dump(tag .. ".inline", inline, n)
    end
    local at = addr_at(head, 0x20)
    if at ~= nil then
        local data = vise.memory.read(at, n)
        if data ~= nil then
            dump(tag .. ".ptr", data, n)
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
        array_call("lots:" .. t, "MISC::_GET_REAL_ESTATE_LOTS", hash)
    end
    steps[#steps + 1] = function()
        array_call("act:" .. t, "MISC::_GET_REAL_ESTATE_ACTIVATION_HASHES", hash)
    end
    steps[#steps + 1] = function()
        list_call("owners:" .. t, "MISC::_GET_ESTATE_OWNER_CHARACTERS", "u32->u64", hash)
    end
end

local function queue_lists()
    steps[#steps + 1] = function()
        list_call("estateitems", "MISC::_GET_ALL_OWNED_ESTATE_ITEMS", "->u64")
    end
    steps[#steps + 1] = function()
        list_call("playeritems", "MISC::_GET_PLAYER_OWNED_ITEMS", "->u64")
    end
    steps[#steps + 1] = function()
        list_call("owned", "MISC::_GET_CURRENT_OWNED_ESTATES", "->u64")
    end
    steps[#steps + 1] = function()
        local ok, char = pcall(vise.native.call, "PLAYER::_GET_PLAYER_CHARACTER_HASH", "i32->u32", 0)
        say("character ok=%s %s", tostring(ok), if ok and type(char) == "number" then string.format("%08X", char) else tostring(char))
        if ok and type(char) == "number" then
            steps[#steps + 1] = function()
                list_call("charitems", "MISC::_GET_PERSCHAR_OWNED_ITEMS", "u32->u64", char)
            end
            steps[#steps + 1] = function()
                list_call("charowned", "MISC::_GET_CURRENT_OWNED_ESTATES_FOR_CHARACTER", "u32->u64", char)
            end
        end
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
        queue_lists()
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
                say("probe 4 done")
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
    vise.ui.draw_text(30, 27, "locprobe 4  " .. status, 1, 1, 1, 1)
end)

say("probe 4 loaded; NUMPAD3 runs it")
