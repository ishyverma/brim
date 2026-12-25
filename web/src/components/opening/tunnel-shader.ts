import { BACK } from "./curve";
import { sheet } from "./things";

export const vertex = `#version 300 es
void main() {
  vec2 p = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2));
  gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
}`;

/** One drawing, no shapes: every point of the stage asks which poster of the round wall it sees. The sums are in curve.ts. */
export const fragment = `#version 300 es
precision highp float;
precision highp sampler2DArray;
uniform vec2 uView;
uniform float uRatio, uLens, uRise, uStep, uStart, uTurn, uSpeed, uFold;
/** The island, from the middle: half its width, its top and its bottom. And the window in it. */
uniform vec3 uIsland;
uniform vec2 uWindow;
uniform sampler2DArray uArt;
out vec4 color;

const float BACK = ${BACK.toFixed(3)};
const float COUNT = ${(sheet.across * sheet.down).toFixed(1)};
const vec2 ART = vec2(${sheet.width.toFixed(1)}, ${sheet.height.toFixed(1)});
const float SHAPE = ${(sheet.width / sheet.height).toFixed(4)};
const float ROUND = 16.0;
const int TAPS = 18;

/** The poster at \`s\` along the wall and \`v\` down it, with its round corners cut out. */
vec4 poster(float s, float v, float gap, float lod, vec2 soft) {
  float n = floor(s + 0.5);
  float u = (s - n) / (1.0 - gap);
  vec2 q = abs(vec2(u * SHAPE, v - 0.5)) - vec2(SHAPE, 1.0) * 0.5 + 0.045;
  float d = min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - 0.045;
  float edge = max(soft.x * smoothstep(0.35, 0.5, abs(u)), soft.y);
  float seen = smoothstep(edge, -edge, d);
  if (seen <= 0.0) return vec4(0.0);
  return vec4(textureLod(uArt, vec3(u + 0.5, v, mod(n, COUNT)), lod).rgb * seen, seen);
}

/** What is in the window: the poster whose turn it is, flat and whole, and the edge of the next one while it changes. */
vec4 inside(vec2 p) {
  vec2 q = abs(p) - uWindow * 0.5 + ROUND;
  float d = min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - ROUND;
  float seen = smoothstep(0.5, -0.5, d * uRatio);
  if (seen <= 0.0) return vec4(0.0);
  float s = p.x / uWindow.x - uTurn, v = p.y / uWindow.y + 0.5;
  float lod = max(0.0, log2(ART.y / (uWindow.y * uRatio)));
  vec2 soft = vec2(SHAPE / uWindow.x, 1.0 / uWindow.y) / uRatio;
  float trail = min(abs(uSpeed) * 0.012, 0.22);
  if (trail < 0.004) return poster(s, v, 0.0, lod, soft) * seen;
  vec4 sum = vec4(0.0);
  for (int i = 0; i < 8; i++) sum += poster(s + trail * (float(i) / 7.0 - 0.5), v, 0.0, lod, soft);
  return sum / 8.0 * seen;
}

void main() {
  float open = max(1.0 - uFold, 0.001);
  vec2 q = (gl_FragCoord.xy / uRatio - uView * 0.5) * vec2(1.0, -1.0);
  // The wall never crosses the island. When it gathers, it goes in behind it.
  if (abs(q.x) < uIsland.x && q.y > uIsland.y && q.y < uIsland.z) {
    color = inside(q);
    return;
  }
  vec2 p = q / open;
  float far = abs(p.x) / (uView.x * 0.5);
  color = vec4(0.0);
  if (far > 1.0) return;

  float t = p.x / uLens, l = sqrt(1.0 + t * t);
  float a = atan(t) + asin(BACK * t / l);
  float tall = uRise / (BACK + cos(a));
  float v = p.y / tall + 0.5;
  if (v < -0.02 || v > 1.12 || abs(a) < uStart) return;

  // How fast the wall goes by here: it says how blurred a poster is, and how small a picture of it will do.
  float rush = (1.0 / (l * l) + BACK / (l * l * l * sqrt(max(1e-4, 1.0 - BACK * BACK * t * t / (l * l))))) / uLens / uStep;
  float px = 1.0 / (uRatio * open);
  float lod = log2(max(ART.y / tall, ART.x * rush) * px);
  vec2 soft = vec2(rush * SHAPE, 1.0 / tall) * px;
  // The island holds one place, half of it on each side. Here the next begins.
  float s = sign(a) * (0.5 + (abs(a) - uStart) / uStep) - uTurn;

  // Thrown, the posters part on the side they are leaving.
  float quick = min(abs(uSpeed) / 9.0, 1.0);
  float side = 0.5 - 0.5 * sign(uSpeed) * clamp(p.x / (uView.x * 0.3), -1.0, 1.0);
  float gap = 0.05 + 0.5 * quick * side;

  float beside = smoothstep(0.38, 1.0, far);
  float trail = beside * beside * (0.2 + 0.55 * quick) + 0.12 * quick * quick;
  if (trail < 0.004) {
    color = poster(s, v, gap, lod, soft);
  } else {
    // Beside the reader they streak outwards, the colours a little apart, as when one looks at something too close.
    vec4 sum = vec4(0.0), all = vec4(0.0);
    float jitter = fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
    for (int i = 0; i < TAPS; i++) {
      float k = clamp((float(i) + jitter * 0.8) / float(TAPS - 1), 0.0, 1.0);
      float w = exp(-2.4 * k);
      vec4 tint = vec4(1.0 + 0.5 * (k - 0.35) * beside, 1.0, 1.0 - 0.5 * (k - 0.35) * beside, 1.0) * w;
      vec4 c = poster(s - sign(p.x) * trail * k, v, gap, lod + 1.2 * k * beside, soft);
      sum += c * tint;
      all += tint;
    }
    color = sum / all;
  }
  // The shadow they leave on the sand.
  if (v > 1.0) {
    float in_gap = smoothstep(0.38, 0.47, abs(s - floor(s + 0.5)));
    color = vec4(0.0, 0.0, 0.0, 0.2 * exp(-(v - 1.0) * 34.0) * (1.0 - in_gap));
  }
  color *= 1.0 - smoothstep(mix(0.99, 0.55, min(uFold * 3.0, 1.0)), 1.0, far) * step(0.001, uFold);
}`;
