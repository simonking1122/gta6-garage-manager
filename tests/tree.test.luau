--!strict
local H = require("./harness")
local Catalog = require("./_stage/garages_catalog")
local Tree = require("./_stage/garages_tree")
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
    error("no garage " .. name .. " " .. tostring(kind))
end

local function spot_names(g: any): { string }
    local out = {}
    for _, s in ipairs(g.spots) do
        out[#out + 1] = if s.car then s.car.name else "free"
    end
    return out
end

-- A fake Native for the collector: collection_open counts calls and serves rows per slot.
local function fake_native(all_rows: { any })
    local n = { opens = 0, closed = {} }
    function n.collection_open(_, inv: number, slot: number?): (number?, number)
        n.opens += 1
        local hits = {}
        for _, r in ipairs(all_rows) do
            if slot == nil or r.slot == slot then
                hits[#hits + 1] = r
            end
        end
        n.current = hits
        return n.opens, #hits
    end
    function n.collection_row(_, coll: number, index: number): any
        local r = n.current[index + 1]
        if r == nil then
            return nil
        end
        local copy = table.clone(r)
        copy.inv = nil
        return copy
    end
    function n.collection_close(_, coll: number)
        n.closed[#n.closed + 1] = coll
    end
    return n
end

H.run({
    counts = function()
        local m = model()
        H.eq(#m.garages, 4)
        H.eq(m.cars, 7)
        H.eq(#m.loose, 1)
        H.eq(m.loose[1].name, "'95 Cheetah")
        for _, g in ipairs(m.garages) do
            H.truthy(g.property_kind ~= "impound", "impound listed")
        end
    end,
    thompson_full = function()
        local g = garage_named(model(), "Thompson Court Garage")
        H.eq(g.capacity, 2)
        H.eq(g.occupied, 2)
        H.eq(Tree.free_spot(g), nil)
        H.eq(spot_names(g), { "'78 Tulip M-100", "'77 Manana" })
        H.eq(g.kind, "indoor")
        H.eq(g.guid, F.PREFIX .. "5B07C8EA")
        H.eq(g.property, 0x72254FB4)
    end,
    penthouse_kinds = function()
        local m = model()
        local indoor = garage_named(m, "Billionaire penthouse", "indoor")
        local outdoor = garage_named(m, "Billionaire penthouse", "outdoor")
        H.eq(indoor.occupied, 3)
        H.eq(indoor.capacity, 3)
        H.eq(outdoor.occupied, 0)
        H.eq(outdoor.capacity, 3)
        H.eq(outdoor.property_kind, "safehouse")
        H.eq((Tree.free_spot(outdoor) :: any).index, 0)
    end,
    default_slots_cover_every_spot_the_model_allows = function()
        local slots = Tree.default_slots(H.joaat)
        local want = H.joaat("slotid_vehicle_" .. (Tree.MAX_SPOTS - 1))
        local found = false
        for _, s in ipairs(slots) do
            if s == want then
                found = true
            end
        end
        H.eq(found, true)
        H.eq(#slots, 4 + Tree.MAX_SPOTS)
    end,
    four_spot_capacity = function()
        local g = garage_named(model(), "Garage (4 spots)")
        H.eq(g.capacity, 4)
        H.eq((Tree.free_spot(g) :: any).index, 0)
        H.eq(g.spots[4].car.name, "'32 Hustler")
        H.eq(g.spots[4].slot, H.joaat("slotid_vehicle_3"))
        H.eq(g.spots[1].slot, 0x2255FA35)
        H.eq(g.property, 0xBA1CA319)
    end,
    targets_indoor_only = function()
        local m = model()
        local from = garage_named(m, "Thompson Court Garage")
        local t = Tree.targets(m, from, false)
        H.eq(#t, 1)
        H.eq(t[1].name, "Garage (4 spots)")
    end,
    targets_outdoor_enabled = function()
        local m = model()
        local from = garage_named(m, "Thompson Court Garage")
        local t = Tree.targets(m, from, true)
        H.eq(#t, 2)
        H.eq(t[1].name, "Billionaire penthouse")
        H.eq(t[1].kind, "outdoor")
        H.eq(t[2].name, "Garage (4 spots)")
    end,
    sorted_by_name = function()
        local m = model()
        local names = {}
        for _, g in ipairs(m.garages) do
            names[#names + 1] = g.name .. "/" .. g.kind
        end
        H.eq(names, { "Billionaire penthouse/indoor", "Billionaire penthouse/outdoor", "Garage (4 spots)/indoor", "Thompson Court Garage/indoor" })
    end,
    find_car_hustler = function()
        local m = model()
        local car, g = Tree.find_car(m, F.PREFIX .. "AAAA0002")
        H.eq((car :: any).item, 0xCA1CB05D)
        H.eq((g :: any).property, 0xBA1CA319)
        H.eq((car :: any).inv, 0xC0000002)
        local none = Tree.find_car(m, "00000000-00000000-00000000-00000000")
        H.eq(none, nil)
    end,
    car_inv_prefers_lucia = function()
        local rows = {}
        for _, r in ipairs(F.rows) do
            rows[#rows + 1] = table.clone(r)
        end
        for _, r in ipairs(F.rows) do
            local copy = table.clone(r)
            copy.inv = 0xC0000003
            rows[#rows + 1] = copy
        end
        local m = Tree.build(rows :: any, Catalog, H.joaat)
        H.eq(m.cars, 7)
        local car = Tree.find_car(m, F.PREFIX .. "AAAA0002")
        H.eq((car :: any).inv, 0xC0000002)
    end,
    collector_reset = function()
        local n = fake_native(F.rows :: any)
        local c = Tree.collector(n :: any, { 0xC0000002 }, { 0xE99F1E83, 0x48C26615, 0x2255FA35 })
        H.eq(c:step(), false)
        H.eq(c:step(), false)
        H.eq(n.opens, 2)
        H.eq(#c:rows(), 9, "4 property rows + 5 garage rows")
        H.eq(c:rows()[1].inv, 0xC0000002)
        c:reset()
        H.eq(#c:rows(), 0)
        H.eq(c:step(), false)
        H.eq(n.opens, 3)
        H.eq(#c:rows(), 4, "pair 1 reopened: the 4 property rows")
        H.eq(c:step(), false)
        H.eq(c:step(), true)
        H.eq(#n.closed, 5)
    end,
})
