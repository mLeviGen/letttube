#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uDevicePixelRatio;
uniform vec3 uBackground;
uniform vec3 uGlow;

out vec4 fragColor;

void main() {
  vec2 position = FlutterFragCoord().xy;
  vec2 uv = position / uSize;
  vec2 offset = (uv - vec2(0.5, 0.39)) / vec2(0.60, 0.56);
  float glow = 1.0 - smoothstep(0.0, 1.0, length(offset));
  // Match the flat native window caption and let the glow fade at the sides.
  glow *= smoothstep(0.0, 0.23, uv.y);
  glow *= smoothstep(0.0, 0.16, min(uv.x, 1.0 - uv.x));

  // Dither at physical-pixel scale to break up 8-bit color bands.
  vec2 pixel = floor(position * uDevicePixelRatio);
  float noise = fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
  float dither = (noise - 0.5) / 255.0 * smoothstep(0.0, 0.04, glow);
  fragColor = vec4(mix(uBackground, uGlow, glow) + vec3(dither), 1.0);
}
