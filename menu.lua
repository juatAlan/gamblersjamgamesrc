local util = require("util")

local lg = love.graphics
local lk = love.keyboard
local lm = love.mouse
local lerp = util.lerp
local clamp = util.clamp
local outlinedText = util.outlinedText

local menu = {}
menu.__index = menu

local function star(x, y, size)
    lg.polygon(
        "fill",
        x, y - size,
        x + size * 0.28, y - size * 0.28,
        x + size, y,
        x + size * 0.28, y + size * 0.28,
        x, y + size,
        x - size * 0.28, y + size * 0.28,
        x - size, y,
        x - size * 0.28, y - size * 0.28
    )
end

local function drawButton(cx, by, bw, bh, label, hover, primary, alpha, font)
    local scale = 1 + hover * 0.075
    lg.push()
    lg.translate(cx, by - hover * 5)
    lg.scale(scale, scale)

    lg.setColor(0.05, 0.05, 0.11, alpha)
    lg.rectangle("fill", -bw * 0.5 - 5, -bh * 0.5 - 5, bw + 10, bh + 10, 18, 18)

    if primary then
        lg.setColor(0.95, 0.55, 1.0, alpha)
        lg.rectangle("fill", -bw * 0.5 - 1, -bh * 0.5 - 1, bw + 2, bh + 2, 15, 15)
        lg.setColor(lerp(0.76, 0.94, hover), lerp(0.28, 0.42, hover), lerp(0.92, 1.00, hover), alpha)
        lg.rectangle("fill", -bw * 0.5 + 3, -bh * 0.5 + 3, bw - 6, bh - 6, 12, 12)
    else
        lg.setColor(lerp(0.13, 0.22, hover), lerp(0.15, 0.25, hover), lerp(0.27, 0.40, hover), alpha)
        lg.rectangle("fill", -bw * 0.5, -bh * 0.5, bw, bh, 14, 14)
    end

    lg.setColor(1, 1, 1, (primary and 0.30 or 0.12) * alpha)
    lg.rectangle("fill", -bw * 0.5 + 10, -bh * 0.5 + 6, bw - 20, 10, 5, 5)

    outlinedText(font, label, 0, 0, 1, 0.98, 1, alpha, 2)
    lg.pop()
end

function menu.new()
    local self = setmetatable({
        active = true,
        closing = false,
        closeTime = 0,
        time = 0,
        mousePressed = lm.isDown(1),
        lastHovered = nil,
        creditsOpen = false,
        creditsAlpha = 0,
        backHover = 0,
        backWasHovered = false,
        topFont = lg.newFont("assets/fonts/ZeroCool.ttf", 30),
        mainFont = lg.newFont("assets/fonts/ZeroCool.ttf", 72),
        subFont = lg.newFont("assets/fonts/ZeroCool.ttf", 44),
        btnFont = lg.newFont("assets/fonts/ZeroCool.ttf", 32),
        credHeaderFont = lg.newFont("assets/fonts/ZeroCool.ttf", 48),
        credRoleFont = lg.newFont("assets/fonts/ZeroCool.ttf", 20),
        credNameFont = lg.newFont("assets/fonts/ZeroCool.ttf", 28),
        loveFont = lg.newFont("assets/fonts/ZeroCool.ttf", 22),
        sparkles = {},
        playSparks = {},
        buttons = {
            {id = "play", label = "PLAY", hover = 0, yOff = 0, primary = true},
            {id = "credits", label = "CREDITS", hover = 0, yOff = 74, primary = false},
            {id = "quit", label = "QUIT", hover = 0, yOff = 148, primary = false},
        },
    }, menu)

    for i = 1, 22 do
        self.sparkles[i] = {
            ox = (math.random() - 0.5) * 760,
            oy = (math.random() - 0.5) * 260,
            size = 3.5 + math.random() * 5.5,
            phase = math.random() * math.pi * 2,
            speed = 1.4 + math.random() * 2,
        }
    end
    return self
end

function menu:isActive()
    return self.active
end

-- main menu & credits
function menu:startClosing(audio, w, h)
    if self.closing then return end
    self.closing = true
    self.closeTime = 0
    self.playSparks = {}
    local bx = w * 0.5
    local by = h * 0.58
    for i = 1, 28 do
        local a = (i / 28) * math.pi * 2 + (math.random() - 0.5) * 0.25
        local spd = 220 + math.random() * 440
        self.playSparks[i] = {
            x = bx,
            y = by,
            prevX = bx,
            prevY = by,
            vx = math.cos(a) * spd,
            vy = math.sin(a) * spd,
            r = 3 + math.random() * 4,
            life = 0.35 + math.random() * 0.2,
            maxLife = 0.55,
            color = (i % 2 == 0) and {0.95, 0.55, 1.0} or {0.42, 0.96, 0.88},
        }
    end
    if audio then
        audio:play("pick", 0.34, 1)
    end
