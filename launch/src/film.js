// The launch film of Brim, from its first moment to its last. 120 beats a minute: a beat is half a second.
import { blinks, bump, clamp, ease, key, mix, ring, there } from "./move.js";
import { makeStage } from "./stage.js";
import { makeLine } from "./type.js";
import { THREE, makeBrim, makeDock, makeEdge } from "./world.js";

const CREAM = "#fff3e0", INK = "#2a130a";

/** The real recordings: from when to when they are seen, where in them that begins, and how they come in. */
const CLIPS = [
  { name: "arrive", from: 10, to: 12.5, at: 0.42, way: "burst" },
  { name: "wave", from: 12.5, to: 14.5, at: 0.55, way: "up" },
  { name: "day", from: 14.5, to: 18, at: 0.3, way: "left" },
  { name: "music", from: 18, to: 20.5, at: 0.3, way: "down" },
  { name: "focus", from: 20.5, to: 23.5, at: 0.3, way: "hole" },
  { name: "menus", from: 23.5, to: 28, at: 0.5, way: "down" },
  { name: "search", from: 28, to: 31.5, at: 0.5, way: "up" },
  { name: "windows", from: 31.5, to: 34, at: 0.35, way: "left" },
  ...["ai", "github", "leet", "contest", "world", "screen", "ports", "mac"].map((name, n) => ({ name, from: 34 + n * 0.5, to: 34.5 + n * 0.5, at: 0.8, way: "kick" })),
  { name: "arrive", from: 38, to: 40, at: 2.4, way: "kick" },
  ...["pick1", "pick2", "pick3", "pick4"].map((name, n) => ({ name, from: 40 + n * 0.5, to: n === 3 ? 42.5 : 40.5 + n * 0.5, at: 1.5 + n * 0.1, way: "cut" })),
];
const NAMES = ["AI limits", "GitHub", "LeetCode", "Contests", "World clock", "Screen time", "Localhost", "This Mac"];

const LINES = [
  { text: "The Dock turned 25.", from: -0.3, to: 3.4, y: 150, size: 150, step: 0.12 },
  { text: "Make a wish.", from: 3.6, to: 5.25, y: 150, size: 150 },
  { text: "Granted. Retirement.", from: 6.5, to: 8.1, y: 150, size: 150, step: 0.3 },
  { text: "Meet Brim.", from: 10, to: 12.42, y: 330, size: 300, color: INK, step: 0.14 },
  { text: "Little islands|where your Dock was.", from: 12.6, to: 14.42, y: 250, size: 140, color: INK },
  { text: "Your whole day,|one click away.", from: 14.7, to: 17.9, x: 110, y: 330, size: 124, align: "left" },
  { text: "Your|music.", from: 18.1, to: 20.42, x: 84, y: 480, size: 140, align: "left" },
  { text: "Your|quiet.", from: 20.8, to: 23.42, x: 110, y: 470, size: 170, align: "left" },
  { text: "Even the menu bar.", from: 23.7, to: 27.9, y: 890, size: 170, color: INK },
  { text: "Search that does sums.", from: 28.1, to: 30.3, y: 230, size: 150, color: INK },
  { text: "And sets timers.", from: 30.42, to: 31.42, y: 230, size: 150, color: INK },
  { text: "Every window, in sight.", from: 31.6, to: 33.9, y: 230, size: 150 },
  ...NAMES.map((text, n) => ({ text, from: 34 + n * 0.5, to: 34.5 + n * 0.5 + 0.16, ...(["ai", "screen", "world", "contest"].includes(CLIPS[8 + n].name) ? { text: text.replace(" ", "|"), x: 76, y: n === 3 ? 560 : 480, size: { ai: 165, screen: 165, world: 138, contest: 124 }[CLIPS[8 + n].name], align: "left" } : { y: 200, size: 180 }), color: ["contest", "leet", "ports"].includes(CLIPS[8 + n].name) ? CREAM : INK, way: "stamp", step: 0 })),
  { text: "19 islands.", from: 38, to: 39.92, y: 300, size: 250, color: INK, way: "stamp", step: 0 },
  { text: "Keep the ones you like.", from: 38.5, to: 39.92, y: 480, size: 110, color: INK },
  { text: "It wears|your|wallpaper.", from: 40, to: 42.42, x: 1090, y: 330, size: 150, align: "left" },
];

