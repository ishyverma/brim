// Looks at single moments of the launch film, side by side.
//   node make.mjs --stills 1.5,6.7 [--out sheet.png]
import { execFileSync, spawn } from "node:child_process";
import { once } from "node:events";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import http from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const here = (p) => fileURLToPath(new URL(p, import.meta.url));
const tools = createRequire(here("../web/art/package.json")), { build } = tools("esbuild"), { chromium } = tools("playwright-core");
const say = (name, or) => { const n = process.argv.indexOf(`--${name}`); return n < 0 ? or : process.argv[n + 1]; };
const clips = process.env.CLIPS ?? here("clips"), stills = say("stills", "1.9,5.1,8.2").split(",").map(Number);
const high = Number(say("high", 540)), wide = (high * 16) / 9;
const out = say("out", here("look.png"));

/** The frames of a recording, one after another, as they are asked for. */
const running = new Map(); let turn = 0;
function reel(name, at) {
  // On the slow, cool cores. They were filmed three times slower than it is, and begin with a moment in which nothing happens.
  const p = spawn("taskpolicy", ["-b", "ffmpeg", "-v", "error", "-threads", "2", "-hwaccel", "videotoolbox", "-ss", String((Math.max(0, at / 60 - 0.0001) + 0.12) * 3), "-i", join(clips, `${name}.mov`), "-vf", `setpts=PTS/3,fps=60,scale=${wide}:${high}:flags=area:in_color_matrix=bt709:out_color_matrix=bt601:out_range=pc,format=yuvj420p`, "-c:v", "mjpeg", "-threads", "2", "-q:v", "2", "-f", "image2pipe", "-"]);
  let rest = Buffer.alloc(0), next = at, last, done = false; const have = new Map(), waiting = [];
  const tellAll = () => { for (const w of waiting.splice(0)) w(); };
  p.stdout.on("data", (d) => {
    rest = Buffer.concat([rest, d]);
    for (;;) { const e = rest.indexOf(Buffer.from([0xff, 0xd9])); if (e < 0) break; last = rest.subarray(0, e + 2); have.set(next++, last); rest = rest.subarray(e + 2); }
    if (have.size > 8) p.stdout.pause(); tellAll();
  });
  p.stdout.on("end", () => { done = true; tellAll(); });
  return { at, p, async get(n) {
    while (!have.has(n) && !done) { p.stdout.resume(); await new Promise((ok) => waiting.push(ok)); }
    const found = have.get(n) ?? last; for (const k of have.keys()) if (k < n) have.delete(k); if (have.size < 6) p.stdout.resume(); this.now = n; return found;
  } };
}
async function clip(name, n) {
  let r = running.get(name);
  if (!r || n < (r.now ?? r.at) || n > (r.now ?? r.at) + 30) { r?.p.kill("SIGKILL"); r = reel(name, n); running.set(name, r); }
  // Every reader holds a gigabyte in 4K, and one that waits to write does not hear a polite signal. There are never more
  // than two pictures on the screen, so no more than two may live.
  r.used = ++turn;
  for (const [other, o] of [...running].sort((a, b) => b[1].used - a[1].used).slice(2)) { o.p.kill("SIGKILL"); running.delete(other); }
  return r.get(n);
}

const { outputFiles } = await build({ entryPoints: [here("src/film.js")], bundle: true, format: "esm", write: false, logLevel: "error", nodePaths: [here("../web/art/node_modules")] });
let take;
const server = http.createServer(async (q, r) => {
  const path = q.url.split("?")[0], give = (type, body) => { r.writeHead(200, { "content-type": type }); r.end(body); };
  if (path === "/") return give("text/html", `<!doctype html><style>@font-face{font-family:Figtree;src:url(/figtree.ttf);font-weight:300 900}body{margin:0}</style><script type="module" src="/film.js"></script>`);
  if (path === "/film.js") return give("text/javascript", outputFiles[0].text);
  if (path === "/figtree.ttf") return give("font/ttf", readFileSync(here("../Support/Figtree.ttf")));
  if (path === "/figtree-900.ttf") return give("font/ttf", readFileSync(here("src/figtree-900.ttf")));
  if (path === "/favicon.ico") return give("image/png", "");
  if (path.startsWith("/clip/")) { const [, , name, n] = path.split("/"); return give("image/jpeg", await clip(name, Number(n))); }
  if (path === "/take") { const parts = []; for await (const d of q) parts.push(d); await take(Buffer.concat(parts)); return give("text/plain", "ok"); }
  r.writeHead(404); r.end();
});
server.listen(0, "127.0.0.1"); await once(server, "listening");
for (const s of ["SIGINT", "SIGTERM", "SIGHUP"]) process.on(s, () => { for (const r of running.values()) r.p.kill("SIGKILL"); process.exit(1); });
const browser = await chromium.launch({ executablePath: process.env.CHROME ?? "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", args: ["--enable-gpu", "--use-angle=metal", "--ignore-gpu-blocklist"] });
try {
  const page = await browser.newPage(); let bad = false;
  page.on("pageerror", (e) => { bad = true; console.log(String(e)); }); const told = new Set(); page.on("console", (l) => { const w = l.text().slice(0, 600); if (["error", "warning"].includes(l.type()) && told.size < 4 && !told.has(w)) { told.add(w); console.log(w); } });
  await page.goto(`http://127.0.0.1:${server.address().port}/`); await page.waitForFunction("window.frame_");
  await page.evaluate(([w, h, q]) => open_(w, h, q), [wide, high, true]);
  const start = Date.now();
  {
    const folder = mkdtempSync(join(tmpdir(), "look-")); let n = 0;
    take = async (b) => writeFileSync(join(folder, `${n++}.jpg`), b);
    await page.evaluate(async ([ts, many]) => { for (const t of ts) { const c = await frame_(t, many); const b = await new Promise((ok) => c.toBlob(ok, "image/jpeg", 0.95)); await fetch("/take", { method: "POST", body: b }); } }, [stills, Number(say("many", 12))]);
    const across = Number(say("across", 3)), pads = (across - (n % across)) % across; for (let k = 0; k < pads; k++) { writeFileSync(join(folder, `${n}.jpg`), readFileSync(join(folder, `${n - 1}.jpg`))); n++; }
    execFileSync("ffmpeg", ["-v", "error", "-y", "-i", join(folder, "%d.jpg"), "-vf", `tile=${across}x${n / across}`, "-frames:v", "1", out]); rmSync(folder, { recursive: true });
  }
  console.log(`done in ${((Date.now() - start) / 1000).toFixed(0)} s`);
} finally { for (const r of running.values()) r.p.kill("SIGKILL"); await browser.close(); server.close(); setTimeout(() => process.exit(), 100); }
