"""Optimize runtime asset and .godot/imported build size for mobile release.

Actions performed idempotently:
1. Recursively remove all legacy bruised_*/battered_* PNGs and .png.import sidecars across
   assets/characters/** plus unreferenced assets/characters/hero_iron/ (never anim/iron/).
2. Single-pass shrink 512px character clip sprite sheets under assets/characters/**/anim/ down to
   --cell-size (default 320px, multiple of 32) using premultiplied LANCZOS resampling + low-alpha
   haze cleanup, updating anim.json frame_size. Never modifies assets/tiles/.
3. Run Godot --headless --import so all PNG assets have .png.import sidecars.
4. Configure ALL assets/**/*.png.import:
   - Basis Universal (compress/mode=4, compress/high_quality=false, compress/lossy_quality=0.65)
     for assets/characters/**/anim/**/*.png.import and assets/fx/combat/anim/**/*.png.import.
   - Lossy WebP (compress/mode=1, compress/lossy_quality=0.80) for all other assets/**/*.png.import.
5. Rebuild .godot/imported cleanly from scratch, verify docs/.gdignore, and report exact bytes/MiB.
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import shutil
import stat
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Iterable

import numpy as np
from PIL import Image

DEFAULT_GODOT = r"C:\Users\locn0\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"


def _is_reparse_or_link(path: Path) -> bool:
    """True for symlinks, Windows directory junctions, or reparse points."""
    if not path.exists() and not path.is_symlink():
        return False
    if path.is_symlink():
        return True
    try:
        st = os.lstat(path)
        reparse_flag = getattr(stat, "FILE_ATTRIBUTE_REPARSE_POINT", 0x0400)
        return bool(getattr(st, "st_file_attributes", 0) & reparse_flag)
    except OSError:
        return False


def _remove_imported_dir(imported_dir: Path) -> None:
    """Safely remove .godot/imported whether it is a junction or a real folder."""
    if not imported_dir.exists() and not imported_dir.is_symlink():
        return
    if _is_reparse_or_link(imported_dir):
        if os.name == "nt":
            subprocess.run(["cmd", "/c", "rmdir", str(imported_dir)], check=True)
        else:
            imported_dir.unlink()
        return
    shutil.rmtree(imported_dir)


def _has_runtime_ref(root: Path, needle: str) -> bool:
    """Search scripts/, scenes/, data/, tests/ for string references."""
    for folder in ("scripts", "scenes", "data", "tests"):
        base = root / folder
        if not base.exists():
            continue
        for p in base.rglob("*"):
            if p.is_file():
                try:
                    if needle in p.read_text(encoding="utf-8", errors="ignore"):
                        return True
                except OSError:
                    continue
    return False


def _clean_legacy_character_assets(root: Path) -> tuple[int, bool]:
    """Delete legacy bruised_*/battered_* PNGs/.import across assets/characters/** and hero_iron."""
    chars_dir = root / "assets" / "characters"
    removed_files = 0
    if chars_dir.exists():
        for p in sorted(chars_dir.rglob("*")):
            if not p.is_file():
                continue
            name = p.name
            if (name.startswith("bruised_") or name.startswith("battered_")) and (
                name.endswith(".png") or name.endswith(".png.import")
            ):
                p.unlink()
                removed_files += 1

    hero_iron = chars_dir / "hero_iron"
    removed_iron = False
    if hero_iron.exists():
        if _has_runtime_ref(root, "hero_iron"):
            raise RuntimeError("Refusing to delete assets/characters/hero_iron: runtime/test reference found.")
        shutil.rmtree(hero_iron)
        removed_iron = True
    return removed_files, removed_iron


def _shrink_png_from_512(png_path: Path, cell_size: int) -> bool:
    """Premultiplied LANCZOS shrink 512px cells -> cell_size cells; returns True if modified."""
    raw = np.array(Image.open(png_path).convert("RGBA"))
    if raw.shape[0] % 512 != 0 or raw.shape[1] % 512 != 0:
        return False
    raw[raw[..., 3] < 16] = 0
    img = raw.astype(np.float64) / 255.0
    premul = img.copy()
    premul[..., :3] *= premul[..., 3:4]
    size = ((raw.shape[1] // 512) * cell_size, (raw.shape[0] // 512) * cell_size)
    channels = [
        Image.fromarray((premul[..., c] * 65535).astype(np.uint16).astype(np.int32)).resize(size, Image.LANCZOS)
        for c in range(4)
    ]
    small = np.stack([np.clip(np.array(ch, dtype=np.float64) / 65535.0, 0, 1) for ch in channels], -1)
    alpha = small[..., 3:4]
    small[..., :3] = np.where(alpha > 1e-4, small[..., :3] / np.maximum(alpha, 1e-4), 0)
    out = Image.fromarray((np.clip(small, 0, 1) * 255 + 0.5).astype(np.uint8))
    out.save(png_path, optimize=True)
    return True


def _shrink_character_sheets(root: Path, cell_size: int) -> tuple[int, int]:
    """Single-pass shrink all 512px character anim PNGs to cell_size and update anim.json."""
    if cell_size <= 0 or cell_size >= 512 or cell_size % 32 != 0:
        raise ValueError(f"cell_size must be a multiple of 32 in (0, 512), got {cell_size}")

    chars_dir = root / "assets" / "characters"
    shrink_targets: list[Path] = []
    seen: set[Path] = set()
    updated_jsons = 0

    for anim_json in sorted(chars_dir.rglob("anim.json")):
        if "anim" not in anim_json.parts:
            continue
        data = json.loads(anim_json.read_text(encoding="utf-8"))
        changed = False
        if data.get("frame_size") == [512, 512]:
            data["frame_size"] = [cell_size, cell_size]
            changed = True
            for png in sorted(anim_json.parent.glob("*.png")):
                with Image.open(png) as im:
                    w, h = im.size
                if w % 512 == 0 and h % 512 == 0 and png not in seen:
                    seen.add(png)
                    shrink_targets.append(png)
        if "wears" in data and data["wears"] != ["fresh"]:
            data["wears"] = ["fresh"]
            changed = True
        if changed:
            anim_json.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
            updated_jsons += 1

    # Catch any PNG under assets/characters/**/anim/ still at 512px cell multiples.
    for png_str in sorted(glob.glob(str(chars_dir / "**" / "anim" / "**" / "*.png"), recursive=True)):
        png = Path(png_str)
        if png in seen:
            continue
        with Image.open(png) as im:
            w, h = im.size
        if w >= 512 and h >= 512 and w % 512 == 0 and h % 512 == 0:
            seen.add(png)
            shrink_targets.append(png)

    shrunk_pngs = 0
    if shrink_targets:
        workers = min(8, os.cpu_count() or 4)
        with ThreadPoolExecutor(max_workers=workers) as pool:
            results = list(pool.map(lambda p: _shrink_png_from_512(p, cell_size), shrink_targets))
        shrunk_pngs = sum(1 for r in results if r)

    return shrunk_pngs, updated_jsons


