--!strict
-- The garage tree: builds a model (garages, spots, cars) from inventory item rows, and reads
-- those rows from the game one collection per tick. Build is pure; the collector needs a Native.

local Tree = {}

export type Car = { guid: string, item: number, name: string, parent: string, slot: number, inv: number? }
export type Spot = { index: number, slot: number, car: Car? }
export type Garage = {
    property: number,
    name: string,
    kind: "indoor" | "outdoor",
    property_kind: string,
    guid: string,
    container_guid: string,
    capacity: number,
    occupied: number,
    spots: { Spot },
}
export type Model = { garages: { Garage }, loose: { Car }, cars: number, read_at: number? }

type Row = { guid: string, item: number, parent: string, slot: number, flag: number, qty: number, count: number, inv: number? }
type CatalogLike = {
    car_name: (number) -> string,
    property_name: (number, number?) -> string,
    property_kind: (number) -> string,
    GARAGE_CAPACITY: { [number]: number },
}

Tree.SLOT_PROPERTY = 0xE99F1E83
Tree.SLOT_CONTAINER = 0x8D67A626
Tree.SLOT_AMBIENT = 0xBBAA729F
Tree.SLOT_GARAGE = 0x48C26615
Tree.MAX_SPOTS = 16
Tree.INV_LUCIA = 0xC0000002

local function spot_slots(joaat: (string) -> number): ({ number }, { [number]: number })
    local by_index: { number } = {}
    local index_of: { [number]: number } = {}
    for i = 0, Tree.MAX_SPOTS - 1 do
        local h = joaat("slotid_vehicle_" .. i)
        by_index[i + 1] = h
        index_of[h] = i
    end
    return by_index, index_of
end

-- Lucia's inventory wins when the same guid was read from both inventories.
local function pick_inv(cur: number?, new: number?): number?
    if cur == nil then
        return new
    end
    if new == Tree.INV_LUCIA then
        return new
    end
    return cur
end

