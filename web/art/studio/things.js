import * as THREE from "three/webgpu";

import { LAND, LAND_HEIGHT, LAND_WIDTH } from "../../src/components/world/land.ts";
import {
  ball, blend, box, chance, crop, cut, dBox, dEgg, dLimb, dSphere, glass, gloss, group, matte, meets, merge, metal, picture, print, put, ring, rod, sheetOf, skin, soft, tube, turned, v, words,
} from "./shapes.js";

const INK = "#1b1210";
const CREAM = "#fff6e8";
const PI = Math.PI;

/** Paper with something printed on it: the print lies a hair above it. */
const printed = (parent, w, h, d, texture, color, at, turn, r = 0.05, more) => {
  const all = group(parent, at, turn);
  put(all, box(w, h, d, r), matte(color, more));
  put(all, sheetOf(w - r * 0.9, h - r * 0.9), matte("#ffffff", { map: texture, ...more }), [0, 0, d / 2 + 0.003]);
  return all;
};

/** A tomato that counts, as they stand in kitchens. */
function tomato(scene) {
  const all = group(scene, [0, 0.02, 0], [0, -0.12, 0]);
  const flesh = (x, y, z) => {
    const a = Math.atan2(z, x);
    const out = Math.hypot(x, z);
    const [px, py] = [out / 1.5, (y - 1.2) / 1.22];
    const lobe = 1 + 0.035 * Math.cos(5 * a + 0.6) * Math.min(1, out * 1.2);
    const dimple = 0.34 * Math.exp(-out * out * 5) * (y > 1.2 ? 1 : 0.4);
    return (Math.hypot(px, py) - lobe + dimple) * 1.05;
  };
  const body = (x, y, z) => {
    const groove = Math.abs(y - 1.18) - 0.022;
    return Math.max(flesh(x, y, z), -Math.max(groove, -(flesh(x, y, z) + 0.05)));
  };
  put(all, skin(body, [-1.7, -0.1, -1.7], [1.7, 2.6, 1.7], 0.026), gloss("#e3200f", { roughness: 0.35 }));
  for (let n = 0; n < 60; n++) {
    const a = (n / 60) * 2 * PI;
    const long = n % 5 === 0;
    const { at, out } = meets(flesh, v(Math.sin(a) * 3, long ? 0.98 : 1.03, Math.cos(a) * 3), v(0, long ? 0.98 : 1.03, 0));
    const mark = put(all, box(long ? 0.045 : 0.03, long ? 0.2 : 0.11, 0.03, 0.012, 2), matte(CREAM), at.toArray());
    mark.lookAt(all.localToWorld(at.clone().add(out)));
  }
  [["20", -0.52], ["25", 0], ["30", 0.52]].forEach(([text, a]) => {
    const { at, out } = meets(flesh, v(Math.sin(a) * 3, 0.68, Math.cos(a) * 3), v(0, 0.68, 0));
    const face = print(256, 256, (pen, w, h) => words(pen, text, w / 2, h / 2, 170, "#ffffff", 800));
    const seen = put(all, sheetOf(0.52, 0.52), matte(CREAM, { alphaMap: face, transparent: true, alphaTest: 0.5 }), at.clone().addScaledVector(out, 0.045).toArray());
    seen.lookAt(all.localToWorld(at.clone().add(out)));
  });
  put(all, new THREE.ConeGeometry(0.09, 0.17, 3), matte(CREAM), [0, 1.36, 1.485], [0.0, PI, PI]);
  const leaf = (x, y, z) => {
    let far = dLimb(x, y, z, [0, 1.98, 0], [0.09, 2.78, 0.05], 0.12, 0.085);
    for (let n = 0; n < 6; n++) {
      const a = (n / 6) * 2 * PI + 0.35;
      const [s, c] = [Math.sin(a), Math.cos(a)];
      const [out, side] = [x * s + z * c, x * c - z * s];
      const bend = 2.12 + 0.24 * Math.sin(Math.min(1.3, Math.max(0, out)) * 2.3) - 0.25 * Math.max(0, out - 0.55);
      const wide = 0.24 * Math.sqrt(Math.max(0, 1 - ((out - 0.42) / 0.68) ** 2)) + 0.01;
      far = soft(far, Math.max(Math.hypot(Math.max(0, Math.abs(side) - wide), y - bend + side * side * 0.6) - 0.05, out - 1.1, -out - 0.05), 0.09);
    }
    return far * 0.7;
  };
  put(all, skin(leaf, [-1.3, 1.6, -1.3], [1.3, 3, 1.3], 0.022), gloss("#2f8f2c", { roughness: 0.5, clearcoat: 0.5 }));
}

/** Blown up like a balloon: one flame in another. */
function flame(scene) {
  const all = group(scene, [0, -0.05, 0]);
  // Many small balls along a line are smoother than a few long limbs.
  const chain = (lines, k) => {
    const balls = lines.map((points) => {
      const [path, size] = [new THREE.CatmullRomCurve3(points.map(([x, y, z]) => v(x, y, z))), new THREE.CatmullRomCurve3(points.map((one) => v(one[3], 0, 0)))];
      return Array.from({ length: 34 }, (_, n) => [...path.getPoint(n / 33).toArray(), Math.max(0.02, size.getPoint(n / 33).x)]);
    });
    return (x, y, z) => balls.reduce((all, line) => soft(all, line.reduce((far, [cx, cy, cz, r]) => soft(far, dSphere(x, y, z, [cx, cy, cz], r), 0.035), 9), k), 9);
  };
  const outer = chain([
    [[0, 1.18, 0, 1.14], [0.02, 1.75, 0, 0.98], [-0.14, 2.35, 0, 0.62], [-0.02, 2.9, 0, 0.32], [0.24, 3.4, 0, 0.09]],
    [[-0.5, 1.1, 0, 0.72], [-0.95, 1.62, 0, 0.42], [-1.1, 2.1, 0, 0.2], [-1.02, 2.5, 0, 0.05]],
    [[0.5, 1.1, 0, 0.76], [0.98, 1.72, 0, 0.44], [1.1, 2.3, 0, 0.2], [0.94, 2.8, 0, 0.05]],
  ], 0.3);
  const inner = chain([[[0, 0.78, 0.72, 0.62], [0.04, 1.2, 0.82, 0.46], [-0.06, 1.62, 0.8, 0.24], [0.08, 2.02, 0.7, 0.05]]], 0.12);
  put(all, skin(outer, [-1.6, -0.1, -1.3], [1.6, 3.6, 1.3], 0.032), gloss("#ffffff", { map: blend([0, "#ff9a14"], [0.32, "#ff5a0a"], [0.7, "#f0260c"], [1, "#d3101c"]), roughness: 0.3 }));
  put(all, skin(inner, [-0.8, 0, 0], [0.8, 2.3, 1.6], 0.026), gloss("#ffffff", { map: blend([0, "#fff3b0"], [0.5, "#ffd23a"], [1, "#ffa51a"]), roughness: 0.3, emissive: "#ffb020", emissiveIntensity: 0.25 }));
}

