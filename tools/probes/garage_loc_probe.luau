--!strict
-- Probe: can the game tell us where an owned garage is? Not shipped; install.ps1 removes it.
-- NUMPAD3 runs the next stage. One native call per step, logged BEFORE it is made, so a fault
-- names its own call in vise.log.
--   stage 1: MAP::_GET_OR_CREATE_BLIP_FOR_LOCATION(property id) -> blip, then MAP::GET_BLIP_COORDS
--   stage 2: SCRIPT::_SYNC_GET_PROPERTY_COORDS(property id, out buffer) -> bool
-- A property id is the hash of its resource name (property_washington_beach_garage = 1D2920C4).

local IDS: { { id: number, name: string } } = {
    { id = 0x72254FB4, name = "Thompson Court Garage" },
    { id = 0x1D2920C4, name = "Bonita Court Garage" },
    { id = 0x3CE76600, name = "Mitchel Auto Center" },
    { id = 0x01C675FB, name = "Billionaire penthouse" },
}

local function say(fmt: string, ...: any)
    vise.log("locprobe: " .. string.format(fmt, ...))
end

local stage = 0
local steps: { () -> () } = {}
local wait = 0
local was_down = false
local status = "NUMPAD3: run stage 1 (blip for location)"

local function queue_stage_1()
    for _, p in ipairs(IDS) do
        local blip: number? = nil
        steps[#steps + 1] = function()
            say("1 %s %08X: calling _GET_OR_CREATE_BLIP_FOR_LOCATION", p.name, p.id)
            local ok, b = pcall(vise.native.call, "MAP::_GET_OR_CREATE_BLIP_FOR_LOCATION", "u32->i32", p.id)
            say("1 %s: ok=%s blip=%s", p.name, tostring(ok), tostring(b))
            if ok and type(b) == "number" and b ~= 0 and b ~= -1 then
                blip = b
            end
        end
        steps[#steps + 1] = function()
            if blip == nil then
                say("1 %s: no blip, coords skipped", p.name)
                return
            end
            say("1 %s: calling GET_BLIP_COORDS(%d)", p.name, blip)
            local ok, x, y, z = pcall(vise.native.call, "MAP::GET_BLIP_COORDS", "i32->v3", blip)
            say("1 %s: ok=%s coords=%s %s %s", p.name, tostring(ok), tostring(x), tostring(y), tostring(z))
        end
    end
end

local function queue_stage_2()
    for _, p in ipairs(IDS) do
        steps[#steps + 1] = function()
            local out = buffer.create(64)
            say("2 %s %08X: calling _SYNC_GET_PROPERTY_COORDS", p.name, p.id)
            local ok, found = pcall(vise.native.call, "SCRIPT::_SYNC_GET_PROPERTY_COORDS", "u32,buf->b", p.id, out)
            say(
                "2 %s: ok=%s found=%s packed=%.2f %.2f %.2f cells=%.2f %.2f %.2f",
                p.name,
                tostring(ok),
                tostring(found),
                buffer.readf32(out, 0),
                buffer.readf32(out, 4),
                buffer.readf32(out, 8),
                buffer.readf32(out, 0),
                buffer.readf32(out, 8),
                buffer.readf32(out, 16)
            )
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
            wait = 0.4
            if #steps == 0 then
                status = string.format("stage %d done, see vise.log. NUMPAD3: %s", stage, if stage == 1 then "run stage 2 (property coords)" else "nothing left")
                say("stage %d done", stage)
            end
        end
        return
    end
    local down = vise.input.is_down("NUMPAD3")
    if down and not was_down then
        if stage == 0 then
            stage = 1
            queue_stage_1()
            status = "stage 1 running..."
        elseif stage == 1 then
            stage = 2
            queue_stage_2()
            status = "stage 2 running..."
        end
    end
    was_down = down
end)

vise.ui.on_hud(function()
    vise.ui.draw_rect(20, 20, 620, 34, 0, 0, 0, 0.7, 4)
    vise.ui.draw_text(30, 27, "locprobe  " .. status, 1, 1, 1, 1)
end)

say("loaded; NUMPAD3 runs stage 1")
