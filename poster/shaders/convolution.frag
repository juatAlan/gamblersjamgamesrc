#define MAX_KERNEL 25

uniform vec2 imageSize;
uniform int kernelWidth;
uniform int kernelHeight;
uniform float kernel[MAX_KERNEL];

vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
    vec4 sum = vec4(0.0);

    int w = kernelWidth / 2;
    int h = kernelHeight / 2;
    for (int x = -2; x <= 2; x++) {
        for (int y = -2; y <= 2; y++) {
            if (x >= -w && x <= w && y >= -h && y <= h) {
                sum += Texel(tex, tc + vec2(float(x) / imageSize.x, float(y) / imageSize.y)) * kernel[(x + 2) * 5 + (y + 2)];
            }
        }
    }

    return sum;
}
