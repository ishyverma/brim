import type { ReactNode } from "react";

import { cn } from "@/lib/utils";

export type IslandId = "ai" | "music" | "apps" | "focus" | "day";
export type CardId = Exclude<IslandId, "apps">;

type Spec = { name: string; rest: number; card: { width: number; height: number }; phone: boolean };

/** How wide each island is at rest, and how large it opens. Known beforehand, so nothing has to be measured. */
export const islands: Record<IslandId, Spec> = {
  ai: { name: "AI limits", rest: 104, card: { width: 348, height: 268 }, phone: false },
  music: { name: "Now playing", rest: 64, card: { width: 348, height: 268 }, phone: true },
  apps: { name: "Apps", rest: 268, card: { width: 0, height: 0 }, phone: true },
  focus: { name: "Focus", rest: 64, card: { width: 348, height: 268 }, phone: true },
  day: { name: "Your day", rest: 128, card: { width: 348, height: 316 }, phone: false },
};
export const order: readonly IslandId[] = ["ai", "music", "apps", "focus", "day"];

export function Ring({ value, className }: { value: number; className?: string }) {
  return (
    <svg
      viewBox="0 0 24 24"
      aria-hidden="true"
      className={cn("size-6 -rotate-90 fill-none stroke-[3.2]", className)}
    >
      <circle cx="12" cy="12" r="9.5" className="stroke-white/14" />
      <circle
        cx="12"
        cy="12"
        r="9.5"
        className="stroke-lamp"
        pathLength="100"
        strokeDasharray={`${value} 100`}
        strokeLinecap="round"
      />
    </svg>
  );
}

const apps: readonly { from: string; to: string; path: string }[] = [
  { from: "#6db9ff", to: "#2a7de0", path: "M4 7.5h16v10H4zM4.5 8l7.5 6 7.5-6" },
  { from: "#7fd6a4", to: "#2f9a6b", path: "M5 6h14v9.5H11L7 19v-3.5H5z" },
  { from: "#ffe08a", to: "#f0b13c", path: "M7 5h10v14H7zM9.8 9.5h4.4M9.8 13h4.4" },
  { from: "#59607a", to: "#2a3043", path: "M6 8l4 4-4 4M12.5 16.5H18" },
  {
    from: "#ff9f86",
    to: "#dd5442",
    path: "M12 19s-7-4.3-7-9.2A3.8 3.8 0 0 1 12 7.6a3.8 3.8 0 0 1 7 2.2C19 14.700 12 19 12 19z",
  },
];

export const rests: Record<IslandId, ReactNode> = {
  ai: (
    <>
      <Ring value={34} /> 34%
    </>
  ),
  music: (
    <img
      src="/walls/wave.webp"
      alt=""
      width={36}
      height={36}
      className="size-9 rounded-xl object-cover object-[38%_30%]"
    />
  ),
  apps: (
    <span className="flex gap-2.5">
      {apps.map((app, n) => (
        <span
          key={app.path}
          className={cn(
            "grid size-9.5 place-items-center rounded-[11px]",
            n > 2 && "max-sm:hidden",
            n > 1 && "max-[23rem]:hidden",
          )}
          style={{ background: `linear-gradient(${app.from}, ${app.to})` }}
        >
          <svg
            viewBox="0 0 24 24"
            aria-hidden="true"
            className="size-5.5 fill-none stroke-white stroke-2"
            strokeLinecap="round"
            strokeLinejoin="round"
          >
            <path d={app.path} />
          </svg>
        </span>
      ))}
    </span>
  ),
  focus: (
    <svg viewBox="0 0 24 24" aria-hidden="true" className="size-6 fill-white">
      <path d="M20 14.5A8.5 8.5 0 0 1 9.5 4 8.5 8.5 0 1 0 20 14.500z" />
    </svg>
  ),
  day: <span className="tabular-nums">9:41 AM</span>,
};

const week = [30, 44, 58, 86, 72, 50, 34];