/** A record on its way out of the sleeve. */
async function record(scene) {
  const all = group(scene, [0, 0.04, 0.1], [-0.13, 0.26, 0], 0.93);
  const grooves = [[0.02, 0.022], [0.5, 0.022]];
  for (let n = 0; n <= 330; n++) {
    const r = 0.52 + (n / 330) * 0.86;
    grooves.push([r, 0.02 + (n % 2 ? 0.0032 : -0.0032) + (n % 66 < 4 ? -0.006 : 0)]);
  }
  grooves.push([1.42, 0.018], [1.435, 0], [1.42, -0.018], [0.02, -0.02]);
  const disc = group(all, [0.06, 2.42, -0.07], [PI / 2, 0, 0]);
  put(disc, turned(grooves, false, 220), gloss("#0d0b0c", { roughness: 0.3, clearcoat: 0.6, side: THREE.DoubleSide }));
  const name = print(512, 512, (pen, w) => {
    pen.fillStyle = "#f4e6cc";
    pen.fillRect(0, 0, w, w);
    pen.fillStyle = "#d8402a";
    pen.beginPath();
    pen.arc(w / 2, w / 2, 190, PI, 2 * PI);
    pen.fill();
    words(pen, "La mer", w / 2, 330, 74, INK, 800);
    words(pen, "Claude Debussy", w / 2, 398, 32, INK, 600);
  });
  put(disc, new THREE.CircleGeometry(0.5, 96), matte("#ffffff", { map: name }), [0, 0.026, 0], [-PI / 2, 0, 0]);
  put(disc, rod(0.03, 0.02), matte("#0d0b0c"), [0, 0.03, 0]);
  const wave = await picture("wave");
  printed(all, 2.62, 2.62, 0.11, crop(wave, 1, 0.3, 0.5), "#efe5d2", [0, 1.31, 0.06], [0, 0, 0], 0.03, { roughness: 0.55 });
}

function trophy(scene) {
  const all = group(scene, [0, 0, 0], [0, -0.28, 0]);
  const gold = metal("#ffc23d", 0.2);
  put(all, box(1.55, 0.52, 1.55, 0.06), gloss("#17100e"), [0, 0.26, 0]);
  put(all, box(1.3, 0.16, 1.3, 0.05), gloss("#17100e"), [0, 0.6, 0]);
  put(all, box(0.7, 0.26, 0.03, 0.02), gold, [0, 0.27, 0.785]);
  put(all, sheetOf(0.7, 0.26), matte("#4a2c00", { alphaMap: print(512, 190, (pen, w, h) => words(pen, "No. 1", w / 2, h / 2, 130, "#fff")), transparent: true, alphaTest: 0.5 }), [0, 0.27, 0.804]);
  put(all, turned([[0.02, 0.68], [0.52, 0.68], [0.55, 0.75], [0.44, 0.82], [0.17, 0.98], [0.12, 1.16], [0.22, 1.24], [0.13, 1.33], [0.24, 1.46], [0.68, 1.68], [0.97, 2.12], [1.05, 2.7], [1.06, 3.1], [1.13, 3.16], [1.13, 3.22], [1.05, 3.24], [1.0, 3.16], [0.98, 2.7], [0.9, 2.16], [0.6, 1.78], [0.02, 1.62]]), gold);
  for (const side of [-1, 1]) put(all, tube([[0.98 * side, 2.92, 0], [1.3 * side, 3.02, 0], [1.56 * side, 2.78, 0], [1.46 * side, 2.32, 0], [1.1 * side, 1.98, 0], [0.8 * side, 1.86, 0]], 0.075), gold);
  const star = new THREE.Shape();
  for (let n = 0; n < 10; n++) {
    const [a, r] = [(n / 10) * 2 * PI, n % 2 ? 0.17 : 0.37];
    star[n ? "lineTo" : "moveTo"](Math.sin(a) * r, Math.cos(a) * r);
  }
  put(all, cut(star, 0.14, 0.035), metal("#ffd76a", 0.12), [0, 2.52, 1.04], [-0.06, 0, 0]);
}

/** Clouds in front of the sun, thick enough to sit on. */
function weather(scene) {
  put(scene, ball(1.12), gloss("#ffb400", { roughness: 0.35, emissive: "#ff9200", emissiveIntensity: 0.55 }), [0.42, 2.5, -0.7]);
  const cloud = (balls, k) => (x, y, z) => {
    let far = 9;
    for (const [cx, cy, cz, r] of balls) far = soft(far, dSphere(x, y, z, [cx, cy, cz], r), k);
    // Flat below, as clouds are.
    return -soft(-far, y, 0.22);
  };
  const big = [[-0.98, 0.4, 0, 0.5], [-0.42, 0.72, 0.1, 0.68], [0.34, 0.84, 0, 0.78], [0.98, 0.44, 0.06, 0.52], [0, 0.32, 0.36, 0.52], [0.5, 0.34, 0.42, 0.46], [-0.52, 0.32, 0.4, 0.44]];
  put(scene, skin(cloud(big, 0.12), [-1.7, -0.2, -1], [1.7, 1.8, 1.2], 0.034), matte("#ffffff", { roughness: 0.6, sheen: 0.4 }), [-0.12, 0.72, 0.35]);
  const small = [[-0.4, 0.22, 0, 0.27], [0, 0.36, 0, 0.38], [0.42, 0.22, 0, 0.28], [0.02, 0.16, 0.18, 0.24]];
  put(scene, skin(cloud(small, 0.07), [-0.9, -0.1, -0.6], [0.9, 0.9, 0.7], 0.022), matte("#ffffff", { roughness: 0.6 }), [-0.92, 2.72, 0.5]);
}

