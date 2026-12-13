local player = require("player")
local enemies = require("enemies")
local crankWheel = require("crankWheel")
local upgrades = require("upgrades")
local drones = require("drones")
local audio = require("audio")
local menu = require("menu")
local u = require("util")

local lg, lk, lm = love.graphics, love.keyboard, love.mouse
local lerp, clamp, outlinedText = u.lerp, u.clamp, u.outlinedText

local meadow = {}
meadow.__index = meadow

local WORLD_W, WORLD_H = 2400, 1600

local function hash2(x, y)
    local h = math.sin(x * 127.1 + y * 311.7) * 43758.5453123
    return h - math.floor(h)
end

-- ground & cloud shaders
local groundShaderCode = [[
uniform vec2 camPos;
uniform vec2 screenSize;
uniform float camZoom;
uniform float time;
uniform vec3 groundDeep;
uniform vec3 groundMid;
uniform vec3 groundWarm;
uniform vec3 sunHighlight;

float hash(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash(i);
    float b = hash(i + vec2(1.0, 0.0));
    float c = hash(i + vec2(0.0, 1.0));
    float d = hash(i + vec2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec2 worldPos = camPos + (tc - 0.5) * screenSize / camZoom;
    float zone1 = noise(worldPos * 0.0024);
    float zone2 = noise(worldPos * 0.0055 + vec2(7.3, 2.9));
    float patchVal = zone1 * 0.68 + zone2 * 0.32;

    float band1 = smoothstep(0.35, 0.38, patchVal);
    float band2 = smoothstep(0.60, 0.63, patchVal);

    vec3 grass = mix(groundDeep, groundMid, band1);
    grass = mix(grass, groundWarm, band2);

    float spot = noise(worldPos * 0.018);
    float spotMask = smoothstep(0.72, 0.75, spot);
    grass = mix(grass, grass * 1.12, spotMask * 0.65);

    float windBand = sin(worldPos.x * 0.009 + worldPos.y * 0.005 - time * 1.9);
    float gustStep = smoothstep(0.22, 0.72, windBand);
    grass = mix(grass, grass + sunHighlight * 0.06, gustStep);

    return vec4(grass, 1.0);
}
]]

local cloudShaderCode = [[
uniform vec2 camPos;
uniform vec2 screenSize;
uniform float camZoom;
uniform float time;
uniform vec3 shadowColor;
uniform float shadowStrength;

float hash(vec2 p) {
    p = fract(p * vec2(127.1, 311.7));
    p += dot(p, p + 34.5);
    return fract(p.x * p.y);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
        mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
        f.y
    );
}

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec2 worldPos = camPos + (tc - 0.5) * screenSize / camZoom;
    vec2 drift = vec2(time * 20.0, time * 11.0);
    float c = noise((worldPos - drift) * 0.0018);
    float cloud = smoothstep(0.46, 0.72, c) * shadowStrength;
    vec3 mult = mix(vec3(1.0), shadowColor, cloud);
    return vec4(mult, 1.0);
}
]]

local function createWhitePixel()
    local data = love.image.newImageData(1, 1)
    data:setPixel(0, 0, 1, 1, 1, 1)
    local img = lg.newImage(data)
    img:setFilter("linear", "linear")
    return img
end

local function createGlowTex()
    local size = 64
    local data = love.image.newImageData(size, size)
    local half = (size - 1) * 0.5
    data:mapPixel(function(x, y)
        local dx, dy = (x - half) / half, (y - half) / half
        local a = math.max(0, 1 - math.sqrt(dx * dx + dy * dy))
        return 1, 1, 1, a * a
    end)
    local img = lg.newImage(data)
    img:setFilter("linear", "linear")
    return img
end

