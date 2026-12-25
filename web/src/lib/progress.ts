"use client";

import { type RefObject, useEffect, useState } from "react";

/** A number that others may watch. It changes on the way through a frame, and nothing is rendered for it. */
export class Progress {
  value = 0;
  private watchers = new Set<(value: number) => void>();
  set(value: number) {
    if (value === this.value) return;
    this.value = value;
    for (const watcher of this.watchers) watcher(value);
  }
  /** Tells at once, and then each time it changes. */
  watch(watcher: (value: number) => void) {
    this.watchers.add(watcher);
    watcher(this.value);
    return () => void this.watchers.delete(watcher);
  }
}

/** How far a value is from one number to another, from 0 to 1. */
export const part = (value: number, from: number, to: number) =>
  Math.min(1, Math.max(0, (value - from) / (to - from)));

/**
 * How much of an element has been scrolled through: 0 when its top reaches `from` down the screen, 1 when its end reaches the end
 * of the screen. It is measured when the page changes shape, and only calculated while it scrolls.
 */
export function useProgress(ref: RefObject<HTMLElement | null>, from = 0) {
  const [progress] = useState(() => new Progress());
  useEffect(() => {
    let [start, length, frame] = [0, 1, 0];
    const tell = () => {
      frame = 0;
      progress.set(part(window.scrollY, start, start + length));
    };
    const wake = () => {
      frame ||= requestAnimationFrame(tell);
    };
    const measure = () => {
      if (!ref.current) return;
      const box = ref.current.getBoundingClientRect();
      const screen = window.innerHeight;
      start = box.top + window.scrollY - from * screen;
      length = Math.max(1, box.height - screen + from * screen);
      wake();
    };
    const watch = new ResizeObserver(measure);
    watch.observe(document.body);
    window.addEventListener("resize", measure);
    window.addEventListener("scroll", wake, { passive: true });
    return () => {
      cancelAnimationFrame(frame);
      watch.disconnect();
      window.removeEventListener("resize", measure);
      window.removeEventListener("scroll", wake);
    };
  }, [ref, from, progress]);
  return progress;
}
