-- upgarde cards & wheel preview
local util = require("util")

local lg = love.graphics
local lk = love.keyboard
local lm = love.mouse
local lerp = util.lerp
local clamp = util.clamp
local outlinedText = util.outlinedText

local upgrades = {}
upgrades.__index = upgrades

local rarityColors = {
    common = {0.42, 0.96, 0.88},
    rare = {0.88, 0.44, 1.00},
    epic = {1.00, 0.56, 0.24},
    legendary = {1.00, 0.82, 0.32},
}

local cardShaderCode = [[
#ifdef VERTEX
uniform float tiltX;
uniform float tiltY;
uniform float halfW;
uniform float halfH;

vec4 position(mat4 transform_projection, vec4 vertex_position) {
    float x = vertex_position.x * halfW;
    float y = vertex_position.y * halfH;

    float cx = cos(tiltX);
    float sx = sin(tiltX);
    float cy = cos(tiltY);
    float sy = sin(tiltY);

    float x1 = x * cy;
    float z1 = -x * sy;

    float y2 = y * cx - z1 * sx;
    float z2 = y * sx + z1 * cx;

    float persp = 680.0 / (680.0 - z2);
    return transform_projection * vec4(x1 * persp, y2 * persp, 0.0, 1.0);
}
#endif

#ifdef PIXEL
uniform float time;
uniform float cardSeed;
uniform float hover;
uniform float cardAlpha;
uniform vec3 accentColor;

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec4 texel = Texel(tex, tc);
    if (texel.a < 0.01) discard;

    float diag = tc.x * 0.55 + tc.y;
    float sweep = mod(time * 0.75 + cardSeed, 2.5) - 0.45;
    float band1 = exp(-pow((diag - sweep) * 13.0, 2.0));
    float band2 = exp(-pow((diag - sweep + 0.11) * 26.0, 2.0)) * 0.55;
    float glint = (band1 * 0.30 + band2 * 0.22) * (1.0 + hover * 0.65);

    vec3 shineColor = mix(vec3(1.0, 0.98, 1.0), accentColor, 0.30);
    return vec4(texel.rgb + shineColor * glint, texel.a * cardAlpha);
}
#endif
]]

local function makeCardMesh()
    local cols, rows = 8, 10
    local verts, idx = {}, {}
    for r = 0, rows do
        local v = r / rows
        for c = 0, cols do
            local u = c / cols
            table.insert(verts, {u * 2 - 1, v * 2 - 1, u, v, 1, 1, 1, 1})
        end
    end
    for r = 0, rows - 1 do
        for c = 0, cols - 1 do
            local i0 = r * (cols + 1) + c + 1
            local i1 = i0 + 1
            local i2 = i0 + cols + 1
            local i3 = i2 + 1
            table.insert(idx, i0)
            table.insert(idx, i1)
            table.insert(idx, i2)
            table.insert(idx, i1)
            table.insert(idx, i3)
            table.insert(idx, i2)
        end
    end
    local m = lg.newMesh(verts, "triangles", "static")
    m:setVertexMap(idx)
    return m
end

local crankItUpDef = {
    id = "crank_it_up",
    title = "CRANK IT UP",
    rarity = "EPIC",
    accent = rarityColors.epic,
    describe = function(_, w)
        local cur = w:getMaxMult()
        return "Wheel Sectors", string.format("%dX -> %dX", cur, cur + 1), "Adds a higher sector"
    end,
    apply = function(_, w)
        w:adjustSectors(1)
    end,
}

