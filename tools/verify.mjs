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
import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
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
equal(minorsFor(12).at(-1), 5, "iOS 12 covers 12.5");
equal(resolve({ major: 12, minor: 5, patch: 7 }).id, "checkm8", "12.5.7 route");
equal(latest().major, 27, "latest major");
equal(latest().minor, 3, "latest minor");

/* ---------- 2. manifest ---------- */

const manifestPath = path.join(ROOT, "public/patches/manifest.json");
const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
const packages = manifest.packages ?? [];

/* The twelve antenna packages are the fixed product set. The five holograms
   are shipped too, but make_shader_patch.py --add may extend the library, so
   extra entries are allowed as long as every package passes the loop below. */
const ANTENNA = [
  ["ffmx-pecho-antena", "FF MAX"],
  ["ffmx-head-antena", "FF MAX"],
  ["ffmx-drag-antena", "FF MAX"],
  ["ffmx-neck-antena", "FF MAX"],
  ["ffn-pecho", "FF NORMAL"],
  ["ffn-cuello", "FF NORMAL"],
  ["ffn-drag", "FF NORMAL"],
  ["ffn-balas", "FF NORMAL"],
  ["ffn-pecho-fix", "FF NORMAL"],
  ["ffn-cuello-fix", "FF NORMAL"],
  ["ffn-drag-fix", "FF NORMAL"],
  ["ffn-balas-fix", "FF NORMAL"],
];
const HOLOGRAMS = ["holo-calavera", "holo-fuego", "holo-halowen", "holo-sangre", "holo-verde"];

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

const byId = new Map(packages.map((pkg) => [pkg.id, pkg]));
for (const [id, scope] of ANTENNA) {
  check(byId.get(id)?.scope === scope, `${id} present in ${scope}`);
}

/* HOLO_BUNDLE=com.dts.freefiremax moves every hologram to FF MAX, so the
   scope is required to be uniform rather than fixed to FF NORMAL. */
const holos = packages.filter((pkg) => HOLOGRAMS.includes(pkg.id));
equal(holos.length, HOLOGRAMS.length, "hologram count");
equal(new Set(holos.map((pkg) => pkg.scope)).size, 1, "hologram scope");
check(packages.length >= ANTENNA.length + HOLOGRAMS.length, "package count");

check(Array.isArray(manifest.games) && manifest.games.length === 2, "manifest games");
equal(manifest.schema, 2, "manifest schema");

const bundleManifestPath = path.join(ROOT, "public/patches/manifest.js");
let bundledManifest = null;
if (existsSync(bundleManifestPath)) {
  try {
    bundledManifest = JSON.parse(
      readFileSync(bundleManifestPath, "utf8")
        .replace(/^export const MANIFEST = /, "")
        .replace(/;\s*$/, "")
    );
  } catch {
    /* reported below */
  }
}
check(
  bundledManifest !== null && JSON.stringify(bundledManifest) === JSON.stringify(manifest),
  "manifest.js matches manifest.json"
);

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

  const embedded = /<meta name="xnxx-feed-key" content="([^"]*)"/.exec(html)?.[1];
  equal(embedded, readFileSync(pubPath, "utf8").trim(), "embedded feed key matches manifest.pub");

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

/* ---------- 4b. native app ---------- */

const nativeRoot = path.join(ROOT, "ios/XNXXLoader");
const appSwift = readFileSync(path.join(nativeRoot, "App.swift"), "utf8");
check(appSwift.includes("RootView()"), "native app launches RootView");
check(!existsSync(path.join(nativeRoot, "WebShell.swift")), "WKWebView shell removed");

const rootViewSwift = readFileSync(path.join(nativeRoot, "RootView.swift"), "utf8");
check(rootViewSwift.includes("TabView("), "native TabView");
check((rootViewSwift.match(/\.tabItem/g) ?? []).length === 4, "native tab count");
for (const tab of ["patches", "session", "device", "routes"]) {
  check(rootViewSwift.includes(`DeckTab.${tab}`), `native tab ${tab}`);
}

const nativeSwiftFiles = readdirSync(nativeRoot).filter((name) => name.endsWith(".swift"));
const nativeSource = nativeSwiftFiles
  .map((name) => readFileSync(path.join(nativeRoot, name), "utf8"))
  .join("\n");