end

function menu:update(dt, w, h, audio)
    if not self.active then return false end
    self.time = self.time + dt

    if self.closing then
        self.closeTime = self.closeTime + dt
        for i = #self.playSparks, 1, -1 do
            local s = self.playSparks[i]
            s.life = s.life - dt
            if s.life <= 0 then
                table.remove(self.playSparks, i)
            else
                s.prevX, s.prevY = s.x, s.y
                s.x = s.x + s.vx * dt
                s.y = s.y + s.vy * dt
                local damp = math.max(0, 1 - dt * 5.5)
                s.vx, s.vy = s.vx * damp, s.vy * damp
            end
        end
        if self.closeTime >= 0.54 then
            self.active = false
            return true
        end
        return false
    end

    self.creditsAlpha = lerp(self.creditsAlpha, self.creditsOpen and 1 or 0, math.min(1, dt * 12))

    local mx, my = lm.getPosition()
    local down = lm.isDown(1)

    if self.creditsOpen then
        local inside = math.abs(mx - w * 0.5) <= 110 and math.abs(my - h * 0.80) <= 26
        self.backHover = lerp(self.backHover, inside and 1 or 0, math.min(1, dt * 16))
        if inside and not self.backWasHovered and audio then
            audio:play("hover", 0.20, 1)
        end
        self.backWasHovered = inside

        if (down and not self.mousePressed and inside) or lk.isDown("escape") then
            if audio then audio:play("pick", 0.28, 0.92) end
            self.creditsOpen = false
        end
        self.mousePressed = down
        return false
    end

    local baseY = h * 0.58
    local hovered = nil
    for i, b in ipairs(self.buttons) do
        local inside = math.abs(mx - w * 0.5) <= 145 and math.abs(my - (baseY + b.yOff)) <= 28
        if inside then hovered = i end
        b.hover = lerp(b.hover, inside and 1 or 0, math.min(1, dt * 16))
    end

    if hovered ~= self.lastHovered then
        if hovered and audio then
            audio:play("hover", 0.20, 0.96 + hovered * 0.05)
        end
        self.lastHovered = hovered
    end

    if down and not self.mousePressed and hovered then
        local id = self.buttons[hovered].id
        if id == "play" then
            self:startClosing(audio, w, h)
        elseif id == "credits" then
            if audio then audio:play("pick", 0.30, 1.05) end
            self.creditsOpen = true
        elseif id == "quit" then
            love.event.quit()
        end
    end
    self.mousePressed = down

    if self.time > 0.20 and lk.isDown("return", "space") then
        self:startClosing(audio, w, h)
    end

    return false
end

