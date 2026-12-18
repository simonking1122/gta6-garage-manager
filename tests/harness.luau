--!strict
-- Tiny test harness for the Luau CLI (tools/luau/luau.exe). No game, no vise: pure modules only.

local H = {}

local function show(v: any): string
    if type(v) == "number" then
        if v == math.floor(v) and math.abs(v) < 2 ^ 53 then
            return string.format("%d (0x%X)", v, v)
        end
        return tostring(v)
    end
    if type(v) == "string" then
        return string.format("%q", v)
    end
    if type(v) == "table" then
        local parts = {}
        for k, x in pairs(v) do
            parts[#parts + 1] = tostring(k) .. "=" .. show(x)
        end
        table.sort(parts)
        return "{" .. table.concat(parts, ", ") .. "}"
    end
    return tostring(v)
end

local function same(a: any, b: any): boolean
    if type(a) == "table" and type(b) == "table" then
        for k, x in pairs(a) do
            if not same(x, b[k]) then
                return false
            end
        end
        for k in pairs(b) do
            if a[k] == nil then
                return false
            end
        end
        return true
    end
    return a == b
end

function H.eq(got: any, want: any, msg: string?)
    if not same(got, want) then
        error(string.format("%sexpected %s, got %s", if msg then msg .. ": " else "", show(want), show(got)), 2)
    end
end

function H.truthy(v: any, msg: string?)
    if not v then
        error(string.format("%sexpected a truthy value, got %s", if msg then msg .. ": " else "", show(v)), 2)
    end
end

function H.err(fn: () -> (), pattern: string?)
    local ok, e = pcall(fn)
    if ok then
        error("expected an error, none raised", 2)
    end
    if pattern ~= nil and not string.find(tostring(e), pattern) then
        error(string.format("expected an error matching %q, got %s", pattern, tostring(e)), 2)
    end
end

function H.hex(b: buffer, n: number, from: number?): string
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

-- Jenkins one-at-a-time over the lowercased string, as the game's joaat does.
function H.joaat(s: string): number
    local h = 0
    for i = 1, #s do
        h = (h + string.byte(string.lower(s), i)) % 4294967296
        h = (h + bit32.lshift(h, 10)) % 4294967296
        h = bit32.bxor(h, bit32.rshift(h, 6))
    end
    h = (h + bit32.lshift(h, 3)) % 4294967296
    h = bit32.bxor(h, bit32.rshift(h, 11))
    h = (h + bit32.lshift(h, 15)) % 4294967296
    return h
end

-- "AAAAAAAA-BBBBBBBB-CCCCCCCC-DDDDDDDD" -> 16 bytes, each word little-endian.
function H.guid(text: string): buffer
    local b = buffer.create(16)
    local i = 0
    for word in string.gmatch(text, "%x+") do
        buffer.writeu32(b, i * 4, tonumber(word, 16) :: number)
        i += 1
    end
    return b
end

function H.run(cases: { [string]: () -> () })
    local names = {}
    for name in pairs(cases) do
        names[#names + 1] = name
    end
    table.sort(names)
    local failed = 0
    for _, name in ipairs(names) do
        local ok, e = pcall(cases[name])
        if ok then
            print("ok " .. name)
        else
            failed += 1
            print("FAIL " .. name .. ": " .. tostring(e))
        end
    end
    print(string.format("%d passed, %d failed", #names - failed, failed))
    if failed > 0 then
        error(string.format("%d test(s) failed", failed), 0)
    end
end

return H
