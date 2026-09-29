#!/usr/bin/env python3
"""Export best.pt to Core ML and install into the iOS app bundle."""

from __future__ import annotations

import argparse
import shutil
import sys
from pathlib import Path

_SCRIPTS_DIR = Path(__file__).resolve().parent
if str(_SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))

from ultralytics import YOLO

from ios_model_map import IOS_APP_DIR, IMG_SIZE, TASKS, TRAINING_ROOT


def find_weights(task: str, weights: Path | None, run_name: str | None) -> Path:
    if weights is not None:
        if not weights.is_file():
            raise FileNotFoundError(weights)
        return weights

    detect_runs = TRAINING_ROOT / "runs" / "detect"
    if run_name:
        candidate = detect_runs / run_name / "weights" / "best.pt"
        if candidate.is_file():
            return candidate

    default = detect_runs / f"{task}_prototype" / "weights" / "best.pt"
    if default.is_file():
        return default

    # Latest modified run for this task prefix
    if detect_runs.is_dir():
        matches = sorted(
            detect_runs.glob(f"{task}*/weights/best.pt"),
            key=lambda p: p.stat().st_mtime,
            reverse=True,
        )
        if matches:
            return matches[0]

    raise FileNotFoundError(
        f"No weights found for task '{task}'. Train first or pass --weights path/to/best.pt"
    )


def export_and_install(
    task: str,
    weights: Path | None,
    run_name: str | None,
    install: bool,
) -> int:
    spec = TASKS[task]
    best_pt = find_weights(task, weights, run_name)
    print(f"Exporting {best_pt}")

    model = YOLO(str(best_pt))
    exported = model.export(format="coreml", imgsz=IMG_SIZE, nms=False)
    exported_path = Path(exported)
    if not exported_path.exists():
        print(f"Export failed: {exported}", file=sys.stderr)
        return 1

    ios_name = f"{spec.ios_bundle_name}.mlpackage"
    staging = TRAINING_ROOT / "exports" / ios_name
    if staging.exists():
        shutil.rmtree(staging)
    shutil.copytree(exported_path, staging)
    print(f"Staged: {staging}")

    if install:
        dest = IOS_APP_DIR / ios_name
        if dest.exists():
            shutil.rmtree(dest)
        shutil.copytree(staging, dest)
        print(f"Installed to iOS app: {dest}")
        print("Rebuild HealthKeeper in Xcode to run on device.")

    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Export Core ML for HealthKeeper iOS")
    parser.add_argument("task", choices=sorted(TASKS.keys()))
    parser.add_argument("--weights", type=Path, default=None)
    parser.add_argument("--run-name", default=None, help="e.g. teeth_prototype")
    parser.add_argument(
        "--no-install",
        action="store_true",
        help="Only write Training/exports/, do not copy into HealthKeeper/",
    )
    args = parser.parse_args()

    try:
        return export_and_install(
            args.task,
            args.weights,
            args.run_name,
            install=not args.no_install,
        )
    except FileNotFoundError as exc:
        print(str(exc), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
