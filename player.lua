local util = require("util")

local lg = love.graphics
local lk = love.keyboard
local lm = love.mouse
local lerp = util.lerp
local clamp = util.clamp
local outlinedText = util.outlinedText

local WORLD_W = 2400
local WORLD_H = 1600

local player = {}
player.__index = player

local unscaledByWheel = {
    speed = true,
    resistance = true,
}

local function nextXpCost(level)
    return math.floor(10 + (level - 1) * 9 + ((level - 1) ^ 1.35) * 5)
end

function player.new(x, y)
    local sprite = lg.newImage("assets/mc.png")
    sprite:setFilter("linear", "linear")

    local gun = lg.newImage("assets/minigun.png")
    gun:setFilter("linear", "linear")

    local heart = lg.newImage("assets/heart.png")
    heart:setFilter("linear", "linear")

    return setmetatable({
        sprite = sprite,
        w = sprite:getWidth(),
        h = sprite:getHeight(),
        baseScale = 0.074,
        gunSprite = gun,
        gunScale = 0.044,
        gunPivotX = 840,
        gunPivotY = 970,
        muzzleLocalX = 955,
        muzzleLocalY = -50,
        heartSprite = heart,
        heartW = heart:getWidth(),
        heartH = heart:getHeight(),
        hpFont = lg.newFont("assets/fonts/ZeroCool.ttf", 26),
        heatFont = lg.newFont("assets/fonts/ZeroCool.ttf", 16),
        dmgFont = lg.newFont("assets/fonts/ZeroCool.ttf", 24),
        xpFont = lg.newFont("assets/fonts/ZeroCool.ttf", 18),
        lvFont = lg.newFont("assets/fonts/ZeroCool.ttf", 24),
        lvBannerFont = lg.newFont("assets/fonts/ZeroCool.ttf", 44),
        x = x or 1200,
        y = y or 800,
        vx = 0,
        vy = 0,
        hp = 100,
        maxHp = 100,
        trailHp = 100,
        displayHp = 100,
        invulnTimer = 0,
        hitFlashTimer = 0,
        hudShake = 0,
        hudPulse = 0,
        heartBeat = 0,
        walkSpeed = 310,
        runSpeed = 510,
        maxSpeed = 310,
        friction = 14,
        wheelMult = 1.0,
        stats = {
            speed = 1.0,
            resistance = 1.0,
            fireRate = 1.0,
            damage = 1.0,
            bulletSpeed = 1.0,
            hop = 1.0,
            heatCap = 1.0,
            coolRate = 1.0,
            pickupRange = 1.0,
            droneCount = 0,
            droneFireRate = 1.0,
            droneDamage = 1.0,
        },
        facing = 1,
        facingVisual = 1,
        lean = 0,
        idlePhase = 0,
        walkPhase = 0,
        wasMoving = false,
        squashX = 1,
        squashY = 1,
        squashVelX = 0,
        squashVelY = 0,
        hopZ = 0,
        hopVZ = 0,
        grounded = true,
        hopPressed = false,
        aimAngle = 0,
        justFired = false,
        justOverheated = false,
        fireTimer = 0,
        fireInterval = 0.055,
        recoil = 0,
        gunSquashX = 1,
        gunSquashY = 1,
        muzzleFlashTimer = 0,
        muzzleFlashRot = 0,
        shakeX = 0,
        shakeY = 0,
        camShakeX = 0,
        camShakeY = 0,
        camShakeMag = 0,
        puffs = {},
        bullets = {},
        muzzleParticles = {},
        casings = {},
        heatSmoke = {},
        stepTimer = 0,
        heat = 0,
        displayHeat = 0,
        overheated = false,
        coolDelay = 0,
        overheatPulse = 0,
        smokeTimer = 0,
        heatTime = 0,
        level = 1,
        xp = 0,
        xpToNext = 10,
        displayXp = 0,
        xpPulse = 0,
        levelUpTimer = 0,
        levelRings = {},
        dmgNumbers = {},
        lowHpSparks = {},
        lowHpTimer = 0,
    }, player)
end

function player:getStat(name, mult)
    if unscaledByWheel[name] then
        return self.stats[name] or 1
    end
    return (self.stats[name] or 1) * (mult or self.wheelMult or 1)
end

function player:addXp(amount)
    self.xp = self.xp + amount
    self.xpPulse = math.min(1, self.xpPulse + 0.55)
    local leveled = 0
    while self.xp >= self.xpToNext do
        self.xp = self.xp - self.xpToNext
        self.level = self.level + 1
        self.xpToNext = nextXpCost(self.level)
        self.displayXp = 0
        self.xpPulse = 1.4
        self.levelUpTimer = 1.65
        leveled = leveled + 1
        self:impulse(1.32, 0.74)
        table.insert(self.levelRings, {r = 12, maxR = 135, life = 0.5, maxLife = 0.5})
    end
    return leveled
end

