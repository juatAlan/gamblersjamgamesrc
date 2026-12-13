-- shadow monsters
local util = require("util")

local lg = love.graphics
local lerp = util.lerp
local clamp = util.clamp

local WORLD_W = 2400
local WORLD_H = 1600

local enemies = {}
enemies.__index = enemies

local specs = {
    {
        x = 80, y = 551, w = 374, h = 275,
        scale = 0.145, speed = 215, hp = 2,
        bounce = 6.5, freq = 13.5, hitRadius = 26, kbResist = 0.20,
        glow = {0.82, 0.56, 1.0}, splat = {0.16, 0.12, 0.28},
    },
    {
        x = 579, y = 220, w = 445, h = 550,
        scale = 0.155, speed = 158, hp = 5,
        bounce = 10.5, freq = 8.5, hitRadius = 32, kbResist = 0.48,
        glow = {0.72, 0.48, 1.0}, splat = {0.14, 0.11, 0.26},
    },
    {
        x = 1024, y = 359, w = 512, h = 469,
        scale = 0.175, speed = 98, hp = 12,
        bounce = 12.0, freq = 5.8, hitRadius = 40, kbResist = 0.82,
        glow = {0.96, 0.44, 0.96}, splat = {0.20, 0.11, 0.30},
    },
}

function enemies.new()
    local sheet = lg.newImage("assets/enemies.png")
    sheet:setFilter("linear", "linear")
    local sw, sh = sheet:getDimensions()
    local quads = {}
    for i, sp in ipairs(specs) do
        quads[i] = lg.newQuad(sp.x, sp.y, sp.w, sp.h, sw, sh)
    end

    return setmetatable({
        sheet = sheet,
        quads = quads,
        list = {},
        particles = {},
        rings = {},
        flashes = {},
        shards = {},
        blasts = {},
        shots = {},
    }, enemies)
end

function enemies:spawnOne(kind, playerX, playerY, waveNum)
    local sp = specs[kind]
    local a = math.random() * math.pi * 2
    local d = 540 + math.random() * 240
    local ex = clamp(playerX + math.cos(a) * d, 120, WORLD_W - 120)
    local ey = clamp(playerY + math.sin(a) * d, 120, WORLD_H - 120)

    local wv = math.max(0, waveNum - 1)
    local scaledHp = math.max(sp.hp, math.floor(sp.hp * (1.28 ^ wv) + 0.5))
    local speedScale = math.min(2.2, 1 + wv * 0.08 + ((1.06 ^ wv) - 1) * 0.5)
    local baseDmg = (kind == 3) and 28 or ((kind == 2) and 18 or 12)

    table.insert(self.list, {
        kind = kind,
        x = ex,
        y = ey,
        vx = 0,
        vy = 0,
        kbVx = 0,
        kbVy = 0,
        hp = scaledHp,
        maxHp = scaledHp,
        contactDmg = math.floor(baseDmg * (1.16 ^ wv) + 0.5),
        speed = sp.speed * speedScale * (0.92 + math.random() * 0.16),
        scale = sp.scale,
        bounce = sp.bounce,
        freq = sp.freq,
        hitRadius = sp.hitRadius,
        kbResist = sp.kbResist,
        glow = sp.glow,
        splat = sp.splat,
        w = sp.w,
        h = sp.h,
        facing = 1,
        facingVisual = 1,
        lean = 0,
        walkPhase = math.random() * math.pi * 2,
        idlePhase = math.random() * math.pi * 2,
        squashX = 0.7,
        squashY = 1.3,
        squashVelX = 0,
        squashVelY = 0,
        hitFlash = 0,
        fireCooldown = 1.2 + math.random() * 1.4,
        chargeGlow = 0,
    })
end

function enemies:spawnWave(waveNum, playerX, playerY)
    local wv = math.max(0, waveNum - 1)
    local total = math.floor(6 + waveNum * 4 + (1.25 ^ wv) * 2)
    for _ = 1, total do
        local r = math.random()
        local kind = 1
        if waveNum == 1 then
            kind = (r < 0.72) and 1 or 2
        elseif waveNum == 2 then
            kind = (r < 0.55) and 1 or ((r < 0.85) and 2 or 3)
        else
            kind = (r < 0.45) and 1 or ((r < 0.78) and 2 or 3)
        end
        self:spawnOne(kind, playerX, playerY, waveNum)
    end
