// Photographs the twenty things of studio/things.js, and hangs them in public/wall.webp: five across, four down, 440 by 628 each.
// npm install once, then: node posters.mjs           all of them, as they are on the site
//                         node posters.mjs 3 7 --look   only those, quickly, into studio/look.png
// Needs Chrome (CHROME, if it is not where it usually is), a graphics card, and cwebp.
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

import { studio } from "./studio/open.mjs";

const here = (path) => fileURLToPath(new URL(path, import.meta.url));
const look = process.argv.includes("--look");
const asked = process.argv.slice(2).filter((word) => /^\d+$/.test(word)).map(Number);
const samples = Number(process.env.SAMPLES ?? (look ? 48 : 360));

const folder = mkdtempSync(join(tmpdir(), "posters-"));
try {
  const shots = [];
  await studio(async (photograph, count) => {
    for (const at of asked.length ? asked : Array.from({ length: count }, (_, n) => n)) {
      const file = join(folder, `${at}.png`);
      writeFileSync(file, await photograph(at, samples));
      shots.push(file);
    }
  });
  const across = Math.min(5, shots.length);
  const wall = look ? here("studio/look.png") : join(folder, "wall.png");
  const spots = shots.map((_, n) => `${(n % across) * 440}_${Math.floor(n / across) * 628}`).join("|");
  const joined = shots.length > 1 ? ["-filter_complex", `xstack=inputs=${shots.length}:layout=${spots}:fill=white`] : [];
  execFileSync("ffmpeg", ["-v", "error", "-y", ...shots.flatMap((shot) => ["-i", shot]), ...joined, "-frames:v", "1", wall]);
  if (!look && !asked.length) {
    execFileSync("cwebp", ["-quiet", "-q", "82", "-m", "6", "-sharp_yuv", wall, "-o", here("../public/wall.webp")]);
    // The first of them comes with the page itself, small, so that nobody waits for the others to see something.
    execFileSync("cwebp", ["-quiet", "-q", "68", "-m", "6", "-resize", "240", "0", shots[0], "-o", join(folder, "first.webp")]);
    const first = readFileSync(join(folder, "first.webp")).toString("base64");
    writeFileSync(here("../src/components/opening/first.css"), `/* Written by art/posters.mjs. */\n.lens:not([data-hung]) .pane {\n  background: url("data:image/webp;base64,${first}") center / cover;\n}\n`);
  }
} finally {
  rmSync(folder, { recursive: true });
}
