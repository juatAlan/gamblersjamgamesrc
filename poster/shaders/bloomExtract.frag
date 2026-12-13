uniform float threshold;
uniform float softKnee;

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec4 pixel = Texel(tex, tc);
    float luma = dot(pixel.rgb, vec3(0.2126, 0.7152, 0.0722));
    float knee = max(threshold * softKnee, 0.0001);
    float soft = luma - threshold + knee;
    soft = clamp(soft, 0.0, 2.0 * knee);
    soft = (soft * soft) / (4.0 * knee);
    float contribution = max(soft, luma - threshold);
    contribution /= max(luma, 0.0001);
    vec3 bright = pixel.rgb * clamp(contribution, 0.0, 2.0);
    return vec4(bright, 1.0);
}
