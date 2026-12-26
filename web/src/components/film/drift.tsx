"use client";

import { useEffect, useRef } from "react";

import { useProgress, useSpring } from "@/lib/progress";
import { useReduced } from "@/lib/use-media";
import { useNear } from "@/lib/use-near";

import type { FilmName } from "./films";
import { Reel } from "./reel";
import { Switch } from "./switch";

/** A film that lies nearer than the words beside it: it goes by a little faster than they do. */
export function Drift({ film }: { film: FilmName }) {
  const place = useRef<HTMLDivElement>(null);
  const card = useRef<HTMLDivElement>(null);
  const near = useNear(place, "900px");
  const on = useNear(place, "-35% 0px", true);
  const reduced = useReduced();
  const passed = useSpring(useProgress(place, 1, true));
  useEffect(() => {
    if (reduced) return;
    return passed.watch((at) => {
      if (card.current) card.current.style.transform = `translate3d(0, ${(0.5 - at) * 150}px, 0)`;
    });
  }, [passed, reduced]);
  return (
    <div ref={place} className="relative">
      <div ref={card} className="lifted relative rounded-[clamp(1.25rem,2.4vw,2rem)]">
        <Reel
          name={film}
          near={near}
          on={on}
          className="aspect-video rounded-[inherit] portrait:aspect-square"
        />
        <Switch className="absolute right-2 bottom-2 bg-bark/90" />
      </div>
    </div>
  );
}
