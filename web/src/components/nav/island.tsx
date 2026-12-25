"use client";

import {
  type FocusEvent,
  type KeyboardEvent,
  type MouseEvent,
  type PointerEvent,
  type ReactNode,
  useEffect,
  useLayoutEffect,
  useRef,
  useState,
} from "react";

import { useSection } from "@/lib/use-section";
import { cn } from "@/lib/utils";

import { places, sections } from "./places";

/** The row's height; a panel begins below it. */
const ROW = 48;
const entries = [
  { id: "does", name: "What it does", width: 720 },
  { id: "why", name: "Why Brim", width: 560 },
  { id: "questions", name: "Questions", width: null },
] as const;

const clock = () => performance.now();

function Sign() {
  return (
    <svg viewBox="0 0 26 10" aria-hidden="true" className="h-2.5 w-6.5 overflow-visible fill-lamp">
      <circle cx="3" cy="5" r="2.6" className="mark" />
      <rect x="8" y="0.5" width="10" height="9" rx="4.5" className="mark" />
      <circle cx="23" cy="5" r="2.6" className="mark" />
    </svg>
  );
}
function Word({ name, menu, open }: { name: string; menu: boolean; open: boolean }) {
  return (
    <>
      {name}
      {menu && (
        <svg
          viewBox="0 0 12 12"
          aria-hidden="true"
          className={cn(
            "mt-0.5 size-2.5 fill-none stroke-current stroke-2 opacity-70 transition-transform duration-180 ease-out",
            open && "-scale-y-100",
          )}
        >
          <path d="M2 4l4 4 4-4" strokeLinecap="round" strokeLinejoin="round" />
        </svg>
      )}
    </>
  );
}
const brand = "flex h-9 items-center gap-2.5 rounded-full px-3.5 font-bold";
const word = "flex h-9 items-center gap-1.5 rounded-full px-3.5 text-[0.9375rem] font-medium";

type Open = { at: number; height: number };
type IslandProps = { does: ReactNode; why: ReactNode };

const links = (panel: Element | null | undefined) => [...(panel?.querySelectorAll("a") ?? [])];

/**
 * The bar at the top is one of Brim's own islands. A menu is not something beside it: the island grows into it, and from one
 * menu to the next its pages turn to the side the pointer goes.
 */
