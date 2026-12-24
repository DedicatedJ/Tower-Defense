-- Shared look for the fantasy UI: fonts, palette and drawing helpers.
-- Matches the "Tower Defense screen redesign" design canvas.
--
-- Fonts (fonts/, SIL Open Font License, see fonts/licenses/):
--   display  Cinzel Decorative Black   big titles ("Tower Defense", "Victory")
--   caps     Cinzel Bold               labels, buttons, numbers
--   capsSemi Cinzel SemiBold
--   body     EB Garamond Regular       body text
--   medium   EB Garamond Medium
--   italic   EB Garamond Italic        flavor lines
--
-- Every shape helper takes screen pixels and leaves the color white and the
-- line width at 1 when it returns.

local utf8 = require("utf8")

local Theme = {}

------------------------------------------------------------------------
-- Palette
------------------------------------------------------------------------

-- "#RRGGBB" (or "#RRGGBBAA") to {r, g, b, a}; alpha overrides the hex alpha.
function Theme.hex(hex, alpha)
    hex = hex:gsub("#", "")
    local r = tonumber(hex:sub(1, 2), 16) / 255
    local g = tonumber(hex:sub(3, 4), 16) / 255
    local b = tonumber(hex:sub(5, 6), 16) / 255
    local a = #hex >= 8 and tonumber(hex:sub(7, 8), 16) / 255 or 1
    return { r, g, b, alpha or a }
end

local hex = Theme.hex

Theme.colors = {
    gold        = hex("#D4AA4E"),
    goldLight   = hex("#F0D27A"),
    goldPale    = hex("#F6DD94"),
    goldDeep    = hex("#8A6420"),
    goldEdge    = hex("#7A5718"),
    text        = hex("#F3E6C8"), -- text on dark
    textBright  = hex("#F8EBC6"),
    textMuted   = hex("#CDBB9C"),
    ink         = hex("#2A1E12"), -- text on parchment
    inkMuted    = hex("#6A4F33"),
    inkButton   = hex("#2A1A08"),
    wax         = hex("#F6DDB4"),
    danger      = hex("#FF9E8E"),
    success     = hex("#8EE07A"),
    glass       = { 40 / 255, 30 / 255, 22 / 255, 0.80 },
    frame       = hex("#1E150E"),
}

-- Gradient stops used by more than one screen
Theme.stops = {
    gilt      = { hex("#F6E09A"), hex("#D9B158"), hex("#B08532") },
    giltHover = { hex("#FBEAB0"), hex("#E2BD66"), hex("#BC913A") },
    parchment = { hex("#F6ECD2"), hex("#E9D7AE"), hex("#D5BD88") },
    stone     = { hex("#FFF8E6"), hex("#E9DCBC"), hex("#C9B48A") },
    wax       = { hex("#C9483A"), hex("#8A2219"), hex("#6A1610") },
    coin      = { hex("#FCEBB0"), hex("#E0B95E"), hex("#C99A3A") },
    goldKnob  = { hex("#FFF1BF"), hex("#D4AA4E"), hex("#7A5618") },
    wood      = { hex("#A0703F"), hex("#5E3C1F"), hex("#2E1C0E") },
}

-- Faction accent colors (readable on dark backgrounds)
Theme.factionColors = {
    radiant  = hex("#F4D98A"),
    shadow   = hex("#C2B4FF"),
    twilight = hex("#F4B0EC"),
}

function Theme.setColor(c, alphaMul)
    love.graphics.setColor(c[1], c[2], c[3], (c[4] or 1) * (alphaMul or 1))
end

------------------------------------------------------------------------
-- Fonts
------------------------------------------------------------------------

local FONT_FILES = {
    display  = "fonts/CinzelDecorative-Black.ttf",
    caps     = "fonts/Cinzel-Bold.ttf",
    capsSemi = "fonts/Cinzel-SemiBold.ttf",
    body     = "fonts/EBGaramond-Regular.ttf",
    medium   = "fonts/EBGaramond-Medium.ttf",
    italic   = "fonts/EBGaramond-Italic.ttf",
}

local fontCache = {}

-- Theme.font(kind, size): cached Font; falls back to LÖVE's default font
-- if the file is missing so a bad install still renders.
-- Fonts are rasterized at Theme.fontScale (set by pushDesign) so text stays
-- sharp when screens are scaled up. Metrics stay in design units.
Theme.fontScale = 1

function Theme.setFontScale(s)
    s = math.max(1, math.min(3, s or 1))
    Theme.fontScale = math.ceil(s * 4) / 4
end

-- Text size setting: how much reading text grows. Only the EB Garamond
-- kinds (body, italic, medium) grow; Cinzel caps are short labels sized to
-- their pills and buttons and stay put. Text at 16 px and below grows by
-- the full amount, 30 px and up not at all, in between on a slope.
local READING = { body = true, italic = true, medium = true }
Theme.TEXT_SCALES = { standard = 1, large = 1.15, largest = 1.3 }

function Theme.textScale()
    local Prefs = package.loaded['systems.prefs']
    local v = Prefs and Prefs.get("textSize")
    return Theme.TEXT_SCALES[v] or 1
end

-- Size Theme.font will use for a design size under the text size setting.
function Theme.textSize(size)
    local k = Theme.textScale()
    if k == 1 then return size end
    local t = math.max(0, math.min(1, (30 - size) / 14))
    return math.floor(size * (1 + (k - 1) * t) + 0.5)
end

-- Line pitch for reading text set by hand: `base` is the pitch at the
-- Standard setting for a font of nominal `size`; it grows with the font.
function Theme.pitch(base, size)
    return math.floor(base * Theme.textSize(size) / size + 0.5)
end

