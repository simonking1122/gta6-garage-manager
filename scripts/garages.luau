--!strict
-- Garages: a phone app that lists every owned base-game garage with its cars and moves a car
-- to a free spot in another garage through the game's own inventory natives.
-- Stage 1 (base-game garages). Natives run only inside vise.on_tick.

local Log = require("garages_log")
local Native = require("garages_native")
local Catalog = require("garages_catalog")
local Tree = require("garages_tree")
local Move = require("garages_move")
local Screens = require("garages_screens")
local Input = require("garages_input")
local Draw = require("garages_draw")
local PhoneApp = require("phone_app")
local GameUI = require("game_ui")

local OUTDOOR_MOVES_ENABLED = false
local READ_STALE_S = 10
local RECHECK_S = { 0.5, 2.0 }
local CHARACTERS = { lucia = 0xD058819F, jason = 0x072B3FF4 }
local TICKS_BEFORE_READ = 2 -- collection natives are left alone for the first ticks after the phone opens

local log = Log.new(vise.log)
local native = Native.new(vise, log)
local input_env = {
    control_pressed = function(hash: number): boolean
        return native:control_pressed(hash)
    end,
    key_down = function(name: string): boolean
        return native:key_down(name)
    end,
    hold_off = function(hash: number)
        native:hold_off(hash)
    end,
    pad_down = function(name: string): boolean
        local ok, v = pcall(vise.input.pad_is_down, name)
        return ok and v == true
    end,
    pad_connected = function(): boolean
        local ok, v = pcall(vise.input.pad_connected)
        return ok and v == true
    end,
}
local input = Input.new(input_env)

local function pad_report(): string
    local ok, r = pcall(function()
        return string.format("pad %s backend %s type %s name %s", tostring(vise.input.pad_connected()),
            tostring(vise.input.pad_backend()), tostring(vise.input.pad_type()), tostring(vise.input.pad_name()))
    end)
    return if ok then r else "pad: " .. tostring(r)
end


type Garage = Tree.Garage
type Car = Tree.Car
type Spot = Tree.Spot
type Model = Tree.Model

-- state -------------------------------------------------------------------------------------

local clock = 0.0
local model: Model? = nil
local inventories: { number } = {}
local collector: Tree.Collector? = nil
local reading = false
local read_requested = false
local screen: string = "garages" -- garages | garage | car | move_to | confirm | result
local cur_garage: Garage? = nil
local cur_car: Car? = nil
local cur_target: Garage? = nil
local cur_spot: Spot? = nil
local phone_was_open = false
local ticks_open = 0
local quad: Draw.Quad? = nil
local quad_key = ""
local prop_why: string? = nil

-- The glass corners in the handset prop's metres: the drawer's defaults, or the set saved by the
-- calibration below (numpad, while the app is up): NUMPAD5 cycles the corner, 4/6 move it across,
-- 8/2 up and down the glass, 7/9 out of and into the glass, NUMPAD0 saves and prints, NUMPAD1 resets.
-- Garage door locations for waypoints: the catalog's, then what was saved in game (storage
-- "locations", keyed by the property id as text).
local locations: { [string]: { x: number, y: number, z: number } } = {}
do
    local saved = vise.storage.get("locations")
    if type(saved) == "table" then
        for k, v in pairs(saved :: { [string]: any }) do
            if type(v) == "table" and type(v.x) == "number" and type(v.y) == "number" and type(v.z) == "number" then
                locations[k] = { x = v.x, y = v.y, z = v.z }
            end
        end
    end
end

local function location_of(g: any): { x: number, y: number, z: number }?
    local key = string.format("%08X", g.property)
    return locations[key] or Catalog.location(g.property)
end

local function tip(text: string)
    local g = vise.gameui
    if type(g) == "table" and g.available() then
        pcall(g.notice, "tip", "", text, nil, 4)
    end
    log:log("%s", text)
end

local glass_local: { { number } } = {}
do
    local saved = vise.storage.get("glass_local")
    for i = 1, 4 do
        local d = Draw.GLASS_LOCAL[i]
        local v = if type(saved) == "table" and type(saved[i]) == "table" and #saved[i] == 3 then saved[i] else d
        glass_local[i] = { v[1], v[2], v[3] }
    end
    if type(saved) == "table" then
        log:log("glass corners from storage")
    end
