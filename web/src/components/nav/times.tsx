"use client";

import { useEffect, useState } from "react";

const cities = [
  { name: "Lisbon", zone: "Europe/Lisbon" },
  { name: "Delhi", zone: "Asia/Kolkata" },
  { name: "Tokyo", zone: "Asia/Tokyo" },
] as const;

/** What time it really is there. */
export function Times() {
  const [now, setNow] = useState<Date | null>(null);
  useEffect(() => {
    const tick = () => setNow(new Date());
    const first = requestAnimationFrame(tick);
    const timer = setInterval(tick, 15_000);
    return () => {
      cancelAnimationFrame(first);
      clearInterval(timer);
    };
  }, []);
  return (
    <span className="grid w-full gap-1.5">
      {cities.map((city) => (
        <span key={city.zone} className="flex items-baseline justify-between text-[0.8125rem]">
          <span className="text-white/70">{city.name}</span>
          <span className="font-semibold tabular-nums">
            {now
              ? now.toLocaleTimeString("en-US", {
                  timeZone: city.zone,
                  hour: "numeric",
                  minute: "2-digit",
                })
              : "–:––"}
          </span>
        </span>
      ))}
    </span>
  );
}
