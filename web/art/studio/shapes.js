import * as THREE from "three/webgpu";
import { mergeGeometries } from "three/examples/jsm/utils/BufferGeometryUtils.js";
import { RoundedBoxGeometry } from "three/examples/jsm/geometries/RoundedBoxGeometry.js";

export const v = (x, y, z) => new THREE.Vector3(x, y, z);

// ---------------------------------------------------------------- what things are made of

/** Lacquer, plastic, fruit: a colour under a clear coat. */
export const gloss = (color, more) => new THREE.MeshPhysicalMaterial({ color, roughness: 0.42, clearcoat: 1, clearcoatRoughness: 0.12, ...more });
/** Clay and paper. */
export const matte = (color, more) => new THREE.MeshPhysicalMaterial({ color, roughness: 0.85, ...more });
export const metal = (color, roughness = 0.22, more) => new THREE.MeshPhysicalMaterial({ color, roughness, metalness: 1, ...more });
export const glass = (color = "#ffffff", more) => new THREE.MeshPhysicalMaterial({ color, roughness: 0.02, transmission: 1, ior: 1.45, ...more });

// ---------------------------------------------------------------- shapes

export const box = (w, h, d, r = 0.05, soft = 5) => new RoundedBoxGeometry(w, h, d, soft, Math.min(r, w / 2 - 1e-4, h / 2 - 1e-4, d / 2 - 1e-4));
export const ball = (r, soft = 96) => new THREE.SphereGeometry(r, soft, soft / 2);
export const rod = (r, h, top = r) => new THREE.CylinderGeometry(top, r, h, 96);
export const tube = (points, r, closed = false) => new THREE.TubeGeometry(new THREE.CatmullRomCurve3(points.map((p) => v(...p)), closed), 160, r, 32, closed);
export const ring = (r, thick) => new THREE.TorusGeometry(r, thick, 40, 160);
export const merge = (all) => mergeGeometries(all.map((g) => (g.index ? g.toNonIndexed() : g)));

/** Something turned on a wheel: [radius, height] from the bottom up. Corners are rounded by going through them smoothly. */
export function turned(points, smooth = true, around = 160) {
  const flat = points.map(([x, y]) => new THREE.Vector2(x, y));
  // Outside is where the outline has it on its right. The other way round, one would look at it from within.
  const area = flat.reduce((sum, a, n) => sum + a.x * (flat[(n + 1) % flat.length].y - a.y) - a.y * (flat[(n + 1) % flat.length].x - a.x), 0);
  if (area < 0) flat.reverse();
  return new THREE.LatheGeometry(smooth ? new THREE.SplineCurve(flat).getPoints(points.length * 14) : flat, around);
}

/** A flat outline with a thickness and soft edges. */
export function cut(shape, depth, edge = 0.05) {
  const made = new THREE.ExtrudeGeometry(shape, { depth: depth - edge * 2, bevelSize: edge, bevelThickness: edge, bevelOffset: -edge, bevelSegments: 6, curveSegments: 48 });
  made.translate(0, 0, -(depth / 2 - edge));
  return made;
}

// ---------------------------------------------------------------- soft shapes, from how far a point is from them

