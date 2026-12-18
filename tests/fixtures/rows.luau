--!strict
-- Item rows copied from the 2026-12-18 probe of Simon's save (garage_probe v2/v4 in vise.log),
-- plus an invented 4-spot garage under the unnamed property 4B6DC92F.

local H = require("../harness")

type Row = { guid: string, item: number, parent: string, slot: number, flag: number?, qty: number?, count: number?, inv: number? }

local P = "80000000-00000000-D38E6C71-"
local SLOT_PROPERTY, SLOT_CONTAINER, SLOT_AMBIENT, SLOT_GARAGE = 0xE99F1E83, 0x8D67A626, 0xBBAA729F, 0x48C26615
local SPOT = { [0] = 0x2255FA35, 0x1142580E, 0xA772847C, H.joaat("slotid_vehicle_3") }

local function row(guid: string, item: number, parent: string, slot: number, count: number?, flag: number?): Row
    return { guid = guid, item = item, parent = parent, slot = slot, flag = flag or 0, qty = 1, count = count or 0, inv = 0xC0000002 }
end

local rows: { Row } = {
    -- Thompson Court Garage (property 72254FB4): garage_02, full
    row(P .. "5B07C8E8", 0x72254FB4, P .. "3066FC9C", SLOT_PROPERTY, 1),
    row(P .. "5B07C8E9", 0x6DBB8EDF, P .. "5B07C8E8", SLOT_CONTAINER, 1),
    row(P .. "5B07C8EA", 0x87D55CDE, P .. "5B07C8E9", SLOT_GARAGE, 2),
    row(P .. "F48CF155", 0x69F6929E, P .. "5B07C8EA", SPOT[0], 38),
    row(P .. "7537ED14", 0xE74AD09B, P .. "5B07C8EA", SPOT[1], 33),
    -- Billionaire penthouse (01C675FB): outdoor garage_03 empty, indoor garage_03 full
    row("80000000-00000000-25767611-E9FB4C9A", 0x01C675FB, P .. "3066FC9C", SLOT_PROPERTY, 1),
    row("80000000-00000000-25767611-E9FB4C9B", 0x29A5F3A0, "80000000-00000000-25767611-E9FB4C9A", SLOT_AMBIENT, 1),
    row("80000000-00000000-25767611-E9FB4C9C", 0xFB904456, "80000000-00000000-25767611-E9FB4C9B", SLOT_GARAGE, 0),
    row("80000000-00000000-25767611-E9FB4C9D", 0x39A4CA32, "80000000-00000000-25767611-E9FB4C9A", SLOT_CONTAINER, 1),
    row("80000000-00000000-25767611-E9FB4C9E", 0xFB904456, "80000000-00000000-25767611-E9FB4C9D", SLOT_GARAGE, 3),
    row(P .. "4BA92136", 0x7A0C9E46, "80000000-00000000-25767611-E9FB4C9E", SPOT[0], 30),
    row(P .. "F50FB695", 0x308367B5, "80000000-00000000-25767611-E9FB4C9E", SPOT[1], 52),
    row(P .. "704331EF", 0xFD5F2FCB, "80000000-00000000-25767611-E9FB4C9E", SPOT[2], 23),
    -- Impound (DF585731): excluded
    row(P .. "3066FCDA", 0xDF585731, P .. "3066FC9D", SLOT_PROPERTY, 1),
    row(P .. "3066FCDB", 0x7BCB4ABA, P .. "3066FCDA", SLOT_CONTAINER, 1),
    row(P .. "3066FCDC", 0x46E1135F, P .. "3066FCDB", SLOT_GARAGE, 0),
    -- '95 Cheetah under an uncollected root: loose
    row("80000000-00000000-895E2E5B-EBF39F89", 0xE318F7DF, P .. "3066FC99", SPOT[0], 44, 1),
    -- Invented 4-spot garage under the unnamed property 4B6DC92F, Hustler in spot 3
    row(P .. "AAAA00FF", 0x4B6DC92F, P .. "3066FC9C", SLOT_PROPERTY, 1),
    row(P .. "AAAA0000", 0xFE11E285, P .. "AAAA00FF", SLOT_CONTAINER, 1),
    row(P .. "AAAA0001", 0x12345678, P .. "AAAA0000", SLOT_GARAGE, 1),
    row(P .. "AAAA0002", 0xCA1CB05D, P .. "AAAA0001", SPOT[3], 21),
}

return {
    rows = rows,
    SPOT = SPOT,
    PREFIX = P,
}
