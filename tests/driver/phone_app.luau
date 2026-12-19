-- The slice of VISE's phone_app library the driver uses.
local PhoneApp = { _t = {} }
local function sel(row) return row.kind ~= "header" and row.kind ~= "info" end
local function first(rows) for i = 1, #rows do if sel(rows[i]) then return i end end return 1 end
function PhoneApp.register_home(opts) PhoneApp._t.on_open = opts.on_open; return 1, nil end
function PhoneApp.create_app(opts)
    local app = { id = opts.id, title = opts.title, subtitle = "", rows = opts.rows, selected = first(opts.rows), scroll = 0, visible = false, installed = true }
    function app:set_rows(rows)
        self.rows = rows
        if self.selected < 1 or self.selected > #rows or (#rows > 0 and not sel(rows[self.selected])) then self.selected = first(rows) end
        self.scroll = 0
    end
    function app:move_selection(d) end
    function app:activate_selected()
        local row = self.rows[self.selected]
        if row == nil or not sel(row) then return end
        if row.on_select ~= nil then row.on_select(row) end
    end
    function app:draw() end
    PhoneApp._t.app = app
    return app
end
return PhoneApp