check(!nativeSource.includes("import WebKit"), "native target has no WebKit");
check(!nativeSource.includes("WKWebView"), "native target has no WKWebView");

const patchLibrarySwift = readFileSync(path.join(nativeRoot, "PatchLibrary.swift"), "utf8");
check(!patchLibrarySwift.includes("Web/patches"), "native library uses bundled patches");
check(patchLibrarySwift.includes("Curve25519.Signing"), "native manifest signature check");
check(patchLibrarySwift.includes("static func verifyPackage"), "native package verifier");

const patchSessionSwift = readFileSync(path.join(nativeRoot, "PatchSession.swift"), "utf8");
check(patchSessionSwift.includes("PatchLibrary.verifySignature"), "native session verifies the manifest itself");
check(!patchSessionSwift.includes("signature: ManifestSignature"), "staging takes no caller-supplied signature");
check(patchSessionSwift.includes("func reconcile"), "native launch revalidation");
check(patchSessionSwift.includes("func restore("), "native per-package restore");
check(patchSessionSwift.includes("func restoreAll"), "native restore all");

const selfTestSwift = readFileSync(path.join(nativeRoot, "SelfTest.swift"), "utf8");
check(selfTestSwift.includes("report.routeChecks = routeChecks.count"), "native route boundary checks");
check(selfTestSwift.includes("tampered[0] ^= 0xFF"), "native tampered-manifest check");
check(selfTestSwift.includes("stale.reconcile()"), "native reconcile self-test");

const deckUITests = readFileSync(
  path.join(ROOT, "ios/XNXXLoaderUITests/DeckUITests.swift"),
  "utf8"
);
check(deckUITests.includes("app.terminate()"), "native relaunch persistence test");
check(deckUITests.includes("Restore PECHO ANTENA"), "native stage/restore UI test");

for (const file of ["DeckBackdrop.swift", "HeidiModel.swift", "HeidiStageView.swift"]) {
  check(existsSync(path.join(nativeRoot, file)), `native ${file}`);
}
const heidiModelSwift = readFileSync(path.join(nativeRoot, "HeidiModel.swift"), "utf8");
check(heidiModelSwift.includes("SCNGeometrySource"), "native GLB to SceneKit geometry");
check(heidiModelSwift.includes("0x46546C67"), "native GLB magic check");
check(heidiModelSwift.includes("Heidi.glb"), "native GLB path");
const heidiStageSwift = readFileSync(path.join(nativeRoot, "HeidiStageView.swift"), "utf8");
check(heidiStageSwift.includes("SCNView"), "native SceneKit stage");
check(deckUITests.includes("-skipModel"), "native UI test skips 3D for hit testing");

const stageScript = readFileSync(path.join(ROOT, "ios/stage-resources.sh"), "utf8");
check(stageScript.includes("assets/heidi"), "native GLB resource staging");
check(stageScript.includes("assets/bg"), "native backdrop resource staging");

const projectYml = readFileSync(path.join(ROOT, "ios/project.yml"), "utf8");
check(projectYml.includes("XNXXLoader/Resources/patches"), "native patch resources");
check(projectYml.includes("XNXXLoader/Resources/assets"), "native preview resources");
check(!projectYml.includes("XNXXLoader/Web"), "web tree not in native target");
check(projectYml.includes("bundle.ui-testing"), "native UI test target");
check(existsSync(path.join(ROOT, "ios/stage-resources.sh")), "native resource stage script");
check(existsSync(path.join(ROOT, "ios/XNXXLoaderUITests/DeckUITests.swift")), "native UI test file");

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
  const source = readFileSync(bundle, "utf8");
  const stale = packages.filter((pkg) => !source.includes(pkg.sha256)).map((pkg) => pkg.id);
  check(stale.length === 0, `app.js is stale, run npm run build (missing ${stale.join(", ")})`);
  if (existsSync(bundleManifestPath)) {
    const manifestDigest = createHash("sha256")
      .update(readFileSync(bundleManifestPath))
      .digest("hex");
    check(
      source.includes(`xnxx-manifest-digest: ${manifestDigest}`),
      "app.js is stale, run npm run build (manifest digest mismatch)"
    );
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
  console.log(`  native     4 tabs, ${nativeSwiftFiles.length} Swift files, no WebKit`);
  console.log(`  feeds      cards-max, cards-normal`);
