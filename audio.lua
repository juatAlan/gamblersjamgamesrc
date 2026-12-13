-- sfx & ost
local function loadBank(paths)
    local out = {}
    for i = 1, #paths do
        out[i] = love.audio.newSource(paths[i], "static")
    end
    return out
end

return {
    new = function()
        local a = {
            ost = love.audio.newSource("assets/music/ost.mp3", "stream"),
            targetOstVol = 0.28,
            ostVol = 0.28,
            banks = {
                shoot = loadBank({
                    "assets/sfx/impact_punch_heavy_000.ogg",
                    "assets/sfx/impact_punch_heavy_001.ogg",
                    "assets/sfx/impact_punch_heavy_002.ogg",
                }),
                drone = loadBank({
                    "assets/sfx/laser_retro_000.ogg",
                    "assets/sfx/laser_retro_001.ogg",
                }),
                hit = loadBank({
                    "assets/sfx/impact_metal_000.ogg",
                    "assets/sfx/impact_metal_001.ogg",
                }),
                explode = loadBank({
                    "assets/sfx/explosion_crunch_000.ogg",
                    "assets/sfx/explosion_crunch_001.ogg",
                    "assets/sfx/explosion_crunch_002.ogg",
                }),
                wave = loadBank({"assets/sfx/low_frequency_explosion_000.ogg"}),
                xp = loadBank({
                    "assets/sfx/glass_004.wav",
                    "assets/sfx/glass_005.wav",
                }),
                levelUp = loadBank({"assets/sfx/confirmation_002.wav"}),
                hover = loadBank({
                    "assets/sfx/click_001.wav",
                    "assets/sfx/click_002.wav",
                }),
                pick = loadBank({"assets/sfx/confirmation_001.wav"}),
                hurt = loadBank({"assets/sfx/error_004.wav"}),
            }
        }
        a.ost:setLooping(true)
        a.ost:setVolume(0.28)
        a.ost:play()

        function a:setMusicDuck(ducked)
            self.targetOstVol = ducked and 0.14 or 0.28
        end

        function a:update(dt)
            self.ostVol = self.ostVol + (self.targetOstVol - self.ostVol) * math.min(1, dt * 6)
            self.ost:setVolume(self.ostVol)
        end

        function a:play(name, vol, pitch)
            local bank = self.banks[name]
            if not bank then return end
            local s = bank[math.random(#bank)]:clone()
            s:setVolume(vol or 0.3)
            s:setPitch(pitch or 1)
            s:play()
        end

        return a
    end
}
