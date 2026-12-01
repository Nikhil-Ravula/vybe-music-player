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
    float aspect = uSize.x / max(uSize.y, 1.0);
    vec2 p = vec2(uv.x * 1.15, uv.y);

    vec3 col = vec3(0.015, 0.022, 0.048);

    // Ambient radial glow driven by bass & beat
    float dist = length(p);
    float centerGlow = exp(-dist * (2.6 - uBass * 1.1)) * (0.18 + uBeat * 0.35);
    col += mix(uColorB, uColorA, 0.5) * centerGlow;

    // 5 harmonic neon ribbons modulated by bass, mid, and treble
    for (int i = 0; i < 5; i++) {
        float fi = float(i);
        float freq = 2.4 + fi * 1.35 + uTreble * 1.2;
        float speed = 0.85 + fi * 0.28;
        float amp = (0.09 + uMid * 0.19 + uBass * 0.12) * uIntensity * (1.0 - fi * 0.11);

        float wave = sin(p.x * freq + uTime * speed + fi * 1.2) * amp
                   + cos(p.x * (freq * 1.7) - uTime * (speed * 0.8)) * (amp * 0.35 * (0.4 + uTreble));
        float offset = (fi - 2.0) * 0.11 * (1.0 + uBass * 0.45);
        float d = abs(p.y - (wave + offset));

        float thickness = 0.005 + uBass * 0.010 + uBeat * 0.008;
        float glow = thickness / max(d, 0.0018);
        glow = pow(clamp(glow * 0.55, 0.0, 2.2), 1.45);

        vec3 waveCol = mix(uColorA, uColorB, fi / 4.0);
        if (i == 4) waveCol = mix(waveCol, uColorC, 0.7);
        col += waveCol * glow * 0.42;
    }

    // Subtle horizontal horizon vignette
    float vig = 1.0 - smoothstep(0.45, 1.35, length(uv / vec2(aspect, 1.0)) * 0.85);
    col *= (0.72 + 0.28 * vig);

    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}