/** A year of work as a town. */
function town(scene) {
  const next = chance(20);
  const [lawn, greens] = [new THREE.Group(), ["#1f2a24", "#0e6b34", "#17a34a", "#3ddc6e", "#a6ff9e"]];
  lawn.rotation.y = PI / 4;
  lawn.scale.setScalar(0.78);
  lawn.position.x = -0.08;
  scene.add(lawn);
  put(lawn, box(4.3, 0.3, 4.3, 0.12), gloss("#18201c", { roughness: 0.5 }), [0, -0.15, 0]);
  const all = greens.map(() => []);
  for (let i = 0; i < 7; i++) for (let j = 0; j < 7; j++) {
    const busy = next() ** 1.5 * 0.8 + 0.3 * Math.exp(-((i - 2) ** 2 + (j - 2.4) ** 2) / 6);
    const level = Math.min(4, Math.floor(busy * 5.2));
    const tall = [0.07, 0.34, 0.72, 1.24, 1.95][level] * (level ? 0.85 + next() * 0.35 : 1);
    const one = box(0.5, tall, 0.5, 0.06, 4);
    one.translate((i - 3) * 0.575, tall / 2, (j - 3) * 0.575);
    all[level].push(one);
  }
  all.forEach((some, level) => some.length && put(lawn, merge(some), gloss(greens[level], { roughness: 0.35, emissive: greens[level], emissiveIntensity: level > 2 ? 0.16 : 0 })));
}

/** The world on a stand, with a light on where Maya lives. */
function globe(scene) {
  const bits = Uint8Array.from(atob(LAND), (one) => one.charCodeAt(0));
  const land = (x, y) => (bits[(y * LAND_WIDTH + x) >> 3] >> ((y * LAND_WIDTH + x) & 7)) & 1;
  const all = group(scene, [0, 2.12, 0]);
  const world = group(group(all, [0, 0, 0], [0.12, 0, -0.41]), [0, 0, 0], [0, -0.62, 0]);
  const R = 1.22;
  /** How much land there is round a place, so that the coast is a line and not a stair. */
  const near = (x, y) => {
    let [sum, all] = [0, 0];
    for (let j = -2; j <= 2; j++) for (let i = -2; i <= 2; i++) {
      const [a, b] = [Math.floor(x) + i, Math.min(LAND_HEIGHT - 1, Math.max(0, Math.floor(y) + j))];
      const heavy = Math.exp(-((a + 0.5 - x) ** 2 + (Math.floor(y) + j + 0.5 - y) ** 2) / 0.75);
      sum += heavy * land((a + LAND_WIDTH) % LAND_WIDTH, b);
      all += heavy;
    }
    return sum / all;
  };
  const map = print(2048, 1024, (pen, w, h) => {
    const dots = pen.createImageData(w, h);
    const [sea, earth] = [[24, 78, 205], [250, 226, 182]];
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      const share = THREE.MathUtils.smoothstep(near(((x + 0.5) / w) * LAND_WIDTH, ((y + 0.5) / h) * LAND_HEIGHT), 0.44, 0.52);
      dots.data.set([0, 1, 2].map((c) => sea[c] + (earth[c] - sea[c]) * share).concat(255), (y * w + x) * 4);
    }
    pen.putImageData(dots, 0, 0);
  });
  // The land stands out a little, as on the globes one can feel.
  const ground = new THREE.SphereGeometry(R, 512, 256);
  const [spots, uv] = [ground.attributes.position, ground.attributes.uv];
  for (let n = 0; n < spots.count; n++) {
    const up = 1 + 0.02 * THREE.MathUtils.smoothstep(near(uv.getX(n) * LAND_WIDTH, (1 - uv.getY(n)) * LAND_HEIGHT), 0.4, 0.56);
    spots.setXYZ(n, spots.getX(n) * up, spots.getY(n) * up, spots.getZ(n) * up);
  }
  ground.computeVertexNormals();
  put(world, ground, gloss("#ffffff", { map, roughness: 0.38 }));
  const brass = metal("#e8b04a", 0.2);
  const arc = [];
  for (let n = 0; n <= 20; n++) {
    const a = -PI / 2 - 0.1 + (n / 20) * (PI + 0.2);
    arc.push([Math.cos(a) * 1.42, Math.sin(a) * 1.42, 0]);
  }
  const frame = group(all, [0, 0, 0], [0, 0, -0.41]);
  put(frame, tube(arc, 0.055), brass);
  for (const end of [-1, 1]) put(frame, rod(0.05, 0.3), brass, [0, end * 1.34, 0]);
  put(scene, turned([[0.02, 0], [0.86, 0], [0.88, 0.06], [0.8, 0.13], [0.3, 0.2], [0.12, 0.36], [0.09, 0.62], [0.13, 0.72], [0.02, 0.74]]), brass);
  // As a globe lies in three.js: u runs from -180 degrees, and begins at -x.
  const [lng, lat] = [-58, -34].map((one) => (one / 180) * PI);
  const here = v(Math.cos(lat) * Math.cos(lng), Math.sin(lat), -Math.cos(lat) * Math.sin(lng));
  put(world, ball(0.1, 40), gloss("#ff4a14", { emissive: "#ff4a14", emissiveIntensity: 1.4 }), here.multiplyScalar(R + 0.09).toArray());
}

function clipboard(scene) {
  const all = group(scene, [0, 1.68, 0], [-0.2, 0.24, 0.035]);
  put(all, box(2.5, 3.3, 0.12, 0.05), matte("#a8622f", { roughness: 0.5, clearcoat: 0.4 }));
  const text = (lines, tint) => print(720, 940, (pen, w, h) => {
    pen.fillStyle = tint;
    pen.fillRect(0, 0, w, h);
    lines.forEach(([wide, color], n) => {
      pen.fillStyle = color ?? "#2a211d";
      pen.beginPath();
      pen.roundRect(70, 190 + n * 92, wide, color ? 58 : 26, 14);
      pen.fill();
    });
  });
  printed(all, 2.14, 2.8, 0.02, text([], "#ffd0e0"), "#ffd0e0", [0.07, -0.16, 0.085], [0, 0, -0.07], 0.01);
  printed(all, 2.14, 2.8, 0.02, text([], "#cfe3ff"), "#cfe3ff", [-0.05, -0.15, 0.115], [0, 0, 0.05], 0.01);
  printed(all, 2.14, 2.8, 0.02, text([[500], [570], [330, "#ffcf24"], [540], [420], [560], [250]], "#fffdf8"), "#fffdf8", [0, -0.17, 0.145], [0, 0, -0.012], 0.01);
  const steel = metal("#d9dde2", 0.2);
  put(all, box(1.15, 0.36, 0.14, 0.06), steel, [0, 1.42, 0.2]);
  put(all, box(0.78, 0.3, 0.1, 0.05), steel, [0, 1.62, 0.17]);
  put(all, ring(0.15, 0.045), steel, [0, 1.8, 0.17]);
  put(all, rod(0.05, 1.05), steel, [0, 1.28, 0.27], [0, 0, PI / 2]);
}

