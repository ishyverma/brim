import { sheet } from "./things";

/**
 * The tunnel, worked out for a stage. The reader stands inside a round wall, close to the near side of it, so what is
 * straight ahead is small and what is beside them is huge. `BACK` is how close, 1 being right against the wall.
 *
 * An angle `a` round the wall is seen at x = lens * sin a / (BACK + cos a), and is rise / (BACK + cos a) tall. shader.ts
 * does the same sum the other way round, for every point of the screen.
 *
 * In the middle stands the island. The poster in it takes exactly one place, and the wall goes on with the next one where the
 * island ends: nothing is ever behind it.
 */
export const BACK = 0.93;

/** The island, from the middle of the stage: half as wide as it is, and the window in it. */
export type Island = { half: number; top: number; bottom: number; window: { width: number; height: number } };
export type Curve = {
  width: number;
  height: number;
  lens: number;
  rise: number;
  step: number;
  /** The angle at which the island ends. */
  start: number;
  island: Island;
};

const sight = (lens: number, x: number) => {
  const t = x / lens;
  return Math.atan(t) + Math.asin((BACK * t) / Math.hypot(1, t));
};

export function curve(width: number, screen: number, island: Island): Curve {
  const tall = screen > width;
  // How tall a poster is at the edge of the screen, and how many times that is what it would be straight ahead.
  const edge = tall ? Math.min(width * 0.96, screen * 0.44) : Math.min(width * 0.35, screen * 0.62);
  const times = tall ? 5.6 : 9;
  const rise = (edge / times) * (1 + BACK);
  const cosine = (1 + BACK) / times - BACK;
  const lens = ((width / 2) * (BACK + cosine)) / Math.sqrt(1 - cosine * cosine);
  // Beside the island a poster has its own shape. From there on the wall stretches it.
  const start = sight(lens, island.half);
  const step =
    ((sheet.width / sheet.height) * rise * (BACK + Math.cos(start))) / (lens * (1 + BACK * Math.cos(start)));
  return { width, height: Math.ceil(edge + 72), lens, rise, step, start, island };
}

/** Which place of the wall is under a point `x` from the middle: 0 is the one in the island, 1 the next to the right. */
export function place({ lens, step, start, island }: Curve, x: number) {
  const beyond = Math.abs(x);
  if (beyond <= island.half) return x / (2 * island.half);
  return Math.sign(x) * (0.5 + (sight(lens, beyond) - start) / step);
}
