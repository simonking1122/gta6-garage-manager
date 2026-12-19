--!strict
-- Pure row builders for the phone app screens. Copy is pinned by the design doc; the rows'
-- on_select closures call back into Actions, which the driver supplies.

local Screens = {}

export type Row = { kind: string, label: string, detail: string?, on_select: (() -> ())? }
export type Actions = {
    open_garage: (any) -> (),
    open_car: (any, any) -> (),
    open_move_to: (any, any) -> (),
    confirm: (any, any, any, any) -> (),
    do_move: () -> (),
    cancel: () -> (),
    back: () -> (),
    refresh: () -> (),
    set_waypoint: (any) -> (),
}
export type ResultState = "moving" | "moved" | "unchanged" | "elsewhere" | "missing" | "refused"

local function garage_label(g: any): string
    return if g.kind == "outdoor" then g.name .. " (outdoor)" else g.name
end

local function car_list(g: any): string
    local names = {}
    for _, s in ipairs(g.spots) do
        if s.car ~= nil then
            names[#names + 1] = s.car.name
        end
    end
    return if #names == 0 then "empty" else table.concat(names, ", ")
end

local function occupancy(g: any): string
    return string.format("%d/%d", g.occupied, g.capacity)
end

local function free_spot(g: any): any
    for _, s in ipairs(g.spots) do
        if s.car == nil then
            return s
        end
    end
    return nil
end

-- Catalog fallback names for garages look like "Garage (3 spots)"; two of those are told apart by
-- the property id in the detail.
local function unnamed_garage(g: any): boolean
    return string.match(g.name, "^Garage %(%d+ spots?%)$") ~= nil or g.name == "Garage"
end

-- Catalog fallback names look like "Car 1A2B3C4D"; those rows also carry the item id in detail.
local function unknown_item(car: any): boolean
    return string.match(car.name, "^Car %x%x%x%x%x%x%x%x$") ~= nil
end

function Screens.garages(m: any, a: Actions): { Row }
    local rows: { Row } = {}
    if #m.garages == 0 then
        rows[#rows + 1] = { kind = "info", label = "No garages found", detail = "Read again after the game has loaded your save" }
    end
    for _, g in ipairs(m.garages) do
        local garage = g
        rows[#rows + 1] = {
            kind = "action",
            label = garage_label(garage),
            detail = occupancy(garage) .. " · " .. car_list(garage) .. (if unnamed_garage(garage) then string.format(" · property %08X", garage.property) else ""),
            on_select = function()
                a.open_garage(garage)
            end,
        }
    end
    if #m.loose > 0 then
        rows[#rows + 1] = { kind = "header", label = string.format("Not in a garage (%d)", #m.loose) }
        for _, c in ipairs(m.loose) do
            rows[#rows + 1] = { kind = "info", label = c.name, detail = if unknown_item(c) then string.format("item %08X", c.item) else "out in the world or in the impound" }
        end
    end
    rows[#rows + 1] = { kind = "action", label = "Refresh", on_select = function()
        a.refresh()
    end }
    return rows
end

-- `location`: where the garage is, when the catalog knows it; then a waypoint can be set.
function Screens.garage(g: any, a: Actions, location: any?): { Row }
    local rows: { Row } = {}
    for _, s in ipairs(g.spots) do
        local spot = s
        local spot_name = string.format("Spot %d", spot.index + 1)
        if spot.car == nil then
            rows[#rows + 1] = { kind = "info", label = spot_name, detail = "empty" }
        else
            local car: any = spot.car
            rows[#rows + 1] = {
                kind = "action",
                label = car.name,
                detail = spot_name,
                on_select = function()
                    a.open_car(car, g)
                end,
            }
        end
    end
    if location ~= nil then
        rows[#rows + 1] = {
            kind = "action",
            label = "Set waypoint",
            detail = "on the map, to this garage",
            on_select = function()
                a.set_waypoint(g)
            end,
        }
    end
    return rows
end

function Screens.car(c: any, g: any, a: Actions): { Row }
    local spot_index = 0
    for _, s in ipairs(g.spots) do
        if s.car ~= nil and s.car.guid == c.guid then
            spot_index = s.index
        end
    end
    local detail = string.format("%s, spot %d", g.name, spot_index + 1)
    if unknown_item(c) then
        detail ..= string.format(" · item %08X", c.item)
    end
    return {
        { kind = "info", label = c.name, detail = detail },
        { kind = "action", label = "Move to…", on_select = function()
            a.open_move_to(c, g)
        end },
    }
end

function Screens.move_to(m: any, from: any, outdoor_enabled: boolean, a: Actions): { Row }
    local rows: { Row } = {}
    local car: any = nil
    for _, g in ipairs(m.garages) do
        if g ~= from then
            local target = g
            local spot = free_spot(target)
            if spot == nil then
                rows[#rows + 1] = { kind = "info", label = garage_label(target), detail = "full" }
            elseif target.kind == "outdoor" and not outdoor_enabled then
                rows[#rows + 1] = { kind = "info", label = garage_label(target), detail = "outdoor, not yet enabled" }
            elseif target.property_kind == "impound" then
                rows[#rows + 1] = { kind = "info", label = garage_label(target), detail = "impound" }
            else
                rows[#rows + 1] = {
                    kind = "action",
                    label = garage_label(target),
                    detail = string.format("%s · spot %d free", occupancy(target), spot.index + 1),
                    on_select = function()
                        a.confirm(car, from, target, spot)
                    end,
                }
            end
        end
    end
    if #rows == 0 then
        rows[#rows + 1] = { kind = "info", label = "No other garage has a free spot" }
    end
    return rows
end

-- The driver knows which car is being moved; move_to's rows call confirm with the car it binds.
function Screens.move_to_for(c: any, m: any, from: any, outdoor_enabled: boolean, a: Actions): { Row }
    local bound: Actions = table.clone(a)
    bound.confirm = function(_, f, t, s)
        a.confirm(c, f, t, s)
    end
    return Screens.move_to(m, from, outdoor_enabled, bound)
end

function Screens.confirm(c: any, from: any, to: any, spot: any, a: Actions): { Row }
    return {
        { kind = "info", label = "Move " .. c.name },
        { kind = "info", label = string.format("from %s to %s, spot %d", from.name, to.name, spot.index + 1) },
        { kind = "action", label = "Move", on_select = function()
            a.do_move()
        end },
        { kind = "action", label = "Cancel", on_select = function()
            a.cancel()
        end },
    }
end

local RESULT_COPY: { [string]: string } = {
    moving = "Moving…",
    moved = "Moved. Saves with your next game save.",
    unchanged = "The game did not apply the move.",
    elsewhere = "The car is somewhere else now: %s",
    missing = "The car was not found: %s",
    refused = "Refused: %s",
}

function Screens.result(state: ResultState, detail: string?, a: Actions): { Row }
    local copy = RESULT_COPY[state] or "Unknown result: %s"
    local label = if string.find(copy, "%%s") then string.format(copy, detail or "?") else copy
    local rows: { Row } = { { kind = "info", label = label } }
    if state ~= "moving" then
        rows[#rows + 1] = { kind = "action", label = "Back to garages", on_select = function()
            a.back()
        end }
    end
    return rows
end

function Screens.loading(): { Row }
    return { { kind = "info", label = "Reading garages…" } }
end

return Screens
