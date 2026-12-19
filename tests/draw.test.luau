--!strict
local H = require("./harness")
local Draw = require("./_stage/garages_draw")

local function near(a: number, b: number, msg: string?)
    if math.abs(a - b) > 0.002 then
        error(string.format("%sexpected %.4f, got %.4f", if msg then msg .. ": " else "", b, a), 2)
    end
end


H.run({
    smooth_follows_slowly_and_snaps_on_a_jump = function()
        local prev = { 0, 0, 100, 0, 100, 200, 0, 200 }
        local new = { 4, 0, 104, 0, 104, 200, 4, 200 }
        local q = Draw.smooth(prev, new, 0.25, 40)
        near(q[1], 1)
        near(q[3], 101)
        near(q[2], 0)
        -- a jump past the snap distance is a new pose: take it whole
        local far = { 300, 0, 400, 0, 400, 200, 300, 200 }
        H.eq(Draw.smooth(prev, far, 0.25, 40), far)
        -- nothing to smooth from
        H.eq(Draw.smooth(nil, new, 0.25, 40), new)
    end,
    level_is_the_upright_box_inside_a_tilted_glass = function()
        -- glass leaning right: top edge drops to the right, left edge drifts left going down
        local q = { 100, 100, 300, 110, 290, 510, 90, 500 }
        local l = Draw.level(q)
        -- every row then shares one left edge and one right edge, and text (always upright) agrees
        H.eq(l, { 100, 110, 290, 110, 290, 500, 100, 500 })
        -- an upright glass is its own level box
        local up = { 100, 100, 300, 100, 300, 500, 100, 500 }
        H.eq(Draw.level(up), up)
    end,
    glass_local_has_four_corners = function()
        H.eq(#Draw.GLASS_LOCAL, 4)
        -- top-left, top-right, bottom-right, bottom-left: x across the glass, z up it
        H.truthy(Draw.GLASS_LOCAL[1][1] < 0 and Draw.GLASS_LOCAL[1][3] > 0)
        H.truthy(Draw.GLASS_LOCAL[3][1] > 0 and Draw.GLASS_LOCAL[3][3] < 0)
    end,
    quad_from_points_scales_to_pixels = function()
        local q = Draw.quad_from_points({ { 0.5, 0.2 }, { 0.7, 0.2 }, { 0.7, 0.8 }, { 0.5, 0.8 } }, 1000, 500)
        H.eq(q, { 500, 100, 700, 100, 700, 400, 500, 400 })
    end,
    quad_from_points_refuses_a_corner_far_off_the_screen = function()
        -- a corner behind the camera can come back as anything; a quad that tall would be filled band by band
        H.eq(Draw.quad_from_points({ { 0.5, 0.2 }, { 0.7, 0.2 }, { 0.7, 1e9 }, { 0.5, 0.8 } }, 1000, 500), nil)
        H.eq(Draw.quad_from_points({ { 0.5, 0.2 }, { 0.7, 0.2 }, { 0.7, math.huge }, { 0.5, 0.8 } }, 1000, 500), nil)
        H.eq(Draw.quad_from_points({ { 0.5, 0.2 }, { -3, 0.2 }, { 0.7, 0.8 }, { 0.5, 0.8 } }, 1000, 500), nil)
        H.eq(Draw.quad_from_points({ { 0 / 0, 0.2 }, { 0.7, 0.2 }, { 0.7, 0.8 }, { 0.5, 0.8 } }, 1000, 500), nil)
    end,
    quad_from_points_keeps_a_corner_just_off_the_edge = function()
        local q = Draw.quad_from_points({ { -0.1, 0.2 }, { 0.7, 0.2 }, { 0.7, 1.2 }, { 0.5, 0.8 } }, 1000, 500)
        H.eq(q ~= nil, true)
    end,
    quad_from_points_refuses_missing_corner = function()
        H.eq(Draw.quad_from_points({ { 0.5, 0.2 }, nil, { 0.7, 0.8 }, { 0.5, 0.8 } }, 1000, 500), nil)
        H.eq(Draw.quad_from_points({ { 0.5, 0.2 }, { 0.7, 0.2 }, { 0.7, 0.8 } }, 1000, 500), nil)
    end,
    aspect_key = function()
        H.eq(Draw.aspect_key(1920, 1080), "16:9")
        H.eq(Draw.aspect_key(3440, 1440), "21:9")
        H.eq(Draw.aspect_key(2560, 1440), "16:9")
        H.eq(Draw.aspect_key(5120, 1440), "32:9")
    end,
    quad_16_9_is_measured = function()
        local q = Draw.quad_for("16:9", 1920, 1080)
        near(q[1], 0.4117 * 1920)
        near(q[2], 0.1736 * 1080)
        near(q[7], 0.3578 * 1920)
        near(q[8], 0.7778 * 1080)
    end,
    quad_21_9_scaled_about_centre = function()
        local q = Draw.quad_for("21:9", 3440, 1440)
        local k = (16 / 9) / (3440 / 1440)
        near(q[1], (0.5 + (0.4117 - 0.5) * k) * 3440)
        near(q[3], (0.5 + (0.5969 - 0.5) * k) * 3440)
        near(q[2], 0.1736 * 1440)
        near(q[6], 0.8236 * 1440)
    end,
    quad_variants = function()
        local lucia = Draw.quad_for("21:9:lucia", 3440, 1440)
        local plain = Draw.quad_for("21:9", 3440, 1440)
        H.truthy(lucia[1] ~= plain[1], "lucia holds the phone elsewhere")
        local car = Draw.quad_for("16:9:car", 1920, 1080)
        near(car[1], 0.5781 * 1920)
        local lcar = Draw.quad_for("16:9:lucia:car", 1920, 1080)
        near(lcar[1], 0.5586 * 1920)
    end,
    metrics_fonts_fixed_by_window_height = function()
        -- the glass sways, so its on-screen size changes every frame; text sizes must not follow it
        local small = Draw.quad_for("16:9", 1920, 1080)
        local big = { 0, 0, 1024, 0, 1024, 2048, 0, 2048 }
        local a = Draw.metrics(small, 1080)
        local b = Draw.metrics(big, 1080)
        H.eq(a.row_font, b.row_font)
        H.eq(a.title_font, b.title_font)
        H.eq(a.detail_font, b.detail_font)
        H.eq(a.hint_font, b.hint_font)
        -- and they grow with the window
        H.truthy(Draw.metrics(small, 2160).row_font > a.row_font)
    end,
    metrics_scale = function()
        local q = Draw.quad_for("16:9", 1920, 1080)
        local m = Draw.metrics(q)
        -- the glass is about 356 px wide and 702 px tall at 1080p: the page's 512 x 1024 scales by the smaller
        H.truthy(m.scale > 0.6 and m.scale < 0.75, tostring(m.scale))
        H.eq(m.rows_visible, 10)
        H.truthy(m.row_font >= 16, tostring(m.row_font))
    end,
    page_window = function()
        local first, last, scroll = Draw.page(10, 1, 0, 6)
        H.eq({ first, last, scroll }, { 1, 6, 0 })
        first, last, scroll = Draw.page(10, 8, 0, 6)
        H.eq({ first, last, scroll }, { 3, 8, 2 })
        first, last, scroll = Draw.page(10, 2, 2, 6)
        H.eq({ first, last, scroll }, { 2, 7, 1 })
        first, last, scroll = Draw.page(3, 1, 0, 6)
        H.eq({ first, last, scroll }, { 1, 3, 0 })
    end,
    fit_truncates = function()
        local measure = function(s: string): number
            return (utf8.len(s) or #s) * 7
        end
        H.eq(Draw.fit("short", 100, measure), "short")
        H.eq(Draw.fit("a quite long garage name here", 100, measure), "a quite lon...")
    end,
    at_maps_page_to_quad = function()
        local q = { 100, 100, 300, 100, 300, 500, 100, 500 }
        local x, y = Draw.at(q, 0, 0)
        H.eq({ x, y }, { 100, 100 })
        x, y = Draw.at(q, 512, 1024)
        H.eq({ x, y }, { 300, 500 })
        x, y = Draw.at(q, 256, 512)
        H.eq({ x, y }, { 200, 300 })
    end,
})
