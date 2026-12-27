// The launch film of Brim, from its first moment to its last. 120 beats a minute: a beat is half a second.
import { blinks, bump, clamp, ease, key, mix, ring, there } from "./move.js";
import { makeStage } from "./stage.js";
import { makeLine } from "./type.js";
import { makeBrim, makeDock, makeEdge } from "./world.js";

const CREAM = "#fff3e0";

const LINES = [
  { text: "The Dock turned 25.", from: -0.3, to: 3.4, y: 150, size: 150, step: 0.12 },
  { text: "Make a wish.", from: 3.6, to: 5.25, y: 150, size: 150 },
  { text: "Granted. Retirement.", from: 6.5, to: 8.1, y: 150, size: 150, step: 0.3 },
];

let stage, brim, dock, edge, lines, fontFile;
let QUICK = false;

export async function open(width, height, quick) {
  QUICK = quick;
  await Promise.all([800, 700].map((w) => document.fonts.load(`${w} 40px Figtree`)));
  fontFile = await (await fetch("/figtree-900.ttf")).arrayBuffer();
  stage = makeStage(width, height);
  brim = makeBrim(); dock = makeDock(fontFile); edge = makeEdge();
  stage.world.add(brim.all, dock.all, edge.all);
  for (const thing of [brim.all, dock.all, edge.ledge]) thing.traverse((m) => { if (!m.isMesh) return; const solid = !m.material.transparent; m.castShadow = solid; m.receiveShadow = !m.material.isMeshBasicMaterial; });
  lines = LINES.map((l) => makeLine(stage.over, height / 1080, l));
  // Everything is drawn once, so that nothing has to be made ready in the middle.
  await frame(2, 2);
}

const look = (from, to) => { stage.eye.position.set(...from); stage.eye.lookAt(...to); };
const lit = (all, back = all) => { stage.light.sun = all; stage.light.sky = all; stage.light.room = all; edge.back.material.color.setScalar(back); };