end
local cal = { on = false, corner = 1, next_at = 0 }
local CAL_STEP = 0.001
type CalKey = { key: string, axis: number, dir: number }
local CAL_KEYS: { CalKey } = {
    { key = "NUMPAD4", axis = 1, dir = -1 }, { key = "NUMPAD6", axis = 1, dir = 1 },
    { key = "NUMPAD8", axis = 3, dir = 1 }, { key = "NUMPAD2", axis = 3, dir = -1 },
    { key = "NUMPAD7", axis = 2, dir = -1 }, { key = "NUMPAD9", axis = 2, dir = 1 },
}

local function cal_text(): string
    local c = glass_local[cal.corner]
    local names = { "top-left", "top-right", "bottom-right", "bottom-left" }
    return string.format("glass cal: %s  x %.3f  y %.3f  z %.3f  (numpad 5 corner, 4/6 8/2 7/9 move, 0 save, 1 reset)",
        names[cal.corner], c[1], c[2], c[3])
end

local function cal_tick()
    if vise.input.just_pressed("NUMPAD5") then
        if cal.on then
            cal.corner = cal.corner % 4 + 1
        else
            cal.on = true
            log:log("%s", cal_text())
        end
    end
    if not cal.on then
        return
    end
    if clock >= cal.next_at then
        for _, k in ipairs(CAL_KEYS) do
            if vise.input.is_down(k.key) then
                glass_local[cal.corner][k.axis] += CAL_STEP * k.dir
                cal.next_at = clock + 0.06
            end
        end
    end
    if vise.input.just_pressed("NUMPAD0") then
        vise.storage.set("glass_local", glass_local)
        for i = 1, 4 do
            local c = glass_local[i]
            log:log("glass corner %d: { %.3f, %.3f, %.3f }", i, c[1], c[2], c[3])
        end
        log:log("glass corners saved")
    end
    if vise.input.just_pressed("NUMPAD1") then
        for i = 1, 4 do
            local d = Draw.GLASS_LOCAL[i]
            glass_local[i] = { d[1], d[2], d[3] }
        end
        vise.storage.remove("glass_local")
        log:log("glass corners reset to the defaults")
    end
end
local quad_at = -10
local fonts: { [string]: number | boolean } = {}
local FONT_REGULAR = "garages/fonts/segoeui.ttf"
local FONT_BOLD = "garages/fonts/segoeuib.ttf"

-- an in-flight move: rechecks at clock >= at[i]
type Pending = { car: Car, from: Garage, to: Garage, inv: number, at: { number }, i: number }
local pending: Pending? = nil
local move_then_read = false

local app: PhoneApp.AppInstance

local actions: Screens.Actions

local function show(rows: { any })
    app:set_rows(rows :: any)
end

local function render()
    local m = model
    if screen == "garages" then
        if m == nil then
            show(Screens.loading())
        else
            show(Screens.garages(m, actions))
        end
    elseif screen == "garage" and cur_garage ~= nil then
        show(Screens.garage(cur_garage, actions, location_of(cur_garage)))
    elseif screen == "car" and cur_car ~= nil and cur_garage ~= nil then
        show(Screens.car(cur_car, cur_garage, actions))
    elseif screen == "move_to" and m ~= nil and cur_car ~= nil and cur_garage ~= nil then
        show(Screens.move_to_for(cur_car, m, cur_garage, OUTDOOR_MOVES_ENABLED, actions))
    elseif screen == "confirm" and cur_car ~= nil and cur_garage ~= nil and cur_target ~= nil and cur_spot ~= nil then
        show(Screens.confirm(cur_car, cur_garage, cur_target, cur_spot, actions))
    elseif screen ~= "result" then
        screen = "garages"
        render()
    end
end

local function show_result(state: Screens.ResultState, detail: string?)
    screen = "result"
    show(Screens.result(state, detail, actions))
end

local function request_read()
    read_requested = true
end

-- Re-point the current garage/car at the rows of a fresh model; drop what is gone.
local function rebind(m: Model)
    if cur_garage ~= nil then
        local found: Garage? = nil
        for _, g in ipairs(m.garages) do
            if g.guid == cur_garage.guid then
                found = g
            end
        end
        cur_garage = found
    end
    if cur_car ~= nil then
        local car, g = Tree.find_car(m, cur_car.guid)
        cur_car = car
        if g ~= nil then
            cur_garage = g
        end
    end
    if cur_target ~= nil then
        local found: Garage? = nil
        for _, g in ipairs(m.garages) do
            if g.guid == cur_target.guid then
                found = g
            end
        end
        cur_target = found
        cur_spot = if found ~= nil then Tree.free_spot(found) else nil
    end
