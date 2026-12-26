"use client";

import { useCallback, useRef } from "react";

import { useNear } from "@/lib/use-near";

import type { FilmName } from "./films";
import { useEnter } from "./enter";
import { Reel } from "./reel";
import { Switch } from "./switch";

/** A film that comes up lying on its back, as a card is drawn from a table, and stands straight once all of it is there. */
export function Tilt({ film }: { film: FilmName }) {
  const place = useRef<HTMLDivElement>(null);
  const card = useRef<HTMLDivElement>(null);
  const near = useNear(place, "900px");
  const on = useNear(place, "-35% 0px", true);
  useEnter(
    place,
    useCallback((at) => {
      if (!card.current) return;
      const left = 1 - at;
      card.current.style.transform =
        at >= 1 ? "none" : `perspective(1400px) rotateX(${42 * left}deg) scale(${1 - 0.12 * left})`;
    }, []),
  );
  return (
    <div ref={place} className="relative">
      <div ref={card} className="lifted origin-bottom rounded-[clamp(1.25rem,2.4vw,2rem)]">
        <Reel
          name={film}
          near={near}
          on={on}
          className="aspect-video rounded-[clamp(1.25rem,2.4vw,2rem)] portrait:aspect-square"
        />
      </div>
      <Switch className="absolute right-2 bottom-2 bg-bark/90" />
    </div>
  );
}
