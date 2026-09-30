#!/usr/bin/env python3
"""Move up to N train images per class into val (stable sorted pick; train folder order unchanged)."""

from __future__ import annotations

import argparse
import shutil
import sys
from collections import defaultdict
from pathlib import Path

_SCRIPTS_DIR = Path(__file__).resolve().parent
if str(_SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))

from ios_model_map import TASKS
from validate_dataset import IMAGE_EXTENSIONS


def stems_with_class(label_path: Path, max_class: int) -> set[int]:
    found: set[int] = set()
    if not label_path.is_file():
        return found
    for line in label_path.read_text(encoding="utf-8").splitlines():
        parts = line.split()
        if len(parts) != 5:
            continue
        try:
            cid = int(parts[0])
        except ValueError:
            continue
        if 0 <= cid <= max_class:
            found.add(cid)
    return found


def collect_train_stems(dataset_root: Path) -> list[str]:
    train_img = dataset_root / "images" / "train"
    return sorted(
        p.stem
        for p in train_img.iterdir()
        if p.is_file() and p.suffix.lower() in IMAGE_EXTENSIONS
    )


def find_image(train_img: Path, stem: str) -> Path | None:
    for ext in IMAGE_EXTENSIONS:
        p = train_img / f"{stem}{ext}"
        if p.is_file():
            return p
    return None


def split_val(
    task_key: str,
    *,
    per_class: int,
    dry_run: bool,
) -> int:
    spec = TASKS[task_key]
    root = spec.data_yaml.parent
    max_class = len(spec.class_labels) - 1
    train_img = root / "images" / "train"
    train_lbl = root / "labels" / "train"
    val_img = root / "images" / "val"
    val_lbl = root / "labels" / "val"

    stems_by_class: dict[int, list[str]] = defaultdict(list)
    for stem in collect_train_stems(root):
        classes = stems_with_class(train_lbl / f"{stem}.txt", max_class)
        for cid in classes:
            stems_by_class[cid].append(stem)

    to_move: list[str] = []
    assigned: set[str] = set()
    for cid in range(max_class + 1):
        name = spec.class_labels[cid] if cid < len(spec.class_labels) else str(cid)
        picks = 0
        for stem in stems_by_class[cid]:  # already sorted via collect_train_stems order
            if stem in assigned:
                continue
            if picks >= per_class:
                break
            assigned.add(stem)
            to_move.append(stem)
            picks += 1
        print(f"class {cid} ({name}): picked {picks}/{per_class} (candidates {len(stems_by_class[cid])})")

    if not to_move:
        print("Nothing to move.", file=sys.stderr)
        return 1

    print(f"\nTotal unique images → val: {len(to_move)}")
    for stem in sorted(to_move):
        img = find_image(train_img, stem)
        if img is None:
            print(f"  skip {stem}: image missing", file=sys.stderr)
            continue
        lbl = train_lbl / f"{stem}.txt"
        dest_img = val_img / img.name
        dest_lbl = val_lbl / f"{stem}.txt"
        print(f"  {'would move' if dry_run else 'move'} {img.name}")
        if dry_run:
            continue
        val_img.mkdir(parents=True, exist_ok=True)
        val_lbl.mkdir(parents=True, exist_ok=True)
        shutil.move(str(img), str(dest_img))
        if lbl.is_file():
            shutil.move(str(lbl), str(dest_lbl))
        else:
            print(f"    warn: no label {lbl.name}", file=sys.stderr)

    if not dry_run:
        print("\nDone. Remaining train images stay in sorted filename order on disk.")
        print("Run: python main.py validate", task_key)
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Move N train images per class tag into val (does not reorder train files)",
    )
    parser.add_argument("task", choices=sorted(TASKS.keys()))
    parser.add_argument(
        "--per-class",
        type=int,
        default=2,
        help="Max images to move to val for each class id (default 2)",
    )
    parser.add_argument("--dry-run", action="store_true", help="Print plan only")
    args = parser.parse_args()
    if args.per_class < 1:
        print("--per-class must be >= 1", file=sys.stderr)
        return 1
    return split_val(args.task, per_class=args.per_class, dry_run=args.dry_run)


if __name__ == "__main__":
    sys.exit(main())
