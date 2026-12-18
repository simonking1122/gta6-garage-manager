--!strict
-- Thin adapter over vise.native.call for the natives the garage manager uses. Every call is
-- pcall-wrapped and logged on failure. Only call these from vise.on_tick.

local Codec = require("garages_codec")

type ItemRow = Codec.ItemRow

export type Native = {
    inventory_of: (self: Native, char_hash: number) -> number?,
    collection_open: (self: Native, inv: number, slot_hash: number?) -> (number?, number),
    collection_row: (self: Native, coll: number, index: number) -> ItemRow?,
    collection_close: (self: Native, coll: number) -> (),
    item_by_guid: (self: Native, inv: number, guid_text: string) -> ItemRow?,
    stored_states_object: (self: Native) -> number,
    mem_read: (self: Native, addr: number, n: number) -> buffer?,
    move_item: (self: Native, inv: number, req: buffer) -> number?,
    player_vehicle_guid: (self: Native) -> string?,
    control_pressed: (self: Native, hash: number) -> boolean,
    hold_off: (self: Native, hash: number) -> (),
    key_down: (self: Native, name: string) -> boolean,
    player_coords: (self: Native) -> (number?, number?, number?),
    set_waypoint: (self: Native, x: number, y: number, z: number) -> boolean,
    phone_up: (self: Native) -> boolean,
    glass_key: (self: Native, aspect: string) -> string,
    phone_points: (self: Native, locals: { { number } }) -> ({ { number }? }?, string?),
}

type Impl = {
    vise: any,
    log: any,
}

local Mt = {}
Mt.__index = Mt

local function call(self: Impl, name: string, sig: string, ...: any): ...any
    local res = { pcall(self.vise.native.call, name, sig, ...) }
    if not res[1] then
        self.log:log("native %s failed: %s", name, tostring(res[2]))
        return nil
    end
    return table.unpack(res, 2)
end

function Mt.inventory_of(self: Impl, char_hash: number): number?
    local id = call(self, "INVENTORY::_INVENTORY_GET_INVENTORY_OF_CHARACTER", "u32->i32", char_hash)
    if type(id) ~= "number" or id == 0 or id == -1 then
        return nil
    end
    return id
end

function Mt.collection_open(self: Impl, inv: number, slot_hash: number?): (number?, number)
    local count_buf = buffer.create(16)
    local coll = call(self, "INVENTORY::_INVENTORY_CREATE_ITEM_COLLECTION_WITH_FILTER", "i32,buf,buf->i32", inv,
        Codec.make_filter(slot_hash), count_buf)
    if type(coll) ~= "number" or coll < 0 then
        return nil, 0
    end
    return coll, buffer.readi32(count_buf, 0)
end

function Mt.collection_row(self: Impl, coll: number, index: number): ItemRow?
    local out = buffer.create(Codec.OUT_BYTES)
    local ok = call(self, "INVENTORY::_INVENTORY_GET_ITEM_FROM_COLLECTION_INDEX", "i32,i32,buf->b", coll, index, out)
    if ok ~= true then
        return nil
    end
    return Codec.decode_item(out)
end

function Mt.collection_close(self: Impl, coll: number)
    call(self, "INVENTORY::_INVENTORY_RELEASE_ITEM_COLLECTION", "i32->", coll)
end

function Mt.item_by_guid(self: Impl, inv: number, guid_text: string): ItemRow?
    local out = buffer.create(Codec.OUT_BYTES)
    local ok = call(self, "INVENTORY::INVENTORY_GET_INVENTORY_ITEM", "i32,buf,buf,b->b", inv, Codec.guid_bytes(guid_text), out, false)
    if ok ~= true then
        return nil
    end
    local row = Codec.decode_item(out)
    row.inv = inv
    return row
end

function Mt.stored_states_object(self: Impl): number
    local arr = buffer.create(16)
    call(self, "VEHICLE::_GET_ALL_STORED_VEHICLE_STATES", "buf,b->", arr, true)
    return Codec.read_u64(arr, 0)
end

function Mt.mem_read(self: Impl, addr: number, n: number): buffer?
    local memory = self.vise.memory
    if type(memory) ~= "table" or type(memory.read) ~= "function" then
        return nil
    end
    local ok, got = pcall(memory.read, Codec.addr_text(addr), n)
    if not ok then
        self.log:log("memory read at %s failed: %s", Codec.addr_text(addr), tostring(got))
        return nil
    end
    if type(got) == "string" then
        return buffer.fromstring(got)
    end
    if type(got) == "buffer" then
        return got
    end
    return nil
end

function Mt.move_item(self: Impl, inv: number, req: buffer): number?
    local tx = call(self, "INVENTORY::_INVENTORY_MOVE_INVENTORY_ITEM", "i32,sbuf->i32", inv, req)
    if type(tx) ~= "number" then
        return nil
    end
    return tx
