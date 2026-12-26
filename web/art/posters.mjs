// Photographs the twenty things of studio/things.js, and hangs them in public/wall.webp: five across, four down, 440 by 628 each.
// npm install once, then: node posters.mjs           all of them, as they are on the site
//                         node posters.mjs 3 7 --look   only those, quickly, into studio/look.png
// Needs Chrome (CHROME, if it is not where it usually is), a graphics card, and cwebp.
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

import { build } from "esbuild";
import { chromium } from "playwright-core";

const tell = (line) => process.stdout.write(`${line}\n`);
const here = (path) => fileURLToPath(new URL(path, import.meta.url));
const look = process.argv.includes("--look");
const asked = process.argv.slice(2).filter((word) => /^\d+$/.test(word)).map(Number);
const samples = Number(process.env.SAMPLES ?? (look ? 48 : 360));

const { outputFiles } = await build({ entryPoints: [here("studio/studio.js")], bundle: true, format: "esm", write: false, logLevel: "error" });
const files = {
  "/": ["text/html", `<!doctype html><style>@font-face{font-family:Figtree;src:url(/figtree.ttf);font-weight:300 900}body{margin:0}</style><script type="module" src="/studio.js"></script>`],
  "/studio.js": ["text/javascript", outputFiles[0].text],
  "/figtree.ttf": ["font/ttf", readFileSync(here("../../Support/Figtree.ttf"))],
};
const browser = await chromium.launch({
  executablePath: process.env.CHROME ?? "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
  args: ["--enable-unsafe-webgpu", "--enable-gpu", "--use-angle=metal"],
});
const folder = mkdtempSync(join(tmpdir(), "posters-"));
try {
  const page = await browser.newPage();
  page.on("pageerror", (error) => tell(String(error)));
  page.on("console", (line) => line.type() === "error" && tell(line.text()));
  // Nothing is served: the browser asks for a page that does not exist, and is handed the files.
  await page.route("https://studio.invalid/**", (route) => {
    const path = new URL(route.request().url()).pathname;
    const [contentType, body] = files[path] ?? ["image/webp", path.startsWith("/walls/") ? readFileSync(here(`../public${path}`)) : ""];
    return route.fulfill({ contentType, body });
  });
  await page.goto("https://studio.invalid/");
  await page.waitForFunction("window.count");
  const which = asked.length ? asked : Array.from({ length: await page.evaluate("count") }, (_, n) => n);
  const shots = [];
  for (const at of which) {
    const { name, took, png } = await page.evaluate(([n, s]) => window.photograph(n, s), [at, samples]);
    const file = join(folder, `${at}.png`);
    writeFileSync(file, Buffer.from(png.split(",")[1], "base64"));
    shots.push(file);
    tell(`${at} ${name} ${took} ms`);
  }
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
  await browser.close();
  rmSync(folder, { recursive: true });
}
