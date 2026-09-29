#!/usr/bin/env python3
"""Train YOLOv8 detectors for HealthKeeper (Apple Silicon MPS)."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

_SCRIPTS_DIR = Path(__file__).resolve().parent
if str(_SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))

from ultralytics import YOLO

from ios_model_map import IMG_SIZE, TASKS, TRAINING_ROOT


def resolve_device(requested: str) -> str:
    if requested != "auto":
        return requested
    try:
        import torch

        if torch.backends.mps.is_available():
            return "mps"
    except Exception:
        pass
    return "cpu"


def main() -> int:
    parser = argparse.ArgumentParser(description="Train HealthKeeper YOLO models")
    parser.add_argument("task", choices=sorted(TASKS.keys()))
    parser.add_argument("--model", default="yolov8n.pt", help="Ultralytics base checkpoint")
    parser.add_argument("--epochs", type=int, default=80, help="Prototype default: 80")
    parser.add_argument("--batch", type=int, default=16, help="Reduce to 8 if MPS OOM")
    parser.add_argument("--imgsz", type=int, default=IMG_SIZE)
    parser.add_argument("--device", default="auto", help="auto | mps | cpu")
    parser.add_argument("--project", default=str(TRAINING_ROOT / "runs" / "detect"))
    parser.add_argument("--name", default=None, help="Run name (default: <task>_prototype)")
    args = parser.parse_args()

    spec = TASKS[args.task]
    if not spec.data_yaml.is_file():
        print(f"Missing {spec.data_yaml}", file=sys.stderr)
        return 1

    device = resolve_device(args.device)
    run_name = args.name or f"{args.task}_prototype"

    print(f"Task: {args.task}")
    print(f"Classes: {spec.class_labels}")
    print(f"iOS bundle target: {spec.ios_bundle_name}.mlpackage")
    print(f"Device: {device}")
    print(f"Data: {spec.data_yaml}")

    model = YOLO(args.model)
    model.train(
        data=str(spec.data_yaml),
        epochs=args.epochs,
        imgsz=args.imgsz,
        batch=args.batch,
        device=device,
        project=args.project,
        name=run_name,
        exist_ok=True,
        patience=20,
        save=True,
        plots=True,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
