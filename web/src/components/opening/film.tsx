"use client";

import { type ReactNode, useEffect, useRef, useState } from "react";

import { Bar } from "@/components/bar/bar";
import type { CardId } from "@/components/bar/faces";
import { Morph } from "@/components/shared/morph";
import { part, useProgress } from "@/lib/progress";
import { cn } from "@/lib/utils";

import { Tunnel } from "./tunnel";

type Beat = { until: number; card: CardId | null; sand: string; title?: string; words?: string };

const beats: readonly Beat[] = [
  { until: 0.1, card: null, sand: "#e4dac9" },
  {
    until: 0.32,
    card: "day",
    sand: "#dcd6bd",
    title: "Your day is one stone.",
    words: "Click it and it opens where it stands. Weather, calendar, to-dos.",
  },
  {
    until: 0.54,
    card: "focus",
    sand: "#c3c9ae",
    title: "Quiet is another.",
    words: "Fifteen, twenty-five or fifty minutes, and a bell at the end.",
  },
  {
    until: 0.76,
    card: "music",
    sand: "#b4c5c9",
    title: "The song has its own.",
    words: "From any app or browser tab. Drag along it to find your place.",
  },
  {
    until: 1.01,
    card: null,
    sand: "#d9c3ac",
    title: "Then the sand settles.",
    words: "Every card closes back into its stone. Press the bare sand to set down one of your own.",
  },
];

/** Written straight to the element: none of it is worth a render. */
const put = (element: HTMLElement | null, opacity: number, transform = "") => {
  if (!element) return;
  element.style.opacity = String(opacity);
  element.style.transform = transform;
};

/**
 * The opening, told by scrolling. Every poster goes back into the island, the island goes down to where the bar is and parts into
 * it, and then the bar's islands open one after another.
 */
export function Film({ children }: { children: ReactNode }) {
  const section = useRef<HTMLElement>(null);
  const hello = useRef<HTMLDivElement>(null);
  const story = useRef<HTMLDivElement>(null);
  const wall = useRef<HTMLDivElement>(null);
  const corners = useRef<HTMLDivElement>(null);
  const bar = useRef<HTMLDivElement>(null);
  const progress = useProgress(section);
  const [beat, setBeat] = useState(0);
  const [landed, setLanded] = useState(false);
  // The words of the first card are there before it is their turn, so that they come up whole.
  const told = beats[Math.max(1, beat)];

  useEffect(
    () =>
      progress.watch((at) => {
        const gone = part(at, 0.05, 0.095);
        put(hello.current, 1 - gone, `translateY(${-24 * gone}px)`);
        put(corners.current, 1 - gone);
        const come = part(at, 0.098, 0.13);
        put(story.current, come, `translateY(${24 * (1 - come)}px)`);
        const sink = part(at, 0.045, 0.079);
        put(
          wall.current,
          1 - part(at, 0.079, 0.085),
          `translateY(calc((100svh - var(--mid) - var(--low) - 30px) * ${sink})) scale(${1 - 0.72 * sink})`,
        );
        const arrive = part(at, 0.079, 0.09);
        put(bar.current, arrive, `scale(${0.72 + 0.28 * arrive})`);
        setBeat(beats.findIndex((entry) => at < entry.until));
        setLanded(at > 0.076);
      }),
    [progress],
  );

  return (
    <section ref={section} id="top" data-beat={beat} className="relative h-[420svh] motion-reduce:h-svh">
      {beats.map((entry, n) => (
        <span
          key={entry.sand}
          aria-hidden="true"
          data-sand={entry.sand}
          className="absolute h-px w-px"
          style={{ top: `${n === 0 ? -20 : ((beats[n - 1]?.until ?? 0) * 320 + 55) / 4.2}%` }}
        />
      ))}
      <div className="sticky top-0 h-svh overflow-hidden [--low:max(clamp(1.75rem,7svh,6rem),env(safe-area-inset-bottom))] [--mid:66svh] portrait:[--mid:71svh]">
        <div
          data-calm=""
          className="pointer-events-none relative z-10 px-5 pt-[clamp(5rem,13svh,9rem)] text-center [&_a]:pointer-events-auto [&_h1]:pointer-events-auto [&_p]:pointer-events-auto"
        >
          <div ref={hello} className={cn(beat > 0 && "invisible")}>
            {children}
          </div>
          {/* All of it, for whoever reads rather than looks. */}
          <div className="sr-only">
            {beats.map((entry) =>
              entry.title ? (
                <div key={entry.title}>
                  <h2>{entry.title}</h2>
                  <p>{entry.words}</p>
                </div>
              ) : null,
            )}
          </div>
          <div
            ref={story}
            aria-hidden="true"
            className="pointer-events-none absolute inset-x-5 top-[clamp(5rem,13svh,9rem)] opacity-0 motion-reduce:hidden short:hidden"
          >
            <div className="text-[clamp(2.4rem,min(7.4vw,12svh),5.500rem)] display text-balance">
              <Morph by="words" duration={380}>
                {told?.title ?? ""}
              </Morph>
            </div>
            {/* A whole sentence is no word that changes: it makes way for the next. */}
            <div
              key={told?.words}
              data-apart=""
              className="swap mx-auto mt-5 max-w-[38ch] text-lg text-pretty md:text-xl [@media(max-height:37rem)]:hidden"
            >
              {told?.words}
            </div>
          </div>
        </div>
        <div
          ref={wall}
          className={cn(
            "absolute inset-x-0 top-[var(--mid)] -translate-y-1/2 short:hidden",
            beat > 0 && "invisible",
          )}
        >
          <Tunnel awake={beat === 0} progress={progress} />
        </div>
        <div
          ref={corners}
          className="absolute inset-x-8 bottom-[1.8svh] flex justify-between text-[0.875rem] font-medium text-ink/75 max-lg:hidden portrait:hidden short:hidden"
        >
          <p>Drag to look around</p>
          <p>19 islands, and you choose which</p>
        </div>
        <div
          ref={bar}
          className={cn(
            "pointer-events-none absolute inset-x-0 bottom-0 origin-[50%_calc(100%-var(--low)-30px)] pb-[var(--low)] opacity-0 *:pointer-events-auto short:visible short:transform-none! short:opacity-100!",
            !landed && beat === 0 && "invisible",
          )}
        >
          <Bar shown={beats[beat]?.card ?? null} />
        </div>
      </div>
    </section>
  );
}
