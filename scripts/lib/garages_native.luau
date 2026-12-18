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

local Native = {}

function Native.new(vise_like: any, log: any): Native
    local self: Impl = { vise = vise_like, log = log }
    return (setmetatable(self, Mt) :: any) :: Native
end

return Native