export const soft = (a, b, k) => {
  const h = Math.max(k - Math.abs(a - b), 0) / k;
  return Math.min(a, b) - h * h * k * 0.25;
};
export const dSphere = (x, y, z, [cx, cy, cz], r) => Math.hypot(x - cx, y - cy, z - cz) - r;
export const dEgg = (x, y, z, [cx, cy, cz], [a, b, c]) => {
  const p = Math.hypot((x - cx) / a, (y - cy) / b, (z - cz) / c);
  const q = Math.hypot((x - cx) / (a * a), (y - cy) / (b * b), (z - cz) / (c * c));
  return q === 0 ? -Math.min(a, b, c) : (p * (p - 1)) / q;
};
/** A line between two points, thick `r` here and `s` there. */
export const dLimb = (x, y, z, a, b, r, s) => {
  const [dx, dy, dz] = [b[0] - a[0], b[1] - a[1], b[2] - a[2]];
  const t = Math.min(1, Math.max(0, ((x - a[0]) * dx + (y - a[1]) * dy + (z - a[2]) * dz) / (dx * dx + dy * dy + dz * dz)));
  return Math.hypot(x - a[0] - dx * t, y - a[1] - dy * t, z - a[2] - dz * t) - (r + (s - r) * t);
};
export const dBox = (x, y, z, [cx, cy, cz], [a, b, c], r) => {
  const [qx, qy, qz] = [Math.abs(x - cx) - a + r, Math.abs(y - cy) - b + r, Math.abs(z - cz) - c + r];
  return Math.hypot(Math.max(qx, 0), Math.max(qy, 0), Math.max(qz, 0)) + Math.min(Math.max(qx, qy, qz), 0) - r;
};

/** The surface of a distance, as surface nets. Its uv runs with the height, so that a colour can run up it. */
export function skin(far, low, high, cell = 0.035) {
  const n = [0, 1, 2].map((k) => Math.ceil((high[k] - low[k]) / cell) + 1);
  const [nx, ny, nz] = n;
  const field = new Float32Array(nx * ny * nz);
  for (let k = 0, at = 0; k < nz; k++) for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) field[at++] = far(low[0] + i * cell, low[1] + j * cell, low[2] + k * cell);
  const names = new Int32Array(nx * ny * nz).fill(-1);
  const [spots, faces] = [[], []];
  const step = [1, nx, nx * ny];
  for (let k = 0; k < nz - 1; k++) for (let j = 0; j < ny - 1; j++) for (let i = 0; i < nx - 1; i++) {
    const at = i + j * nx + k * nx * ny;
    let [sx, sy, sz, count] = [0, 0, 0, 0];
    for (let axis = 0; axis < 3; axis++) for (let e = 0; e < 4; e++) {
      const [one, two] = [(axis + 1) % 3, (axis + 2) % 3];
      const from = [0, 0, 0];
      from[one] = e & 1;
      from[two] = e >> 1;
      const a = field[at + from[0] * step[0] + from[1] * step[1] + from[2] * step[2]];
      const b = field[at + from[0] * step[0] + from[1] * step[1] + from[2] * step[2] + step[axis]];
      if (a < 0 === b < 0) continue;
      from[axis] = a / (a - b);
      sx += from[0]; sy += from[1]; sz += from[2]; count++;
    }
    if (!count) continue;
    names[at] = spots.length / 3;
    spots.push(low[0] + (i + sx / count) * cell, low[1] + (j + sy / count) * cell, low[2] + (k + sz / count) * cell);
  }
  for (let k = 1; k < nz - 1; k++) for (let j = 1; j < ny - 1; j++) for (let i = 1; i < nx - 1; i++) {
    const at = i + j * nx + k * nx * ny;
    for (let axis = 0; axis < 3; axis++) {
      const [a, b] = [field[at] < 0, field[at + step[axis]] < 0];
      if (a === b) continue;
      const [p, q] = [step[(axis + 1) % 3], step[(axis + 2) % 3]];
      const four = [names[at - p - q], names[at - q], names[at], names[at - p]];
      if (!a) four.reverse();
      faces.push(four[0], four[1], four[2], four[0], four[2], four[3]);
    }
  }
  const [normals, uvs, e] = [[], [], cell * 0.5];
  for (let s = 0; s < spots.length; s += 3) {
    const [x, y, z] = [spots[s], spots[s + 1], spots[s + 2]];
    const g = v(far(x + e, y, z) - far(x - e, y, z), far(x, y + e, z) - far(x, y - e, z), far(x, y, z + e) - far(x, y, z - e)).normalize();
    // Once more towards the surface, for a finer line than the cells have.
    const off = far(x, y, z);
    spots[s] -= g.x * off * 0.7; spots[s + 1] -= g.y * off * 0.7; spots[s + 2] -= g.z * off * 0.7;
    normals.push(g.x, g.y, g.z);
    uvs.push(0.5, (y - low[1]) / (high[1] - low[1]));
  }
  const made = new THREE.BufferGeometry();
  made.setAttribute("position", new THREE.Float32BufferAttribute(spots, 3));
  made.setAttribute("normal", new THREE.Float32BufferAttribute(normals, 3));
  made.setAttribute("uv", new THREE.Float32BufferAttribute(uvs, 2));
  made.setIndex(faces);
  return made;
}