def _patch_import_params(import_path: Path, updates: dict[str, str]) -> bool:
    """Update or insert keys inside the [params] section of a Godot .import file."""
    text = import_path.read_text(encoding="utf-8")
    lines = text.splitlines(keepends=True)
    in_params = False
    found_keys: set[str] = set()
    params_end_idx = len(lines)
    out_lines: list[str] = []

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if in_params:
                params_end_idx = len(out_lines)
            in_params = stripped == "[params]"
            out_lines.append(line)
            continue
        if in_params and "=" in line and not stripped.startswith(";"):
            k, _ = stripped.split("=", 1)
            k = k.strip()
            if k in updates:
                eol = "\r\n" if line.endswith("\r\n") else "\n"
                out_lines.append(f"{k}={updates[k]}{eol}")
                found_keys.add(k)
                continue
        out_lines.append(line)

    missing = [f"{k}={v}\n" for k, v in updates.items() if k not in found_keys]
    if missing:
        if in_params:
            out_lines.extend(missing)
        else:
            out_lines = out_lines[:params_end_idx] + missing + out_lines[params_end_idx:]

    new_text = "".join(out_lines)
    if new_text != text:
        import_path.write_text(new_text, encoding="utf-8")
        return True
    return False


def _is_anim_basis_target(rel_posix: str) -> bool:
    """True for character clip sheets and combat FX anim sheets."""
    parts = Path(rel_posix).parts
    if rel_posix.startswith("assets/characters/") and "anim" in parts:
        return True
    if rel_posix.startswith("assets/fx/combat/anim/"):
        return True
    return False


