-- A stand-in for VISE's `vise` global, for running the real driver (scripts/garages.luau) under the
-- Luau CLI. tests/stage.ps1 copies this folder into tests/_stage and stages the driver beside it.
-- `vise._t` is the test's handle: the inventory rows, the keys held, the moves the driver sent.
local Codec = require("./garages_codec")
local S = { logs = {}, keys = {}, pressed = {}, phone = true, rows = {}, moves = {}, apply = true, opens = 0, colls = {}, waypoints = {} }
local vise = { _t = S }
local BASE = 0x7FF876DC0000
local function joaat(s)
    s = string.lower(s)
    local h = 0
    for i = 1, #s do
        h = bit32.band(h + string.byte(s, i), 0xFFFFFFFF)
        h = bit32.band(h + bit32.lshift(h, 10), 0xFFFFFFFF)
        h = bit32.bxor(h, bit32.rshift(h, 6))
    end
    h = bit32.band(h + bit32.lshift(h, 3), 0xFFFFFFFF)
    h = bit32.bxor(h, bit32.rshift(h, 11))
    h = bit32.band(h + bit32.lshift(h, 15), 0xFFFFFFFF)
    return h
end
vise.joaat = joaat
local function put(out, r)
    buffer.copy(out, 0, Codec.guid_bytes(r.guid), 0, 16)
    buffer.writeu32(out, 0x10, r.item)
    buffer.copy(out, 0x14, Codec.guid_bytes(r.parent), 0, 16)
    buffer.writeu32(out, 0x24, r.slot)
    buffer.writeu32(out, 0x28, r.flag or 0)
    buffer.writei32(out, 0x30, 1)
    buffer.writeu32(out, 0x38, r.count or 0)
end
vise.log = function(s) S.logs[#S.logs + 1] = s end
vise.native = {
    available = function() return true end,
    handle_valid = function(h) return h == "ped" end,
    call = function(name, sig, ...)
        local a = { ... }
        if name == "INVENTORY::_INVENTORY_GET_INVENTORY_OF_CHARACTER" then
            return if a[1] == 0xD058819F then 0xC0000002 else 0xC0000003
        elseif name == "INVENTORY::_INVENTORY_CREATE_ITEM_COLLECTION_WITH_FILTER" then
            local slot = buffer.readu32(a[2], 4)
            local hits = {}
            for _, r in ipairs(S.rows) do if r.slot == slot then hits[#hits + 1] = r end end
            S.colls[#S.colls + 1] = hits
            buffer.writei32(a[3], 0, #hits)
            S.opens += 1
            return #S.colls
        elseif name == "INVENTORY::_INVENTORY_GET_ITEM_FROM_COLLECTION_INDEX" then
            local r = S.colls[a[1]][a[2] + 1]
            if r == nil then return false end
            put(a[3], r)
            return true
        elseif name == "INVENTORY::_INVENTORY_RELEASE_ITEM_COLLECTION" then
            return
        elseif name == "INVENTORY::INVENTORY_GET_INVENTORY_ITEM" then
            local g = Codec.guid_text(a[2], 0)
            for _, r in ipairs(S.rows) do if r.guid == g then put(a[3], r) return true end end
            return false
        elseif name == "VEHICLE::_GET_ALL_STORED_VEHICLE_STATES" then
            Codec.write_u64(a[1], 0, 0x284240000)
            return
        elseif name == "INVENTORY::_INVENTORY_MOVE_INVENTORY_ITEM" then
            local req = a[2]
            local car, to, slot = Codec.guid_text(req, 0x14), Codec.guid_text(req, 0x24), buffer.readu32(req, 0x34)
            S.moves[#S.moves + 1] = { car = car, to = to, slot = slot }
            if S.apply then
                for _, r in ipairs(S.rows) do if r.guid == car then r.parent = to r.slot = slot end end
            end
            return 0x250000
        elseif name == "PLAYER::PLAYER_PED_ID" then
            return "ped"
        elseif name == "PED::GET_VEHICLE_PED_IS_USING" then
            return "none"
        elseif name == "PED::IS_PED_RUNNING_MOBILE_PHONE_TASK" then
            return S.phone
        elseif name == "MOBILE::_IS_PED_MOBILE_PHONE_ACTIVE" then
            return false
        elseif name == "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND" or name == "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND" then
            return "none"
        elseif name == "PLAYER::_GET_PLAYER_CHARACTER_HASH" then
            return 0x072B3FF4
        elseif name == "PED::IS_PED_IN_ANY_VEHICLE" then
            return false
        elseif name == "PAD::IS_CONTROL_PRESSED" then
            return false
        elseif name == "PAD::DISABLE_CONTROL_ACTION" then
            return
        elseif name == "HUD::_SET_NEW_WAYPOINT_AT_COORD" then
            S.waypoints[#S.waypoints + 1] = a
            return
        end
        error("unscripted native " .. name)
    end,
}
vise.memory = { read = function(addr, n)
    local b = buffer.create(n)
    if addr == Codec.addr_text(0x284240000) then
        Codec.write_u64(b, 0, BASE + 0xABC4750)
    elseif addr == Codec.addr_text(BASE + 0x5EFF19E) then
        for i, v in ipairs({ 0x87, 0x70, 0xF4, 0xBA, 0xED, 0x8B, 0x55, 0x9D }) do buffer.writeu8(b, i - 1, v) end
    elseif addr == Codec.addr_text(BASE + 0xAB3CD80) then
    else
        error("unscripted read " .. addr)
    end
    return b
end }
vise.input = {
    pad_is_down = function() return false end, pad_connected = function() return false end,
    pad_backend = function() return "none" end, pad_type = function() return "none" end, pad_name = function() return "" end,
    just_pressed = function(k) return S.pressed[k] == true end,
    is_down = function(k) return S.keys[k] == true end,
}
vise.gameui = {
    available = function() return true end,
    notice = function() end,
    phone = {
        is_open = function() return true end,
        screen_state = function() return { focused_app_kind = "vise_app", focused_app_id = 1, home_active = false } end,
        home_apps = function() return { { id = 1 } } end,
    },
}
vise.storage = { get = function() return nil end, set = function(k, v) S.stored = S.stored or {}; S.stored[k] = v end, remove = function() end }
vise.ui = { viewport_size = function() return 1920, 1080 end, on_hud = function(f) S.hud = f end, load_font = function() return 1 end }
vise.on_tick = function(f) S.tick = f end
vise.on_unload = function() end
return vise
