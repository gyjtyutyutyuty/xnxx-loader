/**
 * XNXX Loader patch feed.
 *
 * Serves the signed manifest and the sealed .xpatch packages from R2.
 *
 *   GET /health
 *   GET /manifest.json
 *   GET /manifest.sig
 *   GET /manifest.pub
 *   GET /patches/<slug>.xpatch
 *
 * Security: GET/HEAD only, strict filename regex, origin allowlist, no
 * directory listing, nosniff, HSTS, no-referrer, ETag revalidation. The
 * manifest is signed with Ed25519; the worker only stores the signature.
 */

const PATCH_NAME = /^[a-z0-9][a-z0-9-]*\.xpatch$/;
const IMMUTABLE = "public, max-age=300, must-revalidate";
const NO_CACHE = "no-cache, max-age=0, must-revalidate";

function corsHeaders(request, env) {
  const origin = request.headers.get("origin") ?? "";
  const allowed = (env.ALLOWED_ORIGINS ?? "")
    .split(",")
    .map((value) => value.trim())
    .filter(Boolean);
  const headers = { vary: "origin" };
  if (origin && allowed.includes(origin)) {
    headers["access-control-allow-origin"] = origin;
    headers["access-control-expose-headers"] = "etag, content-length, content-range";
  }
  return headers;
}

function baseHeaders(request, env) {
  return {
    "x-content-type-options": "nosniff",
    "referrer-policy": "no-referrer",
    "strict-transport-security": "max-age=31536000; includeSubDomains",
    "x-frame-options": "DENY",
    "cross-origin-resource-policy": "cross-origin",
    ...corsHeaders(request, env),
  };
}

function json(body, status, request, env) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...baseHeaders(request, env),
      "content-type": "application/json; charset=utf-8",
      "cache-control": NO_CACHE,
    },
  });
}

function notFound(request, env) {
  return json({ error: "not_found" }, 404, request, env);
}

async function serveObject(request, env, key, options) {
  const range = request.headers.get("range") ?? undefined;
  const object = await env.BUCKET.get(key, range ? { range: request.headers } : undefined);
  if (!object) return notFound(request, env);

  const headers = {
    ...baseHeaders(request, env),
    "content-type": options.contentType,
    "cache-control": options.cacheControl,
    etag: object.httpEtag,
    "last-modified": object.uploaded?.toUTCString() ?? new Date().toUTCString(),
    "accept-ranges": "bytes",
  };
  if (options.disposition) {
    headers["content-disposition"] = `attachment; filename="${options.disposition}"`;
  }
  if (range && object.range) {
    const start = object.range.offset ?? 0;
    const length = object.range.length ?? object.size - start;
    headers["content-range"] = `bytes ${start}-${start + length - 1}/${object.size}`;
    headers["content-length"] = String(length);
    return new Response(request.method === "HEAD" ? null : object.body, { status: 206, headers });
  }

  const etag = headers.etag;
  if (etag && request.headers.get("if-none-match") === etag) {
    return new Response(null, { status: 304, headers });
  }

  headers["content-length"] = String(object.size);
  return new Response(request.method === "HEAD" ? null : object.body, { status: 200, headers });
}

export default {
  async fetch(request, env) {
    if (request.method !== "GET" && request.method !== "HEAD") {
      return json({ error: "method_not_allowed" }, 405, request, env);
    }

    const url = new URL(request.url);
    const pathname = decodeURIComponent(url.pathname);

    if (pathname === "/health") {
      return json({ ok: true, feed: "xnxx-patches" }, 200, request, env);
    }

    if (pathname === "/manifest.json") {
      return serveObject(request, env, "manifest.json", {
        contentType: "application/json; charset=utf-8",
        cacheControl: NO_CACHE,
      });
    }

    if (pathname === "/manifest.sig") {
      return serveObject(request, env, "manifest.sig", {
        contentType: "text/plain; charset=utf-8",
        cacheControl: NO_CACHE,
      });
    }

    if (pathname === "/manifest.pub") {
      return serveObject(request, env, "manifest.pub", {
        contentType: "text/plain; charset=utf-8",
        cacheControl: NO_CACHE,
      });
    }

    if (pathname.startsWith("/patches/")) {
      const name = pathname.slice("/patches/".length);
      if (!PATCH_NAME.test(name)) return notFound(request, env);
      return serveObject(request, env, `patches/${name}`, {
        contentType: "application/octet-stream",
        cacheControl: IMMUTABLE,
        disposition: name,
      });
    }

    return notFound(request, env);
  },
};