/** What is left, on a dial. */
function gauge(scene) {
  const all = group(scene, [0, 1.82, 0], [-0.1, -0.2, 0], 0.92);
  const steel = metal("#e9e4dc", 0.12);
  const from = 0.75 * PI + PI / 2;
  const at = (share) => from - share * 1.5 * PI;
  const face = print(1024, 1024, (pen, w) => {
    pen.fillStyle = "#fff8ec";
    pen.fillRect(0, 0, w, w);
    pen.translate(w / 2, w / 2);
    const arc = (a, b, color) => {
      pen.strokeStyle = color;
      pen.lineWidth = 46;
      pen.beginPath();
      pen.arc(0, 0, 408, -at(a), -at(b));
      pen.stroke();
    };
    arc(0, 0.2, "#e8341c");
    arc(0.215, 0.5, "#ffb020");
    arc(0.515, 1, "#1f9d57");
    for (let n = 0; n <= 40; n++) {
      pen.save();
      pen.rotate(-at(n / 40));
      pen.fillStyle = INK;
      const long = n % 8 === 0;
      pen.fillRect(long ? 296 : 326, long ? -6 : -3, long ? 74 : 44, long ? 12 : 6);
      pen.restore();
    }
    [0, 20, 40, 60, 80, 100].forEach((n) => words(pen, String(n), Math.cos(at(n / 100)) * 234, -Math.sin(at(n / 100)) * 234, 66, INK, 700));
    words(pen, "% left", 0, 250, 62, "#8a7466", 600);
  });
  put(all, turned([[0.02, -0.3], [1.3, -0.3], [1.5, -0.2], [1.56, 0], [1.54, 0.16], [1.46, 0.24], [1.36, 0.2], [1.34, 0.08], [1.34, 0.02], [0.02, 0.02]], true, 220), steel, [0, 0, 0], [PI / 2, 0, 0]);
  put(all, new THREE.CircleGeometry(1.36, 128), matte("#ffffff", { map: face, roughness: 0.6 }), [0, 0, 0.045]);
  const hand = new THREE.Shape([new THREE.Vector2(-0.3, -0.06), new THREE.Vector2(-0.3, 0.06), new THREE.Vector2(1.02, 0.014), new THREE.Vector2(1.02, -0.014)]);
  put(all, cut(hand, 0.05, 0.01), gloss("#e8341c"), [0, 0, 0.14], [0, 0, at(0.66)]);
  put(all, turned([[0.01, 0.12], [0.1, 0.11], [0.15, 0.06], [0.16, 0]]), gloss(INK), [0, 0, 0.12], [PI / 2, 0, 0]);
  put(scene, box(1.5, 0.22, 1, 0.09), gloss("#3d2b24"), [0, 0.11, -0.15]);
  put(scene, box(0.42, 0.6, 0.3, 0.08), gloss("#3d2b24"), [0, 0.38, -0.22]);
}

async function panes(scene) {
  const all = group(scene, [-0.04, 0.12, -0.3], [0, 0.4, 0], 0.78);
  const pictures = await Promise.all(["twilight", "sierra", "blossom", "wave", "fuji"].map(picture));
  pictures.forEach((one, n) => {
    const [w, h] = [2.3, 1.7];
    const pane = group(all, [-0.36 + n * 0.1, 3.36 - n * 0.6, n * 0.62 - 1.2], [-0.06, 0, 0]);
    put(pane, box(w, h, 0.07, 0.034), gloss("#fffaf2", { roughness: 0.4 }));
    put(pane, sheetOf(w - 0.09, h - 0.32), matte("#ffffff", { map: crop(one, (w - 0.09) / (h - 0.32), 0.5, 0.45), roughness: 0.4 }), [0, -0.115, 0.039]);
    ["#ff5f57", "#febc2e", "#28c840"].forEach((color, k) => put(pane, ball(0.047, 32), gloss(color), [-w / 2 + 0.16 + k * 0.145, h / 2 - 0.135, 0.035], [0, 0, 0], [1, 1, 0.5]));
  });
}

function tea(scene) {
  const all = group(scene, [-0.14, 0.05, 0], [0, 0.12, 0], 1.06);
  const china = gloss("#fffaf0", { roughness: 0.3 });
  put(all, turned([[0.02, 0.05], [0.7, 0.05], [0.74, 0], [0.8, 0.05], [1.2, 0.18], [1.52, 0.3], [1.54, 0.34], [1.48, 0.35], [1.15, 0.24], [0.78, 0.12], [0.02, 0.1]]), china);
  put(all, turned([[0.02, 0.2], [0.5, 0.2], [0.52, 0.12], [0.58, 0.14], [0.6, 0.26], [0.86, 0.56], [1.04, 1.0], [1.12, 1.52], [1.16, 1.74], [1.13, 1.78], [1.08, 1.74], [1.03, 1.52], [0.95, 1.02], [0.76, 0.6], [0.5, 0.36], [0.02, 0.32]]), china);
  put(all, tube([[1.04, 1.42, 0], [1.34, 1.52, 0], [1.62, 1.32, 0], [1.56, 0.98, 0], [1.26, 0.76, 0], [0.92, 0.72, 0]], 0.085), china);
  put(all, new THREE.CircleGeometry(1.055, 128), gloss("#b4470a", { roughness: 0.05, clearcoatRoughness: 0.02 }), [0, 1.55, 0], [-PI / 2, 0, 0]);
  put(all, tube([[-0.3, 1.5, 0.55], [-0.5, 1.72, 0.85], [-0.6, 1.82, 0.97], [-0.64, 1.6, 1.06], [-0.66, 1.16, 1.02]], 0.014), matte("#ffffff"));
  const tag = print(300, 380, (pen, w, h) => {
    pen.fillStyle = "#e8482c";
    pen.fillRect(0, 0, w, h);
    words(pen, "12", w / 2, 170, 170, "#fff6e8", 800);
    words(pen, "min", w / 2, 290, 84, "#fff6e8", 700);
  });
  printed(all, 0.46, 0.58, 0.03, tag, "#e8482c", [-0.67, 0.88, 1.1], [-0.12, -0.5, 0.06], 0.02);
}