end

function enemies:hit(e, dirX, dirY, dmg)
    e.hp = e.hp - dmg
    e.hitFlash = 0.085
    e.squashX, e.squashY = 1.32, 0.70

    local kb = 260 * (1 - e.kbResist)
    e.kbVx = e.kbVx + dirX * kb
    e.kbVy = e.kbVy + dirY * kb

    local baseA = math.atan2(dirY, dirX)
    for _ = 1, 5 do
        local a = baseA + (math.random() - 0.5) * 1.4
        local spd = 140 + math.random() * 220
        local px, py = e.x, e.y - 24
        table.insert(self.particles, {
            x = px, y = py, prevX = px, prevY = py,
            vx = math.cos(a) * spd, vy = math.sin(a) * spd,
            r = 2.5 + math.random() * 3,
            life = 0.16 + math.random() * 0.14, maxLife = 0.30,
            color = e.glow,
        })
    end

    if e.hp > 0 then
        return false, e.kind
    end

    local burstCount = 16 + e.kind * 6
    for i = 1, burstCount do
        local bias = (i <= burstCount * 0.5) and baseA or (math.random() * math.pi * 2)
        local a = bias + (math.random() - 0.5) * 1.5
        local spd = 160 + math.random() * (340 + e.kind * 70)
        local px, py = e.x, e.y - 22
        table.insert(self.particles, {
            x = px, y = py, prevX = px, prevY = py,
            vx = math.cos(a) * spd, vy = math.sin(a) * spd,
            r = 3.5 + math.random() * 5,
            life = 0.24 + math.random() * 0.26, maxLife = 0.50,
            color = (i % 3 == 0) and {1.0, 0.96, 1.0} or e.glow,
        })
    end

    for i = 1, 5 + e.kind * 2 do
        local a = baseA + (math.random() - 0.5) * 2.4
        local spd = 110 + math.random() * 210
        table.insert(self.shards, {
            x = e.x + (math.random() - 0.5) * 16, y = e.y - 16,
            z = 16 + math.random() * 14,
            vx = math.cos(a) * spd, vy = math.sin(a) * spd,
            vz = 140 + math.random() * 160,
            rot = math.random() * math.pi * 2,
            vrot = (math.random() - 0.5) * 22,
            size = 5 + math.random() * 5,
            color = e.splat,
            eye = (i == 1),
        })
    end

    local bScale = 0.85 + e.kind * 0.25
    local puffs = 6 + e.kind * 2
    for i = 1, puffs do
        local a = (i / puffs) * math.pi * 2 + (math.random() - 0.5) * 0.45
        local spd = (55 + math.random() * 145) * bScale
        table.insert(self.blasts, {
            x = e.x + math.cos(a) * 6, y = e.y - 18 + math.sin(a) * 6,
            vx = math.cos(a) * spd, vy = math.sin(a) * spd * 0.85,
            r = (14 + math.random() * 13) * bScale,
            life = 0.26 + math.random() * 0.16, maxLife = 0.42,
            hot = (i % 2 == 1), color = e.glow,
        })
    end

    table.insert(self.flashes, {
        x = e.x, y = e.y - 20, r = 44 + e.kind * 16,
        rot = math.random() * math.pi,
        life = 0.16, maxLife = 0.16, color = e.glow,
    })

    table.insert(self.rings, {
        x = e.x, y = e.y - 18, r = 10, maxR = 68 + e.hitRadius * 1.3,
        life = 0.26, maxLife = 0.26, color = {1.0, 0.96, 1.0}, width = 5.0,
    })
    table.insert(self.rings, {
        x = e.x, y = e.y - 18, r = 14, maxR = 94 + e.hitRadius * 1.7,
        life = 0.36, maxLife = 0.36, color = e.glow, width = 3.6,
    })
    return true, e.kind