export function Island({ does, why }: IslandProps) {
  const root = useRef<HTMLDivElement>(null);
  const light = useRef<HTMLSpanElement>(null);
  const words = useRef<(HTMLElement | null)[]>([]);
  const panels = useRef<(HTMLDivElement | null)[]>([]);
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined);
  const openedAt = useRef(0);
  const [open, setOpen] = useState<Open | null>(null);
  const [under, setUnder] = useState<number | null>(null);
  /** Asked for from the keyboard, where every wait is one too many. */
  const [still, setStill] = useState(false);
  const section = useSection(sections);

  const reading = entries.findIndex(
    (entry) => entry.id === (places.find((place) => place.id === section)?.group ?? section),
  );
  const lit = open?.at ?? under ?? (reading < 0 ? null : reading);

  const show = (at: number, byKey = false) => {
    const panel = panels.current[at];
    if (!panel) return hide(byKey);
    openedAt.current = clock();
    setStill(byKey);
    setOpen({ at, height: panel.offsetHeight + ROW });
  };
  const hide = (byKey = false) => {
    clearTimeout(timer.current);
    setStill(byKey);
    setOpen(null);
  };
  const soon = (wait: number, act: () => void) => {
    clearTimeout(timer.current);
    timer.current = setTimeout(act, wait);
  };
  useEffect(() => () => clearTimeout(timer.current), []);

  // The light under the words is one light, and glides. Out of the dark it comes up where it is wanted.
  useLayoutEffect(() => {
    const row = light.current?.parentElement;
    const place = () => {
      const spot = light.current;
      const word = lit === null ? null : words.current[lit];
      if (!spot || !row) return;
      if (!word) {
        spot.dataset.on = "";
        return;
      }
      const glides = spot.dataset.on === "yes";
      if (!glides) spot.style.transitionProperty = "opacity";
      const [from, to] = [word.offsetLeft, row.offsetWidth - word.offsetLeft - word.offsetWidth];
      spot.style.clipPath = `inset(6px ${to}px 6px ${from}px round 99px)`;
      if (!glides) void spot.offsetWidth;
      spot.style.transitionProperty = "";
      spot.dataset.on = "yes";
    };
    place();
    if (!row) return;
    const watch = new ResizeObserver(place);
    watch.observe(row);
    return () => watch.disconnect();
  }, [lit]);

  // On a screen that is touched there is no pointer to leave.
  useEffect(() => {
    if (!open) return;
    const away = (event: globalThis.PointerEvent) => {
      if (!root.current?.contains(event.target as Node)) setOpen(null);
    };
    document.addEventListener("pointerdown", away);
    return () => document.removeEventListener("pointerdown", away);
  }, [open]);

  const enter = (event: PointerEvent, at: number) => {
    if (event.pointerType !== "mouse") return;
    setUnder(at);
    // The first one waits to see that it is meant. After that they follow the pointer.
    soon(open ? 20 : 60, () => show(at));
  };
  const leave = (event: PointerEvent) => {
    if (event.pointerType !== "mouse") return;
    setUnder(null);
    soon(140, () => hide());
  };
  const press = (event: MouseEvent, at: number) => {
    const byKey = event.detail === 0;
    clearTimeout(timer.current);
    // A click that comes just after the pointer has opened it means the same thing, not the opposite.
    if (open?.at === at && (byKey || clock() - openedAt.current > 400)) hide(byKey);
    else if (open?.at !== at) show(at, byKey);
  };

  /** What is in a panel comes right after its word, though it lies elsewhere in the page. */
  const keys = (event: KeyboardEvent) => {
    const on = document.activeElement;
    if (event.key === "Escape" && open) {
      words.current[open.at]?.focus();
      return hide(true);
    }
    const at = words.current.findIndex((word) => word === on);
    if (at >= 0) {
      if (event.key === "ArrowDown" && panels.current[at]) {
        event.preventDefault();
        show(at, true);
        const panel = panels.current[at];
        requestAnimationFrame(() => links(panel)[0]?.focus());
      } else if (event.key === "Tab" && !event.shiftKey && open?.at === at) {
        event.preventDefault();
        links(panels.current[at])[0]?.focus();
      }
      return;
    }
    if (event.key !== "Tab" || !open) return;
    const all = links(panels.current[open.at]);
    const [first, last] = [all[0], all[all.length - 1]];
    if (event.shiftKey ? on !== first : on !== last) return;
    event.preventDefault();
    words.current[event.shiftKey ? open.at : open.at + 1]?.focus();
  };
  const blur = (event: FocusEvent) => {
    if (open && event.relatedTarget && !event.currentTarget.contains(event.relatedTarget)) hide(true);
  };

  const width = open ? `min(${entries[open.at]?.width ?? 0}px, calc(100vw - 2rem))` : "100%";
  return (
    <header
      data-apart=""
      className="pointer-events-none fixed inset-x-0 top-0 z-50 flex justify-center p-3 pt-[max(0.75rem,env(safe-area-inset-top))] md:p-4"
    >
      <div
        ref={root}
        data-still={still || undefined}
        className="group/island pointer-events-auto relative"
        onPointerLeave={leave}
        onPointerEnter={() => clearTimeout(timer.current)}
        onKeyDown={keys}
        onBlur={blur}
      >
        <div
          className={cn(
            "stone absolute top-0 left-1/2 -translate-x-1/2 overflow-hidden",
            open
              ? "shadow-[0_24px_60px_-20px_rgb(30_15_5/0.75)] duration-260 ease-close"
              : "shadow-[0_8px_24px_-10px_rgb(30_15_5/0.6)] duration-200 ease-close",
          )}
          style={{
            width,
            height: open?.height ?? ROW,
            borderRadius: open ? 28 : ROW / 2,
            transitionProperty: still ? "none" : undefined,
          }}
        >
          {[does, why].map((panel, at) => {
            const shown = open?.at === at;
            // With nothing open they all wait in the middle, so that the first simply appears. After that they turn like pages.
            const side = open ? Math.sign(at - open.at) : 0;
            // Edge to edge, though one is wider than the other, so that both go the same way at the same pace.
            const away = side * (((entries[open?.at ?? at]?.width ?? 0) + (entries[at]?.width ?? 0)) / 2 + 8);
            return (
              <div
                key={entries[at]?.id}
                ref={(element) => {
                  panels.current[at] = element;
                }}
                id={`panel-${entries[at]?.id}`}
                inert={!shown}
                onClick={(event) => {
                  if ((event.target as Element).closest("a")) hide(event.detail === 0);
                }}
                className={cn(
                  "absolute left-1/2 max-h-[calc(100svh-5rem)] overflow-y-auto text-white transition-[opacity,translate,visibility] ease-close group-data-still/island:transition-none",
                  shown ? "visible opacity-100" : "invisible opacity-0",
                  open ? "duration-260" : "duration-100",
                )}
                style={{
                  top: ROW,
                  width: `min(${entries[at]?.width ?? 0}px, calc(100vw - 2rem))`,
                  translate: `calc(-50% + ${away}px) 0`,
                }}
              >
                {panel}
              </div>
            );
          })}
        </div>

        <div className="group/row relative flex h-12 items-center p-1.5 text-white">
          <a href="#top" onPointerEnter={() => soon(120, () => hide())} className={cn(brand, "group press")}>
            <Sign />
            Brim
          </a>
          <nav aria-label="Main" className="hidden md:block">
            <ul className="flex">
              {entries.map((entry, at) => (
                <li key={entry.id}>
                  {entry.width ? (
                    <button
                      ref={(element) => {
                        words.current[at] = element;
                      }}
                      type="button"
                      aria-expanded={open?.at === at}
                      aria-controls={`panel-${entry.id}`}
                      onPointerEnter={(event) => enter(event, at)}
                      onClick={(event) => press(event, at)}
                      className={cn("word", word)}
                    >
                      <Word name={entry.name} menu open={open?.at === at} />
                    </button>
                  ) : (
                    <a
                      ref={(element) => {
                        words.current[at] = element;
                      }}
                      href={`#${entry.id}`}
                      onPointerEnter={(event) => enter(event, at)}
                      onClick={() => hide()}
                      className={cn("word", word)}
                    >
                      <Word name={entry.name} menu={false} open={false} />
                    </a>
                  )}
                </li>
              ))}
            </ul>
          </nav>
          {/* The light, and the same words in its colour. Only what it lies on is seen, so they change as it passes over. */}
          <span
            ref={light}
            aria-hidden="true"
            className="pointer-events-none absolute inset-0 flex items-center bg-[#544740] p-1.5 text-lamp opacity-0 transition-[clip-path,opacity,background-color] duration-220 ease-close group-has-[.word:active]/row:bg-[#66594f] data-[on=yes]:opacity-100 max-md:hidden"
          >
            <span className={cn(brand, "invisible")}>
              <Sign />
              Brim
            </span>
            {entries.map((entry, at) => (
              <span key={entry.id} className={word}>
                <Word name={entry.name} menu={entry.width !== null} open={open?.at === at} />
              </span>
            ))}
          </span>
          <a
            href="#get"
            onPointerEnter={() => soon(120, () => hide())}
            className="ml-2 flex h-9 press items-center rounded-full bg-lamp px-4 text-[0.9375rem] font-bold text-bark-deep hover:bg-[#ffd3a6]"
          >
            Get Brim
          </a>
        </div>
      </div>
    </header>
  );
}
