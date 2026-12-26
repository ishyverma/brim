// Opens the studio in Chrome, lets something be photographed there, and closes it again.
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

import { build } from "esbuild";
import { chromium } from "playwright-core";

const here = (path) => fileURLToPath(new URL(path, import.meta.url));
export const tell = (line) => process.stdout.write(`${line}\n`);

export async function studio(work) {
  const { outputFiles } = await build({ entryPoints: [here("studio.js")], bundle: true, format: "esm", write: false, logLevel: "error" });
  const files = {
    "/": ["text/html", `<!doctype html><style>@font-face{font-family:Figtree;src:url(/figtree.ttf);font-weight:300 900}body{margin:0}</style><script type="module" src="/studio.js"></script>`],
    "/studio.js": ["text/javascript", outputFiles[0].text],
    "/figtree.ttf": ["font/ttf", readFileSync(here("../../../Support/Figtree.ttf"))],
  };
  const browser = await chromium.launch({
    executablePath: process.env.CHROME ?? "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    args: ["--enable-unsafe-webgpu", "--enable-gpu", "--use-angle=metal"],
  });
  try {
    const page = await browser.newPage();
    page.on("pageerror", (error) => tell(String(error)));
    page.on("console", (line) => line.type() === "error" && tell(line.text()));
    // Nothing is served: the browser asks for a page that does not exist, and is handed the files.
    await page.route("https://studio.invalid/**", (route) => {
      const path = new URL(route.request().url()).pathname;
      const [contentType, body] = files[path] ?? ["image/webp", path.startsWith("/walls/") ? readFileSync(here(`../../public${path}`)) : ""];
      return route.fulfill({ contentType, body });
    });
    await page.goto("https://studio.invalid/");
    await page.waitForFunction("window.count");
    /** One picture, as a PNG. `what` is a number for a poster, or a name. */
    const photograph = async (what, samples, scale = 1) => {
      const { name, took, png } = await page.evaluate(([w, s, k]) => window.photograph(w, s, k), [what, samples, scale]);
      tell(`${name} ${took} ms`);
      return Buffer.from(png.split(",")[1], "base64");
    };
    await work(photograph, await page.evaluate("count"));
  } finally {
    await browser.close();
  }
}
