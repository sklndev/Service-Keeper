#version 460 core

// One direction of a blur that grows towards the bottom edge and starts from
// exactly nothing, so it has no visible beginning. Adapted from the AGSL blur in
// bikram-agarwal/FilePipe (GPLv3).

precision highp float;

#include <flutter/runtime_effect.glsl>

// No y flip for OpenGL ES, whatever ImageFilter.shader's docs say: the engine
// hands the backdrop over upright, and flipping mirrors the screen.

uniform vec2 uSize;
uniform vec2 uDirection;
uniform float uBottom;
uniform float uHeight;
uniform float uRadius;
uniform sampler2D uBackdrop;

out vec4 fragColor;

vec4 behind(vec2 at) {
  vec2 uv = clamp(at, vec2(0.5), uSize - vec2(0.5)) / uSize;
  return texture(uBackdrop, uv);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  float progress = 1.0 - clamp((uBottom - frag.y) / uHeight, 0.0, 1.0);
  float radius = pow(progress, 1.5) * uRadius;

  const int kSamples = 12;
  vec4 sum = behind(frag);
  float weights = 1.0;
  for (int i = 1; i <= kSamples; i++) {
    float t = float(i) / float(kSamples);
    float weight = exp(-3.0 * t * t);
    sum += (behind(frag + uDirection * t * radius) +
            behind(frag - uDirection * t * radius)) * weight;
    weights += 2.0 * weight;
  }
  fragColor = sum / weights;
}