end

function enemies:updateEffects(dt)
    for i = #self.particles, 1, -1 do
        local p = self.particles[i]
        p.life = p.life - dt
        if p.life <= 0 then
            table.remove(self.particles, i)
        else
            p.prevX, p.prevY = p.x, p.y
            p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
            local d = math.exp(-7 * dt)
            p.vx, p.vy = p.vx * d, p.vy * d
        end
    end

    for i = #self.shards, 1, -1 do
        local s = self.shards[i]
        s.x, s.y, s.z = s.x + s.vx * dt, s.y + s.vy * dt, s.z + s.vz * dt
        s.vz = s.vz - 760 * dt
        s.rot = s.rot + s.vrot * dt
        if s.z <= 0 then
            table.remove(self.shards, i)
        end
    end

    for i = #self.blasts, 1, -1 do
        local bl = self.blasts[i]
        bl.life = bl.life - dt
        if bl.life <= 0 then
            table.remove(self.blasts, i)
        else
            bl.x, bl.y = bl.x + bl.vx * dt, bl.y + bl.vy * dt
            local d = math.exp(-7.5 * dt)
            bl.vx, bl.vy = bl.vx * d, bl.vy * d
        end
    end

    for i = #self.flashes, 1, -1 do
        self.flashes[i].life = self.flashes[i].life - dt
        if self.flashes[i].life <= 0 then
            table.remove(self.flashes, i)
        end
    end

    for i = #self.rings, 1, -1 do
        local r = self.rings[i]
        r.life = r.life - dt
        if r.life <= 0 then
            table.remove(self.rings, i)
        else
            local t = 1 - r.life / r.maxLife
            r.r = lerp(8, r.maxR, 1 - (1 - t) * (1 - t))
        end
    end

    for i = #self.shots, 1, -1 do
        local s = self.shots[i]
        s.life = s.life - dt
        s.prevX, s.prevY = s.x, s.y
        s.x, s.y = s.x + s.vx * dt, s.y + s.vy * dt
        if s.life <= 0 or s.x < 40 or s.x > WORLD_W - 40 or s.y < 40 or s.y > WORLD_H - 40 then
            table.remove(self.shots, i)
        end
    end
end

