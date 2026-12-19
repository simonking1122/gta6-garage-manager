--!strict
-- Draws the app inside the phone's glass: a slanted four-sided shape on the window (the handset is
-- held tilted). The corners were measured at 16:9 (hotcofvie, 2026-12-15); other window shapes
-- scale the x places about the window's middle by the shapes' ratio, since the camera's upright
-- angle of view is the same at every shape. Layout is in a 512 x 1024 page mapped onto the quad.
-- Pure helpers (aspect_key, quad_for, metrics, page, fit, at) are tested offline; render needs vise.ui.

local Draw = {}

export type Quad = { number } -- x1,y1 (left top), x2,y2 (right top), x3,y3 (right bottom), x4,y4 (left bottom), pixels

local BASE: { [string]: { number } } = {
    ["16:9"] = { 0.4117, 0.1736, 0.5969, 0.1889, 0.5453, 0.8236, 0.3578, 0.7778 },
    ["16:9:car"] = { 0.5781, 0.2181, 0.7820, 0.2069, 0.7906, 0.8597, 0.5773, 0.8624 }, -- bottom left from Simon's 21:9 screenshot 2026-12-18
    ["16:9:lucia"] = { 0.4945, 0.1125, 0.7047, 0.1278, 0.6531, 0.8236, 0.4359, 0.7736 },
    ["16:9:lucia:car"] = { 0.5586, 0.2278, 0.7680, 0.2083, 0.7812, 0.8750, 0.5633, 0.8667 },
}

Draw.PAGE_W = 512
Draw.PAGE_H = 1024
Draw.ROW_H = 72
Draw.ROW_TOP = 150
Draw.ROW_LEFT = 32
Draw.ROW_W = 448
Draw.FOOT = 60

