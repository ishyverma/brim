// Makes the launch film.   node make.mjs [--draft] [--from 0] [--to 57] [--out film.mp4]      the film, without its sound
//                          node make.mjs --stills 1.5,6.7 [--out sheet.png]                  single moments, side by side
import { execFileSync, spawn } from "node:child_process";
import { once } from "node:events";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import http from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const here = (p) => fileURLToPath(new URL(p, import.meta.url));
const tools = createRequire(here("../web/art/package.json")), { build } = tools("esbuild"), { chromium } = tools("playwright-core");
const say = (name, or) => { const n = process.argv.indexOf(`--${name}`); return n < 0 ? or : process.argv[n + 1]; }, has = (name) => process.argv.includes(`--${name}`);
const clips = process.env.CLIPS ?? here("clips"), stills = say("stills")?.split(",").map(Number), draft = has("draft") || !!stills;
const high = Number(say("high", draft ? 540 : 2160)), wide = (high * 16) / 9, rate = Number(say("rate", draft && !stills ? 30 : 60));
const [from, to, out] = [Number(say("from", 0)), Number(say("to", 57)), say("out", here(stills ? "look.png" : "film.mp4"))];

/** Stops everything well before the Mac runs out of memory: how much of it is swapped out, in megabytes. */
const swapped = () => Number(/used = ([\d.]+)M/.exec(execFileSync("sysctl", ["-n", "vm.swapusage"]).toString())?.[1] ?? 0), atFirst = swapped();
function guard() { const more = swapped() - atFirst; if (more > 1500) throw new Error(`stopped: ${more.toFixed(0)} MB more are swapped out than at the start`); return more; }

/** The frames of a recording, one after another, as they are asked for. */
const running = new Map(); let turn = 0;
function reel(name, at) {
  // On the slow, cool cores. They were filmed three times slower than it is, and begin with a moment in which nothing happens.
  const p = spawn("taskpolicy", ["-b", "ffmpeg", "-v", "error", "-threads", "2", "-hwaccel", "videotoolbox", "-ss", String((Math.max(0, at / 60 - 0.0001) + 0.12) * 3), "-i", join(clips, `${name}.mov`), "-vf", `setpts=PTS/3,fps=60,scale=${wide}:${high}:flags=${draft ? "area" : "fast_bilinear"}:in_color_matrix=bt709:out_color_matrix=bt601:out_range=pc,format=yuvj420p`, "-c:v", "mjpeg", "-threads", "2", "-q:v", "2", "-f", "image2pipe", "-"]);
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
  await page.evaluate(([w, h, q]) => open_(w, h, q), [wide, high, draft]);
  const start = Date.now();
  if (stills) {
    const folder = mkdtempSync(join(tmpdir(), "look-")); let n = 0;
    take = async (b) => writeFileSync(join(folder, `${n++}.jpg`), b);
    await page.evaluate(async ([ts, many]) => { for (const t of ts) { const c = await frame_(t, many); const b = await new Promise((ok) => c.toBlob(ok, "image/jpeg", 0.95)); await fetch("/take", { method: "POST", body: b }); } }, [stills, Number(say("many", 12))]);
    const across = Number(say("across", 3)), pads = (across - (n % across)) % across; for (let k = 0; k < pads; k++) { writeFileSync(join(folder, `${n}.jpg`), readFileSync(join(folder, `${n - 1}.jpg`))); n++; }
    execFileSync("ffmpeg", ["-v", "error", "-y", "-i", join(folder, "%d.jpg"), "-vf", `tile=${across}x${n / across}`, "-frames:v", "1", out]); rmSync(folder, { recursive: true });
  } else {
    mkdirSync(join(out, ".."), { recursive: true });
    // The chip for films in the Mac writes it, right from the picture: nothing passes through the processor but the result.
    const film = spawn("ffmpeg", ["-v", "error", "-y", "-f", "h264", "-framerate", String(rate), "-i", "-", "-c", "copy", "-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709", "-color_range", "tv", out], { stdio: ["pipe", "inherit", "inherit"] });
    take = async (b) => { if (!film.stdin.write(b)) await once(film.stdin, "drain"); };
    await page.evaluate(async ([width, height, framerate, bitrate]) => {
      window.parts = []; const config = { codec: "avc1.640034", width, height, framerate, bitrate, bitrateMode: "variable", hardwareAcceleration: "prefer-hardware", latencyMode: "quality", avc: { format: "annexb" } };
      if (!(await VideoEncoder.isConfigSupported(config)).supported) throw new Error("the chip does not write this");
      window.pen = new VideoEncoder({ output: (c) => { const b = new Uint8Array(c.byteLength); c.copyTo(b); window.parts.push(b); }, error: (e) => { window.broken = String(e); } }); window.pen.configure(config);
    }, [wide, high, rate, draft ? 12e6 : 110e6]);
    const first = Math.round(from * rate), last = Math.round(to * rate);
    for (let n = first; n < last && !bad; n += 30) {
      guard();
      // The screen belongs to whoever works on it: a breath for it after every half second of film.
      await new Promise((ok) => setTimeout(ok, 250));
      await page.evaluate(async ([a, b, rate, first, last]) => {
        for (let n = a; n < b; n++) { const c = await frame_((n + 0.5) / rate); const f = new VideoFrame(c, { timestamp: Math.round(((n - first) / rate) * 1e6), duration: Math.round(1e6 / rate) }); window.pen.encode(f, { keyFrame: (n - first) % 60 === 0 }); f.close(); while (window.pen.encodeQueueSize > 2) await new Promise((ok) => setTimeout(ok, 5)); }
        if (b === last) await window.pen.flush();
        if (window.broken) throw new Error(window.broken);
        const all = new Blob(window.parts.splice(0)); if (all.size) await fetch("/take", { method: "POST", body: all });
      }, [n, Math.min(last, n + 30), rate, first, last]);
      if ((n - first) % (rate * 2) === 0) console.log(`${(n / rate).toFixed(1)} s, ${running.size} readers, ${guard().toFixed(0)} MB swapped, ${((Date.now() - start) / Math.max(1, n + 30 - first)).toFixed(0)} ms a frame`);
    }
    film.stdin.end(); await once(film, "close"); if (bad) process.exitCode = 1;
  }
  console.log(`done in ${((Date.now() - start) / 1000).toFixed(0)} s`);
} finally { for (const r of running.values()) r.p.kill("SIGKILL"); await browser.close(); server.close(); setTimeout(() => process.exit(), 100); }
