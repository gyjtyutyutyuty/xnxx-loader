#!/usr/bin/env python3
"""Build the patch library served by the XNXX Loader deck.

Sources:
  - tools/sources/max/*.xsrc (FF MAX antenna set)
  - tools/sources/normal/*.xsrc (FF Normal antenna set + fix set)
  - HOLOGRAMAS/ (UnityFS shader bundles + preview art)

Output:
  public/patches/*.xpatch
  public/patches/manifest.json
  public/assets/holo/*.png|jpg

Envelope:
  magic b"XNXXPATCH\\0" + binary plist {
      schemaVersion, packageID, isPasswordProtected,
      publicContentKey, keyFingerprint, encryptedPayload, keyMode
  }
  payload = binary plist, AES-256-GCM sealed with
  AAD "XNXXPATCH/v<schema>/payload/<PACKAGE-UUID>".
"""

from __future__ import annotations

import datetime as dt
import hashlib
import json
import os
import pathlib
import plistlib
import shutil
import uuid

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

ROOT = pathlib.Path(__file__).resolve().parent.parent
PATCHES = ROOT / "public" / "patches"
HOLO_ART = ROOT / "public" / "assets" / "holo"
DOWNLOADS = pathlib.Path(os.path.expanduser("~")) / "Downloads"
HOLO_ROOT = pathlib.Path(
    os.environ.get("HOLO_ROOT", DOWNLOADS / "HOLOGRAMAS" / "HOLOGRAMAS")
)

MAGIC = b"XNXXPATCH\x00"
SCHEMA = 2
BUNDLE_ID = "com.dts.freefiremax"
NORMAL_BUNDLE = "com.dts.freefireth"
HOLO_BUNDLE = os.environ.get("HOLO_BUNDLE", NORMAL_BUNDLE)
MAX_SRC = ROOT / "tools" / "sources" / "max"
NORMAL_SRC = ROOT / "tools" / "sources" / "normal"
NORMAL_DIRS = ["Documents", "Documents/contentcache"]
SHADER_TARGET = (
    "Documents/contentcache/Optional/ios/gameassetbundles/"
    "shaders.P0K3UG2TfecMBhWMMV~2Fu8ReudIk~3D"
)
HOLO_DIRS = [
    "Documents",
    "Documents/contentcache",
    "Documents/contentcache/Optional",
    "Documents/contentcache/Optional/ios",
    "Documents/contentcache/Optional/ios/gameassetbundles",
]

ANTENNA = [
    ("PECHO ANTENA", "ffmx-pecho-antena", "pecho.xsrc"),
    ("HEAD ANTENA", "ffmx-head-antena", "head.xsrc"),
    ("DRAG ANTENA", "ffmx-drag-antena", "drag.xsrc"),
    ("NECK ANTENA", "ffmx-neck-antena", "neck.xsrc"),
]

NORMAL = [
    {
        "slug": "ffn-pecho",
        "name": "PECHO",
        "source": "pecho.xsrc",
        "collection": "ANTENA · FF NORMAL",
        "tags": ["visual", "antena", "normal"],
        "notes": "Set normal. Reemplaza el assetindexer de contentcache.",
    },
    {
        "slug": "ffn-cuello",
        "name": "CUELLO",
        "source": "cuello.xsrc",
        "collection": "ANTENA · FF NORMAL",
        "tags": ["visual", "antena", "normal"],
        "notes": "Set normal. Reemplaza el assetindexer de contentcache.",
    },
    {
        "slug": "ffn-drag",
        "name": "DRAG",
        "source": "drag.xsrc",
        "collection": "ANTENA · FF NORMAL",
        "tags": ["visual", "antena", "normal"],
        "notes": "Set normal. Reemplaza el assetindexer de contentcache.",
    },
    {
        "slug": "ffn-balas",
        "name": "BALAS MÁGICAS",
        "source": "balas-magicas.xsrc",
        "collection": "ANTENA · FF NORMAL",
        "tags": ["visual", "antena", "normal"],
        "notes": "Set normal. Reemplaza el assetindexer de contentcache.",
    },
    {
        "slug": "ffn-pecho-fix",
        "name": "PECHO FIX",
        "source": "pecho-fix.xsrc",
        "collection": "FIX · FF NORMAL",
        "tags": ["visual", "antena", "normal", "fix"],
        "notes": "Versión fix del set normal. Re-sellada con ID propio.",
    },
    {
        "slug": "ffn-cuello-fix",
        "name": "CUELLO FIX",
        "source": "cuello-fix.xsrc",
        "collection": "FIX · FF NORMAL",
        "tags": ["visual", "antena", "normal", "fix"],
        "notes": "Versión fix del set normal. Re-sellada con ID propio.",
    },
    {
        "slug": "ffn-drag-fix",
        "name": "DRAG FIX",
        "source": "drag-fix.xsrc",
        "collection": "FIX · FF NORMAL",
        "tags": ["visual", "antena", "normal", "fix"],
        "notes": "Versión fix del set normal. Re-sellada con ID propio.",
    },
    {
        "slug": "ffn-balas-fix",
        "name": "BALAS FIX",
        "source": "balas-magicas-fix.xsrc",
        "collection": "FIX · FF NORMAL",
        "tags": ["visual", "antena", "normal", "fix"],
        "notes": "Versión fix del set normal. Re-sellada con ID propio.",
    },
]