/** Five ways to say a colour. */
function fan(scene) {
  const all = group(scene, [0.0, 0.3, 0], [-0.16, -0.1, 0], 0.8);
  const hues = [["#ffe58f", "#ffd02e", "#ffb000", "#d98a00"], ["#ffc09b", "#ff8a4c", "#fb5a12", "#c43a00"], ["#ffb3cb", "#ff6f9f", "#ef2f6c", "#ad0f45"], ["#c9b8ff", "#9b7bff", "#6a41f2", "#4320b5"], ["#a5dcff", "#48aefc", "#0a7cf0", "#0450ab"]];
  const names = ["HEX", "RGB", "HSL", "OKLCH", "Swift"];
  hues.forEach((four, n) => {
    const strip = group(all, [0, 0, n * 0.1], [0, 0, 0.62 - n * 0.31]);
    const face = print(300, 1200, (pen, w, h) => {
      pen.fillStyle = "#fffdf9";
      pen.fillRect(0, 0, w, h);
      four.forEach((color, k) => {
        pen.fillStyle = color;
        pen.fillRect(0, k * 246, w, 232);
      });
      words(pen, names[n], w / 2, 1032, 58, INK, 800);
    });
    printed(strip, 0.88, 3.3, 0.06, face, "#fffdf9", [0, 1.42, 0], [0, 0, 0], 0.028, { roughness: 0.5 });
  });
  put(all, turned([[0.01, 0.1], [0.08, 0.09], [0.12, 0.05], [0.13, 0]]), metal("#d9dde2", 0.16), [0, 0, 0.44], [PI / 2, 0, 0]);
}

function battery(scene) {
  const all = group(scene, [0, 0, 0], [0, 0.3, 0]);
  const steel = metal("#e6ebe6", 0.16);
  const [low, high] = [0.36, 2.96];
  const cap = [[0.02, 0], [0.98, 0], [1.06, 0.05], [1.08, 0.14], [1.08, 0.3], [1.03, 0.37], [0.02, 0.38]];
  put(all, turned(cap), steel);
  put(all, turned(cap), steel, [0, 3.32, 0], [PI, 0, 0]);
  put(all, turned([[0.02, 0.24], [0.34, 0.24], [0.42, 0.2], [0.44, 0.1], [0.44, 0]]), steel, [0, 3.3, 0]);
  const top = low + (high - low) * 0.84;
  put(all, rod(0.9, top - low), gloss("#b6f020", { emissive: "#8fd400", emissiveIntensity: 0.55, roughness: 0.15 }), [0, (top + low) / 2, 0]);
  put(all, new THREE.CylinderGeometry(1.02, 1.02, high - low, 128, 1, true), glass("#f2fff4", { side: THREE.DoubleSide, thickness: 0 }), [0, (high + low) / 2, 0]);
  const bolt = new THREE.Shape([[0.12, 0.62], [-0.34, -0.1], [-0.04, -0.1], [-0.12, -0.62], [0.34, 0.12], [0.04, 0.12]].map(([x, y]) => new THREE.Vector2(x, y)));
  put(all, cut(bolt, 0.12, 0.03), gloss("#fffbe8"), [-0.3, 1.5, 1.02], [0, -0.3, 0]);
}

/** The day, as the page tells it: stones on raked sand. */
function stones(scene) {
  const next = chance(7);
  const lines = [[0.02, 0]];
  for (let r = 0.6; r < 7.8; r += 0.02) lines.push([r, r > 1.35 ? 0.12 * Math.cos(((r - 1.35) * 2 * PI) / 0.36) - 0.09 : 0.02]);
  put(scene, turned(lines, false, 200), matte("#f1b793", { roughness: 1, side: THREE.DoubleSide }));
  const stone = (a, b, c, seed) => {
    const [p, q, s] = [next() * 6, next() * 6, seed];
    return (x, y, z) => dEgg(x, y, z, [0, 0, 0], [a, b, c]) - 0.03 * Math.sin(x * 2.1 + p) * Math.cos(z * 1.9 + q) * Math.cos(y * 2 + s);
  };
  put(scene, skin(stone(1.32, 0.58, 1.02, 1), [-1.5, -0.8, -1.3], [1.5, 0.8, 1.3], 0.034), matte("#4d4a4b", { roughness: 0.55, clearcoat: 0.25, clearcoatRoughness: 0.4 }), [0, 0.52, 0], [0, 0.2, 0.02]);
  put(scene, skin(stone(0.98, 0.5, 0.8, 2), [-1.2, -0.7, -1], [1.2, 0.7, 1], 0.03), matte("#f6efe4", { roughness: 0.6 }), [0.07, 1.54, 0], [0.02, 0.7, -0.05]);
  put(scene, skin(stone(0.62, 0.4, 0.54, 3), [-0.8, -0.6, -0.8], [0.8, 0.6, 0.8], 0.024), matte("#c2452b", { roughness: 0.55, clearcoat: 0.25, clearcoatRoughness: 0.4 }), [-0.04, 2.38, 0], [0, 0.3, 0.06]);
}

