// Photographs posters.html into public/wall.webp: five across, four down, 440 by 628 each.
// Needs Chrome or Chromium (CHROME, if it is not where it usually is) and cwebp.
import { execFileSync } from "node:child_process";
import { rmSync } from "node:fs";
import { fileURLToPath } from "node:url";

const here = (path) => fileURLToPath(new URL(path, import.meta.url));
const chrome = process.env.CHROME ?? "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const [page, shot, out] = [here("posters.html"), here("posters.png"), here("../public/wall.webp")];
execFileSync(chrome, ["--headless", "--hide-scrollbars", "--allow-file-access-from-files", "--virtual-time-budget=8000", "--window-size=2200,2512", `--screenshot=${shot}`, `file://${page}`], { stdio: "ignore" });
execFileSync("cwebp", ["-quiet", "-q", "80", "-m", "6", shot, "-o", out]);
rmSync(shot);
