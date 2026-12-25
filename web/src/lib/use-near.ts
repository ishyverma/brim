"use client";

import { type RefObject, useEffect, useState } from "react";

/** True from the moment the element comes within `margin` of the screen. With `live` it also turns false again. */
export function useNear(ref: RefObject<Element | null>, margin = "600px", live = false) {
  const [near, setNear] = useState(false);
  useEffect(() => {
    const element = ref.current;
    if (!element) return;
    const observer = new IntersectionObserver(
      ([entry]) => {
        const seen = entry?.isIntersecting ?? false;
        if (live) setNear(seen);
        else if (seen) {
          setNear(true);
          observer.disconnect();
        }
      },
      { rootMargin: margin },
    );
    observer.observe(element);
    return () => observer.disconnect();
  }, [ref, margin, live]);
  return near;
}