let stage, brim, dock, edge, lines, sheets, fontFile;
const textures = new Map(), frames = new Map();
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
  sheets = [0, 1].map((n) => {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), new THREE.ShaderMaterial({
      transparent: true, depthTest: false, depthWrite: false, side: THREE.DoubleSide,
      uniforms: { map: { value: null }, off: { value: new THREE.Vector2() }, mid: { value: new THREE.Vector2(960, 540) }, zoom: { value: 1 }, hole: { value: new THREE.Vector4(960, 540, 4000, 4000) }, round: { value: 0 }, light: { value: 1 } },
      vertexShader: "varying vec2 px; void main() { px = ( modelMatrix * vec4( position, 1.0 ) ).xy; gl_Position = projectionMatrix * viewMatrix * vec4( px, 0.0, 1.0 ); }",
      fragmentShader: `uniform sampler2D map; uniform vec2 off, mid; uniform float zoom, round, light; uniform vec4 hole; varying vec2 px;
        void main() { vec2 at = ( ( px - off - mid ) / zoom + mid ) / vec2( 1920.0, 1080.0 ); vec2 q = abs( px - hole.xy ) - hole.zw + round; float d = length( max( q, 0.0 ) ) + min( max( q.x, q.y ), 0.0 ) - round;
        vec2 e = abs( ( px - off - vec2( 960.0, 540.0 ) ) ) - vec2( 960.0, 540.0 ) * max( zoom, 1.0 ); float seen = clamp( 0.5 - d, 0.0, 1.0 ) * step( max( e.x, e.y ), 0.5 );
        gl_FragColor = vec4( texture2D( map, clamp( at, 0.0, 1.0 ) ).rgb * light, seen ); }`,
    }));
    m.position.set(960, 540, n * 0.01); m.scale.set(1920, 1080, 1); m.frustumCulled = false; stage.under.add(m); return m;
  });
  // Everything is drawn once, so that nothing has to be made ready in the middle.
  await frame(2, 2); await frame(6, 1);
}

/** Which recordings are on the screen, and at which of their frames. */
const seen = (t) => CLIPS.map((c, n) => ({ ...c, n })).filter((c) => t >= c.from && t < c.to + (nextWay(c.n) ? 0.4 : 0));
const nextWay = (n) => { const next = CLIPS[n + 1]; return next && ["up", "left", "down", "hole"].includes(next.way) && next.from === CLIPS[n].to; };
async function load(t) {
  await Promise.all(seen(t).map(async ({ name, from, at }) => {
    const f = Math.max(0, Math.round((t - from + at) * 60)), id = `${name}/${f}`;
    if (frames.get(name) === f) return;
    const r = await fetch(`/clip/${id}`), made = await createImageBitmap(await r.blob());
    let map = textures.get(name);
    if (!map) { map = new THREE.Texture(); map.colorSpace = THREE.SRGBColorSpace; map.minFilter = map.magFilter = THREE.LinearFilter; map.generateMipmaps = false; textures.set(name, map); }
    map.image?.close?.(); map.image = made; map.needsUpdate = true; frames.set(name, f);
  }));
}
function screens(t) {
  const now = seen(t); let moving = false;
  sheets.forEach((s) => (s.visible = false));
  now.slice(-2).forEach((c, n) => {
    const s = sheets[n], u = s.material.uniforms, k = clamp((t - c.from) / 0.42), e = ease.out(k), next = CLIPS[c.n + 1], leaving = clamp((t - c.to) / 0.42), g = ease.out(leaving);
    s.visible = true; u.map.value = textures.get(c.name); u.off.value.set(0, 0); u.hole.value.set(960, 540, 4000, 4000); u.round.value = 0; u.light.value = 1;
    // It never stands quite still.
    let zoom = 1 + 0.018 * (t - c.from) / (c.to - c.from);
    u.mid.value.set(960, c.name === "menus" ? 0 : 1080);
    if (c.way === "up") u.off.value.y = 1080 * (1 - e);
    if (c.way === "down") u.off.value.y = -1080 * (1 - e);
    if (c.way === "left") u.off.value.x = 1920 * (1 - e);
    if (c.way === "hole") { const r = mix(0, 1250, ease.io(k)); u.hole.value.set(960, 700, r, r); u.round.value = r; }
    if (c.way === "burst") zoom *= 1 + 0.35 * (1 - ease.out(clamp((t - c.from) / 0.7)));
    if (c.way === "kick") zoom *= 1 + 0.07 * (1 - ease.out(clamp((t - c.from) / 0.32)));
    if (leaving > 0 && next) { if (next.way === "up") u.off.value.y = -540 * g; if (next.way === "down") u.off.value.y = 540 * g; if (next.way === "left") u.off.value.x = -960 * g; if (next.way !== "hole") u.light.value = 1 - 0.55 * g; }
    u.zoom.value = zoom;
    if (k < 1 || leaving > 0) moving = true;
  });
  return moving;
}

