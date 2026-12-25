"use client";

import { type PointerEvent, useEffect, useMemo, useRef, useState } from "react";

import { useNear } from "@/lib/use-near";
import { useReduced } from "@/lib/use-media";
import { cn } from "@/lib/utils";

import { planet } from "./planet";

const cities = [
  { name: "Lisbon", zone: "Europe/Lisbon", lat: 38.7, lon: -9.1 },
  { name: "Nairobi", zone: "Africa/Nairobi", lat: -1.3, lon: 36.8 },
  { name: "Delhi", zone: "Asia/Kolkata", lat: 28.6, lon: 77.2 },
  { name: "Tokyo", zone: "Asia/Tokyo", lat: 35.7, lon: 139.7 },
  { name: "New York", zone: "America/New_York", lat: 40.7, lon: -74 },
] as const;

const radians = (degrees: number) => (degrees * Math.PI) / 180;

function mood(hour: number) {
  if (hour < 6) return "asleep, most likely";
  if (hour < 9) return "just getting up";
  if (hour < 18) return "awake";
  if (hour < 22) return "home by now";
  return "off to bed";
}

/** The city where it is nearest to seven in the morning. */
function waking(moment: Date) {
  const away = cities.map((city) => {
    const hour = (moment.getUTCHours() + moment.getUTCMinutes() / 60 + city.lon / 15 + 24) % 24;
    return Math.min(Math.abs(hour - 7), 24 - Math.abs(hour - 7));
  });
  return away.indexOf(Math.min(...away));
}

export function Clocks() {
  const place = useRef<HTMLDivElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const live = useNear(place, "100px", true);
  const reduced = useReduced();
  const [ahead, setAhead] = useState(0);
  const [picked, setPicked] = useState<number | null>(null);
  const [now, setNow] = useState<Date | null>(null);
  const turn = useRef({ at: 0, to: 0, held: false, x: 0 });
  const offset = useRef(0);

  useEffect(() => {
    const tick = () => setNow(new Date());
    const first = requestAnimationFrame(tick);
    const timer = setInterval(tick, 20_000);
    return () => {
      cancelAnimationFrame(first);
      clearInterval(timer);
    };
  }, []);

  const chosen = picked ?? (now ? waking(now) : -1);
  const spot = useRef(chosen);
  useEffect(() => {
    spot.current = chosen;
  }, [chosen]);

  useEffect(() => {
    const element = canvas.current;
    if (!live || !element) return;
    const globe = planet(element, cities);
    if (!globe) return;
    const first = cities[waking(new Date())];
    if (first && turn.current.to === 0)
      turn.current = { ...turn.current, at: radians(first.lon - 40), to: radians(first.lon) };
    let frame = 0;
    const step = () => {
      const state = turn.current;
      if (reduced) state.at = state.to;
      else {
        if (!state.held) state.to += 0.0005;
        state.at += (state.to - state.at) * 0.075;
      }
      globe.paint(state.at, new Date(Date.now() + offset.current * 3_600_000), spot.current);
      frame = requestAnimationFrame(step);
    };
    frame = requestAnimationFrame(step);
    return () => {
      cancelAnimationFrame(frame);
      globe.end();
    };
  }, [live, reduced]);

  const grab = (event: PointerEvent<HTMLCanvasElement>) => {
    event.currentTarget.setPointerCapture(event.pointerId);
    turn.current.held = true;
    turn.current.x = event.clientX;
  };
  const drag = (event: PointerEvent<HTMLCanvasElement>) => {
    if (!turn.current.held) return;
    turn.current.to -= ((event.clientX - turn.current.x) / event.currentTarget.clientWidth) * Math.PI;
    turn.current.x = event.clientX;
  };
  const drop = () => {
    turn.current.held = false;
  };
  const face = (lon: number) => {
    // The short way round.
    const away = radians(lon) - turn.current.to;
    turn.current.to += Math.atan2(Math.sin(away), Math.cos(away));
  };
  const look = (n: number) => {
    const city = cities[n];
    if (!city) return;
    setPicked(n);
    face(city.lon);
  };

  const times = useMemo(() => {
    const moment = now && new Date(now.getTime() + ahead * 3_600_000);
    return cities.map((city) => {
      if (!moment) return { time: "", mood: "" };
      const hour = Number(
        new Intl.DateTimeFormat("en-GB", { hour: "2-digit", hourCycle: "h23", timeZone: city.zone }).format(
          moment,
        ),
      );
      return {
        time: new Intl.DateTimeFormat("en-US", {
          hour: "numeric",
          minute: "2-digit",
          timeZone: city.zone,
        }).format(moment),
        mood: mood(hour),
      };
    });
  }, [now, ahead]);

  return (
    <div className="mt-10 grid items-center gap-10 md:mt-14 md:grid-cols-[1.1fr_1fr] md:gap-16">
      {/* A new canvas each time it comes near: a context that has been let go cannot be had again. */}
      <div ref={place} data-stone="" className="mx-auto aspect-square w-full max-w-110 rounded-full">
        <canvas
          key={live ? "near" : "far"}
          ref={canvas}
          role="img"
          aria-label="The Earth as a polished stone, with day and night where they are right now"
          onPointerDown={grab}
          onPointerMove={drag}
          onPointerUp={drop}
          onPointerCancel={drop}
          className="size-full cursor-grab touch-pan-y active:cursor-grabbing"
        />
      </div>
      <div data-calm="">
        <ul>
          {cities.map((city, n) => (
            <li key={city.name}>
              <button
                type="button"
                aria-pressed={n === chosen}
                onClick={() => look(n)}
                className={cn(
                  "flex w-full items-baseline gap-3 rounded-2xl px-4 py-2.5 text-left transition-colors duration-150",
                  n === chosen ? "bg-bark text-white" : "hover:bg-black/6",
                )}
              >
                <span className="text-xl font-semibold">{city.name}</span>
                <span className="text-[0.9375rem] opacity-75 max-xs:hidden">{times[n]?.mood}</span>
                <span className="ml-auto min-h-8 text-xl font-semibold tabular-nums">{times[n]?.time}</span>
              </button>
            </li>
          ))}
        </ul>
        <label className="mt-6 block px-4">
          <span className="flex justify-between text-[0.9375rem] font-semibold">
            Look ahead <span className="tabular-nums">{ahead === 0 ? "Now" : `In ${ahead} h`}</span>
          </span>
          <input
            type="range"
            min={0}
            max={24}
            step={1}
            value={ahead}
            onChange={(event) => {
              const value = Number(event.target.value);
              setAhead(value);
              offset.current = value;
            }}
            className="mt-3 h-8 w-full accent-bark"
          />
        </label>
      </div>
    </div>
  );
}