function player:takeDamage(amount, kx, ky)
    if self.invulnTimer > 0 then return false end
    local dmg = amount / self:getStat("resistance")
    self.hp = math.max(0, self.hp - dmg)
    self.invulnTimer = 0.72
    self.hitFlashTimer = 0.20
    self.hudShake = 10
    self.hudPulse = 1
    self:impulse(1.36, 0.68)
    self.vx = self.vx + (kx or 0) * 340
    self.vy = self.vy + (ky or 0) * 340

    table.insert(self.dmgNumbers, {
        x = self.x + (math.random() - 0.5) * 20,
        y = self.y - 88,
        vy = -78,
        text = "-" .. math.max(1, math.floor(dmg + 0.5)),
        life = 0.75,
        maxLife = 0.75,
    })
    for _ = 1, 10 do
        local a = math.random() * math.pi * 2
        local spd = 70 + math.random() * 140
        table.insert(self.lowHpSparks, {
            x = self.x + (math.random() - 0.5) * 18,
            y = self.y - 36 + (math.random() - 0.5) * 24,
            vx = math.cos(a) * spd,
            vy = math.sin(a) * spd - 35,
            r = 3 + math.random() * 3.5,
            life = 0.28 + math.random() * 0.22,
            maxLife = 0.5,
        })
    end
    return true
end

function player:getPowerLevel()
    local s = self.stats
    local base = (s.speed + s.fireRate + s.damage + s.bulletSpeed + s.hop + s.heatCap + s.coolRate) / 7
    return base + s.droneCount * 0.12 * s.droneFireRate * s.droneDamage
end

function player:impulse(sx, sy)
    self.squashX, self.squashY = sx, sy
end

function player:spawnPuff(count, spread)
    for _ = 1, count do
        local a = math.random() * math.pi * 2
        local spd = 18 + math.random() * spread
        table.insert(self.puffs, {
            x = self.x + (math.random() - 0.5) * 14,
            y = self.y + (math.random() - 0.5) * 6,
            vx = math.cos(a) * spd,
            vy = math.sin(a) * spd * 0.6 - 8,
            r = 4 + math.random() * 4,
            life = 0.35 + math.random() * 0.2,
            maxLife = 0.55,
        })
    end
end

function player:getGunAnchor()
    local flipSign = self.facingVisual >= 0 and 1 or -1
    return self.x + flipSign * 8, self.y - self:getBounceOffset() - 28
end

function player:getMuzzlePos()
    local gx, gy = self:getGunAnchor()
    local ca, sa = math.cos(self.aimAngle), math.sin(self.aimAngle)
    local fy = (ca < 0) and -1 or 1
    local lx = (self.muzzleLocalX - self.recoil * 140) * self.gunScale
    local ly = self.muzzleLocalY * self.gunScale * fy
    return gx + ca * lx - sa * ly, gy + sa * lx + ca * ly, gx, gy, ca, sa, fy
end

function player:fireBullet()
    local mx, my, gx, gy, ca, sa, fy = self:getMuzzlePos()
    local angle = self.aimAngle + (math.random() - 0.5) * 0.11
    local spd = (1650 + math.random() * 140) * (0.75 + 0.25 * self:getStat("bulletSpeed"))

    table.insert(self.bullets, {
        x = mx, y = my, prevX = mx, prevY = my,
        vx = math.cos(angle) * spd, vy = math.sin(angle) * spd,
        life = 0.85,
        damage = self:getStat("damage"),
        size = (5.5 + math.random() * 2) * (0.85 + 0.15 * self.wheelMult),
    })

    for i = 1, 5 do
        local pa = self.aimAngle + (math.random() - 0.5) * 0.72
        local pspd = 180 + math.random() * 340
        table.insert(self.muzzleParticles, {
            x = mx, y = my,
            vx = math.cos(pa) * pspd, vy = math.sin(pa) * pspd,
            r = 2.2 + math.random() * 3,
            life = 0.10 + math.random() * 0.12, maxLife = 0.22,
            kind = (i <= 3) and "spark" or "smoke",
        })
    end

    local ea = self.aimAngle - fy * (math.pi * 0.55 + (math.random() - 0.5) * 0.35)
    local espd = 110 + math.random() * 80
    table.insert(self.casings, {
        x = gx + ca * 10, y = gy + sa * 10,
        vx = math.cos(ea) * espd, vy = math.sin(ea) * espd - 65,
        z = 22, vz = 95 + math.random() * 55,
        rot = math.random() * math.pi * 2, vrot = (math.random() - 0.5) * 26,
        life = 0.75, maxLife = 0.75,
    })

    self.recoil = math.min(1.35, self.recoil + 0.85)
    self.gunSquashX, self.gunSquashY = 0.85, 1.18
    self.muzzleFlashTimer = 0.045
    self.muzzleFlashRot = math.random() * math.pi * 2
    self.camShakeMag = math.min(6.5, self.camShakeMag + 3.2)
    self.justFired = true
    self.vx, self.vy = self.vx - ca * 22, self.vy - sa * 22

    self.coolDelay = 0.22
    self.heat = math.min(1, self.heat + 0.021 / self:getStat("heatCap"))
    if self.heat >= 1 and not self.overheated then
        self.overheated = true
        self.justOverheated = true
        self.overheatPulse = 1
        self.camShakeMag = math.max(self.camShakeMag, 5.5)
        for i = 1, 14 do
            local a = self.aimAngle + (math.random() - 0.5) * 1.4
            local sspd = 35 + math.random() * 95
            table.insert(self.heatSmoke, {
                x = mx + (math.random() - 0.5) * 10, y = my + (math.random() - 0.5) * 10,
                vx = math.cos(a) * sspd, vy = math.sin(a) * sspd - 45,
                r = 5 + math.random() * 6,
                life = 0.45 + math.random() * 0.35, maxLife = 0.8,
                ember = (i <= 5),
            })
        end
    end