/** A keyboard from above, and what it says. */
function keys(scene) {
  const next = chance(11);
  const all = group(scene, [0, 0, 0], [0, 0.72, 0], 0.76);
  const cap = (() => {
    const far = (x, y, z) => {
      const t = Math.min(1, Math.max(0, (y + 0.24) / 0.5));
      const half = 0.44 - 0.1 * t;
      const dish = 0.05 * Math.max(0, 1 - (x * x + z * z) / 0.13);
      const [qx, qy, qz] = [Math.abs(x) - half + 0.09, Math.abs(y + dish * 0.5) - 0.25 + 0.09 + dish * 0.5, Math.abs(z) - half + 0.09];
      return (Math.hypot(Math.max(qx, 0), Math.max(qy, 0), Math.max(qz, 0)) + Math.min(Math.max(qx, qy, qz), 0) - 0.09) * 0.9;
    };
    return skin(far, [-0.5, -0.32, -0.5], [0.5, 0.32, 0.5], 0.022);
  })();
  const say = (text, size, color) => matte(color, { alphaMap: print(256, 256, (pen, w, h) => words(pen, text, w / 2, h / 2, size, "#fff", 700)), transparent: true, alphaTest: 0.5 });
  put(all, sheetOf(14, 14), matte("#0a1a66"), [0, -0.26, 0], [-PI / 2, 0, 0]);
  const letters = "QWERTASDFGZXCVBYUIOPHJKLNM";
  for (let j = -6; j <= 6; j++) for (let i = -6; i <= 6; i++) {
    const at = [(i + (j % 2 ? 0.25 : 0)) * 0.93, 0, j * 0.93];
    const said = j === 0 && Math.abs(i) <= 2 ? ":3000"[i + 2] : null;
    put(all, cap, gloss(said ? "#ff6a1a" : "#2f55ff", { roughness: 0.45, clearcoat: 0.35, clearcoatRoughness: 0.3 }), [at[0], said ? 0.05 : 0, at[2]]);
    put(all, sheetOf(0.56, 0.56), say(said ?? letters[Math.floor(next() * 26)], said ? 200 : 96, said ? "#fff6e8" : "#aebcff"), [at[0], (said ? 0.05 : 0) + 0.225, at[2]], [-PI / 2, 0, 0]);
  }
}

function headphones(scene) {
  const all = group(scene, [0, 0.86, 0], [0.06, -0.62, 0.05], 0.94);
  const [shell, skinny, steel] = [gloss("#fff1dc", { roughness: 0.4 }), matte("#3a2622", { roughness: 0.7 }), metal("#e6e2dc", 0.15)];
  const arch = (r, up, a) => Array.from({ length: 21 }, (_, n) => {
    const t = -a + (n / 20) * 2 * a;
    return [Math.sin(t) * r, up + Math.cos(t) * r * 1.12, 0];
  });
  const flat = (points, w, d) => {
    const path = new THREE.CatmullRomCurve3(points.map((p) => v(...p)));
    const outline = new THREE.Shape();
    outline.absellipse(0, 0, d, w, 0, 2 * PI);
    return new THREE.ExtrudeGeometry(outline, { steps: 90, extrudePath: path, curveSegments: 32 });
  };
  put(all, flat(arch(1.34, 0.98, 1.32), 0.27, 0.085), shell);
  put(all, flat(arch(1.22, 0.98, 0.95), 0.23, 0.1), skinny);
  for (const side of [-1, 1]) {
    put(all, tube([[side * 1.3, 1.36, 0], [side * 1.4, 1.0, 0], [side * 1.42, 0.55, 0]], 0.062), steel);
    const cup = group(all, [side * 1.24, 0.22, 0], [0, 0, side * -0.1]);
    const wheel = [[0.01, 0.34], [0.36, 0.33], [0.58, 0.27], [0.7, 0.14], [0.72, 0], [0.66, -0.08], [0.01, -0.08]];
    put(cup, turned(wheel), shell, [0, 0, 0], [0, 0, side * -PI / 2], [1.16, 1, 0.98]);
    put(cup, ring(0.5, 0.2), skinny, [side * -0.2, 0, 0], [0, PI / 2, 0], [1, 1.16, 0.8]);
    put(cup, rod(0.5, 0.1), matte("#241614"), [side * -0.1, 0, 0], [0, 0, PI / 2]);
    put(cup, turned([[0.01, 0.03], [0.25, 0.025], [0.29, 0]]), steel, [side * 0.33, 0, 0], [0, 0, side * -PI / 2]);
  }
}

/** A screen that has looked at you for long enough. */
function screen(scene) {
  const all = group(scene, [0, 0.12, 0], [0, -0.42, 0]);
  const shell = gloss("#ffe9cf", { roughness: 0.4 });
  const body = (x, y, z) => {
    const taper = 1 + 0.2 * Math.min(0, z);
    const out = dBox(x / taper, (y - 1.72) / taper + 1.72 - 0.0, z, [0, 1.72, -0.35], [1.42, 1.28, 1.12], 0.34);
    return Math.max(out, -dBox(x, y, z, [0, 1.86, 0.95], [1.12, 0.9, 0.34], 0.2)) * 0.85;
  };
  put(all, skin(body, [-1.6, 0.2, -1.7], [1.6, 3.2, 1], 0.034), shell);
  const tired = print(1024, 800, (pen, w, h) => {
    const glow = pen.createRadialGradient(w / 2, h / 2, 60, w / 2, h / 2, 640);
    glow.addColorStop(0, "#1d6b68");
    glow.addColorStop(1, "#072b2d");
    pen.fillStyle = glow;
    pen.fillRect(0, 0, w, h);
    pen.strokeStyle = "#b8fff0";
    pen.lineWidth = 34;
    pen.lineCap = "round";
    for (const x of [330, 694]) {
      pen.beginPath();
      pen.arc(x, 300, 84, 0.12 * PI, 0.88 * PI);
      pen.stroke();
    }
    pen.beginPath();
    pen.ellipse(w / 2, 530, 46, 34, 0, 0, 2 * PI);
    pen.stroke();
    words(pen, "z", 830, 190, 150, "#b8fff0", 700);
    words(pen, "z", 916, 90, 100, "#b8fff0", 700);
  });
  const bulge = new THREE.PlaneGeometry(2.3, 1.84, 40, 40);
  const spots = bulge.attributes.position;
  for (let n = 0; n < spots.count; n++) spots.setZ(n, 0.14 * (1 - (spots.getX(n) / 1.15) ** 2 * 0.5 - (spots.getY(n) / 0.92) ** 2 * 0.5));
  bulge.computeVertexNormals();
  put(all, bulge, gloss("#ffffff", { map: tired, emissiveMap: tired, emissive: "#ffffff", emissiveIntensity: 0.7, roughness: 0.2, clearcoatRoughness: 0.03 }), [0, 1.86, 0.62]);
  put(all, box(2, 0.3, 1.5, 0.13), shell, [0, 0.12, -0.3]);
  put(all, box(1.1, 0.4, 0.9, 0.06), shell, [0, 0.36, -0.35]);
  put(all, rod(0.09, 0.08), gloss("#ff5a2c"), [1.02, 0.7, 0.8], [PI / 2, 0, 0]);
  for (let n = 0; n < 5; n++) put(all, box(0.62, 0.035, 0.03, 0.012), matte("#b99c7c"), [-0.8, 0.62 + n * 0.075, 0.775]);
}

