local poster = require("poster")
local meadow = require("meadow")

local world
local sceneCanvas, bloomCanvas, bloomOut, bloomChain, postChain
local elapsed = 0

local mood = {
    outlineColor = {0.06, 0.10, 0.18},
    groundDeep = {0.08, 0.22, 0.28},
    groundMid = {0.14, 0.35, 0.34},
    groundWarm = {0.22, 0.46, 0.36},
    sunHighlight = {0.72, 0.86, 1.00},
    grassRoot = {0.13, 0.32, 0.32},
    grassMid = {0.20, 0.45, 0.38},
    grassTip = {0.38, 0.67, 0.48},
    rockBase = {0.28, 0.33, 0.42},
    rockTop = {0.44, 0.49, 0.58},
    mossColor = {0.20, 0.46, 0.38},
    bushDark = {0.09, 0.24, 0.28},
    bushLight = {0.19, 0.44, 0.39},
    stemColor = {0.15, 0.38, 0.32},
    flowerLit = {0.82, 0.88, 1.00},
    cloudShadow = {0.58, 0.66, 0.86},
    cloudStrength = 0.34,
    moteColor = {1.00, 0.88, 0.36},
    moteIntensity = 1.65,
    bloomThreshold = 0.48,
    bloomKnee = 0.56,
    bloomIntensity = 0.94,
    sunColor = {0.48, 0.64, 0.96},
    sunGlow = 0.11,
    exposure = 1.18,
    gradeContrast = 1.07,
    shadowTint = {0.78, 0.86, 1.12},
    highlightTint = {1.06, 0.98, 0.86},
    saturation = 1.20,
    rgbMix = {0.95, 0.98, 1.06},
    aberration = 1.6,
    vignetteRadius = 0.88,
    vignetteSoftness = 0.58,
    vignetteOpacity = 0.40,
    vignetteColor = {0.03, 0.05, 0.12},
}

local function setupPipelines(w, h)
    -- half res bloom
    local bw = math.floor(w * 0.5)
    local bh = math.floor(h * 0.5)

    sceneCanvas = poster.new(w, h)
    sceneCanvas:setWrap("clamp")

    bloomCanvas = poster.new(bw, bh)
    bloomCanvas:setWrap("clamp")

    bloomOut = love.graphics.newCanvas(bw, bh)
    bloomOut:setFilter("linear", "linear")
    bloomOut:setWrap("clamp", "clamp")

    poster:sendImageSize(w, h)

    bloomChain = poster.newChain(
        {"horizontalBlur", "verticalBlur", "horizontalBlur", "verticalBlur"},
        {
            {"horizontalBlur", "imageSize", {bw, bh}},
            {"horizontalBlur", "amount", 1.8},
            {"verticalBlur", "imageSize", {bw, bh}},
            {"verticalBlur", "amount", 1.8},
        }
    )

    postChain = poster.newChain(
        {"bloomComposite", "filmicGrade", "saturation", "rgbMix", "chromaticAberrationRadius", "vignette"},
        {}
    )
end

function love.load()
    if love.system.getOS() ~= "Web" then
        love.window.setFullscreen(true, "desktop")
    end
    local w, h = love.graphics.getDimensions()
    world = meadow.new()
    setupPipelines(w, h)
end

function love.resize(w, h)
    setupPipelines(w, h)
end

function love.update(dt)
    local step = math.min(dt, 0.05)
    elapsed = elapsed + step
    local w, h = love.graphics.getDimensions()
    world:update(step, w, h)
end

function love.keypressed(key)
    if key == "escape" then
        love.event.quit()
    elseif key == "[" then
        world:adjustWheelSectors(-1)
    elseif key == "]" then
        world:adjustWheelSectors(1)
    end
end

function love.wheelmoved(_, y)
    world:adjustZoom(y * 0.12)
end

function love.draw()
    local w, h = love.graphics.getDimensions()

    if not sceneCanvas or sceneCanvas.width ~= w or sceneCanvas.height ~= h then
        setupPipelines(w, h)
    end

    sceneCanvas:drawTo(function()
        love.graphics.clear(0, 0, 0, 1)
        world:draw(w, h, mood)
    end)

    bloomCanvas:drawTo(function()
        love.graphics.clear(0, 0, 0, 1)
        love.graphics.setColor(1, 1, 1, 1)
        poster:send("bloomExtract", "threshold", mood.bloomThreshold)
        poster:send("bloomExtract", "softKnee", mood.bloomKnee)
        love.graphics.setShader(poster.loaded_shaders["bloomExtract"])
        love.graphics.draw(sceneCanvas.main, 0, 0, 0, bloomCanvas.width / w, bloomCanvas.height / h)
        love.graphics.setShader()
    end)

    love.graphics.setCanvas(bloomOut)
    love.graphics.clear(0, 0, 0, 1)
    love.graphics.setColor(1, 1, 1, 1)
    bloomCanvas:draw(bloomChain)
    love.graphics.setCanvas()

    postChain.settings = {
        {"bloomComposite", "bloomTex", bloomOut},
        {"bloomComposite", "bloomIntensity", mood.bloomIntensity},
        {"bloomComposite", "sunColor", mood.sunColor},
        {"bloomComposite", "sunGlow", mood.sunGlow},
        {"bloomComposite", "time", elapsed},
        {"filmicGrade", "shadowTint", mood.shadowTint},
        {"filmicGrade", "highlightTint", mood.highlightTint},
        {"filmicGrade", "exposure", mood.exposure},
        {"filmicGrade", "gradeContrast", mood.gradeContrast},
        {"filmicGrade", "time", elapsed},
        {"saturation", "amount", mood.saturation},
        {"rgbMix", "rgb", mood.rgbMix},
        {"chromaticAberrationRadius", "position", {w * 0.5, h * 0.5}},
        {"chromaticAberrationRadius", "offset", mood.aberration + (world.abberationPulse or 0)},
        {"chromaticAberrationRadius", "imageSize", {w, h}},
        {"vignette", "radius", mood.vignetteRadius},
        {"vignette", "softness", mood.vignetteSoftness},
        {"vignette", "opacity", mood.vignetteOpacity},
        {"vignette", "color", mood.vignetteColor},
    }
    love.graphics.setColor(1, 1, 1, 1)
    sceneCanvas:draw(postChain)
end
