// The camera: draws what is there many times for every frame, each time a moment later and with the lamps a little elsewhere, and
// lays the pictures over each other. That is where the soft shadows and the blur of what moves fast come from.
import { ShaderChunk, WebGLRenderer } from "three";
import { THREE } from "./world.js";

ShaderChunk.common += `
#ifdef STANDARD
vec3 brimTone( vec3 c ) {
  c *= 0.86;
  float x = min( c.r, min( c.g, c.b ) ), off = 0.75 * x * smoothstep( 0.0, 0.2, x ) * ( 1.0 - smoothstep( 0.08, 0.5, x ) );
  c -= off;
  float peak = max( c.r, max( c.g, c.b ) );
  if ( peak < 0.76 ) return c;
  float d = 0.24, p = 1.0 - d * d / ( peak + d - 0.76 );
  c *= p / peak;
  return mix( c, vec3( p ), 1.0 - 1.0 / ( 0.15 * ( peak - p ) + 1.0 ) );
}
#endif`;
ShaderChunk.tonemapping_fragment = `
#ifdef STANDARD
  gl_FragColor.rgb = brimTone( gl_FragColor.rgb );
  { float grey = dot( gl_FragColor.rgb, vec3( 0.2126, 0.7152, 0.0722 ) ); gl_FragColor.rgb = max( vec3( 0.0 ), mix( vec3( grey ), gl_FragColor.rgb, 1.14 ) ); }
#endif`;

function room() {
  const [w, h] = [512, 256], data = new Float32Array(w * h * 4), way = new THREE.Vector3();
  const lamps = [[[-0.72, 0.78, 0.62], [0.42, 0.34], [21, 20, 18.6]], [[0.95, 0.42, -0.35], [0.16, 0.5], [15, 15.6, 16.5]]].map(([to, half, light]) => {
    const dir = new THREE.Vector3(...to).normalize(), side = new THREE.Vector3(0, 1, 0).cross(dir).normalize();
    return { to: dir, half, light, side, up: dir.clone().cross(side) };
  });
  for (let j = 0, at = 0; j < h; j++) for (let i = 0; i < w; i++, at += 4) {
    const [turn, rise] = [((i + 0.5) / w - 0.5) * 2 * Math.PI, ((j + 0.5) / h - 0.5) * Math.PI];
    way.set(Math.cos(rise) * Math.cos(turn), Math.sin(rise), Math.cos(rise) * Math.sin(turn));
    const base = 0.3 + 0.4 * Math.max(0, way.y);
    data.set([base, base * 0.98, base * 0.96, 1], at);
    for (const { to, half, side, up, light } of lamps) {
      const ahead = way.dot(to);
      if (ahead <= 0) continue;
      const lit = THREE.MathUtils.smoothstep(1.06 - Math.max(Math.abs(way.dot(side) / ahead) / half[0], Math.abs(way.dot(up) / ahead) / half[1]), 0, 0.12);
      for (let c = 0; c < 3; c++) data[at + c] += light[c] * lit;
    }
  }
  const made = new THREE.DataTexture(data, w, h, THREE.RGBAFormat, THREE.FloatType);
  made.mapping = THREE.EquirectangularReflectionMapping; made.minFilter = made.magFilter = THREE.LinearFilter; made.needsUpdate = true;
  return made;
}

