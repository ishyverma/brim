import { Bar } from "@/components/bar/bar";

import { Command } from "./command";

/** The garden at night. */
export function Ending() {
  return (
    <footer
      id="get"
      data-sand="#4d4b60"
      className="flex min-h-svh flex-col bg-[linear-gradient(transparent,rgb(20_20_34/0.6)_22%)] pt-32 text-white md:pt-44"
    >
      <div data-calm="" className="wrap text-center">
        <h2 className="text-[clamp(2.6rem,8.500vw,6.500rem)] display">Leave it as you found it.</h2>
        <p className="mx-auto mt-6 max-w-[46ch] text-lg text-white/90 md:text-xl">
          Quit Brim and your Dock is back, just as it was. It’s free, and built from its source on your own
          Mac. Paste this into Terminal.
        </p>
        <Command />
        <p className="mt-5 text-[0.9375rem] text-white/85">
          For macOS 15 and later. It needs Apple’s command line tools:{" "}
          <code className="font-mono">xcode-select --install</code>
        </p>
      </div>
      <div className="mt-auto pt-24 pb-14">
        <Bar shown={null} />
      </div>
      <div className="wrap flex flex-wrap justify-between gap-x-8 gap-y-2 pb-6 text-[0.9375rem] text-white/85">
        <p>Not made by Apple, and full of admiration for the Dock.</p>
        <p>Paintings by Van Gogh, Hokusai, Bierstadt and Church</p>
      </div>
    </footer>
  );
}
