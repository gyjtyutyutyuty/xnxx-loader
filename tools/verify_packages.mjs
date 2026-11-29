#!/usr/bin/env node
/**
 * Opens every sealed container listed in the manifest and proves the
 * envelope, the AAD, the payload plist, the bundle IDs and the per-rule
 * digests. Read-only.
 *
 *   node tools/verify_packages.mjs
 */

import { createDecipheriv, createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const MAGIC = Buffer.from("XNXXPATCH\0", "latin1");
const fails = [];
let checks = 0;

function check(ok, message) {
  checks += 1;
  if (!ok) fails.push(message);
}

/* ---------- minimal binary plist reader ---------- */

function readPlist(buffer) {
  if (buffer.subarray(0, 8).toString("latin1") !== "bplist00") {
    throw new Error("not a binary plist");
  }
  const trailer = buffer.subarray(buffer.length - 32);
  const offsetSize = trailer[6];
  const refSize = trailer[7];
  const count = Number(trailer.readBigUInt64BE(8));
  const top = Number(trailer.readBigUInt64BE(16));
  const tableStart = Number(trailer.readBigUInt64BE(24));

  const offsets = [];
  for (let i = 0; i < count; i += 1) {
    offsets.push(Number(readBig(buffer, tableStart + i * offsetSize, offsetSize)));
  }

  const cache = new Map();

  function readBig(buf, at, size) {
    let value = 0n;
    for (let i = 0; i < size; i += 1) value = (value << 8n) | BigInt(buf[at + i]);
    return value;
  }

  function readLength(buf, at, low) {
    if (low !== 0xf) return { length: low, next: at + 1 };
    const marker = buf[at + 1];
    if ((marker & 0xf0) !== 0x10) throw new Error("bad length marker");
    const size = 1 << (marker & 0x0f);
    return { length: Number(readBig(buf, at + 2, size)), next: at + 2 + size };
  }

  function parseObject(index) {
    if (cache.has(index)) return cache.get(index);
    const at = offsets[index];
    const marker = buffer[at];
    const kind = marker >> 4;
    const low = marker & 0x0f;
    let value;

    switch (kind) {
      case 0x0:
        value = low === 0x08 ? false : low === 0x09 ? true : null;
        break;
      case 0x1: {
        const size = 1 << low;
        value = Number(readBig(buffer, at + 1, size));
        break;
      }
      case 0x2: {
        const size = 1 << low;
        value = size === 4 ? buffer.readFloatBE(at + 1) : buffer.readDoubleBE(at + 1);
        break;
      }
      case 0x3:
        value = new Date(978307200000 + buffer.readDoubleBE(at + 1) * 1000);
        break;
      case 0x4:
      case 0x5:
      case 0x6: {
        const { length, next } = readLength(buffer, at, low);
        if (kind === 0x4) value = Buffer.from(buffer.subarray(next, next + length));
        else if (kind === 0x5) value = buffer.subarray(next, next + length).toString("latin1");
        else {
          const chars = Buffer.from(buffer.subarray(next, next + length * 2));
          chars.swap16();
          value = chars.toString("utf16le");
        }
        break;
      }
      case 0x8: {
        const size = low + 1;
        value = Number(readBig(buffer, at + 1, size));
        break;
      }
      case 0xa:
      case 0xc: {
        const { length, next } = readLength(buffer, at, low);
        value = [];
        cache.set(index, value);
        for (let i = 0; i < length; i += 1) {
          value.push(parseObject(Number(readBig(buffer, next + i * refSize, refSize))));
        }
        return value;
      }
      case 0xd: {
        const { length, next } = readLength(buffer, at, low);
        value = {};
        cache.set(index, value);
        for (let i = 0; i < length; i += 1) {
          const key = parseObject(Number(readBig(buffer, next + i * refSize, refSize)));
          const val = parseObject(Number(readBig(buffer, next + (length + i) * refSize, refSize)));
          value[key] = val;
        }
        return value;
      }
      default:
        throw new Error(`unsupported marker 0x${marker.toString(16)}`);
    }

    cache.set(index, value);
    return value;
  }

  return parseObject(top);
}

/* ---------- container checks ---------- */

const manifest = JSON.parse(readFileSync(path.join(ROOT, "public/patches/manifest.json"), "utf8"));
const bundles = {
  "FF MAX": "com.dts.freefiremax",
  "FF NORMAL": "com.dts.freefireth",
};

for (const pkg of manifest.packages) {
  const tag = pkg.id;
  const blob = readFileSync(path.join(ROOT, "public/patches", pkg.file));
  check(blob.subarray(0, 10).equals(MAGIC), `${tag}: magic`);

  let envelope;
  try {
    envelope = readPlist(blob.subarray(10));
  } catch (error) {
    fails.push(`${tag}: envelope plist: ${error.message}`);
    continue;
  }

  check(envelope.schemaVersion === 2, `${tag}: schema`);
  check(envelope.packageID === pkg.packageID, `${tag}: package id matches manifest`);
  check(envelope.isPasswordProtected === false, `${tag}: password flag`);
  check(
    envelope.keyMode === undefined || envelope.keyMode === "embedded",
    `${tag}: key mode`
  );

  const key = envelope.publicContentKey;
  check(Buffer.isBuffer(key) && key.length === 32, `${tag}: content key`);
  check(
    Buffer.isBuffer(envelope.keyFingerprint) &&
      envelope.keyFingerprint.equals(createHash("sha256").update(key).digest()),
    `${tag}: key fingerprint`
  );

  const sealed = envelope.encryptedPayload;
  check(Buffer.isBuffer(sealed) && sealed.length > 28, `${tag}: sealed payload`);
  if (!Buffer.isBuffer(sealed) || sealed.length <= 28) continue;

  const nonce = sealed.subarray(0, 12);
  const tagBytes = sealed.subarray(sealed.length - 16);
  const body = sealed.subarray(12, sealed.length - 16);
  const aad = Buffer.from(`XNXXPATCH/v${envelope.schemaVersion}/payload/${envelope.packageID}`);

  let plain;
  try {
    const decipher = createDecipheriv("aes-256-gcm", key, nonce);
    decipher.setAAD(aad);
    decipher.setAuthTag(tagBytes);
    plain = Buffer.concat([decipher.update(body), decipher.final()]);
  } catch (error) {
    fails.push(`${tag}: AAD decrypt: ${error.message}`);
    continue;
  }

  let payload;
  try {
    payload = readPlist(plain);
  } catch (error) {
    fails.push(`${tag}: payload plist: ${error.message}`);
    continue;
  }

  const project = payload.project;
  check(Boolean(project), `${tag}: project`);
  if (!project) continue;

  const expected = bundles[pkg.scope];
  check(
    Array.isArray(project.bundleIdentifiers) && project.bundleIdentifiers.includes(expected),
    `${tag}: bundle ${expected}`
  );
  check(Array.isArray(project.rules) && project.rules.length > 0, `${tag}: rules`);
  check(project.id === pkg.packageID, `${tag}: project id`);

  for (const rule of project.rules ?? []) {
    check(typeof rule.relativePath === "string" && rule.relativePath.length > 0, `${tag}: rule path`);
    check(Buffer.isBuffer(rule.replacementData) && rule.replacementData.length > 0, `${tag}: rule data`);
    check(typeof rule.replacementFilename === "string" && rule.replacementFilename.length > 0, `${tag}: rule name`);
  }

  const digests = payload.replacementDigests;
  check(Boolean(digests), `${tag}: digests`);
  if (digests) {
    const ruleIds = new Set((project.rules ?? []).map((rule) => rule.id));
    for (const rule of project.rules ?? []) {
      const digest = digests[rule.id];
      check(Buffer.isBuffer(digest), `${tag}: digest present`);
      if (Buffer.isBuffer(digest)) {
        check(digest.equals(createHash("sha256").update(rule.replacementData).digest()), `${tag}: digest value`);
      }
    }
    for (const id of Object.keys(digests)) check(ruleIds.has(id), `${tag}: stray digest`);
  }
}

if (fails.length) {
  console.error(`${fails.length} failure(s) of ${checks} container checks`);
  for (const failure of fails.slice(0, 40)) console.error(`  - ${failure}`);
  process.exit(1);
}

console.log(`containers  ${manifest.packages.length} sealed packages opened, ${checks} checks`);
