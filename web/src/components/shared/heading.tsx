import type { ReactNode } from "react";

import { cn } from "@/lib/utils";

type HeadingProps = { title: string; children?: ReactNode; className?: string };

/** Words lie on ground that was left smooth. */
export function Heading({ title, children, className }: HeadingProps) {
  return (
    <div data-calm="" className={cn("w-fit max-w-3xl", className)}>
      <h2 className="text-[clamp(2.25rem,6.2vw,4.75rem)] display">{title}</h2>
      {children && <p className="mt-5 max-w-[50ch] text-lg md:text-xl">{children}</p>}
    </div>
  );
}
