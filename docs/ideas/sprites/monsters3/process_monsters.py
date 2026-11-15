"""Process Act 3 Monsters Pack A raw sheets into validated 512x512 RGBA sprite sheets.

Usage:
  uv run --with pillow --with numpy --with scipy python docs/ideas/sprites/monsters3/process_monsters.py
"""

import json
import os
import subprocess
import sys
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image
from scipy import ndimage

REPO = Path(__file__).resolve().parents[4]
OUT_ROOT = Path(__file__).resolve().parent
RAW_DIR = OUT_ROOT / "raw"
GEN_DIR = OUT_ROOT / "generated"
SRC_DIR = Path(r"C:\Users\locn0\.gemini\antigravity\brain\9a843c49-11c0-44d7-a476-832643c943fa")
KEY = np.array([255, 0, 255], dtype=np.uint8)

MONSTERS: dict[str, dict[str, Any]] = {
    "black_wolf": {
        "target_height": 285,
        "model": "black_wolf_model_1794756259839.jpg",
        "bg_mode": "magenta",
        "anchors": {"head": [148, 272], "mouth": [112, 300]},
        "clips": {
            "idle": {
                "src": "black_wolf_idle_key_1794756282894.jpg",
                "frames": 8,
                "fps": 12,
                "loop": True,
                "flip": [],
            },
            "attack": {
                "src": "black_wolf_attack_key_1794756326787.jpg",
                "frames": 12,
                "fps": 24,
                "loop": False,
                "impact": 6,
                "flip": [4, 5, 6, 7, 8, 9, 10, 11],
                "air_frames": {4: 472, 5: 458, 6: 458, 7: 472},
            },
            "hurt": {
                "src": "black_wolf_hurt_key_1794756348531.jpg",
                "frames": 8,
                "fps": 24,
                "loop": False,
                "flip": [0, 1, 2, 3, 4, 5, 6, 7],
            },
            "special": {
                "src": "black_wolf_special_key_1794756369589.jpg",
                "frames": 12,
                "fps": 24,
                "loop": False,
                "impact": 7,
                "flip": [],
                "air_frames": {4: 468, 5: 456, 6: 456, 7: 468},
            },
            "defeat": {
                "src": "black_wolf_defeat_key_1794756392245.jpg",
                "frames": 12,
                "fps": 12,
                "loop": False,
                "airborne": True,
                "flip": list(range(12)),
                "scale_by_idle_width": True,
                "replace_first_with_idle": True,
            },
            "victory": {
                "src": "black_wolf_victory_key_1794756436770.jpg",
                "frames": 8,
                "fps": 12,
                "loop": False,
                "flip": [4, 5, 6, 7],
            },
        },
    },
    "dungeon_rat": {
        "target_height": 360,
        "model": "dungeon_rat_model_1794756463123.jpg",
        "bg_mode": "magenta",
        "anchors": {"head": [156, 200], "mouth": [116, 236]},
        "clips": {
            "idle": {
                "src": "dungeon_rat_idle_key_1794756525157.jpg",
                "frames": 8,
                "fps": 12,
                "loop": True,
                "flip": [1, 2, 3, 5, 6, 7],
            },
            "attack": {
                "src": "dungeon_rat_attack_key_1794756551853.jpg",
                "frames": 12,
                "fps": 24,
                "loop": False,
                "impact": 6,
                "flip": list(range(1, 12)),
            },
            "hurt": {
                "src": "dungeon_rat_hurt_key_1794756602527.jpg",
                "frames": 8,
                "fps": 24,
                "loop": False,
                "flip": [2, 3, 4, 5, 6, 7],
            },
        },
    },
    "gingerbread_guard": {
        "target_height": 380,
        "model": "gingerbread_guard_model_1794756382805.jpg",
        "bg_mode": "berry",
        "anchors": {"head": [242, 238], "mouth": [228, 262]},
        "clips": {
            "idle": {
                "src": "gingerbread_guard_idle_key_1794756409967.jpg",
                "frames": 8,
                "fps": 12,
                "loop": True,
                "flip": list(range(8)),
            },
            "attack": {
                "src": "gingerbread_guard_attack_key_1794756433040.jpg",
                "frames": 12,
                "fps": 24,
                "loop": False,
                "impact": 6,
                "flip": list(range(11)),
                "replace_last_with_idle": True,
            },
            "hurt": {
                "src": "gingerbread_guard_flinch_key_1794756534256.jpg",
                "frames": 8,
                "fps": 24,
                "loop": False,
                "flip": list(range(8)),
            },
        },
    },
}


