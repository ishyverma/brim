"use client";

import { Fragment, type ReactNode, useEffect, useRef } from "react";

import { cn } from "@/lib/utils";

type HeadingProps = { title: string; children?: ReactNode; className?: string };

/**
 * A title and what it is about. The title comes up line by line, each from behind its own edge, once. It is all there in
 * the HTML, and only one that is still below the screen is hidden at all.
 */
export function Heading({ title, children, className }: HeadingProps) {
  const heading = useRef<HTMLHeadingElement>(null);
  useEffect(() => {
    const element = heading.current;
    if (!element || window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    if (element.getBoundingClientRect().top < window.innerHeight) return;
    element.dataset.rise = "wait";
    const watch = new IntersectionObserver(
      ([entry]) => {
        if (!entry?.isIntersecting) return;
        watch.disconnect();
        // Words on one line belong together. Which those are is known only now.
        let [line, top] = [-1, -1];
        for (const word of element.querySelectorAll<HTMLElement>(":scope > span")) {
          if (word.offsetTop !== top) [line, top] = [line + 1, word.offsetTop];
          (word.firstElementChild as HTMLElement).style.transitionDelay = `${line * 80}ms`;
        }
        element.dataset.rise = "go";
      },
      { rootMargin: "0px 0px -14% 0px" },
    );
    watch.observe(element);
    return () => {
      watch.disconnect();
      delete element.dataset.rise;
    };
  }, [title]);
  return (
    <div className={cn("w-fit max-w-3xl", className)}>
      <h2 ref={heading} className="rise text-[clamp(2.25rem,6.2vw,4.75rem)] display">
        {title.split(" ").map((word, n) => (
          <Fragment key={n}>
            {n > 0 && " "}
            <span>
              <span>{word}</span>
            </span>
          </Fragment>
        ))}
      </h2>
      {children && <p className="mt-5 max-w-[50ch] text-lg md:text-xl">{children}</p>}
    </div>
  );
}