function enemies:update(dt, targetX, targetY)
    for idx, e in ipairs(self.list) do
        local dx, dy = targetX - e.x, targetY - e.y
        local dist = math.sqrt(dx * dx + dy * dy)

        local moveX, moveY, wantMove = 0, 0, false
        if e.kind == 2 then
            if dist > 330 then
                moveX, moveY, wantMove = dx / dist, dy / dist, true
            elseif dist < 210 and dist > 0.01 then
                moveX, moveY, wantMove = -dx / dist, -dy / dist, true
            end

            e.fireCooldown = e.fireCooldown - dt
            e.chargeGlow = (e.fireCooldown <= 0.45 and dist < 560) and clamp((0.45 - e.fireCooldown) / 0.45, 0, 1) or 0
            if e.fireCooldown <= 0 and dist < 560 and dist > 0.01 then
                e.fireCooldown = 2.0 + math.random() * 0.9
                e.chargeGlow = 0
                e.squashX, e.squashY = 0.78, 1.26
                local aim = math.atan2((targetY - 18) - (e.y - 26), targetX - e.x)
                table.insert(self.shots, {
                    x = e.x + math.cos(aim) * 18, y = e.y - 26 + math.sin(aim) * 18,
                    prevX = e.x, prevY = e.y - 26,
                    vx = math.cos(aim) * 380, vy = math.sin(aim) * 380,
                    damage = e.contactDmg, life = 2.4, r = 8.5,
                })
            end
        elseif dist > 42 then
            moveX, moveY, wantMove = dx / dist, dy / dist, true
        end

        local sepX, sepY = 0, 0
        for j, other in ipairs(self.list) do
            if j ~= idx then
                local ox, oy = e.x - other.x, e.y - other.y
                local d2 = ox * ox + oy * oy
                local minD = e.hitRadius + other.hitRadius
                if d2 < minD * minD and d2 > 0.01 then
                    local d = math.sqrt(d2)
                    local push = (minD - d) / minD * 1.4
                    sepX, sepY = sepX + (ox / d) * push, sepY + (oy / d) * push
                end
            end
        end

        local sx, sy = moveX + sepX, moveY + sepY
        local slen = math.sqrt(sx * sx + sy * sy)
        local dvx, dvy = 0, 0
        if slen > 0.01 and (wantMove or dist > 42) then
            local m = wantMove and 1 or 0.45
            dvx, dvy = (sx / slen) * e.speed * m, (sy / slen) * e.speed * m
        end

        local blend = 1 - math.exp(-7.5 * dt)
        e.vx, e.vy = lerp(e.vx, dvx, blend), lerp(e.vy, dvy, blend)
        local kbDamp = math.exp(-12 * dt)
        e.kbVx, e.kbVy = e.kbVx * kbDamp, e.kbVy * kbDamp

        e.x = clamp(e.x + (e.vx + e.kbVx) * dt, 100, WORLD_W - 100)
        e.y = clamp(e.y + (e.vy + e.kbVy) * dt, 100, WORLD_H - 100)

        if dx > 8 then e.facing = -1 elseif dx < -8 then e.facing = 1 end
        e.facingVisual = lerp(e.facingVisual, e.facing, 1 - math.exp(-12 * dt))

        local speedRatio = math.min(1, math.sqrt(e.vx * e.vx + e.vy * e.vy) / e.speed)
        e.lean = lerp(e.lean, (e.vx / e.speed) * 0.09, 1 - math.exp(-10 * dt))
        e.idlePhase = e.idlePhase + dt * 3.4
        e.walkPhase = e.walkPhase + dt * (e.freq * (0.5 + speedRatio * 0.65))
        e.hitFlash = math.max(0, e.hitFlash - dt)

        local tx, ty = 1, 1
        if speedRatio > 0.08 then
            local b = math.abs(math.sin(e.walkPhase))
            tx = 1 + (0.5 - b) * 0.18 * speedRatio
            ty = 1 + (b - 0.5) * 0.20 * speedRatio
        else
            local br = math.sin(e.idlePhase)
            tx, ty = 1 + br * 0.045, 1 - br * 0.05
        end

        e.squashVelX = e.squashVelX + ((tx - e.squashX) * 185 - e.squashVelX * 15) * dt
        e.squashVelY = e.squashVelY + ((ty - e.squashY) * 185 - e.squashVelY * 15) * dt
        e.squashX = e.squashX + e.squashVelX * dt
        e.squashY = e.squashY + e.squashVelY * dt
    end

    self:updateEffects(dt)
end

function enemies:drawOne(e, mood)
    local ink = mood.outlineColor
    local speedRatio = math.min(1, math.sqrt(e.vx * e.vx + e.vy * e.vy) / e.speed)
    local lift = (speedRatio > 0.08) and (math.abs(math.sin(e.walkPhase)) * e.bounce * speedRatio) or 0
    local ss = math.max(0.55, 1 - lift * 0.01)

    lg.setColor(ink[1], ink[2], ink[3], 0.34)
    lg.ellipse("fill", e.x, e.y + 2, e.w * e.scale * 0.36 * ss, 8 * ss)

    if e.hitFlash > 0 then
        lg.setColor(1.8, 1.6, 2.0, 1)
    else
        lg.setColor(0.95, 0.96, 1.0, 1)
    end

    lg.draw(
        self.sheet, self.quads[e.kind],
        e.x, e.y - lift, e.lean,
        e.scale * e.squashX * e.facingVisual, e.scale * e.squashY,
        e.w * 0.5, e.h * 0.94
    )

    if e.chargeGlow > 0.05 then
        lg.setBlendMode("add")
        lg.setColor(0.86, 0.42, 1.0, e.chargeGlow * 0.85)
        lg.circle("fill", e.x, e.y - 26 - lift, 8 + e.chargeGlow * 10)
        lg.setColor(1, 0.92, 1, e.chargeGlow)
        lg.circle("fill", e.x, e.y - 26 - lift, 4 + e.chargeGlow * 4)
        lg.setBlendMode("alpha")
    end
