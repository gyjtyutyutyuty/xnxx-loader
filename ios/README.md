# XNXX Loader — native iOS app

SwiftUI app with four tabs: **Patches**, **Session**, **Device** and **Routes**. There is no `WKWebView` and no web tree in the app. Packages, manifest, signature and previews are bundled as native resources.

## Build

From the repo root, stage the resources and generate the project:

```bash
bash ios/stage-resources.sh
cd ios
xcodegen generate
open XNXXLoader.xcodeproj
```

Set a development team in **Signing & Capabilities**, pick an iOS 16.0+ device or simulator, run.

`stage-resources.sh` copies `public/patches/` (manifest, signature, public key and the seventeen `.xpatch` files) and `public/assets/holo/` into `ios/XNXXLoader/Resources/`. That folder is generated and gitignored, so re-run the script after changing the patch library or its signature. `npm run build` is only needed for the browser deck; the native app does not use `public/app.js`.

## Tabs

| Tab | Contents |
|---|---|
| Patches | 17 sealed packages, scope filters, previews, stage/restore, SHA copy, share |
| Session | Staged packages, verified byte total, per-package restore, restore all |
| Device | Device name, model identifier, iOS build, screen, CPU/RAM/storage, thermal, battery, manifest signature, preflight |
| Routes | All six sandbox chains, current route highlighted, status legend |

Staging a package reads it from the bundle, compares its byte count with the manifest, computes SHA-256 with CryptoKit and only then adds its ID to the session. The session itself verifies the bundled Ed25519 manifest (`manifest.pub` over `manifest.json`) before every stage, so a caller cannot supply a trusted signature. The set is persisted in `UserDefaults` under `xnxx.loader.active.v1`; at launch every persisted ID is re-checked against the current signed manifest and package bytes, and a package removed or replaced by an app update is dropped. Restore removes one package; Restore all clears the set.

## Files

| File | Purpose |
|---|---|
| `XNXXLoader/App.swift` | SwiftUI entry |
| `XNXXLoader/RootView.swift` | Native four-tab shell, header and toast |
| `XNXXLoader/PatchesView.swift` | Patch library, filters and session summary |
| `XNXXLoader/PatchCard.swift` | Package card, SHA actions and stage/restore button |
| `XNXXLoader/SessionView.swift` | Staged session and restore-all flow |
| `XNXXLoader/DeviceView.swift` | Native device and manifest information |
| `XNXXLoader/RoutesView.swift` | Sandbox route matrix |
| `XNXXLoader/DeckStore.swift` | Manifest store, Ed25519 state, preview thumbnails |
| `XNXXLoader/DeckSupport.swift` | Toasts, byte formatting and haptics |
| `XNXXLoader/DeckTheme.swift` | Colors, background and button styles |
| `XNXXLoader/Components.swift` | Shared panels, pills, thumbnails and route cards |
| `XNXXLoader/DeviceInfo.swift` | `UIDevice`, screen, hardware, storage and app metadata |
| `XNXXLoader/PatchLibrary.swift` | Native manifest decode, package/preview URLs, signature check |
| `XNXXLoader/PatchSession.swift` | Manifest trust, size + SHA-256 verification, launch revalidation, stage/restore state in `UserDefaults` |
| `XNXXLoader/SelfTest.swift` | DEBUG-only runtime stage/restore, persistence, launch revalidation, manifest-tamper and route-boundary checks used by CI |
| `XNXXLoaderUITests/DeckUITests.swift` | XCUITest stage, terminated-app relaunch, restore and four-tab navigation |
| `XNXXLoader/ExploitCompatibility.swift` | iOS 12 → 27.4+ route table, mirrors `public/src/compat.js` |
| `XNXXLoader/SandboxAccess.swift` | `SandboxAccess` protocol, fail-closed `NullSandboxAccess`, preflight text |
| `XNXXLoader/Info.plist` | Bundle metadata, dark interface, landscape + portrait, no ATS exceptions |

## Route table

The native resolver returns the same six routes as the web deck:

- 12.0–14.8.1 · checkm8 + unc0ver
- 15.0–16.7.10 · Dopamine / palera1n
- 17.0–18.7.x · kexploit_opa334 + sandbox_escape (18.7.2+ unverified)
- 26.0–26.6.x · bad_query
- 26.7–27.3 · worse_query (27.3.0 experimental)
- 27.4+ · no local chain

`SandboxRouter.access(for:)` selects the backend and returns `NullSandboxAccess`, which throws `notIntegrated`. The writer is a separate, signed capability; the kernel primitives live in the Xiter access sources, not in this viewer. This keeps the deck honest: it never reports a container write it did not perform.

## Notes

- The native bundle is ~14 MB: 7.6 MB of patch packages and 5.2 MB of previews. The 59 MB `Heidi.glb` and the web bundle stay in the browser deck.
- `Resources/patches` and `Resources/assets` are folder references in `project.yml`; keep them so `Bundle.resourceURL/patches/...` and `assets/holo/...` resolve.
- `ITSAppUsesNonExemptEncryption` is `false`; the app makes no network calls and reads only bundled resources.
- Staging a package holds it in the app session. The app does not write to a game container; that is a separate signed capability behind `SandboxAccess`.
- CI builds the device IPA, runs the XCUITest stage/restore and tab flow, runs the runtime self-test (persistence, launch revalidation, manifest tampering, package bytes and route boundaries), asserts the IPA has no web tree or WebKit symbols, and captures screenshots of all four tabs.
