import type { NextConfig } from "next";

const config: NextConfig = {
  output: "export",
  // The art is already as small as it gets, and has to stay sharp-edged.
  images: { unoptimized: true },
  experimental: { inlineCss: true },
  turbopack: { root: import.meta.dirname },
};

export default config;
