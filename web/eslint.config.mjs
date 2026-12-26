import next from "eslint-config-next/core-web-vitals";
import typescript from "eslint-config-next/typescript";

const config = [
  ...next,
  ...typescript,
  {
    rules: {
      "@typescript-eslint/consistent-type-imports": "error",
      "@typescript-eslint/no-non-null-assertion": "error",
      // Here rather than in tsconfig.json, which also looks at the files Next.js writes for itself.
      "@typescript-eslint/no-unused-vars": "error",
      "no-console": "error",
      // Pixel art is served as it is: a resized copy would lose its edges.
      "@next/next/no-img-element": "off",
    },
  },
  { ignores: [".next/**", "out/**", "next-env.d.ts", "art/node_modules/**", "src/components/vendor/**"] },
];

export default config;
