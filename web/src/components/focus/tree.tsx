"use client";

import { useScroll } from "motion/react";
import { type ReactNode, useEffect, useRef } from "react";

import { useNear } from "@/lib/use-near";
import { useReduced } from "@/lib/use-media";

import { draw, plant } from "./banyan";

const ROUND = 25 * 60;

export function Tree({ children }: { children: ReactNode }) {
  const section = useRef<HTMLElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const time = useRef<HTMLSpanElement>(null);
  const live = useNear(section, "200px", true);
  const reduced = useReduced();
  const { scrollYProgress } = useScroll({ target: section, offset: ["start 45%", "end end"] });

  useEffect(() => {
    const element = canvas.current;
    const context = element?.getContext("2d");
    if (!live || !element || !context) return;
    const strands = plant();
    let grown = reduced ? 1 : scrollYProgress.get();
    let frame = 0;
    let shown = "";
    let size = { width: 0, height: 0 };

    const fit = () => {
      const ratio = Math.min(2, window.devicePixelRatio || 1);
      size = { width: element.clientWidth, height: element.clientHeight };
      element.width = size.width * ratio;
      element.height = size.height * ratio;
      context.setTransform(ratio, 0, 0, ratio, 0, 0);
      shown = "";
      if (reduced) frame = requestAnimationFrame(step);
    };
    const step = (now: number) => {
      const target = reduced ? 1 : Math.min(1, scrollYProgress.get() * 1.08);
      grown += (target - grown) * 0.14;
      const turn = 0.62 + (reduced ? 0 : now / 26000 + grown * 0.5);
      const key = `${grown.toFixed(4)} ${turn.toFixed(3)}`;
      if (key !== shown && size.width > 0) {
        shown = key;
        draw(context, strands, size.width, size.height, grown, turn);
        const left = Math.round(ROUND * (1 - Math.min(1, grown)));
        if (time.current)
          time.current.textContent = `${String(Math.floor(left / 60)).padStart(2, "0")}:${String(left % 60).padStart(2, "0")}`;
      }
      if (!reduced) frame = requestAnimationFrame(step);
    };
    // Tells the size once at the start too, and that is when the first picture is drawn.
    const observer = new ResizeObserver(fit);
    observer.observe(element);
    if (!reduced) frame = requestAnimationFrame(step);
    return () => {
      cancelAnimationFrame(frame);
      observer.disconnect();
    };
  }, [live, reduced, scrollYProgress]);

  return (
    <section
      ref={section}
      id="focus"
      data-sand="#cfd3bd"
      className="relative h-[300svh] motion-reduce:h-auto"
    >
      <div className="sticky top-0 flex min-h-svh items-center overflow-hidden motion-reduce:relative">
        <div className="wrap grid items-center gap-4 pt-20 pb-10 md:grid-cols-[1fr_1.15fr] md:gap-10">
          <div className="max-md:text-center">
            {children}
            <p className="mt-8 hidden md:block">
              <span className="sr-only">A round of twenty-five minutes, running out as you scroll</span>
              <span ref={time} aria-hidden="true" className="text-8xl display tabular-nums lg:text-9xl">
                25:00
              </span>
            </p>
          </div>
          <canvas
            ref={canvas}
            role="img"
            data-calm=""
            aria-label="A banyan tree growing line by line inside a glass cube"
            className="mx-auto aspect-square w-full max-w-[min(100%,78svh)] max-md:max-h-[52svh]"
          />
        </div>
      </div>
    </section>
  );
}
