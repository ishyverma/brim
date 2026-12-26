import * as THREE from "three/webgpu";

import { ball, blend, box, dEgg, gloss, group, matte, meets, print, put, skin, soft, v } from "./shapes.js";

/** Brim itself: a small island that looks over the edge at the bottom of the screen, up at whoever is there. */
function brim(scene) {
  // The last light of the day behind it.
  const dusk = print(1024, 1024, (pen, w, h) => {
    const glow = pen.createRadialGradient(w / 2, h * 0.6, 0, w / 2, h * 0.6, w * 0.56);
    [[0, "#8a5136"], [0.36, "#643a28"], [0.7, "#3d251b"], [1, "#251611"]].forEach((stop) => glow.addColorStop(...stop));
    pen.fillStyle = glow;
    pen.fillRect(0, 0, w, h);
  });
  put(scene, new THREE.PlaneGeometry(7.6, 7.6), matte("#ffffff", { map: dusk }), [0, 2, -1.5]);
  const all = group(scene, [0, 0, 0], [-0.06, 0, 0]);
  // Rounder than a ball is at the top corners, and wider than high: a stone that water has been over for a long time.
  const body = (x, y, z) => {
    const [px, py, pz] = [Math.abs(x) / 1.3, Math.abs(y - 1.42) / 1.36, Math.abs(z) / 0.98];
    return ((px ** 2.5 + py ** 2.5 + pz ** 2.3) ** (1 / 2.42) - 1) * 0.92;
  };
  put(all, skin(body, [-1.5, 0, -1.2], [1.5, 3, 1.2], 0.026), gloss("#ffffff", { map: blend([0.3, "#ff8a35"], [0.62, "#ffb066"], [1, "#ffe0b5"]), roughness: 0.34, clearcoatRoughness: 0.2 }));
  for (const side of [-1, 1]) {
    const { at, out } = meets(body, v(side * 0.36, 1.98, 4), v(side * 0.345, 1.94, 0));
    const eye = put(all, ball(1, 80), gloss("#1c100c", { roughness: 0.16, clearcoatRoughness: 0.02 }), at.toArray(), [0, 0, 0], [0.175, 0.265, 0.08]);
    eye.lookAt(all.localToWorld(at.clone().add(out)));
    // Where the light of the screen is in it.
    put(all, ball(0.05, 40), gloss("#ffffff", { emissive: "#fff3e2", emissiveIntensity: 1.3 }), [at.x + 0.045, at.y + 0.115, at.z + 0.085], [0, 0, 0], [1, 1.15, 0.5]);
  }
  // The edge, and two small hands on it.
  put(scene, box(9, 2.2, 1.5, 0.2, 10), gloss("#2b1a13", { roughness: 0.3 }), [0, 0.13, 1.1]);
  for (const side of [-1, 1]) {
    const hand = (x, y, z) => soft(dEgg(x, y, z, [0, 0.06, 0], [0.25, 0.17, 0.3]), dEgg(x, y, z, [0, -0.1, 0.24], [0.235, 0.24, 0.13]), 0.12);
    put(scene, skin(hand, [-0.4, -0.5, -0.5], [0.4, 0.4, 0.6], 0.016), gloss("#ffa757", { roughness: 0.34, clearcoatRoughness: 0.08 }), [side * 0.94, 1.23, 1.66], [0, side * 0.12, side * -0.04], 0.88);
  }
}

/** A square. Support/icon.swift gives it its corners and its shadow. */
export const icon = {
  name: "Brim",
  size: [1024, 1024],
  back: "#3a261c",
  ink: "#fff",
  bare: true,
  build: brim,
  light: { key: 1.05, fill: 0.95, rim: 1.5 },
  exposure: 0.62,
  eye: { from: [0, 2.35, 13], to: [0, 1.72, 0], angle: 17.2 },
};
