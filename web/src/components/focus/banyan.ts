/** A banyan drawn in one kind of line, from its roots up. Always the same tree: it grows from a fixed seed. */

type Point = readonly [number, number, number];
type Strand = {
  points: Point[];
  colour: string;
  from: number;
  to: number;
  end: "leaf" | "root" | "none";
  size: number;
};

const LEAVES = ["#a9c24a", "#83b14b", "#5da55a", "#3f9a78"] as const;
const WATER = ["#4a86b8", "#4b6fb3", "#5a62ab", "#3f9a8f"] as const;

function seeded(seed: number) {
  let state = seed;
  return () => {
    state = (state + 0x6d2b79f5) | 0;
    let t = Math.imul(state ^ (state >>> 15), 1 | state);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** A smooth line through a few points. */
function through(controls: readonly Point[], steps: number): Point[] {
  const out: Point[] = [];
  const at = (i: number) => controls[Math.max(0, Math.min(controls.length - 1, i))] ?? [0, 0, 0];
  for (let i = 0; i < controls.length - 1; i++) {
    const [a, b, c, d] = [at(i - 1), at(i), at(i + 1), at(i + 2)];
    for (let k = 0; k < steps; k++) {
      const t = k / steps;
      const curve = (n: 0 | 1 | 2) =>
        0.5 *
        (2 * b[n] +
          (c[n] - a[n]) * t +
          (2 * a[n] - 5 * b[n] + 4 * c[n] - d[n]) * t * t +
          (3 * b[n] - a[n] - 3 * c[n] + d[n]) * t * t * t);
      out.push([curve(0), curve(1), curve(2)]);
    }
  }
  out.push(at(controls.length - 1));
  return out;
}

export function plant(): Strand[] {
  const random = seeded(11);
  const between = (low: number, high: number) => low + (high - low) * random();
  const pick = (list: readonly string[]) => list[Math.floor(random() * list.length)] ?? "#5da55a";
  const strands: Strand[] = [];
  const limbs = Array.from({ length: 8 }, (_, n) => {
    const angle = (n / 8) * Math.PI * 2 + between(-0.25, 0.25);
    const reach = between(0.48, 0.74);
    return { angle, reach, height: between(0.36, 0.62) };
  });

  for (let n = 0; n < 96; n++) {
    const limb = limbs[n % limbs.length];
    if (!limb) continue;
    const root = between(0, Math.PI * 2);
    const spread = between(0.3, 0.7);
    const twist = root + 2.4;
    const thick = between(0.05, 0.13);
    const angle = limb.angle + between(-0.32, 0.32);
    const reach = limb.reach * between(0.72, 1.22);
    const top = limb.height + between(-0.06, 0.16);
    const start = between(0, 0.12);
    strands.push({
      points: through(
        [
          [Math.cos(root + between(-0.3, 0.3)) * spread, -0.98, Math.sin(root + between(-0.3, 0.3)) * spread],
          [Math.cos(root) * spread * 0.55, -0.96, Math.sin(root) * spread * 0.55],
          [Math.cos(root + 0.5) * 0.17, -0.8, Math.sin(root + 0.5) * 0.17],
          [Math.cos(root + 1.4) * thick, -0.4, Math.sin(root + 1.4) * thick],
          [Math.cos(twist) * thick, 0, Math.sin(twist) * thick],
          [Math.cos(angle) * reach * 0.34, top * 0.62, Math.sin(angle) * reach * 0.34],
          [Math.cos(angle) * reach * 0.72, top * 0.95 + between(-0.04, 0.08), Math.sin(angle) * reach * 0.72],
          [Math.cos(angle) * reach, top + between(-0.08, 0.1), Math.sin(angle) * reach],
        ],
        7,
      ),
      colour: random() < 0.55 ? pick(LEAVES) : pick(WATER),
      from: start,
      to: start + between(0.5, 0.62),
      end: "leaf",
      size: between(5, 9),
    });
  }

  // Twigs, each off some limb, ending in leaves.
  for (let n = 0; n < 150; n++) {
    const limb = limbs[n % limbs.length];
    if (!limb) continue;
    const along = between(0.45, 1.05);
    const angle = limb.angle + between(-0.42, 0.42);
    const x = Math.cos(angle) * limb.reach * along;
    const z = Math.sin(angle) * limb.reach * along;
    const y = limb.height * (0.72 + 0.3 * along);
    const away = angle + between(-1.2, 1.2);
    const start = between(0.45, 0.72);
    const length = between(0.08, 0.24);
    strands.push({
      points: through(
        [
          [x, y, z],
          [x + Math.cos(away) * length * 0.5, y + between(0.02, 0.1), z + Math.sin(away) * length * 0.5],
          [x + Math.cos(away + 0.4) * length, y + between(-0.02, 0.17), z + Math.sin(away + 0.4) * length],
        ],
        5,
      ),
      colour: pick(LEAVES),
      from: start,
      to: start + between(0.1, 0.2),
      end: "leaf",
      size: between(5, 10),
    });
  }

  // What makes it a banyan: roots let down from the branches.
  for (let n = 0; n < 13; n++) {
    const limb = limbs[(n * 3) % limbs.length];
    if (!limb) continue;
    const angle = limb.angle + between(-0.3, 0.3);
    const reach = limb.reach * between(0.7, 1.05);
    const [x, z] = [Math.cos(angle) * reach, Math.sin(angle) * reach];
    const floor = random() < 0.7 ? -0.98 : between(-0.7, -0.1);
    const start = between(0.52, 0.72);
    for (let k = 0; k < 4; k++) {
      const [dx, dz] = [between(-0.03, 0.03), between(-0.03, 0.03)];
      const foot = floor < -0.9 ? 3 : 0.6;
      strands.push({
        points: through(
          [
            [x + dx, limb.height * 0.98, z + dz],
            [x + dx * 0.4 + 0.02, limb.height * 0.3, z + dz * 0.4],
            [x + dx * 0.4 - 0.015, -0.45, z + dz],
            [x + dx * foot, floor, z + dz * foot],
          ].filter((point) => (point[1] ?? 0) >= floor) as unknown as Point[],
          9,
        ),
        colour: pick(WATER),
        from: start + k * 0.02,
        to: start + between(0.2, 0.27),
        end: floor < -0.9 ? "root" : "none",
        size: 2,
      });
    }
  }
  return strands;
}

const EDGES: readonly (readonly [number, number])[] = [
  [0, 1],
  [1, 3],
  [3, 2],
  [2, 0],
  [4, 5],
  [5, 7],
  [7, 6],
  [6, 4],
  [0, 4],
  [1, 5],
  [2, 6],
  [3, 7],
];
const CORNERS: readonly Point[] = [-1, 1].flatMap((x) =>
  [-1, 1].flatMap((y) => [-1, 1].map((z) => [x, y, z] as const)),
);

export function draw(
  context: CanvasRenderingContext2D,
  strands: readonly Strand[],
  width: number,
  height: number,
  grown: number,
  turn: number,
) {
  const scale = Math.min(width, height) * 0.315;
  const [sinTurn, cosTurn, sinTilt, cosTilt] = [
    Math.sin(turn),
    Math.cos(turn),
    Math.sin(0.36),
    Math.cos(0.36),
  ];
  const place = ([x, y, z]: Point) => {
    const across = x * cosTurn - z * sinTurn;
    const depth = x * sinTurn + z * cosTurn;
    const up = y * cosTilt - depth * sinTilt;
    const near = 1 / (1 - (depth * cosTilt + y * sinTilt) * 0.12);
    return [width / 2 + across * scale * near, height * 0.51 - up * scale * near, depth] as const;
  };
  context.clearRect(0, 0, width, height);
  context.lineCap = "round";
  context.lineJoin = "round";

  const corners = CORNERS.map(place);
  const glass = (front: boolean) => {
    for (const [a, b] of EDGES) {
      const [from, to] = [corners[a], corners[b]];
      if (!from || !to || from[2] + to[2] > 0.2 !== front) continue;
      context.strokeStyle = front ? "rgb(112 108 178 / 0.85)" : "rgb(112 108 178 / 0.28)";
      context.lineWidth = front ? 1.8 : 1.2;
      context.beginPath();
      context.moveTo(from[0], from[1]);
      context.lineTo(to[0], to[1]);
      context.stroke();
    }
  };
  glass(false);

  for (const strand of strands) {
    const part = Math.max(0, Math.min(1, (grown - strand.from) / (strand.to - strand.from)));
    if (part === 0) continue;
    const last = (strand.points.length - 1) * part;
    const whole = Math.floor(last);
    context.strokeStyle = strand.colour;
    context.fillStyle = strand.colour;
    context.lineWidth = 1.35;
    context.beginPath();
    let tip: readonly [number, number, number] = [0, 0, 0];
    for (let i = 0; i <= whole; i++) {
      const point = strand.points[i];
      if (!point) break;
      tip = place(point);
      if (i === 0) context.moveTo(tip[0], tip[1]);
      else context.lineTo(tip[0], tip[1]);
    }
    const [a, b] = [strand.points[whole], strand.points[whole + 1]];
    if (a && b) {
      const rest = last - whole;
      tip = place([a[0] + (b[0] - a[0]) * rest, a[1] + (b[1] - a[1]) * rest, a[2] + (b[2] - a[2]) * rest]);
      context.lineTo(tip[0], tip[1]);
    }
    context.stroke();
    if (strand.end === "root" && part === 1) {
      context.beginPath();
      context.arc(tip[0], tip[1], strand.size, 0, Math.PI * 2);
      context.stroke();
    }
    const open = strand.end === "leaf" ? Math.max(0, Math.min(1, (grown - strand.to + 0.02) / 0.1)) : 0;
    if (open > 0) {
      const size = strand.size * open * (scale / 135);
      for (const lean of [-0.9, 0.5, 2.1, 3.6]) {
        const angle = lean + strand.size;
        context.beginPath();
        context.ellipse(
          tip[0] + Math.cos(angle) * size * 0.9,
          tip[1] + Math.sin(angle) * size * 0.7,
          size,
          size * 0.44,
          angle,
          0,
          Math.PI * 2,
        );
        context.globalAlpha = 0.9;
        context.fill();
        context.globalAlpha = 1;
      }
    }
  }
  glass(true);
}
