import { release } from "@/lib/shaders";

import { LAND, LAND_HEIGHT, LAND_WIDTH } from "./land";

const vertex = `#version 300 es
void main() {
  vec2 p = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2));
  gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
}`;

/** A dark stone with the land laid into it, lit by the sun where it is right now. */
const fragment = `#version 300 es
precision highp float;
uniform vec2 uSize;
uniform sampler2D uLand;
uniform float uTurn;
uniform vec3 uSun;
uniform vec3 uPlaces[5];
uniform int uChosen;
out vec4 color;
const float PI = 3.14159265;
const float TILT = 0.36;
void main() {
  vec2 p = (gl_FragCoord.xy / uSize - 0.5) * 2.0;
  float far = length(p);
  vec3 n = vec3(p, sqrt(max(0.0, 1.0 - far * far)));
  float s = sin(TILT), c = cos(TILT);
  float up = n.y * c + n.z * s;
  float lon = atan(n.x, n.z * c - n.y * s) + uTurn;
  vec3 on = vec3(cos(asin(clamp(up, -1.0, 1.0))) * vec2(cos(lon), sin(lon)), up);
  // Four tastes of the map, so that the coast is drawn and not stepped.
  vec2 uv = vec2(lon / (2.0 * PI) + 0.5, 0.5 - asin(clamp(up, -1.0, 1.0)) / PI);
  vec2 e = vec2(0.6 / ${LAND_WIDTH}.0, 0.6 / ${LAND_HEIGHT}.0);
  float land = 0.25 * (textureGrad(uLand, uv + e, vec2(0), vec2(0)).r + textureGrad(uLand, uv - e, vec2(0), vec2(0)).r + textureGrad(uLand, uv + vec2(e.x, -e.y), vec2(0), vec2(0)).r + textureGrad(uLand, uv + vec2(-e.x, e.y), vec2(0), vec2(0)).r);
  float soft = 0.05 + 0.10 * (1.0 - n.z);
  land = smoothstep(0.5 - soft, 0.5 + soft, land);
  float day = smoothstep(-0.12, 0.28, dot(on, uSun));
  vec3 sea = mix(vec3(0.115, 0.082, 0.066), vec3(0.27, 0.198, 0.158), day);
  vec3 ground = mix(vec3(0.30, 0.225, 0.18), vec3(0.985, 0.80, 0.60), day);
  vec3 col = mix(sea, ground, land);
  // Polished: a soft light from the upper left, and a darker rim.
  vec3 lamp = normalize(vec3(-0.5, 0.72, 0.62));
  col += pow(max(0.0, dot(reflect(-lamp, n), vec3(0, 0, 1))), 26.0) * 0.16;
  col *= mix(0.62, 1.0, pow(n.z, 0.45));
  for (int i = 0; i < 5; i++) {
    float d = acos(clamp(dot(on, uPlaces[i]), -1.0, 1.0));
    bool own = i == uChosen;
    float r = own ? 0.036 : 0.022;
    col = mix(col, vec3(0.15, 0.105, 0.085), 1.0 - smoothstep(r + 0.012, r + 0.018, d));
    col = mix(col, own ? vec3(1.0) : vec3(1.0, 0.77, 0.54), 1.0 - smoothstep(r - 0.004, r + 0.002, d));
  }
  float a = 1.0 - smoothstep(1.0 - 3.0 / uSize.x, 1.0, far);
  color = vec4(col * a, a);
}`;

export type Place = { lat: number; lon: number };

const radians = (degrees: number) => (degrees * Math.PI) / 180;
const point = (lat: number, lon: number) => [
  Math.cos(lat) * Math.cos(lon),
  Math.cos(lat) * Math.sin(lon),
  Math.sin(lat),
];

export function planet(canvas: HTMLCanvasElement, places: readonly Place[]) {
  const gl = canvas.getContext("webgl2", {
    alpha: true,
    premultipliedAlpha: true,
    antialias: false,
    depth: false,
  });
  if (!gl) return null;
  const made = gl.createProgram();
  for (const [type, source] of [
    [gl.VERTEX_SHADER, vertex],
    [gl.FRAGMENT_SHADER, fragment],
  ] as const) {
    const shader = gl.createShader(type);
    if (!shader) return null;
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    gl.attachShader(made, shader);
  }
  gl.linkProgram(made);
  if (!gl.getProgramParameter(made, gl.LINK_STATUS)) return null;
  gl.useProgram(made);
  gl.bindVertexArray(gl.createVertexArray());

  const packed = Uint8Array.from(atob(LAND), (letter) => letter.charCodeAt(0));
  const map = new Uint8Array(LAND_WIDTH * LAND_HEIGHT).map(
    (_, i) => (((packed[i >> 3] ?? 0) >> (i & 7)) & 1) * 255,
  );
  gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
  gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.R8, LAND_WIDTH, LAND_HEIGHT, 0, gl.RED, gl.UNSIGNED_BYTE, map);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.REPEAT);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);

  const at = (name: string) => gl.getUniformLocation(made, name);
  const [size, turned, sun, spots, chosenAt] = [
    at("uSize"),
    at("uTurn"),
    at("uSun"),
    at("uPlaces"),
    at("uChosen"),
  ];
  gl.uniform3fv(
    spots,
    new Float32Array(places.flatMap((place) => point(radians(place.lat), radians(place.lon)))),
  );

  return {
    /** `turn` is the longitude in the middle, `when` the moment the sun is where it is. */
    paint(turn: number, when: Date, chosen: number) {
      const hours = when.getUTCHours() + when.getUTCMinutes() / 60;
      const day = (when.getTime() - Date.UTC(when.getUTCFullYear(), 0, 0)) / 86_400_000;
      const tilt = -0.409 * Math.cos((2 * Math.PI * (day + 10)) / 365);
      const wide = Math.round(canvas.clientWidth * Math.min(2, window.devicePixelRatio || 1));
      if (canvas.width !== wide) {
        canvas.width = canvas.height = wide;
        gl.viewport(0, 0, wide, wide);
      }
      gl.uniform2f(size, wide, wide);
      gl.uniform1f(turned, turn);
      gl.uniform3fv(sun, point(tilt, ((12 - hours) * Math.PI) / 12));
      gl.uniform1i(chosenAt, chosen);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
    },
    end: () => release(gl),
  };
}