local normalPool = {
    {
        id = "vitality",
        title = "VITALITY",
        rarity = "COMMON",
        accent = rarityColors.common,
        weight = 1.0,
        describe = function(p)
            local cur = math.floor(p.maxHp)
            return "Max Health", string.format("%d -> %d", cur, cur + 20), "Also heals +20 HP"
        end,
        apply = function(p)
            p.maxHp = p.maxHp + 20
            p.hp = math.min(p.maxHp, p.hp + 20)
        end,
    },
    {
        id = "swift_feet",
        title = "SWIFT FEET",
        rarity = "COMMON",
        accent = rarityColors.common,
        weight = 1.0,
        describe = function(p)
            local cur = math.floor(p.walkSpeed * p.stats.speed + 0.5)
            local nxt = math.floor(p.walkSpeed * (p.stats.speed + 0.15) + 0.5)
            return "Move Speed", string.format("%d -> %d", cur, nxt), "+15% Walk & Run"
        end,
        apply = function(p)
            p.stats.speed = p.stats.speed + 0.15
        end,
    },
    {
        id = "heat_sink",
        title = "HEAT SINK",
        rarity = "COMMON",
        accent = rarityColors.common,
        weight = 1.0,
        describe = function(p)
            local cur = math.floor(p.stats.heatCap * 100 + 0.5)
            local nxt = math.floor((p.stats.heatCap + 0.25) * 100 + 0.5)
            return "Overheat Cap", string.format("%d%% -> %d%%", cur, nxt), "Fire longer before heat"
        end,
        apply = function(p)
            p.stats.heatCap = p.stats.heatCap + 0.25
        end,
    },
    {
        id = "cryo_vents",
        title = "CRYO VENTS",
        rarity = "COMMON",
        accent = rarityColors.common,
        weight = 1.0,
        describe = function(p)
            local cur = p.stats.coolRate
            return "Cooldown Rate", string.format("%.2fx -> %.2fx", cur, cur + 0.25), "Cools gun faster"
        end,
        apply = function(p)
            p.stats.coolRate = p.stats.coolRate + 0.25
        end,
    },
    {
        id = "hollow_point",
        title = "HOLLOW POINT",
        rarity = "RARE",
        accent = rarityColors.rare,
        weight = 0.72,
        describe = function(p)
            local cur = p.stats.damage
            return "Bullet Damage", string.format("%.1fx -> %.1fx", cur, cur + 0.20), "Scales with Wheel"
        end,
        apply = function(p)
            p.stats.damage = p.stats.damage + 0.20
        end,
    },
    {
        id = "spin_motor",
        title = "SPIN MOTOR",
        rarity = "RARE",
        accent = rarityColors.rare,
        weight = 0.72,
        describe = function(p)
            local cur = p.stats.fireRate
            return "Fire Rate", string.format("%.2fx -> %.2fx", cur, cur + 0.15), "Faster minigun spin"
        end,
        apply = function(p)
            p.stats.fireRate = p.stats.fireRate + 0.15
        end,
    },
    {
        id = "iron_coat",
        title = "IRON COAT",
        rarity = "RARE",
        accent = rarityColors.rare,
        weight = 0.65,
        describe = function(p)
            local cur = p.stats.resistance
            return "Resistance", string.format("%.2fx -> %.2fx", cur, cur + 0.15), "Reduces damage taken"
        end,
        apply = function(p)
            p.stats.resistance = p.stats.resistance + 0.15
        end,
    },
    {
        id = "turbo_slugs",
        title = "TURBO SLUGS",
        rarity = "RARE",
        accent = rarityColors.rare,
        weight = 0.70,
        describe = function(p)
            local cur = p.stats.bulletSpeed
            return "Bullet Speed", string.format("%.2fx -> %.2fx", cur, cur + 0.25), "Faster tracer velocity"
        end,
        apply = function(p)
            p.stats.bulletSpeed = p.stats.bulletSpeed + 0.25
        end,
    },
    {
        id = "spring_heels",
        title = "SPRING HEELS",
        rarity = "COMMON",
        accent = rarityColors.common,
        weight = 0.85,
        describe = function(p)
            local cur = p.stats.hop
            return "Hop Power", string.format("%.2fx -> %.2fx", cur, cur + 0.20), "Higher spacebar hops"
        end,
        apply = function(p)
            p.stats.hop = p.stats.hop + 0.20
        end,
    },
    {
        id = "magnet_core",
        title = "MAGNET CORE",
        rarity = "COMMON",
        accent = rarityColors.common,
        weight = 0.85,
        describe = function(p)
            local cur = math.floor(96 * p.stats.pickupRange + 0.5)
            local nxt = math.floor(96 * (p.stats.pickupRange + 0.45) + 0.5)
            return "Pickup Range", string.format("%dpx -> %dpx", cur, nxt), "Pulls XP from farther"
        end,
        apply = function(p)
            p.stats.pickupRange = p.stats.pickupRange + 0.45
        end,
    },
    {
        id = "overclock",
        title = "OVERCLOCK",
        rarity = "EPIC",
        accent = rarityColors.epic,
        weight = 0.48,
        describe = function()
            return "All-Out Boost", "+12% RoF | +15% DMG", "Also +10% cooldown"
        end,
        apply = function(p)
            p.stats.fireRate = p.stats.fireRate + 0.12
            p.stats.damage = p.stats.damage + 0.15
            p.stats.coolRate = p.stats.coolRate + 0.10
        end,
    },
    {
        id = "sentry_drone",
        title = "SENTRY DRONE",
        rarity = "EPIC",
        accent = rarityColors.epic,
        weight = 0.85,
        eligible = function(p) return p.stats.droneCount == 0 end,
        describe = function() return "Drones", "0 -> 1", "Locks & shoots passively" end,
        apply = function(p) p.stats.droneCount = 1 end,
    },
    {
        id = "double_drone",
        title = "DOUBLE DRONE",
        rarity = "LEGENDARY",
        accent = rarityColors.legendary,
        weight = 0.55,
        eligible = function(p) return p.stats.droneCount >= 1 and p.stats.droneCount < 8 end,
        describe = function(p)
            local cur = p.stats.droneCount
            return "Drones", string.format("%d -> %d", cur, math.min(8, cur * 2)), "Doubles active drones"
        end,
        apply = function(p) p.stats.droneCount = math.min(8, p.stats.droneCount * 2) end,
    },
    {
        id = "sentry_locked_in",
        title = "SENTRY LOCKED IN",
        rarity = "RARE",
        accent = rarityColors.rare,
        weight = 0.85,
        eligible = function(p) return p.stats.droneCount >= 1 end,
        describe = function(p)
            local cur = p.stats.droneFireRate
            return "Drone Fire Rate", string.format("%.2fx -> %.2fx", cur, cur + 0.35), "Drones shoot faster"
        end,
        apply = function(p) p.stats.droneFireRate = p.stats.droneFireRate + 0.35 end,
    },
    {
        id = "plasma_drones",
        title = "PLASMA DRONES",
        rarity = "RARE",
        accent = rarityColors.rare,
        weight = 0.78,
        eligible = function(p) return p.stats.droneCount >= 1 end,
        describe = function(p)
            local cur = p.stats.droneDamage
            return "Drone Damage", string.format("%.1fx -> %.1fx", cur, cur + 0.50), "Stronger drone bolts"
        end,
        apply = function(p) p.stats.droneDamage = p.stats.droneDamage + 0.50 end,
    },
    {
        id = "wheel_of_fortune",
        title = "WHEEL OF FORTUNE",
        rarity = "LEGENDARY",
        accent = rarityColors.legendary,
        weight = 0.28,
        eligible = function(_, w) return w:canWheelOfFortune() end,
        describe = function(_, w)
            return string.format("Remove %dX", w:getMinMult()), string.format("%dX +2/3 | %dX +1/3", w:getSecondMult(), w:getMaxMult()), "Expands remaining slices"
        end,
        apply = function(_, w) w:applyWheelOfFortune() end,
    },
    {
        id = "theme_breaker",
        title = "THEME-BREAKER",
        rarity = "LEGENDARY",
        accent = rarityColors.legendary,
        weight = 0.65,
        eligible = function(_, w) return w:canThemeBreaker() end,
        describe = function(_, w)
            return "Max Wheel Cap", string.format("%dX -> %dX", w.maxCap, w.maxCap + 11), "Breaks the 11X limit!"
        end,
        apply = function(_, w) w:unlockThemeBreaker() end,
    },
}

