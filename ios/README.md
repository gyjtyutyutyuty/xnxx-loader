# XNXX Loader — iOS shell

A `WKWebView` wrapper around the deck. The web tree is served over a custom URL scheme (`xnxx-loader://app/`) so `fetch`, ES modules and the 59 MB GLB behave exactly as they do over HTTP. `loadFileURL` is not used: WebKit blocks the manifest and model fetches on `file://`.

## Build

From the repo root:

```bash
npm run build
```

Then copy the web tree into the target:

```bash
rm -rf ios/XNXXLoader/Web
cp -R public ios/XNXXLoader/Web
```

PowerShell:

```powershell
Remove-Item -Recurse -Force ios\XNXXLoader\Web -ErrorAction SilentlyContinue
Copy-Item -Recurse public ios\XNXXLoader\Web
```

Generate and open:

```bash
cd ios
xcodegen generate
open XNXXLoader.xcodeproj
```

Set a development team in **Signing & Capabilities**, pick an iOS 16.0+ device or simulator, run.

`XNXXLoader.entitlements` already carries the App Group `group.dev.xnxx.loader`, and `project.yml` sets `CODE_SIGN_ENTITLEMENTS` to it. worse_query reaches other containers through the app's group container, so whatever signs the build has to keep that entitlement (wildcard profiles cannot).

## Files

| File | Purpose |
|---|---|
| `XNXXLoader/App.swift` | SwiftUI entry |
| `XNXXLoader/WebShell.swift` | `WKWebView` + `BundleSchemeHandler` |
| `XNXXLoader/ExploitCompatibility.swift` | iOS 12 → 27.3 route table, mirrors `public/src/compat.js` |
| `XNXXLoader/SandboxAccess.swift` | `SandboxAccess` protocol, fail-closed `NullSandboxAccess`, preflight text |
| `XNXXLoader/PatchLibrary.swift` | Decodes `Web/patches/manifest.json`, resolves package URLs |
| `XNXXLoader/PatchSession.swift` | Size + SHA-256 verification, arm/restore state in `UserDefaults` |
| `XNXXLoader/XNXXLoader.entitlements` | App Group entitlement the worse_query chain needs |
| `XNXXLoader/Info.plist` | Bundle metadata, landscape + portrait, no ATS exceptions |

## Route table

The native resolver returns the same six routes as the web deck:

- 12.0–14.8.1 · checkm8 + unc0ver
- 15.0–16.7.10 · Dopamine / palera1n
- 17.0–18.7.x · kexploit_opa334 + sandbox_escape (18.7.2+ unverified)
- 26.0–26.6.x · bad_query
- 26.7–27.3 · worse_query (27.3.0 build 24C5037i experimental)
- 27.3 beta 2 (24C5049d)+ · no local chain

Apple patched worse_query in 27.3 beta 2 (build `24C5049d`), so `resolve(_:build:)` takes the build number with the version: at or past that build the resolver returns the read-only route, even though the version is still 27.3. `resolve(_:)` without a build keeps the version-only answer the deck shows.

`SandboxRouter.access(for:)` selects the backend and returns `NullSandboxAccess`, which throws `notIntegrated`.
The writer is a separate, signed capability; the kernel primitives live in the Xiter access sources, not in this viewer. This keeps the deck honest: it never reports a container write it did not perform.

## Notes

- The bundle is ~75 MB because of `Heidi.glb`.
- The scheme handler serves from `Bundle.main.resourceURL/Web`; keep the folder reference in `project.yml`.
- `ITSAppUsesNonExemptEncryption` is `false`; the shell makes no network calls.
