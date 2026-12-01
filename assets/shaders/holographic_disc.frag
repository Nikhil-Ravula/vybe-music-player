#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uBass;
uniform float uMid;
uniform float uTreble;
uniform float uBeat;
uniform float uIntensity;
uniform vec3 uColorA;
uniform vec3 uColorB;
uniform vec3 uColorC;

out vec4 fragColor;

void main() {
    vec2 uv = (FlutterFragCoord().xy - 0.5 * uSize) / min(uSize.x, uSize.y);
    float r = length(uv);
    float a = atan(uv.y, uv.x);

    vec3 col = vec3(0.015, 0.022, 0.045);

    // Holographic orbital rings pulsing with bass & beat
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float radius = 0.26 + fi * 0.09 + uBass * (0.04 + fi * 0.015) + uBeat * 0.025;
        float wobble = sin(a * (4.0 + fi * 2.0) + uTime * (1.2 + fi * 0.4)) * (0.008 + uMid * 0.022) * uIntensity;
        float d = abs(r - (radius + wobble));
        float glow = (0.004 + uTreble * 0.005) / max(d, 0.002);
        vec3 ringCol = (i == 0) ? uColorA : ((i == 1) ? uColorB : uColorC);
        col += ringCol * clamp(glow * 0.45, 0.0, 1.8);
    }

    // Iridescent sweep beam
    float sweep = pow(max(0.0, cos(a - uTime * 1.4)), 6.0) * (0.12 + uBeat * 0.3);
    col += mix(uColorA, uColorC, 0.5) * sweep * smoothstep(0.18, 0.48, r) * (1.0 - smoothstep(0.42, 0.68, r));

    // Subtle holographic scanlines
    float scan = 0.92 + 0.08 * sin(FlutterFragCoord().y * 1.5 + uTime * 6.0);
    col *= scan;

    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}

