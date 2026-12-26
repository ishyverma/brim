"use client";

import { type ReactNode, useEffect, useRef, useState } from "react";

import { type FilmName, films } from "@/components/film/films";
import { between, type Box, ease, frame, type Size } from "@/components/film/frame";
import { Reel } from "@/components/film/reel";
import { Switch } from "@/components/film/switch";
import { part, useProgress, useSpring } from "@/lib/progress";
import { useReduced } from "@/lib/use-media";
import { useNear } from "@/lib/use-near";
import { cn } from "@/lib/utils";

import { Tunnel } from "./tunnel";

type Card = { film: FilmName; name: string; words: string };

/** The four that are left on the table, from the upper left. The first is the one that fills the screen before. */
const cards: readonly Card[] = [
  { film: "day", name: "Your day", words: "Weather, calendar and to-dos" },
  { film: "focus", name: "Focus", words: "15, 25 or 50 minutes" },
  { film: "music", name: "Now playing", words: "From any app or browser tab" },
  { film: "colours", name: "Colours", words: "Pick one, copy it five ways" },
];

/** When what happens, as shares of the way through the section. */
const GROW = [0.004, 0.3] as const;
const DEAL = [0.46, 0.8] as const;

/** Two by two, below the bar at the top. */
function table({ width, height }: Size): Box[] {
  const tall = height > width;
  const [side, top, end, gap] = tall ? [12, 76, 16, 10] : [24, 88, 24, 16];
  const [w, h] = [(width - 2 * side - gap) / 2, (height - top - end - gap) / 2];
  return cards.map((_, n) => ({
    x: side + (n % 2) * (w + gap),
    y: top + Math.floor(n / 2) * (h + gap),
    width: w,
    height: h,
  }));
}

/**
 * The opening, told by scrolling, in two moves. The island in the wall of posters grows until it is a whole Mac with Brim on it, and
 * the posters fly past on both sides. Then one steps back, and it was only the first of four cards.
 */
