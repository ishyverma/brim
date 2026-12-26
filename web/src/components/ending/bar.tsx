"use client";

import { useRef } from "react";

import { Reel } from "@/components/film/reel";
import { Switch } from "@/components/film/switch";
import { useNear } from "@/lib/use-near";

/** The bar once more, before one goes. */
export function Bar() {
  const place = useRef<HTMLDivElement>(null);
  const near = useNear(place);
  const seen = useNear(place, "-15% 0px", true);
  return (
    <div ref={place} className="lifted relative rounded-[clamp(1.25rem,2.4vw,2.25rem)]">
      <Reel
        name="apps"
        near={near}
        on={seen}
        className="aspect-[2.4] rounded-[inherit] portrait:aspect-[4/3]"
      />
      <Switch className="absolute top-3 right-3 bg-bark/90" />
    </div>
  );
}
