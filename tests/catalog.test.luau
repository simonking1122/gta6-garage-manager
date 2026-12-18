--!strict
local H = require("./harness")
local Catalog = require("./_stage/garages_catalog")

H.run({
    hustler_named = function() H.eq(Catalog.car_name(0xCA1CB05D), "'32 Hustler") end,
    unknown_car_hex = function() H.eq(Catalog.car_name(0x12345678), "Car 12345678") end,
    thompson_override = function() H.eq(Catalog.property_name(0x72254FB4), "Thompson Court Garage") end,
    seventh_ave = function() H.eq(Catalog.property_name(0xD11302F8), "7th Ave Garage") end,
    unnamed_property_label = function()
        H.eq(Catalog.property_name(0xBA1CA319, 1), "Garage (1 spot)")
        H.eq(Catalog.property_name(0xBA1CA319, 2), "Garage (2 spots)")
        H.eq(Catalog.property_name(0xBA1CA319), "Garage")
    end,
    unknown_property_label = function() H.eq(Catalog.property_name(0x00000099, 3), "Garage (3 spots)") end,
    impound_kind = function() H.eq(Catalog.property_kind(0xDF585731), "impound") end,
    unnamed_known_kind = function() H.eq(Catalog.property_kind(0xBA1CA319), "garage") end,
    unknown_kind = function() H.eq(Catalog.property_kind(0x00000099), "unknown") end,
    location_absent = function() H.eq(Catalog.location(0x00000099), nil) end,
    del_rio_location_is_its_parking_spot = function()
        -- the game's real-estate record 6EDEA84D, vehicle lot 0; Simon stood 4 m from it
        local at = Catalog.location(0x03A8C82A)
        H.eq(at ~= nil, true)
        if at ~= nil then
            H.eq({ at.x, at.y, at.z }, { -978.62, 1378.79, 3.83 })
        end
    end,
    last_two_owned_garages_matched_by_elimination = function()
        -- the only owned two-spot garage left, and the only owned one-spot garage left
        H.eq(Catalog.property_name(0xBB1C2BF6, 2), "NE 15th Street Garage")
        H.eq(Catalog.property_name(0x4B6DC92F, 1), "Store n' Bolt")
        local ne, bolt = Catalog.location(0xBB1C2BF6), Catalog.location(0x4B6DC92F)
        H.eq(ne ~= nil and bolt ~= nil, true)
        if ne ~= nil and bolt ~= nil then
            H.eq({ ne.x, ne.y, ne.z }, { -348.79, 1708.18, 2.84 })
            H.eq({ bolt.x, bolt.y, bolt.z }, { -2924, 4213.85, 22.62 })
        end
    end,
    owned_named_garages_all_have_locations = function()
        for _, id in ipairs({ 0x72254FB4, 0x3CE76600, 0xD11302F8, 0x4035403B, 0x6B73F22B, 0x846AE545, 0x7223969A,
            0x1D2920C4, 0x25797657, 0x82398B06, 0x03A8C82A, 0x01C675FB, 0x3A65E599 }) do
            H.eq(Catalog.location(id) ~= nil, true)
        end
    end,
    locations_table_exists = function() H.eq(type(Catalog.LOCATIONS), "table") end,
    capacities = function()
        H.eq(Catalog.GARAGE_CAPACITY[0xB614395B], 1)
        H.eq(Catalog.GARAGE_CAPACITY[0x87D55CDE], 2)
        H.eq(Catalog.GARAGE_CAPACITY[0xFB904456], 3)
    end,
})
