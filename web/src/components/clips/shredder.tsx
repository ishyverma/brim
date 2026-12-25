"use client";

import { useRef, useState } from "react";

import { Morph } from "@/components/shared/morph";
import { useReduced } from "@/lib/use-media";
import { cn } from "@/lib/utils";

const clips = [
  { text: "Flat 4, the blue door. Ring twice.", from: "Messages", tilt: "-rotate-2" },
  { text: "#2E5AA8", from: "Colour picker", tilt: "rotate-1" },
  { text: "I miss you too. Home on Friday.", from: "Mail", tilt: "-rotate-1" },
] as const;

const STRIPS = 16;
const HEIGHT = 116;
const FEED = 620;

function Paper({ clip }: { clip: (typeof clips)[number] }) {
  return (
    <div className="flex h-29 w-full flex-col justify-between rounded-lg bg-white p-4 text-left text-ink shadow-[0_1px_0_#e4d6c8,0_12px_24px_-14px_rgb(60_30_10/0.6)]">
      <p className="text-lg leading-snug font-semibold">{clip.text}</p>
      <p className="text-sm text-ink/70">Copied from {clip.from}</p>
    </div>
  );
}

type State = "full" | "running" | "empty";

/** What Brim remembers of what you copied lives in memory only. Quitting is the shredder. */
export function Shredder() {
  const [state, setState] = useState<State>("full");
  const papers = useRef<(HTMLDivElement | null)[]>([]);
  const bins = useRef<(HTMLDivElement | null)[]>([]);
  const reduced = useReduced();

  const shred = async () => {
    setState("running");
    if (!reduced) {
      for (let n = clips.length - 1; n >= 0; n--) {
        const [paper, bin] = [papers.current[n], bins.current[n]];
        if (!paper || !bin) continue;
        const linear = { duration: FEED, easing: "linear", fill: "forwards" } as const;
        // First to the mouth of the machine, square to it, then through at one steady speed on both sides of the blades.
        await paper.animate(
          { transform: ["none", "rotate(0deg) translateY(0px)"] },
          { duration: 120, easing: "cubic-bezier(0.23, 1, 0.32, 1)", fill: "forwards" },
        ).finished;
        const down = paper.animate(
          { transform: ["translateY(0px)", `translateY(${HEIGHT + 24}px)`] },
          linear,
        );
        const strips = [...bin.children] as HTMLElement[];
        strips.forEach((strip, k) => {
          strip.style.visibility = "visible";
          strip.animate({ transform: [`translateY(${-HEIGHT - 24}px)`, "translateY(0px)"] }, linear);
          const side = ((k * 7) % 5) - 2;
          strip.animate(
            {
              transform: [
                "translateY(0px) rotate(0deg)",
                `translate(${side * 9}px, 150px) rotate(${side * 9}deg)`,
              ],
              opacity: [1, 1, 0],
            },
            {
              delay: FEED + ((k * 37) % 120),
              duration: 560,
              easing: "cubic-bezier(0.45, 0.05, 0.75, 0.6)",
              fill: "forwards",
            },
          );
        });
        await down.finished;
      }
      await new Promise((done) => setTimeout(done, 480));
    }
    setState("empty");
  };

  const again = () => {
    for (const element of [
      ...papers.current,
      ...bins.current.flatMap((bin) => (bin ? ([...bin.children] as HTMLElement[]) : [])),
    ]) {
      for (const animation of element?.getAnimations() ?? []) animation.cancel();
      if (element && !papers.current.includes(element as HTMLDivElement)) element.style.visibility = "hidden";
    }
    setState("full");
  };

  return (
    <div className="mx-auto w-full max-w-100">
      <div className="relative h-50 overflow-hidden px-6 pt-6 [clip-path:inset(-40px_-40px_0_-40px)]">
        {clips.map((clip, n) => (
          <div
            key={clip.text}
            ref={(element) => void (papers.current[n] = element)}
            className={cn("absolute inset-x-6 bottom-0", state === "empty" && reduced && "hidden")}
          >
            <div
              className={cn("transition-transform duration-200 ease-out", state === "full" && clip.tilt)}
              style={{
                transform: state === "full" ? undefined : "none",
                translate: state === "full" ? `0 ${(n - 2) * 13}px` : "0 0",
              }}
            >
              <Paper clip={clip} />
            </div>
          </div>
        ))}
        {state === "empty" && (
          <p className="absolute inset-x-6 bottom-10 text-center text-xl font-semibold">
            Nothing left to find.
          </p>
        )}
      </div>
      <div
        data-stone=""
        className="stone relative z-10 flex h-18 items-center justify-between rounded-full p-3 pl-6"
      >
        <span aria-hidden="true" className="absolute inset-x-6 top-0 h-1.5 rounded-b-full bg-bark-deep" />
        <p aria-live="polite" className="font-semibold">
          <Morph by="words">
            {state === "full" ? "3 things copied" : state === "running" ? "Quitting" : "Brim has quit"}
          </Morph>
        </p>
        <button
          type="button"
          disabled={state === "running"}
          onClick={state === "empty" ? again : shred}
          className="h-12 press rounded-full bg-lamp px-6 font-bold text-bark-deep disabled:opacity-60"
        >
          <Morph by="words">{state === "empty" ? "Copy them again" : "Quit Brim"}</Morph>
        </button>
      </div>
      <div aria-hidden="true" className="relative h-56 overflow-hidden">
        {clips.map((clip, n) => (
          <div
            key={clip.text}
            ref={(element) => void (bins.current[n] = element)}
            className="absolute inset-x-6 top-0"
          >
            {Array.from({ length: STRIPS }, (_, k) => (
              <div
                key={k}
                className="invisible absolute inset-x-0 top-0"
                style={{
                  clipPath: `inset(0 ${100 - ((k + 1) * 100) / STRIPS + 0.5}% 0 ${(k * 100) / STRIPS + 0.5}%)`,
                  transformOrigin: `${((k + 0.5) * 100) / STRIPS}% 0`,
                }}
              >
                <Paper clip={clip} />
              </div>
            ))}
          </div>
        ))}
      </div>
    </div>
  );
}
