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

/**
 * Follows a progress as if it had a weight: a wheel turns in jerks, and nothing on the page should. A critically damped spring, so
 * it never runs past and may change its mind at any time. `response` is how long it takes, in seconds.
 */
export function useSpring(progress: Progress, response = 0.32) {
  const [follower] = useState(() => new Progress());
  useEffect(() => {
    let [at, speed, before, frame] = [progress.value, 0, 0, 0];
    const pull = (2 * Math.PI) / response;
    const step = (now: number) => {
      const passed = before ? Math.min(0.05, (now - before) / 1000) : 1 / 60;
      before = now;
      // Exact for any length of frame, so a missed one changes nothing.
      const away = at - progress.value;
      const push = (speed + pull * away) * passed;
      const fade = Math.exp(-pull * passed);
      at = progress.value + (away + push) * fade;
      speed = (speed - pull * push) * fade;
      const settled = Math.abs(at - progress.value) < 0.00004 && Math.abs(speed) < 0.0004;
      if (settled) [at, speed, before] = [progress.value, 0, 0];
      follower.set(at);
      frame = settled ? 0 : requestAnimationFrame(step);
    };
    follower.set(at);
    const stop = progress.watch(() => {
      frame ||= requestAnimationFrame(step);
    });
    return () => {
      stop();
      cancelAnimationFrame(frame);
    };
  }, [follower, progress, response]);
  return follower;
}

/** How far a value is from one number to another, from 0 to 1. */
export const part = (value: number, from: number, to: number) =>
  Math.min(1, Math.max(0, (value - from) / (to - from)));

/**
 * How much of an element has been scrolled through: 0 when its top reaches `from` down the screen, 1 when its end reaches the end
 * of the screen, or with `through` when it has gone out at the top. It is measured when the page changes shape, and only calculated while it scrolls.
 */
export function useProgress(ref: RefObject<HTMLElement | null>, from = 0, through = false) {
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
      length = Math.max(1, box.height + (through ? from : from - 1) * screen);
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
  }, [ref, from, progress, through]);
  return progress;
}