end

-- actions -------------------------------------------------------------------------------------

actions = {
    open_garage = function(g)
        cur_garage = g
        screen = "garage"
        render()
    end,
    open_car = function(c, g)
        cur_car = c
        cur_garage = g
        screen = "car"
        render()
    end,
    open_move_to = function(c, g)
        cur_car = c
        cur_garage = g
        screen = "move_to"
        render()
    end,
    confirm = function(c, from, to, spot)
        cur_car = c
        cur_garage = from
        cur_target = to
        cur_spot = spot
        screen = "confirm"
        render()
    end,
    do_move = function()
        if pending ~= nil or move_then_read then
            return
        end
        local m = model
        if m == nil or m.read_at == nil or clock - (m.read_at :: number) > READ_STALE_S then
            -- stale: read first, then come back here
            move_then_read = true
            show_result("moving", nil)
            request_read()
            return
        end
        move_then_read = false
        local car, from, to, spot = cur_car, cur_garage, cur_target, cur_spot
        if car == nil or from == nil or to == nil or spot == nil then
            show_result("refused", "nothing selected")
            return
        end
        -- do the move on the next tick, where natives are allowed; mark it so the tick picks it up
        screen = "result"
        show(Screens.result("moving", nil, actions))
        pending = { car = car, from = from, to = to, inv = car.inv or Tree.INV_LUCIA, at = {}, i = 0 }
    end,
    cancel = function()
        screen = "car"
        render()
    end,
    back = function()
        screen = "garages"
        render()
    end,
    refresh = function()
        request_read()
        screen = "garages"
        model = nil
        render()
    end,
    set_waypoint = function(g)
        local at = location_of(g)
        if at == nil then
            tip("No location saved for " .. tostring(g.name))
            return
        end
        if native:set_waypoint(at.x, at.y, at.z) then
            tip("Waypoint set: " .. tostring(g.name))
            app.visible = false
        else
            tip("The game refused the waypoint")
        end
    end,
    save_location = function(g)
        local x, y, z = native:player_coords()
        if x == nil or y == nil or z == nil then
            tip("Could not read where you are")
            return
        end
        locations[string.format("%08X", g.property)] = { x = x, y = y, z = z }
        vise.storage.set("locations", locations)
        tip(string.format("Location saved for %s (%.1f, %.1f, %.1f)", tostring(g.name), x, y, z))
        render()
    end,
}

local function on_back()
    if screen == "garages" then
        app.visible = false
    elseif screen == "garage" then
        screen = "garages"
    elseif screen == "car" then
        screen = "garage"
    elseif screen == "move_to" then
        screen = "car"
    elseif screen == "confirm" then
        screen = "move_to"
    elseif screen == "result" then
        if pending ~= nil then
            return -- wait for the move to settle
        end
        screen = "garages"
    end
    render()
end

app = PhoneApp.create_app({ id = "garages", title = "Garages", rows = Screens.loading(), on_back = on_back })

local function open_app()
    app.visible = true
    screen = "garages"
    ticks_open = 0
    log:log("open: %s", pad_report())
    do
        local g = vise.gameui
        local ok, st = pcall(g.phone.screen_state)
        if ok and type(st) == "table" then
            log:log("open: focus %s app %s home_active %s overlay %s", tostring(st.focused_app_kind), tostring(st.focused_app_id),
                tostring(st.home_active), tostring(st.overlay_token))
        end
    end
    input:settle()
    if model == nil then
        request_read()
    end
    render()
end

-- The home tile. VISE adds it once the phone's home exists; a script reload can lose it (the old
-- script's unload removes the id the new script was just given), so the tick checks the home's
-- app list every few seconds and asks again when ours is missing.
local tile_id: number? = nil
local tile_asked_at = -100
local tile_asks = 0
local TILE_RETRY_S = 20
local TILE_MAX_ASKS = 12

local function ask_tile()
    tile_asks += 1
    tile_asked_at = clock
    local id, err = PhoneApp.register_home({ id = "garages", label = "Garages", icon_path = "garages/icon.png", on_open = function()
        open_app()
    end })
    if type(id) == "number" then
        tile_id = id
        log:log("phone tile asked for (id %X, ask %d)", id, tile_asks)
    else
        log:log("phone tile not registered: %s", tostring(err))
    end
end

