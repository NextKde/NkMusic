#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    vec2 imageSize;
    float radius;
};
layout(binding = 1) uniform sampler2D source;

float roundedBoxSdf(vec2 p, vec2 halfSize, float r) {
    vec2 q = abs(p) - halfSize + vec2(r);
    return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
    vec2 safeItem = max(itemSize, vec2(1.0));
    vec2 safeImg = max(imageSize, vec2(1.0));
    float itemAspect = safeItem.x / safeItem.y;
    float imgAspect = safeImg.x / safeImg.y;
    vec2 uv = qt_TexCoord0;
    if (imgAspect > itemAspect) {
        float scale = itemAspect / imgAspect;
        uv.x = (uv.x - 0.5) * scale + 0.5;
    } else {
        float scale = imgAspect / itemAspect;
        uv.y = (uv.y - 0.5) * scale + 0.5;
    }
    vec2 halfSize = safeItem * 0.5;
    float r = clamp(radius, 0.0, min(halfSize.x, halfSize.y));
    float dist = roundedBoxSdf((qt_TexCoord0 - 0.5) * safeItem, halfSize, r);
    float aa = max(fwidth(dist), 0.5);
    float mask = 1.0 - smoothstep(-aa, aa, dist);
    vec4 tex = texture(source, clamp(uv, 0.0, 1.0));
    fragColor = tex * (mask * qt_Opacity);
}
