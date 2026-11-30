#!/usr/bin/env node
/**
 * Signs public/patches/manifest.json with an Ed25519 key and embeds the
 * public half in index.html so the deck can reject a tampered feed.
 *
 *   node tools/sign_manifest.mjs            # create key on first run
 *   node tools/sign_manifest.mjs --rotate   # new keypair
 *
 * Private key: tools/keys/feed-ed25519.pem (gitignored)
 * Outputs:     public/patches/manifest.sig, public/patches/manifest.pub
 */

import {
  createPrivateKey,
  createPublicKey,
  generateKeyPairSync,
  sign,
} from "node:crypto";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const KEY_DIR = path.join(ROOT, "tools/keys");
const KEY_FILE = path.join(KEY_DIR, "feed-ed25519.pem");
const MANIFEST = path.join(ROOT, "public/patches/manifest.json");
const SIG = path.join(ROOT, "public/patches/manifest.sig");
const PUB = path.join(ROOT, "public/patches/manifest.pub");
const INDEX = path.join(ROOT, "public/index.html");
const rotate = process.argv.includes("--rotate");

mkdirSync(KEY_DIR, { recursive: true });

let privateKey;
if (!existsSync(KEY_FILE) || rotate) {
  const pair = generateKeyPairSync("ed25519");
  privateKey = pair.privateKey;
  writeFileSync(KEY_FILE, privateKey.export({ type: "pkcs8", format: "pem" }), { mode: 0o600 });
  console.log(rotate ? "rotated keypair" : "created keypair");
} else {
  privateKey = createPrivateKey(readFileSync(KEY_FILE, "utf8"));
}

const publicDer = createPublicKey(privateKey).export({ type: "spki", format: "der" });
const rawPublic = publicDer.subarray(publicDer.length - 32);
const publicB64 = rawPublic.toString("base64");

const manifestBytes = readFileSync(MANIFEST);
const signature = sign(null, manifestBytes, privateKey).toString("base64");

writeFileSync(SIG, signature + "\n");
writeFileSync(PUB, publicB64 + "\n");

const html = readFileSync(INDEX, "utf8");
const keyPattern = /(<meta name="xnxx-feed-key" content=")[^"]*(")/;
if (!keyPattern.test(html)) {
  console.warn("warning: xnxx-feed-key meta tag not found in index.html");
} else {
  const next = html.replace(keyPattern, `$1${publicB64}$2`);
  if (next !== html) writeFileSync(INDEX, next);
}

console.log(`signed   ${path.relative(ROOT, MANIFEST)} (${manifestBytes.length} bytes)`);
console.log(`public   ${publicB64}`);
console.log(`signature ${signature.slice(0, 24)}…`);
