/** At most this many stones on the screen at once. */
export const STONES = 14;
export const CALMS = 6;

export const vertex = `#version 300 es
void main() {
  vec2 p = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2));
  gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
}`;

/**
 * A raked garden. Far from any stone the rake went straight across; round each stone it went in rings. The sand is lit
 * from the upper left, so every furrow has a bright side and a dark one.
 */
export const fragment = `#version 300 es
precision highp float;
uniform vec2 uSize;
uniform float uRatio;
uniform float uScroll;
uniform float uSpacing;
uniform vec3 uSand;
uniform float uRelief;
uniform int uCount;
uniform vec4 uStones[${STONES}];
uniform vec2 uShape[${STONES}];
uniform vec4 uCalm[${CALMS}];
out vec4 color;

float hash(vec2 p) {
  vec3 q = fract(vec3(p.xyx) * 0.1031);
  q += dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}
float soft(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float box(vec2 p, vec4 r, float k) {
  vec2 q = abs(p - r.xy) - r.zw + k;
  return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - k;
}
/** Out of a stone's middle, along its shape. */
vec2 away(vec2 p, vec4 r, float k) {
  vec2 e = vec2(0.75, 0.0);
  return normalize(vec2(box(p + e, r, k) - box(p - e, r, k), box(p + e.yx, r, k) - box(p - e.yx, r, k)) + 1e-5);
}

void main() {
  vec2 p = vec2(gl_FragCoord.x, uSize.y * uRatio - gl_FragCoord.y) / uRatio;
  vec2 ground = p + vec2(0.0, uScroll);

  // The nearest stone, counting how far its rings reach.
  float near = 1e5, over = 1e5;
  int which = -1;
  for (int i = 0; i < ${STONES}; i++) {
    if (i >= uCount) break;
    float d = box(p, uStones[i], uShape[i].x);
    over = min(over, d);
    float left = d - uShape[i].y;
    if (left < 0.0 && d < near) { near = d; which = i; }
  }

  // Straight across, by hand: never quite straight.
  float sway = (soft(ground * vec2(0.0016, 0.004)) - 0.5) * 34.0;
  float phase = (ground.y + sway) / uSpacing;
  vec2 dir = vec2(0.0, 1.0);
  float edge = 1.0;
  if (which >= 0) {
    phase = near / uSpacing - 0.5;
    dir = away(p, uStones[which], uShape[which].x);
    float rest = uShape[which].y - near;
    // The last ring is where the rake was lifted.
    edge = smoothstep(0.0, uSpacing * 0.35, rest);
  }

  float calm = 1.0;
  for (int i = 0; i < ${CALMS}; i++) {
    if (uCalm[i].z <= 0.0) continue;
    calm = min(calm, smoothstep(-30.0, 60.0, box(p, uCalm[i], 40.0)));
  }

  float turn = fract(phase) * 6.2831853;
  // Round furrows with narrow crests.
  float slope = cos(turn) - 0.28 * cos(turn * 2.0);
  float crest = 0.5 + 0.5 * sin(turn);
  vec2 sun = normalize(vec2(-0.55, -0.84));
  float lit = -dot(dir, sun) * -slope * uRelief * mix(0.1, 1.0, calm) * edge;
  float hollow = -(1.0 - crest) * uRelief * 0.32 * mix(0.1, 1.0, calm) * edge;

  float grain = (hash(floor(ground * uRatio)) - 0.5) * 0.045 + (soft(ground * 0.7) - 0.5) * 0.03;
  float wide = (soft(ground * 0.0042) - 0.5) * 0.045;
  // Stones keep the light off the sand beside them.
  float shade = 0.0;
  for (int i = 0; i < ${STONES}; i++) {
    if (i >= uCount) break;
    float low = min(26.0, uStones[i].w * 0.5 + 6.0);
    float d = box(p - vec2(low * 0.45, low * 0.8), uStones[i], uShape[i].x);
    shade = max(shade, (1.0 - smoothstep(-6.0, low * 1.35, d)) * 0.42);
  }
  vec3 c = uSand * (1.0 + lit + hollow + grain + wide) * (1.0 - shade);
  color = vec4(c, 1.0);
}`;
