"use client";

import { type RefObject, useEffect } from "react";

import { useProgress, useSpring } from "@/lib/progress";
import { useReduced } from "@/lib/use-media";

/**
 * Calls `draw` with how much of a place has come up over the lower edge of the screen: 0 none, 1 all of it. Scrolling back takes
 * it back the same way. Whoever wants less movement gets it as it is at the end.
 */
export function useEnter(place: RefObject<HTMLElement | null>, draw: (at: number) => void) {
  const come = useSpring(useProgress(place, 1));
  const reduced = useReduced();
  useEffect(() => {
    if (reduced) draw(1);
    else return come.watch(draw);
  }, [come, draw, reduced]);
}