function upgrades.new()
    local cw, ch = 252, 346
    local canvas = lg.newCanvas(cw + 16, ch + 16)
    canvas:setFilter("linear", "linear")
    local mesh = makeCardMesh()
    mesh:setTexture(canvas)

    return setmetatable({
        active = false,
        pending = 0,
        shopCount = 0,
        cards = {},
        openTime = 0,
        closing = false,
        closeTime = 0,
        chosenIndex = nil,
        lastHoveredIdx = nil,
        previewAlpha = 0,
        previewSectors = nil,
        previewAccent = rarityColors.epic,
        previewCaption = "",
        mousePressed = false,
        pickSparks = {},
        titleFont = lg.newFont("assets/fonts/ZeroCool.ttf", 48),
        cardFont = lg.newFont("assets/fonts/ZeroCool.ttf", 30),
        rarityFont = lg.newFont("assets/fonts/ZeroCool.ttf", 14),
        statFont = lg.newFont("assets/fonts/ZeroCool.ttf", 18),
        changeFont = lg.newFont("assets/fonts/ZeroCool.ttf", 23),
        subFont = lg.newFont("assets/fonts/ZeroCool.ttf", 18),
        cardShader = lg.newShader(cardShaderCode),
        cardMesh = mesh,
        cardW = cw,
        cardH = ch,
        cardCanvas = canvas,
    }, upgrades)
