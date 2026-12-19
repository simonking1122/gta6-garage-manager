--!strict
local H = require("./harness")
local Catalog = require("./_stage/garages_catalog")
local Tree = require("./_stage/garages_tree")
local Screens = require("./_stage/garages_screens")
local F = require("./fixtures/rows")

local function model()
    return Tree.build(F.rows :: any, Catalog, H.joaat)
end

local function garage_named(m: any, name: string, kind: string?): any
    for _, g in ipairs(m.garages) do
        if g.name == name and (kind == nil or g.kind == kind) then
            return g
        end
    end
    error("no garage " .. name)
end

local function actions()
    local calls = {}
    local a = {}
    for _, name in ipairs({ "open_garage", "open_car", "open_move_to", "confirm", "do_move", "cancel", "back", "refresh", "set_waypoint" }) do
        a[name] = function(...)
            calls[#calls + 1] = name
        end
    end
    return a, calls
end

local function labels(rows: { any }): { string }
    local out = {}
    for _, r in ipairs(rows) do
        out[#out + 1] = r.label
    end
    return out
end

local function find(rows: { any }, label: string): any
    for _, r in ipairs(rows) do
        if r.label == label then
            return r
        end
    end
    error("no row " .. label)
end

H.run({
    unnamed_garage_row_carries_its_property_id = function()
        local a = (actions() :: any)
        local rows = Screens.garages(model(), a)
        local found = nil
        for _, r in ipairs(rows) do
            if r.label == "Garage (4 spots)" then
                found = r
            end
        end
        H.eq(found ~= nil, true)
        H.eq(string.find((found :: any).detail, "property BA1CA319", 1, true) ~= nil, true)
    end,
    named_garage_row_has_no_property_id = function()
        local a = (actions() :: any)
        for _, r in ipairs(Screens.garages(model(), a)) do
            if r.label == "Thompson Court Garage" then
                H.eq(string.find(r.detail, "property", 1, true), nil)
            end
        end
    end,
    garages_rows = function()
        local a, calls = actions()
        local rows = Screens.garages(model(), a)
        H.eq(rows[1].label, "Billionaire penthouse")
        H.eq(rows[1].kind, "action")
        H.eq(rows[1].detail, "3/3 · '65 Chino, Schafter S, Growler")
        H.eq(rows[2].label, "Billionaire penthouse (outdoor)")
        H.eq(rows[2].detail, "0/3 · empty")
        H.eq(find(rows, "Thompson Court Garage").detail, "2/2 · '78 Tulip M-100, '77 Manana")
        H.eq(find(rows, "Not in a garage (1)").kind, "header")
        H.eq(find(rows, "'95 Cheetah").kind, "info")
        H.eq(rows[#rows].label, "Refresh")
        H.eq(rows[#rows].kind, "action")
        rows[1].on_select()
        rows[#rows].on_select()
        H.eq(calls, { "open_garage", "refresh" })
    end,
    garage_rows = function()
        local a, calls = actions()
        local g = garage_named(model(), "Garage (4 spots)")
        local rows = Screens.garage(g, a)
        H.eq(labels(rows), { "Spot 1", "Spot 2", "Spot 3", "'32 Hustler" })
        H.eq(rows[1].kind, "info")
        H.eq(rows[1].detail, "empty")
        H.eq(rows[4].kind, "action")
        H.eq(rows[4].detail, "Spot 4")
        rows[4].on_select()
        H.eq(calls, { "open_car" })
    end,
    garage_rows_offer_waypoint_when_located = function()
        local a, calls = actions()
        local g = garage_named(model(), "Garage (4 spots)")
        local rows = Screens.garage(g, a, { x = 1, y = 2, z = 3 })
        H.eq(labels(rows), { "Spot 1", "Spot 2", "Spot 3", "'32 Hustler", "Set waypoint" })
        H.eq(rows[#rows].kind, "action")
        rows[#rows].on_select()
        H.eq(calls, { "set_waypoint" })
    end,
    garage_rows_without_location_have_no_waypoint = function()
        local a = actions()
        local g = garage_named(model(), "Garage (4 spots)")
        H.eq(labels(Screens.garage(g, a, nil)), { "Spot 1", "Spot 2", "Spot 3", "'32 Hustler" })
    end,
    car_rows = function()
        local a, calls = actions()
        local m = model()
        local g = garage_named(m, "Thompson Court Garage")
        local rows = Screens.car(g.spots[1].car, g, a)
        H.eq(rows[1].kind, "info")
        H.eq(rows[1].label, "'78 Tulip M-100")
        H.eq(rows[1].detail, "Thompson Court Garage, spot 1")
        H.eq(rows[2].label, "Move to…")
        H.eq(rows[2].kind, "action")
        rows[2].on_select()
        H.eq(calls, { "open_move_to" })
    end,
    move_to_rows = function()
        local a, calls = actions()
        local m = model()
        local from = garage_named(m, "Thompson Court Garage")
        local rows = Screens.move_to(m, from, false, a)
        H.eq(labels(rows), { "Billionaire penthouse", "Billionaire penthouse (outdoor)", "Garage (4 spots)" })
        H.eq(rows[1].kind, "info")
        H.eq(rows[1].detail, "full")
        H.eq(rows[2].kind, "info")
        H.eq(rows[2].detail, "outdoor, not yet enabled")
        H.eq(rows[3].kind, "action")
        H.eq(rows[3].detail, "1/4 · spot 1 free")
        rows[3].on_select()
        H.eq(calls, { "confirm" })
    end,
    move_to_outdoor_enabled = function()
        local a = actions()
        local m = model()
        local rows = Screens.move_to(m, garage_named(m, "Thompson Court Garage"), true, a)
        H.eq(rows[2].kind, "action")
        H.eq(rows[2].detail, "0/3 · spot 1 free")
    end,
    confirm_rows = function()
        local a, calls = actions()
        local m = model()
        local from = garage_named(m, "Thompson Court Garage")
        local to = garage_named(m, "Garage (4 spots)")
        local rows = Screens.confirm(from.spots[2].car, from, to, to.spots[1], a)
        H.eq(labels(rows), { "Move '77 Manana", "from Thompson Court Garage to Garage (4 spots), spot 1", "Move", "Cancel" })
        H.eq(rows[1].kind, "info")
        H.eq(rows[2].kind, "info")
        H.eq(rows[3].kind, "action")
        H.eq(rows[4].kind, "action")
        rows[3].on_select()
        rows[4].on_select()
        H.eq(calls, { "do_move", "cancel" })
    end,
    result_rows = function()
        local a, calls = actions()
        H.eq(Screens.result("moving", nil, a)[1].label, "Moving…")
        H.eq(Screens.result("moving", nil, a)[1].kind, "info")
        H.eq(#Screens.result("moving", nil, a), 1)
        H.eq(Screens.result("moved", nil, a)[1].label, "Moved. Saves with your next game save.")
        H.eq(Screens.result("unchanged", nil, a)[1].label, "The game did not apply the move.")
        H.eq(Screens.result("elsewhere", "parent 80000000-00000000-D38E6C71-3066FC99", a)[1].label, "The car is somewhere else now: parent 80000000-00000000-D38E6C71-3066FC99")
        H.eq(Screens.result("missing", "guid X", a)[1].label, "The car was not found: guid X")
        H.eq(Screens.result("refused", "spot taken", a)[1].label, "Refused: spot taken")
        local rows = Screens.result("moved", nil, a)
        H.eq(rows[2].label, "Back to garages")
        H.eq(rows[2].kind, "action")
        rows[2].on_select()
        H.eq(calls, { "back" })
    end,
    loading_rows = function()
        local rows = Screens.loading()
        H.eq(#rows, 1)
        H.eq(rows[1].kind, "info")
        H.eq(rows[1].label, "Reading garages…")
    end,
    unknown_car_hex_in_rows = function()
        local a = actions()
        local g: any = { property = 0x99, name = "Garage (1 spot)", kind = "indoor", property_kind = "unknown", guid = "G", container_guid = "C", capacity = 1, occupied = 1,
            spots = { { index = 0, slot = 0x2255FA35, car = { guid = "X", item = 0x12345678, name = Catalog.car_name(0x12345678), parent = "G", slot = 0x2255FA35 } } } }
        local m: any = { garages = { g }, loose = {}, cars = 1 }
        local rows = Screens.garages(m, a)
        H.eq(rows[1].detail, "1/1 · Car 12345678 · property 00000099")
        local crow = Screens.garage(g, a)[1]
        H.eq(crow.label, "Car 12345678")
        local car_rows = Screens.car(g.spots[1].car, g, a)
        H.eq(car_rows[1].detail, "Garage (1 spot), spot 1 · item 12345678")
    end,
    empty_model = function()
        local a = actions()
        local rows = Screens.garages({ garages = {}, loose = {}, cars = 0 } :: any, a)
        H.eq(rows[1].kind, "info")
        H.eq(rows[1].label, "No garages found")
        H.eq(rows[#rows].label, "Refresh")
    end,
})