local function generateFlowers()
    local flowers = {}
    local palettes = {
        {petal = {1.00, 0.88, 0.28}, center = {0.96, 0.54, 0.14}},
        {petal = {0.99, 0.97, 0.90}, center = {0.99, 0.74, 0.18}},
        {petal = {0.56, 0.79, 1.00}, center = {1.00, 0.93, 0.45}},
        {petal = {0.98, 0.46, 0.48}, center = {1.00, 0.90, 0.45}},
        {petal = {0.82, 0.66, 1.00}, center = {1.00, 0.88, 0.38}},
    }

    for i = 1, 105 do
        local cx = 140 + hash2(i, 3.1) * (WORLD_W - 280)
        local cy = 140 + hash2(i, 7.7) * (WORLD_H - 280)
        local style = palettes[1 + (i % #palettes)]
        local count = 3 + math.floor(hash2(i, 13.3) * 6)
        for j = 1, count do
            local a = hash2(i * 19 + j, 5.2) * math.pi * 2
            local d = math.sqrt(hash2(i * 23 + j, 9.4)) * 56
            local fx = cx + math.cos(a) * d
            local fy = cy + math.sin(a) * d
            flowers[#flowers + 1] = {
                x = fx,
                y = fy,
                scale = 0.82 + hash2(fx, fy) * 0.48,
                stem = 12 + hash2(fy, fx) * 8,
                petals = 5 + (j % 2),
                rot = hash2(i + j, 19.1) * math.pi * 2,
                style = style,
            }
        end
    end
    table.sort(flowers, function(a, b) return a.y < b.y end)
    return flowers
end

local function generateMotes()
    local motes = {}
    for i = 1, 140 do
        motes[i] = {
            x = hash2(i, 1.3) * WORLD_W,
            y = hash2(i, 4.7) * WORLD_H,
            size = 2.8 + hash2(i, 8.1) * 4.4,
            speedX = 9 + hash2(i, 11.4) * 15,
            speedY = -3 + (hash2(i, 15.9) - 0.5) * 9,
            phase = hash2(i, 21.2) * math.pi * 2,
            freq = 0.8 + hash2(i, 27.6) * 1.4,
            alpha = 0.45 + hash2(i, 33.8) * 0.52,
            star = (i % 3 == 0)
        }
    end
    return motes
end

local function generateButterflies()
    local butterflies = {}
    local colors = {
        {1.0, 0.94, 0.58},
        {1.0, 0.72, 0.54},
        {0.70, 0.88, 1.0},
        {1.0, 0.80, 0.90},
    }
    for i = 1, 9 do
        local hx = 680 + hash2(i, 51.1) * 1050
        local hy = 460 + hash2(i, 62.7) * 680
        butterflies[i] = {
            x = hx,
            y = hy,
            homeX = hx,
            homeY = hy,
            angle = hash2(i, 73.3) * math.pi * 2,
            speed = 32 + hash2(i, 81.9) * 18,
            flapPhase = hash2(i, 92.4) * 10,
            turnTimer = 0,
            color = colors[1 + (i % #colors)],
            scale = 1.0 + hash2(i, 99.1) * 0.35
        }
    end
    return butterflies
end

function meadow.new()
    local self = setmetatable({}, meadow)
    self.time = 0
    self.whitePixel = createWhitePixel()
    self.glowTex = createGlowTex()
    self.groundShader = lg.newShader(groundShaderCode)
    self.cloudShader = lg.newShader(cloudShaderCode)
    self.flowers = generateFlowers()
    self.motes = generateMotes()
    self.butterflies = generateButterflies()
    self.audio = audio.new()
    self.waveFontBig = lg.newFont("assets/fonts/ZeroCool.ttf", 118)
    self.waveFontSub = lg.newFont("assets/fonts/ZeroCool.ttf", 28)
    self.endTitleFont = lg.newFont("assets/fonts/ZeroCool.ttf", 74)
    self.endStatFont = lg.newFont("assets/fonts/ZeroCool.ttf", 24)
    self.endBtnFont = lg.newFont("assets/fonts/ZeroCool.ttf", 30)
    self:resetRun()
    return self
end

function meadow:resetRun()
    self.player = player.new(1200, 800)
    self.enemies = enemies.new()
    self.wheel = crankWheel.new()
    self.upgrades = upgrades.new()
    self.drones = drones.new()
    self.menu = menu.new()
    self.xpOrbs = {}
    self.camX = 1200
    self.camY = 800
    self.zoom = 1.08
    self.targetZoom = 1.08
    self.hitstopTimer = 0
    self.killStreak = 0
    self.killStreakTimer = 0
    self.killKickX = 0
    self.killKickY = 0
    self.abberationPulse = 0
    self.wave = 0
    self.waveState = "waiting"
    self.waveTimer = 0.55
    self.bannerTime = 0
    self.bannerDuration = 2.15
    self.bannerSpawned = false
    self.bannerShake = 0
    self.bannerSparks = {}
    self.runTime = 0
    self.kills = 0
    self.damageDealt = 0
    self.peakMult = 1.0
    self.upgradesTaken = 0
    self.gameOver = false
    self.deathTime = 0
    self.deathParticles = {}
    self.deathRings = {}
    self.restartMousePressed = false
end

function meadow:triggerDeath()
    self.audio:play("wave", 0.55, 0.72)
    self.gameOver = true
    self.deathTime = 0
    self.restartMousePressed = lm.isDown(1)
    self.bannerShake = 16.0
    self.abberationPulse = 12.0
    self.targetZoom = math.max(self.zoom, 1.42)
    for i = 1, 46 do
        local a = (i / 46) * math.pi * 2 + (math.random() - 0.5) * 0.25
        local spd = 120 + math.random() * 420
        self.deathParticles[#self.deathParticles + 1] = {
            x = self.player.x,
            y = self.player.y - 28,
            prevX = self.player.x,
            prevY = self.player.y - 28,
            vx = math.cos(a) * spd,
            vy = math.sin(a) * spd,
            r = 4 + math.random() * 6,
            life = 0.7 + math.random() * 0.5,
            maxLife = 1.2,
            color = (i % 2 == 0) and {1.0, 0.55, 0.80} or {1.0, 0.94, 1.0}
        }
    end
    self.deathRings[#self.deathRings + 1] = {r = 14, maxR = 260, life = 0.65, maxLife = 0.65, color = {1.0, 0.48, 0.72}}
    self.deathRings[#self.deathRings + 1] = {r = 10, maxR = 170, life = 0.45, maxLife = 0.45, color = {1.0, 0.96, 1.0}}
end

function meadow:adjustZoom(delta)
    self.targetZoom = clamp(self.targetZoom + delta, 0.70, 2.00)
end

function meadow:adjustWheelSectors(delta)
    self.wheel:adjustSectors(delta)
end

function meadow:updateMotes(dt)
    for _, m in ipairs(self.motes) do
        m.x = (m.x + (m.speedX + math.sin(self.time * m.freq + m.phase) * 9) * dt) % WORLD_W
        m.y = (m.y + (m.speedY + math.cos(self.time * m.freq * 0.8 + m.phase) * 7) * dt) % WORLD_H
    end
end

function meadow:updateXpOrbs(dt)
    local pickupRadius = 96 * self.player:getStat("pickupRange")
    for i = #self.xpOrbs, 1, -1 do
        local orb = self.xpOrbs[i]
        if orb.z > 0 or orb.vz > 0 then
            orb.z = orb.z + orb.vz * dt
            orb.vz = orb.vz - 620 * dt
            if orb.z <= 0 then
                orb.z, orb.vz = 0, 0
            end
        end
        orb.vx = orb.vx * math.exp(-7.5 * dt)
        orb.vy = orb.vy * math.exp(-7.5 * dt)

        local dx = self.player.x - orb.x
        local dy = (self.player.y - 12) - orb.y
        local dist = math.sqrt(dx * dx + dy * dy)
        if dist < 34 then
            local leveled = self.player:addXp(orb.xp)
            if leveled > 0 then
                self.audio:play("levelUp", 0.42, 1.04)
            else
                self.audio:play("xp", 0.22, 1.04 + math.random() * 0.16)
            end
            for _ = 1, leveled do
                self.upgrades:queueLevelUp(self.player, self.wheel)
            end
            table.remove(self.xpOrbs, i)
        elseif dist < pickupRadius then
            local k = math.min(1, dt * 14)
            orb.vx = lerp(orb.vx, (dx / dist) * 540, k)
            orb.vy = lerp(orb.vy, (dy / dist) * 540, k)
            orb.x = orb.x + orb.vx * dt
            orb.y = orb.y + orb.vy * dt
        else
            orb.x = clamp(orb.x + orb.vx * dt, 100, WORLD_W - 100)
            orb.y = clamp(orb.y + orb.vy * dt, 100, WORLD_H - 100)
        end
    end
end

function meadow:processProjectiles(list)
    for bi = #list, 1, -1 do
        local b = list[bi]
        local hitEnemy = false
        for ei = #self.enemies.list, 1, -1 do
            local e = self.enemies.list[ei]
            local dx = b.x - e.x
            local dy = b.y - (e.y - 22)
            local r = e.hitRadius + b.size * 0.5
            if dx * dx + dy * dy <= r * r then
                local bLen = math.sqrt(b.vx * b.vx + b.vy * b.vy)
                local bdx = bLen > 0 and (b.vx / bLen) or 1
                local bdy = bLen > 0 and (b.vy / bLen) or 0
                local dmg = b.damage or 1
                self.damageDealt = self.damageDealt + dmg
                local killed, kind = self.enemies:hit(e, bdx, bdy, dmg)
                self.wheel:onDamage(dmg, killed)
                if killed then
                    self.audio:play("explode", 0.34, 0.90 + math.random() * 0.22)
                    self.kills = self.kills + 1
                    table.remove(self.enemies.list, ei)
                    local orbCount = (kind == 3) and 6 or ((kind == 2) and 3 or 2)
                    local orbXp = (kind >= 2) and 2 or 1
                    for oi = 1, orbCount do
                        local oa = math.random() * math.pi * 2
                        local ospd = 90 + math.random() * 140
                        self.xpOrbs[#self.xpOrbs + 1] = {
                            x = e.x,
                            y = e.y - 6,
                            z = 16,
                            vz = 110 + math.random() * 90,
                            vx = math.cos(oa) * ospd,
                            vy = math.sin(oa) * ospd,
                            phase = math.random() * math.pi * 2,
                            xp = (kind == 2 and oi == 3) and 1 or orbXp,
                            r = (kind == 3) and 6.5 or 5.0
                        }
                    end
                    self.killStreak = math.min(12, self.killStreak + 1)
                    self.killStreakTimer = 1.25
                    local heavy = (kind == 3)
                    self.hitstopTimer = heavy and 0.042 or 0.024
                    self.bannerShake = math.max(self.bannerShake, heavy and 7.5 or 3.6)
                    self.killKickX = self.killKickX + bdx * (heavy and 14 or 7)
                    self.killKickY = self.killKickY + bdy * (heavy and 14 or 7)
                    self.abberationPulse = math.min(7.5, self.abberationPulse + (heavy and 5.0 or 2.2))
                else
                    self.audio:play("hit", 0.14, 0.95 + math.random() * 0.2)
                end
                hitEnemy = true
                break
            end
        end
        if hitEnemy then
            table.remove(list, bi)
        end
    end
end

function meadow:update(dt, w, h)
    self.time = self.time + dt
    self.audio:setMusicDuck(self.gameOver or self.upgrades:isActive() or self.menu:isActive())
    self.audio:update(dt)

    if self.menu:isActive() then
        if self.menu.closing then
            local k = math.min(1, dt * 7)
            self.camX = lerp(self.camX, self.player.x, k)
            self.camY = lerp(self.camY, self.player.y, k)
            self.zoom = lerp(self.zoom, 1.08, k)
        else
            self.camX = 1200 + math.sin(self.time * 0.18) * 180
            self.camY = 800 + math.cos(self.time * 0.14) * 110
            self.zoom = 0.92
        end
        self:updateMotes(dt)
        for _, b in ipairs(self.butterflies) do
            b.flapPhase = b.flapPhase + dt * 15.0
            b.x = b.x + math.cos(b.angle) * b.speed * dt
            b.y = b.y + math.sin(b.angle) * b.speed * dt
        end
        if self.menu:update(dt, w, h, self.audio) then
            self.camX = self.player.x
            self.camY = self.player.y
            self.zoom = 1.08
        end
        return
    end

    if self.gameOver then
        self.deathTime = self.deathTime + dt
        self.bannerShake = self.bannerShake * math.exp(-7 * dt)
        self.abberationPulse = self.abberationPulse * math.exp(-5 * dt)
        self.zoom = lerp(self.zoom, self.targetZoom, math.min(1, dt * 4))
        self.enemies:update(dt * 0.18, self.player.x, self.player.y)
        for i = #self.deathParticles, 1, -1 do
            local p = self.deathParticles[i]
            p.life = p.life - dt
            if p.life <= 0 then
                table.remove(self.deathParticles, i)
            else
                p.prevX, p.prevY = p.x, p.y
                p.x = p.x + p.vx * dt
                p.y = p.y + p.vy * dt
                p.vx = p.vx * math.exp(-4.5 * dt)
                p.vy = p.vy * math.exp(-4.5 * dt)
            end
        end
        for i = #self.deathRings, 1, -1 do
            local r = self.deathRings[i]
            r.life = r.life - dt
            if r.life <= 0 then
                table.remove(self.deathRings, i)
            else
                local rt = 1 - r.life / r.maxLife
                r.r = lerp(12, r.maxR, 1 - (1 - rt) * (1 - rt))
            end
        end
        if self.deathTime > 0.75 then
            local mx, my = lm.getPosition()
            local overBtn = math.abs(mx - w * 0.5) <= 130 and math.abs(my - h * 0.78) <= 29
            local down = lm.isDown(1)
            if (down and not self.restartMousePressed and overBtn) or lk.isDown("r", "space") then
                self:resetRun()
                return
            end
            self.restartMousePressed = down
        end
        return
    end

    self.runTime = self.runTime + dt

    if self.upgrades:isActive() then
        if self.upgrades:update(dt, w, h, self.player, self.wheel, self.audio) then
            self.upgradesTaken = self.upgradesTaken + 1
            self.player.invulnTimer = math.max(self.player.invulnTimer, 0.55)
        end
        return
    end

    self.wheel:update(dt, self.player:getPowerLevel())
    self.peakMult = math.max(self.peakMult, self.wheel:getMultiplier())
    self.abberationPulse = self.abberationPulse * math.exp(-14 * dt)
    self.killKickX = self.killKickX * math.exp(-18 * dt)
    self.killKickY = self.killKickY * math.exp(-18 * dt)

    if self.killStreakTimer > 0 then
        self.killStreakTimer = self.killStreakTimer - dt
        if self.killStreakTimer <= 0 then
            self.killStreak = 0
        end
    end

    if self.hitstopTimer > 0 then
        self.hitstopTimer = math.max(0, self.hitstopTimer - dt)
        self.enemies:updateEffects(dt * 0.35)
        self:updateXpOrbs(dt)
        self.bannerShake = self.bannerShake * math.exp(-10 * dt)
        return
    end

    local mx, my = lm.getPosition()
    local mouseWorldX = self.camX + (mx - w * 0.5) / self.zoom
    local mouseWorldY = self.camY + (my - h * 0.5) / self.zoom

    self.player:update(dt, mouseWorldX, mouseWorldY, self.wheel:getMultiplier())
    if self.player.justFired then
        self.audio:play("shoot", 0.16, 1.06 + math.random() * 0.12)
    end
    if self.player.justOverheated then
        self.audio:play("hurt", 0.32, 1.22)
    end
    self.drones:syncCount(self.player.stats.droneCount)
    self.drones:update(dt, self.player, self.enemies.list, self.wheel:getMultiplier())
    if self.drones.justFired then
        self.audio:play("drone", 0.14, 1.05 + math.random() * 0.15)
    end
    self.enemies:update(dt, self.player.x, self.player.y)

    for _, e in ipairs(self.enemies.list) do
        local dx = self.player.x - e.x
        local dy = (self.player.y - 16) - (e.y - 16)
        local hitDist = e.hitRadius + 16
        if dx * dx + dy * dy <= hitDist * hitDist then
            local len = math.sqrt(dx * dx + dy * dy)
            local kx = len > 0.01 and (dx / len) or 1
            local ky = len > 0.01 and (dy / len) or 0
            if self.player:takeDamage(e.contactDmg or 12, kx, ky) then
                self.audio:play("hurt", 0.38, 0.92 + math.random() * 0.1)
                self.bannerShake = math.max(self.bannerShake, 8.5)
                self.abberationPulse = math.min(8.0, self.abberationPulse + 5.5)
                if self.player.hp <= 0 then
                    self:triggerDeath()
                    return
                end
                break
            end
        end
    end

    for si = #self.enemies.shots, 1, -1 do
        local s = self.enemies.shots[si]
        local dx = self.player.x - s.x
        local dy = (self.player.y - 20) - s.y
        local hitDist = s.r + 16
        if dx * dx + dy * dy <= hitDist * hitDist then
            local sLen = math.sqrt(s.vx * s.vx + s.vy * s.vy)
            local kx = sLen > 0.01 and (s.vx / sLen) or 1
            local ky = sLen > 0.01 and (s.vy / sLen) or 0
            if self.player:takeDamage(s.damage, kx, ky) then
                self.audio:play("hurt", 0.38, 0.92 + math.random() * 0.1)
                self.bannerShake = math.max(self.bannerShake, 7.5)
                self.abberationPulse = math.min(8.0, self.abberationPulse + 4.5)
                if self.player.hp <= 0 then
                    table.remove(self.enemies.shots, si)
                    self:triggerDeath()
                    return
                end
            end
            table.remove(self.enemies.shots, si)
        end
    end

    self:processProjectiles(self.player.bullets)
    self:processProjectiles(self.drones.bolts)
    self:updateXpOrbs(dt)

    self.bannerShake = self.bannerShake * math.exp(-10 * dt)
    for i = #self.bannerSparks, 1, -1 do
        local sp = self.bannerSparks[i]
        sp.life = sp.life - dt
        if sp.life <= 0 then
            table.remove(self.bannerSparks, i)
        else
            sp.x = sp.x + sp.vx * dt
            sp.y = sp.y + sp.vy * dt
            sp.vx = sp.vx * math.exp(-3.5 * dt)
            sp.vy = sp.vy * math.exp(-3.5 * dt)
        end
    end

    if self.waveState == "waiting" then
        self.waveTimer = self.waveTimer - dt
        if self.waveTimer <= 0 then
            self.wave = self.wave + 1
            self.waveState = "announce"
            self.bannerTime = 0
            self.bannerSpawned = false
        end
    elseif self.waveState == "announce" then
        self.bannerTime = self.bannerTime + dt
        if self.bannerTime >= 0.14 and not self.bannerSpawned then
            self.bannerSpawned = true
            self.audio:play("wave", 0.45, 0.95)
            self.enemies:spawnWave(self.wave, self.player.x, self.player.y)
            self.bannerShake = 11.0
            for i = 1, 36 do
                local a = (i / 36) * math.pi * 2 + (math.random() - 0.5) * 0.2
                local spd = 220 + math.random() * 520
                self.bannerSparks[#self.bannerSparks + 1] = {
                    x = w * 0.5 + (math.random() - 0.5) * 260,
                    y = h * 0.34 + (math.random() - 0.5) * 40,
                    vx = math.cos(a) * spd,
                    vy = math.sin(a) * spd * 0.45,
                    r = 2.5 + math.random() * 4.5,
                    life = 0.45 + math.random() * 0.45,
                    maxLife = 0.90
                }
            end
        end
        if self.bannerTime >= self.bannerDuration then
            self.waveState = "combat"
        end
    elseif self.waveState == "combat" and #self.enemies.list == 0 then
        self.waveState = "waiting"
        self.waveTimer = 1.15
    end

    if lk.isDown("=", "kp+") then
        self:adjustZoom(1.1 * dt)
    elseif lk.isDown("-", "kp-") then
        self:adjustZoom(-1.1 * dt)
    end

    self.zoom = lerp(self.zoom, self.targetZoom, math.min(1, dt * 10))

    local halfW = math.min(WORLD_W * 0.5, (w * 0.5) / self.zoom)
    local halfH = math.min(WORLD_H * 0.5, (h * 0.5) / self.zoom)
    local targetCamX = clamp(self.player.x + self.player.vx * 0.16, halfW, WORLD_W - halfW)
    local targetCamY = clamp(self.player.y + self.player.vy * 0.16, halfH, WORLD_H - halfH)
    local camFollow = math.min(1, dt * 7.5)
    self.camX = lerp(self.camX, targetCamX, camFollow)
    self.camY = lerp(self.camY, targetCamY, camFollow)

    self:updateMotes(dt)

    for _, b in ipairs(self.butterflies) do
        b.flapPhase = b.flapPhase + dt * 15.0
        b.turnTimer = b.turnTimer - dt
        if b.turnTimer <= 0 then
            b.turnTimer = 0.6 + hash2(b.x, self.time) * 1.4
            local toHome = math.atan2(b.homeY - b.y, b.homeX - b.x)
            local distHome = math.sqrt((b.homeX - b.x) ^ 2 + (b.homeY - b.y) ^ 2)
            local pull = math.min(0.65, distHome / 300)
            local wander = (hash2(self.time * 3.1, b.flapPhase) - 0.5) * 2.1
            b.angle = lerp(b.angle, toHome, pull) + wander
        end
        b.x = b.x + math.cos(b.angle) * b.speed * dt
        b.y = b.y + math.sin(b.angle) * b.speed * dt
    end
end

local function drawFlower(f, time, playerX, playerY, swayPower, mood)
    local ink = mood.outlineColor
    local w1 = math.sin(f.x * 0.010 + f.y * 0.006 - time * 2.1)
    local w2 = math.sin(f.x * 0.021 - f.y * 0.013 - time * 3.4 + 1.1)
    local gust = w1 * 0.7 + w2 * 0.3
    local swayX = gust * 7.2 + 2.0

    local dx, dy = f.x - playerX, f.y - playerY
    local dist = math.sqrt(dx * dx + dy * dy)
    if dist < 85 and dist > 0.01 then
        swayX = swayX + (dx / dist) * ((1 - dist / 85) ^ 1.5) * swayPower
    end

    local bx, by = f.x, f.y
    local tx, ty = bx + swayX * f.scale, by - f.stem * f.scale

    lg.setColor(ink[1], ink[2], ink[3], 0.22)
    lg.ellipse("fill", bx - 2, by + 1.5, 4.8 * f.scale, 2.4 * f.scale)

    lg.setColor(ink[1], ink[2], ink[3], 1)
    lg.setLineWidth(3.2 * f.scale)
    lg.line(bx, by, tx, ty)

    local sc = mood.stemColor
    lg.setColor(sc[1], sc[2], sc[3], 1)
    lg.setLineWidth(1.6 * f.scale)
    lg.line(bx, by, tx, ty)

    local pr = 4.3 * f.scale
    lg.setColor(ink[1], ink[2], ink[3], 1)
    for i = 1, f.petals do
        local a = f.rot + (i / f.petals) * math.pi * 2 + gust * 0.14
        lg.circle("fill", tx + math.cos(a) * pr * 0.74, ty + math.sin(a) * pr * 0.58, pr * 0.68)
    end

    local p = f.style.petal
    local lit = mood.flowerLit
    lg.setColor(math.min(1.15, p[1] * lit[1]), math.min(1.15, p[2] * lit[2]), math.min(1.15, p[3] * lit[3]), 1)
    for i = 1, f.petals do
        local a = f.rot + (i / f.petals) * math.pi * 2 + gust * 0.14
        lg.circle("fill", tx + math.cos(a) * pr * 0.74, ty + math.sin(a) * pr * 0.58, pr * 0.48)
    end

    lg.setColor(ink[1], ink[2], ink[3], 1)
    lg.circle("fill", tx, ty, pr * 0.50)
    local c = f.style.center
    lg.setColor(c[1] * lit[1], c[2] * lit[2], c[3] * lit[3], 1)
    lg.circle("fill", tx, ty, pr * 0.36)
end

function meadow:draw(w, h, mood)
    lg.setColor(1, 1, 1, 1)

    local csx, csy = self.player:getCamShake()
    local bsx = (math.random() - 0.5) * 2 * self.bannerShake
    local bsy = (math.random() - 0.5) * 2 * self.bannerShake
    local renderCamX = self.camX + csx + bsx + self.killKickX
    local renderCamY = self.camY + csy + bsy + self.killKickY

    self.groundShader:send("camPos", {renderCamX, renderCamY})
    self.groundShader:send("screenSize", {w, h})
    self.groundShader:send("camZoom", self.zoom)
    self.groundShader:send("time", self.time)
    self.groundShader:send("groundDeep", mood.groundDeep)
    self.groundShader:send("groundMid", mood.groundMid)
    self.groundShader:send("groundWarm", mood.groundWarm)
    self.groundShader:send("sunHighlight", mood.sunHighlight)

    lg.setShader(self.groundShader)
    lg.draw(self.whitePixel, 0, 0, 0, w, h)
    lg.setShader()

    lg.push()
    lg.translate(w * 0.5, h * 0.5)
    lg.scale(self.zoom)
    lg.translate(-renderCamX, -renderCamY)

    local flowerPush = 14 + self.player:getSpeedRatio() * 24
    for _, f in ipairs(self.flowers) do
        drawFlower(f, self.time, self.player.x, self.player.y, flowerPush, mood)
    end

    local actors = {{y = self.player.y, isPlayer = true}}
    for _, e in ipairs(self.enemies.list) do
        actors[#actors + 1] = {y = e.y, enemy = e}
    end
    table.sort(actors, function(a, b) return a.y < b.y end)

    for _, a in ipairs(actors) do
        if a.isPlayer then
            if not self.gameOver and (not self.menu:isActive() or self.menu.closing) then
                self.player:draw(mood)
            end
        else
            self.enemies:drawOne(a.enemy, mood)
        end
    end

    if not self.gameOver and not self.menu:isActive() then
        self.drones:draw(mood)
    end
    self.enemies:drawEffects()

    if self.gameOver then
        lg.setBlendMode("add")
        for _, r in ipairs(self.deathRings) do
            local a = r.life / r.maxLife
            lg.setColor(r.color[1], r.color[2], r.color[3], a * 0.9)
            lg.setLineWidth(6 * a)
            lg.circle("line", self.player.x, self.player.y - 26, r.r)
        end
        for _, p in ipairs(self.deathParticles) do
            local a = p.life / p.maxLife
            lg.setColor(p.color[1], p.color[2], p.color[3], a)
            lg.setLineWidth(p.r * 0.9 * a)
            lg.line(p.prevX, p.prevY, p.x, p.y)
            lg.circle("fill", p.x, p.y, p.r * 0.65 * a)
        end
        lg.setBlendMode("alpha")
    end

    for _, orb in ipairs(self.xpOrbs) do
        local oy = orb.y - orb.z - 5 + math.sin(self.time * 4.5 + orb.phase) * 2.5
        lg.setColor(0.05, 0.08, 0.14, 0.30)
        lg.ellipse("fill", orb.x, orb.y + 3, orb.r * 0.9, orb.r * 0.45)
        lg.setBlendMode("add")
        lg.setColor(0.32, 0.96, 0.86, 0.65)
        lg.circle("fill", orb.x, oy, orb.r * 1.45)
        lg.setBlendMode("alpha")
        lg.setColor(0.05, 0.05, 0.11, 1)
        lg.circle("fill", orb.x, oy, orb.r + 1.8)
        lg.setColor(0.42, 0.98, 0.88, 1)
        lg.circle("fill", orb.x, oy, orb.r)
        lg.setColor(1, 1, 1, 1)
        lg.circle("fill", orb.x - 1, oy - 1, orb.r * 0.45)
    end

    local ink = mood.outlineColor
    for _, b in ipairs(self.butterflies) do
        local flap = 0.25 + 0.75 * math.abs(math.sin(b.flapPhase))
        lg.setColor(ink[1], ink[2], ink[3], 0.20)
        lg.ellipse("fill", b.x - 4, b.y + 12, 5.0 * b.scale, 2.5 * b.scale)

        lg.push()
        lg.translate(b.x, b.y)
        lg.rotate(b.angle + math.pi * 0.5)
        lg.scale(b.scale, b.scale)

        lg.setColor(ink[1], ink[2], ink[3], 1)
        lg.ellipse("fill", -3.4 * flap, -1.2, 4.4 * flap, 3.2)
        lg.ellipse("fill", 3.4 * flap, -1.2, 4.4 * flap, 3.2)
        lg.ellipse("fill", -2.4 * flap, 2.2, 3.1 * flap, 2.6)
        lg.ellipse("fill", 2.4 * flap, 2.2, 3.1 * flap, 2.6)

        lg.setColor(b.color[1], b.color[2], b.color[3], 1)
        lg.ellipse("fill", -3.4 * flap, -1.2, 3.4 * flap, 2.3)
        lg.ellipse("fill", 3.4 * flap, -1.2, 3.4 * flap, 2.3)
        lg.ellipse("fill", -2.4 * flap, 2.2, 2.2 * flap, 1.7)
        lg.ellipse("fill", 2.4 * flap, 2.2, 2.2 * flap, 1.7)

        lg.setColor(ink[1], ink[2], ink[3], 1)
        lg.ellipse("fill", 0, 0.5, 1.1, 3.4)
        lg.pop()
    end

    lg.pop()

    lg.setBlendMode("multiply", "premultiplied")
    self.cloudShader:send("camPos", {renderCamX, renderCamY})
    self.cloudShader:send("screenSize", {w, h})
    self.cloudShader:send("camZoom", self.zoom)
    self.cloudShader:send("time", self.time)
    self.cloudShader:send("shadowColor", mood.cloudShadow)
    self.cloudShader:send("shadowStrength", mood.cloudStrength)
    lg.setShader(self.cloudShader)
    lg.setColor(1, 1, 1, 1)
    lg.draw(self.whitePixel, 0, 0, 0, w, h)
    lg.setShader()
    lg.setBlendMode("alpha")

    lg.push()
    lg.translate(w * 0.5, h * 0.5)
    lg.scale(self.zoom)
    lg.translate(-renderCamX, -renderCamY)
    lg.setBlendMode("add")
    local mc = mood.moteColor
    for _, m in ipairs(self.motes) do
        local a = m.alpha * (0.55 + 0.45 * math.sin(self.time * 2.2 + m.phase)) * mood.moteIntensity
        lg.setColor(mc[1], mc[2], mc[3], a * 0.36)
        lg.draw(self.glowTex, m.x, m.y, 0, m.size * 0.14, m.size * 0.14, 32, 32)
        lg.setColor(1.0, 0.99, 0.90, a * 0.94)
        if m.star then
            local s = m.size * 1.15
            lg.polygon("fill", m.x, m.y - s, m.x + s * 0.28, m.y - s * 0.28, m.x + s, m.y, m.x + s * 0.28, m.y + s * 0.28,
                m.x, m.y + s, m.x - s * 0.28, m.y + s * 0.28, m.x - s, m.y, m.x - s * 0.28, m.y - s * 0.28)
        else
            lg.circle("fill", m.x, m.y, m.size * 0.44)
        end
    end
    lg.setBlendMode("alpha")
    lg.pop()

    if self.menu:isActive() then
        self.menu:draw(w, h)
    elseif not self.gameOver then
        self.wheel:draw(w, h)
        self.player:drawHearthBar()
        self.player:drawXpBar(w, h)
        self.upgrades:draw(w, h, self.wheel)
    else
        local panelT = clamp((self.deathTime - 0.50) / 0.45, 0, 1)
        local ease = 1 - (1 - panelT) ^ 3
        if panelT > 0 then
            lg.setColor(0.02, 0.03, 0.08, 0.72 * ease)
            lg.rectangle("fill", 0, 0, w, h)

            outlinedText(self.endTitleFont, "GAME OVER", w * 0.5, h * 0.19 - (1 - ease) * 30, 1.0, 0.36, 0.52, ease, 4)

            local pw, ph = 460, 290
            lg.push()
            lg.translate(w * 0.5, h * 0.48 + (1 - ease) * 40)
            lg.setColor(0.05, 0.05, 0.11, ease)
            lg.rectangle("fill", -pw * 0.5 - 5, -ph * 0.5 - 5, pw + 10, ph + 10, 20, 20)
            lg.setColor(0.88, 0.42, 0.96, ease)
            lg.rectangle("fill", -pw * 0.5 - 1, -ph * 0.5 - 1, pw + 2, ph + 2, 18, 18)
            lg.setColor(0.09, 0.11, 0.21, ease)
            lg.rectangle("fill", -pw * 0.5 + 4, -ph * 0.5 + 4, pw - 8, ph - 8, 14, 14)

            local mins, secs = math.floor(self.runTime / 60), math.floor(self.runTime % 60)
            local rows = {
                {"WAVE REACHED", tostring(self.wave)},
                {"LEVEL", tostring(self.player.level)},
                {"ENEMIES DEFEATED", tostring(self.kills)},
                {"DAMAGE DEALT", tostring(math.floor(self.damageDealt))},
                {"PEAK MULTIPLIER", string.format("%.1fX", self.peakMult)},
                {"UPGRADES", tostring(self.upgradesTaken)},
                {"TIME SURVIVED", string.format("%02d:%02d", mins, secs)},
            }
            lg.setFont(self.endStatFont)
            for ri, row in ipairs(rows) do
                local ry = -ph * 0.5 + 32 + (ri - 1) * 35
                lg.setColor(0.74, 0.84, 0.98, ease)
                lg.print(row[1], -pw * 0.5 + 26, ry)
                local vw = self.endStatFont:getWidth(row[2])
                lg.setColor(1.0, 0.84, 0.98, ease)
                lg.print(row[2], pw * 0.5 - 26 - vw, ry)
            end
            lg.pop()

            local mx, my = lm.getPosition()
            local btnW, btnH = 260, 58
            local bx, by = w * 0.5, h * 0.78 + (1 - ease) * 30
            local hover = math.abs(mx - bx) <= btnW * 0.5 and math.abs(my - by) <= btnH * 0.5
            local bScale = hover and 1.06 or 1.0
            lg.push()
            lg.translate(bx, by)
            lg.scale(bScale, bScale)
            lg.setColor(0.05, 0.05, 0.11, ease)
            lg.rectangle("fill", -btnW * 0.5 - 4, -btnH * 0.5 - 4, btnW + 8, btnH + 8, 16, 16)
            lg.setColor(hover and 0.98 or 0.86, hover and 0.48 or 0.36, hover and 0.78 or 0.96, ease)
            lg.rectangle("fill", -btnW * 0.5, -btnH * 0.5, btnW, btnH, 12, 12)
            lg.setFont(self.endBtnFont)
            local btw, bth = self.endBtnFont:getWidth("PLAY AGAIN"), self.endBtnFont:getHeight()
            lg.setColor(0.05, 0.04, 0.10, ease)
            lg.print("PLAY AGAIN", 2, 2, 0, 1, 1, btw * 0.5, bth * 0.5)
            lg.setColor(1, 0.98, 1, ease)
            lg.print("PLAY AGAIN", 0, 0, 0, 1, 1, btw * 0.5, bth * 0.5)
            lg.pop()
        end
    end

    -- wave banner
    if self.waveState == "announce" then
        local t, dur = self.bannerTime, self.bannerDuration
        local inT = math.min(1, t / 0.16)
        local outT = clamp((t - (dur - 0.45)) / 0.45, 0, 1)
        local alpha = (1 - outT) * math.min(1, t / 0.08)

        local barEase = math.min(1, t / 0.22) * (1 - outT)
        local barH = 44 * barEase
        lg.setColor(0.02, 0.03, 0.08, 0.78 * barEase)
        lg.rectangle("fill", 0, 0, w, barH)
        lg.rectangle("fill", 0, h - barH, w, barH)

        local slamScale
        if inT < 1 then
            slamScale = lerp(2.75, 0.92, inT * inT)
        else
            local settle = math.min(1, (t - 0.16) / 0.22)
            slamScale = lerp(0.92, 1.0, 1 - (1 - settle) * (1 - settle))
        end

        local cy, cx = h * 0.34 - outT * 24, w * 0.5
        lg.setBlendMode("add")
        local slashW = w * 0.85 * math.min(1, t / 0.18)
        lg.setColor(0.78, 0.35, 1.0, 0.38 * alpha)
        lg.ellipse("fill", cx, cy, slashW * 0.5, 22 * (1 - outT * 0.6))
        lg.setColor(1.0, 0.88, 1.0, 0.45 * alpha)
        lg.ellipse("fill", cx, cy, slashW * 0.35, 6 * (1 - outT * 0.6))
        for _, sp in ipairs(self.bannerSparks) do
            local sa = sp.life / sp.maxLife
            lg.setColor(0.95, 0.65, 1.0, sa)
            lg.circle("fill", sp.x, sp.y, sp.r * sa)
        end
        lg.setBlendMode("alpha")

        local title = "WAVE " .. tostring(self.wave)
        local subtitles = {"THE SWARM AWAKENS", "HOLD YOUR GROUND", "THEY SURROUND YOU", "ENDLESS NIGHT", "UNLEASH THE STORM"}
        local sub = subtitles[1 + ((self.wave - 1) % #subtitles)]

        lg.setFont(self.waveFontBig)
        local tw, th = self.waveFontBig:getWidth(title), self.waveFontBig:getHeight()
        local split = (1 - clamp((t - 0.14) / 0.55, 0, 1)) * 7.0 + 1.5

        lg.push()
        lg.translate(cx, cy)
        lg.scale(slamScale * (1 + outT * 0.25), slamScale * (1 - outT * 0.15))
        lg.setColor(0.25, 0.85, 1.0, 0.55 * alpha)
        lg.print(title, -split, 0, 0, 1, 1, tw * 0.5, th * 0.5)
        lg.setColor(1.0, 0.25, 0.82, 0.55 * alpha)
        lg.print(title, split, 0, 0, 1, 1, tw * 0.5, th * 0.5)
        outlinedText(self.waveFontBig, title, 0, 0, 1.0, 0.96, 1.0, alpha, 4)
        lg.pop()

        local subAlpha = clamp((t - 0.18) / 0.18, 0, 1) * (1 - outT)
        outlinedText(self.waveFontSub, sub, cx, cy + 72, 0.88, 0.68, 1.0, subAlpha, 2)
    end

    lg.setColor(1, 1, 1, 1)
end

return meadow
