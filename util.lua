local util = {}

function util.clamp(x, lo, hi)
    if x < lo then return lo end
    if x > hi then return hi end
    return x
end

function util.lerp(a, b, t)
    return a + (b - a) * t
end

function util.outlinedText(font, text, x, y, r, g, b, a, outline, sx, sy)
    love.graphics.setFont(font)
    local ox = font:getWidth(text) * 0.5
    local oy = font:getHeight() * 0.5
    local scx = sx or 1
    local scy = sy or scx
    local px = outline or 2
    love.graphics.setColor(0.04, 0.04, 0.10, a or 1)
    for dx = -px, px, px do
        for dy = -px, px, px do
            if dx ~= 0 or dy ~= 0 then
                love.graphics.print(text, x + dx, y + dy, 0, scx, scy, ox, oy)
            end
        end
    end
    love.graphics.setColor(r, g, b, a or 1)
    love.graphics.print(text, x, y, 0, scx, scy, ox, oy)
end

return util