def border_bg_color(arr: np.ndarray) -> np.ndarray:
    """Return median RGB of the outer 16x16 corner patches."""
    patches = np.concatenate(
        [
            arr[:16, :16].reshape(-1, 3),
            arr[:16, -16:].reshape(-1, 3),
            arr[-16:, :16].reshape(-1, 3),
            arr[-16:, -16:].reshape(-1, 3),
        ],
        axis=0,
    )
    return np.median(patches, axis=0)


def extract_objects_magenta(arr: np.ndarray, frames: int) -> list[np.ndarray]:
    """Segment N frames on a #FF00FF sheet and isolate each onto pure #FF00FF."""
    h, w = arr.shape[:2]
    rows = (frames + 3) // 4
    # Scrub AI-shaded dark-magenta shadows/enclosed pockets (balanced high R & B over G)
    # without affecting warm red scarf/tongue pixels (where R >> B).
    ai_rgb = arr.astype(int)
    mag_shadow = (np.minimum(ai_rgb[..., 0], ai_rgb[..., 2]) - ai_rgb[..., 1] >= 40) & (
        np.abs(ai_rgb[..., 0] - ai_rgb[..., 2]) <= 45
    )
    clean_arr = arr.copy()
    clean_arr[mag_shadow] = KEY

    bg = border_bg_color(clean_arr.astype(float))
    dist_bg = np.linalg.norm(clean_arr.astype(float) - bg, axis=2)
    fg = dist_bg > 100.0
    lab, num = ndimage.label(fg)
    sizes = np.bincount(lab.ravel())
    boxes = ndimage.find_objects(lab)
    objs = [(i, boxes[i - 1]) for i in range(1, num + 1) if boxes[i - 1] is not None and sizes[i] > 1500]
    objs.sort(key=lambda t: (int(((t[1][0].start + t[1][0].stop) / 2.0) / (h / rows)), t[1][1].start))
    assert len(objs) == frames, f"Expected {frames} objects, found {len(objs)}"
    assert [int(((b[0].start + b[0].stop) / 2.0) / (h / rows)) for _, b in objs] == [
        i // 4 for i in range(frames)
    ], "Row order mismatch"

    crops: list[np.ndarray] = []
    for label, box in objs:
        yy, xx = box
        y0, y1 = max(0, yy.start - 4), min(h, yy.stop + 4)
        x0, x1 = max(0, xx.start - 4), min(w, xx.stop + 4)
        rgb = clean_arr[y0:y1, x0:x1].copy()
        near = ndimage.binary_dilation(lab[y0:y1, x0:x1] == label, iterations=3)
        rgb[~near] = KEY
        dist_mag = np.linalg.norm(rgb.astype(float) - KEY.astype(float), axis=2)
        rgb[dist_mag <= 60.0] = KEY
        crops.append(rgb)
    return crops


