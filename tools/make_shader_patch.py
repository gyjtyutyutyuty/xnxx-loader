#!/usr/bin/env python3
"""Turn a shader bundle into an XNXXPATCH package for a given target path.

    python tools/make_shader_patch.py <file-or-folder> --name "HOLO NEON"
    python tools/make_shader_patch.py shaders.bundle --name "HOLO NEON" --add

Default target directory:
    Documents/contentcache/Optional/ios/gameassetbundles/

The target must be a file path inside that directory; a directory cannot be
replaced by a patch rule. When the source name carries a download suffix such
as "shaders (5).P0K...", the suffix is dropped for the target name.
"""

from __future__ import annotations

import argparse
import json
import pathlib
import re
import shutil
import subprocess
import sys
import uuid

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import build_patches as bp  # noqa: E402

ROOT = bp.ROOT
SHADER_DIR = "Documents/contentcache/Optional/ios/gameassetbundles"
TARGET_ROOT = SHADER_DIR + "/"


def slugify(value: str) -> str:
    slug = re.sub(r"[^a-z0-9]+", "-", value.lower()).strip("-")
    return slug or "holo-patch"


def normalize_name(name: str) -> str:
    return re.sub(r" \(\d+\)(?=\.|$)", "", name)


def resolve_source(path: pathlib.Path) -> pathlib.Path:
    if path.is_file():
        return path
    if path.is_dir():
        shaders = sorted(p for p in path.iterdir() if p.is_file() and p.name.startswith("shaders"))
        if len(shaders) == 1:
            return shaders[0]
        if not shaders:
            raise SystemExit(f"no shaders* file in {path}")
        raise SystemExit("multiple shader files, pick one:\n  " + "\n  ".join(p.name for p in shaders))
    raise SystemExit(f"not found: {path}")


def resolve_target(value: str, source: pathlib.Path, as_name: str | None) -> str:
    filename = as_name or normalize_name(source.name)
    if not value:
        return TARGET_ROOT + filename
    value = value.replace("\\", "/").strip()
    if value.endswith("/"):
        return value + filename
    if "/" not in value:
        return TARGET_ROOT + value
    return value


def build(source: pathlib.Path, name: str, target: str, bundle: str) -> tuple[pathlib.Path, dict]:
    data = source.read_bytes()
    if not data.startswith(b"UnityFS"):
        raise SystemExit(f"{source.name} is not a UnityFS bundle")

    package_id = uuid.uuid4()
    project = {
        "id": str(package_id).upper(),
        "name": name,
        "createdAt": bp.iso_now(),
        "updatedAt": bp.iso_now(),
        "bundleIdentifiers": [bundle],
        "directories": [
            {"id": str(uuid.uuid4()).upper(), "bundleID": bundle, "relativePath": path}
            for path in bp.HOLO_DIRS
        ],
        "rules": [
            {
                "id": str(uuid.uuid4()),
                "bundleID": bundle,
                "relativePath": target,
                "replacementFilename": target.rsplit("/", 1)[-1],
                "replacementData": data,
            }
        ],
    }
    blob = bp.seal(package_id, project)
    return blob, project


def add_to_manifest(entry: dict) -> None:
    manifest_path = bp.PATCHES / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    packages = [pkg for pkg in manifest["packages"] if pkg["id"] != entry["id"]]
    packages.append(entry)
    manifest["packages"] = packages
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (bp.PATCHES / "manifest.js").write_text(
        "export const MANIFEST = " + json.dumps(manifest, ensure_ascii=False, indent=2) + ";\n",
        encoding="utf-8",
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Build one shader .xpatch package")
    parser.add_argument("input", help="shader bundle file, or a folder containing one")
    parser.add_argument("--name", help="display name, default: file stem")
    parser.add_argument("--slug", help="file id, default: slug of the name")
    parser.add_argument("--target", default="", help=f"file path or directory; default {TARGET_ROOT}<name>")
    parser.add_argument("--as", dest="as_name", help="target filename, overrides the source name")
    parser.add_argument("--bundle", default=bp.NORMAL_BUNDLE, help=f"bundle id, default {bp.NORMAL_BUNDLE}")
    parser.add_argument("--out", default=str(bp.PATCHES), help="output directory")
    parser.add_argument("--preview", help="preview image to copy into public/assets/holo")
    parser.add_argument("--add", action="store_true", help="append to manifest and re-sign")
    args = parser.parse_args()

    source = resolve_source(pathlib.Path(args.input).expanduser().resolve())
    name = args.name or normalize_name(source.name)
    slug = args.slug or slugify(name)
    target = resolve_target(args.target, source, args.as_name)

    if not target.startswith(TARGET_ROOT):
        raise SystemExit(f"target must stay inside {TARGET_ROOT}")
    if target.endswith("/"):
        raise SystemExit("target must be a file path, not a directory")

    blob, project = build(source, name, target, args.bundle)

    out = pathlib.Path(args.out).expanduser().resolve()
    out.mkdir(parents=True, exist_ok=True)
    target_path = out / f"{slug}.xpatch"
    target_path.write_bytes(blob)
    info = bp.verify(target_path)

    preview_value = None
    if args.preview:
        preview_src = pathlib.Path(args.preview).expanduser().resolve()
        bp.HOLO_ART.mkdir(parents=True, exist_ok=True)
        preview_name = f"{slug}{preview_src.suffix.lower()}"
        shutil.copyfile(preview_src, bp.HOLO_ART / preview_name)
        preview_value = f"assets/holo/{preview_name}"

    entry = {
        "id": slug,
        "collection": "HOLO · FF MAX",
        "name": name,
        "scope": "FF NORMAL" if args.bundle == bp.NORMAL_BUNDLE else "FF MAX",
        "file": target_path.name,
        "size": target_path.stat().st_size,
        "sha256": bp.sha256(blob),
        "targets": ["Arma"],
        "tags": ["visual", "holo", "shaders"],
        "notes": f"Shader bundle reemplaza {target}.",
        "keyMode": "embedded",
        "preview": preview_value,
        "packageID": info["packageID"],
    }

    print(f"package  {target_path}")
    print(f"id       {info['packageID']}")
    print(f"target   {project['rules'][0]['relativePath']}")
    print(f"size     {target_path.stat().st_size:,} bytes")
    print(f"sha256   {entry['sha256']}")

    if args.add:
        add_to_manifest(entry)
        print("manifest updated")
        if (ROOT / "tools/sign_manifest.mjs").exists():
            subprocess.run(["node", "tools/sign_manifest.mjs"], cwd=ROOT, check=False)
        print("next     npm run build")


if __name__ == "__main__":
    main()
