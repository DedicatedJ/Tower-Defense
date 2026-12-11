-- Browser build support (love.js, LOVE 11.4 compiled to WebAssembly).
--
-- WebGL 1 has no mipmaps for textures whose sides are not powers of two
-- (most of ours), so on the web images and canvases are made without
-- mipmaps and the mipmap calls on them do nothing.
--
-- In the browser build, an error raised inside LOVE's C++ code (a missing
-- file, a shader that does not compile) is not caught by pcall: the call
-- returns garbage and the Lua stack is left broken. The game probes for
-- optional files with pcall in many places, so on the web every loader
-- below first checks its file (or validates its shader) and raises a plain
-- Lua error instead, which pcall handles as on desktop.
--
-- Web.install() does nothing outside the browser.

local Web = {}

function Web.isBrowser()
    return love.system and love.system.getOS() == "Web"
end

-- Image or canvas settings without mipmaps.
local function noMipmaps(settings, canvas)
    if type(settings) ~= "table" or not settings.mipmaps then return settings end
    local copy = {}
    for k, v in pairs(settings) do copy[k] = v end
    copy.mipmaps = canvas and "none" or nil
    return copy
end

-- Mipmap methods of a texture type do nothing on textures without mipmaps.
local function patchMipmapMethods(texture)
    local mt = getmetatable(texture)
    local methods = mt and mt.__index
    if type(methods) ~= "table" then return end
    for _, name in ipairs({ "setMipmapFilter", "generateMipmaps" }) do
        local original = methods[name]
        if original then
            methods[name] = function(self, ...)
                if self:getMipmapCount() <= 1 then return end
                return original(self, ...)
            end
        end
    end
end

-- Wrap module[name] so a string first argument must name an existing file.
local function guardFile(module, name)
    local original = module and module[name]
    if not original then return end
    module[name] = function(first, ...)
        if type(first) == "string" and not love.filesystem.getInfo(first) then
            error("Could not open file " .. first .. ". Does not exist.", 2)
        end
        return original(first, ...)
    end
end

function Web.install()
    if not Web.isBrowser() or Web.installed then return end
    Web.installed = true

    local newImage, newCanvas = love.graphics.newImage, love.graphics.newCanvas
    patchMipmapMethods(newImage(love.image.newImageData(1, 1)))
    patchMipmapMethods(newCanvas(1, 1))
    love.graphics.newImage = function(source, settings)
        return newImage(source, noMipmaps(settings, false))
    end
    love.graphics.newCanvas = function(w, h, settings)
        return newCanvas(w, h, noMipmaps(settings, true))
    end

    guardFile(love.graphics, "newImage")
    guardFile(love.graphics, "newFont")
    guardFile(love.graphics, "newVideo")
    guardFile(love.image, "newImageData")
    guardFile(love.audio, "newSource")
    guardFile(love.sound, "newSoundData")
    guardFile(love.sound, "newDecoder")
    guardFile(love.filesystem, "load")

    local newShader = love.graphics.newShader
    love.graphics.newShader = function(code, ...)
        if type(code) == "string" and love.graphics.validateShader then
            local ok, err = love.graphics.validateShader(true, code, ...)
            if not ok then error("Shader does not compile: " .. tostring(err), 2) end
        end
        return newShader(code, ...)
    end
end

return Web