end

function player:update(dt, mouseWorldX, mouseWorldY, wheelMult)
    self.wheelMult = wheelMult or 1
    self.justFired = false
    self.justOverheated = false
    self.invulnTimer = math.max(0, self.invulnTimer - dt)
    self.hitFlashTimer = math.max(0, self.hitFlashTimer - dt)
    self.hudShake = self.hudShake * math.exp(-16 * dt)
    self.hudPulse = self.hudPulse * math.exp(-10 * dt)
    self.displayHp = lerp(self.displayHp, self.hp, 1 - math.exp(-16 * dt))
    self.trailHp = (self.trailHp > self.hp) and lerp(self.trailHp, self.hp, 1 - math.exp(-3.6 * dt)) or self.displayHp
    self.heartBeat = self.heartBeat + dt * ((self.hp <= self.maxHp * 0.35) and 9 or 3.6)

    local ix, iy = 0, 0
    if lk.isDown("a", "left") then ix = ix - 1 end
    if lk.isDown("d", "right") then ix = ix + 1 end
    if lk.isDown("w", "up") then iy = iy - 1 end
    if lk.isDown("s", "down") then iy = iy + 1 end

    local running = lk.isDown("lshift", "rshift")
    self.maxSpeed = lerp(self.maxSpeed, (running and self.runSpeed or self.walkSpeed) * self:getStat("speed"), 1 - math.exp(-10 * dt))

    local moving = (ix ~= 0 or iy ~= 0)
    if moving then
        local len = math.sqrt(ix * ix + iy * iy)
        ix, iy = ix / len, iy / len
        local k = 1 - math.exp(-11.5 * dt)
        self.vx = lerp(self.vx, ix * self.maxSpeed, k)
        self.vy = lerp(self.vy, iy * self.maxSpeed, k)
        if ix < -0.1 then self.facing = -1 elseif ix > 0.1 then self.facing = 1 end
    else
        local damp = math.exp(-self.friction * dt)
        self.vx, self.vy = self.vx * damp, self.vy * damp
        if math.abs(self.vx) < 2 then self.vx = 0 end
        if math.abs(self.vy) < 2 then self.vy = 0 end
    end

    if moving ~= self.wasMoving then
        self:impulse(moving and 0.86 or 1.14, moving and 1.16 or 0.88)
    end
    self.wasMoving = moving

    local hopDown = lk.isDown("space")
    if hopDown and not self.hopPressed and self.grounded then
        self.grounded = false
        self.hopVZ = 270 * (0.8 + 0.2 * self:getStat("hop"))
        self:impulse(0.80, 1.24)
        self:spawnPuff(6, 48)
        if moving then
            self.vx = self.vx + ix * 95 * self:getStat("speed")
            self.vy = self.vy + iy * 95 * self:getStat("speed")
        end
    end
    self.hopPressed = hopDown

    if not self.grounded then
        self.hopZ = self.hopZ + self.hopVZ * dt
        self.hopVZ = self.hopVZ - 1100 * dt
        if self.hopZ <= 0 then
            self.hopZ, self.hopVZ, self.grounded = 0, 0, true
            self:impulse(1.26, 0.76)
            self:spawnPuff(7, 55)
        end
    end

    self.x = clamp(self.x + self.vx * dt, 120, WORLD_W - 120)
    self.y = clamp(self.y + self.vy * dt, 120, WORLD_H - 120)

    local gx, gy = self:getGunAnchor()
    if mouseWorldX and mouseWorldY then
        self.aimAngle = math.atan2(mouseWorldY - gy, mouseWorldX - gx)
    end

    local firing = lm.isDown(1) and not self.overheated
    if firing then
        if math.cos(self.aimAngle) < -0.05 then self.facing = -1 elseif math.cos(self.aimAngle) > 0.05 then self.facing = 1 end
        self.fireTimer = self.fireTimer - dt
        if self.fireTimer <= 0 then
            self.fireTimer = self.fireInterval / self:getStat("fireRate")
            self:fireBullet()
        end
    else
        self.fireTimer = math.max(0, self.fireTimer - dt)
        if self.coolDelay > 0 and not self.overheated then
            self.coolDelay = self.coolDelay - dt
        else
            local coolRate = (self.overheated and 0.36 or 0.34) * self:getStat("coolRate")
            self.heat = math.max(0, self.heat - coolRate * dt)
            if self.overheated and self.heat <= 0 then
                self.overheated = false
                self.overheatPulse = 0.65
            end
        end
    end

    self.heatTime = self.heatTime + dt
    self.overheatPulse = self.overheatPulse * math.exp(-8 * dt)
    self.displayHeat = lerp(self.displayHeat, self.heat, 1 - math.exp(-18 * dt))
    self.xpPulse = self.xpPulse * math.exp(-9 * dt)
    self.displayXp = lerp(self.displayXp, self.xp, 1 - math.exp(-14 * dt))
    self.levelUpTimer = math.max(0, self.levelUpTimer - dt)

    if self.heat > 0.42 or self.overheated then
        self.smokeTimer = self.smokeTimer - dt
        if self.smokeTimer <= 0 then
            self.smokeTimer = self.overheated and 0.032 or (0.11 - self.heat * 0.07)
            local mx, my = self:getMuzzlePos()
            table.insert(self.heatSmoke, {
                x = mx + (math.random() - 0.5) * 8, y = my + (math.random() - 0.5) * 8,
                vx = (math.random() - 0.5) * 28, vy = -38 - math.random() * 35,
                r = 3.5 + math.random() * 4.5,
                life = 0.40 + math.random() * 0.30, maxLife = 0.70,
                ember = self.overheated and math.random() < 0.35,
            })
        end
    end

    self.recoil = self.recoil * math.exp(-22 * dt)
    self.gunSquashX = lerp(self.gunSquashX, 1, 1 - math.exp(-20 * dt))
    self.gunSquashY = lerp(self.gunSquashY, 1, 1 - math.exp(-20 * dt))
    self.muzzleFlashTimer = math.max(0, self.muzzleFlashTimer - dt)
    self.camShakeMag = self.camShakeMag * math.exp(-18 * dt)

    if firing or self.recoil > 0.08 then
        local amp = 2.6 + self.recoil * 2.4
        self.shakeX, self.shakeY = (math.random() - 0.5) * 2 * amp, (math.random() - 0.5) * 2 * amp
    else
        self.shakeX, self.shakeY = 0, 0
    end
    self.camShakeX = (math.random() - 0.5) * 2 * self.camShakeMag
    self.camShakeY = (math.random() - 0.5) * 2 * self.camShakeMag

    local speedRatio = math.min(1.45, math.sqrt(self.vx * self.vx + self.vy * self.vy) / self.walkSpeed)
    self.facingVisual = lerp(self.facingVisual, self.facing, 1 - math.exp(-16 * dt))
    self.lean = lerp(self.lean, (self.vx / self.runSpeed) * 0.11, 1 - math.exp(-12 * dt))
    self.idlePhase = self.idlePhase + dt * 3.4
    self.walkPhase = self.walkPhase + dt * (8.5 + speedRatio * 7.2)

    local tx, ty = 1, 1
    if not self.grounded then
        local av = clamp(self.hopVZ / 270, -1, 1)
        tx, ty = 1 - math.abs(av) * 0.14, 1 + math.abs(av) * 0.16
    elseif speedRatio > 0.08 then
        local b = math.abs(math.sin(self.walkPhase))
        tx, ty = 1 + (0.5 - b) * 0.16 * speedRatio, 1 + (b - 0.5) * 0.18 * speedRatio
        self.stepTimer = self.stepTimer - dt
        if self.stepTimer <= 0 then
            self.stepTimer = running and 0.13 or 0.21
            self:spawnPuff(running and 3 or 2, running and 34 or 24)
        end
    else
        local br = math.sin(self.idlePhase)
        tx, ty = 1 + br * 0.042, 1 - br * 0.048
    end

    self.squashVelX = self.squashVelX + ((tx - self.squashX) * 190 - self.squashVelX * 16) * dt
    self.squashVelY = self.squashVelY + ((ty - self.squashY) * 190 - self.squashVelY * 16) * dt
    self.squashX, self.squashY = self.squashX + self.squashVelX * dt, self.squashY + self.squashVelY * dt

    for i = #self.heatSmoke, 1, -1 do
        local hs = self.heatSmoke[i]
        hs.life = hs.life - dt
        if hs.life <= 0 then
            table.remove(self.heatSmoke, i)
        else
            hs.x, hs.y = hs.x + hs.vx * dt, hs.y + hs.vy * dt
            hs.vx = hs.vx * math.exp(-3 * dt)
        end
    end

    for i = #self.puffs, 1, -1 do
        local p = self.puffs[i]
        p.life = p.life - dt
        if p.life <= 0 then
            table.remove(self.puffs, i)
        else
            p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
            local d = math.exp(-5 * dt)
            p.vx, p.vy = p.vx * d, p.vy * d
        end
    end

    for i = #self.bullets, 1, -1 do
        local b = self.bullets[i]
        b.life = b.life - dt
        b.prevX, b.prevY = b.x, b.y
        b.x, b.y = b.x + b.vx * dt, b.y + b.vy * dt
        if b.life <= 0 or b.x < 0 or b.x > WORLD_W or b.y < 0 or b.y > WORLD_H then
            table.remove(self.bullets, i)
        end
    end

    for i = #self.muzzleParticles, 1, -1 do
        local mp = self.muzzleParticles[i]
        mp.life = mp.life - dt
        if mp.life <= 0 then
            table.remove(self.muzzleParticles, i)
        else
            mp.x, mp.y = mp.x + mp.vx * dt, mp.y + mp.vy * dt
            local d = math.exp(-9 * dt)
            mp.vx, mp.vy = mp.vx * d, mp.vy * d
        end
    end

    for i = #self.casings, 1, -1 do
        local c = self.casings[i]
        c.life = c.life - dt
        if c.life <= 0 then
            table.remove(self.casings, i)
        else
            c.x, c.y, c.z = c.x + c.vx * dt, c.y + c.vy * dt, c.z + c.vz * dt
            c.vz = c.vz - 520 * dt
            if c.z < 0 then
                c.z, c.vz = 0, -c.vz * 0.45
                c.vx, c.vy = c.vx * 0.65, c.vy * 0.65
            end
            c.rot = c.rot + c.vrot * dt
        end
    end

    for i = #self.levelRings, 1, -1 do
        local lr = self.levelRings[i]
        lr.life = lr.life - dt
        if lr.life <= 0 then
            table.remove(self.levelRings, i)
        else
            local t = 1 - lr.life / lr.maxLife
            lr.r = lerp(12, lr.maxR, 1 - (1 - t) * (1 - t))
        end
    end

    for i = #self.dmgNumbers, 1, -1 do
        local dn = self.dmgNumbers[i]
        dn.life = dn.life - dt
        if dn.life <= 0 then
            table.remove(self.dmgNumbers, i)
        else
            dn.y = dn.y + dn.vy * dt
            dn.vy = dn.vy * math.exp(-4.5 * dt)
        end
    end

    local hpFrac = self.hp / math.max(1, self.maxHp)
    if hpFrac < 0.55 then
        self.lowHpTimer = self.lowHpTimer - dt
        if self.lowHpTimer <= 0 then
            self.lowHpTimer = (hpFrac <= 0.30) and 0.08 or 0.18
            table.insert(self.lowHpSparks, {
                x = self.x + (math.random() - 0.5) * 34,
                y = self.y - 24 + (math.random() - 0.5) * 30,
                vx = (math.random() - 0.5) * 20, vy = -42 - math.random() * 28,
                r = 2.4 + math.random() * 2.4,
                life = 0.35 + math.random() * 0.25, maxLife = 0.60,
            })
        end
    end

    for i = #self.lowHpSparks, 1, -1 do
        local ls = self.lowHpSparks[i]
        ls.life = ls.life - dt
        if ls.life <= 0 then
            table.remove(self.lowHpSparks, i)
        else
            ls.x, ls.y = ls.x + ls.vx * dt, ls.y + ls.vy * dt
            ls.vx = ls.vx * math.exp(-4 * dt)
        end
    end
