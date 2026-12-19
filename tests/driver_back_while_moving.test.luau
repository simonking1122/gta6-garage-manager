-- Back during "Moving..." must not return to the list while a move is still on its way: the move
-- the player confirmed is sent once and its result is shown.
local H = require("./harness")
local M = require("./_stage/sim")

H.run({
    back_during_the_pre_move_read_waits_for_the_result = function()
        M.open(); M.tick(80)
        M.pick("Thompson"); M.pick("'77 Manana"); M.pick("Move to"); M.pick("7th Ave")
        M.tick(700)
        M.S.keys.ENTER = true; M.app.selected = 3; M.tick(1); M.S.keys.ENTER = nil; M.tick(11)
        M.S.keys.BACKSPACE = true; M.tick(1); M.S.keys.BACKSPACE = nil
        H.eq(string.find(M.labels(), "Thompson Court Garage", 1, true), nil) -- still the result screen
        M.tick(200)
        H.eq(#M.S.moves, 1)
        H.eq(string.find(M.labels(), "Moved", 1, true) ~= nil, true)
    end,
})