const FLY = [[-2.6, 2.1, 3.1], [-1.6, 3.2, 4.4], [-0.9, 2.3, 2.8], [0.2, 3.1, 3.6], [0.8, 2.2, 4.6], [1.7, 3.3, 3.2], [2.7, 2.3, 4.1]];
function birthday(t) {
  const shove = 7.95, off = t - shove;
  // The eye comes a little closer all the while, and falls back when the Dock flies.
  const near = key(t, [0, 0], [5, 0.9, "soft"], [6.4, 0.9], [7.8, 0.4], [8.6, -0.2, "out"]), shake = ring(t, shove + 0.02, 0.06, 40, 7) + ring(t, 9.12, 0.05, 44, 9);
  look([Math.sin(t * 0.35) * 0.35, 1.95 + shake, 13 - near], [0, 1.72 + shake * 0.6, 0]);
  const dark = key(t, [5.14, 1], [5.34, 0.035, "out"], [6.42, 0.035], [6.56, 1.12, "out"], [6.9, 1]);
  lit(mix(0.012, 0.74, dark), mix(0.015, 0.92, dark));
  const burn = key(t, [5.1, 1], [5.2, 0.8], [5.3, 0, "in"]), wind = key(t, [4.98, 0], [5.14, 1, "out"]);
  const up = key(t, [0.55, -1.95], [1.35, 0.3, "out"], [2.35, 0.3], [2.85, 1.0, "spring"], [7.35, 1], [7.72, 1.18, "io"], [7.95, 0.72, "in"], [8.3, 0.8, "back"], [8.75, 0.35, "io"], [9.4, 0.35], [9.62, -0.05, "io"], [9.86, 0.62, "spring"]);
  const breath = key(t, [4.42, 0], [4.94, 0.1, "io"], [5.04, -0.1, "out"], [5.42, -0.06], [5.7, 0]);
  const pitch = key(t, [4.42, 0], [4.94, -0.16, "io"], [5.06, 0.2, "out"], [5.42, 0.2], [5.75, 0], [7.35, 0], [7.72, -0.22, "io"], [7.95, 0.34, "in"], [8.3, 0.12, "out"], [8.75, 0.42, "io"], [9.35, 0.42], [9.6, 0, "back"]);
  const roll = key(t, [1.5, 0], [1.75, -0.1, "back"], [2.2, -0.1], [2.5, 0.05], [2.9, 0], [6.75, 0], [6.95, 0.09, "back"], [7.3, 0]);
  const at = [key(t, [1.35, 0], [1.6, -0.5], [2.0, 0.55], [2.4, 0, "io"], [3.9, 0], [6.7, 0], [6.9, 0], [8.7, 0], [9.0, -0.4], [9.25, 0.4], [9.45, 0]), key(t, [1.5, 0], [1.7, -0.9], [2.4, -0.5], [2.75, -0.95], [3.05, -0.95], [3.2, 0.1, "out"], [3.9, 0.1], [6.55, 0.1], [6.72, -0.95, "out"], [7.1, -0.95], [7.2, 0.1, "out"], [7.6, -0.4], [8.6, -0.9], [9.3, -0.9], [9.5, 0.2, "out"])];
  brim.pose({
    at: [0, 0, -0.5], up, turn: [pitch, at[0] * 0.16, roll], squash: breath + ring(t, 2.5, 0.05, 17, 5) + bump(t, 7.4, 0.5) * -0.06 + ring(t, 7.95, 0.08, 20, 6), look: at, cut: false, size: 1, shade: 0,
    shut: blinks(t, 3.3, 5.75, 6.02, 7.24, 9.62), wide: 1 + 0.12 * there(t, 2.6, 3.9) + 0.16 * there(t, 7.9, 8.6), mood: t > 3.85 && t < 4.42 ? "asleep" : t > 7.05 && t < 7.4 ? "happy" : "open", mouth: key(t, [4.4, 0], [4.6, 0.6, "back"], [4.96, 0.8], [5.04, 1.15, "out"], [5.4, 1], [5.5, 0]),
    blush: key(t, [4.5, 0], [4.94, 1], [5.4, 0.8], [6, 0.2]), wears: "hat",
    paws: t < 7.6 ? [{ hide: true }, { hide: true }] : [-1, 1].map(() => ({ y: 0.42 + key(t, [7.6, -0.9], [7.75, 0], [8.3, 0], [8.7, -0.34, "io"]), z: key(t, [7.7, -0.6], [7.95, 0.75, "in"], [8.3, 0.4], [8.7, 1.62]), x: 0 })),
  });
  // The Dock: it stands, is pushed, and goes over the edge, every tile in its own way.
  edge.ledge.position.z = 0.98; dock.all.visible = off < 2.1; dock.all.position.set(0, 0, 1.2); dock.all.rotation.set(0, 0, 0); dock.all.scale.setScalar(1);
  dock.candles({ t, burn, wind, out: off > 0 ? -1 : t - 5.3 });
  const go = Math.max(0, off), fall = Math.max(0, go - 0.17);
  dock.shelf.position.set(0, 0.04 - 5.4 * fall * fall, go * 3.4); dock.shelf.rotation.set(Math.min(2.2, fall * 5.2), fall * 0.3, fall * 0.5);
  dock.tiles.forEach((tile, n) => {
    const [vx, vy, vz] = FLY[n], late = Math.max(0, go - Math.abs(n - 3) * 0.012);
    let p = [(n - 3) * 0.67 + vx * late * 0.75, 0.37 + vy * late - 5.6 * late * late, vz * late * 0.95], r = [late * (n % 2 ? 7 : -5.4), late * vx * 1.8, late * (n % 3 ? -4 : 5)];
    // One of them has not had enough: it comes back up, right at whoever is watching.
    if (n === 3) dock.cake.visible = t < 9.4;
    if (n === 3 && t > 9.42) { const k = clamp((t - 9.42) / 0.58), q = k ** 2.1; p = [mix(0.8, Math.sin(t * 0.35) * 0.33, ease.out(k)), mix(-1.9, 1.92, ease.out(clamp(k * 1.25))), mix(1.8, 11.9, q)]; r = [mix(-7, 0, ease.out(k)), mix(4, 0, ease.out(k)), mix(3.4, 0, ease.out(k))]; }
    tile.position.set(...p); tile.rotation.set(...r); tile.scale.setScalar(1);
    tile.visible = p[1] > -4;
  });
}

function set(t) {
  let moving = false;
  birthday(t);
  for (const l of lines) moving = l(t) || moving;
  return { world: true, moving };
}

export async function frame(t, many) {
  const { world, moving } = set(t);
  const n = many ?? (QUICK ? (world ? 4 : moving ? 3 : 1) : world ? 32 : moving ? 14 : 1);
  stage.shoot(t, n, 0.5 / 60, set);
  return stage.canvas;
}
Object.assign(window, { open_: open, frame_: frame });