end

function player:getBounceOffset()
    local sr = math.min(1, math.sqrt(self.vx * self.vx + self.vy * self.vy) / self.walkSpeed)
    local walkBounce = (self.grounded and sr > 0.08) and (math.abs(math.sin(self.walkPhase)) * 7.5 * sr) or 0
    return self.hopZ + walkBounce
end

function player:getSpeedRatio()
    return math.min(1.45, math.sqrt(self.vx * self.vx + self.vy * self.vy) / self.walkSpeed)
end

function player:getCamShake()
    return self.camShakeX, self.camShakeY
end

function player:drawProjectiles(mood)
    local ink = mood.outlineColor

    for _, c in ipairs(self.casings) do
        local a = math.min(1, (c.life / c.maxLife) * 2.2)
        lg.push()
        lg.translate(c.x, c.y - c.z)
        lg.rotate(c.rot)
        lg.setColor(ink[1], ink[2], ink[3], a)
        lg.rectangle("fill", -4, -2.2, 8, 4.4, 1.5, 1.5)
        lg.setColor(0.86, 0.35, 1.0, a)
        lg.rectangle("fill", -3, -1.3, 6, 2.6, 1, 1)
        lg.pop()
    end

    for _, b in ipairs(self.bullets) do
        lg.setColor(0.86, 0.38, 1.0, 0.35)
        lg.setLineWidth(b.size * 1.4)
        lg.line(b.prevX, b.prevY, b.x, b.y)

        local mx, my = b.prevX * 0.45 + b.x * 0.55, b.prevY * 0.45 + b.y * 0.55
        lg.setColor(ink[1], ink[2], ink[3], 1)
        lg.setLineWidth(b.size * 1.1)
        lg.line(mx, my, b.x, b.y)

        lg.setColor(0.95, 0.62, 1.0, 1)
        lg.setLineWidth(b.size * 0.72)
        lg.line(mx, my, b.x, b.y)

        lg.setColor(1, 0.98, 1, 1)
        lg.circle("fill", b.x, b.y, b.size * 0.45)
    end

    for _, mp in ipairs(self.muzzleParticles) do
        local t = mp.life / mp.maxLife
        if mp.kind == "spark" then
            lg.setColor(1.0, 0.78, 0.98, t)
            lg.circle("fill", mp.x, mp.y, mp.r * (0.4 + 0.8 * t))
        else
            lg.setColor(0.88, 0.82, 0.98, t * 0.48)
            lg.circle("fill", mp.x, mp.y, mp.r * (1.8 - t * 0.8))
        end
    end