export function Film({ children }: { children: ReactNode }) {
  const section = useRef<HTMLElement>(null);
  const stage = useRef<HTMLDivElement>(null);
  const hello = useRef<HTMLDivElement>(null);
  const wall = useRef<HTMLDivElement>(null);
  const corners = useRef<HTMLDivElement>(null);
  const tools = useRef<HTMLDivElement>(null);
  const layers = useRef<(HTMLDivElement | null)[]>([]);
  const labels = useRef<(HTMLParagraphElement | null)[]>([]);
  const progress = useSpring(useProgress(section));
  const reduced = useReduced();
  const here = useNear(section, "0px", true);
  /** 0 the wall, 1 the first film, 2 all four. */
  const [act, setAct] = useState(0);
  /** Which of the four is moving. The others wait, so that there is one thing to look at. */
  const [turn, setTurn] = useState(0);
  const over = useRef(-1);
  /** Somebody is here and moves. Until then no film is fetched. */
  const [met, setMet] = useState(false);

  useEffect(() => {
    const meet = () => setMet(true);
    const signs = ["scroll", "pointermove", "touchstart", "keydown"] as const;
    for (const sign of signs) window.addEventListener(sign, meet, { once: true, passive: true });
    return () => {
      for (const sign of signs) window.removeEventListener(sign, meet);
    };
  }, []);

  useEffect(() => {
    const screen = stage.current;
    if (!screen || reduced) return;
    let size: Size = { width: 1, height: 1 };
    let pane: Box = { x: 0, y: 0, width: 1, height: 1 };
    let places = table(size);
    const draw = (now: number) => {
      const full: Box = { x: 0, y: 0, ...size };
      const open = ease(part(now, ...GROW));
      const dealt = ease(part(now, ...DEAL));
      const first = places[0] ?? full;
      const lead = dealt > 0 ? between(full, first, dealt) : between(pane, full, open);
      // One steps back from all four at once: the others keep their place beside the first, and nothing moves by itself.
      const zoom = [lead.width / first.width, lead.height / first.height] as const;
      places.forEach((place, n) => {
        const layer = layers.current[n];
        const seen = n === 0 ? open > 0 : dealt > 0;
        if (!layer) return;
        layer.style.visibility = seen ? "visible" : "hidden";
        if (!seen) return;
        const box =
          n === 0
            ? lead
            : {
                x: lead.x + (place.x - first.x) * zoom[0],
                y: lead.y + (place.y - first.y) * zoom[1],
                width: place.width * zoom[0],
                height: place.height * zoom[1],
              };
        const radius = dealt > 0 ? 24 * Math.min(1, dealt * 3) : 16 * (1 - open) + 72 * open * (1 - open);
        frame(layer, size, box, radius, films[cards[n]?.film ?? "day"].keep);
        // The first comes up in the place of the poster that is in the island.
        if (n === 0) layer.style.opacity = String(part(now, 0.004, 0.036));
        const label = labels.current[n];
        if (label) {
          label.style.transform = `translate3d(${box.x + 12}px, ${box.y + 12}px, 0)`;
          label.style.opacity = String(part(dealt, 0.72, 1));
        }
      });
      if (wall.current) {
        const scale = open >= 1 ? 1 : Math.min(lead.width / pane.width, lead.height / pane.height);
        const x = lead.x + lead.width / 2 - (pane.x + pane.width / 2);
        const y = lead.y + lead.height / 2 - (pane.y + pane.height / 2);
        wall.current.style.transform = open >= 1 ? "none" : `translate3d(${x}px, ${y}px, 0) scale(${scale})`;
        wall.current.style.visibility = open >= 1 ? "hidden" : "visible";
        // The island itself has done its part: what it held goes on without it.
        const island = wall.current.querySelector<HTMLElement>(".lens");
        if (island) island.style.opacity = String(1 - part(now, 0.006, 0.042));
      }
      const gone = part(now, 0.008, 0.09);
      if (hello.current) {
        hello.current.style.opacity = String(1 - gone);
        hello.current.style.transform = `translate3d(0, ${-40 * gone}px, 0)`;
        hello.current.style.visibility = gone >= 1 ? "hidden" : "visible";
      }
      if (corners.current) corners.current.style.opacity = String(1 - gone);
      if (tools.current) {
        tools.current.style.opacity = String(part(open, 0.9, 1));
        tools.current.style.visibility = open > 0.9 ? "visible" : "hidden";
      }
      setAct(dealt > 0.6 ? 2 : now > 0.08 ? 1 : 0);
    };
    const measure = () => {
      const place = wall.current?.querySelector(".pane");
      if (wall.current) wall.current.style.transform = "none";
      const [outer, inner] = [screen.getBoundingClientRect(), place?.getBoundingClientRect()];
      size = { width: outer.width, height: outer.height };
      places = table(size);
      pane = inner?.width
        ? { x: inner.left - outer.left, y: inner.top - outer.top, width: inner.width, height: inner.height }
        : { x: size.width / 2 - 60, y: size.height * 0.7, width: 120, height: 60 };
      draw(progress.value);
    };
    const watch = new ResizeObserver(measure);
    watch.observe(screen);
    if (wall.current) watch.observe(wall.current);
    const stop = progress.watch(draw);
    return () => {
      watch.disconnect();
      stop();
    };
  }, [met, progress, reduced]);

  return (
    <>
      <section
        ref={section}
        id="top"
        data-ground="#e4dac9"
        className="relative h-[390svh] motion-reduce:h-svh"
      >
        <div ref={stage} className="sticky top-0 h-svh overflow-clip [--mid:66svh] portrait:[--mid:71svh]">
          <div className="pointer-events-none relative z-10 px-5 pt-[clamp(5rem,13svh,9rem)] text-center [&_a]:pointer-events-auto [&_h1]:pointer-events-auto [&_p]:pointer-events-auto">
            <div ref={hello}>{children}</div>
          </div>
          <div className="absolute inset-x-0 top-[var(--mid)] -translate-y-1/2 short:hidden">
            <div ref={wall}>
              <Tunnel awake={act === 0} />
            </div>
          </div>
          <div
            ref={corners}
            className="absolute inset-x-8 bottom-[1.8svh] flex justify-between text-[0.875rem] font-medium text-ink/75 max-lg:hidden portrait:hidden short:hidden"
          >
            <p>Drag to look around</p>
            <p>19 islands, and you choose which</p>
          </div>
          {met &&
            !reduced &&
            cards.map((card, n) => (
              <div
                key={card.film}
                ref={(element) => void (layers.current[n] = element)}
                className="invisible absolute inset-0 z-20 origin-top-left"
                onPointerEnter={(event) => {
                  if (event.pointerType !== "mouse") return;
                  over.current = n;
                  if (act === 2) setTurn(n);
                }}
                onPointerLeave={() => (over.current = -1)}
                onClick={() => act === 2 && setTurn(n)}
              >
                <Reel
                  name={card.film}
                  near={n === 0 || act > 0}
                  share={n === 0 ? 1 : 0.5}
                  on={here && (act === 2 ? turn === n : n === 0)}
                  onEnd={
                    act === 2
                      ? () => {
                          // Somebody is looking at this one.
                          if (over.current === n) return true;
                          setTurn((n + 1) % cards.length);
                          return false;
                        }
                      : undefined
                  }
                  className="size-full"
                />
                <span
                  className={cn(
                    "absolute inset-0 bg-bark-deep/35 transition-opacity duration-300 ease-out",
                    (act < 2 || turn === n) && "opacity-0",
                  )}
                />
              </div>
            ))}
          {!reduced &&
            cards.map((card, n) => (
              <p
                key={card.film}
                ref={(element) => void (labels.current[n] = element)}
                aria-hidden="true"
                className="pointer-events-none absolute top-0 left-0 z-20 rounded-full bg-bark px-4 py-2 text-[0.9375rem] leading-none font-semibold text-white opacity-0 portrait:px-3 portrait:text-[0.8125rem]"
              >
                {card.name}
                <span className="ml-2 font-medium text-white/70 portrait:hidden">{card.words}</span>
              </p>
            ))}
          <div
            ref={tools}
            className="invisible absolute right-9 bottom-9 z-30 opacity-0 portrait:right-5 portrait:bottom-6"
          >
            <Switch className="bg-bark/90" />
          </div>
        </div>
      </section>
      {/* All of it, for whoever reads rather than looks, and for whoever wants nothing to move. */}
      <div className="sr-only motion-reduce:not-sr-only">
        <div className="wrap grid gap-20 py-24">
          {cards.map((card) => (
            <Still key={card.film} card={card} shows={reduced} />
          ))}
        </div>
      </div>
    </>
  );
}

function Still({ card, shows }: { card: Card; shows: boolean }) {
  const place = useRef<HTMLDivElement>(null);
  const near = useNear(place, "300px");
  const seen = useNear(place, "-20% 0px", true);
  return (
    <div ref={place} className={cn("grid gap-6", !shows && "contents")}>
      <div>
        <h2 className="text-[clamp(2.25rem,6.2vw,4.75rem)] display">{card.name}</h2>
        <p className="mt-5 max-w-[50ch] text-lg md:text-xl">{card.words}</p>
      </div>
      {shows && (
        <div className="relative">
          <Reel
            name={card.film}
            near={near}
            on={seen}
            className="aspect-video rounded-[clamp(1.25rem,2.4vw,2rem)] portrait:aspect-[6/13]"
          />
          <Switch className="absolute right-2 bottom-2 bg-bark/90" />
        </div>
      )}
    </div>
  );
}
