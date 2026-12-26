import { Tilt } from "@/components/film/tilt";
import { Heading } from "@/components/shared/heading";

export function Menus() {
  return (
    <section id="menus" data-ground="#d9c3ac" className="pt-32 md:pt-48">
      <div className="wrap">
        <Heading title="The menu bar goes. The menus stay.">
          They sit in two small rows beside the notch. Open one, slide along to the next, and cross over to
          the battery or your Wi-Fi.
        </Heading>
        <div className="mt-14 md:mt-20">
          <Tilt film="menus" />
        </div>
      </div>
    </section>
  );
}