-- The glass corners in the handset prop's own metres (x across the glass, y out of it, z up it):
-- top-left, top-right, bottom-right, bottom-left. Calibrated by eye in game on 2026-12-18 (the
-- driver's numpad calibration), first solved from a screenshot against the probe's axis markers.
Draw.GLASS_LOCAL = {
    { -0.038, 0, 0.081 },
    { 0.041, 0, 0.081 },
    { 0.041, 0, -0.060 },
    { -0.039, 0, -0.060 },
}

-- Four projected corners (normalised screen x, y, in GLASS_LOCAL order) to a pixel quad; nil when
-- any corner is missing.
-- how far outside the screen (in screens) a glass corner may sit before the quad is refused
Draw.OFFSCREEN_LIMIT = 2

function Draw.quad_from_points(points: { { number }? }, vw: number, vh: number): Quad?
    local q = {}
    for i = 1, 4 do
        local p = points[i]
        if p == nil or #p < 2 then
            return nil
        end
        -- a corner behind the camera or off the map can come back as anything; the glass is filled
        -- band by band, so a quad that reaches far off the screen is refused (NaN fails both tests)
        if not (math.abs(p[1]) <= Draw.OFFSCREEN_LIMIT and math.abs(p[2]) <= Draw.OFFSCREEN_LIMIT) then
            return nil
        end
        q[2 * i - 1] = p[1] * vw
        q[2 * i] = p[2] * vh
    end
    return q
end

-- The quad eased toward the new one: the projection jitters by fractions of a pixel from frame to
-- frame, and bands redrawn at every jitter shimmer. A jump past `snap` pixels is a new pose and is
-- taken whole.
function Draw.smooth(prev: Quad?, new: Quad, k: number, snap: number): Quad
    if prev == nil then
        return new
    end
    local out = {}
    for i = 1, 8 do
        if math.abs(new[i] - prev[i]) > snap then
            return new
        end
        out[i] = prev[i] + (new[i] - prev[i]) * k
    end
    return out
end

-- The upright box inside the glass. Text can only draw upright, so the page is laid out in this
-- box: every row shares one left and one right edge, and the words sit square in their rows.
-- The glass itself is still filled to its tilted corners.
function Draw.level(q: Quad): Quad
    local left = math.max(q[1], q[7])
    local right = math.min(q[3], q[5])
    local top = math.max(q[2], q[4])
    local bottom = math.min(q[6], q[8])
    return { left, top, right, top, right, bottom, left, bottom }
end

function Draw.aspect_key(vw: number, vh: number): string
    if vh <= 0 then
        return "16:9"
    end
    local r = vw / vh
    for _, a in ipairs({ { "16:9", 16 / 9 }, { "16:10", 1.6 }, { "21:9", 64 / 27 }, { "4:3", 4 / 3 }, { "32:9", 32 / 9 } }) do
        if math.abs(r - a[2] :: number) < 0.03 then
            return a[1] :: string
        end
    end
    return string.format("%.3f", r)
end

-- key: "<aspect>[:lucia][:car]"; returns the glass corners in pixels.
function Draw.quad_for(key: string, vw: number, vh: number): Quad
    local shape, rest = string.match(key, "^(%d+:%d+)(.*)$")
    if shape == nil then
        shape, rest = string.match(key, "^([%d.]+)(.*)$") -- an unnamed shape such as "1.850"
    end
    local base = BASE[key] or BASE["16:9" .. (rest or "")] or BASE["16:9"]
    local k = 1
    if shape ~= "16:9" then
        k = (16 / 9) / (vw / vh)
    end
    local q = {}
    for i = 1, 8, 2 do
        q[i] = (0.5 + (base[i] - 0.5) * k) * vw
        q[i + 1] = base[i + 1] * vh
    end
    return q
end

-- A place on the 512 x 1024 page to the window.
function Draw.at(q: Quad, px: number, py: number): (number, number)
    local u, v = px / Draw.PAGE_W, py / Draw.PAGE_H
    local lx, ly = q[1] + (q[7] - q[1]) * v, q[2] + (q[8] - q[2]) * v
    local rx, ry = q[3] + (q[5] - q[3]) * v, q[4] + (q[6] - q[4]) * v
    return lx + (rx - lx) * u, ly + (ry - ly) * u
end

export type Metrics = { scale: number, rows_visible: number, row_font: number, title_font: number, detail_font: number, hint_font: number }

-- Text sizes come from the window height, not from the glass's on-screen size: the glass sways,
-- and a size per frame would load a font per frame until the overlay's font slots ran out
-- (2026-12-18: that starved hotcofvie's fonts too). The glass is about 0.66 of the window tall.
function Draw.metrics(q: Quad, vh: number?): Metrics
    local top = math.sqrt((q[3] - q[1]) ^ 2 + (q[4] - q[2]) ^ 2)
    local bottom = math.sqrt((q[5] - q[7]) ^ 2 + (q[6] - q[8]) ^ 2)
    local left = math.sqrt((q[7] - q[1]) ^ 2 + (q[8] - q[2]) ^ 2)
    local right = math.sqrt((q[5] - q[3]) ^ 2 + (q[6] - q[4]) ^ 2)
    local s = math.min((top + bottom) / 2 / Draw.PAGE_W, (left + right) / 2 / Draw.PAGE_H)
    local fs = if vh then (vh * 0.66) / Draw.PAGE_H else s
    local rows = math.floor((Draw.PAGE_H - Draw.ROW_TOP - Draw.FOOT) / (Draw.ROW_H + 8))
    return {
        scale = s,
        rows_visible = rows,
        row_font = math.max(12, math.floor(27 * fs + 0.5)),
        title_font = math.max(14, math.floor(40 * fs + 0.5)),
        detail_font = math.max(10, math.floor(22 * fs + 0.5)),
        hint_font = math.max(10, math.floor(20 * fs + 0.5)),
    }
end

-- The visible window of rows: first, last and the scroll that keeps `selected` in view.
function Draw.page(count: number, selected: number, scroll: number, visible: number): (number, number, number)
    if selected < 1 then
        selected = 1
    end
    if selected > scroll + visible then
        scroll = selected - visible
    elseif selected <= scroll then
        scroll = selected - 1
    end
    if scroll < 0 then
        scroll = 0
    end
    local first = scroll + 1
    local last = math.min(count, scroll + visible)
    return first, last, scroll
end

function Draw.fit(text: string, width: number, measure: (string) -> number): string
    if measure(text) <= width then
        return text
    end
    local out = text
    -- ASCII only: the overlay's font atlas has no glyph for an ellipsis
    while #out > 1 and measure(out .. "...") > width do
        out = string.sub(out, 1, #out - 1)
    end
    return out .. "..."
end

-- Fills the quad with level bands (the overlay draws axis-aligned rects only).
local function fill_quad(ui: any, q: Quad, r: number, g: number, b: number, a: number, band: number)
    local ymin = math.min(q[2], q[4], q[6], q[8])
    local ymax = math.max(q[2], q[4], q[6], q[8])
    local y = ymin
    while y < ymax do
        local h = math.min(band, ymax - y)
        local yc = y + h / 2
        local xl: number? = nil
        local xr: number? = nil
        for e = 0, 3 do
            local x1, y1 = q[e * 2 + 1], q[e * 2 + 2]
            local n = ((e + 1) % 4) * 2
            local x2, y2 = q[n + 1], q[n + 2]
            if (y1 <= yc and y2 > yc) or (y2 <= yc and y1 > yc) then
                local x = x1 + (x2 - x1) * (yc - y1) / (y2 - y1)
                if xl == nil or x < xl then
                    xl = x
                end
                if xr == nil or x > xr then
                    xr = x
                end
            end
        end
        if xl ~= nil and xr ~= nil and xr > xl then
            ui.draw_rect(xl, y, xr - xl, h + 0.5, r, g, b, a, 0)
        end
        y += band
    end
end

export type RenderOpts = {
    quad: Quad,
    title: string,
    subtitle: string?,
    rows: { any },
    selected: number,
    scroll: number,
    hint: string,
    font: (px: number, bold: boolean) -> number?, -- a loaded font handle at that size, or nil
}

local BG = { 0.09, 0.10, 0.14 }
local ROW = { 0.16, 0.18, 0.24 }
local SEL = { 0.96, 0.96, 0.96 } -- the chosen row: light, dark ink on it (an orange drew as pure red on the overlay)
local ACCENT = { 0.98, 0.72, 0.30 }
local TEXT = { 0.97, 0.96, 0.95 }
local MUTED = { 0.70, 0.70, 0.74 }
local INK = { 0.08, 0.07, 0.09 }

local function text(ui: any, x: number, y: number, s: string, c: { number }, f: number?)
    ui.draw_text(x, y, s, c[1], c[2], c[3], 1, f)
end

local function measure_with(ui: any, f: number?): (string) -> number
    return function(s: string): number
        local w = ui.measure_text(s, f)
        if w == nil or w <= 0 then
            return #s * 7
        end
        return w
    end
end

-- Draws one frame. Returns the scroll it used so the caller keeps it.
function Draw.render(ui: any, o: RenderOpts): number
    local q = o.quad
    local vw, vh = ui.viewport_size()
    local m = Draw.metrics(q, vh)
    local s = m.scale
    -- thin bands, then a line along each edge to cover the bands' steps
    fill_quad(ui, q, BG[1], BG[2], BG[3], 1, math.max(1, vh / 720))
    for e = 0, 3 do
        local n = ((e + 1) % 4) * 2
        ui.draw_line(q[e * 2 + 1], q[e * 2 + 2], q[n + 1], q[n + 2], BG[1], BG[2], BG[3], 1, math.max(2, vh / 480))
    end
    -- everything on the page is laid out upright from here on
    q = Draw.level(q)
    m = Draw.metrics(q, vh)
    s = m.scale

    local title_f = o.font(m.title_font, true)
    local row_f = o.font(m.row_font, false)
    local row_bold_f = o.font(m.row_font, true)
    local detail_f = o.font(m.detail_font, false)
    local hint_f = o.font(m.hint_font, false)

    local tx, ty = Draw.at(q, Draw.ROW_LEFT + 8, 48)
    text(ui, tx, ty, Draw.fit(o.title, Draw.ROW_W * s, measure_with(ui, title_f)), TEXT, title_f)
    if o.subtitle ~= nil and o.subtitle ~= "" then
        local sx, sy = Draw.at(q, Draw.ROW_LEFT + 8, 48 + 46)
        text(ui, sx, sy, o.subtitle, MUTED, detail_f)
    end
    local ax, ay = Draw.at(q, Draw.ROW_LEFT, Draw.ROW_TOP - 14)
    local bx, by = Draw.at(q, Draw.ROW_LEFT + Draw.ROW_W, Draw.ROW_TOP - 14)
    ui.draw_line(ax, ay, bx, by, ACCENT[1], ACCENT[2], ACCENT[3], 1, math.max(1.5, 3 * s))

    local first, last, scroll = Draw.page(#o.rows, o.selected, o.scroll, m.rows_visible)
    local step = Draw.ROW_H + 8
    for i = first, last do
        local row = o.rows[i]
        local py = Draw.ROW_TOP + (i - first) * step
        local chosen = i == o.selected and row.kind ~= "info" and row.kind ~= "header"
        if row.kind ~= "header" then
            -- level, like the text (which can only draw level): the row and its words agree
            local x1, y1 = Draw.at(q, Draw.ROW_LEFT, py)
            local x2, _ = Draw.at(q, Draw.ROW_LEFT + Draw.ROW_W, py)
            local c = if chosen then SEL else ROW
            local alpha = if row.kind == "info" then 0.6 else 1
            ui.draw_rect(x1, y1, x2 - x1, Draw.ROW_H * s, c[1], c[2], c[3], alpha, 6 * s)
        end
        local label_c = if chosen then INK else (if row.kind == "header" then ACCENT else TEXT)
        local f = if chosen then row_bold_f else row_f
        local lx, ly = Draw.at(q, Draw.ROW_LEFT + 14, py + 8)
        local label_w = (Draw.ROW_W - 28) * s
        local detail: string? = row.detail
        if detail ~= nil and detail ~= "" then
            local dx, dy = Draw.at(q, Draw.ROW_LEFT + 14, py + 40)
            text(ui, dx, dy, Draw.fit(detail, label_w, measure_with(ui, detail_f)), if chosen then INK else MUTED, detail_f)
        end
        text(ui, lx, ly, Draw.fit(row.label, label_w, measure_with(ui, f)), label_c, f)
    end
    if #o.rows > m.rows_visible then
        local sx, sy = Draw.at(q, Draw.ROW_LEFT + Draw.ROW_W - 90, Draw.ROW_TOP - 44)
        text(ui, sx, sy, string.format("%d-%d of %d", first, last, #o.rows), MUTED, detail_f)
    end
    local hx, hy = Draw.at(q, Draw.ROW_LEFT + 8, Draw.PAGE_H - Draw.FOOT + 10)
    text(ui, hx, hy, o.hint, MUTED, hint_f)
    return scroll
end

return Draw
