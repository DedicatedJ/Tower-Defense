-- theme: shared drawing helpers in systems/theme.lua (text fitting, save
-- time text, key hint rows, stars) and that each draws without error.
-- Run with: love . --test theme
return function(T)
    local check = T.check
    local Theme = require 'systems.theme'

    -- ellipsize
    local f = Theme.font("body", 14)
    check(Theme.ellipsize("Short", f, 500) == "Short", "ellipsize: text that fits is unchanged")
    local long = string.rep("Keep ", 40)
    local cut = Theme.ellipsize(long, f, 120)
    check(cut:sub(-3) == "..." and f:getWidth(cut) <= 120, "ellipsize: long text ends in ... and fits")

    -- savedText
    local now = os.time()
    check(Theme.savedText(nil) == nil, "savedText: no timestamp, no text")
    check((Theme.savedText(now) or ""):find("^Last saved today at %d%d:%d%d$") ~= nil, "savedText: today")
    check((Theme.savedText(now - 86400) or ""):find("^Last saved yesterday at") ~= nil, "savedText: yesterday")
    local old = Theme.savedText(now - 40 * 86400) or ""
    check(old:find("^Last saved %d") ~= nil and not old:find("^Last saved 0"), "savedText: older dates, no leading zero")

    -- key hints: width matches the parts, one hint has no trailing spacing
    local parts = { { "ENTER", "confirms" }, { "ESC", "back" } }
    local hf = Theme.font("italic", 15)
    local want = Theme.keycapWidth("ENTER") + 6 + hf:getWidth("confirms") + 18 + Theme.keycapWidth("ESC") + 6 + hf:getWidth("back")
    check(math.abs(Theme.keyHintsWidth(parts) - want) < 0.01, "keyHintsWidth adds caps, words and spacing")
    check(math.abs(Theme.keyHintsWidth({ { "ESC", "back" } }) - (Theme.keycapWidth("ESC") + 6 + hf:getWidth("back"))) < 0.01,
        "keyHintsWidth: no spacing after the last hint")

    -- star points: ten points, tips on the radius
    local pts = Theme.starPoints(0, 0, 10)
    check(#pts == 20 and math.abs(pts[2] + 10) < 1e-6, "starPoints: 10 points, first tip straight up")

    -- color-vision palettes: every mode has every color, and the pairs that
    -- carry meaning differ in that mode
    local Prefs = require 'systems.prefs'
    local names = { "healthy", "hurt", "critical", "boss", "valid", "blocked", "loss", "keep", "info", "better", "worse" }
    local function same(a, b) return math.abs(a[1] - b[1]) + math.abs(a[2] - b[2]) + math.abs(a[3] - b[3]) < 0.05 end
    for _, mode in ipairs({ "standard", "deutan", "protan", "tritan" }) do
        Prefs.set("colorVision", mode)
        local missing = {}
        for _, n in ipairs(names) do if not Theme.cv(n) then missing[#missing + 1] = n end end
        check(#missing == 0, mode .. ": every palette color is set" .. (#missing > 0 and (" (missing " .. table.concat(missing, ", ") .. ")") or ""))
        check(not same(Theme.cv("loss"), Theme.cv("keep")) and not same(Theme.cv("better"), Theme.cv("worse")),
            mode .. ": loss/keep and better/worse differ")
    end
    Prefs.set("colorVision", "deutan")
    check(not same(Theme.cv("keep"), Theme.hex("#2E6A2A")), "deutan swaps the green keep mark for another hue")
    Prefs.set("colorVision", "standard")

    -- every helper draws (onto a canvas, so a bad call shows up here)
    local canvas = love.graphics.newCanvas(400, 300)
    local ok, err = pcall(function()
        love.graphics.setCanvas(canvas)
        Theme.keyHints(parts, 200, 20)
        Theme.keyHints(parts, 10, 50, { light = true, align = "left", font = Theme.font("body", 14) })
        Theme.keycap("1-6", 10, 80, { paper = true, height = 30, size = 13, minWidth = 34 })
        Theme.star(30, 130, 10, Theme.hex("#D9B158"), true)
        Theme.star(60, 130, 10, Theme.hex("#D9B158"), false)
        Theme.star(90, 130, 10, { 1, 1, 1, 0.2 }, true, { line = { 0, 0, 0, 1 }, lineWidth = 1.4 })
        Theme.checkMark(120, 130, 1, { 1, 1, 1, 1 })
        Theme.checkSeal(160, 130, 17)
        local w = Theme.giltTag("NEW", 200, 120)
        check(w > 0, "giltTag returns its width")
        Theme.giltTag("SUGGESTED", 390, 150, { size = 10, height = 18, tracking = 1.2, pad = 16, align = "right", shadow = false })
        Theme.parchment(10, 180, 200, 100, 20, { hairlineInset = 7 })
        Theme.focusRing({ x = 240, y = 180, width = 116, height = 118, arch = 12 })
        Theme.factMark("loss", 20, 290); Theme.factMark("keep", 40, 290); Theme.factMark("info", 60, 290)
        Theme.focusRing({ x = 240, y = 20, width = 100, height = 40 }, 18)
        love.graphics.setCanvas()
    end)
    love.graphics.setCanvas()
    check(ok, "helpers draw without error" .. (ok and "" or (": " .. tostring(err))))
end