-- true when the home exists and our tile is not on it
local function tile_missing(): boolean
    local g = vise.gameui
    if type(g) ~= "table" or not g.available() or type(g.phone.home_apps) ~= "function" then
        return false
    end
    local ok, apps = pcall(g.phone.home_apps)
    if not ok or type(apps) ~= "table" then
        return false
    end
    for _, a in ipairs(apps :: { any }) do
        if a.id == tile_id then
            return false
        end
    end
    return true
end

ask_tile()

-- the read ----------------------------------------------------------------------------------

local function resolve_inventories()
    inventories = {}
    for _, hash in ipairs({ CHARACTERS.lucia, CHARACTERS.jason }) do
        local inv = native:inventory_of(hash)
        if inv ~= nil then
            inventories[#inventories + 1] = inv
        end
    end
end

local function start_read()
    if #inventories == 0 then
        resolve_inventories()
    end
    if #inventories == 0 then
        log:log("read: no inventories yet")
        return
    end
    collector = Tree.collector(native, inventories, Tree.default_slots(vise.joaat))
    reading = true
    read_requested = false
end

local function finish_read()
    local c = collector
    if c == nil then
        return
    end
    local m = Tree.build(c:rows(), Catalog, vise.joaat)
    m.read_at = clock
    model = m
    rebind(m)
    reading = false
    collector = nil
    local outdoor = 0
    for _, g in ipairs(m.garages) do
        if g.kind == "outdoor" then
            outdoor += 1
        end
    end
    log:log("read: %d rows, %d garages (%d outdoor), %d cars, %d loose", #c:rows(), #m.garages, outdoor, m.cars, #m.loose)
    if move_then_read then
        move_then_read = false
        -- re-check the spot after the fresh read, then move
        if cur_target ~= nil and cur_spot ~= nil and cur_spot.car == nil then
            actions.do_move()
        else
            show_result("refused", "the spot is no longer free")
        end
        return
    end
    render()
end

local function abort_read(why: string)
    if reading then
        log:log("read: dropped (%s)", why)
    end
    reading = false
    collector = nil
end

-- the move ----------------------------------------------------------------------------------

local function start_move(p: Pending)
    local spot = cur_spot
    if spot == nil then
        pending = nil
        show_result("refused", "no spot")
        return
    end
    local sitting = native:player_vehicle_guid()
    if sitting ~= nil and sitting == p.car.guid then
        pending = nil
        log:log("move: refused: the player is sitting in %s", p.car.guid)
        show_result("refused", "you are sitting in it")
        return
    end
    log:log("move: made with the player at an unknown distance from both garages")
    local res = Move.request(native, log, p.inv, p.car, p.to, spot, { outdoor_enabled = OUTDOOR_MOVES_ENABLED })
    if not res.ok then
        pending = nil
        show_result("refused", res.reason or "unknown")
        return
    end
    for i, dt in ipairs(RECHECK_S) do
        p.at[i] = clock + dt
    end
    p.i = 1
end

local function tick_move(p: Pending)
    if p.i == 0 then
        start_move(p)
        return
    end
    local at = p.at[p.i]
    if at == nil or clock < at then
        return
    end
    local outcome = Move.outcome(native, p.inv, p.car, p.to)
    log:log("move: recheck %d: %s", p.i, outcome)
    if outcome == "moved" or p.i >= #RECHECK_S then
        pending = nil
        if outcome == "elsewhere" or outcome == "missing" then
            local row = native:item_by_guid(p.inv, p.car.guid)
            show_result(outcome, if row ~= nil then "parent " .. row.parent else "guid " .. p.car.guid)
        else
            show_result(outcome, nil)
        end
        cur_car = nil
        cur_target = nil
        cur_spot = nil
        request_read()
        return
    end
    p.i += 1
end

-- tick ----------------------------------------------------------------------------------------

vise.on_tick(function(dt: number)
    clock += dt
    log:flush()
    GameUI.update()
    if not vise.native.available() then
        return
    end

    local phone_open = native:phone_up()
    -- another app on the glass (a stock one, or another script's): ours gets out of its way
    if app.visible and phone_open then
        local g = vise.gameui
        if type(g) == "table" and type(g.phone.screen_state) == "function" then
            local ok, st = pcall(g.phone.screen_state)
            if ok and type(st) == "table" then
                local kind = st.focused_app_kind
                local other = kind == "stock_app" or kind == "native_overlay" or (kind == "vise_app" and st.focused_app_id ~= tile_id)
                if other then
                    log:log("hidden: the phone shows %s (app %s)", tostring(kind), tostring(st.focused_app_id))
                    app.visible = false
                    abort_read("another app opened")
                    if pending == nil then
                        screen = "garages"
                    end
                end
            end
        end
    end
    if phone_was_open and not phone_open and app.visible then
        app.visible = false
        abort_read("phone closed")
        if pending == nil then
            screen = "garages"
        end
    end
    phone_was_open = phone_open

    local p = pending
    if p ~= nil then
        tick_move(p)
    end

    if phone_open and clock - tile_asked_at > TILE_RETRY_S and tile_asks < TILE_MAX_ASKS and tile_missing() then
        log:log("phone tile %s is not on the home screen; asking again", if tile_id then string.format("%X", tile_id) else "?")
        ask_tile()
    end

    if not app.visible then
        if pending == nil and read_requested and not reading then
            -- a read requested after a move while the app is closed: do it quietly next open
            return
        end
        return
    end
    ticks_open += 1

    if read_requested and not reading and ticks_open >= TICKS_BEFORE_READ then
        start_read()
    end
    local c = collector
    if reading and c ~= nil then
        if c:step() then
            finish_read()
        end
    end

    -- where the glass is: the handset prop projected each tick, the measured quad when no prop is in hand
    local vw, vh = vise.ui.viewport_size()
    cal_tick()
    local points, why = native:phone_points(glass_local)
    local tracked = if points then Draw.quad_from_points(points, vw, vh) else nil
    if tracked == nil and why ~= nil and why ~= prop_why then
        prop_why = why
        log:log("glass: %s", why)
    end
    if tracked then
        quad = Draw.smooth(if quad_key == "prop" then quad else nil, tracked, 0.35, 40)
        if quad_key ~= "prop" then
            quad_key = "prop"
            log:log("glass: following the handset prop (window %dx%d)", vw, vh)
        end
    elseif clock - quad_at > 0.5 then
        quad_at = clock
        local key = native:glass_key(Draw.aspect_key(vw, vh))
        if key ~= quad_key then
            quad_key = key
            quad = Draw.quad_for(key, vw, vh)
            log:log("glass: no handset prop in hand; measured quad %s (window %dx%d)", key, vw, vh)
        end
    end

    -- the menu's buttons, then the phone's own controls held off so the home grid under us stays still
    local act = input:poll(dt)
    if act == "up" then
        app:move_selection(-1)
    elseif act == "down" then
        app:move_selection(1)
    elseif act == "accept" then
        app:activate_selected()
    elseif act == "back" then
        on_back()
    end
    input:hold()
end)

local function font(px: number, bold: boolean): number?
    local path = if bold then FONT_BOLD else FONT_REGULAR
    local size = math.clamp(math.floor(px / 2 + 0.5) * 2, 6, 128)
    local key = path .. "@" .. size
    local f = fonts[key]
    if f == nil then
        local ok, handle = pcall(vise.ui.load_font, path, size)
        f = if ok and type(handle) == "number" then handle else false
        fonts[key] = f
        if f == false then
            log:log("font %s did not load; the overlay's own font draws", path)
        end
    end
    return if type(f) == "number" then f else nil
end

vise.ui.on_hud(function()
    if not app.visible then
        return
    end
    local q = quad
    if q == nil then
        app:draw()
        return
    end
    local hint = if math.floor(clock / 4) % 2 == 0 then input:hint_pad() else Input.HINT_KEYS
    app.scroll = Draw.render(vise.ui, {
        quad = q,
        title = app.title,
        subtitle = app.subtitle,
        rows = app.rows,
        selected = app.selected,
        scroll = app.scroll,
        hint = hint,
        font = font,
    })
    if cal.on then
        for i = 1, 4 do
            local size = if i == cal.corner then 14 else 8
            vise.ui.draw_rect(q[2 * i - 1] - size / 2, q[2 * i] - size / 2, size, size, 1, if i == cal.corner then 0.5 else 1, 0, 1, 0)
        end
        local vw, _ = vise.ui.viewport_size()
        vise.ui.draw_rect(vw * 0.25, 20, vw * 0.5, 34, 0, 0, 0, 0.7, 4)
        vise.ui.draw_text(vw * 0.25 + 10, 28, cal_text(), 1, 1, 1, 1)
    end
end)

vise.on_unload(function()
    log:drain()
end)

-- install.ps1 stamps the build here, so each install differs and VISE reloads the script even when
-- only a library changed
local BUILD = "@BUILD@"
log:log("loaded build %s (outdoor moves %s; %s)", BUILD, if OUTDOOR_MOVES_ENABLED then "on" else "off", pad_report())
