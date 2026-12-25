// Which squares of the map are land, one bit each. Natural Earth, public domain.
import { readFileSync, writeFileSync } from "node:fs";
import { feature } from "topojson-client";

const topo = JSON.parse(readFileSync("node_modules/world-atlas/land-110m.json", "utf8"));
const rings = feature(topo, topo.objects.land).features.flatMap(({ geometry }) => (geometry.type === "Polygon" ? [geometry.coordinates] : geometry.coordinates)).flat();
const [W, H] = [256, 128];
const bits = new Uint8Array((W * H) / 8);

for (let y = 0; y < H; y++) {
  const lat = 90 - ((y + 0.5) * 180) / H;
  // One coastline at a time: a ring that crosses the date line badly spoils only itself, and a lake takes its land away again.
  for (const ring of rings) {
    const cuts = [];
    for (let i = 1; i < ring.length; i++) {
      const [[x1, y1], [x2, y2]] = [ring[i - 1], ring[i]];
      if (Math.abs(x2 - x1) < 180 && y1 > lat !== y2 > lat) cuts.push(x1 + ((lat - y1) / (y2 - y1)) * (x2 - x1));
    }
    if (cuts.length % 2) continue;
    cuts.sort((a, b) => a - b);
    for (let k = 0; k < cuts.length; k += 2) {
      if (cuts[k + 1] - cuts[k] > 200 && lat > -60) continue;
      for (let x = 0; x < W; x++) {
        const lon = -180 + ((x + 0.5) * 360) / W;
        if (lon > cuts[k] && lon < cuts[k + 1]) bits[(y * W + x) >> 3] ^= 1 << (x & 7);
      }
    }
  }
}
writeFileSync("src/components/world/land.ts", `/** Written by art/land.mjs: ${W} by ${H} squares, one bit each. */\nexport const LAND_WIDTH = ${W};\nexport const LAND_HEIGHT = ${H};\nexport const LAND =\n  "${Buffer.from(bits).toString("base64")}";\n`);
