#!/usr/bin/env node
/**
 * Static verification for the deck. No browser, no network.
 *
 *   node tools/verify.mjs
 *
 * Covers the exploit table (exhaustive walk, boundaries, matrix
 * round-trip, Swift parity), the patch manifest (size, SHA-256, previews),
 * the bundle syntax, and the two-feed markup.
 */

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, readFileSync, statSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import {
  formatVersion,
  latest,
  majors,
  minorsFor,
  representative,
  resolve,
  routes,
  statusClass,
  statusLabel,
} from "../public/src/compat.js";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const fails = [];
let checks = 0;

function check(ok, message) {
  checks += 1;
  if (!ok) fails.push(message);
}

function equal(actual, expected, message) {
  check(actual === expected, `${message}: expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
}

function nonEmpty(value, message) {
  check(typeof value === "string" && value.trim().length > 0, `${message}: empty`);
}

/* ---------- 1. route table ---------- */

function expectedId(v) {
  if (v.major < 12) return "none";
  if (v.major <= 14) return "checkm8";
  if (v.major <= 16) return "dopamine";
  if (v.major <= 18) return "kernel";
  if (v.major === 26 && v.minor <= 6) return "bad_query";
  if ((v.major === 26 && v.minor >= 7) || (v.major === 27 && v.minor <= 3)) return "worse_query";
  return "none";
}

const covered = new Set();

for (const major of majors()) {
  for (const minor of minorsFor(major)) {
    for (let patch = 0; patch <= 10; patch += 1) {
      const version = { major, minor, patch };
      const route = resolve(version);
      const tag = formatVersion(version);
      equal(route.id, expectedId(version), `route for ${tag}`);
      covered.add(route.id);
      nonEmpty(route.chain, `${tag} chain`);
      nonEmpty(route.sandbox, `${tag} sandbox`);
      nonEmpty(route.container, `${tag} container`);
      nonEmpty(route.group, `${tag} group`);
      nonEmpty(route.builds, `${tag} builds`);
      nonEmpty(route.note, `${tag} note`);
      equal(route.version, tag, `${tag} version string`);
      equal(route.label, statusLabel(route.status), `${tag} label`);
      check(["ok", "warn", "bad"].includes(statusClass(route.status)), `${tag} status class`);
    }
  }
}

for (const id of ["checkm8", "dopamine", "kernel", "bad_query", "worse_query", "none"]) {
  check(covered.has(id), `route ${id} is unreachable`);
}

equal(resolve({ major: 12, minor: 0, patch: 0 }).status, "legacy", "12.0 status");
equal(resolve({ major: 15, minor: 0, patch: 0 }).status, "legacy", "15.0 status");
equal(resolve({ major: 18, minor: 7, patch: 1 }).status, "verified", "18.7.1 status");
equal(resolve({ major: 18, minor: 7, patch: 2 }).status, "unverified", "18.7.2 status");
equal(resolve({ major: 18, minor: 7, patch: 10 }).status, "unverified", "18.7.10 status");
equal(resolve({ major: 26, minor: 6, patch: 2 }).status, "verified", "26.6.2 status");
equal(resolve({ major: 26, minor: 7, patch: 0 }).status, "verified", "26.7 status");
equal(resolve({ major: 27, minor: 3, patch: 0 }).status, "experimental", "27.3.0 status");
equal(resolve({ major: 27, minor: 2, patch: 1 }).status, "verified", "27.2.1 status");
equal(resolve({ major: 27, minor: 4, patch: 0 }).id, "none", "27.4 route");
equal(resolve({ major: 27, minor: 4, patch: 0 }).status, "unsupported", "27.4 status");
equal(resolve({ major: 27, minor: 4, patch: 0 }).chain, "no local chain", "27.4 chain");
equal(resolve({ major: 11, minor: 3, patch: 1 }).status, "unsupported", "iOS 11 status");

/* matrix rows must round-trip to their own route */
for (const entry of routes()) {
  const target = representative(entry.id);
  const route = resolve(target);
  equal(route.id, entry.id, `matrix row ${entry.id} round-trip`);
}

equal(minorsFor(27).includes(4), true, "27.4 selectable");
equal(latest().major, 27, "latest major");
equal(latest().minor, 3, "latest minor");

/* ---------- 2. manifest ---------- */

const manifestPath = path.join(ROOT, "public/patches/manifest.json");
const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
const packages = manifest.packages ?? [];

equal(packages.length, 17, "package count");
equal(new Set(packages.map((p) => p.id)).size, packages.length, "unique package ids");
equal(new Set(packages.map((p) => p.packageID)).size, packages.length, "unique package ids (sealed)");

const scopeCount = { "FF MAX": 0, "FF NORMAL": 0 };
let bytes = 0;

for (const pkg of packages) {
  const file = path.join(ROOT, "public/patches", pkg.file);
  check(existsSync(file), `${pkg.id}: file missing`);
  if (!existsSync(file)) continue;
  const data = readFileSync(file);
  const tag = pkg.id;

  equal(data.length, pkg.size, `${tag} size`);
  equal(createHash("sha256").update(data).digest("hex"), pkg.sha256, `${tag} sha256`);
  equal(data.subarray(0, 10).toString("latin1"), "XNXXPATCH\0", `${tag} magic`);
  check(pkg.packageID === pkg.packageID.toUpperCase(), `${tag} package id case`);
  check(["FF MAX", "FF NORMAL"].includes(pkg.scope), `${tag} scope`);
  scopeCount[pkg.scope] += 1;
  bytes += data.length;

  check(Array.isArray(pkg.tags) && pkg.tags.length > 0, `${tag} tags`);
  check(Array.isArray(pkg.targets) && pkg.targets.length > 0, `${tag} targets`);
  nonEmpty(pkg.notes, `${tag} notes`);
  nonEmpty(pkg.collection, `${tag} collection`);

  if (pkg.preview) {
    check(existsSync(path.join(ROOT, "public", pkg.preview)), `${tag} preview missing`);
  }
}

equal(scopeCount["FF MAX"], 4, "FF MAX count");
equal(scopeCount["FF NORMAL"], 13, "FF NORMAL count");
check(Array.isArray(manifest.games) && manifest.games.length === 2, "manifest games");
equal(manifest.schema, 2, "manifest schema");

/* ---------- 3. markup ---------- */

const html = readFileSync(path.join(ROOT, "public/index.html"), "utf8");
check(html.includes('id="cards-max"'), "MAX feed container");
check(html.includes('id="cards-normal"'), "Normal feed container");
check(html.includes('id="count-max"'), "MAX feed count");
check(html.includes('id="count-normal"'), "Normal feed count");
check(!html.includes("data-filter"), "stale tab markup");
check(html.includes('class="dot bad"'), "matrix legend blocked");

/* ---------- 3b. signature + feed ---------- */

const sigPath = path.join(ROOT, "public/patches/manifest.sig");
const pubPath = path.join(ROOT, "public/patches/manifest.pub");
check(existsSync(sigPath), "manifest.sig missing");
check(existsSync(pubPath), "manifest.pub missing");
if (existsSync(sigPath) && existsSync(pubPath)) {
  const { verify: verifyEd25519, createPublicKey } = await import("node:crypto");
  const raw = Buffer.from(readFileSync(pubPath, "utf8").trim(), "base64");
  check(raw.length === 32, "feed public key length");
  const spki = Buffer.concat([
    Buffer.from("302a300506032b6570032100", "hex"),
    raw,
  ]);
  const key = createPublicKey({ key: spki, format: "der", type: "spki" });
  const signature = Buffer.from(readFileSync(sigPath, "utf8").trim(), "base64");
  const bytes = readFileSync(manifestPath);
  const ok = verifyEd25519(null, bytes, key, signature);
  check(ok, "manifest signature");

  const tampered = Buffer.from(bytes);
  tampered[tampered.length - 2] ^= 0x01;
  check(!verifyEd25519(null, tampered, key, signature), "tampered manifest must fail");
}

const worker = readFileSync(path.join(ROOT, "cloudflare/src/index.js"), "utf8");
check(worker.includes('request.method !== "GET" && request.method !== "HEAD"'), "worker method guard");
check(worker.includes("PATCH_NAME.test(name)"), "worker filename guard");
check(worker.includes("access-control-allow-origin"), "worker CORS");
check(worker.includes("x-content-type-options"), "worker nosniff");

/* ---------- 3c. no legacy format ---------- */

const legacyFiles = [
  "public/index.html",
  "public/src/patches.js",
  "public/src/feed.js",
  "public/patches/manifest.json",
  "README.md",
];
for (const file of legacyFiles) {
  const text = readFileSync(path.join(ROOT, file), "utf8");
  check(!text.includes("3105"), `${file} still mentions the old format`);
}

/* ---------- 4. Swift parity ---------- */

const swiftPath = path.join(ROOT, "ios/XNXXLoader/ExploitCompatibility.swift");
const swift = readFileSync(swiftPath, "utf8");
const swiftCase = {
  checkm8: ".checkm8",
  dopamine: ".dopamine",
  kernel: ".kernel",
  bad_query: ".badQuery",
  worse_query: ".worseQuery",
  none: ".none",
};

for (const entry of routes()) {
  check(swift.includes(`range: "${entry.range}"`), `swift range ${entry.id}`);
  check(swift.includes(`chain: "${entry.chain}"`), `swift chain ${entry.id}`);
  check(swift.includes(`id: ${swiftCase[entry.id]}`), `swift id ${entry.id}`);
}
check(swift.includes("version.patch >= 2"), "swift 18.7.2 boundary");
check(swift.includes("version.minor == 3, version.patch == 0"), "swift 27.3.0 boundary");

/* ---------- 5. bundle ---------- */

const bundle = path.join(ROOT, "public/app.js");
check(existsSync(bundle), "app.js missing");
if (existsSync(bundle)) {
  check(statSync(bundle).size > 100_000, "app.js too small");
  try {
    execFileSync(process.execPath, ["--check", bundle], { stdio: "pipe" });
  } catch (error) {
    fails.push(`app.js syntax: ${error.stderr?.toString().trim() ?? error.message}`);
  }
}

/* ---------- 6. sealed containers ---------- */

try {
  const output = execFileSync(process.execPath, [path.join(ROOT, "tools/verify_packages.mjs")], {
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  process.stdout.write(output);
} catch (error) {
  fails.push(`container verification failed\n${error.stdout ?? ""}${error.stderr ?? ""}`);
}

/* ---------- report ---------- */

if (fails.length) {
  console.error(`\n${fails.length} failure(s) of ${checks} checks`);
  for (const failure of fails.slice(0, 40)) console.error(`  - ${failure}`);
  process.exit(1);
}

console.log(`\n${checks} checks passed`);
console.log(`  routes     ${majors().length} majors, ${covered.size} chains, ${formatVersion(latest())} latest`);
console.log(`  packages   ${packages.length} (${scopeCount["FF MAX"]} MAX, ${scopeCount["FF NORMAL"]} NORMAL), ${(bytes / 1024 / 1024).toFixed(2)} MB`);
console.log(`  feeds      cards-max, cards-normal`);