/** Where one meets that surface from outside, and which way it faces there. */
export function meets(far, from, to) {
  const way = to.clone().sub(from).normalize();
  const at = from.clone();
  for (let n = 0; n < 200; n++) at.addScaledVector(way, far(at.x, at.y, at.z) * 0.6);
  const e = 0.002;
  const { x, y, z } = at;
  return { at, out: v(far(x + e, y, z) - far(x - e, y, z), far(x, y + e, z) - far(x, y - e, z), far(x, y, z + e) - far(x, y, z - e)).normalize() };
}

// ---------------------------------------------------------------- what is printed on them

/** A drawing to be put on something. `draw` gets the pen, and how wide and high the sheet is. */
export function print(width, height, draw) {
  const sheet = Object.assign(document.createElement("canvas"), { width, height });
  draw(sheet.getContext("2d"), width, height);
  const made = new THREE.CanvasTexture(sheet);
  made.colorSpace = THREE.SRGBColorSpace;
  made.anisotropy = 8;
  return made;
}
/** Colours that run from the bottom up. */
export const blend = (...stops) => print(8, 512, (pen, w, h) => {
  const run = pen.createLinearGradient(0, h, 0, 0);
  stops.forEach(([at, color]) => run.addColorStop(at, color));
  pen.fillStyle = run;
  pen.fillRect(0, 0, w, h);
});
export const picture = async (name) => {
  const made = await new THREE.TextureLoader().loadAsync(`/walls/${name}.webp`);
  made.colorSpace = THREE.SRGBColorSpace;
  return made;
};
/** A piece of a picture, cut to a shape `ratio` wide for its height. */
export function crop(texture, ratio, x = 0.5, y = 0.5) {
  const { width, height } = texture.image;
  const w = Math.min(width, height * ratio), h = Math.min(height, width / ratio);
  return print(Math.round(700 * Math.sqrt(ratio)), Math.round(700 / Math.sqrt(ratio)), (pen, a, b) => pen.drawImage(texture.image, (width - w) * x, (height - h) * y, w, h, 0, 0, a, b));
}
export const words = (pen, text, x, y, size, color, weight = 800, face = "Figtree") => {
  pen.font = `${weight} ${size}px ${face}`;
  pen.fillStyle = color;
  pen.textAlign = "center";
  pen.textBaseline = "alphabetic";
  const seen = pen.measureText(text);
  pen.fillText(text, x, y + (seen.actualBoundingBoxAscent - seen.actualBoundingBoxDescent) / 2);
};

/** A mesh, where it is and how it is turned. */
export function put(parent, geometry, material, at = [0, 0, 0], turn = [0, 0, 0], size = 1) {
  const made = new THREE.Mesh(geometry, material);
  made.position.set(...at);
  made.rotation.set(...turn);
  if (Array.isArray(size)) made.scale.set(...size);
  else made.scale.setScalar(size);
  parent.add(made);
  return made;
}
export function group(parent, at = [0, 0, 0], turn = [0, 0, 0], size = 1) {
  const made = new THREE.Group();
  made.position.set(...at);
  made.rotation.set(...turn);
  made.scale.setScalar(size);
  parent.add(made);
  return made;
}
export const sheetOf = (w, h) => new THREE.PlaneGeometry(w, h);
/** Always the same chance. */
export const chance = (seed) => () => ((seed = (seed * 16807) % 2147483647) - 1) / 2147483646;
