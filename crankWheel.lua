local util = require("util")

local lg = love.graphics
local lerp = util.lerp
local clamp = util.clamp

local crankWheel = {}
crankWheel.__index = crankWheel

local sectorColors = {
    {0.14, 0.22, 0.34},
    {0.52, 0.24, 0.78},
    {0.76, 0.22, 0.76},
    {0.92, 0.22, 0.64},
    {0.98, 0.28, 0.48},
    {1.00, 0.40, 0.34},
    {1.00, 0.56, 0.22},
    {1.00, 0.72, 0.20},
    {1.00, 0.86, 0.28},
    {0.96, 0.96, 0.52},
    {1.00, 1.00, 0.88},
}

local function sectorColor(mult)
    if mult <= #sectorColors then
        return sectorColors[mult]
    end
    local t = ((mult - 11) % 6) / 5
    return {lerp(0.45, 1.00, t), lerp(0.95, 0.45, t), lerp(1.00, 0.95, t)}
end

local function recomputeAngles(list)
    local cur = math.pi * 0.5
    for _, s in ipairs(list) do
        s.a0 = cur
        s.a1 = cur + s.span
        s.mid = cur + s.span * 0.5
        cur = s.a1
    end
    return list[1].a0, list[#list].a1
end

local function makeInitial(n)
    local total = n * (n + 1) * 0.5
    local list = {}
    for i = 1, n do
        list[i] = {mult = i, span = ((n + 1 - i) / total) * (math.pi * 2)}
    end
    local a0, a1 = recomputeAngles(list)
    return list, a0, a1
end

local function addSectorTo(list, maxCap)
    local maxM = list[#list].mult
    if maxM >= maxCap then return end
    local count = #list + 1
    local newSpan = (math.pi * 2) / (count * (count + 1) * 0.5)
    local scale = (math.pi * 2 - newSpan) / (math.pi * 2)
    for _, s in ipairs(list) do
        s.span = s.span * scale
    end
    table.insert(list, {mult = maxM + 1, span = newSpan})
end

local function fortuneOn(list)
    if #list < 3 then return end
    local lowest = table.remove(list, 1)
    list[1].span = list[1].span + lowest.span * (2 / 3)
    list[#list].span = list[#list].span + lowest.span * (1 / 3)
end

function crankWheel.new()
    local self = setmetatable({
        maxCap = 11,
        charge = 0,
        visualCharge = 0,
        chargeVel = 0,
        holdTimer = 0,
        pulse = 0,
        glowTime = 0,
        sparks = {},
        fontZone = lg.newFont("assets/fonts/ZeroCool.ttf", 36),
        fontReadout = lg.newFont("assets/fonts/ZeroCool.ttf", 48),
    }, crankWheel)
    self.sectorList, self.startAngle, self.endAngle = makeInitial(2)
    return self
end

function crankWheel:getMaxMult()
    return self.sectorList[#self.sectorList].mult
end

function crankWheel:getMinMult()
    return self.sectorList[1].mult
end

function crankWheel:getSecondMult()
    return (self.sectorList[2] or self.sectorList[1]).mult
end

function crankWheel:canAddSector()
    return self:getMaxMult() < self.maxCap
end

function crankWheel:canWheelOfFortune()
    return #self.sectorList >= 3
end

function crankWheel:canThemeBreaker()
    return self:getMaxMult() >= 11 and self.maxCap < 22
end

function crankWheel:unlockThemeBreaker()
    self.maxCap = self.maxCap + 11
    self.pulse = 1
end

function crankWheel:getPreviewSectors(mode)
    local copy = {}
    for i, s in ipairs(self.sectorList) do
        copy[i] = {mult = s.mult, span = s.span}
    end
    if mode == "crank_it_up" then
        addSectorTo(copy, self.maxCap)
    elseif mode == "wheel_of_fortune" then
        fortuneOn(copy)
    end
    recomputeAngles(copy)
    return copy
end

function crankWheel:adjustSectors(delta)
    if delta > 0 then
        if self:getMaxMult() >= self.maxCap then return end
        local cur = self:getMultiplier()
        addSectorTo(self.sectorList, self.maxCap)
        self.startAngle, self.endAngle = recomputeAngles(self.sectorList)
        self.charge = self:chargeForMultiplier(cur)
        self.pulse = 0.85
    elseif delta < 0 and #self.sectorList > 2 then
        local cur = self:getMultiplier()
        local removed = table.remove(self.sectorList)
        local scale = (math.pi * 2) / (math.pi * 2 - removed.span)
        for _, s in ipairs(self.sectorList) do
            s.span = s.span * scale
        end
        self.startAngle, self.endAngle = recomputeAngles(self.sectorList)
        self.charge = self:chargeForMultiplier(math.min(self:getMaxMult(), cur))
        self.pulse = 0.75
    end
end

function crankWheel:applyWheelOfFortune()
    if #self.sectorList < 3 then return end
    local cur = self:getMultiplier()
    fortuneOn(self.sectorList)
    self.startAngle, self.endAngle = recomputeAngles(self.sectorList)
    self.charge = self:chargeForMultiplier(math.max(self:getMinMult(), cur))
    self.pulse = 1
end

function crankWheel:chargeForMultiplier(mult)
    local n = #self.sectorList
    local minM, maxM = self.sectorList[1].mult, self.sectorList[n].mult
    local m = clamp(mult, minM, maxM)
    local sweep = self.endAngle - self.startAngle
    if m >= maxM then return 1 end
    for i = 1, n - 1 do
        local s = self.sectorList[i]
        local nextM = self.sectorList[i + 1].mult
        if m <= nextM then
            local frac = (m - s.mult) / (nextM - s.mult)
            return clamp((lerp(s.a0, s.a1, frac) - self.startAngle) / sweep, 0, 1)
        end
    end
    return 1
end

-- crank multiplier lookup
function crankWheel:getMultiplierAtCharge(c)
    local n = #self.sectorList
    local angle = lerp(self.startAngle, self.endAngle, clamp(c, 0, 1))
    for i = 1, n do
        local s = self.sectorList[i]
        if angle <= s.a1 or i == n then
            if i == n then return s.mult end
            local t = clamp((angle - s.a0) / (s.a1 - s.a0), 0, 1)
            return lerp(s.mult, self.sectorList[i + 1].mult, t)
        end
    end
    return self.sectorList[1].mult
end

function crankWheel:getMultiplier()
    return self:getMultiplierAtCharge(self.charge)
end

function crankWheel:getActiveSectorIndex()
    local angle = lerp(self.startAngle, self.endAngle, clamp(self.visualCharge, 0, 1))
    for i = 1, #self.sectorList do
        if angle <= self.sectorList[i].a1 or i == #self.sectorList then
            return i
        end
    end
    return 1
end

function crankWheel:isOverdrive()
    return self:getMultiplier() > self.sectorList[1].mult + 0.5
end

function crankWheel:onDamage(amount, isKill)
    local gainScale = 1 / (0.5 + #self.sectorList * 0.3)
    local gain = ((amount or 1) * 0.05 + (isKill and 0.06 or 0)) * gainScale
    self.charge = math.min(1, self.charge + gain)
    self.holdTimer = 0.24
    self.pulse = math.min(1, self.pulse + (isKill and 0.65 or 0.25))

    if self:isOverdrive() then
        local count = isKill and 4 or 1
        for _ = 1, count do
            local a = math.random() * math.pi * 2
            local spd = 45 + math.random() * 95
            table.insert(self.sparks, {
                ox = math.cos(a) * 105,
                oy = math.sin(a) * 105,
                vx = math.cos(a) * spd,
                vy = math.sin(a) * spd,
                r = 3.5 + math.random() * 4,
                life = 0.22 + math.random() * 0.16,
                maxLife = 0.38,
            })
        end
    end
end

function crankWheel:update(dt, playerPower)
    self.glowTime = self.glowTime + dt
    self.pulse = math.max(0, self.pulse - dt * 6)

    if self.holdTimer > 0 then
        self.holdTimer = self.holdTimer - dt
    else
        local p = math.max(1, playerPower or 1)
        local powerScale = 1 + math.min(1.6, math.log(p) * 0.5)
        local decay = (0.16 + self.charge * 0.14) * powerScale
        self.charge = math.max(0, self.charge - decay * dt)
    end

    local jitter = (self.charge > 0.02) and (math.sin(self.glowTime * 7.5) * 0.007) or 0
    local target = clamp(self.charge + jitter, 0, 1)
    self.visualCharge = lerp(self.visualCharge, target, math.min(1, dt * 12))

    for i = #self.sparks, 1, -1 do
        local s = self.sparks[i]
        s.life = s.life - dt
        if s.life <= 0 then
            table.remove(self.sparks, i)
        else
            s.ox = s.ox + s.vx * dt
            s.oy = s.oy + s.vy * dt
            local damp = math.max(0, 1 - dt * 6)
            s.vx, s.vy = s.vx * damp, s.vy * damp
        end
    end
end

function crankWheel:drawMiniWheel(cx, cy, radius, list, alpha)
    local n = #list
    local a = alpha or 1
    lg.push()
    lg.translate(cx, cy)

    lg.setColor(0.05, 0.05, 0.11, a)
    lg.circle("fill", 0, 0, radius + 4)

    for i = 1, n do
        local s = list[i]
        local c = sectorColor(s.mult)
        lg.setColor(c[1], c[2], c[3], a)
        lg.arc("fill", "pie", 0, 0, radius, s.a0, s.a1, math.max(6, math.floor((s.span / (math.pi * 2)) * 48)))
    end

    lg.setColor(0.05, 0.05, 0.11, a)
    lg.setLineWidth(3.5)
    for i = 1, n do
        local a0 = list[i].a0
        lg.line(0, 0, math.cos(a0) * (radius + 1), math.sin(a0) * (radius + 1))
    end
    lg.circle("line", 0, 0, radius)

    lg.setFont(self.fontZone)
    local fh = self.fontZone:getHeight()
    for i = 1, n do
        local s = list[i]
        if s.span >= 0.22 or i == n or i == 1 then
            local ls = math.max(0.32, math.min(0.68, s.span / 1.1))
            local ld = lerp(radius * 0.76, radius * 0.56, math.min(1, s.span / 1.8))
            local lx, ly = math.cos(s.mid) * ld, math.sin(s.mid) * ld
            local txt = s.mult .. "X"
            local tw = self.fontZone:getWidth(txt)
            lg.setColor(0.05, 0.05, 0.11, 0.9 * a)
            lg.print(txt, lx + 1.5, ly + 1.5, 0, ls, ls, tw * 0.5, fh * 0.5)
            lg.setColor(1, 0.98, 1, a)
            lg.print(txt, lx, ly, 0, ls, ls, tw * 0.5, fh * 0.5)
        end
    end

    lg.setColor(0.05, 0.05, 0.11, a)
    lg.circle("fill", 0, 0, 12)
    lg.setColor(0.55, 0.62, 0.78, a)
    lg.circle("fill", 0, 0, 8)
    lg.pop()
end

function crankWheel:draw(w, h)
    local cx, cy = 168, h * 0.5
    local radius = 124
    local overdrive = self:isOverdrive()
    local maxOut = self.charge >= 0.96
    local pop = 1 + self.pulse * 0.075

    local n = #self.sectorList
    local crankAngle = self.startAngle + self.visualCharge * (self.endAngle - self.startAngle)
    local activeIdx = self:getActiveSectorIndex()

    lg.push()
    lg.translate(cx, cy)
    lg.scale(pop, pop)

    lg.push()
    lg.rotate(crankAngle * 0.5)
    lg.setColor(0.05, 0.05, 0.11, 1)
    for i = 1, 14 do
        lg.push()
        lg.rotate((i / 14) * math.pi * 2)
        lg.rectangle("fill", radius - 3, -11, 19, 22, 5, 5)
        lg.pop()
    end
    lg.circle("fill", 0, 0, radius + 7)

    lg.setColor(0.28, 0.32, 0.44, 1)
    for i = 1, 14 do
        lg.push()
        lg.rotate((i / 14) * math.pi * 2)
        lg.rectangle("fill", radius - 3, -7, 14, 14, 3.5, 3.5)
        lg.pop()
    end
    lg.circle("fill", 0, 0, radius + 1.5)
    lg.pop()

    lg.setColor(0.05, 0.05, 0.11, 1)
    lg.circle("fill", 0, 0, radius - 9)

    local dialR = radius - 14
    for i = 1, n do
        local s = self.sectorList[i]
        local c = sectorColor(s.mult)
        local boost = (i == activeIdx and i > 1) and 1.18 or ((i < activeIdx) and 0.92 or 0.78)
        if i == 1 then boost = 1 end
        lg.setColor(math.min(1, c[1] * boost), math.min(1, c[2] * boost), math.min(1, c[3] * boost), 1)
        lg.arc("fill", "pie", 0, 0, dialR, s.a0, s.a1, math.max(6, math.floor((s.span / (math.pi * 2)) * 56)))
    end

    lg.setColor(0.05, 0.05, 0.11, 1)
    lg.setLineWidth(5.5)
    for i = 1, n do
        local a0 = self.sectorList[i].a0
        lg.line(0, 0, math.cos(a0) * (dialR + 1), math.sin(a0) * (dialR + 1))
    end
    lg.circle("line", 0, 0, dialR)

    lg.setFont(self.fontZone)
    local fh = self.fontZone:getHeight()
    for i = 1, n do
        local s = self.sectorList[i]
        if s.span >= 0.14 or i == n or i == 1 then
            local ls = math.max(0.38, math.min(1, s.span / 0.72))
            local ld = lerp(dialR * 0.76, dialR * 0.56, math.min(1, s.span / 1.8))
            local lx, ly = math.cos(s.mid) * ld, math.sin(s.mid) * ld
            local txt = s.mult .. "X"
            local tw = self.fontZone:getWidth(txt)
            lg.setColor(0.05, 0.05, 0.11, 0.92)
            lg.print(txt, lx + 2, ly + 2, 0, ls, ls, tw * 0.5, fh * 0.5)
            if i == activeIdx then
                lg.setColor(1, 0.96, 1, 1)
            else
                lg.setColor(0.84, 0.88, 0.98, 0.78)
            end
            lg.print(txt, lx, ly, 0, ls, ls, tw * 0.5, fh * 0.5)
        end
    end

    lg.push()
    lg.rotate(crankAngle)
    local armLen = radius - 22
    lg.setColor(0.05, 0.05, 0.11, 1)
    lg.rectangle("fill", -8, -11, armLen + 10, 22, 10, 10)
    lg.setColor(0.76, 0.82, 0.92, 1)
    lg.rectangle("fill", -4, -6.5, armLen + 4, 13, 6.5, 6.5)

    lg.setColor(0.05, 0.05, 0.11, 1)
    lg.circle("fill", armLen, 0, 20.5)
    lg.setColor(0.86, 0.34, 1.0, 1)
    lg.circle("fill", armLen, 0, 14.5)
    lg.setColor(1, 0.82, 1, 1)
    lg.circle("fill", armLen - 3.5, -3.5, 5.5)

    lg.setColor(0.05, 0.05, 0.11, 1)
    for k = 1, 6 do
        lg.push()
        lg.rotate((k / 6) * math.pi * 2)
        lg.rectangle("fill", -6, -30, 12, 60, 4, 4)
        lg.pop()
    end
    lg.circle("fill", 0, 0, 26)
    lg.setColor(0.36, 0.42, 0.56, 1)
    for k = 1, 6 do
        lg.push()
        lg.rotate((k / 6) * math.pi * 2)
        lg.rectangle("fill", -3.5, -26.5, 7, 53, 2.5, 2.5)
        lg.pop()
    end
    lg.circle("fill", 0, 0, 21.5)
    lg.setColor(0.64, 0.72, 0.88, 1)
    lg.circle("fill", 0, 0, 13.5)
    lg.setColor(0.92, 0.96, 1.0, 1)
    lg.circle("fill", -3.5, -3.5, 4.8)
    lg.pop()

    lg.setBlendMode("add")
    for _, s in ipairs(self.sparks) do
        local a = s.life / s.maxLife
        lg.setColor(0.95, 0.55, 1.0, a)
        lg.circle("fill", s.ox, s.oy, s.r * a)
    end
    lg.setBlendMode("alpha")
    lg.pop()

    local multText = string.format("%.1fX", self:getMultiplier())
    local r, g, b = 0.76, 0.88, 1.0
    if maxOut then
        r, g, b = 1.0, 0.92, 1.0
    elseif overdrive then
        r, g, b = 0.94, 0.64, 1.0
    end
    util.outlinedText(self.fontReadout, multText, cx, cy + radius + 46, r, g, b, 1, 2)
end

return crankWheel
