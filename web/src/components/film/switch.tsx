"use client";

import { cn } from "@/lib/utils";

import { choose, usePlaying } from "./playing";

/** Stops every film on the page, and lets them go on. */
export function Switch({ className }: { className?: string }) {
  const playing = usePlaying();
  return (
    <button
      type="button"
      onClick={() => choose(!playing)}
      className={cn(
        "grid size-11 shrink-0 press place-items-center rounded-full bg-white/12 text-white hover-fine:hover:bg-white/20",
        className,
      )}
    >
      <span className="sr-only">{playing ? "Pause the films" : "Play the films"}</span>
      <svg viewBox="0 0 24 24" aria-hidden="true" className="size-5 fill-current">
        {playing ? <path d="M7 5h3.500v14H7zM13.500 5H17v14h-3.500z" /> : <path d="M8 5v14l11-7z" />}
      </svg>
    </button>
  );
}