def extract_objects_berry(arr: np.ndarray, frames: int) -> list[np.ndarray]:
    """Segment N frames on a solid berry background, re-keying bg + AA rim onto #FF00FF."""
    h, w = arr.shape[:2]
    rows = (frames + 3) // 4
    bg = border_bg_color(arr.astype(float))
    dist_bg = np.linalg.norm(arr.astype(float) - bg, axis=2)
    bg_mask = dist_bg < 40.0
    seed = np.zeros((h, w), dtype=bool)
    seed[0, :] = seed[-1, :] = seed[:, 0] = seed[:, -1] = True
    outside = ndimage.binary_propagation(seed, mask=bg_mask)

    holes = bg_mask & ~outside
    lh, nh = ndimage.label(holes)
    sh = np.bincount(lh.ravel())
    big_hole_ids = [i for i in range(1, nh + 1) if sh[i] >= 30]
    bg_total = outside | np.isin(lh, big_hole_ids)

    fg = ~bg_total
    lab, num = ndimage.label(fg)
    sizes = np.bincount(lab.ravel())
    boxes = ndimage.find_objects(lab)
    objs = [(i, boxes[i - 1]) for i in range(1, num + 1) if boxes[i - 1] is not None and sizes[i] > 1500]
    objs.sort(key=lambda t: (int(((t[1][0].start + t[1][0].stop) / 2.0) / (h / rows)), t[1][1].start))
    assert len(objs) == frames, f"Expected {frames} objects, found {len(objs)}"
    assert [int(((b[0].start + b[0].stop) / 2.0) / (h / rows)) for _, b in objs] == [
        i // 4 for i in range(frames)
    ], "Row order mismatch"

    crops: list[np.ndarray] = []
    for label, box in objs:
        yy, xx = box
        y0, y1 = max(0, yy.start - 4), min(h, yy.stop + 4)
        x0, x1 = max(0, xx.start - 4), min(w, xx.stop + 4)
        rgb = arr[y0:y1, x0:x1].astype(float)
        obj_mask = lab[y0:y1, x0:x1] == label
        bg_crop = bg_total[y0:y1, x0:x1]
        near = ndimage.binary_dilation(obj_mask, iterations=3)

        # Convert berry AA edge pixels linearly to #FF00FF AA edge pixels
        rim = ndimage.binary_dilation(bg_crop, iterations=2) & ~bg_crop & near
        d_crop = dist_bg[y0:y1, x0:x1]
        rim_blend = rim & (d_crop < 95.0)
        alpha_fg = np.clip((d_crop - 35.0) / 60.0, 0.0, 1.0)
        delta = KEY.astype(float) - bg
        rgb[rim_blend] = np.clip(rgb[rim_blend] + (1.0 - alpha_fg[rim_blend, None]) * delta, 0.0, 255.0)

        rgb[~near | bg_crop] = KEY.astype(float)
        crops.append(np.clip(rgb + 0.5, 0, 255).astype(np.uint8))
    return crops


def tight_fg_bbox(rgb: np.ndarray) -> tuple[int, int, int, int]:
    """Tight bounding box of solid foreground pixels (not #FF00FF)."""
    dist = np.linalg.norm(rgb.astype(float) - KEY.astype(float), axis=2)
    fg = dist > 110.0
    yy, xx = np.where(fg)
    return int(xx.min()), int(yy.min()), int(xx.max() + 1), int(yy.max() + 1)


def compute_anchors(idle_rgba_path: Path) -> dict[str, list[int]]:
    """Estimate head & mouth coordinates from frame 0 RGBA silhouette."""
    arr = np.array(Image.open(idle_rgba_path).convert("RGBA"))
    alpha = arr[..., 3] >= 128
    yy, xx = np.where(alpha)
    y_top, y_bot = int(yy.min()), int(yy.max())
    h = y_bot - y_top + 1
    head_y = int(round(y_top + h * 0.28))
    band = alpha[max(0, head_y - 20) : min(512, head_y + 20), :]
    bx = np.where(band.any(0))[0]
    head_x = int(round((bx.min() + bx.max()) / 2.0)) if bx.size else 256
    mouth_y = int(round(y_top + h * 0.38))
    mouth_x = max(24, head_x - int(round((bx.max() - bx.min()) * 0.22))) if bx.size else head_x - 20
    return {"head": [head_x, head_y], "mouth": [mouth_x, mouth_y]}