-- Print wrapped lines of reading text. opts: size (nominal font size, for
-- the pitch), pitch (pitch at Standard), align, maxLines, room (height the
-- block may use), width (for the ellipsis when lines are cut). Under a
-- larger text size the pitch tightens toward the font height before any
-- line is dropped; a cut block ends in "...". Returns the height used.
function Theme.printLines(lines, x, y, font, opts)
    opts = opts or {}
    local fh = font:getHeight()
    local pitch = opts.pitch and opts.size and Theme.pitch(opts.pitch, opts.size) or opts.pitch or fh
    local n = math.min(#lines, opts.maxLines or #lines)
    local room = opts.room
    if room and n > 1 and (n - 1) * pitch + fh > room then
        pitch = math.max(math.floor(fh * 0.82), math.floor((room - fh) / (n - 1)))
        while n > 1 and (n - 1) * pitch + fh > room do n = n - 1 end
    end
    for i = 1, n do
        local line = lines[i]
        if i == n and n < #lines and opts.width then
            line = Theme.ellipsize(line .. " " .. lines[i + 1], font, opts.width)
        end
        Theme.print(line, x, y + (i - 1) * pitch, font, opts.align)
    end
    return n > 0 and ((n - 1) * pitch + fh) or 0
end

-- opts.fixed: ignore the text size setting (text inside fixed-size marks).
function Theme.font(kind, size, opts)
    if READING[kind] and not (opts and opts.fixed) then size = Theme.textSize(size) end
    local dpi = Theme.fontScale or 1
    local key = kind .. ":" .. size .. "@" .. dpi
    if not fontCache[key] then
        local file = FONT_FILES[kind]
        local ok, font = false, nil
        if file and love.filesystem.getInfo(file) then
            ok, font = pcall(love.graphics.newFont, file, size, "normal", dpi)
        end
        if not ok or not font then
            print("Theme: font '" .. tostring(kind) .. "' missing, using default")
            font = love.graphics.newFont(size, "normal", dpi)
        end
        fontCache[key] = font
    end
    return fontCache[key]
end

------------------------------------------------------------------------
-- Text
------------------------------------------------------------------------

-- Width of text drawn with extra space between letters (Cinzel caps).
function Theme.trackedWidth(text, font, tracking)
    local w, n = 0, 0
    for _, code in utf8.codes(text) do
        w = w + font:getWidth(utf8.char(code)) + tracking
        n = n + 1
    end
    return n > 0 and (w - tracking) or 0
end

-- Letter-spaced text. align: "left" (x is the left edge), "center" (x is the
-- middle) or "right" (x is the right edge). Returns the drawn width.
function Theme.printTracked(text, x, y, font, tracking, align)
    local width = Theme.trackedWidth(text, font, tracking)
    if align == "center" then
        x = x - width / 2
    elseif align == "right" then
        x = x - width
    end
    love.graphics.setFont(font)
    local cx = x
    for _, code in utf8.codes(text) do
        local ch = utf8.char(code)
        love.graphics.print(ch, math.floor(cx + 0.5), math.floor(y + 0.5))
        cx = cx + font:getWidth(ch) + tracking
    end
    return width
end

-- Plain text, optionally centered/right-aligned on x like printTracked.
function Theme.print(text, x, y, font, align)
    love.graphics.setFont(font)
    local w = font:getWidth(text)
    if align == "center" then
        x = x - w / 2
    elseif align == "right" then
        x = x - w
    end
    love.graphics.print(text, math.floor(x + 0.5), math.floor(y + 0.5))
    return w
end

-- Text with a soft dark drop shadow, for titles over pictures.
function Theme.printShadowed(text, x, y, font, color, align, tracking)
    local draw = tracking and function(px, py) Theme.printTracked(text, px, py, font, tracking, align) end
        or function(px, py) Theme.print(text, px, py, font, align) end
    love.graphics.setColor(0, 0, 0, 0.55)
    draw(x, y + 2)
    Theme.setColor(color)
    draw(x, y)
end

-- Word wrap to a width; returns a list of lines.
function Theme.wrap(text, font, width)
    local _, lines = font:getWrap(text, width)
    return lines
end

------------------------------------------------------------------------
-- Gradient fills (one shader: rounded-rect mask with antialiased edges)
------------------------------------------------------------------------

local SHADER_SRC = [[
extern vec2 size;
extern float radius;
extern vec4 c0;
extern vec4 c1;
extern vec4 c2;
extern float mode;      // 0 vertical, 1 radial, 2 horizontal (center out)
extern vec2 center;     // radial center, 0..1
extern vec4 edgeColor;  // aged edge tint
extern float edgeSize;  // px, 0 = none

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc)
{
    vec2 p = uv * size;
    vec2 h = size * 0.5;
    vec2 q = abs(p - h) - (h - vec2(radius));
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float a = clamp(0.5 - d, 0.0, 1.0);

    float t;
    if (mode < 0.5) {
        t = uv.y;
    } else if (mode < 1.5) {
        vec2 v = (uv - center) * vec2(1.0, size.y / max(size.x, 1.0));
        t = clamp(length(v) * 1.7, 0.0, 1.0);
    } else {
        t = clamp(abs(uv.x - 0.5) * 2.0, 0.0, 1.0);
    }
    vec4 col = t < 0.5 ? mix(c0, c1, t * 2.0) : mix(c1, c2, (t - 0.5) * 2.0);

    if (edgeSize > 0.0) {
        float e = 1.0 - smoothstep(0.0, edgeSize, -d);
        col.rgb = mix(col.rgb, edgeColor.rgb, e * edgeColor.a);
    }
    return vec4(col.rgb, col.a * a) * color;
}
]]

local shader, pixel

local function ensureShader()
    if shader then return true end
    local ok, result = pcall(love.graphics.newShader, SHADER_SRC)
    if ok then
        shader = result
    else
        print("Theme: gradient shader failed, using flat fills: " .. tostring(result))
        shader = false
    end
    local data = love.image.newImageData(1, 1)
    data:setPixel(0, 0, 1, 1, 1, 1)
    pixel = love.graphics.newImage(data)
    return shader ~= false
end

local function send(name, ...)
    if shader:hasUniform(name) then shader:send(name, ...) end
end

local MODES = { vertical = 0, radial = 1, horizontal = 2 }

