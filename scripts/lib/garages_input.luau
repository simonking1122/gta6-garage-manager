--!strict
-- Menu input while the app is up, read from the game's own control actions (so any pad the game
-- reads works; VISE's vise.input sees no pad on this setup) plus the keyboard through vise.input.
--
-- Measured 2026-12-18 in build 1.0.2.1 with the phone open: the phone's home grid acts on the MENU
-- family (911CB09E up, 4403F97F down, AD7FCC5B left, 65F9EC5B right, 43DBF61F accept, 308588E6
-- back). A control held off with PAD::DISABLE_CONTROL_ACTION reads as not pressed to every read
-- native, so those cannot both be held off and read. The d-pad also fires the CELL family (6BE9C207
-- and 8F87BFD6 up, 8A7B8833 down), which the phone ignores, and X fires FBD7B3E6, Y fires D596CFB0,
-- both ignored by the phone. Hence: hold the MENU family off every tick, read the CELL family for
-- up/down, X for select and Y for back. Left/right, A and B have no readable twin.

local Input = {}

export type Env = {
    control_pressed: (hash: number) -> boolean,
    key_down: (name: string) -> boolean,
    hold_off: (hash: number) -> (),
    -- VISE's own pad layer (SDL3 / XInput), read raw: unaffected by the game's hold-off
    pad_down: (name: string) -> boolean,
    pad_connected: () -> boolean,
}

export type Action = "up" | "down" | "accept" | "back"

export type Input = {
    poll: (self: Input, dt: number) -> Action?,
    hold: (self: Input) -> (),
    settle: (self: Input) -> (),
    hint_pad: (self: Input) -> string,
}

Input.HINT_PAD = "D-pad move · Square/X select · Triangle/Y back"
Input.HINT_KEYS = "Arrows move · Enter select · Backspace back"

-- The phone's MENU family, plus vehicle enter/exit: Triangle/Y (the app's back) is also the exit button.
Input.HOLD_OFF = { 0x911CB09E, 0x4403F97F, 0xAD7FCC5B, 0x65F9EC5B, 0x43DBF61F, 0x308588E6, 0xFEFAB9B4, 0xCEFD9220 }

-- Two schemes. "hold": the phone's MENU family is held off every tick (its home grid stays still) and
-- the readable twins drive the app: the d-pad's CELL family, Square/X and Triangle/Y. "menu": nothing
-- is held off and the MENU family itself is read (Cross/A, Circle/B); only usable when something
-- else keeps the home grid from acting on those presses.
export type Scheme = "hold" | "menu"
local SCHEMES: { [string]: { [string]: { number } } } = {
    hold = {
        up = { 0x6BE9C207, 0x8F87BFD6 },
        down = { 0x8A7B8833 },
        accept = { 0xFBD7B3E6 },
        back = { 0xD596CFB0 },
    },
    menu = {
        up = { 0x911CB09E },
        down = { 0x4403F97F },
        accept = { 0x43DBF61F },
        back = { 0x308588E6 },
    },
}
Input.HINT_PAD_MENU = "D-pad move · Cross/A select · Circle/B back"
local KEYS: { [string]: { string } } = {
    up = { "UP" },
    down = { "DOWN" },
    accept = { "ENTER" },
    back = { "BACKSPACE" },
}
-- VISE pad button names (PlayStation and Xbox spellings both answer)
local PAD: { [string]: { string } } = {
    up = { "DPAD_UP" },
    down = { "DPAD_DOWN" },
    accept = { "CROSS", "A" },
    back = { "CIRCLE", "B" },
}
local ORDER = { "accept", "back", "up", "down" }
local REPEATS: { [string]: boolean } = { up = true, down = true }

Input.REPEAT_FIRST = 0.38
Input.REPEAT_NEXT = 0.085
Input.QUIET = 0.15

type Impl = {
    env: Env,
    scheme: Scheme,
    controls: { [string]: { number } },
    held: { [string]: number },
    next_repeat: { [string]: number },
    quiet_until: number,
    clock: number,
}

local Mt = {}
Mt.__index = Mt

local function down(self: Impl, action: string): boolean
    for _, h in ipairs(self.controls[action]) do
        if self.env.control_pressed(h) then
            return true
        end
    end
    for _, k in ipairs(KEYS[action]) do
        if self.env.key_down(k) then
            return true
        end
    end
    for _, b in ipairs(PAD[action]) do
        if self.env.pad_down(b) then
            return true
        end
    end
    return false
end

function Mt.poll(self: Impl, dt: number): Action?
    self.clock += dt
    local fired: string? = nil
    for _, action in ipairs(ORDER) do
        if down(self, action) then
            local t = self.held[action]
            if t == nil then
                self.held[action] = 0
                self.next_repeat[action] = Input.REPEAT_FIRST
                if fired == nil then
                    fired = action
                end
            else
                t += dt
                self.held[action] = t
                if REPEATS[action] and t >= self.next_repeat[action] then
                    self.next_repeat[action] = t + Input.REPEAT_NEXT
                    if fired == nil then
                        fired = action
                    end
                end
            end
        else
            self.held[action] = nil
            self.next_repeat[action] = nil
        end
    end
    if fired == nil then
        return nil
    end
    if (fired == "accept" or fired == "back") then
        if self.clock < self.quiet_until then
            return nil
        end
        self.quiet_until = self.clock + Input.QUIET
    end
    return fired :: Action
end

function Mt.hold(self: Impl)
    if self.scheme ~= "hold" then
        return
    end
    for _, h in ipairs(Input.HOLD_OFF) do
        self.env.hold_off(h)
    end
end

function Mt.hint_pad(self: Impl): string
    return if self.scheme == "menu" or self.env.pad_connected() then Input.HINT_PAD_MENU else Input.HINT_PAD
end

-- Takes what is held now as already pressed: the press that opened the app is not a select.
function Mt.settle(self: Impl)
    for _, action in ipairs(ORDER) do
        if down(self, action) then
            self.held[action] = 0
            self.next_repeat[action] = math.huge
        end
    end
end

function Input.new(env: Env, scheme: Scheme?): Input
    local chosen: Scheme = scheme or "hold"
    local self: Impl = { env = env, scheme = chosen, controls = SCHEMES[chosen], held = {}, next_repeat = {}, quiet_until = 0, clock = 0 }
    return (setmetatable(self, Mt) :: any) :: Input
end

return Input
