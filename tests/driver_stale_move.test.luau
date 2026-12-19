-- Move pressed on a list older than 10 s starts a re-read first. Closing the phone then drops the
-- read; the move that was waiting on it must die with it.
local H = require("./harness")
local M = require("./_stage/sim")

H.run({
    refresh_after_reopen_sends_no_move = function()
        M.open(); M.tick(80)
        M.pick("Thompson"); M.pick("'77 Manana"); M.pick("Move to"); M.pick("7th Ave")
        M.tick(700) -- 11.7 s on the confirm screen
        M.S.keys.ENTER = true; M.app.selected = 3; M.tick(1); M.S.keys.ENTER = nil; M.tick(6)
        M.S.phone = false; M.tick(1) -- phone closed while the re-read is in flight
        M.tick(60 * 600) -- ten minutes later
        M.S.phone = true; M.tick(5); M.open(); M.tick(120)
        M.pick("Refresh"); M.tick(200)
        H.eq(#M.S.moves, 0)
        -- and Move works again for a new choice
        M.pick("Thompson"); M.pick("'78 Tulip"); M.pick("Move to"); M.pick("Del Rio")
        M.S.keys.ENTER = true; M.app.selected = 3; M.tick(1); M.S.keys.ENTER = nil; M.tick(200) -- the Move row
        H.eq(#M.S.moves, 1)
        H.eq(M.S.moves[1].car, M.P .. "F48CF155")
        H.eq(M.S.moves[1].to, M.P .. "BBBB0001")
    end,
})
