"use client";

import type { TextMorph } from "torph";
import { useEffect, useRef, useState } from "react";

type MorphProps = {
  children: string;
  /** `letters` keeps every letter two texts share, `words` only whole words, and `figures` turns like a counter. */
  by?: "letters" | "words" | "figures";
  duration?: number;
  className?: string;
};

const load = async (by: MorphProps["by"]) => {
  const [{ TextMorph }, plugins] = await Promise.all([
    import("torph"),
    by === "words"
      ? import("torph/plugins/words").then(({ words }) => [words()])
      : by === "figures"
        ? import("torph/plugins/odometer").then(({ odometer }) => [odometer()])
        : [],
  ]);
  return { TextMorph, plugins };
};

/**
 * Text that becomes other text: what stays glides to its place, and only what is new arrives. Torph does it. It is fetched when
 * the page is already there, and until then, and whenever nothing moves, this is a span with words in it.
 */
export function Morph({ children: text, by = "letters", duration = 260, className }: MorphProps) {
  const place = useRef<HTMLSpanElement>(null);
  const morph = useRef<TextMorph>(undefined);
  const latest = useRef(text);
  // From here on the words are Torph's to change, and React only ever sees the first ones.
  const [first] = useState(text);

  useEffect(() => {
    latest.current = text;
    if (morph.current) morph.current.update(text);
    else if (place.current && place.current.textContent !== text) place.current.textContent = text;
  }, [text]);

  useEffect(() => {
    let gone = false;
    void load(by).then(({ TextMorph, plugins }) => {
      if (gone || !place.current) return;
      morph.current = new TextMorph({
        element: place.current,
        duration,
        ease: "cubic-bezier(0.23, 1, 0.32, 1)",
        plugins,
      });
      morph.current.update(latest.current);
    });
    return () => {
      gone = true;
      morph.current?.destroy();
      morph.current = undefined;
    };
  }, [by, duration]);

  return (
    <span ref={place} data-apart="" className={className}>
      {first}
    </span>
  );
}
