import { Island } from "./island";
import { Does, Why } from "./panels";
import { Tabs } from "./tabs";

/** On a wide screen an island at the top that opens into its panels; on a phone, a row of signs under the thumb. */
export function Header() {
  return (
    <>
      <Island does={<Does />} why={<Why />} />
      <Tabs />
    </>
  );
}
