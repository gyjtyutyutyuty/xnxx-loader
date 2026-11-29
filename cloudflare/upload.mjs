#!/usr/bin/env node
/**
 * Pushes the signed manifest and every package into the R2 bucket.
 *
 *   node cloudflare/upload.mjs --bucket xnxx-patches
 *   node cloudflare/upload.mjs --bucket xnxx-patches --dry
 *
 * Requires wrangler to be authenticated (`npx wrangler login`).
 */

import { execFileSync } from "node:child_process";
import { readdirSync, statSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const PATCHES = path.join(ROOT, "public/patches");
const args = process.argv.slice(2);
const dry = args.includes("--dry");
const bucketIndex = args.indexOf("--bucket");
const bucket = bucketIndex >= 0 ? args[bucketIndex + 1] : "xnxx-patches";

if (!bucket) {
  console.error("usage: node cloudflare/upload.mjs --bucket <name> [--dry]");
  process.exit(1);
}

const objects = [
  { key: "manifest.json", file: "manifest.json", type: "application/json" },
  { key: "manifest.sig", file: "manifest.sig", type: "text/plain" },
  { key: "manifest.pub", file: "manifest.pub", type: "text/plain" },
  ...readdirSync(PATCHES)
    .filter((name) => name.endsWith(".xpatch"))
    .map((name) => ({
      key: `patches/${name}`,
      file: name,
      type: "application/octet-stream",
    })),
];

const npx = process.platform === "win32" ? "npx.cmd" : "npx";
let total = 0;

for (const object of objects) {
  const source = path.join(PATCHES, object.file);
  if (!statSync(source).isFile()) {
    console.error(`missing ${object.file}`);
    process.exit(1);
  }
  total += statSync(source).size;
  const command = [
    "wrangler",
    "r2",
    "object",
    "put",
    `${bucket}/${object.key}`,
    "--file",
    source,
    "--content-type",
    object.type,
    "--remote",
  ];
  if (dry) {
    console.log(`${npx} ${command.join(" ")}`);
    continue;
  }
  execFileSync(npx, command, { stdio: "inherit" });
}

console.log(`${dry ? "would upload" : "uploaded"} ${objects.length} objects, ${(total / 1024 / 1024).toFixed(2)} MB`);
