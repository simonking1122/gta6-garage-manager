-- The list is read again every time the app opens: a save reload or a car parked by hand while the
-- phone was away must show.
local H = require("./harness")
local M = require("./_stage/sim")

H.run({
    reopening_shows_what_changed_while_closed = function()
        M.open(); M.tick(80)
        M.S.phone = false; M.tick(5)
        for _, r in ipairs(M.S.rows) do
            if r.guid == M.P .. "7537ED14" then -- the Manana, now parked at 7th Ave
                r.parent = M.P .. "AAAA0001"
                r.slot = M.V[0]
            end
        end
        M.S.phone = true; M.tick(5); M.open(); M.tick(300)
        H.eq(string.find(M.labels(), "7th Ave Garage [1/3", 1, true) ~= nil, true)
    end,
})
