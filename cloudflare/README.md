# Patch feed (Cloudflare Worker + R2)

The deck can load the manifest and every `.xpatch` from a Cloudflare Worker instead of its own bundle. The bundled manifest stays as the offline fallback.

## Layout

| Path | Purpose |
|---|---|
| `src/index.js` | Worker: manifest, signature, public key, packages |
| `wrangler.toml` | R2 binding `BUCKET`, origin allowlist |
| `upload.mjs` | Pushes `public/patches/` into the bucket |

## Deploy

```bash
npx wrangler login
npx wrangler r2 bucket create xnxx-patches
node tools/sign_manifest.mjs
node cloudflare/upload.mjs --bucket xnxx-patches
npx wrangler deploy --config cloudflare/wrangler.toml
```

`wrangler deploy` prints the feed origin, for example `https://xnxx-patch-feed.<account>.workers.dev`.

## Point the app at it

Edit the two meta tags in `public/index.html`:

```html
<meta name="xnxx-feed" content="https://xnxx-patch-feed.<account>.workers.dev" />
<meta name="xnxx-feed-key" content="<base64 public key from manifest.pub>" />
```

`tools/sign_manifest.mjs` writes the public key into the second tag automatically. Without a key the app refuses a remote manifest and keeps the bundled one; with a key it verifies Ed25519 over the exact manifest bytes before using any package ID.

For a custom domain add a route in `wrangler.toml` and put the same origin in `ALLOWED_ORIGINS`. Add the deck's own origin there too if it is not `localhost:5173`.

## Routes

| Route | Cache | Notes |
|---|---|---|
| `GET /health` | no-store | `{ ok: true }` |
| `GET /manifest.json` | revalidate | ETag from R2 |
| `GET /manifest.sig` | revalidate | Ed25519 signature, base64 |
| `GET /manifest.pub` | revalidate | raw public key, base64 |
| `GET /patches/<name>.xpatch` | 300 s | `Range`, `HEAD`, ETag, attachment |

## Guards

- `GET` and `HEAD` only; everything else returns 405.
- Package names must match `^[a-z0-9][a-z0-9-]*\.xpatch$`; no traversal, no nesting.
- CORS echoes only origins listed in `ALLOWED_ORIGINS`; no wildcard.
- `nosniff`, `no-referrer`, HSTS, `X-Frame-Options: DENY`.
- The manifest is signed; the worker never holds the private key.
- Packages are still checked by size and SHA-256 in the app before arming.

## Rotate the key

```bash
node tools/sign_manifest.mjs --rotate
node cloudflare/upload.mjs --bucket xnxx-patches
npx wrangler deploy --config cloudflare/wrangler.toml
```

The new public key is embedded in `index.html`; rebuild the web bundle and re-copy it into `ios/XNXXLoader/Web`.

## Local test

`tools/serve.mjs` aliases `/feed/*` to the local patch directory, so this works without a deploy:

```js
localStorage.setItem("xnxx.feed.v1", "http://localhost:5173/feed");
location.reload();
```

The feed tag in the library footer reads `feed · live · signed`.
