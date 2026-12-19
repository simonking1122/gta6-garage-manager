-- Closing the phone right after "Moved" drops the refresh that follows a move; reopening must still
-- show the car where it went.
local H = require("./harness")
local M = require("./_stage/sim")

H.run({
    reopening_after_a_move_shows_the_car_in_its_new_garage = function()
        M.open(); M.tick(80)
        M.pick("Thompson"); M.pick("'77 Manana"); M.pick("Move to"); M.pick("7th Ave")
        M.S.keys.ENTER = true; M.app.selected = 3; M.tick(1); M.S.keys.ENTER = nil
        local n = 0
        while not string.find(M.labels(), "Moved", 1, true) and n < 600 do
            M.tick(1)
            n += 1
        end
        H.eq(#M.S.moves, 1)
        M.tick(8); M.S.phone = false; M.tick(2)
        M.S.phone = true; M.tick(3); M.open(); M.tick(300)
        H.eq(string.find(M.labels(), "7th Ave Garage [1/3", 1, true) ~= nil, true)
    end,
})
