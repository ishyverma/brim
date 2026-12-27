// Words, one at a time. Measured as on a screen of 1920 by 1080.
import { clamp, ease, mix } from "./move.js";
import { THREE } from "./world.js";

const pen = document.createElement("canvas").getContext("2d");
const PLANE = new THREE.PlaneGeometry(1, 1);
const kept = new Map();
function word(text, size, color, weight, sharp) {
  const name = [text, size, color, weight].join("|");
  if (kept.has(name)) return kept.get(name);
  const font = (k) => `${weight} ${size * k}px Figtree`, track = -0.035 * size;
  pen.font = font(1); pen.letterSpacing = `${track}px`;
  const wide = pen.measureText(text).width, [w, h] = [wide + size * 0.3, size * 1.5];
  const sheet = Object.assign(document.createElement("canvas"), { width: Math.ceil(w * sharp), height: Math.ceil(h * sharp) }), p = sheet.getContext("2d");
  p.font = font(sharp); p.letterSpacing = `${track * sharp}px`; p.fillStyle = "#000"; p.fillRect(0, 0, sheet.width, sheet.height); p.fillStyle = "#fff"; p.textBaseline = "alphabetic"; p.fillText(text, size * 0.15 * sharp, size * 1.08 * sharp);
  const map = new THREE.CanvasTexture(sheet); map.anisotropy = 4;
  const made = { map, w, h, wide }; kept.set(name, made); return made;
}

/** A line of words. Each springs up in its turn and they all leave together. `|` begins a new line. */
export function makeLine(over, sharp, { text, x = 960, y = 200, size = 130, color = "#fff3e0", weight = 800, align = "center", from, to, step = 0.07, long = 0.55, way = "up", gap = 1.04 }) {
  const all = new THREE.Group(); over.add(all);
  const pieces = [];
  text.split("|").forEach((row, r) => {
    const words = row.split(" ").map((w) => word(w, size, color, weight, sharp)), space = size * 0.235;
    const long = words.reduce((s, w) => s + w.wide, 0) + space * (words.length - 1);
    let left = align === "center" ? x - long / 2 : align === "right" ? x - long : x;
    for (const w of words) {
      const mesh = new THREE.Mesh(PLANE, new THREE.MeshBasicMaterial({ color, alphaMap: w.map, transparent: true, depthTest: false, depthWrite: false, toneMapped: false, side: THREE.DoubleSide }));
      // The eye has y going down, so everything is upside down for it.
      pieces.push({ mesh, x: left + w.wide / 2, y: y + r * size * gap, w: w.w, h: w.h, n: pieces.length }); left += w.wide + space; all.add(mesh);
    }
  });
  return (t) => {
    all.visible = t >= from && t < to; if (!all.visible) return false;
    let moving = false;
    for (const p of pieces) {
      const k = clamp((t - from - p.n * step) / long), off = clamp((t - (to - 0.16)) / 0.16), e = ease.spring(k), seen = clamp(k * 5) * (1 - off);
      if (k < 1 || off > 0) moving = true;
      const big = way === "stamp" ? mix(1.9, 1, ease.out(clamp(k * 2.4))) + (k > 0.4 ? 0 : 0) : mix(0.72, 1, e);
      p.mesh.visible = seen > 0.002; p.mesh.material.opacity = seen;
      p.mesh.position.set(p.x, p.y + (way === "stamp" ? 0 : (1 - e) * size * 0.75) - off * off * size * 0.35, p.n * 0.001);
      p.mesh.scale.set(p.w * big, -p.h * big, 1); p.mesh.rotation.z = way === "stamp" ? 0 : (1 - e) * (p.n % 2 ? -0.09 : 0.09);
    }
    return moving;
  };
}
