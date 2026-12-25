import { Button } from "@/components/ui/button";

import { Film } from "./film";

export function Opening() {
  return (
    <Film>
      <h1 className="text-[clamp(1.9rem,min(9.4vw,11.5svh),6.5rem)] display lg:text-[min(5.3vw,10.5svh,7rem)] lg:whitespace-nowrap">
        A calmer Mac, <br className="lg:hidden" />
        <span className="text-ink/60">from the bottom up.</span>
      </h1>
      <p className="mx-auto mt-5 max-w-[42ch] text-lg md:text-xl short:hidden portrait:[@media(max-height:37rem)]:hidden">
        Brim turns the Dock into a row of small islands. Each one holds a single thing, and opens when you
        ask.
      </p>
      <div className="relative z-10 mt-7 flex flex-wrap justify-center gap-3 short:mt-5">
        <Button asChild size="lg">
          <a href="#get">Get Brim</a>
        </Button>
        <Button asChild size="lg" variant="light">
          <a href="#menus">Look around</a>
        </Button>
      </div>
    </Film>
  );
}
