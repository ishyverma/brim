"use client";

import { useEffect, useState } from "react";

import { cn } from "@/lib/utils";

import { cards, islands, order, rests, type CardId } from "./faces";

const HEIGHT = 60;

type BarProps = {
  /** The island the page has opened. A click overrules it until the page moves on. */
  shown: CardId | null;
};

/** The bar itself. An island does not open something beside it: it grows into its card, and its neighbours make room. */
export function Bar({ shown }: BarProps) {
  const [chosen, setChosen] = useState<{ for: CardId | null; card: CardId | null } | null>(null);
  const open = chosen && chosen.for === shown ? chosen.card : shown;

  useEffect(() => {
    if (!open) return;
    const away = (event: KeyboardEvent) => event.key === "Escape" && setChosen({ for: shown, card: null });
    window.addEventListener("keydown", away);
    return () => window.removeEventListener("keydown", away);
  }, [open, shown]);

  return (
    <div data-open={open ?? ""} className="flex items-end justify-center gap-3 text-[0.9375rem] sm:gap-4">
      {order.map((id) => {
        const { name, rest, card, phone } = islands[id];
        const isOpen = open === id;
        const size = isOpen
          ? { width: `min(${card.width}px, calc(100vw - 2.5rem))`, height: card.height, borderRadius: 30 }
          : { width: id === "apps" ? undefined : rest, height: HEIGHT, borderRadius: HEIGHT / 2 };
        return (
          <div
            key={id}
            data-stone=""
            // On a phone there is only room for the one that is open.
            className={cn(
              "stone relative shrink-0 overflow-hidden",
              !phone && !isOpen && "max-sm:hidden",
              open && !isOpen && "max-sm:hidden",
              isOpen ? "duration-400 ease-open" : "duration-300 ease-close",
              id === "apps" && "w-41 max-[23rem]:w-29 sm:w-67",
            )}
            style={size}
          >
            {id === "apps" ? (
              <div className="grid h-15 place-items-center">{rests.apps}</div>
            ) : (
              <>
                <button
                  type="button"
                  aria-expanded={isOpen}
                  aria-controls={`card-${id}`}
                  onClick={() => setChosen({ for: shown, card: isOpen ? null : id })}
                  className={cn(
                    "absolute bottom-0 left-1/2 flex h-15 -translate-x-1/2 items-center justify-center gap-2.5 rounded-full text-base font-semibold whitespace-nowrap transition-[opacity,background-color] duration-150 hover:bg-white/7",
                    isOpen && "pointer-events-none opacity-0 duration-75",
                  )}
                  style={{ width: rest }}
                >
                  <span className="sr-only">{name}</span>
                  {rests[id]}
                </button>
                <div
                  id={`card-${id}`}
                  role="region"
                  aria-label={name}
                  aria-hidden={!isOpen}
                  className={cn(
                    "absolute bottom-0 left-1/2 flex -translate-x-1/2 flex-col p-5 text-base transition-[opacity,filter] ease-out",
                    isOpen
                      ? "opacity-100 blur-none delay-40 duration-200"
                      : "pointer-events-none opacity-0 blur-[8px] duration-100",
                  )}
                  style={{ width: `min(${card.width}px, calc(100vw - 2.5rem))`, height: card.height }}
                >
                  {cards[id]}
                </div>
              </>
            )}
          </div>
        );
      })}
    </div>
  );
}
