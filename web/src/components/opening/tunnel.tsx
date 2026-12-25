"use client";

import { type PointerEvent, useEffect, useRef, useState } from "react";

import { Morph } from "@/components/shared/morph";
import { part, type Progress } from "@/lib/progress";
import { useReduced } from "@/lib/use-media";

import type { engine } from "./engine";
import { things } from "./things";

type Engine = ReturnType<typeof engine>;

/**
 * A wall of posters round the reader, tiny ahead and huge beside. The island in the middle is a window in it: the posters go
 * through one after another, in the order they hang, and it says the one thing worth knowing about the one it holds. The wall
 * can be dragged and thrown.
 */
export function Tunnel({ awake, progress }: { awake: boolean; progress: Progress }) {
  const stage = useRef<HTMLDivElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const island = useRef<HTMLDivElement>(null);
  const pane = useRef<HTMLSpanElement>(null);
  const tag = useRef<HTMLSpanElement>(null);
  const run = useRef<Engine>(undefined);
  const reduced = useReduced();
  const [now, setNow] = useState(0);
  const thing = things[now] ?? things[0];

  useEffect(() => {
    let gone = false;
    void import("./engine").then(({ engine: start }) => {
      if (gone || !stage.current || !canvas.current || !island.current || !pane.current) return;
      run.current = start({
        stage: stage.current,
        canvas: canvas.current,
        island: island.current,
        pane: pane.current,
        still: reduced,
        // Every poster goes back into the island before that itself sets off.
        folded: () => part(progress.value, 0.008, 0.062),
        turned: (at) => setNow(Math.round(at) % things.length),
      });
    });
    return () => {
      gone = true;
      run.current?.end();
    };
  }, [progress, reduced]);

  useEffect(() => run.current?.attend(awake), [awake]);
  useEffect(() => progress.watch(() => run.current?.wake()), [progress]);

  /** Says once that it can be turned, beside the pointer. Whoever has done it needs no telling. */
  const tell = (event: PointerEvent, seen: boolean) => {
    const box = stage.current?.getBoundingClientRect();
    if (!tag.current || !box || event.pointerType !== "mouse") return;
    tag.current.style.transform = `translate(${event.clientX - box.left + 16}px, ${event.clientY - box.top + 18}px)`;
    tag.current.style.opacity = seen ? "1" : "0";
  };

  return (
    <div
      ref={stage}
      data-wall=""
      data-apart=""
      data-calm=""
      aria-hidden="true"
      className="relative cursor-grab touch-pan-y select-none active:cursor-grabbing"
      onPointerDown={(event) => {
        if (event.button !== 0) return;
        event.currentTarget.setPointerCapture(event.pointerId);
        run.current?.down(event.pointerId, event.clientX, event.timeStamp);
        tag.current?.remove();
      }}
      onPointerMove={(event) => {
        tell(event, true);
        run.current?.move(event.pointerId, event.clientX, event.timeStamp);
      }}
      onPointerUp={(event) => run.current?.up(event.pointerId, event.timeStamp)}
      onPointerCancel={(event) => run.current?.up(event.pointerId, event.timeStamp)}
      onPointerLeave={(event) => tell(event, false)}
    >
      <div
        ref={island}
        // Somebody reading what it says is not hurried on.
        onPointerEnter={(event) => event.pointerType === "mouse" && run.current?.hover(true)}
        onPointerLeave={() => run.current?.hover(false)}
        className="stone lens absolute left-1/2 -translate-x-1/2 rounded-[24px] p-2 text-white shadow-[0_28px_60px_-20px_rgb(30_15_5/0.85)]"
      >
        {/* The posters are drawn over this. */}
        <span ref={pane} className="pane block rounded-[16px]" />
        <p className="flex items-baseline gap-1.5 px-1.5 pt-2 leading-none font-semibold tracking-tight whitespace-nowrap">
          <Morph by="figures" className="text-[1.75rem] tabular-nums">
            {String(thing.value)}
          </Morph>
          <Morph className="text-base text-lamp">{thing.unit}</Morph>
        </p>
        <p className="px-1.5 pt-0.5 pb-1.5 text-[0.8125rem] leading-tight whitespace-nowrap text-white/75 [@media(max-height:46rem)]:text-xs">
          <Morph by="words">{thing.name}</Morph>
        </p>
      </div>
      <canvas ref={canvas} className="tunnel pointer-events-none relative block w-full" />
      <span
        ref={tag}
        className="pointer-events-none absolute top-0 left-0 rounded-full bg-white px-3 py-1 text-[0.875rem] font-semibold text-ink opacity-0 shadow-[0_6px_16px_-6px_rgb(30_15_5/0.6)] transition-opacity duration-150"
      >
        Drag
      </span>
    </div>
  );
}
