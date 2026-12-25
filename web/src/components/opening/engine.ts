import { type Curve, curve, type Island, place } from "./curve";
import { prepare } from "@/lib/shaders";

import { sheet } from "./things";
import { fragment, vertex } from "./tunnel-shader";

const COUNT = sheet.across * sheet.down;
/** How long a poster stays in the island. */
const REST = 1000;

type Options = {
  stage: HTMLElement;
  canvas: HTMLCanvasElement;
  /** The island, and the window in it. */
  island: HTMLElement;
  pane: HTMLElement;
  still: boolean;
  /** How much of it is gathered into the island by the page: 0 none, 1 all. */
  folded: () => number;
  /** Which poster is in the island, with what lies between two of them. */
  turned: (at: number) => void;
};

/**
 * Turns the wall and draws it. One spring moves everything: a step to the next poster, a throw, and the way back to rest.
 * It draws only while something moves.
 */
export function engine({ stage, canvas, island, pane, still, folded, turned }: Options) {
  const gl = canvas.getContext("webgl2", { alpha: true, antialias: false, depth: false });
  /** Laid out by CSS, and only measured here, so that both always agree. The page may be moving it, so no rectangles. */
  const stand = (): Island => {
    const middle = pane.offsetTop + pane.offsetHeight / 2;
    return {
      half: island.offsetWidth / 2,
      top: -middle,
      bottom: island.offsetHeight - middle,
      window: { width: pane.offsetWidth, height: pane.offsetHeight },
    };
  };
  let shape: Curve = curve(stage.clientWidth, window.innerHeight, stand());
  let paint: (() => void) | null = null;
  // It sets off from the poster that is there before the others are.
  let [turn, goal, speed, way] = [0, still ? 0 : -6, 0, -1];
  /** 1 while the posters are still inside the island they come out of. */
  let shut = still ? 0 : 1;
  let [thrown, over, awake, gone] = [false, false, true, false];
  let held: { id: number; from: number; turn: number } | null = null;
  let trail: [number, number][] = [];
  let frame = 0;
  let before = 0;
  let next: ReturnType<typeof setTimeout> | undefined;

  const wake = () => {
    if (frame || gone || !awake) return;
    before = 0;
    frame = requestAnimationFrame(step);
  };
  /** Rested enough: on to the next. Not while somebody is looking at this one. */
  const later = () => {
    clearTimeout(next);
    if (still || !paint) return;
    next = setTimeout(() => {
      if (over || held || !awake || document.hidden) return later();
      thrown = false;
      goal += way;
      wake();
    }, REST);
  };

  function step(time: number) {
    frame = 0;
    const passed = before ? Math.min(0.034, (time - before) / 1000) : 0.016;
    before = time;
    if (paint) shut = shut < 0.002 ? 0 : shut * Math.exp(-passed * 5.5);
    if (!held && paint) {
      // Only what was thrown swings a little past its place.
      const [pull, drag] = thrown ? [30, 8.4] : [34, 11.6];
      for (let n = 0; n < 2; n++) {
        speed += ((goal - turn) * pull - speed * drag) * (passed / 2);
        turn += speed * (passed / 2);
      }
      if (Math.abs(speed) < 0.012 && Math.abs(goal - turn) < 0.0016) [turn, speed] = [goal, 0];
    }
    paint?.();
    turned(((-turn % COUNT) + COUNT) % COUNT);
    if (held || speed || (paint && shut)) frame = requestAnimationFrame(step);
    else if (paint) later();
  }

  const measure = () => {
    shape = curve(stage.clientWidth, window.innerHeight, stand());
    const ratio = Math.min(2, window.devicePixelRatio || 1);
    canvas.style.height = `${shape.height}px`;
    canvas.width = Math.round(shape.width * ratio);
    canvas.height = Math.round(shape.height * ratio);
    wake();
  };

  /** Hung one at a time, with a breath between them, so that nothing on the page has to wait. */
  const hang = async () => {
    if (!gl) return;
    const [made, picture] = await Promise.all([
      prepare(gl, vertex, fragment),
      fetch("/wall.webp").then((found) => found.blob()),
    ]);
    if (!made || gone) return;
    const all = await createImageBitmap(picture);
    const { across, width, height } = sheet;
    gl.useProgram(made);
    gl.bindVertexArray(gl.createVertexArray());
    gl.bindTexture(gl.TEXTURE_2D_ARRAY, gl.createTexture());
    gl.texStorage3D(gl.TEXTURE_2D_ARRAY, 8, gl.RGBA8, width, height, COUNT);
    gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D_ARRAY, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
    for (let n = 0; n < COUNT; n++) {
      const one = await createImageBitmap(
        all,
        (n % across) * width,
        Math.floor(n / across) * height,
        width,
        height,
      );
      if (gone) return;
      gl.texSubImage3D(gl.TEXTURE_2D_ARRAY, 0, 0, 0, n, width, height, 1, gl.RGBA, gl.UNSIGNED_BYTE, one);
      one.close();
    }
    all.close();
    gl.generateMipmap(gl.TEXTURE_2D_ARRAY);
    const at = (name: string) => gl.getUniformLocation(made, name);
    const u = {
      view: at("uView"),
      ratio: at("uRatio"),
      lens: at("uLens"),
      rise: at("uRise"),
      step: at("uStep"),
      start: at("uStart"),
      island: at("uIsland"),
      window: at("uWindow"),
      turn: at("uTurn"),
      speed: at("uSpeed"),
      fold: at("uFold"),
    };
    paint = () => {
      gl.viewport(0, 0, canvas.width, canvas.height);
      gl.uniform2f(u.view, shape.width, shape.height);
      gl.uniform1f(u.ratio, canvas.width / shape.width);
      gl.uniform1f(u.lens, shape.lens);
      gl.uniform1f(u.rise, shape.rise);
      gl.uniform1f(u.step, shape.step);
      gl.uniform1f(u.start, shape.start);
      gl.uniform3f(u.island, shape.island.half, shape.island.top, shape.island.bottom);
      gl.uniform2f(u.window, shape.island.window.width, shape.island.window.height);
      gl.uniform1f(u.turn, turn);
      gl.uniform1f(u.speed, still ? 0 : speed);
      gl.uniform1f(u.fold, Math.max(shut, folded()));
      gl.drawArrays(gl.TRIANGLES, 0, 3);
    };
    island.dataset.hung = "";
    wake();
  };

  const under = (x: number) => {
    const box = stage.getBoundingClientRect();
    return place(shape, x - box.left - box.width / 2);
  };

  measure();
  const watch = new ResizeObserver(measure);
  watch.observe(stage);
  window.addEventListener("resize", measure);
  void hang();

  return {
    wake,
    /** Off the screen it neither moves nor counts. */
    attend(on: boolean) {
      awake = on;
      if (on) wake();
    },
    hover(on: boolean) {
      over = on;
    },
    down(id: number, x: number, time: number) {
      if (held) return;
      held = { id, from: under(x), turn };
      trail = [[time, turn]];
      speed = 0;
      wake();
    },
    move(id: number, x: number, time: number) {
      if (held?.id !== id) return;
      turn = held.turn + under(x) - held.from;
      trail = [...trail.filter(([when]) => time - when < 90), [time, turn]];
      const [first] = trail;
      speed = first && time > first[0] ? (turn - first[1]) / ((time - first[0]) / 1000) : 0;
      wake();
    },
    up(id: number, time: number) {
      if (held?.id !== id) return;
      held = null;
      const fresh = trail.some(([when]) => time - when < 60 && when !== trail[0]?.[0]);
      speed = still || !fresh ? 0 : Math.max(-26, Math.min(26, speed));
      thrown = Math.abs(speed) > 0.6;
      if (thrown) way = Math.sign(speed);
      // Where it would have come to rest by itself, and from there to the nearest poster.
      goal = Math.round(turn + speed * 0.32);
      if (still) turn = goal;
      wake();
    },
    end() {
      gone = true;
      clearTimeout(next);
      cancelAnimationFrame(frame);
      watch.disconnect();
      window.removeEventListener("resize", measure);
    },
  };
}
