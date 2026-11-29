const META_FEED = document.querySelector('meta[name="xnxx-feed"]')?.content?.trim() ?? "";
const META_KEY = document.querySelector('meta[name="xnxx-feed-key"]')?.content?.trim() ?? "";
const OVERRIDE_KEY = "xnxx.feed.v1";

const state = {
  base: "",
  signed: false,
  mode: "local",
  reason: "",
};

/** Only https origins, plus http on loopback for local development. */
function validBase(value) {
  if (!value) return "";
  let url;
  try {
    url = new URL(value);
  } catch {
    return "";
  }
  if (url.protocol === "https:") return url.origin + url.pathname.replace(/\/+$/, "");
  if (url.protocol === "http:" && ["localhost", "127.0.0.1", "[::1]"].includes(url.hostname)) {
    return url.origin + url.pathname.replace(/\/+$/, "");
  }
  return "";
}

function configuredBase() {
  try {
    const override = window.localStorage.getItem(OVERRIDE_KEY);
    if (override) {
      const base = validBase(override);
      if (base) return base;
    }
  } catch {
    /* storage blocked: fall through to the meta tag */
  }
  return validBase(META_FEED);
}

export function feedBase() {
  return state.base || configuredBase();
}

export function patchHref(file) {
  const base = feedBase();
  return base ? `${base}/patches/${encodeURIComponent(file)}` : `patches/${file}`;
}

export function feedInfo() {
  return { ...state };
}

function decodeBase64(value) {
  const binary = atob(value.replace(/\s+/g, ""));
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

async function verifySignature(manifestBytes, signatureB64) {
  if (!META_KEY) return false;
  const subtle = globalThis.crypto?.subtle;
  if (!subtle) return false;
  try {
    const key = await subtle.importKey(
      "raw",
      decodeBase64(META_KEY),
      { name: "Ed25519" },
      false,
      ["verify"]
    );
    return await subtle.verify(
      { name: "Ed25519" },
      key,
      decodeBase64(signatureB64),
      manifestBytes
    );
  } catch {
    return false;
  }
}

/**
 * Pulls the remote manifest and verifies its Ed25519 signature over the
 * exact bytes served. Returns null when there is no feed configured or the
 * feed cannot be trusted, so the caller keeps the bundled manifest.
 */
export async function loadFeed({ timeoutMs = 4500 } = {}) {
  const base = configuredBase();
  if (!base) {
    state.base = "";
    state.mode = "local";
    state.signed = false;
    state.reason = "no feed configured";
    return null;
  }

  const controller = new AbortController();
  const timer = window.setTimeout(() => controller.abort(), timeoutMs);

  try {
    const response = await fetch(`${base}/manifest.json`, {
      cache: "no-store",
      signal: controller.signal,
      credentials: "omit",
      referrerPolicy: "no-referrer",
    });
    if (!response.ok) throw new Error(`manifest HTTP ${response.status}`);

    const bytes = new Uint8Array(await response.arrayBuffer());
    const manifest = JSON.parse(new TextDecoder().decode(bytes));

    if (!Array.isArray(manifest.packages) || !manifest.packages.length) {
      throw new Error("manifest has no packages");
    }

    let signed = false;
    if (META_KEY) {
      const sigResponse = await fetch(`${base}/manifest.sig`, {
        cache: "no-store",
        signal: controller.signal,
        credentials: "omit",
        referrerPolicy: "no-referrer",
      });
      if (!sigResponse.ok) throw new Error(`signature HTTP ${sigResponse.status}`);
      signed = await verifySignature(bytes, (await sigResponse.text()).trim());
      if (!signed) throw new Error("manifest signature rejected");
    }

    state.base = base;
    state.mode = "live";
    state.signed = signed;
    state.reason = "";
    return { manifest, base, signed };
  } catch (error) {
    state.base = "";
    state.mode = "local";
    state.signed = false;
    state.reason = error.name === "AbortError" ? "feed timeout" : error.message;
    return null;
  } finally {
    window.clearTimeout(timer);
  }
}
