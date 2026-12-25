import { Heading } from "@/components/shared/heading";

import { Freeze } from "./freeze";

const search = [
  { name: "Brim", time: "2.5 ms", share: 4.6, own: true },
  { name: "Spotlight’s index", time: "54 ms", share: 100, own: false },
] as const;

export function Speed() {
  return (
    <section id="speed" data-sand="#b7a59d" className="py-28 md:py-40">
      <div className="wrap">
        <Heading title="Smooth, even when it’s stuck.">
          Brim says where an island is going, and macOS draws the way there. Your browser can do that too.
          Freeze this page and watch which island keeps moving.
        </Heading>
        <div className="mt-14 grid gap-14 md:mt-20 md:grid-cols-[1.25fr_1fr] md:gap-20">
          <div data-stone="" className="stone min-w-0 self-start rounded-[32px] p-6 md:p-9">
            <Freeze />
          </div>
          <div
            data-stone=""
            className="stone flex min-w-0 flex-col rounded-[32px] p-6 md:mt-24 md:-mb-10 md:p-9"
          >
            <h3 className="text-2xl font-semibold tracking-tight">Finding a file by its name</h3>
            <dl className="mt-8 grid gap-6">
              {search.map((entry) => (
                <div key={entry.name} className="grid grid-cols-[1fr_auto] items-baseline">
                  <dt>{entry.name}</dt>
                  <dd className="contents">
                    <span className="text-3xl font-semibold tracking-tight tabular-nums">{entry.time}</span>
                    <span aria-hidden="true" className="col-span-2 mt-2 block h-3 rounded-full bg-white/12">
                      <span
                        className={
                          entry.own
                            ? "block h-full rounded-full bg-lamp"
                            : "block h-full rounded-full bg-white/55"
                        }
                        style={{ width: `${entry.share}%` }}
                      />
                    </span>
                  </dd>
                </div>
              ))}
            </dl>
            <p className="mt-8 text-[0.9375rem] text-white/75">
              The middle result for the same words, over 629,829 file names on an M3 Mac. It times the search
              itself, not how fast each window opens.
            </p>
          </div>
        </div>
      </div>
    </section>
  );
}
