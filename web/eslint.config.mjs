import next from "eslint-config-next/core-web-vitals";
import typescript from "eslint-config-next/typescript";

const config = [
  ...next,
  ...typescript,
  {
    rules: {
      "@typescript-eslint/consistent-type-imports": "error",
      "@typescript-eslint/no-non-null-assertion": "error",
      "no-console": "error",
      // Pixel art is served as it is: a resized copy would lose its edges.
      "@next/next/no-img-element": "off",
    },
  },
  { ignores: [".next/**", "out/**", "next-env.d.ts", "src/components/vendor/**"] },
];

export default config;
