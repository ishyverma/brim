import { Heading } from "@/components/shared/heading";

import { Laptop } from "./laptop";

export function Menus() {
  return (
    <section id="menus" data-sand="#d9c3ac" className="pt-28 md:pt-40">
      <div className="wrap">
        <Heading title="The menu bar goes. The menus stay.">
          They sit in two small rows beside the notch, and open the moment you press. Click one here and move
          along.
        </Heading>
        <Laptop />
      </div>
    </section>
  );
}
