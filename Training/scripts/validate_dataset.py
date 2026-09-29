#!/usr/bin/env python3
"""Validate YOLO folders before training (image/label pairs, class ids)."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

_SCRIPTS_DIR = Path(__file__).resolve().parent
if str(_SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))

from ios_model_map import TASKS


IMAGE_EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}


def validate_task(task_key: str) -> int:
    spec = TASKS[task_key]
    dataset_root = spec.data_yaml.parent
    errors: list[str] = []
    warnings: list[str] = []
    max_class = len(spec.class_labels) - 1

    for split in ("train", "val"):
        images_dir = dataset_root / "images" / split
        labels_dir = dataset_root / "labels" / split
        if not images_dir.is_dir():
            errors.append(f"[{task_key}] missing {images_dir}")
            continue
        if not labels_dir.is_dir():
            errors.append(f"[{task_key}] missing {labels_dir}")
            continue

        images = [
            p
            for p in images_dir.iterdir()
            if p.is_file() and p.suffix.lower() in IMAGE_EXTENSIONS
        ]
        if not images:
            warnings.append(f"[{task_key}] {split}: no images yet")

        stems = {p.stem for p in images}
        label_files = [p for p in labels_dir.glob("*.txt") if p.is_file()]

        for stem in stems:
            label_path = labels_dir / f"{stem}.txt"
            if not label_path.exists():
                errors.append(f"[{task_key}] missing label for image {stem} ({split})")

        for label_path in label_files:
            if label_path.stem not in stems:
                warnings.append(
                    f"[{task_key}] label without image: {label_path.name} ({split})"
                )
            text = label_path.read_text(encoding="utf-8").strip()
            if not text:
                warnings.append(f"[{task_key}] empty label file: {label_path}")
                continue
            for line_no, line in enumerate(text.splitlines(), start=1):
                parts = line.split()
                if len(parts) != 5:
                    errors.append(
                        f"[{task_key}] {label_path.name}:{line_no} expected 5 fields, got {len(parts)}"
                    )
                    continue
                try:
                    class_id = int(parts[0])
                    coords = [float(x) for x in parts[1:]]
                except ValueError:
                    errors.append(f"[{task_key}] {label_path.name}:{line_no} invalid numbers")
                    continue
                if class_id < 0 or class_id > max_class:
                    errors.append(
                        f"[{task_key}] {label_path.name}:{line_no} class_id {class_id} "
                        f"out of range 0..{max_class} ({spec.class_labels})"
                    )
                for value in coords:
                    if value < 0.0 or value > 1.0:
                        errors.append(
                            f"[{task_key}] {label_path.name}:{line_no} coord {value} not in [0,1]"
                        )

    for warning in warnings:
        print(f"WARN: {warning}")
    for error in errors:
        print(f"ERROR: {error}")

    if errors:
        print(f"\n{task_key}: validation FAILED ({len(errors)} errors)")
        return 1
    print(f"\n{task_key}: validation OK")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate YOLO dataset folders")
    parser.add_argument(
        "task",
        nargs="?",
        choices=[*TASKS.keys(), "all"],
        default="all",
        help="teeth, face, or all",
    )
    args = parser.parse_args()

    keys = list(TASKS.keys()) if args.task == "all" else [args.task]
    code = 0
    for key in keys:
        code = max(code, validate_task(key))
    return code


if __name__ == "__main__":
    sys.exit(main())
