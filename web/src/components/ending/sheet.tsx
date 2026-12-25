"use client";

import { useRef } from "react";

import { useNear } from "@/lib/use-near";

const lists = [
  {
    name: "What it does",
    links: [
      { href: "#menus", name: "Menus by the notch" },
      { href: "#windows", name: "Every window, two letters away" },
      { href: "#focus", name: "Focus" },
      { href: "#world", name: "World clock" },
      { href: "#clips", name: "Clipboard" },
    ],
  },
  {
    name: "Before you go",
    links: [
      { href: "#speed", name: "How fast it is" },
      { href: "#q-dock", name: "What happens to my Dock" },
      { href: "#q-private", name: "What leaves my Mac" },
      { href: "#q-permissions", name: "What it asks for" },
    ],
  },
] as const;

/** Where everything is, on a sheet of paper taped down at the edge of the garden. */
export function Sheet() {
  const place = useRef<HTMLDivElement>(null);
  const laid = useNear(place, "0px 0px -12% 0px");
  return (
    <div ref={place} data-laid={laid ? "yes" : "no"} className="wrap pb-10 text-ink">
      <div
        data-stone=""
        className="sheet relative rounded-[6px] bg-[#f6eee1] px-7 pt-12 pb-7 md:px-12 md:pt-14"
      >
        <span
          aria-hidden="true"
          className="washi absolute -top-3.5 -left-6 h-8 w-32 [--lean:-24deg] max-md:-left-5 max-md:w-24"
        />
        <span
          aria-hidden="true"
          className="washi absolute -top-3.5 -right-6 h-8 w-32 [--lean:21deg] max-md:-right-5 max-md:w-24"
        />
        <div className="grid gap-x-12 gap-y-10 sm:grid-cols-2 lg:grid-cols-[1.5fr_1fr_1fr]">
          <div className="sm:max-lg:col-span-2">
            <a
              href="#top"
              className="group inline-flex press items-center gap-3 rounded-lg text-2xl font-bold tracking-tight"
            >
              <svg viewBox="0 0 26 10" aria-hidden="true" className="h-3.5 w-9 overflow-visible fill-bark">
                <circle cx="3" cy="5" r="2.6" className="mark" />
                <rect x="8" y="0.5" width="10" height="9" rx="4.5" className="mark" />
                <circle cx="23" cy="5" r="2.6" className="mark" />
              </svg>
              Brim
            </a>
            <p className="mt-3 max-w-[32ch] text-ink/75">
              A row of small islands where your Dock was. Free, and yours to take apart.
            </p>
          </div>
          {lists.map((list) => (
            <nav key={list.name} aria-label={list.name}>
              <h2 className="text-[0.9375rem] font-bold">{list.name}</h2>
              <ul className="mt-2">
                {list.links.map((link) => (
                  <li key={link.href}>
                    <a href={link.href} className="line inline-block py-1.5 text-ink/80 hover:text-ink">
                      {link.name}
                    </a>
                  </li>
                ))}
              </ul>
            </nav>
          ))}
        </div>
        <div className="mt-12 flex flex-wrap justify-between gap-x-8 gap-y-1 border-t border-ink/15 pt-5 text-[0.875rem] text-ink/75">
          <p>Not made by Apple, and full of admiration for the Dock.</p>
          <p>Paintings by Van Gogh, Hokusai, Bierstadt and Church</p>
        </div>
      </div>
    </div>
  );
}
