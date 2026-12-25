"use client";

import { type PointerEvent, useEffect, useRef, useState } from "react";

import { useSection } from "@/lib/use-section";
import { cn } from "@/lib/utils";

import { places, sections, type PlaceId } from "./places";

/** How far a finger may stray and still be tapping. */
const SLACK = 10;

/**
 * The same page under the thumb. Only the part being read says its name. A tap goes to another, and a finger that slides
 * along the row opens each one in passing and goes where it lets go.
 */
export function Tabs() {
  const section = useSection(sections);
  const row = useRef<HTMLUListElement>(null);
  const finger = useRef<{ id: number; x: number; slides: boolean } | null>(null);
  const [held, setHeld] = useState<PlaceId | null>(null);
  /** On the way somewhere the page passes everything between, and none of that is worth a word. */
  const [going, setGoing] = useState<PlaceId | null>(null);

  useEffect(() => {
    if (!going) return;
    const there = () => setGoing(null);
    const late = setTimeout(there, 2500);
    document.addEventListener("scrollend", there, { once: true });
    return () => {
      clearTimeout(late);
      document.removeEventListener("scrollend", there);
    };
  }, [going]);

  const now = held ?? going ?? section;
  const here = section !== null && section !== "top" && section !== "get";

  /** Which one is below the finger. The row is shared out evenly, for the signs themselves move as they open. */
  const below = (x: number) => {
    const box = row.current?.getBoundingClientRect();
    if (!box) return null;
    const at = Math.floor(((x - box.left) / box.width) * places.length);
    return places[Math.max(0, Math.min(places.length - 1, at))]?.id ?? null;
  };
  const down = (event: PointerEvent) => {
    if (event.pointerType === "mouse" || finger.current) return;
    finger.current = { id: event.pointerId, x: event.clientX, slides: false };
  };
  const move = (event: PointerEvent) => {
    const touch = finger.current;
    if (!touch || touch.id !== event.pointerId) return;
    if (!touch.slides && Math.abs(event.clientX - touch.x) < SLACK) return;
    if (!touch.slides) {
      touch.slides = true;
      row.current?.setPointerCapture(event.pointerId);
    }
    setHeld(below(event.clientX));
  };
  const up = (event: PointerEvent) => {
    const touch = finger.current;
    if (!touch || touch.id !== event.pointerId) return;
    finger.current = null;
    setHeld(null);
    const id = below(event.clientX);
    if (!touch.slides || event.type === "pointercancel" || !id) return;
    setGoing(id);
    document.getElementById(id)?.scrollIntoView();
  };

  return (
    <nav
      aria-label="Parts of the page"
      inert={!here}
      className={cn(
        "fixed inset-x-0 bottom-0 z-40 flex justify-center px-3 pb-[max(0.75rem,env(safe-area-inset-bottom))] transition-[translate,visibility] md:hidden short:hidden",
        here
          ? "visible translate-y-0 duration-320 ease-open"
          : "invisible translate-y-[calc(100%+1rem)] duration-200 ease-out",
      )}
    >
      <ul
        ref={row}
        onPointerDown={down}
        onPointerMove={move}
        onPointerUp={up}
        onPointerCancel={up}
        className="stone flex w-full max-w-90 touch-none rounded-full p-1.5 shadow-[0_12px_32px_-12px_rgb(30_15_5/0.8)] select-none"
      >
        {places.map((place) => {
          const on = now === place.id;
          return (
            <li key={place.id} className={cn("min-w-0", on ? "flex-none" : "flex-1")}>
              <a
                href={`#${place.id}`}
                draggable={false}
                aria-current={section === place.id ? "location" : undefined}
                onClick={() => setGoing(place.id)}
                className={cn(
                  "flex h-11 items-center justify-center rounded-full px-2 transition-[background-color,color,scale] duration-160 ease-out active:scale-95",
                  on ? "bg-white/14 px-3 text-lamp max-[22rem]:px-2" : "text-white/75 max-[22rem]:px-1",
                )}
              >
                <svg
                  viewBox="0 0 24 24"
                  aria-hidden="true"
                  className="size-5.5 shrink-0 fill-none stroke-current stroke-2"
                  strokeLinecap="round"
                  strokeLinejoin="round"
                >
                  <path d={place.icon} />
                </svg>
                <span
                  className={cn(
                    "grid text-[0.9375rem] font-semibold text-white transition-[grid-template-columns,opacity] duration-220 ease-close max-[22rem]:text-[0.8125rem]",
                    on ? "grid-cols-[1fr] opacity-100" : "grid-cols-[0fr] opacity-0",
                  )}
                >
                  <span className="overflow-hidden pl-2 whitespace-nowrap max-[22rem]:pl-1.5">
                    {place.name}
                  </span>
                </span>
              </a>
            </li>
          );
        })}
      </ul>
    </nav>
  );
}
