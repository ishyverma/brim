"use client";

import { LazyMotion, type MotionValue, useMotionValueEvent, useScroll, useTransform } from "motion/react";
import * as m from "motion/react-m";
import { type ReactNode, useRef, useState } from "react";

import { Bar } from "@/components/bar/bar";
import type { CardId } from "@/components/bar/faces";

const features = () => import("@/lib/motion-features").then((module) => module.default);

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

function Line({
  progress,
  from,
  to,
  last,
  children,
}: {
  progress: MotionValue<number>;
  from: number;
  to: number;
  last: boolean;
  children: ReactNode;
}) {
  const at = [from, from + 0.05, to - 0.04, to];
  const opacity = useTransform(progress, at, [0, 1, 1, last ? 1 : 0]);
  const transform = useTransform(progress, at, [
    "translateY(24px)",
    "translateY(0px)",
    "translateY(0px)",
    last ? "translateY(0px)" : "translateY(-24px)",
  ]);
  return (
    <m.div className="absolute inset-x-0 top-0" style={{ opacity, transform }}>
      {children}
    </m.div>
  );
}

export function Film({ children }: { children: ReactNode }) {
  const section = useRef<HTMLElement>(null);
  const { scrollYProgress } = useScroll({ target: section, offset: ["start start", "end end"] });
  const [beat, setBeat] = useState(0);
  const first = useTransform(scrollYProgress, [0.05, 0.1], [1, 0]);
  const firstMove = useTransform(scrollYProgress, [0.05, 0.1], ["translateY(0px)", "translateY(-24px)"]);

  useMotionValueEvent(scrollYProgress, "change", (value) =>
    setBeat(beats.findIndex((entry) => value < entry.until)),
  );

  return (
    <LazyMotion features={features} strict>
      <section ref={section} id="top" data-beat={beat} className="relative h-[520svh] motion-reduce:h-svh">
        {beats.map((entry, n) => (
          <span
            key={entry.sand}
            aria-hidden="true"
            data-sand={entry.sand}
            className="absolute h-px w-px"
            style={{ top: `${n === 0 ? -20 : ((beats[n - 1]?.until ?? 0) * 420 + 55) / 5.2}%` }}
          />
        ))}
        <div className="sticky top-0 flex h-svh flex-col overflow-hidden">
          <div data-calm="" className="relative wrap mt-[clamp(5rem,15svh,10rem)] text-center">
            <m.div style={{ opacity: first, transform: firstMove }}>{children}</m.div>
            <div className="pointer-events-none absolute inset-x-0 top-0 motion-reduce:hidden">
              {beats.map((entry, n) =>
                entry.title ? (
                  <Line
                    key={entry.title}
                    progress={scrollYProgress}
                    from={beats[n - 1]?.until ?? 0}
                    to={Math.min(1, entry.until)}
                    last={n === beats.length - 1}
                  >
                    <h2 className="text-[clamp(2.4rem,min(7.4vw,12svh),5.500rem)] display">{entry.title}</h2>
                    <p className="mx-auto mt-5 max-w-[38ch] text-lg md:text-xl short:hidden">{entry.words}</p>
                  </Line>
                ) : null,
              )}
            </div>
          </div>
          <div className="mt-auto pb-[max(clamp(1.75rem,7svh,6rem),env(safe-area-inset-bottom))]">
            <Bar shown={beats[beat]?.card ?? null} />
          </div>
        </div>
      </section>
    </LazyMotion>
  );
}
