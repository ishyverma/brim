"use client";

import { type KeyboardEvent, useId, useState } from "react";

import { cn } from "@/lib/utils";

const windows = [
  { title: "Almond trees, draft two", app: "Notes", wall: "blossom" },
  { title: "Trip to Fuji", app: "Maps", wall: "fuji" },
  { title: "Design review", app: "Calls", wall: "sierra" },
  { title: "Harbour at dusk", app: "Photos", wall: "twilight" },
  { title: "La mer", app: "Music", wall: "wave" },
] as const;

/** Every window as a card, narrowed down by a letter or two. */
export function Switcher() {
  const [query, setQuery] = useState("");
  const [at, setAt] = useState(1);
  const [opened, setOpened] = useState<string | null>(null);
  const list = useId();
  const words = query.trim().toLowerCase();
  const found = windows.filter((window) => `${window.title} ${window.app}`.toLowerCase().includes(words));
  const current = found[Math.min(at, found.length - 1)];

  const move = (by: number) =>
    found.length && setAt((Math.min(at, found.length - 1) + by + found.length) % found.length);
  const press = (event: KeyboardEvent) => {
    const by = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[event.key];
    if (by) {
      event.preventDefault();
      move(by);
    } else if (event.key === "Enter" && current) setOpened(current.title);
    else if (event.key === "Escape") {
      setQuery("");
      setOpened(null);
    }
  };

  return (
    <div data-stone="" className="stone min-w-0 rounded-[32px] p-3 md:p-4">
      <ul
        id={list}
        role="listbox"
        aria-label="Open windows"
        className="grid min-h-76 grid-cols-2 content-start gap-2 md:min-h-109 md:grid-cols-3 md:gap-3"
      >
        {found.map((window, n) => {
          const on = window === current;
          return (
            <li
              key={window.title}
              id={`${list}-${n}`}
              role="option"
              aria-selected={on}
              onPointerMove={() => setAt(n)}
              onClick={() => setOpened(window.title)}
              className={cn(
                "cursor-pointer rounded-[22px] p-2 transition-colors duration-150",
                on ? "bg-lamp text-bark-deep" : "bg-white/6",
              )}
            >
              <div className="aspect-16/10 overflow-hidden rounded-2xl">
                <img
                  src={`/walls/${window.wall}.webp`}
                  alt=""
                  width={960}
                  height={611}
                  loading="lazy"
                  decoding="async"
                  draggable={false}
                  className="size-full object-cover"
                />
              </div>
              <p className="truncate px-1.5 pt-2 text-sm font-semibold md:text-base">{window.title}</p>
              <p className={cn("px-1.5 pb-1 text-sm", on ? "text-bark-deep/80" : "text-white/70")}>
                {window.app}
              </p>
            </li>
          );
        })}
        {found.length === 0 && (
          <li className="col-span-full px-3 py-10 text-center text-white/80">
            No window called “{query}”. Try “ha”.
          </li>
        )}
      </ul>
      <div className="mt-3 flex items-center gap-3 rounded-full bg-white/8 pr-2 pl-5 outline-lamp focus-within:outline-3 md:mt-4">
        <input
          type="text"
          value={query}
          onChange={(event) => {
            setQuery(event.target.value);
            setAt(0);
            setOpened(null);
          }}
          onKeyDown={press}
          placeholder="Type “ha”, then press Return"
          aria-label="Find a window"
          aria-controls={list}
          aria-activedescendant={current ? `${list}-${found.indexOf(current)}` : undefined}
          role="combobox"
          aria-expanded="true"
          autoComplete="off"
          autoCapitalize="off"
          spellCheck={false}
          className="h-13 min-w-0 flex-1 bg-transparent text-base outline-none placeholder:text-white/65 md:text-lg"
        />
        <button
          type="button"
          disabled={!current}
          onClick={() => current && setOpened(current.title)}
          className="h-10 shrink-0 press rounded-full bg-lamp px-5 text-[0.9375rem] font-bold text-bark-deep disabled:opacity-50"
        >
          Open
        </button>
      </div>
      <p aria-live="polite" className="h-7 truncate px-5 pt-2 text-sm text-white/80">
        {opened ? `“${opened}” would be in front of you now.` : ""}
      </p>
    </div>
  );
}
