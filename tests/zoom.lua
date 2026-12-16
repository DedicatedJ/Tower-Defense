-- zoom: battle field zoom (wheel, pinch, Fit chip, pad cursor follow).
-- Run with: love . --test zoom
return function(T)
    local Gamestate = require 'libs.hump.gamestate'
    local Theme = require 'systems.theme'
    local check = T.check

    local Save = require 'systems.save'
    require('systems.prefs').set("autoCallWaves", false)
    Save.setCurrentSlot(1)
    Save.updateFactionSelection("radiant")
    Save.updateHeroSelection("galahad")
    local Selection = require 'utils.selection'
    local g = require('states.game').new()
    g:setup(Selection.resolveFaction("radiant"), "galahad", "sunlit_meadows")
    Gamestate.switch(g)
    g:update(1 / 60)

    local v = g.view
    local function near(a, b, eps) return math.abs(a - b) <= (eps or 0.5) end
    local function covers()
        local mw, mh = v.mapW * v.mapScale, v.mapH * v.mapScale
        local okX = mw <= v.fieldW + 0.5 or (v.mapX <= v.fieldX + 0.5 and v.mapX + mw >= v.fieldX + v.fieldW - 0.5)
        local okY = mh <= v.fieldH + 0.5 or (v.mapY <= v.fieldY + 0.5 and v.mapY + mh >= v.fieldY + v.fieldH - 0.5)
        return okX and okY
    end

    check(not g:zoomed() and near(v.mapScale, v.baseScale, 1e-6), "a battle starts fitted")
    local fitX, fitY = v.mapX, v.mapY

    -- zoomAt keeps the world point under the cursor in place
    local px, py = v.fieldX + v.fieldW * 0.3, v.fieldY + v.fieldH * 0.4
    local wx, wy = g:screenToWorld(px, py)
    g:zoomAt(px, py, 2)
    local sx, sy = g:worldToScreen(wx, wy)
    check(g:zoomed() and near(v.mapScale, v.baseScale * 2, 1e-6), "zoomAt sets the scale")
    check(near(sx, px) and near(sy, py), "the point under the cursor stays put")
    check(covers(), "zoomed in, the map still covers the field")

    -- limits
    g:zoomAt(px, py, 99)
    check(near(g.zoom, g.ZOOM_MAX, 1e-6), "zoom stops at ZOOM_MAX")
    g:zoomAt(px, py, 0.2)
    check(not g:zoomed() and near(v.mapX, fitX) and near(v.mapY, fitY), "zooming out past fit is fit")

    -- panning stops at the map edge
    g:zoomAt(px, py, 2)
    g:panBy(100000, 100000)
    check(covers() and near(v.mapX, v.fieldX) and near(v.mapY, v.fieldY), "pan stops at the top-left edge")
    g:panBy(-100000, -100000)
    check(covers(), "pan stops at the bottom-right edge")

    -- the wheel zooms over the field only
    g:resetZoom()
    love.mouse.setPosition(math.floor(v.fieldX + v.fieldW / 2), math.floor(v.fieldY + v.fieldH / 2))
    g:wheelmoved(0, 2)
    check(g:zoomed(), "wheel up over the field zooms in")
    g:wheelmoved(0, -10)
    check(not g:zoomed(), "wheel down returns to fit")

    -- pinch: two fingers apart zoom in, then the midpoint pans
    local cx, cy = v.fieldX + v.fieldW / 2, v.fieldY + v.fieldH / 2
    g.touchAim = { x = 1, y = 1 }
    g:touchpressed("a", cx - 40, cy)
    check(not g:gesturing(), "one finger is not a gesture")
    g:touchpressed("b", cx + 40, cy)
    check(g:gesturing() and g.touchAim == nil, "a second finger starts a pinch and drops the tap aim")
    local mwx, mwy = g:screenToWorld(cx, cy)
    g:touchmoved("a", cx - 80, cy)
    g:touchmoved("b", cx + 80, cy)
    check(near(g.zoom, 2, 0.01), "fingers twice as far apart: 2x")
    local ax, ay = g:worldToScreen(mwx, mwy)
    check(near(ax, cx, 1) and near(ay, cy, 1), "the world point between the fingers stays between them")
    g:touchmoved("a", cx - 100, cy - 30)
    g:touchmoved("b", cx + 60, cy - 30)
    local bx, by = g:worldToScreen(mwx, mwy)
    check(near(bx, cx - 20, 1.5) and near(by, cy - 30, 1.5), "moving both fingers pans with them")
    local placed = #g.towers
    g:mousepressed(cx, cy, 1, true)
    check(#g.towers == placed and g.touchAim == nil, "mouse events from a pinching finger are ignored")
    g:touchreleased("b")
    check(g:gesturing(), "still a gesture while one finger stays down")
    g:touchreleased("a")
    check(not g:gesturing() and g:zoomed(), "all fingers up: the zoom stays")

    -- Fit chip
    local r = g.ui.zoomFit
    local s, ox, oy = Theme.designTransform(Theme.BATTLE)
    g:mousepressed(ox + (r.x + r.width / 2) * s, oy + (r.y + r.height / 2) * s, 1)
    check(not g:zoomed(), "the Fit chip shows the whole map")

    -- the ? button left of pause opens the key help card; a click closes it
    local q = g.ui.help
    check(q and q.x + q.width < g.ui.pause.x and q.x + q.width > g.ui.pause.x - 16, "the ? button sits just left of pause")
    g:mousepressed(ox + (q.x + q.width / 2) * s, oy + (q.y + q.height / 2) * s, 1)
    check(g.showKeys == true, "the ? button opens the key help card")
    g:mousepressed(ox + (q.x + q.width / 2) * s, oy + (q.y + q.height / 2) * s, 1)
    check(not g.showKeys, "a click closes it")

    -- the pad cursor pulls the view along
    g:zoomAt(cx, cy, 2.5)
    g:movePadCursor(2, 2)
    local qx, qy = g:worldToScreen(g.padCursor.x, g.padCursor.y)
    check(qx >= v.fieldX - 1 and qy >= v.fieldY - 1, "the pad cursor stays in view when zoomed")

    -- resize keeps the zoom
    g:refreshLayout(true)
    check(g:zoomed() and covers(), "a relayout keeps the zoom")

    -- every battle starts fitted
    g:initUI()
    check(not g:zoomed(), "a new battle starts fitted")

    -- draws while zoomed (stencil clip, chip)
    g:zoomAt(cx, cy, 2)
    local canvas = love.graphics.newCanvas(love.graphics.getDimensions())
    local ok, err = pcall(function()
        love.graphics.setCanvas({ canvas, stencil = true })
        g:draw()
        love.graphics.setCanvas()
    end)
    love.graphics.setCanvas()
    check(ok, "draws zoomed in" .. (ok and "" or (": " .. tostring(err))))
end
