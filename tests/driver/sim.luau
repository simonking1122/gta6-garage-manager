-- Drives the real driver through the stub: a small save (Thompson Court full, 7th Ave and Del Rio
-- empty), then ticks, key presses and row picks. One driver per process: each scenario is its own
-- tests/driver_*.test.luau.
local vise = require("./vise_stub")
local PhoneApp = require("./phone_app")
local S = vise._t
local P = "80000000-00000000-D38E6C71-"
local SP, SC, SA, SG = 0xE99F1E83, 0x8D67A626, 0xBBAA729F, 0x48C26615
local V = { [0] = vise.joaat("slotid_vehicle_0"), vise.joaat("slotid_vehicle_1"), vise.joaat("slotid_vehicle_2"), vise.joaat("slotid_vehicle_3") }
local function row(guid, item, parent, slot, count) return { guid = guid, item = item, parent = parent, slot = slot, count = count or 0 } end
S.rows = {
    row(P .. "5B07C8E8", 0x72254FB4, P .. "3066FC9C", SP, 1), -- Thompson Court (2 spots, full)
    row(P .. "5B07C8E9", 0x6DBB8EDF, P .. "5B07C8E8", SC, 1),
    row(P .. "5B07C8EA", 0x87D55CDE, P .. "5B07C8E9", SG, 2),
    row(P .. "F48CF155", 0x69F6929E, P .. "5B07C8EA", V[0]),  -- Tulip
    row(P .. "7537ED14", 0xE74AD09B, P .. "5B07C8EA", V[1]),  -- Manana
    row(P .. "AAAA00FF", 0xD11302F8, P .. "3066FC9C", SP, 1), -- 7th Ave (3 spots, empty)
    row(P .. "AAAA0000", 0xFE11E285, P .. "AAAA00FF", SC, 1),
    row(P .. "AAAA0001", 0xFB904456, P .. "AAAA0000", SG, 0),
    row(P .. "BBBB00FF", 0x03A8C82A, P .. "3066FC9C", SP, 1), -- Del Rio (1 spot, empty)
    row(P .. "BBBB0000", 0xFE11E286, P .. "BBBB00FF", SC, 1),
    row(P .. "BBBB0001", 0xB614395B, P .. "BBBB0000", SG, 0),
}
require("./garages_driver")
local app = PhoneApp._t.app
local M = { S = S, app = app, P = P, V = V }
function M.tick(n) for _ = 1, (n or 1) do S.tick(1 / 60) end end
function M.open() PhoneApp._t.on_open() end
function M.labels()
    local out = {}
    for _, r in ipairs(app.rows) do out[#out + 1] = r.label .. (if r.detail then " [" .. r.detail .. "]" else "") end
    return table.concat(out, " | ")
end
function M.key(k) S.keys[k] = true; M.tick(1); S.keys[k] = nil; M.tick(12) end
function M.pick(prefix)
    for i, r in ipairs(app.rows) do
        if string.sub(r.label, 1, #prefix) == prefix then
            app.selected = i
            M.key("ENTER")
            return
        end
    end
    error("no row starting " .. prefix .. " in: " .. M.labels())
end
-- NUMPAD5 and friends: a key edge the driver reads with just_pressed
function M.press(k) S.pressed[k] = true; M.tick(1); S.pressed[k] = nil; M.tick(2) end
function M.say(what) print(string.format("%-34s visible=%s moves=%d opens=%d :: %s", what, tostring(app.visible), #S.moves, S.opens, M.labels())) end
function M.logs(pat) for _, l in ipairs(S.logs) do if string.find(l, pat) then print("   log: " .. l) end end end
return M