end

function upgrades:isActive()
    return self.active
end

local function pickWeighted(pool)
    local total = 0
    for _, c in ipairs(pool) do total = total + (c.weight or 1) end
    local r, acc = math.random() * total, 0
    for i, c in ipairs(pool) do
        acc = acc + (c.weight or 1)
        if r <= acc then return table.remove(pool, i) end
    end
    return table.remove(pool, 1)
end

local function makeCard(def, idx, p, w)
    local label, change, desc = def.describe(p, w)
    return {
        def = def,
        title = def.title,
        rarity = def.rarity,
        accent = def.accent,
        statLabel = label,
        statChange = change,
        desc = desc,
        hover = 0,
        tiltX = 0,
        tiltY = 0,
        x = 0,
        y = 0,
        seed = (idx - 1) * 0.35,
    }
end

function upgrades:rollCards(p, w)
    local pool = {}
    for _, def in ipairs(normalPool) do
        if not def.eligible or def.eligible(p, w) then
            table.insert(pool, def)
        end
    end

    local forceCrank = (self.shopCount % 2 == 0) and w:canAddSector()
    self.cards = {}
    for i = 1, 3 do
        if i == 2 and forceCrank then
            self.cards[i] = makeCard(crankItUpDef, i, p, w)
        else
            self.cards[i] = makeCard(pickWeighted(pool), i, p, w)
        end
    end
end

function upgrades:queueLevelUp(p, w)
    self.pending = self.pending + 1
    if not self.active then
        self:openNext(p, w)
    end
end

function upgrades:openNext(p, w)
    if self.pending <= 0 then
        self.active = false
        return
    end
    self.pending = self.pending - 1
    self.shopCount = self.shopCount + 1
    self.active = true
    self.closing = false
    self.openTime = 0
    self.closeTime = 0
    self.chosenIndex = nil
    self.lastHoveredIdx = nil
    self.mousePressed = lm.isDown(1)
    self.pickSparks = {}
    self:rollCards(p, w)
end

function upgrades:pick(index, p, w)
    local c = self.cards[index]
    if not self.active or self.closing or not c then return end
    self.chosenIndex = index
    self.closing = true
    self.closeTime = 0
    if c.def and c.def.apply then
        c.def.apply(p, w)
    end
    c.pickStartX = c.x
    c.pickStartY = c.y - c.hover * 20
    c.pickStartScale = 1 + c.hover * 0.08
    for i = 1, 28 do
        local a = (i / 28) * math.pi * 2 + (math.random() - 0.5) * 0.3
        local spd = 220 + math.random() * 440
        table.insert(self.pickSparks, {
            x = c.pickStartX, y = c.pickStartY,
            prevX = c.pickStartX, prevY = c.pickStartY,
            vx = math.cos(a) * spd, vy = math.sin(a) * spd,
            r = 3 + math.random() * 4.5,
            life = 0.35 + math.random() * 0.2, maxLife = 0.55,
            color = (i % 3 == 0) and {1.0, 0.98, 1.0} or c.accent,
        })
    end
end

