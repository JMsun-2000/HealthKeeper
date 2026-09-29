#!/usr/bin/env python3
"""Convert top-left pixel boxes (x, y, width, height) to YOLO normalized center format."""

from __future__ import annotations

import argparse
import csv
import sys
from collections import defaultdict
from pathlib import Path

_SCRIPTS_DIR = Path(__file__).resolve().parent
if str(_SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))

from ios_model_map import TASKS, TRAINING_ROOT

IMAGE_EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}


def image_size(path: Path) -> tuple[int, int]:
    from PIL import Image

    with Image.open(path) as img:
        w, h = img.size
    return int(w), int(h)


def pixel_tl_to_yolo(
    class_id: int,
    x_tl: float,
    y_tl: float,
    width_px: float,
    height_px: float,
    img_w: int,
    img_h: int,
) -> tuple[str, list[str]]:
    """Top-left pixel box → one YOLO label line. Returns (line, warnings)."""
    warnings: list[str] = []
    if img_w <= 0 or img_h <= 0:
        raise ValueError(f"invalid image size {img_w}x{img_h}")

    x_c = (x_tl + width_px / 2.0) / img_w
    y_c = (y_tl + height_px / 2.0) / img_h
    w_n = width_px / img_w
    h_n = height_px / img_h

    for name, value in (("x_center", x_c), ("y_center", y_c), ("width", w_n), ("height", h_n)):
        if value < 0.0 or value > 1.0:
            warnings.append(f"{name}={value:.4f} outside [0,1] (check pixels or image size)")

    line = f"{class_id} {x_c:.6f} {y_c:.6f} {w_n:.6f} {h_n:.6f}"
    return line, warnings


def resolve_image(task_key: str, image_arg: Path) -> Path:
    spec = TASKS[task_key]
    root = spec.data_yaml.parent
    path = image_arg if image_arg.is_absolute() else (TRAINING_ROOT / image_arg)
    path = path.resolve()
    root = root.resolve()
    if not str(path).startswith(str(root)):
        raise ValueError(f"image must be under {root}")
    if not path.is_file():
        raise FileNotFoundError(path)
    if path.suffix.lower() not in IMAGE_EXTENSIONS:
        raise ValueError(f"unsupported image type: {path.suffix}")
    return path


def label_path_for_image(image_path: Path, split: str | None) -> Path:
    """teeth/images/train/foo.jpg → teeth/labels/train/foo.txt"""
    parts = image_path.parts
    if "images" not in parts:
        raise ValueError(f"expected .../images/<split>/file under task folder, got {image_path}")
    idx = parts.index("images")
    split_name = parts[idx + 1] if split is None else split
    stem = image_path.stem
    label_dir = Path(*parts[:idx]) / "labels" / split_name
    return label_dir / f"{stem}.txt"


def write_lines(label_file: Path, lines: list[str], append: bool) -> None:
    label_file.parent.mkdir(parents=True, exist_ok=True)
    if append and label_file.is_file():
        existing = label_file.read_text(encoding="utf-8").strip()
        body = (existing + "\n" if existing else "") + "\n".join(lines)
    else:
        body = "\n".join(lines)
    label_file.write_text(body.rstrip() + "\n", encoding="utf-8")


def cmd_single(args: argparse.Namespace) -> int:
    image_path = resolve_image(args.task, Path(args.image))
    img_w, img_h = image_size(image_path)
    line, warnings = pixel_tl_to_yolo(
        args.class_id, args.x, args.y, args.width, args.height, img_w, img_h
    )
    for w in warnings:
        print(f"WARN: {w}")

    if args.dry_run:
        print(f"# {image_path.name} ({img_w}x{img_h})")
        print(line)
        return 0

    label_file = label_path_for_image(image_path, args.split)
    write_lines(label_file, [line], append=args.append)
    print(f"Wrote {label_file}")
    print(line)
    return 0


