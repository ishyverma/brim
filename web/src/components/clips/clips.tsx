import { Unroll } from "@/components/film/unroll";
import { Heading } from "@/components/shared/heading";
import { Signs } from "@/components/shared/signs";

export function Clips() {
  return (
    <section id="clips" data-ground="#e2cdb2" className="pt-24 pb-10 md:pt-36">
      <div className="wrap grid items-center gap-x-16 gap-y-14 lg:grid-cols-[1.35fr_1fr]">
        <Heading title="It remembers, until you say goodbye." className="lg:[&_h2]:text-[min(4.3vw,3.9rem)]">
          Turn it on and <Signs>⌃⌥V</Signs> brings back your last hundred copies. They live in memory only,
          never on your disk. Quit Brim and they are gone.
        </Heading>
        <div className="lg:order-first">
          <Unroll film="clips" />
        </div>
      </div>
    </section>
  );
}
