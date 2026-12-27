// What there is: Brim, and the old Dock.
import * as THREE from "three/webgpu";

import { ball, blend, box, dEgg, gloss, group, matte, meets, print, put, skin, soft, tube, v } from "../../web/art/studio/shapes.js";
import { clamp, mix } from "./move.js";

/** How high the line is that Brim holds on to, in its own measures. */
const GRIP = 1.23;
const flat = (color, more) => new THREE.MeshBasicMaterial({ color, toneMapped: false, ...more });
/** A soft round spot of light, or of shade. */
const spot = (power = 2) => print(256, 256, (pen, w) => {
  const run = pen.createRadialGradient(w / 2, w / 2, 0, w / 2, w / 2, w / 2);
  for (let n = 0; n <= 16; n++) run.addColorStop(n / 16, `rgba(255,255,255,${(1 - n / 16) ** power})`);
  pen.fillStyle = run;
  pen.fillRect(0, 0, w, w);
});

export function makeBrim() {
  const all = new THREE.Group(), lean = group(all), whole = group(lean, [0, -GRIP, 0]);
  const far = (x, y, z) => {
    const [px, py, pz] = [Math.abs(x) / 1.3, Math.abs(y - 1.42) / 1.36, Math.abs(z) / 0.98];
    return ((px ** 2.5 + py ** 2.5 + pz ** 2.3) ** (1 / 2.42) - 1) * 0.92;
  };
  const cutBelow = new THREE.Plane(v(0, 1, 0), 0), clips = [cutBelow];
  const own = (m) => Object.assign(m, { clippingPlanes: clips, clipShadows: true });
  put(whole, skin(far, [-1.5, 0, -1.2], [1.5, 3, 1.2], 0.03), own(gloss("#ffffff", { map: blend([0.3, "#ff8a35"], [0.62, "#ffb066"], [1, "#ffe0b5"]), roughness: 0.34, clearcoatRoughness: 0.2 })));
  const dark = own(gloss("#1c100c", { roughness: 0.16, clearcoatRoughness: 0.02 })), line = own(gloss("#2a150d", { roughness: 0.4 })), light = own(flat("#ffffff"));
  const eyes = [-1, 1].map((side) => {
    const eye = group(whole);
    return {
      side, eye, open: put(eye, ball(1, 64), dark, [0, 0, 0], [0, 0, 0], [0.175, 0.265, 0.08]), glint: put(eye, ball(0.05, 32), light, [0.045, 0.115, 0.085], [0, 0, 0], [1, 1.15, 0.5]),
      happy: put(eye, tube([[-0.17, -0.06, 0], [-0.09, 0.07, 0.03], [0, 0.11, 0.04], [0.09, 0.07, 0.03], [0.17, -0.06, 0]], 0.04), line),
      asleep: put(eye, tube([[-0.17, 0.05, 0], [-0.09, -0.05, 0.03], [0, -0.085, 0.04], [0.09, -0.05, 0.03], [0.17, 0.05, 0]], 0.036), line),
    };
  });
  const mouth = group(whole), hole = put(mouth, ball(1, 48), own(gloss("#5a1f12", { roughness: 0.5, clearcoat: 0.2 })), [0, 0, 0], [0, 0, 0], [0.11, 0.12, 0.05]);
  const cheeks = [-1, 1].map((side) => put(whole, new THREE.PlaneGeometry(1, 1), own(flat("#ff5a2b", { map: spot(1.6), transparent: true, depthWrite: false, opacity: 0.5 })), [side, 0, 0]));
  const paw = (x, y, z) => soft(dEgg(x, y, z, [0, 0.06, 0], [0.25, 0.17, 0.3]), dEgg(x, y, z, [0, -0.1, 0.24], [0.235, 0.24, 0.13]), 0.12);
  const pawShape = skin(paw, [-0.4, -0.5, -0.5], [0.4, 0.4, 0.6], 0.018), pawSkin = gloss("#ffa757", { roughness: 0.34, clearcoatRoughness: 0.08 });
  const hands = [-1, 1].map((side) => ({ side, hand: put(all, pawShape, pawSkin, [0, 0, 0], [0, 0, 0], 0.88), shade: put(all, new THREE.PlaneGeometry(1, 1), flat("#000000", { map: spot(1.5), transparent: true, depthWrite: false, opacity: 0.4 })) }));

  // What it wears.
  const hat = group(whole, [0.12, 2.68, 0.05], [0, 0, -0.16], 0.86);
  const stripes = print(512, 512, (pen, w, h) => {
    pen.fillStyle = "#ff4f7b"; pen.fillRect(0, 0, w, h); pen.fillStyle = "#fff3df";
    for (let n = -8; n < 16; n++) { pen.beginPath(); pen.moveTo(n * 64, 0); pen.lineTo(n * 64 + 32, 0); pen.lineTo(n * 64 + 32 + 190, h); pen.lineTo(n * 64 + 190, h); pen.fill(); }
  });
  stripes.wrapS = THREE.RepeatWrapping; stripes.repeat.set(2, 1);
  put(hat, new THREE.CylinderGeometry(0.02, 0.44, 0.86, 96, 1, true), matte("#ffffff", { map: stripes, side: THREE.DoubleSide, roughness: 0.6 }), [0, 0.4, 0]);
  for (let n = 0; n < 26; n++) { const a = (n / 26) * Math.PI * 2; put(hat, ball(0.075, 20), matte("#ffd84d"), [Math.cos(a) * 0.43, -0.02 + (n % 2) * 0.03, Math.sin(a) * 0.43]); }
  for (let n = 0; n < 40; n++) { const y = 1 - (2 * (n + 0.5)) / 40, a = n * 2.4, r = Math.sqrt(1 - y * y); put(hat, ball(0.07, 16), matte("#ffd84d"), [Math.cos(a) * r * 0.1, 0.86 + y * 0.1, Math.sin(a) * r * 0.1]); }

  const phones = group(whole);
  put(phones, tube(Array.from({ length: 13 }, (_, n) => { const a = Math.PI * (n / 12); return [Math.cos(a) * 1.36, 1.55 + Math.sin(a) * 1.34, 0.1]; }), 0.085), gloss("#fff4e2", { roughness: 0.3 }));
  for (const side of [-1, 1]) {
    put(phones, box(0.3, 0.86, 0.78, 0.15, 10), gloss("#fff4e2", { roughness: 0.3 }), [side * 1.4, 1.52, 0.12]);
    put(phones, box(0.2, 0.74, 0.66, 0.1, 8), matte("#3a1a14"), [side * 1.25, 1.52, 0.12]);
  }

  const pose = (p = {}) => {
    const { at = [0, 0, 0], size = 1, turn = [0, 0, 0], up = 0, squash = 0, look = [0, 0], shut = 0, wide = 1, mood = "open", mouth: o = 0, blush = 0, paws = [{}, {}], wears = "", cut = true, flip = false, shade = 0.4 } = p;
    all.position.set(...at); all.scale.setScalar(size); all.rotation.set(0, 0, flip ? Math.PI : 0);
    lean.position.set(p.slide ?? 0, up, 0); lean.rotation.set(turn[0] - 0.06, turn[1], turn[2], "YXZ");
    // It gets wider by as much as it gets lower, from where it is held.
    lean.scale.set(1 / Math.sqrt(1 + squash), 1 + squash, 1 / Math.sqrt(1 + squash));
    all.updateMatrixWorld(true);
    if (cut) { const n = v(0, flip ? -1 : 1, 0); cutBelow.setFromNormalAndCoplanarPoint(n, v(...at)); } else cutBelow.set(v(0, 1, 0), 1000);
    for (const { side, eye, open, glint, happy, asleep } of eyes) {
      const x = side * 0.36 + look[0] * 0.24, y = 1.98 + look[1] * 0.2, { at: here, out } = meets(far, v(x, y, 4), v(x * 0.96, y - 0.04, 0));
      eye.position.copy(here); eye.quaternion.setFromUnitVectors(v(0, 0, 1), out);
      const seen = mood === "open";
      open.visible = seen; glint.visible = seen && shut < 0.6; happy.visible = mood === "happy"; asleep.visible = mood === "asleep";
      open.scale.set(0.175 * mix(1, 1.12, shut) * wide, 0.265 * Math.max(0.07, 1 - shut) * wide, 0.08);
      glint.position.set(0.045 + look[0] * 0.03, 0.115 * wide + look[1] * 0.02, 0.085);
    }
    { const x = look[0] * 0.24, y = 1.6 + look[1] * 0.12, { at: here, out } = meets(far, v(x, y, 4), v(x, y, 0)); mouth.position.copy(here); mouth.quaternion.setFromUnitVectors(v(0, 0, 1), out); mouth.visible = o > 0.01; mouth.scale.setScalar(Math.max(0.01, o)); }
    cheeks.forEach((c, n) => { const s = n ? 1 : -1, x = s * 0.72 + look[0] * 0.2, { at: here, out } = meets(far, v(x, 1.66, 4), v(x * 0.9, 1.66, 0)); c.position.copy(here).addScaledVector(out, 0.012); c.quaternion.setFromUnitVectors(v(0, 0, 1), out); c.scale.set(0.5, 0.36, 1); c.visible = blush > 0.01; c.material.opacity = blush * 0.6; });
    hands.forEach(({ side, hand, shade: s }, n) => {
      const { x = 0, y = 0, z = 0, roll = 0, hide = false } = paws[n] ?? {};
      hand.visible = !hide; s.visible = !hide && shade > 0;
      hand.position.set(side * 0.94 + x, y, 0.62 + z); hand.rotation.set(0, side * 0.12, side * -0.04 + roll);
      s.position.set(side * 0.94 + x + 0.04, y - 0.2, 0.55 + z); s.scale.set(0.85, 0.75, 1); s.material.opacity = shade * clamp(1 - Math.abs(y) * 2);
    });
    hat.visible = wears === "hat"; phones.visible = wears === "phones";
  };
  return { all, pose, body: lean };
}