def register_clip(
    monster_id: str,
    clip_name: str,
    cfg: dict[str, Any],
    bg_mode: str,
    target_h: int,
    idle_canonical_cell: Image.Image | None,
    idle_w0: int | None,
) -> tuple[Path, Image.Image | None, int | None]:
    """Register one clip into 512x512 #FF00FF grid and return raw key sheet path."""
    src_path = SRC_DIR / cfg["src"]
    gen_archive = GEN_DIR / f"{monster_id}_{clip_name}.png"
    src_im = Image.open(src_path).convert("RGB")
    src_im.save(gen_archive)
    arr = np.array(src_im)

    frames = cfg["frames"]
    if bg_mode == "magenta":
        crops = extract_objects_magenta(arr, frames)
    else:
        crops = extract_objects_berry(arr, frames)

    flip_set = set(cfg.get("flip", []))
    flipped_crops: list[np.ndarray] = []
    for idx, crop in enumerate(crops):
        if idx in flip_set:
            crop = np.ascontiguousarray(crop[:, ::-1, :])
        x0, y0, x1, y1 = tight_fg_bbox(crop)
        # Keep 2 px margin on all sides around tight bbox
        py0, py1 = max(0, y0 - 2), min(crop.shape[0], y1 + 2)
        px0, px1 = max(0, x0 - 2), min(crop.shape[1], x1 + 2)
        flipped_crops.append(crop[py0:py1, px0:px1])

    _, _, _, _ = tight_fg_bbox(flipped_crops[0])
    x0, y0, x1, y1 = tight_fg_bbox(flipped_crops[0])
    raw_w0 = x1 - x0
    raw_h0 = y1 - y0

    if cfg.get("scale_by_idle_width") and idle_w0 is not None:
        scale = idle_w0 / float(raw_w0)
    else:
        scale = target_h / float(raw_h0)

    # Check if any frame exceeds 500x496; clamp slightly if needed
    max_sw = max((tight_fg_bbox(c)[2] - tight_fg_bbox(c)[0]) * scale for c in flipped_crops)
    max_sh = max((tight_fg_bbox(c)[3] - tight_fg_bbox(c)[1]) * scale for c in flipped_crops)
    assert max_sw <= 500 and max_sh <= 496, f"{monster_id}/{clip_name} oversized: {max_sw:.1f}x{max_sh:.1f}"

    rows = (frames + 3) // 4
    sheet = Image.new("RGB", (2048, rows * 512), tuple(KEY.tolist()))
    air_frames = cfg.get("air_frames", {})

    new_idle_canonical = idle_canonical_cell
    new_idle_w0 = idle_w0

    for i, crop in enumerate(flipped_crops):
        if i == 0 and cfg.get("replace_first_with_idle") and idle_canonical_cell is not None:
            cell = idle_canonical_cell.copy()
        elif i == frames - 1 and cfg.get("replace_last_with_idle") and idle_canonical_cell is not None:
            cell = idle_canonical_cell.copy()
        else:
            rw = max(1, round(crop.shape[1] * scale))
            rh = max(1, round(crop.shape[0] * scale))
            resized = np.array(Image.fromarray(crop).resize((rw, rh), Image.Resampling.LANCZOS))
            # Snap near-key halo cleanly after Lanczos
            d_mag = np.linalg.norm(resized.astype(float) - KEY.astype(float), axis=2)
            solid = d_mag > 125.0
            rows_solid = np.nonzero(solid.sum(1) >= 4)[0]
            if not rows_solid.size:
                rows_solid = np.nonzero(solid.sum(1) >= 1)[0]
            gy_local = int(rows_solid[-1])
            top_local = int(rows_solid[0])
            xs_band = np.nonzero(solid[max(0, gy_local - 20) : gy_local + 1].any(0))[0]
            if not xs_band.size:
                xs_band = np.nonzero(solid.any(0))[0]
            anchor_x = (int(xs_band[0]) + int(xs_band[-1])) / 2.0

            target_y = air_frames.get(i, 500)
            px = round(256.0 - anchor_x)
            py = round(target_y - gy_local)

            # Ensure inside cell with >= 3 px margin
            px = max(3, min(px, 509 - rw))
            if py + top_local < 3:
                py = 3 - top_local
            if py + gy_local > 508:
                py = 508 - gy_local

            cell = Image.new("RGB", (512, 512), tuple(KEY.tolist()))
            cell_arr = np.array(cell)
            # Only paste within cell bounds cleanly
            sy0 = max(0, -py)
            sy1 = min(rh, 512 - py)
            sx0 = max(0, -px)
            sx1 = min(rw, 512 - px)
            cell_arr[py + sy0 : py + sy1, px + sx0 : px + sx1] = resized[sy0:sy1, sx0:sx1]
            cell = Image.fromarray(cell_arr)

        if clip_name == "idle" and i == 0:
            new_idle_canonical = cell.copy()
            bx0, _, bx1, _ = tight_fg_bbox(np.array(cell))
            new_idle_w0 = bx1 - bx0

        sheet.paste(cell, ((i % 4) * 512, (i // 4) * 512))

    raw_out = RAW_DIR / f"{monster_id}_{clip_name}_key.png"
    sheet.save(raw_out, optimize=True)
    return raw_out, new_idle_canonical, new_idle_w0


def main() -> int:
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    GEN_DIR.mkdir(parents=True, exist_ok=True)

    all_pass = True
    summary: dict[str, Any] = {}

    for monster_id, mcfg in MONSTERS.items():
        print(f"\n=== Processing {monster_id} ===")
        char_dir = REPO / "assets" / "characters" / monster_id
        anim_dir = char_dir / "anim"
        out_dir = OUT_ROOT / monster_id
        anim_dir.mkdir(parents=True, exist_ok=True)
        out_dir.mkdir(parents=True, exist_ok=True)

        # Save model sheet archive
        model_src = SRC_DIR / mcfg["model"]
        model_dst = OUT_ROOT / f"{monster_id}_model.png"
        Image.open(model_src).convert("RGB").save(model_dst, optimize=True)

        idle_canonical = None
        idle_w0 = None
        clip_order = ["idle"] + [c for c in mcfg["clips"] if c != "idle"]

        raw_paths: dict[str, Path] = {}
        for clip_name in clip_order:
            ccfg = mcfg["clips"][clip_name]
            raw_path, idle_canonical, idle_w0 = register_clip(
                monster_id,
                clip_name,
                ccfg,
                mcfg["bg_mode"],
                mcfg["target_height"],
                idle_canonical,
                idle_w0,
            )
            raw_paths[clip_name] = raw_path

        # Key out all clips using tools/sprites/key_out.py
        for clip_name in clip_order:
            dest_png = anim_dir / f"fresh_{clip_name}.png"
            subprocess.run(
                [sys.executable, str(REPO / "tools/sprites/key_out.py"), str(raw_paths[clip_name]), str(dest_png), "--key", "ff00ff"],
                check=True,
            )

        # Extract frame 0 of idle to root fresh_idle.png
        idle_sheet = Image.open(anim_dir / "fresh_idle.png").convert("RGBA")
        root_idle = char_dir / "fresh_idle.png"
        idle_sheet.crop((0, 0, 512, 512)).save(root_idle, optimize=True)

        # Validate every clip with tools/sprites/check_sheet.py
        clip_reports: dict[str, Any] = {}
        monster_pass = True
        for clip_name, ccfg in mcfg["clips"].items():
            dest_png = anim_dir / f"fresh_{clip_name}.png"
            cmd = [
                sys.executable,
                str(REPO / "tools/sprites/check_sheet.py"),
                str(dest_png),
                "--frames",
                str(ccfg["frames"]),
                "--fps",
                str(ccfg["fps"]),
                "--key",
                "ff00ff",
                "--ref",
                str(root_idle),
                "--out",
                str(out_dir),
            ]
            if ccfg.get("airborne"):
                cmd.append("--airborne")
            proc = subprocess.run(cmd, capture_output=True, text=True)
            print(f"[{monster_id}/{clip_name}] rc={proc.returncode}\n{proc.stdout.strip()}")
            if proc.stderr.strip():
                print("STDERR:", proc.stderr.strip())
            rep_path = out_dir / f"fresh_{clip_name}_report.json"
            rep = json.loads(rep_path.read_text(encoding="utf-8"))
            clip_pass = bool(rep["pass"]) and proc.returncode == 0
            monster_pass = monster_pass and clip_pass
            clip_reports[clip_name] = {
                "pass": clip_pass,
                "frames": rep["frames"],
                "fps": ccfg["fps"],
                "checks": rep["checks"],
                "height_0": rep["per_frame"][0]["height"] if rep["per_frame"] else 0,
                "feet_0": rep["per_frame"][0]["feet"] if rep["per_frame"] else None,
                "feet_last": rep["per_frame"][-1]["feet"] if rep["per_frame"] else None,
            }

        # Write anim/anim.json (only generated clips!)
        anim_json = {
            "frame_size": [512, 512],
            "columns": 4,
            "clips": {},
        }
        for clip_name, ccfg in mcfg["clips"].items():
            entry: dict[str, Any] = {
                "frames": ccfg["frames"],
                "fps": ccfg["fps"],
                "loop": ccfg["loop"],
            }
            if "impact" in ccfg:
                entry["impact"] = ccfg["impact"]
            anim_json["clips"][clip_name] = entry
        (anim_dir / "anim.json").write_text(json.dumps(anim_json, indent=2) + "\n", encoding="utf-8")

        # Write rig.json matching repo schema
        anchor_base = mcfg.get("anchors") or compute_anchors(root_idle)
        rig_json = {
            "id": monster_id,
            "canvas": [512, 512],
            "feet": [256, 500],
            "anchors": {f"fresh_{clip_name}": dict(anchor_base) for clip_name in mcfg["clips"]},
        }
        (char_dir / "rig.json").write_text(json.dumps(rig_json, indent=2) + "\n", encoding="utf-8")

        # Write docs/ideas/sprites/monsters3/<id>/report.json
        monster_report = {
            "id": monster_id,
            "pass": monster_pass,
            "clips_completed": list(mcfg["clips"].keys()),
            "clips": clip_reports,
        }
        (out_dir / "report.json").write_text(json.dumps(monster_report, indent=2) + "\n", encoding="utf-8")
        summary[monster_id] = {"pass": monster_pass, "clips": list(mcfg["clips"].keys())}
        all_pass = all_pass and monster_pass

    status = {
        "pack": "act3_monsters_a",
        "branch": "art/monsters-3a",
        "quota_note": "Image generation hit global 429 RESOURCE_EXHAUSTED before remaining clips/monsters could be generated.",
        "monsters": {
            "black_wolf": {
                "status": "complete",
                "pass": summary["black_wolf"]["pass"],
                "completed_clips": summary["black_wolf"]["clips"],
                "missing_clips": [],
            },
            "dungeon_rat": {
                "status": "partial",
                "pass": summary["dungeon_rat"]["pass"],
                "completed_clips": summary["dungeon_rat"]["clips"],
                "missing_clips": ["special", "defeat", "victory"],
            },
            "gingerbread_guard": {
                "status": "partial",
                "pass": summary["gingerbread_guard"]["pass"],
                "completed_clips": summary["gingerbread_guard"]["clips"],
                "missing_clips": ["special", "defeat", "victory", "split"],
            },
            "gingerbread_mini": {
                "status": "pending",
                "pass": False,
                "completed_clips": [],
                "missing_clips": ["model", "idle", "attack", "hurt", "special", "defeat", "victory"],
            },
            "black_crow": {
                "status": "pending",
                "pass": False,
                "completed_clips": [],
                "missing_clips": ["model", "idle", "attack", "hurt", "special", "defeat", "victory"],
            },
        },
    }
    (OUT_ROOT / "status.json").write_text(json.dumps(status, indent=2) + "\n", encoding="utf-8")
    print("\nSUMMARY:", json.dumps(summary, indent=2))
    return 0 if all_pass else 1


if __name__ == "__main__":
    raise SystemExit(main())