HOLOS = [
    {
        "slug": "holo-calavera",
        "name": "HOLO CALAVERA",
        "folder": "HOLO CALAVERA",
        "preview": "Rifle fantástico angular con calaveras blancas.png",
        "notes": "Rifle de calaveras. Reemplaza el bundle de shaders Optional.",
    },
    {
        "slug": "holo-fuego",
        "name": "HOLO FUEGO",
        "folder": "HOLO FUEGO",
        "preview": "Rifle dragón dorado de fantasía.png",
        "notes": "Dragón dorado. Reemplaza el bundle de shaders Optional.",
    },
    {
        "slug": "holo-halowen",
        "name": "HOLO HALOWEN",
        "folder": "HOLO HALOWEN",
        "preview": "Rifle fantástico de Halloween con calabazas.png",
        "notes": "Calabazas de Halloween. Reemplaza el bundle de shaders Optional.",
    },
    {
        "slug": "holo-sangre",
        "name": "HOLO SANGRE",
        "folder": "HOLO SANGRE",
        "preview": "photo_2026-10-21_07-10-06.jpg",
        "notes": "Set sangre. Reemplaza el bundle de shaders Optional.",
    },
    {
        "slug": "holo-verde",
        "name": "HOLO VERDE",
        "folder": "HOLO VERDE",
        "preview": "Arma futurista de hielo y neón.png",
        "notes": "Hielo y neón. Reemplaza el bundle de shaders Optional.",
    },
]


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def iso_now() -> str:
    return dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d %H:%M:%S.%f")


def seal(package_id: uuid.UUID, project: dict) -> bytes:
    key = os.urandom(32)
    payload = {
        "project": project,
        "replacementDigests": {
            rule["id"]: hashlib.sha256(rule["replacementData"]).digest()
            for rule in project["rules"]
        },
    }
    plain = plistlib.dumps(payload, fmt=plistlib.FMT_BINARY, sort_keys=False)
    nonce = os.urandom(12)
    aad = f"XNXXPATCH/v{SCHEMA}/payload/{str(package_id).upper()}".encode()
    sealed = nonce + AESGCM(key).encrypt(nonce, plain, aad)
    envelope = {
        "schemaVersion": SCHEMA,
        "packageID": str(package_id).upper(),
        "isPasswordProtected": False,
        "publicContentKey": key,
        "keyFingerprint": hashlib.sha256(key).digest(),
        "encryptedPayload": sealed,
        "keyMode": "embedded",
    }
    return MAGIC + plistlib.dumps(envelope, fmt=plistlib.FMT_BINARY, sort_keys=False)


def verify(path: pathlib.Path) -> dict:
    data = path.read_bytes()
    assert data.startswith(MAGIC), path.name
    env = plistlib.loads(data[len(MAGIC):])
    key = env["publicContentKey"]
    package = str(env["packageID"])
    sealed = env["encryptedPayload"]
    aad = f"XNXXPATCH/v{env['schemaVersion']}/payload/{package}".encode()
    plain = AESGCM(key).decrypt(sealed[:12], sealed[12:], aad)
    payload = plistlib.loads(plain)
    assert payload["project"]["id"] == package
    for rule in payload["project"]["rules"]:
        digest = payload["replacementDigests"][rule["id"]]
        assert hashlib.sha256(rule["replacementData"]).digest() == digest
    return {
        "packageID": package,
        "name": payload["project"]["name"],
        "rules": len(payload["project"]["rules"]),
        "payloadBytes": sum(len(r["replacementData"]) for r in payload["project"]["rules"]),
    }


def open_project(path: pathlib.Path) -> dict:
    data = path.read_bytes()
    assert data.startswith(MAGIC), path.name
    envelope = plistlib.loads(data[len(MAGIC):])
    key = envelope["publicContentKey"]
    version = envelope["schemaVersion"]
    package = str(envelope["packageID"])
    sealed = envelope["encryptedPayload"]
    for aad in (
        f"XNXXPATCH/v{version}/payload/{package}",
        f"XNXXPATCH/v{version}/payload/{package.lower()}",
    ):
        try:
            return plistlib.loads(
                AESGCM(key).decrypt(sealed[:12], sealed[12:], aad.encode())
            )
        except Exception:
            continue
    raise ValueError(f"cannot open {path}")


def reseal(source: pathlib.Path, name: str, bundle: str) -> tuple[bytes, dict]:
    payload = open_project(source)
    project = dict(payload["project"])
    package_id = uuid.uuid4()
    project["id"] = str(package_id).upper()
    project["name"] = name
    project["createdAt"] = iso_now()
    project["updatedAt"] = iso_now()
    project["bundleIdentifiers"] = [bundle]
    project["directories"] = [
        {"id": str(uuid.uuid4()).upper(), "bundleID": bundle, "relativePath": path}
        for path in NORMAL_DIRS
    ]
    for rule in project["rules"]:
        rule["bundleID"] = bundle
    return seal(package_id, project), project