def cmd_csv(args: argparse.Namespace) -> int:
    csv_path = Path(args.csv)
    if not csv_path.is_file():
        print(f"Missing CSV: {csv_path}", file=sys.stderr)
        return 1

    # Required columns (header names, case-insensitive)
    aliases = {
        "image": {"image", "image_path", "file", "filename"},
        "class_id": {"class_id", "class", "label", "category_id"},
        "x": {"x", "x_min", "left", "x_tl"},
        "y": {"y", "y_min", "top", "y_tl"},
        "width": {"width", "w"},
        "height": {"height", "h"},
    }

    rows_by_image: dict[Path, list[tuple[int, float, float, float, float]]] = defaultdict(list)
    with csv_path.open(newline="", encoding="utf-8-sig") as f:
        reader = csv.DictReader(f)
        if reader.fieldnames is None:
            print("CSV has no header row", file=sys.stderr)
            return 1
        col_map: dict[str, str] = {}
        lower_fields = {name.lower().strip(): name for name in reader.fieldnames}
        for key, options in aliases.items():
            found = next((lower_fields[o] for o in options if o in lower_fields), None)
            if found is None:
                print(f"CSV missing column for {key}; need one of: {sorted(options)}", file=sys.stderr)
                return 1
            col_map[key] = found

        for row_no, row in enumerate(reader, start=2):
            try:
                image_path = resolve_image(args.task, Path(row[col_map["image"]].strip()))
                class_id = int(row[col_map["class_id"]].strip())
                x_tl = float(row[col_map["x"]].strip())
                y_tl = float(row[col_map["y"]].strip())
                w_px = float(row[col_map["width"]].strip())
                h_px = float(row[col_map["height"]].strip())
            except (ValueError, KeyError) as exc:
                print(f"CSV line {row_no}: {exc}", file=sys.stderr)
                return 1
            rows_by_image[image_path].append((class_id, x_tl, y_tl, w_px, h_px))

    max_class = len(TASKS[args.task].class_labels) - 1
    for image_path, boxes in rows_by_image.items():
        img_w, img_h = image_size(image_path)
        lines: list[str] = []
        for class_id, x_tl, y_tl, w_px, h_px in boxes:
            if class_id < 0 or class_id > max_class:
                print(
                    f"ERROR: class_id {class_id} out of range 0..{max_class} for {image_path.name}",
                    file=sys.stderr,
                )
                return 1
            line, warnings = pixel_tl_to_yolo(class_id, x_tl, y_tl, w_px, h_px, img_w, img_h)
            for w in warnings:
                print(f"WARN: {image_path.name}: {w}")
            lines.append(line)

        if args.dry_run:
            print(f"# {image_path} ({img_w}x{img_h})")
            for line in lines:
                print(line)
            continue

        label_file = label_path_for_image(image_path, args.split)
        write_lines(label_file, lines, append=False)
        print(f"Wrote {label_file} ({len(lines)} boxes)")

    return 0


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Convert top-left pixel boxes to YOLO txt (center, normalized 0–1)",
        epilog=(
            "Example CSV header:\n"
            "  image,class_id,x,y,width,height\n"
            "  teeth/images/train/photo001.jpg,1,360,330,64,36\n"
            "\n"
            "Single box:\n"
            "  pixel_to_yolo.py teeth --image teeth/images/train/photo001.jpg "
            "--class-id 1 --x 360 --y 330 --width 64 --height 36"
        ),
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("task", choices=sorted(TASKS.keys()))

    sub = parser.add_subparsers(dest="mode", required=True)

    one = sub.add_parser("box", help="One image, one box")
    one.add_argument("--dry-run", action="store_true", help="Print YOLO line, do not write file")
    one.add_argument("--image", required=True, help="Path under teeth/ or face/, e.g. teeth/images/train/a.jpg")
    one.add_argument("--class-id", type=int, required=True)
    one.add_argument("--x", type=float, required=True, help="Top-left x in pixels")
    one.add_argument("--y", type=float, required=True, help="Top-left y in pixels")
    one.add_argument("--width", type=float, required=True, help="Box width in pixels")
    one.add_argument("--height", type=float, required=True, help="Box height in pixels")
    one.add_argument("--append", action="store_true", help="Append to existing label file")
    one.add_argument("--split", default=None, help="Override split folder (default: from image path)")
    one.set_defaults(func=cmd_single)

    batch = sub.add_parser("csv", help="Many boxes from a spreadsheet CSV")
    batch.add_argument("--dry-run", action="store_true", help="Print YOLO lines, do not write files")
    batch.add_argument("csv", help="CSV file path")
    batch.add_argument("--split", default=None, help="Only if image paths omit .../images/<split>/...")
    batch.set_defaults(func=cmd_csv)

    args = parser.parse_args()
    return int(args.func(args))


if __name__ == "__main__":
    sys.exit(main())
