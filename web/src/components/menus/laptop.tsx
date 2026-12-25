"use client";

import { useEffect, useRef, useState } from "react";

import { Signs } from "@/components/shared/signs";
import { cn } from "@/lib/utils";

const menus = [
  {
    word: "Notes",
    lines: [["About Notes"], ["Settings", "⌘ ,"], ["Hide Notes", "⌘ H"], ["Quit Notes", "⌘ Q"]],
  },
  {
    word: "File",
    lines: [
      ["New note", "⌘ N"],
      ["New folder", "⇧ ⌘ N"],
      ["Close", "⌘ W"],
      ["Export as PDF"],
      ["Print", "⌘ P"],
    ],
  },
  {
    word: "Edit",
    lines: [
      ["Undo", "⌘ Z"],
      ["Cut", "⌘ X"],
      ["Copy", "⌘ C"],
      ["Paste", "⌘ V"],
      ["Find", "⌘ F"],
    ],
  },
  {
    word: "Format",
    lines: [
      ["Title", "⇧ ⌘ T"],
      ["Checklist", "⇧ ⌘ L"],
      ["Bold", "⌘ B"],
      ["Bigger", "⌘ +"],
    ],
  },
  {
    word: "View",
    lines: [
      ["Show folders", "⌥ ⌘ S"],
      ["As gallery", "⌘ 2"],
      ["Zoom in", "⇧ ⌘ ."],
    ],
  },
] as const;

/** The upper edge of a MacBook. The menus are real buttons: click one, then move along the others. */
export function Laptop() {
  const [open, setOpen] = useState<number | null>(1);
  const [picked, setPicked] = useState<string | null>(null);
  const strip = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const away = (event: PointerEvent) => {
      if (!strip.current?.contains(event.target as Node)) setOpen(null);
    };
    document.addEventListener("pointerdown", away);
    return () => document.removeEventListener("pointerdown", away);
  }, []);

  return (
    <div
      data-stone="110"
      className="relative mt-12 overflow-hidden rounded-t-[34px] rounded-b-none bg-[#0c0b0b] p-2.5 pb-0 shadow-[inset_0_0_0_1.5px_#4b4643] md:mt-16 md:rounded-t-[44px] md:p-4 md:pb-0"
    >
      <div className="relative aspect-[4/5] overflow-hidden rounded-t-[24px] sm:aspect-[16/9] md:rounded-t-[30px]">
        <img
          src="/walls/fuji.webp"
          alt="Hokusai’s Red Fuji as a wallpaper"
          width={960}
          height={611}
          loading="lazy"
          decoding="async"
          className="size-full origin-right scale-[1.18] object-cover object-[60%_30%]"
        />
        <span
          aria-hidden="true"
          className="absolute top-0 left-1/2 hidden h-8 w-44 -translate-x-1/2 rounded-b-2xl bg-[#0c0b0b] sm:block"
        />
        <div
          ref={strip}
          className="absolute inset-x-2 top-2 flex justify-between text-sm font-medium sm:inset-x-3 sm:top-1.5"
        >
          <div className="relative">
            <ul className="stone flex rounded-full p-0.5">
              {menus.map((menu, n) => (
                <li key={menu.word}>
                  <button
                    type="button"
                    aria-expanded={open === n}
                    aria-haspopup="menu"
                    onClick={() => {
                      setOpen(open === n ? null : n);
                      setPicked(null);
                    }}
                    onPointerEnter={(event) => event.pointerType === "mouse" && open !== null && setOpen(n)}
                    className={cn(
                      "h-7 rounded-full px-2.5 sm:px-3",
                      n === 0 && "font-bold",
                      n > 2 && "max-sm:hidden",
                      open === n ? "bg-white/18" : "hover:bg-white/8",
                    )}
                  >
                    {menu.word}
                  </button>
                </li>
              ))}
            </ul>
            {menus.map((menu, n) => (
              <ul
                key={menu.word}
                role="menu"
                aria-label={menu.word}
                aria-hidden={open !== n}
                className={cn(
                  "stone absolute top-10 w-60 origin-top rounded-2xl p-1.5 transition-[opacity,transform] ease-out max-sm:!left-0 max-sm:w-54",
                  open === n
                    ? "scale-y-100 opacity-100 duration-140"
                    : "pointer-events-none invisible scale-y-90 opacity-0 duration-75",
                )}
                style={{ left: [0, 58, 100, 146, 210][n] }}
              >
                {menu.lines.map(([what, keys]) => (
                  <li key={what} role="none">
                    <button
                      type="button"
                      role="menuitem"
                      tabIndex={open === n ? 0 : -1}
                      onClick={() => {
                        setPicked(what);
                        setOpen(null);
                      }}
                      className="flex h-8 w-full items-center justify-between rounded-xl px-3 hover:bg-white/14 focus-visible:bg-white/14"
                    >
                      {what} <span className="text-white/60">{keys && <Signs>{keys}</Signs>}</span>
                    </button>
                  </li>
                ))}
              </ul>
            ))}
          </div>
          <div className="stone flex h-8 items-center gap-3.5 rounded-full px-3.5">
            <svg
              viewBox="0 0 24 24"
              role="img"
              aria-label="Sound"
              className="size-4 fill-white max-sm:hidden"
            >
              <path
                d="M4 9.500h3.500L12 5.500v13l-4.500-4H4zM15 9a4.200 4.200 0 0 1 0 6M17.500 6.500a8 8 0 0 1 0 11"
                className="stroke-white stroke-[1.600]"
              />
            </svg>
            <svg
              viewBox="0 0 24 24"
              role="img"
              aria-label="Wi-Fi"
              className="size-4.5 fill-none stroke-white stroke-[2.300]"
              strokeLinecap="round"
            >
              <path d="M3.500 9.500a12.500 12.500 0 0 1 17 0M7 13.200a7.500 7.500 0 0 1 10 0M10.500 16.800a2.200 2.200 0 0 1 3 0" />
            </svg>
            <span className="whitespace-nowrap tabular-nums">9:41 AM</span>
          </div>
        </div>
        <p
          aria-live="polite"
          className={cn(
            "stone absolute bottom-6 left-1/2 -translate-x-1/2 rounded-full px-5 py-2.5 font-semibold whitespace-nowrap transition-opacity duration-140",
            !picked && "opacity-0",
          )}
        >
          {picked ? `${picked}. Done, by the app itself.` : ""}
        </p>
      </div>
    </div>
  );
}
