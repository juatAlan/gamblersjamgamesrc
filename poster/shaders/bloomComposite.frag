uniform Image bloomTex;
uniform float bloomIntensity;
uniform vec3 sunColor;
uniform float sunGlow;
uniform float time;

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec3 base = Texel(tex, tc).rgb;
    vec3 bloom = Texel(bloomTex, tc).rgb;
    vec2 sunPos = vec2(0.84, 0.14);
    vec2 d = tc - sunPos;
    float dist = length(d * vec2(1.4, 1.0));
    float radialGlow = exp(-dist * 2.15) * sunGlow;
    float angle = atan(d.y, d.x);
    float rays = sin(angle * 7.0 + time * 0.25) * 0.5 + 0.5;
    rays *= sin(angle * 13.0 - time * 0.18) * 0.5 + 0.5;
    float shaft = exp(-dist * 1.45) * (0.35 + 0.65 * rays) * sunGlow * 0.45;
    vec3 combined = base + bloom * bloomIntensity + sunColor * (radialGlow + shaft);
    return vec4(combined, 1.0);
}