def build_antenna() -> list[dict]:
    entries = []
    for label, slug, source_name in ANTENNA:
        blob, _ = reseal(MAX_SRC / source_name, label, BUNDLE_ID)
        target = PATCHES / f"{slug}.xpatch"
        target.write_bytes(blob)
        info = verify(target)
        entries.append(
            {
                "id": slug,
                "collection": "ANTENA · FF MAX",
                "name": label,
                "scope": "FF MAX",
                "file": target.name,
                "size": target.stat().st_size,
                "sha256": sha256(blob),
                "targets": ["Personaje"],
                "tags": ["visual", "antena"],
                "notes": "Contenedor re-sellado. Payload, AAD y digest por regla verificados.",
                "keyMode": "embedded",
                "preview": None,
                "packageID": info["packageID"],
            }
        )
        print(f"antenna {slug:22s} {target.stat().st_size:>7} bytes  {info['packageID']}")
    return entries


def build_normal() -> list[dict]:
    entries = []
    for item in NORMAL:
        blob, _ = reseal(NORMAL_SRC / item["source"], item["name"], NORMAL_BUNDLE)
        target = PATCHES / f"{item['slug']}.xpatch"
        target.write_bytes(blob)
        info = verify(target)
        entries.append(
            {
                "id": item["slug"],
                "collection": item["collection"],
                "name": item["name"],
                "scope": "FF NORMAL",
                "file": target.name,
                "size": target.stat().st_size,
                "sha256": sha256(blob),
                "targets": ["Personaje"],
                "tags": item["tags"],
                "notes": item["notes"],
                "keyMode": "embedded",
                "preview": None,
                "packageID": info["packageID"],
            }
        )
        print(f"normal  {item['slug']:22s} {target.stat().st_size:>7} bytes  {info['packageID']}")
    return entries


def build_holos() -> list[dict]:
    entries = []
    for holo in HOLOS:
        folder = HOLO_ROOT / holo["folder"]
        shaders = sorted(folder.glob("shaders*"))
        assert shaders, folder
        bundle = shaders[0].read_bytes()
        assert bundle.startswith(b"UnityFS"), shaders[0].name

        preview_src = folder / holo["preview"]
        ext = preview_src.suffix.lower()
        preview_name = f"{holo['slug']}{ext}"
        shutil.copyfile(preview_src, HOLO_ART / preview_name)

        package_id = uuid.uuid4()
        rule_id = str(uuid.uuid4())
        project = {
            "id": str(package_id).upper(),
            "name": holo["name"],
            "createdAt": iso_now(),
            "updatedAt": iso_now(),
            "bundleIdentifiers": [HOLO_BUNDLE],
            "directories": [
                {"id": str(uuid.uuid4()).upper(), "bundleID": HOLO_BUNDLE, "relativePath": p}
                for p in HOLO_DIRS
            ],
            "rules": [
                {
                    "id": rule_id,
                    "bundleID": HOLO_BUNDLE,
                    "relativePath": SHADER_TARGET,
                    "replacementFilename": SHADER_TARGET.rsplit("/", 1)[-1],
                    "replacementData": bundle,
                }
            ],
        }
        blob = seal(package_id, project)
        target = PATCHES / f"{holo['slug']}.xpatch"
        target.write_bytes(blob)
        info = verify(target)
        entries.append(
            {
                "id": holo["slug"],
                "collection": "HOLO · FF MAX",
                "name": holo["name"],
                "scope": "FF NORMAL" if HOLO_BUNDLE == NORMAL_BUNDLE else "FF MAX",
                "file": target.name,
                "size": target.stat().st_size,
                "sha256": sha256(blob),
                "targets": ["Arma"],
                "tags": ["visual", "holo", "shaders"],
                "notes": holo["notes"],
                "keyMode": "embedded",
                "preview": f"assets/holo/{preview_name}",
                "packageID": info["packageID"],
            }
        )
        print(f"holo    {holo['slug']:22s} {target.stat().st_size:>7} bytes  {info['packageID']}")
    return entries


def main() -> None:
    PATCHES.mkdir(parents=True, exist_ok=True)
    HOLO_ART.mkdir(parents=True, exist_ok=True)
    for old in PATCHES.glob("*.xpatch"):
        old.unlink()

    entries = build_antenna() + build_normal() + build_holos()
    manifest = {
        "generated": dt.date.today().isoformat(),
        "format": "XNXXPATCH",
        "schema": SCHEMA,
        "game": "Free Fire",
        "games": ["FF MAX", "FF NORMAL"],
        "bundle": BUNDLE_ID,
        "bundles": [BUNDLE_ID, NORMAL_BUNDLE],
        "packages": entries,
    }
    (PATCHES / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n"
    )
    (PATCHES / "manifest.js").write_text(
        "export const MANIFEST = "
        + json.dumps(manifest, ensure_ascii=False, indent=2)
        + ";\n",
        encoding="utf-8",
        newline="\n",
    )
    total = sum(e["size"] for e in entries)
    print(f"\n{len(entries)} packages, {total:,} bytes, manifest written")


if __name__ == "__main__":
    main()
