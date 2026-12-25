#version 460 core

// Liquid glass for the floating bar: bends what is behind it near the rim, with
// a little colour fringing and a lit edge. Adapted from the AGSL lens in
// bikram-agarwal/FilePipe (GPLv3).

precision highp float;

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform vec4 uRect;
uniform vec4 uTint;
uniform float uRadius;
uniform float uDark;
uniform float uDpr;
uniform sampler2D uBackdrop;

out vec4 fragColor;

float roundedBox(vec2 p, vec2 halfSize) {
  vec2 q = abs(p) - halfSize + vec2(uRadius);
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - uRadius;
}

vec3 behind(vec2 at) {
  vec2 uv = clamp(at / uSize, vec2(0.0), vec2(1.0));
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uBackdrop, uv).rgb;
}

// Softened, so words behind the bar don't fight the icons on it.
vec3 soft(vec2 at) {
  float s = 2.2 * uDpr;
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
  float depth = max(-roundedBox(p, halfSize), 0.0);

  vec2 grad = vec2(
      roundedBox(p + vec2(1.0, 0.0), halfSize) - roundedBox(p - vec2(1.0, 0.0), halfSize),
      roundedBox(p + vec2(0.0, 1.0), halfSize) - roundedBox(p - vec2(0.0, 1.0), halfSize));
  vec2 normal = length(grad) > 0.0001 ? normalize(grad) : vec2(0.0);

  float rim = 1.0 - clamp(depth / (16.0 * uDpr), 0.0, 1.0);
  float bend = rim * rim * (3.0 - 2.0 * rim);
  vec2 pull = -normal * bend * 30.0 * uDpr;
  vec2 fringe = normal * bend * 4.5 * uDpr;

  vec3 color = vec3(
      soft(frag + pull - fringe).r,
      soft(frag + pull).g,
      soft(frag + pull + fringe).b);

  float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
  color = clamp(mix(vec3(luma), color, 1.22), 0.0, 1.0);
  color = mix(color, uTint.rgb, uTint.a);

  float glow = exp(-depth / uDpr * 0.9);
  float lit = max(dot(-normal, normalize(vec2(-0.55, -0.84))), 0.0);
  float bounce = max(dot(-normal, normalize(vec2(0.55, 0.84))), 0.0);
  color += vec3(glow * (lit * 0.45 + bounce) * mix(0.6, 0.4, uDark));

  fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
