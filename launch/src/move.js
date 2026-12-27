// How things move. Everything is worked out from the time alone, so any frame can be drawn by itself.
export const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
export const mix = (a, b, k) => a + (b - a) * k;
export const ease = {
  line: (x) => x,
  io: (x) => (x < 0.5 ? 4 * x ** 3 : 1 - (-2 * x + 2) ** 3 / 2),
  soft: (x) => x * x * (3 - 2 * x),
  out: (x) => 1 - (1 - x) ** 4,
  in: (x) => x ** 3,
  /** Past the end, and back. */
  back: (x) => 1 + 2.4 * (x - 1) ** 3 + 1.4 * (x - 1) ** 2,
  /** A spring that settles: a little too far, a little too short, there. */
  spring: (x) => 1 - Math.exp(-6.5 * x) * Math.cos(x * 10.5) * (1 - x) ** 0.4,
};
/** From one value to the next: key(t, [0, 1], [2, 5, "io"]). What stands last says how one gets there. */
export function key(t, ...stops) {
  if (t <= stops[0][0]) return stops[0][1];
  for (let n = 1; n < stops.length; n++) {
    const [to, value, how = "io"] = stops[n], [from, was] = stops[n - 1];
    if (t < to) return mix(was, value, ease[how]((t - from) / (to - from)));
  }
  return stops.at(-1)[1];
}
/** 1 for as long as something is there, with a way in and a way out. */
export const there = (t, a, b, way = 0.2) => clamp((t - a) / way) * clamp((b - t) / way);
/** One bump: up and down again in `long`. */
export const bump = (t, at, long) => { const x = (t - at) / long; return x <= 0 || x >= 1 ? 0 : Math.sin(x * Math.PI); };
/** A knock that rings out. */
export const ring = (t, at, strength = 1, speed = 22, calm = 6) => (t < at ? 0 : strength * Math.exp(-(t - at) * calm) * Math.sin((t - at) * speed));
/** Eyes shut at these moments, each for a tenth of a second and a half. */
export const blinks = (t, ...when) => when.reduce((shut, at) => Math.max(shut, clamp(1 - Math.abs(t - at - 0.075) / 0.075) ** 0.6), 0);
export const wobble = (t, seed = 0) => Math.sin(t * 7.3 + seed) * 0.5 + Math.sin(t * 13.7 + seed * 2.1) * 0.3 + Math.sin(t * 29.1 + seed * 3.7) * 0.2;
