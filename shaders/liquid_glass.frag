#version 460 core

// Liquid glass for what floats: clear in the middle, bending what is behind it
// in a narrow band at the rim. One light makes a bright hairline where it
// enters, shade just inside that, and a pool of light on the far side. Began as
// the AGSL lens in bikram-agarwal/FilePipe (GPLv3).

precision highp float;

#include <flutter/runtime_effect.glsl>

// No y flip for OpenGL ES, whatever ImageFilter.shader's docs say: the engine
// hands the backdrop over upright, and flipping mirrors the screen.

uniform vec2 uSize;
uniform vec4 uRect;
uniform vec4 uTint;
uniform float uRadius;
uniform float uDark;
uniform float uDpr;
uniform vec2 uLight;
uniform sampler2D uBackdrop;

out vec4 fragColor;

float roundedBox(vec2 p, vec2 halfSize) {
  vec2 q = abs(p) - halfSize + vec2(uRadius);
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - uRadius;
}

vec3 behind(vec2 at) {
  vec2 uv = clamp(at / uSize, vec2(0.0), vec2(1.0));
  return texture(uBackdrop, uv).rgb;
}

// Softened, so words behind the bar don't fight the icons on it.
vec3 soft(vec2 at, float s) {
  return behind(at) * 0.28 +
      (behind(at + vec2(s, 0.0)) + behind(at - vec2(s, 0.0)) +
       behind(at + vec2(0.0, s)) + behind(at - vec2(0.0, s))) * 0.12 +
      (behind(at + vec2(s, s)) + behind(at - vec2(s, s)) +
       behind(at + vec2(s, -s)) + behind(at + vec2(-s, s))) * 0.06;
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 halfSize = uRect.zw * 0.5;
  vec2 p = frag - uRect.xy - halfSize;
  float depth = max(-roundedBox(p, halfSize), 0.0) / uDpr;

  vec2 grad = vec2(
      roundedBox(p + vec2(1.0, 0.0), halfSize) - roundedBox(p - vec2(1.0, 0.0), halfSize),
      roundedBox(p + vec2(0.0, 1.0), halfSize) - roundedBox(p - vec2(0.0, 1.0), halfSize));
  vec2 normal = length(grad) > 0.0001 ? normalize(grad) : vec2(0.0);

  // Like the edge of a lens: steep at the very rim, flat soon after.
  float rim = 1.0 - clamp(depth / 13.0, 0.0, 1.0);
  float bend = rim * rim * rim;
  vec2 pull = -normal * bend * 34.0 * uDpr;
  vec2 fringe = normal * bend * 7.0 * uDpr;
  float s = mix(1.7, 0.8, rim) * uDpr;

  vec3 color = vec3(
      soft(frag + pull - fringe, s).r,
      soft(frag + pull, s).g,
      soft(frag + pull + fringe, s).b);

  float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
  color = clamp(mix(vec3(luma), color, 1.18), 0.0, 1.0);
  color = mix(color, uTint.rgb, uTint.a * (1.0 - 0.6 * bend));

  float facing = dot(normal, uLight);
  float enters = max(facing, 0.0);
  float leaves = max(-facing, 0.0);

  float shade = exp(-pow((depth - 6.0) / 5.0, 2.0)) * enters;
  color *= 1.0 - shade * mix(0.10, 0.22, uDark);

  float pool = max(dot(p / halfSize.y, -uLight), 0.0);
  color += exp(-pow((depth - 9.0) / 9.0, 2.0)) * leaves * leaves *
      min(pool, 1.0) * mix(0.16, 0.10, uDark);

  float hair = clamp(1.3 - depth, 0.0, 1.0);
  color += hair * (0.10 + 0.85 * enters * enters + 0.55 * leaves * leaves) *
      mix(0.9, 0.62, uDark);

  fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
