# XNXX LOADER

Native iOS patch deck and matching web deck. The iOS app is SwiftUI with **Patches**, **Session**, **Device** and **Routes** tabs. The browser deck keeps the rotating Heidi GLB, three photo backdrops, a sandbox route for every build from iOS 12 to 27.3, and seventeen sealed `XNXXPATCH` packages for Free Fire MAX and Free Fire Normal.

![Desktop](docs/preview-desktop.png)
![Mobile](docs/preview-mobile.png)

The deck is plain HTML, CSS and ES modules, bundled into one `public/app.js` with esbuild. Three.js is vendored under `public/vendor` for reference; the bundle imports the `three` package from `node_modules`. There is no runtime dependency and no framework.

## Run

```bash
npm install        # first time only: esbuild + three
npm run dev        # builds public/app.js, serves http://localhost:5173
```

`npm run dev` starts `tools/serve.mjs`, a zero-dependency static server with the right MIME types for `.glb` and `.xpatch`. Opening `public/index.html` through `file://` will not work: the bundle and the model need HTTP.

`npm run build` only regenerates `public/app.js`. Run it after editing anything under `public/src/`.

## What is inside

| Path | Purpose |
|---|---|
| `public/index.html` | Deck shell |
| `public/app.js` | Generated bundle (three + app) |
| `public/src/scene.js` | Three.js stage: GLB load, auto-rotate, drag, wheel zoom, neon rig, dust |
| `public/src/compat.js` | iOS 12 → 27.3 route table and resolver |
| `public/src/patches.js` | Manifest-driven cards, arm/verify/restore session, downloads, SHA copy |
| `public/src/feed.js` | Remote feed: origin guard, Ed25519 manifest check, package URLs |
| `public/src/main.js` | Wiring, version pickers, background rotation, toasts |
| `public/assets/heidi/Heidi.glb` | 59 MB model, embedded texture |
| `public/assets/bg/` | Three backdrops, crossfaded every 7.6 s |
| `public/patches/` | Seventeen `.xpatch` packages + `manifest.json` / `manifest.js` |
| `tools/build_patches.py` | Rebuilds the patch library from the source zips |
| `tools/sources/normal/` | Eight FF Normal containers (original + `antena fix` exports) |
| `tools/verify.mjs` | Exploit-table walk, manifest, signature, markup and Swift parity checks |
| `tools/verify_packages.mjs` | Opens every sealed container: AAD, bundle IDs, per-rule digests |
| `tools/sign_manifest.mjs` | Ed25519 signing, public key embedded in the page |
| `cloudflare/` | Worker feed + R2 upload script |
| `tools/build_web.mjs` | esbuild bundle step |
| `tools/serve.mjs` | Static server |
| `ios/` | Native SwiftUI app: Patches, Session, Device, Routes |

## Sandbox routes

| iOS | Chain | Sandbox | Status |
|---|---|---|---|
| 12.0 – 14.8.1 | checkm8 + unc0ver | kernel rw · AMFI bypass | legacy |
| 15.0 – 16.7.10 | Dopamine / palera1n | kernel rw · launchd grant | legacy |
| 17.0 – 18.7.x | kexploit_opa334 + sandbox_escape | kernel task · container grant | verified |
| 26.0 – 26.6.x | bad_query | MCM sandbox grant | verified |
| 26.7 – 27.3 | worse_query | App Group sandbox grant | verified |
| 27.4 + | no local chain | — | read-only |

`18.7.2` and later are marked unverified on device. `27.3.0` build `24C5037i` is marked experimental. The resolver lives in one place per platform: `public/src/compat.js` and `ios/XNXXLoader/ExploitCompatibility.swift`. Keep them in sync when the table changes.

## Patch format

Every package is an `XNXXPATCH` container with an `.xpatch` extension:

```
magic  b"XNXXPATCH\0"
body   binary plist envelope {
         schemaVersion: 2,
         packageID: UUID,
         isPasswordProtected: false,
         publicContentKey: 32 bytes,
         keyFingerprint: sha256(key),
         encryptedPayload: nonce(12) + AES-256-GCM(payload),
         keyMode: "embedded"
       }
AAD    "XNXXPATCH/v2/payload/<PACKAGE-UUID>"
```

The payload is a binary plist with `project` (bundle IDs, directories, rules) and `replacementDigests`.

All 17 packages are re-sealed from source containers under `tools/sources/`; each build assigns a fresh package UUID, the right bundle ID and a fresh content key. The eight FF Normal antenna packages and the five hologram packages carry `com.dts.freefireth`; the four MAX antenna packages carry `com.dts.freefiremax`. Set `HOLO_BUNDLE=com.dts.freefiremax` before `npm run patches` to build the hologram set for MAX instead. The hologram payload replaces

```
Documents/contentcache/Optional/ios/gameassetbundles/shaders.P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D
```

Rebuild after changing sources:

```bash
npm run patches
npm run build
```

The first command re-seals the containers and rewrites `manifest.json` / `manifest.js`; the second rebuilds `public/app.js` so the bundle picks up the new manifest. The script verifies every generated container (AAD, package ID, per-rule SHA-256) before writing the manifest.

## Shader patches

One shader bundle in, one `.xpatch` out, targeting the game's shader directory:

```bash
python tools/make_shader_patch.py "shaders (5).P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D" --name "HOLO NEON"
```

Defaults:
- target `Documents/contentcache/Optional/ios/gameassetbundles/<filename>`
- download suffixes such as ` (5)` are dropped from the target name
- bundle `com.dts.freefireth`, directories created down to `gameassetbundles`

