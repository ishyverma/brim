export type Box = { x: number; y: number; width: number; height: number };
export type Size = { width: number; height: number };

/** Slowly off and slowly there, for what is on the screen all the time and only goes from one place to another. */
export const ease = (t: number) => t * t * (3 - 2 * t);

export const between = (a: Box, b: Box, t: number): Box => ({
  x: a.x + (b.x - a.x) * t,
  y: a.y + (b.y - a.y) * t,
  width: a.width + (b.width - a.width) * t,
  height: a.height + (b.height - a.height) * t,
});

/**
 * Shows a layer as large as its stage in a box somewhere on it. The layer is made smaller as a whole and its ends are cut off, so
 * nothing is laid out again and nothing is stretched. `keep` is what is not cut off: 0 the left or upper end, 1 the other.
 */
export function frame(
  layer: HTMLElement,
  stage: Size,
  box: Box,
  radius: number,
  keep: readonly [number, number],
) {
  const scale = Math.max(box.width / stage.width, box.height / stage.height);
  const spare = [stage.width - box.width / scale, stage.height - box.height / scale] as const;
  const [left, top] = [spare[0] * keep[0], spare[1] * keep[1]];
  const whole = scale === 1 && spare[0] === 0 && spare[1] === 0 && radius === 0;
  layer.style.transform = whole
    ? "none"
    : `translate3d(${box.x - left * scale}px, ${box.y - top * scale}px, 0) scale(${scale})`;
  layer.style.clipPath = whole
    ? "none"
    : `inset(${top}px ${spare[0] - left}px ${spare[1] - top}px ${left}px round ${radius / scale}px)`;
}