end

function enemies:drawEffects()
    for _, bl in ipairs(self.blasts) do
        local t = bl.life / bl.maxLife
        local r = bl.r * (0.35 + 0.85 * math.sin((1 - t) * math.pi * 0.75)) * math.min(1, t * 2.2)
        if r > 0.5 then
            lg.setColor(0.05, 0.04, 0.10, math.min(1, t * 2))
            lg.circle("fill", bl.x, bl.y, r + 2.8)
            if bl.hot and t > 0.45 then
                lg.setColor(1, 0.86, 1, 1)
            elseif bl.hot then
                lg.setColor(bl.color[1], bl.color[2], bl.color[3], 1)
            else
                lg.setColor(0.24, 0.18, 0.38, 1)
            end
            lg.circle("fill", bl.x, bl.y, r)
        end
    end

    for _, s in ipairs(self.shards) do
        lg.push()
        lg.translate(s.x, s.y - s.z)
        lg.rotate(s.rot)
        lg.setColor(0.05, 0.04, 0.10, 1)
        lg.rectangle("fill", -s.size * 0.65, -s.size * 0.45, s.size * 1.3, s.size * 0.9, 2, 2)
        if s.eye then
            lg.setColor(0.92, 0.78, 1.0, 1)
        else
            lg.setColor(s.color[1] * 1.5, s.color[2] * 1.5, s.color[3] * 1.5, 1)
        end
        lg.rectangle("fill", -s.size * 0.45, -s.size * 0.28, s.size * 0.9, s.size * 0.56, 1.5, 1.5)
        lg.pop()
    end

    for _, s in ipairs(self.shots) do
        lg.setBlendMode("add")
        lg.setColor(0.84, 0.32, 1.0, 0.72)
        lg.setLineWidth(s.r * 1.3)
        lg.line(s.prevX, s.prevY, s.x, s.y)
        lg.circle("fill", s.x, s.y, s.r * 1.45)
        lg.setBlendMode("alpha")
        lg.setColor(0.05, 0.04, 0.10, 1)
        lg.circle("fill", s.x, s.y, s.r + 2.2)
        lg.setColor(0.88, 0.42, 1.0, 1)
        lg.circle("fill", s.x, s.y, s.r)
        lg.setColor(1, 0.92, 1, 1)
        lg.circle("fill", s.x - 1.5, s.y - 1.5, s.r * 0.45)
    end

    lg.setBlendMode("add")
    for _, fl in ipairs(self.flashes) do
        local a = fl.life / fl.maxLife
        lg.setColor(fl.color[1], fl.color[2], fl.color[3], a * 0.9)
        lg.circle("fill", fl.x, fl.y, fl.r * (1.25 - a * 0.35))
        lg.setColor(1, 0.98, 1, a)
        lg.circle("fill", fl.x, fl.y, fl.r * 0.55 * a)
        lg.push()
        lg.translate(fl.x, fl.y)
        lg.rotate(fl.rot)
        for _ = 1, 4 do
            lg.rotate(math.pi * 0.25)
            lg.ellipse("fill", 0, 0, fl.r * 1.35 * a, fl.r * 0.18 * a)
        end
        lg.pop()
    end
    for _, r in ipairs(self.rings) do
        local a = (r.life / r.maxLife) * 0.85
        lg.setColor(r.color[1], r.color[2], r.color[3], a)
        lg.setLineWidth((r.width or 3.5) * (r.life / r.maxLife))
        lg.circle("line", r.x, r.y, r.r)
    end
    for _, p in ipairs(self.particles) do
        local a = p.life / p.maxLife
        lg.setColor(p.color[1], p.color[2], p.color[3], a * 0.95)
        lg.setLineWidth(p.r * 0.9 * a)
        lg.line(p.prevX, p.prevY, p.x, p.y)
        lg.circle("fill", p.x, p.y, p.r * 0.65 * a)
    end
    lg.setBlendMode("alpha")
end

return enemies
