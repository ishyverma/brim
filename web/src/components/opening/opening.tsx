import { Button } from "@/components/ui/button";

import { Film } from "./film";

export function Opening() {
  return (
    <Film>
      <h1 className="text-[clamp(2.5rem,min(9.4vw,13svh),7rem)] display">
        A calmer Mac, <br />
        from the bottom up.
      </h1>
      <p className="mx-auto mt-6 max-w-[42ch] text-lg md:text-xl short:hidden">
        Brim turns the Dock into a row of small islands. Each one holds a single thing, and opens when you
        ask.
      </p>
      <div className="mt-8 flex flex-wrap justify-center gap-3 short:mt-5">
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