end

function player:draw(mood)
    local ink = mood.outlineColor
    for _, p in ipairs(self.puffs) do
        lg.setColor(0.80, 0.92, 0.96, (p.life / p.maxLife) * 0.48)
        lg.circle("fill", p.x, p.y, p.r * (0.6 + 0.5 * (1 - p.life / p.maxLife)))
    end

    local lift = self:getBounceOffset()
    local ss = math.max(0.55, 1 - lift * 0.008)
    lg.setColor(ink[1], ink[2], ink[3], 0.34)
    lg.ellipse("fill", self.x, self.y + 2, 24 * ss, 9 * ss)

    if #self.levelRings > 0 then
        lg.setBlendMode("add")
        for _, lr in ipairs(self.levelRings) do
            local a = lr.life / lr.maxLife
            lg.setColor(0.45, 0.96, 1.0, a * 0.85)
            lg.setLineWidth(6 * a)
            lg.circle("line", self.x, self.y - 24, lr.r)
            lg.setColor(1.0, 0.92, 0.55, a * 0.75)
            lg.setLineWidth(3 * a)
            lg.circle("line", self.x, self.y - 24, lr.r * 0.75)
        end
        lg.setBlendMode("alpha")
    end

    local hpFrac = self.hp / math.max(1, self.maxHp)
    if self.hitFlashTimer > 0 then
        lg.setColor(2.0, 0.75, 0.85, 1)
    elseif self.invulnTimer > 0 and math.floor(self.invulnTimer * 18) % 2 == 0 then
        lg.setColor(1.0, 0.55, 0.65, 0.60)
    elseif hpFrac <= 0.35 then
        local warn = 0.5 + 0.5 * math.sin(self.heartBeat * 1.4)
        lg.setColor(0.98, 0.72 + 0.18 * (1 - warn), 0.78 + 0.20 * (1 - warn), 1)
    else
        lg.setColor(0.88, 0.91, 1.0, 1)
    end

    lg.draw(
        self.sprite,
        self.x + self.shakeX, self.y - lift + self.shakeY, self.lean,
        self.baseScale * self.squashX * self.facingVisual, self.baseScale * self.squashY,
        self.w * 0.5, self.h * 0.95
    )

    local mx, my, gx, gy, ca, sa, fy = self:getMuzzlePos()
    local kick = self.recoil * 7.5
    local hot = math.max(0, (self.heat - 0.35) / 0.65)
    lg.setColor(0.95 + hot * 0.45, 0.96 - hot * 0.36, 1.0 - hot * 0.45, 1)
    lg.draw(
        self.gunSprite,
        gx - ca * kick + self.shakeX * 1.35, gy - sa * kick + self.shakeY * 1.35,
        self.aimAngle,
        self.gunScale * self.gunSquashX, self.gunScale * self.gunSquashY * fy,
        self.gunPivotX, self.gunPivotY
    )

    for _, hs in ipairs(self.heatSmoke) do
        local t = hs.life / hs.maxLife
        if hs.ember then
            lg.setBlendMode("add")
            lg.setColor(1.0, 0.45, 0.25, t)
            lg.circle("fill", hs.x, hs.y, hs.r * 0.65 * t)
            lg.setBlendMode("alpha")
        else
            lg.setColor(0.86, 0.88, 0.98, t * 0.45)
            lg.circle("fill", hs.x, hs.y, hs.r * (1.6 - t * 0.6))
        end
    end

    if self.muzzleFlashTimer > 0 then
        lg.push()
        lg.translate(mx, my)
        lg.rotate(self.aimAngle + (self.muzzleFlashRot - math.pi) * 0.15)
        lg.setBlendMode("add")
        lg.setColor(0.90, 0.42, 1.0, 0.85)
        lg.ellipse("fill", 8, 0, 18, 9)
        lg.ellipse("fill", 2, 0, 7, 15)
        lg.setColor(1, 0.96, 1, 1)
        lg.ellipse("fill", 5, 0, 11, 5)
        lg.setBlendMode("alpha")
        lg.pop()
    end

    self:drawProjectiles(mood)

    for _, ls in ipairs(self.lowHpSparks) do
        local a = ls.life / ls.maxLife
        lg.setBlendMode("add")
        lg.setColor(1.0, 0.28, 0.42, a * 0.85)
        lg.circle("fill", ls.x, ls.y, ls.r * a)
        lg.setBlendMode("alpha")
    end

    for _, dn in ipairs(self.dmgNumbers) do
        local a = math.min(1, (dn.life / dn.maxLife) * 1.8)
        outlinedText(self.dmgFont, dn.text, dn.x, dn.y, 1.0, 0.34, 0.46, a, 2)
    end