function upgrades:update(dt, w, h, p, wheel, audio)
    if not self.active then return false end

    if self.closing then
        self.closeTime = self.closeTime + dt
        for i = #self.pickSparks, 1, -1 do
            local s = self.pickSparks[i]
            s.life = s.life - dt
            if s.life <= 0 then
                table.remove(self.pickSparks, i)
            else
                s.prevX, s.prevY = s.x, s.y
                s.x, s.y = s.x + s.vx * dt, s.y + s.vy * dt
                local d = math.exp(-5.5 * dt)
                s.vx, s.vy = s.vx * d, s.vy * d
            end
        end

        local ct = math.min(1, self.closeTime / 0.50)
        for i, c in ipairs(self.cards) do
            if i == self.chosenIndex then
                local moveT = math.min(1, ct / 0.35)
                local ease = 1 - (1 - moveT) ^ 3
                c.x = lerp(c.pickStartX, w * 0.5, ease)
                c.y = lerp(c.pickStartY, h * 0.48, ease)
                c.tiltX = lerp(c.tiltX, 0, 1 - math.exp(-16 * dt))
                c.tiltY = math.sin(ct * math.pi * 2) * 0.42 * (1 - ct * 0.4)
                c.hover = 1
            else
                local k = 1 - math.exp(-12 * dt)
                c.tiltX = lerp(c.tiltX, -0.35, k)
                c.tiltY = lerp(c.tiltY, (i - self.chosenIndex) * 0.22, k)
            end
        end

        if self.closeTime >= 0.50 then
            if self.pending > 0 then
                self:openNext(p, wheel)
            else
                self.active = false
                return true
            end
        end
        return false
    end

    self.openTime = self.openTime + dt

    local mx, my = lm.getPosition()
    local cw, ch = self.cardW, self.cardH
    local gap = 36
    local startX = w * 0.5 - (cw * 3 + gap * 2) * 0.5 + cw * 0.5
    local baseY = h * 0.54
    local hoveredIdx = nil

    for i, c in ipairs(self.cards) do
        local delay = (i - 1) * 0.14
        local t = clamp((self.openTime - delay) / 0.42, 0, 1)
        c.x = startX + (i - 1) * (cw + gap)
        c.y = lerp(h + ch * 0.85, baseY, 1 - (1 - t) * (1 - t) + math.sin(t * math.pi) * 0.08)

        local inside = (self.openTime > delay + 0.18) and math.abs(mx - c.x) <= cw * 0.5 and math.abs(my - c.y) <= ch * 0.5
        if inside then hoveredIdx = i end

        c.hover = lerp(c.hover, inside and 1 or 0, math.min(1, dt * 15))
        local tx, ty = math.cos(self.openTime * 1.1 + i) * 0.03, math.sin(self.openTime * 1.4 + i) * 0.04
        if inside then
            tx = -clamp((my - c.y) / (ch * 0.5), -1, 1) * 0.34
            ty = clamp((mx - c.x) / (cw * 0.5), -1, 1) * 0.38
        end
        local k = math.min(1, dt * 14)
        c.tiltX, c.tiltY = lerp(c.tiltX, tx, k), lerp(c.tiltY, ty, k)
    end

    if hoveredIdx ~= self.lastHoveredIdx then
        if hoveredIdx and audio then
            audio:play("hover", 0.22, 0.96 + hoveredIdx * 0.04)
        end
        self.lastHoveredIdx = hoveredIdx
    end

    local showPreview = false
    if hoveredIdx then
        local hc = self.cards[hoveredIdx]
        local id = hc.def and hc.def.id
        if id == "crank_it_up" or id == "wheel_of_fortune" then
            self.previewSectors = wheel:getPreviewSectors(id)
            self.previewAccent = hc.accent
            self.previewCaption = hc.statChange
            showPreview = true
        end
    end
    self.previewAlpha = lerp(self.previewAlpha, showPreview and 1 or 0, math.min(1, dt * 15))

    local down = lm.isDown(1)
    if down and not self.mousePressed and hoveredIdx then
        if audio then audio:play("pick", 0.36, 1) end
        self:pick(hoveredIdx, p, wheel)
    end
    self.mousePressed = down

    if self.openTime > 0.25 then
        for k = 1, 3 do
            if lk.isDown(tostring(k)) then
                if audio then audio:play("pick", 0.36, 1) end
                self:pick(k, p, wheel)
                break
            end
        end
    end

    return false
end

