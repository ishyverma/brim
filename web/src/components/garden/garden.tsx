"use client";

import { useEffect, useRef } from "react";

import { prepare } from "@/lib/shaders";

import { CALMS, fragment, STONES, vertex } from "./shader";

type Rgb = [number, number, number];

const rgb = (hex: string): Rgb => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255) as Rgb;

/** Rakes the sand, and goes on for as long as the page moves. Returns how to stop. */
function rake(element: HTMLCanvasElement, gl: WebGL2RenderingContext, made: WebGLProgram) {
  gl.useProgram(made);
  gl.bindVertexArray(gl.createVertexArray());
  const at = (name: string) => gl.getUniformLocation(made, name);
  const u = {
    size: at("uSize"),
    ratio: at("uRatio"),
    scroll: at("uScroll"),
    spacing: at("uSpacing"),
    sand: at("uSand"),
    relief: at("uRelief"),
    count: at("uCount"),
    stones: at("uStones"),
    shape: at("uShape"),
    calm: at("uCalm"),
  };
  const stones = new Float32Array(STONES * 4);
  const shape = new Float32Array(STONES * 2);
  const calm = new Float32Array(CALMS * 4);

  let frame = 0;
  let until = 0;
  let size = { width: 1, height: 1, ratio: 1 };
  let found: {
    stones: HTMLElement[];
    calms: HTMLElement[];
    sands: { element: HTMLElement; colour: Rgb }[];
  } = { stones: [], calms: [], sands: [] };
  const pointer = { x: 0, y: 0, size: 0, to: 0 };
  let last = "";
  const still = window.matchMedia("(prefers-reduced-motion: reduce)");

  const search = () => {
    const all = (name: string) => [...document.querySelectorAll<HTMLElement>(`[data-${name}]`)];
    found = {
      stones: all("stone"),
      calms: all("calm"),
      sands: all("sand").map((sand) => ({ element: sand, colour: rgb(sand.dataset.sand ?? "#e6dccb") })),
    };
  };
  const resize = () => {
    const ratio = Math.min(window.innerWidth < 700 ? 2 : 1.5, window.devicePixelRatio || 1);
    size = { width: window.innerWidth, height: window.innerHeight, ratio };
    element.width = Math.round(size.width * ratio);
    element.height = Math.round(size.height * ratio);
    gl.viewport(0, 0, element.width, element.height);
    last = "";
    wake();
  };

  const draw = () => {
    let count = 0;
    const reach = Math.min(92, size.width * 0.13);
    for (const stone of found.stones) {
      if (count >= STONES - 1) break;
      const box = stone.getBoundingClientRect();
      if (box.width < 2 || box.bottom < -160 || box.top > size.height + 160) continue;
      const style = getComputedStyle(stone);
      if (style.visibility === "hidden") continue;
      const radius = Math.min(parseFloat(style.borderTopLeftRadius) || 0, box.width / 2, box.height / 2);
      stones.set([box.x + box.width / 2, box.y + box.height / 2, box.width / 2, box.height / 2], count * 4);
      shape.set([radius, Number(stone.dataset.stone) || reach], count * 2);
      count++;
    }
    if (pointer.size > 0.5) {
      stones.set([pointer.x, pointer.y, pointer.size * 0.1, pointer.size * 0.1], count * 4);
      shape.set([pointer.size * 0.1, pointer.size], count * 2);
      count++;
    }
    calm.fill(0);
    let quiet = 0;
    for (const words of found.calms) {
      if (quiet >= CALMS) break;
      const box = words.getBoundingClientRect();
      if (box.bottom < -80 || box.top > size.height + 80 || box.width === 0) continue;
      calm.set([box.x + box.width / 2, box.y + box.height / 2, box.width / 2, box.height / 2], quiet++ * 4);
    }
    // The colour of the part in the middle of the screen, and a gentle way from one to the next.
    const middle = size.height * 0.55;
    let sand: Rgb = [0.9, 0.86, 0.79];
    for (const { element: part, colour } of found.sands) {
      const top = part.getBoundingClientRect().top;
      const mix = Math.max(0, Math.min(1, (middle - top) / (size.height * 0.5) + 0.5));
      if (mix > 0) sand = sand.map((v, i) => v + ((colour[i] ?? v) - v) * mix) as Rgb;
    }
    const dark = 0.2126 * sand[0] + 0.7152 * sand[1] + 0.0722 * sand[2] < 0.3;

    const key = `${window.scrollY}|${stones.slice(0, count * 4).join()}|${shape.slice(0, count * 2).join()}|${sand.join()}|${calm.join()}`;
    if (key === last) return false;
    last = key;
    gl.uniform2f(u.size, size.width, size.height);
    gl.uniform1f(u.ratio, size.ratio);
    gl.uniform1f(u.scroll, window.scrollY);
    gl.uniform1f(u.spacing, size.width < 700 ? 13 : 15);
    gl.uniform3fv(u.sand, sand);
    gl.uniform1f(u.relief, dark ? 0.34 : 0.105);
    gl.uniform1i(u.count, count);
    gl.uniform4fv(u.stones, stones);
    gl.uniform2fv(u.shape, shape);
    gl.uniform4fv(u.calm, calm);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    return true;
  };

  const step = (now: number) => {
    frame = 0;
    pointer.size += (pointer.to - pointer.size) * 0.12;
    const changed = draw();
    if (changed) until = Math.max(until, now + 160);
    if (now < until || Math.abs(pointer.to - pointer.size) > 0.5) wake();
  };
  function wake() {
    if (!frame) frame = requestAnimationFrame(step);
  }
  /** Something is about to move: keep looking for a while. */
  const stir = () => {
    until = performance.now() + 900;
    wake();
  };

  const move = (event: PointerEvent) => {
    if (event.pointerType !== "mouse" || still.matches) return;
    pointer.x = event.clientX;
    pointer.y = event.clientY;
    pointer.to = (event.target as Element | null)?.closest?.(
      "[data-stone],[data-calm],[data-wall],a,button,input",
    )
      ? 0
      : 74;
    wake();
  };
  const leave = () => {
    pointer.to = 0;
    wake();
  };

  /** A press on bare sand sets down a small stone. The oldest makes way for the seventh. */
  const pebbles: HTMLElement[] = [];
  const place = (event: MouseEvent) => {
    const target = event.target as Element | null;
    if (target?.closest("[data-stone],[data-calm] > *,[data-wall],a,button,input,header,nav,canvas,ul,dl"))
      return;
    const pebble = document.createElement("span");
    const [width, height] = [30 + Math.random() * 34, 22 + Math.random() * 14];
    pebble.dataset.stone = "64";
    pebble.className = "stone pebble";
    pebble.style.cssText = `left:${event.pageX - width / 2}px;top:${event.pageY - height / 2}px;width:${width}px;height:${height}px;border-radius:${height / 2}px`;
    document.body.append(pebble);
    pebbles.push(pebble);
    if (pebbles.length > 6) pebbles.shift()?.remove();
  };

  search();
  resize();
  element.style.opacity = "1";
  const apart = (node: EventTarget | null) =>
    (node instanceof Element ? node : null)?.closest("[data-apart]") != null;
  const watch = new MutationObserver((changes) => {
    if (changes.every((change) => apart(change.target))) return;
    search();
    stir();
  });
  const moves = (event: Event) => {
    if (!apart(event.target)) stir();
  };
  watch.observe(document.body, {
    subtree: true,
    childList: true,
    attributes: true,
    attributeFilter: ["data-stone", "data-open", "data-beat", "aria-expanded"],
  });
  const options = { passive: true } as const;
  window.addEventListener("resize", resize, options);
  window.addEventListener("scroll", wake, options);
  window.addEventListener("pointermove", move, options);
  document.documentElement.addEventListener("pointerleave", leave, options);
  document.addEventListener("click", place);
  for (const name of ["transitionrun", "animationstart", "click", "input"] as const)
    document.addEventListener(name, moves, options);
  return () => {
    cancelAnimationFrame(frame);
    watch.disconnect();
    window.removeEventListener("resize", resize);
    window.removeEventListener("scroll", wake);
    window.removeEventListener("pointermove", move);
    document.documentElement.removeEventListener("pointerleave", leave);
    document.removeEventListener("click", place);
    for (const pebble of pebbles) pebble.remove();
    for (const name of ["transitionrun", "animationstart", "click", "input"] as const)
      document.removeEventListener(name, moves);
  };
}

/**
 * The sand below the whole page. Anything marked `data-stone` is a stone in it, wherever it is and whatever shape it has
 * just now, and the furrows run round it. `data-calm` is ground left smooth, for words. `data-sand` is a colour for the
 * part of the page it is on. What happens inside `data-apart` leaves the sand as it is, and is not looked at.
 */
export default function Garden() {
  const canvas = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    const element = canvas.current;
    const gl = element?.getContext("webgl2", {
      alpha: false,
      antialias: false,
      depth: false,
      powerPreference: "low-power",
    });
    if (!element || !gl) return;
    let gone = false;
    let stop: (() => void) | undefined;
    void prepare(gl, vertex, fragment).then((made) => {
      if (made && !gone) stop = rake(element, gl, made);
    });
    return () => {
      gone = true;
      stop?.();
      gl.getExtension("WEBGL_lose_context")?.loseContext();
    };
  }, []);

  return (
    <canvas
      ref={canvas}
      aria-hidden="true"
      className="pointer-events-none fixed inset-0 -z-10 size-full opacity-0 transition-opacity duration-400"
    />
  );
}