export const cards: Record<CardId, ReactNode> = {
  day: (
    <>
      <div className="flex items-baseline justify-between">
        <p className="text-2xl font-semibold tracking-tight">Thursday</p>
        <p className="text-white/70">18°, rain at nine</p>
      </div>
      <ul className="mt-auto grid gap-2">
        {[
          { at: "11:00", what: "Design review", tone: "bg-lamp" },
          { at: "1:30", what: "Lunch with Maya", tone: "bg-[#9fd3a8]" },
          { at: "7:00", what: "Swim", tone: "bg-[#9ccbe6]" },
        ].map((event) => (
          <li key={event.at} className="flex items-center gap-3 rounded-2xl bg-white/7 px-3.5 py-3">
            <span className={cn("h-6 w-1 rounded-full", event.tone)} />
            <span className="font-semibold">{event.what}</span>
            <span className="ml-auto text-white/70 tabular-nums">{event.at}</span>
          </li>
        ))}
      </ul>
      <p className="mt-2 rounded-2xl bg-white/7 px-3.5 py-3 text-white/70">Add: Dentist 3pm</p>
    </>
  ),
  focus: (
    <>
      <p className="text-2xl font-semibold tracking-tight">Focus</p>
      <p className="mt-auto text-center text-[5rem] leading-none font-semibold tracking-[-0.04em] tabular-nums">
        25:00
      </p>
      <div className="mt-auto flex justify-center gap-2 font-semibold">
        {["15", "25", "50"].map((minutes) => (
          <span
            key={minutes}
            className={cn(
              "grid h-10 w-16 place-items-center rounded-full",
              minutes === "25" ? "bg-lamp text-bark-deep" : "bg-white/8",
            )}
          >
            {minutes}
          </span>
        ))}
      </div>
    </>
  ),
  ai: (
    <>
      <p className="text-2xl font-semibold tracking-tight">Plenty left this week</p>
      <div className="mt-auto flex h-20 items-end gap-2">
        {week.map((used, n) => (
          <span
            key={n}
            className={cn("flex-1 rounded-lg", n === 6 ? "bg-lamp" : "bg-lamp/45")}
            style={{ height: `${used}%` }}
          />
        ))}
      </div>
      <dl className="mt-4 grid gap-2.5">
        {[
          { name: "Codex", used: 34, back: "until 2:15 PM" },
          { name: "Claude", used: 61, back: "until about 5 PM" },
        ].map((limit) => (
          <div key={limit.name} className="flex items-center gap-3">
            <Ring value={limit.used} />
            <dt className="font-semibold">{limit.name}</dt>
            <dd className="ml-auto text-white/70">
              {limit.used}% {limit.back}
            </dd>
          </div>
        ))}
      </dl>
    </>
  ),
  music: (
    <>
      <div className="flex items-center gap-4">
        <img
          src="/walls/wave.webp"
          alt=""
          width={92}
          height={92}
          className="size-23 rounded-[20px] object-cover object-[38%_30%]"
        />
        <div>
          <p className="text-2xl leading-tight font-semibold tracking-tight">La mer</p>
          <p className="text-white/70">Claude Debussy</p>
        </div>
      </div>
      <div className="mt-auto h-1.5 rounded-full bg-white/15">
        <div className="h-full w-[38%] rounded-full bg-lamp" />
      </div>
      <div className="mt-auto flex items-center justify-center gap-9">
        <svg viewBox="0 0 24 24" aria-hidden="true" className="size-7 fill-white">
          <path d="M11 6v12l-8.500-6zM20.500 6v12L12 12z" />
        </svg>
        <span className="grid size-14 place-items-center rounded-full bg-lamp">
          <svg viewBox="0 0 24 24" aria-hidden="true" className="size-6 fill-bark-deep">
            <path d="M7 5h3.500v14H7zM13.500 5H17v14h-3.500z" />
          </svg>
        </span>
        <svg viewBox="0 0 24 24" aria-hidden="true" className="size-7 fill-white">
          <path d="M13 6v12l8.500-6zM3.500 6v12L12 12z" />
        </svg>
      </div>
    </>
  ),
};
