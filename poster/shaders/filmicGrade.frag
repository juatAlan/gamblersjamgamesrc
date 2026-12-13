uniform vec3 shadowTint;
uniform vec3 highlightTint;
uniform float exposure;
uniform float gradeContrast;
uniform float time;

vec3 acesToneMap(vec3 x) {
    float a = 2.51;
    float b = 0.03;
    float c = 2.43;
    float d = 0.59;
    float e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec3 col = Texel(tex, tc).rgb * exposure;
    col = acesToneMap(col);
    float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
    float shadowMask = pow(1.0 - smoothstep(0.0, 0.55, luma), 1.4);
    float highlightMask = pow(smoothstep(0.35, 1.0, luma), 1.2);
    col = mix(col, col * shadowTint, shadowMask * 0.55);
    col = mix(col, col * highlightTint, highlightMask * 0.45);
    col = (col - 0.5) * gradeContrast + 0.5;
    float n1 = hash12(sc + fract(time * 7.13));
    float n2 = hash12(sc + fract(time * 13.71) + 17.0);
    col += (n1 - n2) * (1.0 / 255.0);
    return vec4(clamp(col, 0.0, 1.0), 1.0);
}