def _update_import_configs(root: Path) -> tuple[int, int, int]:
    """Apply Basis Universal (mode=4) to anim sheets and Lossy WebP (mode=1) to all other PNGs."""
    basis_updates = {
        "compress/mode": "4",
        "compress/high_quality": "false",
        "compress/lossy_quality": "0.65",
    }
    webp_updates = {
        "compress/mode": "1",
        "compress/lossy_quality": "0.80",
    }

    basis_total = 0
    webp_total = 0
    modified = 0

    for imp in sorted((root / "assets").rglob("*.png.import")):
        rel = imp.relative_to(root).as_posix()
        if _is_anim_basis_target(rel):
            basis_total += 1
            if _patch_import_params(imp, basis_updates):
                modified += 1
        else:
            webp_total += 1
            if _patch_import_params(imp, webp_updates):
                modified += 1

    return basis_total, webp_total, modified


def _run_godot_import(root: Path, godot_bin: str) -> None:
    cmd = [godot_bin, "--headless", "--import", "--path", str(root)]
    proc = subprocess.run(cmd, cwd=str(root), capture_output=True, text=True, check=False)
    if proc.returncode != 0:
        print(proc.stdout)
        print(proc.stderr, file=sys.stderr)
        raise RuntimeError(f"Godot --import exited with code {proc.returncode}")


def _dir_size_bytes(path: Path) -> tuple[int, int]:
    total = 0
    count = 0
    for p in path.rglob("*"):
        if p.is_file():
            total += p.stat().st_size
            count += 1
    return total, count


def main(argv: Iterable[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Optimize sprites & import compression for build size.")
    parser.add_argument("--root", default=".", help="Repository root directory")
    parser.add_argument("--godot", default=DEFAULT_GODOT, help="Path to Godot console executable")
    parser.add_argument("--cell-size", type=int, default=288, help="Target character anim cell size (multiple of 32)")
    parser.add_argument("--max-bytes", type=int, default=150_000_000, help="Target upper bound in bytes")
    args = parser.parse_args(list(argv) if argv is not None else None)

    root = Path(args.root).resolve()
    gdignore = root / "docs" / ".gdignore"
    if not gdignore.exists():
        raise RuntimeError(f"Missing required {gdignore} file")

    imported_dir = root / ".godot" / "imported"

    removed_files, removed_iron = _clean_legacy_character_assets(root)
    print(f"[1/5] Cleaned legacy files: bruised/battered={removed_files}, hero_iron_removed={removed_iron}")

    shrunk_pngs, updated_jsons = _shrink_character_sheets(root, args.cell_size)
    print(f"[2/5] Shrunk character anim sheets to {args.cell_size}px: pngs={shrunk_pngs}, anim_jsons={updated_jsons}")

    _remove_imported_dir(imported_dir)
    print("[3/5] Running initial Godot --headless --import to populate .png.import sidecars...")
    _run_godot_import(root, args.godot)

    basis_total, webp_total, modified = _update_import_configs(root)
    print(
        f"[4/5] Configured .png.import settings: basis_targets={basis_total} (mode=4, q=0.65, hq=false), "
        f"webp_targets={webp_total} (mode=1, q=0.80), files_modified={modified}"
    )

    _remove_imported_dir(imported_dir)
    print("[5/5] Rebuilding .godot/imported cleanly with final compression settings...")
    _run_godot_import(root, args.godot)

    if not gdignore.exists():
        raise RuntimeError("docs/.gdignore disappeared during import!")

    total_bytes, file_count = _dir_size_bytes(imported_dir)
    mb_mib = total_bytes / (1024.0 * 1024.0)
    mb_dec = total_bytes / 1_000_000.0
    print(
        f"RESULT: .godot/imported = {total_bytes} bytes ({mb_mib:.2f} MiB, {mb_dec:.2f} MB decimal), "
        f"{file_count} files"
    )
    if total_bytes >= args.max_bytes:
        print(
            f"WARNING: .godot/imported ({total_bytes} bytes) >= {args.max_bytes} bytes!",
            file=sys.stderr,
        )
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
