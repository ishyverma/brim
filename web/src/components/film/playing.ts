"use client";

import { useSyncExternalStore } from "react";

import { useReduced } from "@/lib/use-media";

/** One switch for every film on the page. Until somebody uses it, films move for whoever has nothing against movement. */
let chosen: boolean | null = null;
const listeners = new Set<() => void>();

export function choose(on: boolean) {
  chosen = on;
  for (const listener of listeners) listener();
}

export function usePlaying() {
  const reduced = useReduced();
  const choice = useSyncExternalStore(
    (listener) => {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    () => chosen,
    () => null,
  );
  return choice ?? !reduced;
}
