import type { ReactNode } from "react";

import { cn } from "@/lib/utils";

import { Times } from "./times";

type TileProps = { href: string; name: string; words: string; className?: string; children: ReactNode };

/** A small widget that shows the thing itself, and takes you to it. */
function Tile({ href, name, words, className, children }: TileProps) {
  return (
    <a
      href={href}
      className={cn(
        "group tile flex h-43 flex-col rounded-[20px] bg-white/7 p-3.5 hover:bg-white/12",
        className,
      )}
    >
      <span aria-hidden="true" className="relative flex min-h-0 flex-1 items-center justify-center">
        {children}
      </span>
      <span className="mt-3 text-[0.9375rem] leading-tight font-semibold">{name}</span>
      <span className="mt-0.5 text-[0.8125rem] leading-snug text-white/70">{words}</span>
    </a>
  );
}

const menus = ["Notes", "File", "Edit", "View"];
const walls = ["blossom", "fuji", "twilight"];
const slips = ["w-[72%]", "w-[58%]", "w-[84%]"];

export const Does = () => (
  <div className="grid grid-cols-4 gap-2 p-2 pt-1">
    <Tile href="#menus" name="Menus" words="Beside the notch, one press away" className="col-span-2">
      <span className="relative flex rounded-full bg-bark-deep p-1 text-[0.8125rem] font-medium">
        <span className="absolute inset-y-1 left-1 w-14 rounded-full bg-white/14 transition-transform duration-500 ease-in-out hover-fine:group-hover:translate-x-42" />
        {menus.map((menu, n) => (
          <span key={menu} className={cn("relative w-14 py-1.5 text-center", n === 0 && "font-bold")}>
            {menu}
          </span>
        ))}
      </span>
    </Tile>
    <Tile href="#focus" name="Focus" words="Rounds, and breaks">
      <svg viewBox="0 0 80 80" className="size-19 -rotate-90 fill-none stroke-7">
        <circle cx="40" cy="40" r="34" className="stroke-white/12" />
        <circle
          cx="40"
          cy="40"
          r="34"
          pathLength="100"
          strokeLinecap="round"
          strokeDasharray="100"
          className="stroke-lamp transition-[stroke-dashoffset] duration-700 ease-out [stroke-dashoffset:32] hover-fine:group-hover:[stroke-dashoffset:4]"
        />
      </svg>
      <span className="absolute text-lg font-semibold tabular-nums">25</span>
    </Tile>
    <Tile href="#world" name="World clock" words="The time for them">
      <Times />
    </Tile>
    <Tile href="#windows" name="Windows" words="Every one a card, two letters away" className="col-span-2">
      {walls.map((wall, n) => (
        <img
          key={wall}
          src={`/walls/${wall}.webp`}
          alt=""
          width={104}
          height={68}
          loading="lazy"
          decoding="async"
          className={cn(
            "absolute h-17 w-26 rounded-xl object-cover shadow-[0_4px_12px_-4px_rgb(0_0_0/0.6)] transition-transform duration-500 ease-open",
            n === 0 &&
              "-translate-x-13 -rotate-6 hover-fine:group-hover:-translate-x-27 hover-fine:group-hover:rotate-0",
            n === 1 && "z-1",
            n === 2 &&
              "translate-x-13 rotate-6 hover-fine:group-hover:translate-x-27 hover-fine:group-hover:rotate-0",
          )}
        />
      ))}
    </Tile>
    <Tile
      href="#clips"
      name="Clipboard"
      words="Your last hundred copies, never on disk"
      className="col-span-2"
    >
      <span className="relative h-16 w-36">
        {slips.map((width, n) => (
          <span
            key={width}
            className={cn(
              "absolute inset-x-0 bottom-0 flex h-11 flex-col justify-center gap-1.5 rounded-[10px] bg-[#f6eee1] px-3 shadow-[0_2px_8px_-2px_rgb(0_0_0/0.5)] transition-transform duration-450 ease-open",
              n === 0 && "-translate-y-5 scale-90 opacity-60 hover-fine:group-hover:-translate-y-8",
              n === 1 && "-translate-y-2.5 scale-95 opacity-80 hover-fine:group-hover:-translate-y-4",
              n === 2 && "hover-fine:group-hover:translate-y-1",
            )}
          >
            <span className={cn("h-1.5 rounded-full bg-bark/45", width)} />
            <span className="h-1.5 w-[40%] rounded-full bg-bark/25" />
          </span>
        ))}
      </span>
    </Tile>
  </div>
);

const reasons = [
  {
    href: "#q-dock",
    name: "Your Dock comes back",
    words: "Quit Brim, and it is just as it was.",
    icon: "M4 9.500h11a4.500 4.500 0 0 1 0 9h-4M8 5.500l-4 4 4 4",
  },
  {
    href: "#q-private",
    name: "Nothing is counted",
    words: "What you copy stays on your Mac.",
    icon: "M6.500 11V8a5.500 5.500 0 0 1 11 0v3M5 11h14v9H5z",
  },
  {
    href: "#q-looks",
    name: "It looks how you like",
    words: "Four colours, three sizes, any order.",
    icon: "M4 7h9M17 7h3M4 17h3M11 17h9M15 4.500v5M9 14.500v5",
  },
];

export const Why = () => (
  <div className="grid grid-cols-[13rem_1fr] gap-2 p-2 pt-1">
    <a
      href="#speed"
      className="tile flex flex-col justify-end rounded-[20px] bg-lamp p-4 text-bark-deep hover:bg-[#ffd0a0]"
    >
      <span className="text-[2.75rem] leading-none font-semibold tracking-[-0.04em] tabular-nums">
        2.5 ms
      </span>
      <span className="mt-2 text-[0.9375rem] leading-snug font-medium">
        to find a name among 629,829 files
      </span>
    </a>
    <ul className="grid gap-1">
      {reasons.map((reason) => (
        <li key={reason.href}>
          <a
            href={reason.href}
            className="tile flex items-center gap-3.5 rounded-[20px] p-3 hover:bg-white/10"
          >
            <span className="grid size-11 shrink-0 place-items-center rounded-[14px] bg-white/8">
              <svg
                viewBox="0 0 24 24"
                aria-hidden="true"
                className="size-5.5 fill-none stroke-lamp stroke-2"
                strokeLinecap="round"
                strokeLinejoin="round"
              >
                <path d={reason.icon} />
              </svg>
            </span>
            <span>
              <span className="block text-[0.9375rem] font-semibold">{reason.name}</span>
              <span className="block text-[0.8125rem] leading-snug text-white/70">{reason.words}</span>
            </span>
          </a>
        </li>
      ))}
    </ul>
  </div>
);
