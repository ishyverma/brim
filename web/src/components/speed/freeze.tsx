"use client";

import { useEffect, useRef, useState } from "react";

import { Button } from "@/components/ui/button";
import { useNear } from "@/lib/use-near";
import { useReduced } from "@/lib/use-media";

const LAP = 1800;

/** Two islands on two tracks. One is moved by the browser's own compositor, one by this page's script. */
export function Freeze() {
  const box = useRef<HTMLDivElement>(null);
  const runner = useRef<HTMLSpanElement>(null);
  const live = useNear(box, "0px", true);
  const reduced = useReduced();
  const [frozen, setFrozen] = useState(false);

  useEffect(() => {
    if (!live || reduced) return;
    let frame = 0;
    const step = (now: number) => {
      const element = runner.current;
      const track = element?.parentElement;
      if (element && track) {
        const lap = (now % (LAP * 2)) / LAP;
        const part = lap < 1 ? lap : 2 - lap;
        const eased = part < 0.5 ? 2 * part * part : 1 - (-2 * part + 2) ** 2 / 2;
        element.style.transform = `translate3d(${eased * (track.clientWidth - element.offsetWidth)}px, 0, 0)`;
      }
      frame = requestAnimationFrame(step);
    };
    frame = requestAnimationFrame(step);
    return () => cancelAnimationFrame(frame);
  }, [live, reduced]);

  const freeze = () => {
    setFrozen(true);
    // Two frames, so that the button has changed before everything stops.
    requestAnimationFrame(() =>
      requestAnimationFrame(() => {
        const until = performance.now() + 2000;
        while (performance.now() < until);
        setFrozen(false);
      }),
    );
  };

  const pill = "block h-10 w-28 rounded-full bg-lamp will-change-transform";
  return (
    <div ref={box} className="grid grid-cols-1 gap-5">
      {[
        { name: "Moved by the system, as Brim does it", system: true },
        { name: "Moved by the page", system: false },
      ].map((track) => (
        <div key={track.name}>
          <p className="mb-2 text-[0.9375rem]">{track.name}</p>
          <div
            className="@container-[inline-size] rounded-full bg-white/12 p-1"
            style={{ containerType: "inline-size" }}
          >
            {track.system ? (
              <span className={`${pill} animate-[there-and-back_1.8s_ease-in-out_infinite_alternate]`} />
            ) : (
              <span ref={runner} className={pill} />
            )}
          </div>
        </div>
      ))}
      <Button
        variant="lamp"
        size="lg"
        onClick={freeze}
        disabled={frozen}
        className="mt-2 justify-self-start max-xs:px-4 max-xs:text-[0.9375rem]"
      >
        {frozen ? "Frozen" : "Freeze this page for 2 seconds"}
      </Button>
    </div>
  );
}