/** What the old Dock is made of: seven tiles nobody has looked at for years, on a shelf of glass. */
export function makeDock() {
  const all = new THREE.Group();
  const glass = new THREE.MeshPhysicalMaterial({ color: "#c9d4dd", roughness: 0.14, transparent: true, opacity: 0.42, clearcoat: 1, clearcoatRoughness: 0.05, depthWrite: false });
  const shelf = put(all, box(5, 0.075, 0.92, 0.035, 6), glass, [0, 0.04, 0]);
  put(shelf, box(5.02, 0.02, 0.02, 0.008), new THREE.MeshPhysicalMaterial({ color: "#ffffff", roughness: 0.2, transparent: true, opacity: 0.8 }), [0, 0.035, 0.45]);
  const colours = ["#5f9fdc", "#e9e4da", "#8fc06a", "#ff9d4a", "#e06d62", "#a08bd0", "#aab4bd"];
  const drawn = (n, pen, w) => {
    const c = w / 2; pen.fillStyle = pen.strokeStyle = n === 1 ? "#c65a4a" : "#ffffff"; pen.lineWidth = w * 0.075; pen.lineCap = pen.lineJoin = "round";
    const go = [
      () => { pen.beginPath(); pen.arc(c, c, w * 0.25, 0, 7); pen.stroke(); pen.beginPath(); pen.moveTo(c + w * 0.12, c - w * 0.12); pen.lineTo(c - w * 0.03, c + w * 0.03); pen.lineTo(c - w * 0.12, c + w * 0.12); pen.stroke(); },
      () => { pen.font = `800 ${w * 0.5}px Figtree`; pen.textAlign = "center"; pen.textBaseline = "middle"; pen.fillText("24", c, c + w * 0.03); },
      () => { pen.beginPath(); pen.roundRect(w * 0.25, w * 0.29, w * 0.5, w * 0.34, w * 0.13); pen.fill(); pen.beginPath(); pen.moveTo(w * 0.34, w * 0.55); pen.lineTo(w * 0.32, w * 0.75); pen.lineTo(w * 0.52, w * 0.6); pen.fill(); },
      () => { pen.beginPath(); pen.arc(w * 0.38, w * 0.67, w * 0.09, 0, 7); pen.arc(w * 0.65, w * 0.6, w * 0.09, 0, 7); pen.fill(); pen.beginPath(); pen.moveTo(w * 0.445, w * 0.67); pen.lineTo(w * 0.445, w * 0.33); pen.lineTo(w * 0.715, w * 0.26); pen.lineTo(w * 0.715, w * 0.6); pen.stroke(); },
      () => { pen.beginPath(); pen.roundRect(w * 0.22, w * 0.31, w * 0.56, w * 0.38, w * 0.06); pen.stroke(); pen.beginPath(); pen.moveTo(w * 0.24, w * 0.35); pen.lineTo(c, w * 0.54); pen.lineTo(w * 0.76, w * 0.35); pen.stroke(); },
      () => { pen.beginPath(); for (let k = 0; k < 10; k++) { const a = (k / 10) * Math.PI * 2 - Math.PI / 2, r = w * (k % 2 ? 0.13 : 0.29); pen.lineTo(c + Math.cos(a) * r, c + Math.sin(a) * r); } pen.closePath(); pen.fill(); },
      () => { pen.beginPath(); pen.roundRect(w * 0.32, w * 0.36, w * 0.36, w * 0.38, w * 0.05); pen.stroke(); pen.beginPath(); pen.moveTo(w * 0.25, w * 0.32); pen.lineTo(w * 0.75, w * 0.32); pen.stroke(); },
    ];
    go[n]();
  };
  const tiles = colours.map((color, n) => {
    const tile = group(all, [(n - 3) * 0.67, 0.37, 0]);
    put(tile, box(0.56, 0.56, 0.17, 0.08, 8), gloss(color, { roughness: 0.45, clearcoatRoughness: 0.25 }));
    const face = print(256, 256, (pen, w) => drawn(n, pen, w));
    put(tile, new THREE.PlaneGeometry(0.5, 0.5), matte("#ffffff", { map: face, transparent: true, roughness: 0.6 }), [0, 0, 0.0865]);
    return tile;
  });
  return { all, shelf, tiles };
}

export { THREE };
