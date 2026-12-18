--!strict
local H = require("./harness")
local Catalog = require("./_stage/garages_catalog")

H.run({
    hustler_named = function() H.eq(Catalog.car_name(0xCA1CB05D), "'32 Hustler") end,
    unknown_car_hex = function() H.eq(Catalog.car_name(0x12345678), "Car 12345678") end,
    thompson_override = function() H.eq(Catalog.property_name(0x72254FB4), "Thompson Court Garage") end,
    seventh_ave = function() H.eq(Catalog.property_name(0xD11302F8), "7th Ave Garage") end,
    unnamed_property_label = function()
        H.eq(Catalog.property_name(0x4B6DC92F, 1), "Garage (1 spot)")
        H.eq(Catalog.property_name(0x4B6DC92F, 2), "Garage (2 spots)")
        H.eq(Catalog.property_name(0x4B6DC92F), "Garage")
    end,
    unknown_property_label = function() H.eq(Catalog.property_name(0x00000099, 3), "Garage (3 spots)") end,
    impound_kind = function() H.eq(Catalog.property_kind(0xDF585731), "impound") end,
    unnamed_known_kind = function() H.eq(Catalog.property_kind(0x4B6DC92F), "garage") end,
    unknown_kind = function() H.eq(Catalog.property_kind(0x00000099), "unknown") end,
    location_absent = function() H.eq(Catalog.location(0x00000099), nil) end,
    locations_table_exists = function() H.eq(type(Catalog.LOCATIONS), "table") end,
    capacities = function()
        H.eq(Catalog.GARAGE_CAPACITY[0xB614395B], 1)
        H.eq(Catalog.GARAGE_CAPACITY[0x87D55CDE], 2)
        H.eq(Catalog.GARAGE_CAPACITY[0xFB904456], 3)
    end,
})