function upgrades:renderCardToCanvas(i, c)
    local prev = lg.getCanvas()
    local cw, ch = self.cardW, self.cardH
    lg.setCanvas(self.cardCanvas)
    lg.clear(0, 0, 0, 0)

    lg.push()
    lg.translate(cw * 0.5 + 8, ch * 0.5 + 8)

    lg.setColor(0.05, 0.05, 0.11, 1)
    lg.rectangle("fill", -cw * 0.5 - 5, -ch * 0.5 - 5, cw + 10, ch + 10, 20, 20)
    lg.setColor(c.accent[1], c.accent[2], c.accent[3], 1)
    lg.rectangle("fill", -cw * 0.5 - 1, -ch * 0.5 - 1, cw + 2, ch + 2, 17, 17)
    lg.setColor(0.10, 0.12, 0.22, 1)
    lg.rectangle("fill", -cw * 0.5 + 4, -ch * 0.5 + 4, cw - 8, ch - 8, 13, 13)
    lg.setColor(c.accent[1], c.accent[2], c.accent[3], 0.92)
    lg.rectangle("fill", -cw * 0.5 + 14, -ch * 0.5 + 14, cw - 28, 10, 5, 5)

    lg.setFont(self.rarityFont)
    lg.setColor(c.accent[1], c.accent[2], c.accent[3], 0.95)
    lg.print(c.rarity, 0, -ch * 0.5 + 40, 0, 1, 1, self.rarityFont:getWidth(c.rarity) * 0.5, self.rarityFont:getHeight() * 0.5)

    local tScale = math.min(1, (cw - 34) / math.max(1, self.cardFont:getWidth(c.title)))
    outlinedText(self.cardFont, c.title, 0, -64, 1, 0.98, 1, 1, 2, tScale)

    lg.setColor(0.06, 0.07, 0.15, 0.95)
    lg.rectangle("fill", -cw * 0.5 + 16, -24, cw - 32, 128, 12, 12)

    local sScale = math.min(1, (cw - 48) / math.max(1, self.statFont:getWidth(c.statLabel)))
    lg.setFont(self.statFont)
    lg.setColor(0.76, 0.84, 0.96, 0.92)
    lg.print(c.statLabel, 0, 4, 0, sScale, sScale, self.statFont:getWidth(c.statLabel) * 0.5, self.statFont:getHeight() * 0.5)

    local cScale = math.min(1, (cw - 44) / math.max(1, self.changeFont:getWidth(c.statChange)))
    outlinedText(self.changeFont, c.statChange, 0, 42, c.accent[1], c.accent[2], c.accent[3], 1, 1.5, cScale)

    local dScale = math.min(1, (cw - 48) / math.max(1, self.rarityFont:getWidth(c.desc)))
    lg.setFont(self.rarityFont)
    lg.setColor(0.66, 0.74, 0.88, 0.85)
    lg.print(c.desc, 0, 80, 0, dScale, dScale, self.rarityFont:getWidth(c.desc) * 0.5, self.rarityFont:getHeight() * 0.5)

    local keyHint = "[" .. i .. "]"
    lg.setFont(self.subFont)
    lg.setColor(c.accent[1], c.accent[2], c.accent[3], 0.9)
    lg.print(keyHint, 0, ch * 0.5 - 26, 0, 1, 1, self.subFont:getWidth(keyHint) * 0.5, self.subFont:getHeight() * 0.5)

    lg.pop()
    lg.setCanvas(prev)
end

