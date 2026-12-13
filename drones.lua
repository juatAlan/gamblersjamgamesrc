-- sentry drones
local util = require("util")

local drones = {}

function drones.new()
    local self = {
        list = {},
        bolts = {},
        orbitTime = 0,
        justFired = false,
    }

    function self:syncCount(count)
        local target = math.min(8, math.max(0, count))
        while #self.list < target do
            table.insert(self.list, {
                x = 0,
                y = 0,
                fireTimre = math.random() * 0.4,
                recoil = 0,
                aimAngle = 0,
                initialized = false,
            })
        end
    end

    function self:update(dt, player, enemyList, wheelMult)
        self.orbitTime = self.orbitTime + dt
        self.justFired = false
        local count = #self.list
        local fireRate = player:getStat("droneFireRate", wheelMult)
        local dmg = player:getStat("droneDamage", wheelMult)
        local interval = 0.72 / fireRate

        for i, d in ipairs(self.list) do
            local angle = self.orbitTime * 2.1 + ((i - 1) / count) * math.pi * 2
            local rx = 56 + (count > 4 and (i % 2) * 16 or 0)
            local tx = player.x + math.cos(angle) * rx
            local ty = (player.y - 32) + math.sin(angle) * (rx * 0.72) + math.sin(self.orbitTime * 4.5 + i) * 4

            if not d.initialized then
                d.x, d.y, d.initialized = tx, ty, true
            else
                local k = math.min(1, dt * 14)
                d.x = util.lerp(d.x, tx, k)
                d.y = util.lerp(d.y, ty, k)
            end

            d.recoil = math.max(0, d.recoil - dt * 6)
            d.fireTimre = d.fireTimre - dt

            if d.fireTimre <= 0 and #enemyList > 0 then
                local near = {}
                for _, e in ipairs(enemyList) do
                    local dx, dy = e.x - d.x, (e.y - 20) - d.y
                    if dx * dx + dy * dy <= 760 * 760 then
                        table.insert(near, e)
                    end
                end

                if #near > 0 then
                    local pick = near[math.random(#near)]
                    local aim = math.atan2((pick.y - 20) - d.y, pick.x - d.x)
                    d.aimAngle = aim
                    d.recoil = 1
                    self.justFired = true
                    d.fireTimre = interval * (0.9 + math.random() * 0.2)
                    local spd = 1180
                    table.insert(self.bolts, {
                        x = d.x + math.cos(aim) * 12,
                        y = d.y + math.sin(aim) * 12,
                        prevX = d.x,
                        prevY = d.y,
                        vx = math.cos(aim) * spd,
                        vy = math.sin(aim) * spd,
                        damage = dmg,
                        life = 0.85,
                        size = 4.6,
                    })
                else
                    d.fireTimre = 0.15
                end
            end
        end

        for i = #self.bolts, 1, -1 do
            local b = self.bolts[i]
            b.life = b.life - dt
            b.prevX, b.prevY = b.x, b.y
            b.x = b.x + b.vx * dt
            b.y = b.y + b.vy * dt
            if b.life <= 0 then
                table.remove(self.bolts, i)
            end
        end
    end

    function self:draw(mood)
        local ink = mood.outlineColor
        local g = love.graphics

        for _, b in ipairs(self.bolts) do
            g.setColor(0.38, 0.94, 1.0, 0.40)
            g.setLineWidth(b.size * 1.5)
            g.line(b.prevX, b.prevY, b.x, b.y)

            g.setColor(ink[1], ink[2], ink[3], 1)
            g.setLineWidth(b.size * 1.1)
            g.line(b.prevX * 0.45 + b.x * 0.55, b.prevY * 0.45 + b.y * 0.55, b.x, b.y)

            g.setColor(0.42, 0.98, 1.0, 1)
            g.setLineWidth(b.size * 0.7)
            g.line(b.prevX * 0.45 + b.x * 0.55, b.prevY * 0.45 + b.y * 0.55, b.x, b.y)

            g.setColor(1, 1, 1, 1)
            g.circle("fill", b.x, b.y, b.size * 0.45)
        end

        for _, d in ipairs(self.list) do
            local dx = d.x - math.cos(d.aimAngle) * d.recoil * 4.5
            local dy = d.y - math.sin(d.aimAngle) * d.recoil * 4.5

            g.setColor(ink[1], ink[2], ink[3], 0.28)
            g.ellipse("fill", dx, dy + 24, 10, 4.5)

            g.push()
            g.translate(dx, dy)

            g.setColor(ink[1], ink[2], ink[3], 1)
            g.circle("fill", 0, 0, 13.5)
            g.rectangle("fill", -17, -4, 34, 8, 4, 4)

            g.setColor(0.28, 0.32, 0.46, 1)
            g.rectangle("fill", -14, -2.5, 28, 5, 2.5, 2.5)
            g.setColor(0.36, 0.40, 0.56, 1)
            g.circle("fill", 0, 0, 10.5)

            local ex = math.cos(d.aimAngle) * 2.5
            local ey = math.sin(d.aimAngle) * 2.5
            g.setColor(ink[1], ink[2], ink[3], 1)
            g.circle("fill", ex, ey, 6.2)
            g.setColor(0.42, 0.96, 1.0, 1)
            g.circle("fill", ex, ey, 4.4)
            g.setColor(1, 1, 1, 0.92)
            g.circle("fill", ex - 1.2, ey - 1.2, 1.7)

            g.pop()
        end
    end

    return self
end

return drones