function Tree.build(rows: { Row }, catalog: CatalogLike, joaat: (string) -> number): Model
    local by_guid: { [string]: Row } = {}
    local invs: { [string]: number? } = {}
    for _, r in ipairs(rows) do
        by_guid[r.guid] = r
        invs[r.guid] = pick_inv(invs[r.guid], r.inv)
    end
    local slots_by_index, index_of_slot = spot_slots(joaat)

    local function car_of(r: Row): Car
        return { guid = r.guid, item = r.item, name = catalog.car_name(r.item), parent = r.parent, slot = r.slot, inv = invs[r.guid] }
    end

    local garages: { Garage } = {}
    local garage_guids: { [string]: Garage } = {}
    for _, r in ipairs(rows) do
        if r.slot == Tree.SLOT_GARAGE and garage_guids[r.guid] == nil then
            local container = by_guid[r.parent]
            local property = container and by_guid[container.parent] or nil
            if container ~= nil and property ~= nil and (container.slot == Tree.SLOT_CONTAINER or container.slot == Tree.SLOT_AMBIENT) then
                local pkind = catalog.property_kind(property.item)
                if pkind ~= "impound" then
                    local highest = -1
                    for _, c in ipairs(rows) do
                        local idx = index_of_slot[c.slot]
                        if c.parent == r.guid and idx ~= nil and idx > highest then
                            highest = idx
                        end
                    end
                    local capacity = catalog.GARAGE_CAPACITY[r.item] or math.max(r.count, highest + 1, 1)
                    local g: Garage = {
                        property = property.item,
                        name = catalog.property_name(property.item, capacity),
                        kind = if container.slot == Tree.SLOT_AMBIENT then "outdoor" else "indoor",
                        property_kind = pkind,
                        guid = r.guid,
                        container_guid = container.guid,
                        capacity = capacity,
                        occupied = 0,
                        spots = {},
                    }
                    for i = 1, capacity do
                        g.spots[i] = { index = i - 1, slot = slots_by_index[i], car = nil }
                    end
                    garages[#garages + 1] = g
                    garage_guids[r.guid] = g
                end
            end
        end
    end

    local loose: { Car } = {}
    local seen: { [string]: boolean } = {}
    local cars = 0
    for _, r in ipairs(rows) do
        local idx = index_of_slot[r.slot]
        if idx ~= nil and not seen[r.guid] then
            seen[r.guid] = true
            cars += 1
            local g = garage_guids[r.parent]
            if g ~= nil and idx < g.capacity then
                g.spots[idx + 1].car = car_of(r)
                g.occupied += 1
            elseif g == nil and by_guid[r.parent] == nil then
                loose[#loose + 1] = car_of(r)
            elseif g == nil then
                -- parent is a known row that is not a garage item (impound bay or similar): not ours
                cars -= 1
            else
                loose[#loose + 1] = car_of(r)
            end
        end
    end

    table.sort(garages, function(a: Garage, b: Garage)
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.kind < b.kind
    end)
    return { garages = garages, loose = loose, cars = cars }
end

function Tree.free_spot(g: Garage): Spot?
    for _, s in ipairs(g.spots) do
        if s.car == nil then
            return s
        end
    end
    return nil
end

function Tree.find_car(m: Model, guid: string): (Car?, Garage?)
    for _, g in ipairs(m.garages) do
        for _, s in ipairs(g.spots) do
            if s.car ~= nil and s.car.guid == guid then
                return s.car, g
            end
        end
    end
    for _, c in ipairs(m.loose) do
        if c.guid == guid then
            return c, nil
        end
    end
    return nil, nil
end

function Tree.targets(m: Model, from: Garage, outdoor_enabled: boolean): { Garage }
    local out = {}
    for _, g in ipairs(m.garages) do
        if g ~= from and g.property_kind ~= "impound" and Tree.free_spot(g) ~= nil and (outdoor_enabled or g.kind ~= "outdoor") then
            out[#out + 1] = g
        end
    end
    return out
end

-- Collector: one (inventory, slot) collection per step.
export type Collector = {
    step: (self: Collector) -> boolean,
    rows: (self: Collector) -> { Row },
    reset: (self: Collector) -> (),
}

type NativeLike = {
    collection_open: (self: any, inv: number, slot_hash: number?) -> (number?, number),
    collection_row: (self: any, coll: number, index: number) -> Row?,
    collection_close: (self: any, coll: number) -> (),
}

type CollectorImpl = {
    native: NativeLike,
    pairs: { { inv: number, slot: number } },
    next: number,
    got: { Row },
}

local CollectorMt = {}
CollectorMt.__index = CollectorMt

function CollectorMt.step(self: CollectorImpl): boolean
    local pair = self.pairs[self.next]
    if pair == nil then
        return true
    end
    local coll, count = self.native:collection_open(pair.inv, pair.slot)
    if coll ~= nil then
        for i = 0, count - 1 do
            local r = self.native:collection_row(coll, i)
            if r ~= nil then
                r.inv = pair.inv
                self.got[#self.got + 1] = r
            end
        end
        self.native:collection_close(coll)
    end
    self.next += 1
    return self.pairs[self.next] == nil
end

function CollectorMt.rows(self: CollectorImpl): { Row }
    return self.got
end

function CollectorMt.reset(self: CollectorImpl)
    self.next = 1
    self.got = {}
end

function Tree.collector(native: any, inv_ids: { number }, slots: { number }): Collector
    local pairs_list = {}
    for _, inv in ipairs(inv_ids) do
        for _, slot in ipairs(slots) do
            pairs_list[#pairs_list + 1] = { inv = inv, slot = slot }
        end
    end
    local self: CollectorImpl = { native = native, pairs = pairs_list, next = 1, got = {} }
    return (setmetatable(self, CollectorMt) :: any) :: Collector
end

function Tree.default_slots(joaat: (string) -> number): { number }
    local out = { Tree.SLOT_PROPERTY, Tree.SLOT_CONTAINER, Tree.SLOT_AMBIENT, Tree.SLOT_GARAGE }
    for i = 0, Tree.MAX_SPOTS - 1 do
        out[#out + 1] = joaat("slotid_vehicle_" .. i)
    end
    return out
end

return Tree