export function makeStage(width, height) {
  const canvas = document.createElement("canvas"), renderer = new WebGLRenderer({ canvas, antialias: false, preserveDrawingBuffer: true, powerPreference: "high-performance" });
  renderer.setPixelRatio(1); renderer.setSize(width, height, false);
  renderer.autoClear = false; renderer.localClippingEnabled = true; renderer.shadowMap.enabled = true; renderer.shadowMap.type = THREE.PCFShadowMap;
  renderer.toneMapping = THREE.NoToneMapping;
  document.body.append(canvas);
  const under = new THREE.Scene(), world = new THREE.Scene(), over = new THREE.Scene();
  world.environment = room();
  const flatEye = new THREE.OrthographicCamera(0, 1920, 0, 1080, -10, 10), eye = new THREE.PerspectiveCamera(26, width / height, 0.1, 80);
  const lamp = (color, power, size, wide) => {
    const l = new THREE.DirectionalLight(color, power);
    l.castShadow = true; l.shadow.mapSize.setScalar(size); l.shadow.bias = -0.0006; l.shadow.normalBias = 0.02; l.shadow.radius = 2;
    Object.assign(l.shadow.camera, { left: -wide, right: wide, top: 4.6, bottom: -4.6, near: 0.5, far: 40 });
    world.add(l, l.target); return l;
  };
  const big = height > 1200 ? 2048 : 1024, sun = lamp("#fff0dc", 1.5, big, 7), sky = lamp("#ffe9dc", 1, 1024, 7);
  const like = { type: THREE.HalfFloatType, minFilter: THREE.NearestFilter, magFilter: THREE.NearestFilter };
  const one = new THREE.WebGLRenderTarget(width, height, { ...like, samples: 0 }), sum = new THREE.WebGLRenderTarget(width, height, { ...like, type: THREE.FloatType, depthBuffer: false });
  const plain = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1), sheet = new THREE.Mesh(new THREE.PlaneGeometry(2, 2)), paper = new THREE.Scene().add(sheet);
  const vertexShader = "varying vec2 at; void main() { at = uv; gl_Position = vec4( position.xy, 0.0, 1.0 ); }";
  const lay = new THREE.ShaderMaterial({ vertexShader, fragmentShader: "uniform sampler2D map; uniform float part; varying vec2 at; void main() { gl_FragColor = vec4( min( texture2D( map, at ).rgb, vec3( 8.0 ) ) * part, 1.0 ); }", uniforms: { map: { value: one.texture }, part: { value: 1 } }, blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor, depthTest: false, depthWrite: false });
  // As the screen wants it, with a grain finer than a step so that no colour has rings.
  const develop = new THREE.ShaderMaterial({ vertexShader, fragmentShader: `uniform sampler2D map; uniform float seed; varying vec2 at;
    float grain( vec2 p ) { return fract( sin( dot( p, vec2( 12.9898, 78.233 ) ) + seed ) * 43758.5453 ); }
    void main() { vec3 c = clamp( texture2D( map, at ).rgb, 0.0, 1.0 ); c = mix( c * 12.92, 1.055 * pow( c, vec3( 1.0 / 2.4 ) ) - 0.055, step( 0.0031308, c ) );
    // Every colour has a grain of its own, two points wide, or the steps would come back where a film keeps half the colour.
    vec2 p = floor( gl_FragCoord.xy / 2.0 ), q = gl_FragCoord.xy; vec3 g = vec3( grain( p ) + grain( p + 91.7 ), grain( p + 13.1 ) + grain( p + 57.3 ), grain( p + 37.9 ) + grain( p + 71.1 ) ) - 1.0;
    gl_FragColor = vec4( c + ( g * 1.5 + grain( q ) + grain( q + 91.7 ) - 1.0 ) / 255.0, 1.0 ); }`, uniforms: { map: { value: sum.texture }, seed: { value: 0 } }, depthTest: false, depthWrite: false });
  const light = { sun: 1, sky: 1, room: 1 }, spin = 2.399963;
  /** `set(t)` puts everything where it is at a time. */
  function shoot(t, many, shutter, set) {
    renderer.setRenderTarget(sum); renderer.setClearColor(0, 0); renderer.clear();
    lay.uniforms.part.value = 1 / many;
    for (let n = 0; n < many; n++) {
      const has = set(t + ((n + 0.5) / many - 0.5) * shutter);
      renderer.setRenderTarget(one); renderer.setClearColor(0, 1); renderer.clear();
      renderer.render(under, flatEye);
      if (has.world) {
        renderer.clearDepth();
        const k = n + 0.5, r = Math.sqrt(k / many), a = k * spin;
        // The big lamp is a round one, two and a half wide; the sky is everywhere above.
        sun.position.set(-5.5 + Math.cos(a) * r * 2.6, 8.4 + Math.sin(a) * r * 1.6, 7.5 + Math.sin(a) * r * 1.6); sun.target.position.set(0, 0.8, 0); sun.intensity = 1.5 * light.sun;
        const rise = 0.25 + 0.75 * ((n * 0.618 + 0.3) % 1), turn = n * spin * 1.7 + 0.8, out = Math.sqrt(1 - rise * rise);
        sky.position.set(Math.cos(turn) * out * 14, rise * 14 + 0.8, Math.abs(Math.sin(turn)) * out * 14); sky.target.position.set(0, 0.8, 0); sky.intensity = 1.1 * light.sky;
        world.environmentIntensity = 0.62 * light.room;
        eye.setViewOffset(width, height, ((n * 0.7549 + 0.5) % 1) - 0.5, ((n * 0.5698 + 0.5) % 1) - 0.5, width, height);
        renderer.render(world, eye);
      }
      renderer.clearDepth();
      renderer.render(over, flatEye);
      sheet.material = lay; renderer.setRenderTarget(sum); renderer.render(paper, plain);
    }
    sheet.material = develop; develop.uniforms.seed.value = (t * 60) % 97; renderer.setRenderTarget(null); renderer.render(paper, plain);
  }
  return { canvas, renderer, under, world, over, eye, light, shoot, width, height };
}