function notebook(scene) {
  const all = group(scene, [0, 1.6, -0.1], [-0.24, 0.26, 0.05]);
  put(all, box(2.4, 3.1, 0.1, 0.05), gloss("#2446e8", { roughness: 0.5 }), [0, 0, -0.1]);
  const page = print(960, 1220, (pen, w, h) => {
    pen.fillStyle = "#fffdf6";
    pen.fillRect(0, 0, w, h);
    pen.fillStyle = "#cfe0f7";
    for (let y = 250; y < h - 60; y += 104) pen.fillRect(0, y, w, 5);
    pen.strokeStyle = "#1b2a6b";
    pen.lineWidth = 15;
    pen.lineCap = pen.lineJoin = "round";
    [[100, 236, 640], [100, 340, 520], [100, 444, 700]].forEach(([x, y, long], n) => {
      pen.beginPath();
      for (let k = 0; k <= long; k += 4) {
        const up = Math.sin(k * 0.115 + n * 2) * 25 + Math.sin(k * 0.043 + n) * 16;
        pen[k ? "lineTo" : "moveTo"](x + k + Math.cos(k * 0.115 + n) * 12, y - 34 - up * (Math.sin(k * 0.031 + n) > -0.72 ? 1 : 0.12));
      }
      pen.stroke();
    });
    // A thought that was nicer drawn.
    pen.strokeStyle = "#ef3f6b";
    pen.lineWidth = 19;
    pen.beginPath();
    pen.moveTo(480, 1000);
    pen.bezierCurveTo(140, 780, 250, 560, 400, 590);
    pen.bezierCurveTo(470, 604, 480, 660, 482, 700);
    pen.bezierCurveTo(492, 650, 520, 590, 600, 590);
    pen.bezierCurveTo(760, 590, 800, 800, 470, 1010);
    pen.stroke();
  });
  for (let n = 0; n < 5; n++) put(all, box(2.3, 3, 0.014, 0.006, 2), matte("#fff9ec"), [0.012 * n - 0.02, -0.01 * n + 0.02, -0.04 + n * 0.018]);
  put(all, sheetOf(2.28, 2.98), matte("#ffffff", { map: page }), [0.03, -0.02, 0.046]);
  const steel = metal("#e4e6ea", 0.15);
  for (let n = 0; n < 11; n++) put(all, ring(0.13, 0.022), steel, [-1.05 + n * 0.21, 1.5, -0.02], [0, PI / 2 + 0.12, 0]);
  const pencil = group(scene, [0.62, 1.28, 0.92], [0.32, 0.1, -0.5]);
  const six = (r, h, top = r) => new THREE.CylinderGeometry(top, r, h, 6).toNonIndexed();
  const wood = six(0.13, 2);
  wood.computeVertexNormals();
  put(pencil, wood, gloss("#ffb600", { roughness: 0.4 }));
  put(pencil, new THREE.CylinderGeometry(0.128, 0.03, 0.34, 40), matte("#f3cf9c"), [0, -1.17, 0]);
  put(pencil, new THREE.CylinderGeometry(0.045, 0.004, 0.12, 24), matte("#26211f"), [0, -1.29, 0]);
  put(pencil, rod(0.136, 0.24), metal("#d7dadf", 0.25), [0, 1.12, 0]);
  put(pencil, box(0.25, 0.26, 0.25, 0.1), matte("#ff7f9a"), [0, 1.33, 0]);
}

/** A chip on its board. */
function chip(scene) {
  const all = group(scene, [0, 0, 0.12], [0, 0.6, 0], 0.88);
  const tracks = print(2048, 2048, (pen, w) => {
    pen.fillStyle = "#ff6d14";
    pen.fillRect(0, 0, w, w);
    pen.strokeStyle = "#ffb45e";
    pen.lineWidth = 11;
    pen.lineJoin = "round";
    const middle = w / 2;
    for (let side = 0; side < 4; side++) {
      pen.save();
      pen.translate(middle, middle);
      pen.rotate((side * PI) / 2);
      for (let n = 0; n < 12; n++) {
        const x = (n - 5.5) * 38;
        const lean = (n - 5.5) * 62;
        const [one, two] = [330 + Math.abs(n - 5.5) * 26, 470 + Math.abs(n - 5.5) * 30];
        const end = n % 3 === 1 ? two + 90 : 1100;
        pen.beginPath();
        pen.moveTo(x, 200);
        pen.lineTo(x, one);
        pen.lineTo(x + lean * 0.8, one + Math.abs(lean) * 0.8);
        pen.lineTo(x + lean * 0.8, Math.max(end, one + Math.abs(lean) * 0.8));
        pen.stroke();
        if (end < 1100) {
          pen.fillStyle = "#ffe1b8";
          pen.beginPath();
          pen.arc(x + lean * 0.8, Math.max(end, one + Math.abs(lean) * 0.8), 18, 0, 2 * PI);
          pen.fill();
        }
      }
      pen.restore();
    }
  });
  put(all, sheetOf(12, 12), gloss("#ffffff", { map: tracks, roughness: 0.5, clearcoat: 0.4 }), [0, 0, 0], [-PI / 2, 0, 0]);
  const gold = metal("#ffcf6b", 0.2);
  const pins = [];
  for (let side = 0; side < 4; side++) for (let n = 0; n < 12; n++) {
    const pin = merge([box(0.12, 0.05, 0.34, 0.02, 2).translate(0, 0.03, 1.5), box(0.12, 0.24, 0.05, 0.02, 2).translate(0, 0.13, 1.35), box(0.12, 0.05, 0.2, 0.02, 2).translate(0, 0.24, 1.27)]);
    pin.translate((n - 5.5) * 0.2227, 0, 0).rotateY((side * PI) / 2);
    pins.push(pin);
  }
  put(all, merge(pins), gold);
  put(all, box(2.6, 0.42, 2.6, 0.07), gloss("#1d1a1c", { roughness: 0.6, clearcoat: 0.35, clearcoatRoughness: 0.35 }), [0, 0.32, 0]);
  const said = print(1024, 1024, (pen, w) => {
    words(pen, "61%", w / 2, 500, 340, "#fff", 800);
    words(pen, "in use", w / 2, 740, 104, "#fff", 600);
    pen.beginPath();
    pen.arc(130, 130, 44, 0, 2 * PI);
    pen.fill();
  });
  put(all, sheetOf(2.4, 2.4), matte("#fff1dd", { alphaMap: said, transparent: true, alphaTest: 0.5 }), [0, 0.534, 0], [-PI / 2, 0, 0]);
}

