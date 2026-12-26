import * as THREE from "three/webgpu";
import { WebGPUPathTracer } from "three-gpu-pathtracer/webgpu";

import { icon } from "./icon.js";
import { things } from "./things.js";

const [WIDTH, HEIGHT] = [440, 628];

/** Two lamps with big soft screens, one from the upper left and a narrow one from behind on the right, in a pale room. */
function room({ key = 1, fill = 1, rim = 1 }) {
  const [w, h] = [512, 256];
  const data = new Float32Array(w * h * 4);
  const lamps = [
    { to: new THREE.Vector3(-0.72, 0.78, 0.62).normalize(), half: [0.42, 0.34], light: [21 * key, 20 * key, 18.6 * key] },
    { to: new THREE.Vector3(0.95, 0.42, -0.35).normalize(), half: [0.16, 0.5], light: [11 * rim, 11.4 * rim, 12 * rim] },
  ].map((lamp) => {
    const side = new THREE.Vector3(0, 1, 0).cross(lamp.to).normalize();
    return { ...lamp, side, up: lamp.to.clone().cross(side) };
  });
  const way = new THREE.Vector3();
  for (let j = 0, at = 0; j < h; j++) for (let i = 0; i < w; i++, at += 4) {
    const [turn, rise] = [((i + 0.5) / w - 0.5) * 2 * Math.PI, ((j + 0.5) / h - 0.5) * Math.PI];
    way.set(Math.cos(rise) * Math.cos(turn), Math.sin(rise), Math.cos(rise) * Math.sin(turn));
    const base = (0.34 + 0.4 * Math.max(0, way.y)) * fill;
    data.set([base, base, base * 1.02, 1], at);
    for (const { to, half, side, up, light } of lamps) {
      const ahead = way.dot(to);
      if (ahead <= 0) continue;
      const far = Math.max(Math.abs(way.dot(side) / ahead) / half[0], Math.abs(way.dot(up) / ahead) / half[1]);
      const lit = THREE.MathUtils.smoothstep(1.06 - far, 0, 0.12);
      for (let c = 0; c < 3; c++) data[at + c] += light[c] * lit;
    }
  }
  const made = new THREE.DataTexture(data, w, h, THREE.RGBAFormat, THREE.FloatType);
  made.mapping = THREE.EquirectangularReflectionMapping;
  made.minFilter = made.magFilter = THREE.LinearFilter;
  made.needsUpdate = true;
  return made;
}

/** The roll of paper behind it all: a floor that turns into a wall without an edge. */
function paper(color, deep) {
  const line = [new THREE.Vector2(16, 0)];
  for (let n = 0; n <= 24; n++) {
    const a = (n / 24) * (Math.PI / 2);
    line.push(new THREE.Vector2(-deep - Math.sin(a) * 3, 3 - Math.cos(a) * 3));
  }
  line.push(new THREE.Vector2(-deep - 3, 30));
  const [spots, faces] = [[], []];
  line.forEach(({ x, y }, n) => {
    spots.push(-30, y, x, 30, y, x);
    if (n) faces.push(2 * n - 2, 2 * n - 1, 2 * n + 1, 2 * n - 2, 2 * n + 1, 2 * n);
  });
  const made = new THREE.BufferGeometry();
  made.setAttribute("position", new THREE.Float32BufferAttribute(spots, 3));
  made.setIndex(faces);
  made.computeVertexNormals();
  return new THREE.Mesh(made, new THREE.MeshStandardMaterial({ color, roughness: 1, side: THREE.DoubleSide }));
}

let renderer;
/** Photographs one of them, and gives it back as a picture with its name on it. */
window.photograph = async (at, samples, scale = 1) => {
  const thing = at === "icon" ? icon : things[at];
  if (!renderer) {
    renderer = new THREE.WebGPURenderer({ antialias: false });
    renderer.toneMapping = THREE.NeutralToneMapping;
    document.body.append(renderer.domElement);
    await renderer.init();
    await Promise.all(["800 40px Figtree", "600 40px Figtree"].map((face) => document.fonts.load(face)));
  }
  const [w, h] = (thing.size ?? [WIDTH, HEIGHT]).map((side) => Math.round(side * scale));
  renderer.setPixelRatio(1);
  renderer.setSize(w, h);
  renderer.toneMappingExposure = thing.exposure ?? 0.53;

  const scene = new THREE.Scene();
  scene.environment = room(thing.light ?? {});
  scene.background = new THREE.Color(thing.back);
  if (!thing.bare) scene.add(paper(thing.back, thing.deep ?? 1.6));
  const { from = [0, 3.3, 13], to = [0, 1.92, 0], angle = 22 } = thing.eye ?? {};
  const camera = new THREE.PerspectiveCamera(angle, w / h, 0.1, 100);
  camera.position.set(...from);
  camera.lookAt(...to);
  await thing.build(scene);
  scene.updateMatrixWorld(true);
  camera.updateMatrixWorld(true);

  const tracer = new WebGPUPathTracer(renderer);
  tracer.maxBounces = 7;
  tracer.frameBudget = 1_500_000;
  tracer.maxSamples = samples;
  let done = false;
  tracer.addEventListener("complete", () => (done = true));
  tracer.setScene(scene, camera);
  const start = performance.now();
  while (!done) {
    tracer.renderSample();
    await new Promise(requestAnimationFrame);
    if (performance.now() - start > 120_000) throw new Error(`${thing.name} takes too long`);
  }
  tracer.renderSample();
  const sheet = Object.assign(document.createElement("canvas"), { width: w, height: h });
  const pen = sheet.getContext("2d");
  // Paint is a little stronger than light on it.
  pen.filter = "saturate(1.16) contrast(1.05)";
  pen.drawImage(renderer.domElement, 0, 0);
  pen.filter = "none";
  pen.font = `800 ${33 * scale}px Figtree`;
  pen.letterSpacing = `${-0.6 * scale}px`;
  pen.fillStyle = thing.ink;
  if (!thing.size) pen.fillText(thing.name, 32 * scale, 60 * scale);
  tracer.dispose?.();
  scene.environment.dispose();
  return { name: thing.name, took: Math.round(performance.now() - start), png: sheet.toDataURL("image/png") };
};
window.count = things.length;
