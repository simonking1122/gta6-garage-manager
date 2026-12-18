--!strict
local H = require("./harness")
local Input = require("./_stage/garages_input")

-- A fake game: which control hashes and keys are down now, and which hashes were held off this tick.
local function fake()
    local f: any = { controls = {}, keys = {}, held = {}, pad = {}, pad_seen = false }
    f.env = {
        pad_down = function(name: string): boolean
            return f.pad[name] == true
        end,
        pad_connected = function(): boolean
            return f.pad_seen
        end,
        control_pressed = function(hash: number): boolean
            return f.controls[hash] == true
        end,
        key_down = function(name: string): boolean
            return f.keys[name] == true
        end,
        hold_off = function(hash: number)
            f.held[#f.held + 1] = hash
        end,
    }
    return f
end

local function has(list: { number }, v: number): boolean
    for _, x in ipairs(list) do
        if x == v then
            return true
        end
    end
    return false
end

H.run({
    raw_pad_cross_selects_circle_backs_under_hold = function()
        local f = fake()
        local input = Input.new(f.env)
        f.pad.CROSS = true
        H.eq(input:poll(0.016), "accept")
        f.pad.CROSS = false
        input:poll(0.5)
        f.pad.CIRCLE = true
        H.eq(input:poll(0.016), "back")
        f.pad.CIRCLE = false
        input:poll(0.5)
        f.pad.A = true
        H.eq(input:poll(0.016), "accept")
        f.pad.A = false
        input:poll(0.5)
        f.pad.B = true
        H.eq(input:poll(0.016), "back")
        input:hold()
        H.eq(#f.held, 8)
    end,
    hint_names_cross_when_vise_sees_the_pad = function()
        local f = fake()
        local input = Input.new(f.env)
        H.eq(input:hint_pad(), Input.HINT_PAD)
        f.pad_seen = true
        H.eq(input:hint_pad(), Input.HINT_PAD_MENU)
    end,
    menu_scheme_reads_cross_and_circle_and_holds_nothing = function()
        local f = fake()
        local input = Input.new(f.env, "menu")
        f.controls[0x43DBF61F] = true -- menu accept: Cross / A
        H.eq(input:poll(0.016), "accept")
        f.controls[0x43DBF61F] = false
        input:poll(0.5)
        f.controls[0x308588E6] = true -- menu back: Circle / B
        H.eq(input:poll(0.016), "back")
        f.controls[0x308588E6] = false
        input:poll(0.5)
        f.controls[0x911CB09E] = true -- menu up
        H.eq(input:poll(0.016), "up")
        f.controls[0x911CB09E] = false
        f.controls[0xFBD7B3E6] = true -- Square: not a select in this scheme
        H.eq(input:poll(0.5), nil)
        input:hold()
        H.eq(#f.held, 0)
        H.eq(input:hint_pad(), "D-pad move · Cross/A select · Circle/B back")
    end,
    hold_scheme_is_the_default = function()
        local f = fake()
        local input = Input.new(f.env)
        input:hold()
        H.eq(#f.held, 8)
        H.eq(input:hint_pad(), Input.HINT_PAD)
    end,
    dpad_down_once = function()
        local f = fake()
        local inp = Input.new(f.env)
        H.eq(inp:poll(0.016), nil)
        f.controls[0x8A7B8833] = true
        H.eq(inp:poll(0.016), "down")
        H.eq(inp:poll(0.016), nil, "held, no repeat yet")
        f.controls[0x8A7B8833] = nil
        H.eq(inp:poll(0.016), nil)
    end,
    dpad_up_either_hash = function()
        local f = fake()
        local inp = Input.new(f.env)
        f.controls[0x8F87BFD6] = true
        H.eq(inp:poll(0.016), "up")
        f.controls[0x8F87BFD6] = nil
        inp:poll(0.016)
        f.controls[0x6BE9C207] = true
        H.eq(inp:poll(0.016), "up")
    end,
    hold_repeats = function()
        local f = fake()
        local inp = Input.new(f.env)
        f.controls[0x8A7B8833] = true
        H.eq(inp:poll(0.1), "down")
        local t = 0
        local count = 0
        while t < 0.33 do -- seven polls: held for 0.35 s
            if inp:poll(0.05) == "down" then
                count += 1
            end
            t += 0.05
        end
        H.eq(count, 0, "no repeat before 0.38 s")
        H.eq(inp:poll(0.05), "down", "first repeat once held 0.38 s")
        H.eq(inp:poll(0.05), nil)
        H.eq(inp:poll(0.05), "down", "then every 0.085 s")
    end,
    x_is_accept_y_is_back = function()
        local f = fake()
        local inp = Input.new(f.env)
        f.controls[0xFBD7B3E6] = true
        H.eq(inp:poll(0.016), "accept")
        f.controls[0xFBD7B3E6] = nil
        inp:poll(0.2)
        f.controls[0xD596CFB0] = true
        H.eq(inp:poll(0.016), "back")
    end,
    keyboard_enter_backspace_arrows = function()
        local f = fake()
        local inp = Input.new(f.env)
        f.keys.ENTER = true
        H.eq(inp:poll(0.016), "accept")
        f.keys.ENTER = nil
        inp:poll(0.2)
        f.keys.BACKSPACE = true
        H.eq(inp:poll(0.016), "back")
        f.keys.BACKSPACE = nil
        inp:poll(0.2)
        f.keys.UP = true
        H.eq(inp:poll(0.016), "up")
        f.keys.UP = nil
        inp:poll(0.2)
        f.keys.DOWN = true
        H.eq(inp:poll(0.016), "down")
    end,
    accept_wins_then_quiet = function()
        local f = fake()
        local inp = Input.new(f.env)
        f.controls[0xFBD7B3E6] = true
        f.controls[0xD596CFB0] = true
        H.eq(inp:poll(0.016), "accept")
        f.controls[0xFBD7B3E6] = nil
        f.controls[0xD596CFB0] = nil
        inp:poll(0.016)
        f.keys.BACKSPACE = true
        H.eq(inp:poll(0.05), nil, "within the 0.15 s quiet window")
        f.keys.BACKSPACE = nil
        inp:poll(0.2)
        f.keys.BACKSPACE = true
        H.eq(inp:poll(0.016), "back")
    end,
    settle_swallows_held = function()
        local f = fake()
        local inp = Input.new(f.env)
        f.controls[0xFBD7B3E6] = true
        inp:settle()
        H.eq(inp:poll(0.016), nil, "the press that opened the app is not a select")
        f.controls[0xFBD7B3E6] = nil
        inp:poll(0.2)
        f.controls[0xFBD7B3E6] = true
        H.eq(inp:poll(0.016), "accept")
    end,
    hold_off_menu_family_and_vehicle_enter_exit = function()
        local f = fake()
        local inp = Input.new(f.env)
        inp:hold()
        -- Triangle/Y is also the vehicle exit button: the app's back must not open the door
        for _, h in ipairs({ 0x911CB09E, 0x4403F97F, 0xAD7FCC5B, 0x65F9EC5B, 0x43DBF61F, 0x308588E6, 0xFEFAB9B4, 0xCEFD9220 }) do
            H.truthy(has(f.held, h), string.format("%08X held off", h))
        end
        for _, h in ipairs({ 0x6BE9C207, 0x8F87BFD6, 0x8A7B8833, 0xFBD7B3E6, 0xD596CFB0 }) do
            H.eq(has(f.held, h), false, string.format("%08X must stay readable", h))
        end
    end,
    hints = function()
        H.eq(Input.HINT_PAD, "D-pad move · Square/X select · Triangle/Y back")
        H.eq(Input.HINT_KEYS, "Arrows move · Enter select · Backspace back")
    end,
})