function menu:draw(w, h)
    if not self.active then return end

    local alpha, slide, titleZoom = 1, 0, 1
    if self.closing then
        local ct = clamp(self.closeTime / 0.54, 0, 1)
        local ease = 1 - (1 - ct) ^ 3
        alpha = 1 - ease
        slide = ease * 95
        titleZoom = 1 + ease * 0.22
    end

    lg.setColor(0.02, 0.03, 0.09, 0.44 * alpha)
    lg.rectangle("fill", 0, 0, w, h)

    local cx = w * 0.5
    local menuAlpha = alpha * (1 - self.creditsAlpha)

    if menuAlpha > 0.01 then
        local titleY = h * 0.28 - slide * 0.6 + math.sin(self.time * 1.8) * 5

        lg.push()
        lg.translate(cx, titleY)
        lg.scale(titleZoom, titleZoom)
        lg.translate(-cx, -titleY)

        lg.push()
        lg.translate(cx, titleY + 10)
        lg.rotate(self.time * 0.22)
        lg.setColor(0.66, 0.34, 0.96, 0.16 * menuAlpha)
        for i = 1, 14 do
            lg.push()
            lg.rotate((i / 14) * math.pi * 2)
            lg.rectangle("fill", 136, -11, 22, 22, 5, 5)
            lg.pop()
        end
        lg.setLineWidth(14)
        lg.circle("line", 0, 0, 132)
        lg.pop()

        lg.setBlendMode("add")
        for _, sp in ipairs(self.sparkles) do
            local p = 0.35 + 0.65 * math.max(0, math.sin(self.time * sp.speed + sp.phase))
            lg.setColor(0.95, 0.78, 1.0, p * 0.85 * menuAlpha)
            star(cx + sp.ox, titleY + sp.oy + math.sin(self.time * 1.4 + sp.phase) * 6, sp.size * (0.6 + 0.5 * p))
        end
        lg.setBlendMode("alpha")

        local maxTitleW = math.min(860, w - 120)
        local mScale = math.min(1, maxTitleW / math.max(1, self.mainFont:getWidth("SHADOW MONSTERS")))

        outlinedText(self.topFont, "i went crazy becouse", cx, titleY - 62, 0.78, 0.94, 1.0, menuAlpha, 2.5)

        local split = 3.2 + math.sin(self.time * 2.4)
        lg.setFont(self.mainFont)
        local mw, mh = self.mainFont:getWidth("SHADOW MONSTERS"), self.mainFont:getHeight()
        lg.setColor(0.28, 0.88, 1.0, 0.55 * menuAlpha)
        lg.print("SHADOW MONSTERS", cx - split, titleY - 4, 0, mScale, mScale, mw * 0.5, mh * 0.5)
        lg.setColor(1.0, 0.32, 0.84, 0.55 * menuAlpha)
        lg.print("SHADOW MONSTERS", cx + split, titleY - 4, 0, mScale, mScale, mw * 0.5, mh * 0.5)
        outlinedText(self.mainFont, "SHADOW MONSTERS", cx, titleY - 4, 1.0, 0.96, 1.0, menuAlpha, 4, mScale)

        outlinedText(self.subFont, "piss me off", cx, titleY + 56, 1.0, 0.44, 0.74, menuAlpha, 3)
        lg.pop()

        local baseY = h * 0.58 + slide
        for _, b in ipairs(self.buttons) do
            drawButton(cx, baseY + b.yOff, 290, 56, b.label, b.hover, b.primary, menuAlpha, self.btnFont)
        end
    end

    if self.creditsAlpha > 0.01 then
        local ca = alpha * self.creditsAlpha
        local pw, ph = 540, 420
        local py = h * 0.46 + (1 - self.creditsAlpha) * 28

        outlinedText(self.credHeaderFont, "CREDITS", cx, py - ph * 0.5 - 38, 1.0, 0.96, 1.0, ca, 3.5)

        lg.push()
        lg.translate(cx, py)
        lg.setColor(0.05, 0.05, 0.11, ca)
        lg.rectangle("fill", -pw * 0.5 - 5, -ph * 0.5 - 5, pw + 10, ph + 10, 22, 22)
        lg.setColor(0.88, 0.44, 1.0, ca)
        lg.rectangle("fill", -pw * 0.5 - 1, -ph * 0.5 - 1, pw + 2, ph + 2, 19, 19)
        lg.setColor(0.09, 0.11, 0.21, ca)
        lg.rectangle("fill", -pw * 0.5 + 4, -ph * 0.5 + 4, pw - 8, ph - 8, 15, 15)

        local rows = {
            {"MUSIC", "MinionMusicz", {0.42, 0.96, 0.88}},
            {"PROGRAMMING", "justAlan", {0.94, 0.64, 1.00}},
            {"ART", "justAlan", {1.00, 0.78, 0.36}},
            {"SFX", "Kenney", {0.72, 0.88, 1.00}},
            {"POST PROCESSING", "POSTER Library", {0.98, 0.54, 0.78}},
        }
        for i, item in ipairs(rows) do
            local ey = -ph * 0.5 + 56 + (i - 1) * 58
            lg.setFont(self.credRoleFont)
            lg.setColor(0.70, 0.80, 0.96, 0.90 * ca)
            lg.print(item[1], -pw * 0.5 + 32, ey)

            lg.setFont(self.credNameFont)
            local nw = self.credNameFont:getWidth(item[2])
            lg.setColor(0.04, 0.04, 0.10, ca)
            lg.print(item[2], pw * 0.5 - 32 - nw + 2, ey - 3)
            lg.setColor(item[3][1], item[3][2], item[3][3], ca)
            lg.print(item[2], pw * 0.5 - 32 - nw, ey - 5)
        end

        outlinedText(self.loveFont, "made with love(litterally)", 0, ph * 0.5 - 42, 1.0, 0.62, 0.82, ca, 2)
        lg.pop()

        drawButton(cx, h * 0.80, 220, 52, "BACK", self.backHover, false, ca, self.btnFont)
    end

    if #self.playSparks > 0 then
        lg.setBlendMode("add")
        for _, s in ipairs(self.playSparks) do
            local a = s.life / s.maxLife
            lg.setColor(s.color[1], s.color[2], s.color[3], a)
            lg.setLineWidth(s.r * 0.9 * a)
            lg.line(s.prevX, s.prevY, s.x, s.y)
            lg.circle("fill", s.x, s.y, s.r * 0.65 * a)
        end
        lg.setBlendMode("alpha")
    end
end

return menu
