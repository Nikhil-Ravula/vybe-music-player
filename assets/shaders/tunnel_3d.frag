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

    // Smooth continuous rotation (never multiplies uTime by fluctuating audio values)
    float rot = uTime * 0.20 + sin(uTime * 0.35) * 0.12 * uMid;
    float c = cos(rot);
    float s = sin(rot);
    uv = mat2(c, -s, s, c) * uv;

    float r = length(uv);
    float angle = atan(uv.y, uv.x);

    // Octagonal tunnel distance metric
    float sides = 8.0;
    float sector = 6.2831853 / sides;
    float polyR = r * cos(mod(angle + 3.14159265, sector) - 0.5 * sector);
    float safeR = max(polyR, 0.032);

    // Monotonic forward flight along Z (uTime is already integrated by audio speed on CPU)
    float depth = (0.48 / safeR) + uTime;

    // Concentric depth rings pulsing cleanly in brightness & thickness on bass/beats
    float ringPattern = abs(fract(depth * 1.25) - 0.5);
    float ringWidth = 0.018 + uBass * 0.026 + uBeat * 0.028;
    float ringGlow = ringWidth / max(ringPattern, 0.012);
    ringGlow = clamp(ringGlow * 0.36, 0.0, 2.0);

    // Radial corridor beams reacting to midrange & treble
    float rayPattern = abs(fract((angle / 6.2831853) * sides) - 0.5);
    float rayGlow = (0.014 + uTreble * 0.026) / max(rayPattern, 0.014);
    rayGlow = clamp(rayGlow * 0.28, 0.0, 1.5);

    float colorPhase = sin(depth * 0.65) * 0.5 + 0.5;
    vec3 tunnelCol = mix(uColorB, uColorA, colorPhase);
    tunnelCol = mix(tunnelCol, uColorC, clamp(uMid * 0.45 + uTreble * 0.35, 0.0, 0.85));

    float fade = smoothstep(0.035, 0.28, r);
    vec3 col = vec3(0.012, 0.018, 0.040);
    col += tunnelCol * (ringGlow + rayGlow) * fade * (0.45 + uIntensity * 0.65);

    // Core horizon flare pulsing cleanly with bass & beat
    float core = exp(-r * (4.4 - uBeat * 1.4)) * (0.20 + uBass * 0.55 + uBeat * 0.35);
    col += mix(uColorA, vec3(1.0), 0.30) * core;

    fragColor = vec4(clamp(col, 0.0, 1.0), 1.0);
}
