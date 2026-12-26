"use client";

import { useCallback, useRef } from "react";

import { part } from "@/lib/progress";
import { useNear } from "@/lib/use-near";

import type { FilmName } from "./films";
import { useEnter } from "./enter";
import { Reel } from "./reel";
import { Switch } from "./switch";

/** A film that is let down like a roll of paper. The roll gets thinner, as there is less and less on it. */
export function Unroll({ film }: { film: FilmName }) {
  const place = useRef<HTMLDivElement>(null);
  const sheet = useRef<HTMLDivElement>(null);
  const roll = useRef<HTMLDivElement>(null);
  const near = useNear(place, "900px");
  const on = useNear(place, "-40% 0px", true);
  useEnter(
    place,
    useCallback((come) => {
      if (!sheet.current || !roll.current) return;
      // Seen for a moment as the roll it is, and down before it is in the middle of the screen.
      const at = part(come, 0.16, 1);
      const height = sheet.current.offsetHeight;
      const thick = 0.35 + 0.65 * Math.sqrt(1 - at);
      sheet.current.style.clipPath = at >= 1 ? "none" : `inset(0 0 ${(1 - at) * 100}% 0 round 24px 24px 0 0)`;
      roll.current.style.transform = `translate3d(0, ${at * height}px, 0) translateY(-50%) scaleY(${thick})`;
      roll.current.style.opacity = String(1 - part(at, 0.94, 1));
    }, []),
  );
  return (
    <div ref={place} className="relative">
      <div ref={sheet} className="relative overflow-hidden rounded-[clamp(1.25rem,2.4vw,2rem)]">
        <Reel name={film} near={near} on={on} className="aspect-video portrait:aspect-square" />
        <Switch className="absolute right-2 bottom-2 bg-bark/90" />
      </div>
      <div
        ref={roll}
        aria-hidden="true"
        className="absolute inset-x-[-1.2%] top-0 h-16 rounded-[10px/50%] bg-[linear-gradient(#8d6a45,#f6e3c4_24%,#fff6e4_38%,#e3c49b_62%,#7d5a38_88%,#5d4027)] opacity-0 shadow-[0_22px_34px_-12px_rgb(40_20_8/0.6)]"
      />
    </div>
  );
}