end

function Mt.player_vehicle_guid(self: Impl): string?
    local ped = call(self, "PLAYER::PLAYER_PED_ID", "->h")
    if ped == nil or not self.vise.native.handle_valid(ped) then
        return nil
    end
    local veh = call(self, "PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    if veh == nil or not self.vise.native.handle_valid(veh) then
        return nil
    end
    local a, b = buffer.create(64), buffer.create(64)
    call(self, "ENTITY::_GET_INFO_FOR_ITEM_ON_ENTITY", "h,buf,buf->", veh, a, b)
    local guid = Codec.guid_text(b, 0)
    if guid == "00000000-00000000-00000000-00000000" then
        return nil
    end
    return guid
end

function Mt.control_pressed(self: Impl, hash: number): boolean
    return call(self, "PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, hash) == true
end

-- Holds a control off for this frame on the player pad and the frontend pad.
function Mt.hold_off(self: Impl, hash: number)
    call(self, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, hash, true)
    call(self, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 2, hash, true)
end

function Mt.player_coords(self: Impl): (number?, number?, number?)
    local ped = call(self, "PLAYER::PLAYER_PED_ID", "->h")
    if ped == nil then
        return nil, nil, nil
    end
    local x, y, z = call(self, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if type(x) ~= "number" then
        return nil, nil, nil
    end
    return x, y, z
end

-- The unpacked ABI (f32,f32,f32,i32): a packed v3 here is known to misfire on 1.0.2.1.
function Mt.set_waypoint(self: Impl, x: number, y: number, z: number): boolean
    local ok = pcall(self.vise.native.call, "HUD::_SET_NEW_WAYPOINT_AT_COORD", "f32,f32,f32,i32->", x, y, z, 0)
    return ok == true
end

function Mt.key_down(self: Impl, name: string): boolean
    local ok, v = pcall(self.vise.input.is_down, name)
    return ok and v == true
end

-- The phone is in the player's hand: VISE's is_open() stays true while the home object exists,
-- so the ped's phone task or active phone decides.
function Mt.phone_up(self: Impl): boolean
    local g = self.vise.gameui
    if type(g) ~= "table" or not g.available() or g.phone.is_open() ~= true then
        return false
    end
    local ped = call(self, "PLAYER::PLAYER_PED_ID", "->h")
    if ped == nil then
        return true
    end
    local task = call(self, "PED::IS_PED_RUNNING_MOBILE_PHONE_TASK", "h->b", ped)
    local active = call(self, "MOBILE::_IS_PED_MOBILE_PHONE_ACTIVE", "h->b", ped)
    return task == true or active == true
end

-- "<aspect>[:lucia][:car]": which glass quad applies now.
function Mt.glass_key(self: Impl, aspect: string): string
    local key = aspect
    local who = call(self, "PLAYER::_GET_PLAYER_CHARACTER_HASH", "i32->u32", 0)
    if who == 0xD058819F then
        key ..= ":lucia"
    end
    local ped = call(self, "PLAYER::PLAYER_PED_ID", "->h")
    if ped ~= nil and call(self, "PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", ped, false) == true then
        key ..= ":car"
    end
    return key
end

local screen_x, screen_y = buffer.create(8), buffer.create(8)

-- The handset prop in the player's hand, projected: one normalised screen point per local offset
-- (metres in the prop's frame), nil when no prop is in either hand. A point the game puts off
-- screen is still returned; the caller decides.
function Mt.phone_points(self: Impl, locals: { { number } }): ({ { number }? }?, string?)
    local ped = call(self, "PLAYER::PLAYER_PED_ID", "->h")
    if ped == nil then
        return nil, "no player ped"
    end
    local prop = call(self, "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND", "h->h", ped)
    local hand = "right"
    if prop == nil or not self.vise.native.handle_valid(prop) then
        prop = call(self, "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND", "h->h", ped)
        hand = "left"
    end
    if prop == nil or not self.vise.native.handle_valid(prop) then
        return nil, "no prop in either hand"
    end
    local out = {}
    for i, o in ipairs(locals) do
        local wx, wy, wz = call(self, "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", prop, o[1], o[2], o[3])
        if type(wx) ~= "number" then
            return nil, string.format("offset %d of the %s-hand prop failed", i, hand)
        end
        local on = call(self, "GRAPHICS::GET_SCREEN_COORD_FROM_WORLD_COORD", "v3,buf,buf->b", wx, wy, wz, screen_x, screen_y)
        if on == nil then
            return nil, string.format("projection of corner %d failed", i)
        end
        out[i] = { buffer.readf32(screen_x, 0), buffer.readf32(screen_y, 0) }
    end
    return out, nil
end

local Native = {}

function Native.new(vise_like: any, log: any): Native
    local self: Impl = { vise = vise_like, log = log }
    return (setmetatable(self, Mt) :: any) :: Native
end

return Native
