import { Heading } from "@/components/shared/heading";

import { Clocks } from "./clocks";

export function World() {
  return (
    <section id="world" data-ground="#d8b9a0" className="py-28 md:py-40">
      <div className="wrap">
        <Heading title="Somebody you love is waking up.">
          See what time it is for them before you call. Drag to look ahead, and the sun moves with you.
        </Heading>
        <Clocks />
      </div>
    </section>
  );
}
