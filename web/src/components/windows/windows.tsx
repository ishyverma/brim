import { Heading } from "@/components/shared/heading";
import { Signs } from "@/components/shared/signs";

import { Switcher } from "./switcher";

const keys = [
  { keys: ["⌥", "Tab"], what: "Every window, as a card" },
  { keys: ["⇧", "⌘", "Space"], what: "Apps, files, sums and timers" },
  { keys: ["⌃", "⌥", "↩"], what: "Fill the screen, down to the bar" },
  { keys: ["⌃", "⌥", "←"], what: "Half the screen, then a third" },
] as const;

export function Windows() {
  return (
    <section id="windows" data-sand="#c9cfd0" className="py-28 md:py-40">
      <div className="wrap grid gap-12 lg:grid-cols-[1fr_1.35fr] lg:items-center lg:gap-16">
        <div className="min-w-0">
          <Heading title="Two letters, and you’re there.">
            Hold <Signs>⌥</Signs> and press Tab. Every window is a card, and a letter or two of its name finds
            it.
          </Heading>
          <dl data-calm="" className="mt-10 grid gap-4">
            {keys.map((entry) => (
              <div key={entry.what} className="flex items-center gap-4">
                <dt className="flex w-36 shrink-0 gap-1.5">
                  {entry.keys.map((key) => (
                    <kbd
                      key={key}
                      className="grid h-9 min-w-9 place-items-center rounded-xl bg-white px-2.5 font-sans text-[0.9375rem] font-semibold shadow-[0_2px_0_rgb(60_45_36/0.25)]"
                    >
                      <Signs>{key}</Signs>
                    </kbd>
                  ))}
                </dt>
                <dd>{entry.what}</dd>
              </div>
            ))}
          </dl>
        </div>
        <Switcher />
      </div>
    </section>
  );
}
