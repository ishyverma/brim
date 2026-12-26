// Photographs Brim for its icon: Support/icon.jpg, which Support/icon.swift makes the app's icon of, and the ones of the website.
//   node icon.mjs          as it is used
//   node icon.mjs --look   quickly, into studio/look.png
import { execFileSync } from "node:child_process";
import { rmSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

import { studio } from "./studio/open.mjs";

const here = (path) => fileURLToPath(new URL(path, import.meta.url));
const look = process.argv.includes("--look");
const shot = here("studio/look.png");
await studio(async (photograph) => writeFileSync(shot, await photograph("icon", look ? 40 : 420, look ? 0.6 : 1)));
if (!look) {
  const make = (...how) => execFileSync("ffmpeg", ["-v", "error", "-y", "-i", shot, ...how]);
  make("-q:v", "2", "-pix_fmt", "yuvj444p", here("../../Support/icon.jpg"));
  make("-vf", "scale=180:180:flags=lanczos", here("../src/app/apple-icon.png"));
  rmSync(shot);
}
