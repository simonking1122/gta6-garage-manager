--!strict
local H = require("./harness")
local Log = require("../scripts/lib/garages_log")

local function sink()
    local got = {}
    return got, function(line: string)
        got[#got + 1] = line
    end
end

H.run({
    queue_30_flush_12 = function()
        local got, s = sink()
        local log = Log.new(s)
        for i = 1, 30 do
            log:log("line %d", i)
        end
        H.eq(#got, 0)
        log:flush()
        H.eq(#got, 12)
        H.eq(log:pending(), 18)
        H.eq(got[1], "garages: line 1")
        H.eq(got[12], "garages: line 12")
        log:flush()
        log:flush()
        H.eq(#got, 30)
        H.eq(log:pending(), 0)
        H.eq(got[30], "garages: line 30")
    end,
    prefix_and_format = function()
        local got, s = sink()
        local log = Log.new(s)
        log:log("car %08X", 0xCA1CB05D)
        log:flush()
        H.eq(got[1], "garages: car CA1CB05D")
    end,
    custom_prefix_and_rate = function()
        local got, s = sink()
        local log = Log.new(s, "p: ", 3)
        for i = 1, 5 do
            log:log("x")
        end
        log:flush()
        H.eq(#got, 3)
        H.eq(got[1], "p: x")
    end,
    drain_sends_all = function()
        local got, s = sink()
        local log = Log.new(s)
        for i = 1, 40 do
            log:log("d%d", i)
        end
        log:drain()
        H.eq(#got, 40)
        H.eq(log:pending(), 0)
    end,
})
