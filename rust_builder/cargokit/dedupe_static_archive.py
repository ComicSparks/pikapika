#!/usr/bin/env python3
"""Drop exact-duplicate members from a Mach-O static archive.

pyke's prebuilt libonnxruntime.a ships identical copies of several .o files
(notably onnx-ml.pb.cc.o). rustc bundles that archive into the Flutter
staticlib; Xcode then -force_load's it and the linker reports hundreds of
duplicate symbols.

Same-basename objects that differ in content are kept (renamed uniquely so
`ar` can store them). Only byte-identical payloads are removed.
"""

from __future__ import annotations

import hashlib
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


def _parse_ar(path: Path) -> list[tuple[str, bytes]]:
    members: list[tuple[str, bytes]] = []
    with path.open("rb") as f:
        magic = f.read(8)
        if magic != b"!<arch>\n":
            raise SystemExit(f"{path}: not a static archive (magic={magic!r})")
        while True:
            hdr = f.read(60)
            if len(hdr) < 60:
                break
            rawname = hdr[0:16].decode("ascii")
            size = int(hdr[48:58].strip())
            data = f.read(size)
            if size % 2:
                f.read(1)
            if rawname.startswith("#1/"):
                nlen = int(rawname[3:].strip())
                name = data[:nlen].split(b"\0", 1)[0].decode("ascii", "replace")
                payload = data[nlen:]
            else:
                name = rawname.strip().rstrip("/")
                payload = data
            members.append((name, payload))
    return members


def _dedupe_thin_archive(archive: Path) -> tuple[int, int]:
    members = _parse_ar(archive)
    seen: set[bytes] = set()
    kept: list[tuple[str, bytes]] = []
    skipped = 0
    for name, payload in members:
        if name.startswith("__.SYMDEF"):
            skipped += 1
            continue
        digest = hashlib.sha256(payload).digest()
        if digest in seen:
            skipped += 1
            continue
        seen.add(digest)
        kept.append((name, payload))

    if skipped == 0:
        return len(members), 0

    with tempfile.TemporaryDirectory(prefix="dedupe_ar_") as tmp:
        tmp_path = Path(tmp)
        disk_names: list[str] = []
        name_counts: dict[str, int] = {}
        for name, payload in kept:
            base = name.replace("/", "_")
            count = name_counts.get(base, 0)
            name_counts[base] = count + 1
            if count == 0:
                disk = base
            else:
                stem, ext = os.path.splitext(base)
                disk = f"{stem}.{count}{ext or '.o'}"
            (tmp_path / disk).write_bytes(payload)
            disk_names.append(disk)

        out_tmp = tmp_path / "out.a"
        # Batch to stay under ARG_MAX on older runners.
        batch = 200
        for i in range(0, len(disk_names), batch):
            chunk = disk_names[i : i + batch]
            if i == 0:
                subprocess.check_call(["ar", "-crs", str(out_tmp), *chunk], cwd=tmp_path)
            else:
                subprocess.check_call(["ar", "-r", str(out_tmp), *chunk], cwd=tmp_path)
        subprocess.check_call(["ranlib", str(out_tmp)])
        shutil.move(str(out_tmp), str(archive))

    return len(members), skipped


def _fat_archs(path: Path) -> list[str] | None:
    """Return arch list only for real fat binaries. Thin archives must not use -thin."""
    try:
        info = subprocess.check_output(
            ["lipo", "-info", str(path)], text=True, stderr=subprocess.STDOUT
        ).strip()
    except subprocess.CalledProcessError:
        return None
    # Non-fat: "Non-fat file: ... is architecture: arm64"
    # Fat:     "Architectures in the fat file: ... are: arm64 x86_64"
    if "Non-fat file" in info or "fat file" not in info:
        return None
    try:
        out = subprocess.check_output(["lipo", "-archs", str(path)], text=True).strip()
    except subprocess.CalledProcessError:
        return None
    archs = out.split()
    return archs or None


def dedupe_archive(archive: Path) -> None:
    archs = _fat_archs(archive)
    if archs is None:
        # Plain / thin ar archive (cargo output before lipo): dedupe in place.
        before, skipped = _dedupe_thin_archive(archive)
        if skipped:
            print(f"dedupe_static_archive: {archive.name}: removed {skipped}/{before} duplicate members")
        else:
            print(f"dedupe_static_archive: {archive.name}: no exact duplicates")
        return

    with tempfile.TemporaryDirectory(prefix="dedupe_lipo_") as tmp:
        thins: list[Path] = []
        total_skipped = 0
        for arch in archs:
            thin = Path(tmp) / f"{arch}.a"
            subprocess.check_call(["lipo", str(archive), "-thin", arch, "-output", str(thin)])
            before, skipped = _dedupe_thin_archive(thin)
            total_skipped += skipped
            if skipped:
                print(
                    f"dedupe_static_archive: {archive.name} ({arch}): "
                    f"removed {skipped}/{before} duplicate members"
                )
            thins.append(thin)
        subprocess.check_call(["lipo", "-create", *[str(t) for t in thins], "-output", str(archive)])
        if total_skipped == 0:
            print(f"dedupe_static_archive: {archive.name}: no exact duplicates")


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print(f"usage: {argv[0]} <static-archive.a>", file=sys.stderr)
        return 2
    archive = Path(argv[1])
    if not archive.is_file():
        print(f"dedupe_static_archive: missing {archive}", file=sys.stderr)
        return 1
    dedupe_archive(archive)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