Options: `--as <filename>` to force the target name, `--target <path>` for a different file inside that directory, `--bundle com.dts.freefiremax` for the MAX app, `--preview <image>` to copy art into `public/assets/holo`, `--out <dir>`.

`--add` appends the package to the manifest, re-signs it and prints the rebuild step:

```bash
python tools/make_shader_patch.py "shaders (5).P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D" --name "HOLO NEON" --preview art.png --add
npm run build
```

A rule replaces a file, not a directory: the target is always the bundle file inside `Documents/contentcache/Optional/ios/gameassetbundles/`.

## Patch session

The Arm switch is the activation path. Before a card changes state the deck fetches the `.xpatch`, compares the byte count with the manifest, computes SHA-256 with WebCrypto and only then stores the package id in `localStorage` under `xnxx.loader.active.v1`. A failed check leaves the card unarmed and shows the reason in the toast. Restore clears the set and repaints every card.

The session bar above the feeds shows the armed count, the verified byte total and a meter. On the iOS side `PatchSession.swift` runs the same size + SHA-256 check with CryptoKit and persists the set in `UserDefaults` under the same key. The web and native surfaces do not share storage; they share the rule.

## Motion

Pointer light follows the cursor across panels and cards; cards tilt up to 5° and lift on hover, buttons ripple from the press point, and armed cards run a conic comet ring. The camera drifts with the pointer, the model breathes, the aurora layer rotates behind the photos, and a 4.5% film grain sits over the whole deck.

All of it is guarded: `prefers-reduced-motion` kills the animations, and coarse pointers get no tilt or spotlight. Nothing runs on a timer that can outlive the page.

## Two feeds

The library holds two independent scrolling feeds, one per game: `FF MAX` (4 antenna) and `FF NORMAL` (8 antenna + 5 hologram). Each feed has its own count, scroll position and fade edge. Cards are rendered per scope, so a package never appears in the wrong lane.

## Remote feed

The deck can pull the manifest and packages from a Cloudflare Worker instead of its own bundle. Set the feed origin and the Ed25519 public key in `public/index.html`:

```html
<meta name="xnxx-feed" content="https://xnxx-patch-feed.<account>.workers.dev" />
<meta name="xnxx-feed-key" content="<base64 raw public key>" />
```

`npm run sign` signs `manifest.json` and writes the key into the tag. On load the deck fetches `manifest.json`, verifies the signature over the exact bytes, then arms packages from `<feed>/patches/<file>`. A bad signature, a non-https origin, a timeout or a 404 drops back to the bundled manifest and the footer reads `feed · local`. A verified feed reads `feed · live · signed`.

The worker and upload steps live in `cloudflare/` (`npm run feed:upload`). The private key stays in `tools/keys/` and is gitignored.

## Security

- Content-Security-Policy: `script-src 'self'`, `object-src 'none'`, `base-uri 'none'`, `form-action 'none'`; connections limited to self, blob, and the feed hosts.
- Manifest signature: Ed25519 over the served bytes, verified with WebCrypto before any package ID is trusted.
- Packages: size and SHA-256 checked on every arm; the manifest is the source of the expected digest.
- Feed origin: https only (http allowed on loopback for local testing), credentials omitted, no referrer.
- Worker: GET/HEAD only, `^[a-z0-9][a-z0-9-]*\.xpatch$` filename guard, origin allowlist, nosniff, HSTS, frame deny, no directory listing.
- No `innerHTML` from manifest data; every field is written with `textContent`.

## Verify

```bash
npm run verify
```

Walks every selectable iOS build (12.0 through 27.4, every minor and patch), asserts the resolved chain, boundary states (18.7.2 unverified, 27.3.0 experimental, 27.4 read-only), round-trips every matrix row, checks the manifest against the files on disk, verifies the Ed25519 signature, opens all 17 sealed containers with AES-256-GCM and the AAD, and compares the Swift route table against the JS one. 7732 checks.

`.github/workflows/verify.yml` runs the same two commands on every push. Private repositories need Actions minutes on the account; until then the workflow has no runner and fails immediately, while `npm run verify` stays green locally.

## iOS app

`ios/` is an XcodeGen project. The target is native SwiftUI, not a WebView: four tabs (`Patches`, `Session`, `Device`, `Routes`), a patch library decoded from the bundled manifest, a CryptoKit-verified stage/restore session, device information and the route matrix. No `public/app.js`, `Heidi.glb` or photo backdrop is copied into the app.

```bash
bash ios/stage-resources.sh
cd ios
xcodegen generate
open XNXXLoader.xcodeproj
```

`stage-resources.sh` copies `public/patches/` and the hologram previews into `ios/XNXXLoader/Resources/` (generated, gitignored). Staging a package verifies its byte count and SHA-256 against the manifest before it enters the session; the session reads and verifies the bundled Ed25519 manifest itself, and re-checks every persisted id against the current signed manifest and bytes at launch. Restore removes a package. The app is iOS 16.0+.

`SandboxRouter` still returns a fail-closed `NullSandboxAccess`: the app reports the selected route and the container it would need, but never claims a write. The writer is a separate signed capability. CI runs an XCUITest that stages a package, terminates and relaunches the app, restores it, and walks all four tabs, and rejects any IPA that contains a web tree or WebKit symbols.

## Notes

- The model is 59 MB. First paint is instant; the model appears when the GLB finishes parsing.
- The backdrop is toggled from the eye button in the header. The choice is not persisted.
- `Space` resumes auto-rotate after a drag.
- The deck never writes to a game container. The Swift side exposes the route and a `SandboxAccess` protocol; the writer is a separate integration point, not part of this UI.
