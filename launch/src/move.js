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
