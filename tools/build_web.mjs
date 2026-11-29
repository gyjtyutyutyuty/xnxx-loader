import { build } from "esbuild";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "..");

const result = await build({
  absWorkingDir: root,
  entryPoints: ["public/src/main.js"],
  bundle: true,
  format: "esm",
  target: ["es2020"],
  outfile: "public/app.js",
  minify: true,
  legalComments: "none",
  logLevel: "info",
});

if (result.errors.length) {
  process.exitCode = 1;
}