function upgrades:draw(w, h, wheel)
    if not self.active then return end

    local fadeIn = math.min(1, self.openTime / 0.22)
    local fadeOut = self.closing and (1 - math.max(0, (self.closeTime - 0.22) / 0.28)) or 1

    lg.setColor(0.03, 0.04, 0.10, fadeIn * fadeOut * 0.58)
    lg.rectangle("fill", 0, 0, w, h)

    local hFade = self.closing and (1 - math.min(1, self.closeTime / 0.18)) or fadeIn
    local hy = h * 0.15 - (1 - fadeIn) * 24 - (self.closing and self.closeTime * 80 or 0)
    outlinedText(self.titleFont, "CHOOSE AN UPGRADE", w * 0.5, hy, 0.95, 0.98, 1.0, hFade, 3)

    local order = {1, 2, 3}
    if self.closing and self.chosenIndex then
        order = {}
        for i = 1, 3 do
            if i ~= self.chosenIndex then table.insert(order, i) end
        end
        table.insert(order, self.chosenIndex)
    end

    for _, i in ipairs(order) do
        local c = self.cards[i]
        local sx, sy, alpha, scale, lift = 0, 0, 1, 1 + c.hover * 0.08, c.hover * 20

        if self.closing then
            local ct = math.min(1, self.closeTime / 0.50)
            if i == self.chosenIndex then
                lift = 0
                if ct < 0.40 then
                    local p = ct / 0.40
                    scale = lerp(c.pickStartScale or 1.08, 1.24, 1 - (1 - p) ^ 3)
                else
                    local p = (ct - 0.40) / 0.60
                    scale = lerp(1.24, 0.45, p * p)
                    sy = -(p * p) * 140
                    alpha = 1 - p
                end
            else
                local dt2 = math.min(1, ct / 0.55)
                local de = dt2 * dt2
                sy = de * 380
                sx = (i - self.chosenIndex) * de * 110
                alpha = 1 - dt2
            end
        end

        self:renderCardToCanvas(i, c)

        self.cardShader:send("tiltX", c.tiltX)
        self.cardShader:send("tiltY", c.tiltY)
        self.cardShader:send("halfW", (self.cardW + 16) * 0.5 * scale)
        self.cardShader:send("halfH", (self.cardH + 16) * 0.5 * scale)
        self.cardShader:send("time", self.openTime + (self.closing and self.closeTime * 2 or 0))
        self.cardShader:send("cardSeed", c.seed)
        self.cardShader:send("hover", c.hover)
        self.cardShader:send("cardAlpha", alpha)
        self.cardShader:send("accentColor", c.accent)

        lg.push()
        lg.translate(c.x + sx, c.y - lift + sy)
        lg.setShader(self.cardShader)
        lg.setColor(1, 1, 1, 1)
        lg.draw(self.cardMesh)
        lg.setShader()
        lg.pop()
    end

    if #self.pickSparks > 0 then
        lg.setBlendMode("add")
        for _, s in ipairs(self.pickSparks) do
            local a = s.life / s.maxLife
            lg.setColor(s.color[1], s.color[2], s.color[3], a)
            lg.setLineWidth(s.r * 0.9 * a)
            lg.line(s.prevX, s.prevY, s.x, s.y)
            lg.circle("fill", s.x, s.y, s.r * 0.65 * a)
        end
        lg.setBlendMode("alpha")
    end

    if not self.closing and self.previewAlpha > 0.02 and self.previewSectors and wheel then
        local pa = self.previewAlpha
        local pw, ph = 228, 268
        local px, py = w - pw * 0.5 - 38 + (1 - pa) * 28, h * 0.54

        lg.push()
        lg.translate(px, py)
        lg.setColor(0.05, 0.05, 0.11, pa)
        lg.rectangle("fill", -pw * 0.5 - 4, -ph * 0.5 - 4, pw + 8, ph + 8, 18, 18)
        lg.setColor(self.previewAccent[1], self.previewAccent[2], self.previewAccent[3], pa)
        lg.rectangle("fill", -pw * 0.5 - 1, -ph * 0.5 - 1, pw + 2, ph + 2, 16, 16)
        lg.setColor(0.09, 0.11, 0.21, pa)
        lg.rectangle("fill", -pw * 0.5 + 3, -ph * 0.5 + 3, pw - 6, ph - 6, 13, 13)

        lg.setFont(self.statFont)
        lg.setColor(self.previewAccent[1], self.previewAccent[2], self.previewAccent[3], pa)
        lg.print("WHEEL PREVIEW", 0, -ph * 0.5 + 24, 0, 1, 1, self.statFont:getWidth("WHEEL PREVIEW") * 0.5, self.statFont:getHeight() * 0.5)

        wheel:drawMiniWheel(0, 4, 74, self.previewSectors, pa)

        lg.setFont(self.rarityFont)
        local cScale = math.min(1, (pw - 24) / math.max(1, self.rarityFont:getWidth(self.previewCaption)))
        lg.setColor(0.95, 0.98, 1.0, pa)
        lg.print(self.previewCaption, 0, ph * 0.5 - 24, 0, cScale, cScale, self.rarityFont:getWidth(self.previewCaption) * 0.5, self.rarityFont:getHeight() * 0.5)
        lg.pop()
    end
end

return upgrades