end

-- hearth bar
function player:drawHearthBar()
    local bx = 36 + (math.random() - 0.5) * 2 * self.hudShake
    local by = 30 + (math.random() - 0.5) * 2 * self.hudShake
    local barW, barH = 355, 34
    local hpRatio = clamp(self.displayHp / self.maxHp, 0, 1)
    local trailRatio = clamp(self.trailHp / self.maxHp, 0, 1)
    local low = self.hp <= self.maxHp * 0.35

    lg.push()
    lg.translate(bx, by)
    local pop = 1 + self.hudPulse * 0.06
    lg.scale(pop, pop)

    local barX, barY = 42, 10
    lg.setColor(0.05, 0.05, 0.11, 1)
    lg.rectangle("fill", barX - 5, barY - 5, barW + 10, barH + 10, 14, 14)
    lg.setColor(0.11, 0.13, 0.22, 1)
    lg.rectangle("fill", barX, barY, barW, barH, 11, 11)

    if trailRatio > 0.005 then
        lg.setColor(1.0, 0.90, 0.95, 0.92)
        lg.rectangle("fill", barX, barY, barW * trailRatio, barH, 11, 11)
    end

    if hpRatio > 0.005 then
        local fillW = math.max(14, barW * hpRatio)
        lg.setColor(low and 1.0 or 0.98, low and 0.28 or 0.44, low and 0.38 or 0.74, 1)
        lg.rectangle("fill", barX, barY, fillW, barH, 11, 11)
        lg.setColor(1.0, 0.78, 0.90, 0.55)
        lg.rectangle("fill", barX + 5, barY + 4, math.max(4, fillW - 10), 8, 4, 4)
    end

    lg.setColor(0.05, 0.05, 0.11, 0.45)
    lg.setLineWidth(2.2)
    for i = 1, 4 do
        local nx = barX + (barW * i) / 5
        lg.line(nx, barY + 3, nx, barY + barH - 3)
    end

    local lub = math.max(0, math.sin(self.heartBeat)) ^ 6
    local dub = (math.max(0, math.sin(self.heartBeat - 0.55)) ^ 8) * 0.6
    local hScale = 0.345 * (1 + (lub + dub) * (low and 0.22 or 0.12) + self.hudPulse * 0.14)
    lg.setColor(1, 1, 1, 1)
    lg.draw(self.heartSprite, 30, barY + barH * 0.5, 0, hScale, hScale, self.heartW * 0.5, self.heartH * 0.5)

    local hpText = string.format("%d/%d", math.ceil(self.hp), self.maxHp)
    lg.setFont(self.hpFont)
    local tw, th = self.hpFont:getWidth(hpText), self.hpFont:getHeight()
    local tx, ty = barX + barW - 14, barY + barH * 0.5
    lg.setColor(0.05, 0.05, 0.11, 0.95)
    lg.print(hpText, tx + 2, ty + 2, 0, 1, 1, tw, th * 0.5)
    lg.setColor(1, 0.96, 1, 1)
    lg.print(hpText, tx, ty, 0, 1, 1, tw, th * 0.5)

    local heatW, heatH = 276, 16
    local heatRatio = clamp(self.displayHeat, 0, 1)
    local hShake = self.overheated and math.sin(self.heatTime * 48) * 2.2 or 0

    lg.push()
    lg.translate(barX + 6 + hShake, barY + barH + 16)
    lg.setColor(0.05, 0.05, 0.11, 1)
    lg.rectangle("fill", -3, -3, heatW + 6, heatH + 6, 9, 9)
    lg.setColor(0.10, 0.11, 0.20, 1)
    lg.rectangle("fill", 0, 0, heatW, heatH, 7, 7)

    if heatRatio > 0.008 then
        local fillW = math.max(10, heatW * heatRatio)
        local hr, hg, hb
        if self.overheated or heatRatio > 0.75 then
            local blink = self.overheated and (0.75 + 0.25 * math.sin(self.heatTime * 22)) or 1
            hr, hg, hb = blink, 0.24 * blink, 0.34 * blink
        elseif heatRatio > 0.40 then
            local t = (heatRatio - 0.40) / 0.35
            hr, hg, hb = lerp(0.86, 1, t), lerp(0.52, 0.72, t), lerp(0.98, 0.26, t)
        else
            local t = heatRatio / 0.40
            hr, hg, hb = lerp(0.42, 0.86, t), lerp(0.82, 0.52, t), lerp(1, 0.98, t)
        end
        lg.setColor(hr, hg, hb, 1)
        lg.rectangle("fill", 0, 0, fillW, heatH, 7, 7)
        lg.setColor(1.0, 0.92, 0.96, 0.50)
        lg.rectangle("fill", 3, 2, math.max(4, fillW - 6), 4, 2, 2)
    end

    local hLabel = self.overheated and "OVERHEAT!" or "OVERHEAT"
    lg.setFont(self.heatFont)
    local hh = self.heatFont:getHeight()
    local lx, ly = heatW + 10, heatH * 0.5
    lg.setColor(0.05, 0.05, 0.11, 0.95)
    lg.print(hLabel, lx + 1.5, ly + 1.5, 0, 1, 1, 0, hh * 0.5)
    if self.overheated then
        local fl = 0.7 + 0.3 * math.sin(self.heatTime * 20)
        lg.setColor(1, 0.34 * fl, 0.42 * fl, 1)
    elseif heatRatio > 0.72 then
        lg.setColor(1.0, 0.72, 0.36, 1)
    else
        lg.setColor(0.76, 0.86, 1.0, 0.90)
    end
    lg.print(hLabel, lx, ly, 0, 1, 1, 0, hh * 0.5)
    lg.pop()
    lg.pop()