/** Eight minutes to eleven. */
function alarm(scene) {
  const all = group(scene, [0, 1.62, 0], [0, -0.3, 0]);
  const [shell, steel] = [gloss("#e5301a", { roughness: 0.35 }), metal("#f0ece4", 0.12)];
  put(all, turned([[0.01, -0.5], [0.9, -0.5], [1.2, -0.38], [1.3, -0.1], [1.32, 0.2], [1.28, 0.34], [1.18, 0.36], [1.14, 0.26], [1.14, 0.2], [0.01, 0.2]], true, 200), shell, [0, 0, 0], [PI / 2, 0, 0]);
  const face = print(1024, 1024, (pen, w) => {
    pen.fillStyle = "#fffaf0";
    pen.fillRect(0, 0, w, w);
    for (let n = 0; n < 60; n++) {
      pen.save();
      pen.translate(w / 2, w / 2);
      pen.rotate((n / 60) * 2 * PI);
      pen.fillStyle = INK;
      pen.fillRect(n % 5 ? -3 : -8, -482, n % 5 ? 6 : 16, n % 5 ? 26 : 48);
      pen.restore();
    }
    for (let n = 1; n <= 12; n++) words(pen, String(n), w / 2 + Math.sin((n / 6) * PI) * 364, w / 2 - Math.cos((n / 6) * PI) * 364, 104, INK, 800);
  });
  put(all, new THREE.CircleGeometry(1.15, 128), matte("#ffffff", { map: face, roughness: 0.6 }), [0, 0, 0.225]);
  const hand = (long, wide, turn, lift, color) => put(all, box(wide, long, 0.035, 0.016), gloss(color), [Math.sin(turn) * long * 0.4, Math.cos(turn) * long * 0.4, lift], [0, 0, -turn]);
  hand(0.66, 0.1, ((10 + 52 / 60) / 12) * 2 * PI, 0.27, INK);
  hand(0.96, 0.07, (52 / 60) * 2 * PI, 0.32, INK);
  hand(0.96, 0.028, 0.6 * PI, 0.35, "#1f3df0");
  put(all, rod(0.085, 0.1), gloss("#1f3df0"), [0, 0, 0.35], [PI / 2, 0, 0]);
  for (const side of [-1, 1]) {
    const bell = group(all, [side * 0.8, 1.32, -0.05], [0, 0, side * -0.52]);
    put(bell, turned([[0.56, 0], [0.55, 0.12], [0.46, 0.32], [0.28, 0.46], [0.01, 0.5], [0.01, 0.46], [0.42, 0.28], [0.51, 0.1], [0.53, 0]]), steel);
    put(bell, ball(0.075, 32), steel, [0, 0.54, 0]);
    put(bell, rod(0.05, 0.3), steel, [0, -0.08, 0]);
    put(all, rod(0.09, 0.62, 0.12), shell, [side * 0.82, -1.28, 0], [0, 0, side * 0.5]);
    put(all, ball(0.13, 40), steel, [side * 0.98, -1.5, 0]);
  }
  put(all, rod(0.035, 0.42), steel, [0, 1.42, -0.05]);
  put(all, box(0.3, 0.17, 0.17, 0.06), steel, [0, 1.62, -0.05]);
  put(all, tube([[-0.5, 1.78, -0.05], [-0.36, 2.02, -0.05], [0, 2.12, -0.05], [0.36, 2.02, -0.05], [0.5, 1.78, -0.05]], 0.05), steel);
}

const above = (angle = 21) => ({ from: [0, 12.2, 5.4], to: [0, 0.1, 0.14], angle });

/** In the order they hang. `src/components/opening/things.ts` says what is told about each, and has to agree. */
export const things = [
  { name: "Focus", back: "#ff9fb4", ink: INK, build: tomato },
  { name: "Streak", back: "#4a22c9", ink: CREAM, build: flame },
  { name: "Now playing", back: "#ff8412", ink: INK, build: record },
  { name: "Contests", back: "#3b130c", ink: CREAM, build: trophy, light: { fill: 5, key: 0.9, rim: 2 }, exposure: 0.42 },
  { name: "Weather", back: "#4fb4ff", ink: INK, build: weather },
  { name: "GitHub", back: "#0f1512", ink: CREAM, build: town, eye: { from: [0, 8.2, 11], to: [0, 0.72, 0], angle: 25 } },
  { name: "World clock", back: "#2a1a5e", ink: CREAM, build: globe, light: { fill: 1.4 } },
  { name: "Clipboard", back: "#ffc928", ink: INK, build: clipboard },
  { name: "AI limits", back: "#d8482a", ink: CREAM, build: gauge },
  { name: "Windows", back: "#a996ff", ink: INK, build: panes },
  { name: "Timer", back: "#7fb58a", ink: INK, build: tea, eye: { from: [0, 6.2, 12], to: [0, 1.28, 0], angle: 22 } },
  { name: "Colours", back: "#f2e4cc", ink: INK, build: fan },
  { name: "Battery", back: "#06463f", ink: CREAM, build: battery },
  { name: "Your day", back: "#f1b793", ink: INK, build: stones, deep: 7, eye: { from: [0, 5.2, 12], to: [0, 1.5, 0], angle: 22 } },
  { name: "Ports", back: "#2f55ff", ink: CREAM, build: keys, bare: true, eye: above(20) },
  { name: "Headphones", back: "#ff6b57", ink: INK, build: headphones },
  { name: "Screen time", back: "#22b8a8", ink: INK, build: screen },
  { name: "Notes", back: "#ff94bd", ink: INK, build: notebook },
  { name: "Memory", back: "#ff6d14", ink: INK, build: chip, bare: true, eye: above(20) },
  { name: "Next event", back: "#8fd0ff", ink: INK, build: alarm },
];
