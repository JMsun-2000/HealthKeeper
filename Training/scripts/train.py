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


def ultralytics_data_yaml(data_yaml: Path) -> str:
    """Ultralytics treats path: . as CWD; pin dataset root to the task folder (teeth/ or face/)."""
    import yaml

    root = data_yaml.parent.resolve()
    cfg = yaml.safe_load(data_yaml.read_text(encoding="utf-8"))
    cfg["path"] = str(root)
    out = root / ".ultralytics_dataset.yaml"
    out.write_text(yaml.safe_dump(cfg, sort_keys=False, allow_unicode=True), encoding="utf-8")
    return str(out)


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


def resolve_checkpoint(
    *,
    resume: bool,
    resume_from: Path | None,
    project: str,
    run_name: str,
    base_model: str,
) -> tuple[str, bool]:
    if resume_from is not None:
        if not resume_from.is_file():
            raise FileNotFoundError(resume_from)
        return str(resume_from.resolve()), True
    if resume:
        last = Path(project) / run_name / "weights" / "last.pt"
        if not last.is_file():
            raise FileNotFoundError(
                f"No checkpoint to resume: {last}\n"
                "Train once without --resume, or pass --resume-from path/to/last.pt"
            )
        return str(last.resolve()), True
    return base_model, False


def run_training(
    task: str,
    *,
    model: str = "yolov8n.pt",
    epochs: int = 80,
    batch: int = 16,
    imgsz: int = IMG_SIZE,
    device: str = "auto",
    project: str | None = None,
    name: str | None = None,
    no_plots: bool = False,
    resume: bool = False,
    resume_from: Path | None = None,
    seed: int = 0,
) -> int:
    spec = TASKS[task]
    if not spec.data_yaml.is_file():
        print(f"Missing {spec.data_yaml}", file=sys.stderr)
        return 1

    project_dir = project or str(TRAINING_ROOT / "runs" / "detect")
    run_name = name or f"{task}_prototype"
    device_resolved = resolve_device(device)

    try:
        model_path, do_resume = resolve_checkpoint(
            resume=resume,
            resume_from=resume_from,
            project=project_dir,
            run_name=run_name,
            base_model=model,
        )
    except FileNotFoundError as exc:
        print(str(exc), file=sys.stderr)
        return 1

    data = ultralytics_data_yaml(spec.data_yaml)

    print(f"Task: {task}")
    print(f"Classes: {spec.class_labels}")
    print(f"iOS bundle target: {spec.ios_bundle_name}.mlpackage")
    print(f"Device: {device_resolved}")
    print(f"Data: {spec.data_yaml} (path → {spec.data_yaml.parent.resolve()})")
    print(f"Model: {model_path}" + (" (resume)" if do_resume else ""))
    print(f"Run: {project_dir}/{run_name} — saves best.pt + last.pt each epoch")
    print(f"Shuffle: each training epoch shuffles batches (seed={seed}); files on disk stay sorted")

    yolo = YOLO(model_path)
    yolo.train(
        data=data,
        epochs=epochs,
        imgsz=imgsz,
        batch=batch,
        device=device_resolved,
        project=project_dir,
        name=run_name,
        exist_ok=True,
        patience=20,
        save=True,
        plots=not no_plots,
        resume=do_resume,
        seed=seed,
    )
    print(f"\nBest weights: {Path(project_dir) / run_name / 'weights' / 'best.pt'}")
    return 0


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
    parser.add_argument(
        "--no-plots",
        action="store_true",
        help="Skip chart PNGs (avoids matplotlib font download; weights unchanged)",
    )
    parser.add_argument(
        "--resume",
        action="store_true",
        help="Continue from runs/detect/<name>/weights/last.pt (same --name as before)",
    )
    parser.add_argument(
        "--resume-from",
        type=Path,
        default=None,
        help="Explicit checkpoint .pt (overrides --resume path lookup)",
    )
    parser.add_argument("--seed", type=int, default=0, help="Random seed for training shuffle/aug")
    args = parser.parse_args()

    return run_training(
        args.task,
        model=args.model,
        epochs=args.epochs,
        batch=args.batch,
        imgsz=args.imgsz,
        device=args.device,
        project=args.project,
        name=args.name,
        no_plots=args.no_plots,
        resume=args.resume,
        resume_from=args.resume_from,
        seed=args.seed,
    )


if __name__ == "__main__":
    sys.exit(main())