end

function player:drawXpBar(w, h)
    local barW = math.min(540, w - 380)
    local barH = 18
    local bx, by = w * 0.5 - barW * 0.5, h - 40
    local ratio = clamp(self.displayXp / math.max(1, self.xpToNext), 0, 1)

    lg.push()
    lg.translate(w * 0.5, by + barH * 0.5)
    lg.scale(1 + self.xpPulse * 0.02, 1 + math.min(0.14, self.xpPulse * 0.05))
    lg.translate(-w * 0.5, -(by + barH * 0.5))

    lg.setColor(0.05, 0.05, 0.11, 1)
    lg.rectangle("fill", bx - 4, by - 4, barW + 8, barH + 8, 11, 11)
    lg.setColor(0.09, 0.11, 0.20, 1)
    lg.rectangle("fill", bx, by, barW, barH, 8, 8)

    if ratio > 0.005 then
        local fillW = math.max(12, barW * ratio)
        lg.setColor(lerp(0.28, 0.58, ratio), lerp(0.92, 0.98, ratio), lerp(0.76, 1, ratio), 1)
        lg.rectangle("fill", bx, by, fillW, barH, 8, 8)
        lg.setColor(0.86, 1.0, 0.98, 0.58)
        lg.rectangle("fill", bx + 4, by + 2.5, math.max(4, fillW - 8), 5, 2.5, 2.5)
    end

    lg.setColor(0.05, 0.05, 0.11, 0.42)
    lg.setLineWidth(1.8)
    for i = 1, 9 do
        local nx = bx + (barW * i) / 10
        lg.line(nx, by + 2, nx, by + barH - 2)
    end

    local bScale = 1 + math.min(0.25, self.xpPulse * 0.14)
    lg.push()
    lg.translate(bx - 6, by + barH * 0.5)
    lg.scale(bScale, bScale)
    lg.setColor(0.05, 0.05, 0.11, 1)
    lg.polygon("fill", -26, 0, -14, -20, 14, -20, 26, 0, 14, 20, -14, 20)
    lg.setColor(0.24, 0.86, 0.78, 1)
    lg.polygon("fill", -21, 0, -11, -16, 11, -16, 21, 0, 11, 16, -11, 16)
    outlinedText(self.lvFont, "LV" .. self.level, 0, 0, 1, 0.98, 1, 1, 1.5, 0.76)
    lg.pop()

    local xpTxt = string.format("%d/%d XP", math.floor(self.xp), self.xpToNext)
    lg.setFont(self.xpFont)
    local xw, xh = self.xpFont:getWidth(xpTxt), self.xpFont:getHeight()
    local tx, ty = bx + barW - 10, by + barH * 0.5
    lg.setColor(0.05, 0.05, 0.11, 0.95)
    lg.print(xpTxt, tx + 1.5, ty + 1.5, 0, 1, 1, xw, xh * 0.5)
    lg.setColor(0.95, 1.0, 0.99, 1)
    lg.print(xpTxt, tx, ty, 0, 1, 1, xw, xh * 0.5)

    if self.levelUpTimer > 0 then
        local lt = self.levelUpTimer / 1.65
        local alpha = math.min(1, lt * 3.2) * math.min(1, (1.65 - self.levelUpTimer) / 0.12)
        local sc = 1 + math.max(0, (self.levelUpTimer - 1.45) / 0.2) * 0.45
        outlinedText(self.lvBannerFont, "LEVEL UP!", w * 0.5, by - 36 - (1 - lt) * 28, 0.45, 0.98, 0.88, alpha, 3, sc)
    end

    lg.pop()
end

return player
