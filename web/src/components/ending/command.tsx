"use client";

import { useState } from "react";

import { Morph } from "@/components/shared/morph";

const COMMAND = "git clone https://github.com/ishyverma/brim && cd brim && ./build.sh install";

export function Command() {
  const [copied, setCopied] = useState(false);
  const copy = async () => {
    await navigator.clipboard.writeText(COMMAND);
    setCopied(true);
    setTimeout(() => setCopied(false), 2000);
  };
  return (
    <div
      data-stone=""
      className="stone mx-auto mt-10 flex max-w-212 items-center gap-3 rounded-full p-2 pl-6 text-left"
    >
      {/* Long on a phone, so it can be pushed along with a finger or the arrow keys. */}
      <code
        tabIndex={0}
        className="min-w-0 flex-1 [scrollbar-width:none] overflow-x-auto py-2 font-mono text-[0.9375rem] whitespace-nowrap"
      >
        {COMMAND}
      </code>
      <button
        type="button"
        onClick={copy}
        className="h-11 w-27 shrink-0 press rounded-full bg-lamp font-bold text-bark-deep"
      >
        <span aria-live="polite">
          <Morph>{copied ? "Copied" : "Copy"}</Morph>
        </span>
      </button>
    </div>
  );
}
