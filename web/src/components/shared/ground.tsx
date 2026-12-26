"use client";

import { useEffect } from "react";

/** The page takes the colour of the part that is in the middle of the screen: `data-ground` says which. CSS fades it. */
export function Ground() {
  useEffect(() => {
    const parts = document.querySelectorAll<HTMLElement>("[data-ground]");
    const watch = new IntersectionObserver(
      (entries) => {
        for (const { isIntersecting, target } of entries)
          if (isIntersecting)
            document.body.style.backgroundColor = (target as HTMLElement).dataset.ground ?? "";
      },
      // A line across the screen, a little below its middle.
      { rootMargin: "-55% 0px -45% 0px" },
    );
    for (const part of parts) watch.observe(part);
    return () => watch.disconnect();
  }, []);
  return null;
}