-- Fill a rounded rectangle with a 2- or 3-stop gradient.
-- opts: mode ("vertical" | "radial" | "horizontal"), center {x, y} (0..1),
--       alpha, edgeColor {r,g,b,a}, edgeSize (px).
function Theme.fill(x, y, w, h, r, stops, opts)
    opts = opts or {}
    local c0, c2 = stops[1], stops[#stops]
    local c1 = stops[3] and stops[2] or {
        (c0[1] + c2[1]) / 2, (c0[2] + c2[2]) / 2, (c0[3] + c2[3]) / 2, ((c0[4] or 1) + (c2[4] or 1)) / 2 }
    r = math.min(r or 0, w / 2, h / 2)

    if not ensureShader() then
        Theme.setColor(c1, opts.alpha)
        love.graphics.rectangle("fill", x, y, w, h, r, r, 32)
        love.graphics.setColor(1, 1, 1, 1)
        return
    end

    local function rgba(c) return { c[1], c[2], c[3], c[4] or 1 } end
    send("size", { w, h })
    send("radius", r)
    send("c0", rgba(c0))
    send("c1", rgba(c1))
    send("c2", rgba(c2))
    send("mode", MODES[opts.mode or "vertical"] or 0)
    send("center", opts.center or { 0.5, 0.42 })
    send("edgeColor", opts.edgeColor and rgba(opts.edgeColor) or { 0, 0, 0, 0 })
    send("edgeSize", opts.edgeSize or 0)

    love.graphics.setShader(shader)
    love.graphics.setColor(1, 1, 1, opts.alpha or 1)
    love.graphics.draw(pixel, x, y, 0, w, h)
    love.graphics.setShader()
    love.graphics.setColor(1, 1, 1, 1)
end

-- Solid rounded rect (no gradient) with an antialiased edge.
function Theme.solid(x, y, w, h, r, color, alpha)
    local c = { color[1], color[2], color[3], (color[4] or 1) * (alpha or 1) }
    Theme.fill(x, y, w, h, r, { c, c })
end

-- Filled circle with a gradient; radial stops get a top-left highlight.
function Theme.circle(cx, cy, radius, stops, opts)
    opts = opts or {}
    Theme.fill(cx - radius, cy - radius, radius * 2, radius * 2, radius, stops, {
        mode = opts.mode or "radial",
        center = opts.center or { 0.38, 0.32 },
        alpha = opts.alpha,
    })
end

-- Rounded outline. inset > 0 draws inside the rect.
function Theme.outline(x, y, w, h, r, color, width, inset)
    inset = inset or 0
    width = width or 1
    Theme.setColor(color)
    love.graphics.setLineWidth(width)
    local o = inset + width / 2
    local rr = math.max(0, (r or 0) - o)
    love.graphics.rectangle("line", x + o, y + o, w - o * 2, h - o * 2, rr, rr, 32)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Soft drop shadow under a rounded rect.
function Theme.shadow(x, y, w, h, r, opts)
    opts = opts or {}
    local spread = opts.spread or 14
    local alpha = opts.alpha or 0.35
    local dy = opts.offsetY or 8
    local steps = 6
    for i = steps, 1, -1 do
        local grow = spread * i / steps
        love.graphics.setColor(0, 0, 0, alpha / steps)
        local rr = (r or 0) + grow
        love.graphics.rectangle("fill", x - grow, y - grow + dy, w + grow * 2, h + grow * 2, rr, rr, 32)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Panels
------------------------------------------------------------------------

-- Translucent warm-dark panel with a thin gold edge (HUD, cards).
function Theme.glass(x, y, w, h, r, opts)
    opts = opts or {}
    if opts.shadow ~= false then
        Theme.shadow(x, y, w, h, r, { alpha = 0.3, spread = 12, offsetY = 6 })
    end
    Theme.solid(x, y, w, h, r, opts.fill or Theme.colors.glass)
    Theme.outline(x, y, w, h, r, opts.line or { 0.94, 0.82, 0.48, 0.38 }, 1)
end

-- Parchment card: radial paper, aged edges, thin outer line, inset hairline.
-- opts: shadow (false to skip), hairline (false to skip), hairlineInset
-- (px, default 5), hairlineColor.
function Theme.parchment(x, y, w, h, r, opts)
    opts = opts or {}
    if opts.shadow ~= false then
        Theme.shadow(x, y, w, h, r, { alpha = 0.45, spread = 16, offsetY = 10 })
    end
    Theme.fill(x, y, w, h, r, Theme.stops.parchment, {
        mode = "radial", center = { 0.45, 0.4 },
        edgeColor = { 0.47, 0.31, 0.12, 0.28 }, edgeSize = 16,
    })
    Theme.outline(x, y, w, h, r, { 0.48, 0.34, 0.09, 0.45 }, 1)
    if opts.hairline ~= false then
        Theme.outline(x, y, w, h, r, opts.hairlineColor or { 0.54, 0.42, 0.2, 0.55 }, 1, opts.hairlineInset or 5)
    end
end

------------------------------------------------------------------------
-- Buttons. rect = {x, y, width, height}; all are pill shaped.
------------------------------------------------------------------------

-- Gold primary button. opts: hover, size (font px), sub (second line),
-- disabled.
function Theme.giltButton(rect, label, opts)
    opts = opts or {}
    local x, y, w, h = rect.x, rect.y, rect.width, rect.height
    local r = h / 2
    local alpha = opts.disabled and 0.5 or 1

    Theme.shadow(x, y, w, h, r, { alpha = 0.4 * alpha, spread = 10, offsetY = 6 })
    -- soft outer ring
    Theme.outline(x - 4, y - 4, w + 8, h + 8, r + 4, { 0.94, 0.82, 0.48, 0.16 * alpha }, 4)
    Theme.fill(x, y, w, h, r, opts.hover and Theme.stops.giltHover or Theme.stops.gilt, { alpha = alpha })
    Theme.outline(x, y, w, h, r, { Theme.colors.goldEdge[1], Theme.colors.goldEdge[2], Theme.colors.goldEdge[3], alpha }, 1)
    -- top highlight
    love.graphics.setColor(1, 1, 1, 0.5 * alpha)
    love.graphics.setLineWidth(1)
    love.graphics.line(x + r, y + 1.5, x + w - r, y + 1.5)

    local size = opts.size or 15
    local font = Theme.font("caps", size)
    Theme.setColor(Theme.colors.inkButton, alpha)
    if opts.sub then
        local subFont = Theme.font("italic", math.floor(size * 0.85))
        local total = font:getHeight() + subFont:getHeight() - 4
        local ty = y + (h - total) / 2
        Theme.printTracked(label:upper(), x + w / 2, ty, font, size * 0.12, "center")
        love.graphics.setColor(0.29, 0.2, 0.06, alpha)
        Theme.print(Theme.ellipsize(opts.sub, subFont, w - 24), x + w / 2, ty + font:getHeight() - 4, subFont, "center")
    else
        Theme.printTracked(label:upper(), x + w / 2, y + (h - font:getHeight()) / 2, font, size * 0.12, "center")
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Secondary button. opts.onLight = true for use on parchment.
function Theme.ghostButton(rect, label, opts)
    opts = opts or {}
    local x, y, w, h = rect.x, rect.y, rect.width, rect.height
    local r = h / 2
    local alpha = opts.disabled and 0.55 or 1
    local size = opts.size or 15
    local font = Theme.font(opts.semi and "capsSemi" or "caps", size)

    if opts.onLight then
        if opts.hover then Theme.solid(x, y, w, h, r, { 0.54, 0.42, 0.2, 0.14 }) end
        Theme.outline(x, y, w, h, r, { 0.42, 0.31, 0.2, 0.6 * alpha }, 1.5)
        Theme.setColor(Theme.colors.ink, alpha)
    else
        Theme.solid(x, y, w, h, r, opts.hover and { 0.94, 0.82, 0.48, 0.14 } or (opts.fill or { 0.1, 0.05, 0.05, 0.55 }))
        Theme.outline(x, y, w, h, r, { 0.94, 0.82, 0.48, (opts.hover and 0.8 or 0.55) * alpha }, 1)
        Theme.setColor(opts.hover and { 1, 0.95, 0.84 } or (opts.textColor or Theme.colors.text), alpha)
    end
    Theme.printTracked(label:upper(), x + w / 2, y + (h - font:getHeight()) / 2, font, size * 0.1, "center")
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Ornaments and icons
------------------------------------------------------------------------

function Theme.diamond(cx, cy, r, color, mode)
    Theme.setColor(color or Theme.colors.gold)
    love.graphics.polygon(mode or "fill", cx, cy - r, cx + r, cy, cx, cy + r, cx - r, cy)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Gold line with a diamond in the middle: a gold rule, a dot, a diamond, a dot, a gold rule.
function Theme.divider(cx, cy, halfWidth, color)
    color = color or Theme.colors.gold
    Theme.setColor(color)
    love.graphics.setLineWidth(1)
    love.graphics.line(cx - halfWidth, cy, cx - 15, cy)
    love.graphics.line(cx + 15, cy, cx + halfWidth, cy)
    love.graphics.circle("fill", cx - 12, cy, 1.6, 12)
    love.graphics.circle("fill", cx + 12, cy, 1.6, 12)
    Theme.diamond(cx, cy, 6, color)
end

-- Red wax seal with a short label (roman numeral, "+3").
function Theme.seal(cx, cy, radius, label, font)
    love.graphics.setColor(0.54, 0.13, 0.1, 0.28)
    love.graphics.setLineWidth(4)
    love.graphics.circle("line", cx, cy, radius + 2, 48)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(0, 0, 0, 0.35)
    love.graphics.circle("fill", cx, cy + 3, radius, 48)
    Theme.circle(cx, cy, radius, Theme.stops.wax)
    if label and font then
        Theme.setColor(Theme.colors.wax)
        Theme.print(label, cx, cy - font:getHeight() / 2, font, "center")
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Light stone medallion with a gold rim (map towers, tower icons).
-- opts: ring (color), glow (bool), alpha
function Theme.orb(cx, cy, radius, opts)
    opts = opts or {}
    local a = opts.alpha or 1
    love.graphics.setColor(0.12, 0.08, 0.04, 0.35 * a)
    love.graphics.circle("fill", cx, cy + 3, radius + 1, 48)
    Theme.circle(cx, cy, radius, Theme.stops.stone, { alpha = a })
    local ring = opts.ring or Theme.colors.gold
    if opts.glow then
        love.graphics.setColor(ring[1], ring[2], ring[3], 0.35 * a)
        love.graphics.setLineWidth(4)
        love.graphics.circle("line", cx, cy, radius + 5, 48)
    end
    love.graphics.setColor(ring[1], ring[2], ring[3], a)
    love.graphics.setLineWidth(opts.ringWidth or 2)
    love.graphics.circle("line", cx, cy, radius + 1, 48)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

function Theme.coin(cx, cy, radius)
    Theme.circle(cx, cy, radius, Theme.stops.coin)
    love.graphics.setColor(0.54, 0.39, 0.13, 1)
    love.graphics.setLineWidth(1.5)
    love.graphics.circle("line", cx, cy, radius - 0.75, 32)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Gold crown: the campaign currency (crowns). r = half width.
function Theme.crown(cx, cy, r)
    local h = r * 1.1
    local base = cy + h * 0.45
    local pts = {
        cx - r, base, cx - r, cy - h * 0.35, cx - r * 0.5, cy + h * 0.05,
        cx, cy - h * 0.55, cx + r * 0.5, cy + h * 0.05, cx + r, cy - h * 0.35, cx + r, base,
    }
    love.graphics.setColor(0.97, 0.8, 0.36, 1)
    for _, tri in ipairs(love.math.triangulate(pts)) do love.graphics.polygon("fill", tri) end
    love.graphics.setColor(1, 0.93, 0.66, 1)
    love.graphics.rectangle("fill", cx - r, base - h * 0.22, 2 * r, h * 0.22)
    love.graphics.setColor(0.54, 0.39, 0.13, 1)
    love.graphics.setLineWidth(1.3)
    love.graphics.setLineJoin("bevel")
    love.graphics.polygon("line", pts)
    love.graphics.setLineJoin("miter")
    love.graphics.circle("fill", cx, cy - h * 0.55, r * 0.14, 10)
    love.graphics.circle("fill", cx - r, cy - h * 0.35, r * 0.12, 10)
    love.graphics.circle("fill", cx + r, cy - h * 0.35, r * 0.12, 10)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Crowns capsule (shop, hub): top-right of the design space.
-- Width of the crowns capsule for an amount, so screens can place
-- things beside it before it is drawn
function Theme.crownPurseWidth(amount)
    local num = Theme.font("caps", 17)
    local label = Theme.font("capsSemi", 10)
    return 68 + num:getWidth(tostring(amount)) + Theme.trackedWidth("CROWNS", label, 1.6)
end

function Theme.crownPurse(amount, x1, y)
    local num = Theme.font("caps", 17)
    local label = Theme.font("capsSemi", 10)
    local text = tostring(amount)
    local w = Theme.crownPurseWidth(amount)
    local h = 44
    local x = (x1 or (Theme.DESIGN_W - 40)) - w
    y = y or 30
    Theme.glass(x, y, w, h, h / 2)
    local cy = y + h / 2
    Theme.crown(x + 24, cy, 10)
    Theme.setColor(Theme.colors.goldPale)
    Theme.print(text, x + 40, cy - num:getHeight() / 2 - 1, num)
    Theme.setColor(Theme.colors.textMuted)
    Theme.printTracked("CROWNS", x + w - 18, cy - label:getHeight() / 2, label, 1.6, "right")
    love.graphics.setColor(1, 1, 1, 1)
    return { x = x, y = y, width = w, height = h }
end

-- Gear glyph (settings): a toothed ring around a hole. r = outer radius.
function Theme.gear(cx, cy, r, color)
    Theme.setColor(color or Theme.colors.text)
    local teeth = 8
    local inner = r * 0.72
    for i = 0, teeth - 1 do
        local a = (i / teeth) * math.pi * 2
        local ca, sa = math.cos(a), math.sin(a)
        local tw = r * 0.22
        local px, py = -sa * tw, ca * tw
        local x1, y1 = cx + ca * inner * 0.9, cy + sa * inner * 0.9
        local x2, y2 = cx + ca * r, cy + sa * r
        love.graphics.polygon("fill", x1 + px, y1 + py, x2 + px * 0.8, y2 + py * 0.8,
            x2 - px * 0.8, y2 - py * 0.8, x1 - px, y1 - py)
    end
    love.graphics.setLineWidth(r * 0.3)
    love.graphics.circle("line", cx, cy, inner - r * 0.15, 32)
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

function Theme.heart(cx, cy, size, color)
    Theme.setColor(color or hex("#F0705E"))
    local s = size / 2
    local rr = s * 0.52
    love.graphics.circle("fill", cx - s * 0.48, cy - s * 0.2, rr, 24)
    love.graphics.circle("fill", cx + s * 0.48, cy - s * 0.2, rr, 24)
    love.graphics.polygon("fill", cx - s * 0.98, cy - s * 0.05, cx + s * 0.98, cy - s * 0.05, cx, cy + s * 0.95)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Heraldic shield with a faction sigil. size = width in px.
local shieldPoints
local function getShieldPoints()
    if shieldPoints then return shieldPoints end
    -- Shield outline in a 56 x 64 box (same path as the design canvas)
    local pts = { 28, 2, 52, 10, 52, 30 }
    local c1 = love.math.newBezierCurve(52, 30, 52, 46, 40, 56, 28, 62):render(4)
    local c2 = love.math.newBezierCurve(28, 62, 16, 56, 4, 46, 4, 30):render(4)
    for i = 3, #c1 do pts[#pts + 1] = c1[i] end
    for i = 3, #c2 do pts[#pts + 1] = c2[i] end
    pts[#pts + 1] = 4
    pts[#pts + 1] = 10
    shieldPoints = pts
    return pts
end

local function drawSigil(kind)
    if kind == "radiant" then
        love.graphics.circle("line", 28, 30, 6, 32)
        for i = 0, 7 do
            local a = i * math.pi / 4
            love.graphics.line(28 + math.cos(a) * 9, 30 + math.sin(a) * 9, 28 + math.cos(a) * 13, 30 + math.sin(a) * 13)
        end
    elseif kind == "shadow" then
        -- Crescent: outer arc around the left, inner arc back
        love.graphics.arc("line", "open", 28, 30, 11, math.rad(50), math.rad(310), 32)
        love.graphics.arc("line", "open", 38, 30, 8.92, math.rad(109.2), math.rad(250.8), 24)
    else
        love.graphics.circle("line", 28, 30, 11, 32)
        love.graphics.line(28, 19, 28, 41)
        love.graphics.arc("line", "open", 28, 30, 6, math.rad(90), math.rad(270), 16)
    end
end

function Theme.shield(cx, cy, size, sigil, sigilColor)
    local s = size / 56
    love.graphics.push()
    love.graphics.translate(cx - 28 * s, cy - 32 * s)
    love.graphics.scale(s, s)
    local pts = getShieldPoints()
    love.graphics.setColor(0, 0, 0, 0.35)
    love.graphics.polygon("fill", pts)
    Theme.setColor(Theme.colors.gold)
    love.graphics.setLineWidth(2.5)
    love.graphics.setLineJoin("bevel")
    love.graphics.polygon("line", pts)
    Theme.setColor(sigilColor or Theme.colors.goldLight)
    love.graphics.setLineWidth(2.6)
    drawSigil(sigil)
    love.graphics.pop()
    love.graphics.setLineWidth(1)
    love.graphics.setLineJoin("miter")
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Images
------------------------------------------------------------------------

-- Draw an image cropped to fill a box (CSS object-fit: cover).
-- fx, fy (0..1) pick which part stays in view; default center.
-- zoom > 1 shows a smaller part of the image (focus fx, fy).
function Theme.drawCover(img, x, y, w, h, fx, fy, alpha, zoom)
    local iw, ih = img:getDimensions()
    local scale = math.max(w / iw, h / ih) * (zoom or 1)
    local sw, sh = w / scale, h / scale
    local sx = ((iw - sw) * (fx or 0.5))
    local sy = ((ih - sh) * (fy or 0.5))
    local quad = love.graphics.newQuad(sx, sy, sw, sh, iw, ih)
    love.graphics.setColor(1, 1, 1, alpha or 1)
    love.graphics.draw(img, quad, x, y, 0, scale, scale)
end

-- Run drawFn clipped to whatever maskFn fills.
function Theme.withMask(maskFn, drawFn)
    love.graphics.stencil(maskFn, "replace", 1)
    love.graphics.setStencilTest("greater", 0)
    drawFn()
    love.graphics.setStencilTest()
end

-- Full-window background image, cropped to cover, then a dark overlay.
function Theme.background(img, overlay)
    local w, h = love.graphics.getDimensions()
    if img then
        Theme.drawCover(img, 0, 0, w, h)
    else
        love.graphics.setColor(0.08, 0.06, 0.05, 1)
        love.graphics.rectangle("fill", 0, 0, w, h)
    end
    if overlay then
        Theme.fill(0, 0, w, h, 0, overlay.stops, { mode = overlay.mode, center = overlay.center })
    end
end

-- Cached image loader; returns nil if the file is missing or broken.
local imageCache = {}
function Theme.image(path)
    if not path then return nil end
    if imageCache[path] == nil then
        local img = false
        if path and love.filesystem.getInfo(path) then
            local ok, result = pcall(love.graphics.newImage, path, { mipmaps = true })
            if ok then
                result:setFilter("linear", "linear")
                result:setMipmapFilter("linear")
                img = result
            end
        end
        imageCache[path] = img
    end
    return imageCache[path] or nil
end

------------------------------------------------------------------------
-- Hanging rod and scroll roll
------------------------------------------------------------------------

-- Wooden rod with gold caps and knob finials. x, y = left end, center line.
function Theme.rod(x, cy, length, opts)
    opts = opts or {}
    local thick = opts.thickness or 15
    Theme.fill(x + 8, cy - thick / 2, length - 16, thick, thick / 2, Theme.stops.wood)
    love.graphics.setColor(1, 0.86, 0.67, 0.25)
    love.graphics.rectangle("fill", x + 14, cy - thick / 2 + 2, length - 28, 2, 1, 1)
    -- caps
    Theme.fill(x + 0, cy - thick / 2 - 3, 12, thick + 6, 3, Theme.stops.goldKnob)
    Theme.fill(x + length - 12, cy - thick / 2 - 3, 12, thick + 6, 3, Theme.stops.goldKnob)
    -- knobs
    Theme.circle(x - 8, cy, 8, Theme.stops.goldKnob)
    Theme.circle(x + length + 8, cy, 8, Theme.stops.goldKnob)
    Theme.circle(x - 18, cy, 3.5, Theme.stops.goldKnob)
    Theme.circle(x + length + 18, cy, 3.5, Theme.stops.goldKnob)
end

-- Rolled-up paper end of a scroll, centered on cx. Includes the dowel and
-- gold knobs sticking out of each side.
function Theme.scrollRoll(cx, cy, width)
    local rollW = width - 76
    local rollH = 38
    local x = cx - width / 2
    -- dowel
    Theme.fill(x + 14, cy - 6, width - 28, 12, 6, Theme.stops.wood)
    Theme.circle(x + 14, cy, 10, Theme.stops.goldKnob)
    Theme.circle(x + width - 14, cy, 10, Theme.stops.goldKnob)
    Theme.circle(x + 3, cy, 4, Theme.stops.goldKnob)
    Theme.circle(x + width - 3, cy, 4, Theme.stops.goldKnob)
    -- paper roll
    local rx = cx - rollW / 2
    Theme.shadow(rx, cy - rollH / 2, rollW, rollH, rollH / 2, { alpha = 0.35, spread = 6, offsetY = 4 })
    Theme.fill(rx, cy - rollH / 2, rollW, rollH, rollH / 2,
        { hex("#FBF2DA"), hex("#DCC394"), hex("#8A6C42") })
    love.graphics.setColor(1, 1, 1, 0.5)
    love.graphics.rectangle("fill", rx + 16, cy - rollH / 2 + 5, rollW - 32, 3, 1.5, 1.5)
    -- spiral ends
    for _, ex in ipairs({ rx + 8, rx + rollW - 8 }) do
        love.graphics.setColor(0.85, 0.75, 0.53, 1)
        love.graphics.ellipse("fill", ex, cy, 9, rollH / 2, 32)
        love.graphics.setColor(0.54, 0.42, 0.26, 1)
        love.graphics.setLineWidth(1.2)
        love.graphics.ellipse("line", ex, cy, 9, rollH / 2, 32)
        love.graphics.setLineWidth(1)
        love.graphics.ellipse("line", ex, cy, 5, 11, 24)
        love.graphics.setColor(0.37, 0.24, 0.12, 1)
        love.graphics.ellipse("fill", ex, cy, 2, 4, 12)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Small roman numerals: prestige levels, map numbers (1 to 15).
function Theme.roman(n)
    local numerals = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X",
        "XI", "XII", "XIII", "XIV", "XV" }
    return numerals[n] or tostring(n)
end

-- Point in rect helper shared by the screens.
function Theme.hit(rect, x, y)
    return rect and x >= rect.x and x <= rect.x + rect.width and y >= rect.y and y <= rect.y + rect.height
end


------------------------------------------------------------------------
-- Screen layout shared by the menu-style screens
------------------------------------------------------------------------

-- Screens are laid out at 1280 x 720 (16:9) and scaled to fit the window,
-- centered. They grow on big windows up to the player's Interface scale
-- (Settings > Display, Prefs "uiScale"). Returns scale, offsetX, offsetY.
Theme.DESIGN_W, Theme.DESIGN_H = 1280, 720

-- The battle screen's frame: its HUD is laid out at 1280 x 720 (16:9, the
-- battlefield's shape), the same size as every other screen. Pass it as
-- `frame` to the functions below; without one they use DESIGN_W x DESIGN_H.
Theme.BATTLE = { w = 1280, h = 720 }

function Theme.uiScale()
    local ok, Prefs = pcall(require, 'systems.prefs')
    local v = ok and Prefs.get("uiScale") or 1.5
    return math.max(0.75, math.min(2, tonumber(v) or 1.5))
end

local function frameSize(frame)
    if frame then return frame.w, frame.h end
    return Theme.DESIGN_W, Theme.DESIGN_H
end

function Theme.designTransform(frame)
    local dw, dh = frameSize(frame)
    local w, h = love.graphics.getDimensions()
    local s = math.min(w / dw, h / dh, Theme.uiScale())
    return s, (w - dw * s) / 2, (h - dh * s) / 2
end

-- Visible window edges in design coordinates. On a wide window left < 0
-- and right > the design width: anchor things to these to use the extra
-- space.
function Theme.designBounds(frame)
    local w, h = love.graphics.getDimensions()
    local s, ox, oy = Theme.designTransform(frame)
    return { left = -ox / s, top = -oy / s, right = (w - ox) / s, bottom = (h - oy) / s, scale = s }
end

function Theme.toDesign(x, y, frame)
    local s, ox, oy = Theme.designTransform(frame)
    return (x - ox) / s, (y - oy) / s
end

-- push() + transform into design space; pair with love.graphics.pop().
function Theme.pushDesign(frame)
    local s, ox, oy = Theme.designTransform(frame)
    Theme.setFontScale(s)
    love.graphics.push()
    love.graphics.translate(ox, oy)
    love.graphics.scale(s, s)
end

-- Arch-topped portrait frame as a polygon (semicircle top, rounded bottom).
function Theme.archPoints(x, y, w, h, rBottom)
    local pts = {}
    local r = w / 2
    local cx, cy = x + r, y + r
    for i = 0, 24 do
        local a = math.pi + i * math.pi / 24
        pts[#pts + 1] = cx + math.cos(a) * r
        pts[#pts + 1] = cy + math.sin(a) * r
    end
    for i = 0, 6 do -- bottom-right corner
        local a = i * (math.pi / 2) / 6
        pts[#pts + 1] = x + w - rBottom + math.cos(a) * rBottom
        pts[#pts + 1] = y + h - rBottom + math.sin(a) * rBottom
    end
    for i = 0, 6 do -- bottom-left corner
        local a = math.pi / 2 + i * (math.pi / 2) / 6
        pts[#pts + 1] = x + rBottom + math.cos(a) * rBottom
        pts[#pts + 1] = y + h - rBottom + math.sin(a) * rBottom
    end
    return pts
end

-- "< LABEL" pill used for going back a screen.
function Theme.backButton(rect, label, hover)
    Theme.ghostButton(rect, "", { hover = hover })
    local font = Theme.font("capsSemi", 12)
    Theme.setColor(hover and Theme.colors.goldPale or Theme.colors.text)
    love.graphics.setLineWidth(2.2)
    love.graphics.line(rect.x + 26, rect.y + 16, rect.x + 20, rect.y + 22, rect.x + 26, rect.y + 28)
    love.graphics.setLineWidth(1)
    Theme.printTracked(label:upper(), rect.x + 36, rect.y + (rect.height - font:getHeight()) / 2, font, 1, "left")
    love.graphics.setColor(1, 1, 1, 1)
end

-- Screen header: gold eyebrow, display title, divider. cx = center x.
function Theme.header(cx, eyebrow, title)
    Theme.setColor(Theme.colors.gold)
    Theme.printTracked(eyebrow:upper(), cx, 32, Theme.font("caps", 11), 3.3, "center")
    Theme.printShadowed(title, cx, 48, Theme.font("display", 30), Theme.colors.textBright, "center")
    Theme.divider(cx, 100, 100)
end

-- Small padlock icon centered on cx, cy.
function Theme.padlock(cx, cy, size, color)
    local s = size / 24
    Theme.setColor(color or Theme.colors.goldLight)
    love.graphics.setLineWidth(2.4 * s)
    love.graphics.arc("line", "open", cx, cy - 3 * s, 6 * s, math.pi, 2 * math.pi, 16)
    love.graphics.line(cx - 6 * s, cy - 3 * s, cx - 6 * s, cy + 1 * s)
    love.graphics.line(cx + 6 * s, cy - 3 * s, cx + 6 * s, cy + 1 * s)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("fill", cx - 9 * s, cy + 1 * s, 18 * s, 13 * s, 3 * s, 3 * s)
    love.graphics.setColor(0.2, 0.13, 0.06, 1)
    love.graphics.circle("fill", cx, cy + 6.5 * s, 2 * s, 12)
    love.graphics.setColor(1, 1, 1, 1)
end

------------------------------------------------------------------------
-- Accessibility and state helpers
------------------------------------------------------------------------

-- Keyboard focus ring: 3 px blue, 3 px outside the rect. Blue stands out
-- on gold, parchment, glass and grass alike.
Theme.FOCUS = { 0.435, 0.706, 1, 1 }
-- rect.arch (number): the item is an arched portrait (Theme.archPoints with
-- that bottom radius), so the ring follows the arch instead of a rectangle.
function Theme.focusRing(rect, radius)
    local x, y, w, h = rect.x - 4.5, rect.y - 4.5, rect.width + 9, rect.height + 9
    local function stroke()
        if rect.arch then
            -- same arch center, radius + 4.5: an exact offset of the shape
            love.graphics.setLineJoin("bevel")
            love.graphics.polygon("line", Theme.archPoints(x, y, w, h, rect.arch + 4.5))
            love.graphics.setLineJoin("miter")
        else
            local r = (radius or math.min(rect.height, rect.width) / 2) + 4.5
            love.graphics.rectangle("line", x, y, w, h, r, r)
        end
    end
    love.graphics.setColor(0.05, 0.1, 0.2, 0.55)
    love.graphics.setLineWidth(5)
    stroke()
    Theme.setColor(Theme.FOCUS)
    love.graphics.setLineWidth(3)
    stroke()
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Red wax seal reading SOON: marks features that are not built yet.
-- Never put it on something clickable.
function Theme.soonSeal(cx, cy, radius)
    radius = radius or 14
    Theme.seal(cx, cy, radius, "SOON", Theme.font("caps", math.max(7, math.floor(radius * 0.55))))
end

-- Diagonal hatching inside a rounded rect (coming soon / unavailable areas).
function Theme.hatch(x, y, w, h, r, color, gap)
    gap = gap or 12
    Theme.withMask(function()
        love.graphics.rectangle("fill", x, y, w, h, r or 0, r or 0)
    end, function()
        Theme.setColor(color or { 0.94, 0.82, 0.48, 0.07 })
        love.graphics.setLineWidth(gap / 2)
        for i = -h, w, gap * 1.5 do
            love.graphics.line(x + i, y + h, x + i + h, y)
        end
        love.graphics.setLineWidth(1)
    end)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Dashed circle (blocked placement, frost nova, rally rings).
function Theme.dashedCircle(cx, cy, radius, dash, gap, width)
    dash, gap = dash or 6, gap or 5
    local circ = 2 * math.pi * radius
    local steps = math.max(4, math.floor(circ / (dash + gap)))
    local da = 2 * math.pi / steps
    local frac = dash / (dash + gap)
    love.graphics.setLineWidth(width or 2)
    for i = 0, steps - 1 do
        local a0 = i * da
        love.graphics.arc("line", "open", cx, cy, radius, a0, a0 + da * frac, 6)
    end
    love.graphics.setLineWidth(1)
end

-- Colors that change with Settings > Accessibility > Color vision.
-- Keys: healthy, hurt, critical, boss, valid, blocked.
-- loss / keep / info: fact marks on parchment (confirm dialogs).
-- better / worse: stat changes on dark panels (workshop).
-- Each mode keeps every pair apart under its own color-vision type, and
-- meaning never rests on color alone (marks differ in shape too).
local PALETTES = {
    standard = {
        healthy = Theme.hex("#5CB848"), hurt = Theme.hex("#E09A2A"), critical = Theme.hex("#C8321E"),
        boss = Theme.hex("#8A4AC0"), valid = Theme.hex("#F0D27A"), blocked = Theme.hex("#FF8A70"),
        loss = Theme.hex("#8A2219"), keep = Theme.hex("#2E6A2A"), info = Theme.hex("#8A6A32"),
        better = Theme.hex("#8EE07A"), worse = Theme.hex("#FF9E8E"),
    },
    deutan = {
        healthy = Theme.hex("#3A8FD9"), hurt = Theme.hex("#F2C94C"), critical = Theme.hex("#E07020"),
        boss = Theme.hex("#B07CE0"), valid = Theme.hex("#6FB4FF"), blocked = Theme.hex("#FF9A3C"),
        loss = Theme.hex("#9A4A00"), keep = Theme.hex("#1F5FA8"), info = Theme.hex("#6E6E6E"),
        better = Theme.hex("#7FB8FF"), worse = Theme.hex("#FFB45A"),
    },
    tritan = {
        healthy = Theme.hex("#2EA37A"), hurt = Theme.hex("#E86FA0"), critical = Theme.hex("#D8281E"),
        boss = Theme.hex("#7A5AD0"), valid = Theme.hex("#F0F0F0"), blocked = Theme.hex("#FF5A5A"),
        loss = Theme.hex("#A8201A"), keep = Theme.hex("#1D6E62"), info = Theme.hex("#7A6440"),
        better = Theme.hex("#5FE0C8"), worse = Theme.hex("#FF8AA0"),
    },
}
PALETTES.protan = PALETTES.deutan

function Theme.cv(name)
    local ok, Prefs = pcall(require, 'systems.prefs')
    local mode = ok and Prefs.get("colorVision") or "standard"
    local p = PALETTES[mode] or PALETTES.standard
    return p[name] or PALETTES.standard[name]
end

function Theme.reduceMotion()
    local ok, Prefs = pcall(require, 'systems.prefs')
    return ok and Prefs.get("reduceMotion") == true
end

-- Small key cap ("Q", "Space") for hotkey hints. Returns its width.
-- Cinzel has old-style digits ("1" reads as "I"), so keycap labels with
-- numbers use EB Garamond Medium a size up.
local function keycapFont(label, size)
    if label:find("%d") then return Theme.font("medium", (size or 10) + 2, { fixed = true }) end
    return Theme.font("caps", size or 10)
end

-- Font for player-entered text set in caps: Cinzel's old-style digits read
-- as letters ("Player1" -> "PLAYERI"), so text with digits gets EB Garamond
-- Medium a size up.
function Theme.capsFontFor(text, size)
    if tostring(text):find("%d") then return Theme.font("medium", size + 2, { fixed = true }) end
    return Theme.font("caps", size)
end

-- Width Theme.keycap will draw for this label (for centering rows).
function Theme.keycapWidth(label, opts)
    opts = opts or {}
    local pad = opts.paper and 16 or 10
    return math.max(opts.minWidth or 18, keycapFont(label, opts.size):getWidth(label) + pad)
end

-- Row of key hints, each a keycap and a few words: { { "ENTER", "confirms" },
-- { "ESC", "back" } }. Centered on x unless opts.align == "left". Returns
-- the row's width. opts: font, color, alpha, light (pale caps), gap (cap to
-- words, 6), spacing (between hints, 18).
function Theme.keyHintsWidth(parts, opts)
    opts = opts or {}
    local f = opts.font or Theme.font("italic", 15)
    local gap, spacing = opts.gap or 6, opts.spacing or 18
    local total = 0
    for i, p in ipairs(parts) do
        total = total + Theme.keycapWidth(p[1]) + gap + f:getWidth(p[2]) + (i < #parts and spacing or 0)
    end
    return total
end

function Theme.keyHints(parts, x, y, opts)
    opts = opts or {}
    local f = opts.font or Theme.font("italic", 15)
    local gap, spacing = opts.gap or 6, opts.spacing or 18
    local total = Theme.keyHintsWidth(parts, opts)
    if opts.align ~= "left" then x = x - total / 2 end
    for _, p in ipairs(parts) do
        local kw = Theme.keycap(p[1], x, y + 1, { light = opts.light })
        Theme.setColor(opts.color or Theme.colors.textMuted, opts.alpha)
        Theme.print(p[2], x + kw + gap, y + 10 - f:getHeight() / 2 - 1, f)
        x = x + kw + gap + f:getWidth(p[2]) + spacing
    end
    love.graphics.setColor(1, 1, 1, 1)
    return total
end

-- opts: size (font px), height, minWidth, align ("left", "center",
-- "right"), light (pale cap for parchment), paper (large raised paper cap
-- with a bottom edge, for settings and the manual).
function Theme.keycap(label, x, y, opts)
    opts = opts or {}
    local font = keycapFont(label, opts.size)
    local w = Theme.keycapWidth(label, opts)
    local h = opts.height or 18
    if opts.align == "center" then x = x - w / 2 elseif opts.align == "right" then x = x - w end
    if opts.paper then
        local r = math.min(7, h / 3)
        Theme.solid(x, y + 2, w, h, r, { 0.42, 0.31, 0.2, 0.55 })
        Theme.fill(x, y, w, h, r, { Theme.hex("#FFF8E6"), Theme.hex("#EADBB6"), Theme.hex("#D2BC8C") })
        Theme.outline(x, y, w, h, r, { 0.42, 0.31, 0.2, 0.7 }, 1)
        Theme.setColor(Theme.colors.ink)
    elseif opts.light then
        Theme.solid(x, y, w, h, 4, { 1, 0.98, 0.94, 1 })
        Theme.outline(x, y, w, h, 4, { 0.54, 0.42, 0.2, 1 }, 1)
        Theme.setColor(Theme.colors.ink)
    else
        Theme.solid(x, y, w, h, 4, { 0, 0, 0, 0.25 })
        Theme.outline(x, y, w, h, 4, { 0.94, 0.82, 0.48, 0.55 }, 1)
        Theme.setColor(Theme.colors.goldPale)
    end
    Theme.print(label, x + w / 2, y + (h - font:getHeight()) / 2, font, "center")
    love.graphics.setColor(1, 1, 1, 1)
    return w
end

------------------------------------------------------------------------
-- Small shared marks and text helpers
------------------------------------------------------------------------

-- Cut text to fit width, ending in "..." when cut.
function Theme.ellipsize(text, font, width)
    text = tostring(text)
    if font:getWidth(text) <= width then return text end
    while #text > 1 and font:getWidth(text .. "...") > width do
        text = text:sub(1, -2)
    end
    return text .. "..."
end

-- "Last saved today at 14:02" for a save timestamp (seconds), or nil.
function Theme.savedText(ts)
    ts = tonumber(ts)
    if not ts or ts <= 0 then return nil end
    local now = os.time()
    local day = os.date("*t", ts)
    local today = os.date("*t", now)
    local yesterday = os.date("*t", now - 86400)
    local clock = os.date("%H:%M", ts)
    if day.year == today.year and day.yday == today.yday then
        return "Last saved today at " .. clock
    elseif day.year == yesterday.year and day.yday == yesterday.yday then
        return "Last saved yesterday at " .. clock
    end
    return "Last saved " .. os.date("%d %B %Y", ts):gsub("^0", "") .. " at " .. clock
end

-- Points of a five-pointed star (flat list).
function Theme.starPoints(cx, cy, r)
    local pts = {}
    for i = 0, 9 do
        local a = -math.pi / 2 + i * math.pi / 5
        local rr = (i % 2 == 0) and r or r * 0.45
        pts[#pts + 1] = cx + math.cos(a) * rr
        pts[#pts + 1] = cy + math.sin(a) * rr
    end
    return pts
end

-- Five-pointed star. filled: a fan of triangles (the shape is concave);
-- otherwise an outline. opts: line (outline color drawn over a fill),
-- lineWidth.
function Theme.star(cx, cy, r, color, filled, opts)
    opts = opts or {}
    local pts = Theme.starPoints(cx, cy, r)
    if filled then
        Theme.setColor(color)
        for i = 1, 10 do
            local j = i % 10 + 1
            love.graphics.polygon("fill", cx, cy, pts[i * 2 - 1], pts[i * 2], pts[j * 2 - 1], pts[j * 2])
        end
    end
    if not filled or opts.line then
        Theme.setColor(filled and opts.line or color)
        love.graphics.setLineWidth(opts.lineWidth or 1.2)
        love.graphics.setLineJoin("bevel")
        love.graphics.polygon("line", pts)
        love.graphics.setLineJoin("miter")
        love.graphics.setLineWidth(1)
    end
    love.graphics.setColor(1, 1, 1, 1)
end

-- Check mark centered on cx, cy; s scales it (1 = about 9 px wide).
function Theme.checkMark(cx, cy, s, color, width)
    Theme.setColor(color)
    love.graphics.setLineWidth(width or 2)
    love.graphics.setLineJoin("bevel")
    love.graphics.line(cx - 4 * s, cy, cx - 1 * s, cy + 3 * s, cx + 4.5 * s, cy - 3.5 * s)
    love.graphics.setLineJoin("miter")
    love.graphics.setLineWidth(1)
    love.graphics.setColor(1, 1, 1, 1)
end

-- Mark for a fact line by kind, so the kind reads by shape as well as
-- color: "loss" a cross, "keep" a check, anything else a diamond.
function Theme.factMark(kind, cx, cy, size)
    size = size or 5
    local color = Theme.cv(kind == "loss" and "loss" or kind == "keep" and "keep" or "info")
    if kind == "loss" then
        Theme.setColor(color)
        love.graphics.setLineWidth(2.2)
        love.graphics.line(cx - size * 0.8, cy - size * 0.8, cx + size * 0.8, cy + size * 0.8)
        love.graphics.line(cx - size * 0.8, cy + size * 0.8, cx + size * 0.8, cy - size * 0.8)
        love.graphics.setLineWidth(1)
        love.graphics.setColor(1, 1, 1, 1)
    elseif kind == "keep" then
        Theme.checkMark(cx, cy, size * 0.22, color, 2.4)
    else
        Theme.diamond(cx, cy, size, color)
    end
end

-- Red wax seal with a check mark (completed).
function Theme.checkSeal(cx, cy, r)
    Theme.seal(cx, cy, r)
    Theme.checkMark(cx + r * 0.02, cy, r * 0.1, Theme.colors.wax, 3)
end

-- Small gilt pill tag ("NEW", "SUGGESTED"). Returns its width.
-- opts: size (font px, 11), height (20), tracking (1.5), align ("left" or
-- "right": x is the right edge), shadow (false to skip).
function Theme.giltTag(text, x, y, opts)
    opts = opts or {}
    local font = Theme.font("caps", opts.size or 11)
    local tracking = opts.tracking or 1.5
    local h = opts.height or 20
    local w = Theme.trackedWidth(text, font, tracking) + (opts.pad or 20)
    if opts.align == "right" then x = x - w end
    if opts.shadow ~= false then
        Theme.shadow(x, y, w, h, h / 2, { alpha = 0.3, spread = 4, offsetY = 2 })
    end
    Theme.fill(x, y, w, h, h / 2, Theme.stops.gilt)
    Theme.outline(x, y, w, h, h / 2, Theme.colors.goldEdge, 1)
    Theme.setColor(Theme.colors.inkButton)
    Theme.printTracked(text, x + w / 2, y + (h - font:getHeight()) / 2, font, tracking, "center")
    love.graphics.setColor(1, 1, 1, 1)
    return w
end

return Theme
