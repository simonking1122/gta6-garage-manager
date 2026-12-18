--!strict
-- Paced logger: VISE drops lines over 16 per tick per script, so lines queue here and
-- flush() sends at most `per_tick` of them. Call flush() once per tick, drain() on unload.

local Log = {}

export type Logger = {
    log: (self: Logger, fmt: string, ...any) -> (),
    flush: (self: Logger) -> (),
    pending: (self: Logger) -> number,
    drain: (self: Logger) -> (),
}

type Impl = {
    sink: (string) -> (),
    prefix: string,
    per_tick: number,
    queue: { string },
}

local Mt = {}
Mt.__index = Mt

function Mt.log(self: Impl, fmt: string, ...: any)
    self.queue[#self.queue + 1] = self.prefix .. string.format(fmt, ...)
end

local function send(self: Impl, n: number)
    local q = self.queue
    local count = math.min(n, #q)
    for i = 1, count do
        self.sink(q[i])
    end
    if count > 0 then
        table.move(q, count + 1, #q, 1)
        for i = #q, #q - count + 1, -1 do
            q[i] = nil
        end
    end
end

function Mt.flush(self: Impl)
    send(self, self.per_tick)
end

function Mt.pending(self: Impl): number
    return #self.queue
end

function Mt.drain(self: Impl)
    send(self, #self.queue)
end

function Log.new(sink: (string) -> (), prefix: string?, per_tick: number?): Logger
    local self: Impl = {
        sink = sink,
        prefix = prefix or "garages: ",
        per_tick = per_tick or 12,
        queue = {},
    }
    return (setmetatable(self, Mt) :: any) :: Logger
end

return Log
