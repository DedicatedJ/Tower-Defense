-- Hair shades of the hero creator's figures. Every figure is painted with
-- brown hair ("medium"); dark and light are made when a sheet is loaded, from
-- a mask of where the hair is (sprites/heroes/hair, cut with the sheet by
-- tools/artkit/creator_sheets.py). The portraits are not tinted: each shade
-- of those is its own painting or picture (assets/heroes/custom).
--
--   Hair.tint(image, maskPath, shade)   a new image, or the same one when
--                                       the shade is "medium" or it fails

local Hair = {}

-- The new color comes from the painted brightness, so locks and shine stay
local SHADER = [[
    extern Image hair;
    extern float light;
    vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
        vec4 p = Texel(tex, uv);
        float m = Texel(hair, uv).r;
        float l = dot(p.rgb, vec3(0.299, 0.587, 0.114));
        vec3 dark = l * 0.42 * vec3(1.04, 0.98, 0.98);
        float t = clamp(l * 1.75 + 0.08, 0.0, 1.0);
        vec3 low = vec3(0.36, 0.25, 0.13), mid = vec3(0.78, 0.62, 0.36), high = vec3(0.98, 0.90, 0.68);
        vec3 fair = t < 0.5 ? mix(low, mid, clamp((t - 0.15) / 0.35, 0.0, 1.0))
                            : mix(mid, high, clamp((t - 0.5) / 0.45, 0.0, 1.0));
        return vec4(mix(p.rgb, light > 0.5 ? fair : dark, m), p.a);
    }
]]
local shader

function Hair.tint(image, maskPath, shade)
    if shade ~= "dark" and shade ~= "light" then return image end
    if not love.filesystem.getInfo(maskPath) then return image end
    local ok, res = pcall(function()
        shader = shader or love.graphics.newShader(SHADER)
        local mask = love.graphics.newImage(maskPath)
        local w, h = image:getDimensions()
        local canvas = love.graphics.newCanvas(w, h, { dpiscale = 1 })
        love.graphics.push("all")
        love.graphics.reset()
        love.graphics.setCanvas(canvas)
        love.graphics.clear(0, 0, 0, 0)
        love.graphics.setBlendMode("replace", "premultiplied")   -- the pixels as they are, soft edges included
        shader:send("hair", mask)
        shader:send("light", shade == "light" and 1 or 0)
        love.graphics.setShader(shader)
        love.graphics.draw(image, 0, 0)
        love.graphics.pop()
        local data = canvas:newImageData()
        local out = love.graphics.newImage(data, { mipmaps = true })
        data:release(); canvas:release(); mask:release()
        return out
    end)
    if ok then return res end
    print("WARNING: could not tint the hair of " .. maskPath .. ": " .. tostring(res))
    return image
end

return Hair