const hold = (z = 0) => [{ z }, { z }];
/** Where a point of the screen is in the world, for an eye that looks straight ahead from 13 away. */
const HIGH = 2 * 13 * Math.tan((13 * Math.PI) / 180);
const spotAt = (x, y) => [((x - 960) / 1080) * HIGH, ((540 - y) / 1080) * HIGH, 0];
const straight = () => { stage.eye.position.set(0, 0, 13); stage.eye.rotation.set(0, 0, 0); };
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

/** Brim, on the real thing. */
function guest(t) {
  straight(); lit(1);
  edge.all.visible = false; dock.all.visible = false;
  const nod = (long = 0.5) => Math.abs(Math.sin((t * Math.PI) / long));
  if (t < 12.5) {
    const up = key(t, [10.9, -2], [11.35, 0, "spring"], [12.2, 0], [12.4, -2, "in"]);
    if (t < 10.9) return false;
    brim.pose({ at: spotAt(PLACE.bar[0], PLACE.bar[1]), size: 0.92, up, look: [0, key(t, [11.3, 0.4], [11.6, 0])], shut: blinks(t, 11.55, 11.8), mood: t > 11.9 ? "happy" : "open", paws: hold().map((h) => ({ y: key(t, [10.9, -0.9], [11.1, 0, "back"], [12.24, 0], [12.4, -0.9, "in"]), hide: t > 12.38 })), shade: 0.3 });
  } else if (t >= 18.5 && t < 20.5) {
    const up = key(t, [18.75, -2], [19.1, 0, "spring"], [20.2, 0], [20.4, -2.2, "in"]);
    if (t < 18.75 || t > 20.4) return false;
    brim.pose({ at: spotAt(...PLACE.music), size: 0.86, up: up + nod() * 0.05, turn: [0, 0, Math.sin(t * Math.PI * 2) * 0.13], squash: (nod() - 0.5) * 0.07, look: [0, 0], mood: "happy", wears: "phones", blush: 0.5, paws: hold().map((_, n) => ({ y: Math.min(0, key(t, [18.75, -0.9], [18.95, 0, "back"], [20.22, 0], [20.4, -0.9, "in"])) + (t > 19.1 && t < 20.2 ? Math.max(0, Math.sin(t * Math.PI * 2 + n * Math.PI)) * 0.13 : 0) })) });
  } else if (t >= 21.4 && t < 23.5) {
    const up = key(t, [21.5, -2], [22, 0, "out"]); if (t < 21.5) return false;
    brim.pose({ at: spotAt(...PLACE.focus), size: 0.66, up: up - 0.12, turn: [0.1, 0, 0.1 + Math.sin(t * 1.6) * 0.03], squash: Math.sin(t * 2.4) * 0.035, look: [0, -0.3], shut: key(t, [22, 0], [22.45, 0.45], [22.5, 0.2], [22.8, 0.75]), mood: t > 22.8 ? "asleep" : "open", blush: 0.4, paws: hold().map(() => ({ y: key(t, [21.5, -0.9], [21.8, 0, "out"]) })) });
  } else if (t >= 24 && t < 28) {
    const up = key(t, [24.6, -2.2], [25, 0, "spring"], [27.6, 0], [27.85, -2.2, "in"]); if (t < 24.6 || t > 27.85) return false;
    brim.pose({ at: spotAt(...PLACE.menus), size: 0.74, flip: true, up, turn: [0, 0, Math.sin((t - 24.6) * 3) * 0.07], look: [key(t, [25, 0], [25.2, 0.9], [26.4, 0.9], [26.6, -1], [27.3, -1], [27.4, 0]), key(t, [25, 0], [25.2, -0.3], [27.3, -0.3], [27.4, 0])], shut: blinks(t, 25.15, 26.5, 27.42), shade: 0.3, paws: hold().map(() => ({ y: key(t, [24.6, -0.9], [24.8, 0, "back"], [27.65, 0], [27.85, -0.9, "in"]) })) });
  } else return false;
  return true;
}
const PLACE = { bar: [960, 977], music: [960, 547], focus: [960, 363], menus: [960, 70] };

function set(t) {
  const act = t < 10 ? "birthday" : "guest";
  let world = true, moving = false;
  brim.all.visible = true; edge.all.visible = act !== "guest";
  if (act === "birthday") birthday(t); else world = guest(t);
  if (act === "guest") moving = screens(t); else sheets.forEach((s) => (s.visible = false));
  for (const l of lines) moving = l(t) || moving;
  return { world, moving };
}

export async function frame(t, many) {
  await load(t);
  const { world, moving } = set(t);
  const n = many ?? (QUICK ? (world ? 4 : moving ? 3 : 1) : world ? 32 : moving ? 14 : 1);
  stage.shoot(t, n, 0.5 / 60, set);
  return stage.canvas;
}
Object.assign(window, { open_: open, frame_: frame });
