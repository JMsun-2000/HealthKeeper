#!/usr/bin/env python3
"""
HealthKeeper YOLO training entry point — run from Cursor (▶) or the terminal.

Terminal:
  python main.py setup
  python main.py validate all
  python main.py train teeth --epochs 80 --batch 16
  python main.py export teeth
  python main.py prototype teeth
  python main.py label teeth

IDE (no arguments): edit IDE_* below and press Run.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SCRIPTS = ROOT / "scripts"
if str(SCRIPTS) not in sys.path:
    sys.path.insert(0, str(SCRIPTS))

# --- Edit these when using Run ▶ without CLI args ---
IDE_COMMAND = "validate"  # setup | validate | train | export | prototype
IDE_TASK = "teeth"  # teeth | face
IDE_EPOCHS = 80
IDE_BATCH = 16
IDE_DEVICE = "auto"
IDE_SETUP_TRUSTED_HOST = False  # True if pip fails with SSL on corporate network
# ---------------------------------------------------


def cmd_setup(args: argparse.Namespace) -> int:
    from setup_env import ensure_venv

    return ensure_venv(
        python=args.python,
        recreate=args.recreate,
        trusted_host=args.trusted_host,
        upgrade_pip=not args.no_upgrade_pip,
        train_only=not getattr(args, "with_export", False),
    )


def cmd_validate(args: argparse.Namespace) -> int:
    from ios_model_map import TASKS
    from validate_dataset import validate_task

    keys = list(TASKS.keys()) if args.task == "all" else [args.task]
    code = 0
    for key in keys:
        code = max(code, validate_task(key))
    return code


def cmd_train(args: argparse.Namespace) -> int:
    from train import run_training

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


def cmd_split_val(args: argparse.Namespace) -> int:
    from split_val_by_class import split_val

    return split_val(args.task, per_class=args.per_class, dry_run=args.dry_run)


def cmd_export(args: argparse.Namespace) -> int:
    from export_ios import export_and_install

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


def cmd_visualize_val(args: argparse.Namespace) -> int:
    from visualize_val import OverlayMode, resolve_weights, run_interactive, save_to_dir

    weights = resolve_weights(args.task, args.weights, args.run_name or f"{args.task}_smoke_test")
    if getattr(args, "save_dir", None) is not None:
        return save_to_dir(
            args.task,
            weights,
            args.save_dir.resolve(),
            gt_only=args.gt_only,
            pred_only=getattr(args, "pred_only", False),
            max_boxes=args.max_boxes,
            min_conf=args.min_conf,
            infer_conf=args.infer_conf,
            nms_iou=None if args.no_nms else args.nms_iou,
        )
    initial = OverlayMode.GT if args.gt_only else OverlayMode.PRED
    return run_interactive(
        args.task,
        weights,
        max_boxes=args.max_boxes,
        min_conf=args.min_conf,
        infer_conf=args.infer_conf,
        nms_iou=None if args.no_nms else args.nms_iou,
        initial_mode=initial,
    )


def cmd_label(args: argparse.Namespace) -> int:
    from label_gui import run_app

    splits = ["train", "val"] if args.split == "both" else [args.split]
    return run_app(
        args.task,
        splits=splits,
        unlabeled_only=not args.all,
        image=args.image,
    )


def cmd_prototype(args: argparse.Namespace) -> int:
    code = cmd_validate(argparse.Namespace(task=args.task))
    if code != 0:
        return code
    code = cmd_train(
        argparse.Namespace(
            task=args.task,
            model=args.model,
            epochs=args.epochs,
            batch=args.batch,
            imgsz=args.imgsz,
            device=args.device,
            project=str(ROOT / "runs" / "detect"),
            name=None,
            no_plots=False,
            resume=False,
            resume_from=None,
            seed=0,
        )
    )
    if code != 0:
        return code
    return cmd_export(argparse.Namespace(task=args.task, weights=None, run_name=None, no_install=False))


def build_parser() -> argparse.ArgumentParser:
    from ios_model_map import IMG_SIZE, MIN_CONF, TASKS

    parser = argparse.ArgumentParser(description="HealthKeeper YOLO training")
    sub = parser.add_subparsers(dest="command", required=False)

    p_setup = sub.add_parser("setup", help="Create .venv and pip install requirements")
    p_setup.add_argument("--python", default=None)
    p_setup.add_argument("--recreate", action="store_true")
    p_setup.add_argument("--trusted-host", action="store_true")
    p_setup.add_argument("--no-upgrade-pip", action="store_true")
    p_setup.add_argument(
        "--with-export",
        action="store_true",
        help="Also install coremltools (for export to iOS)",
    )
    p_setup.set_defaults(func=cmd_setup)

    p_val = sub.add_parser("validate", help="Check dataset folders")
    p_val.add_argument("task", nargs="?", choices=[*TASKS.keys(), "all"], default="all")
    p_val.set_defaults(func=cmd_validate)

    p_train = sub.add_parser("train", help="Train YOLOv8")
    p_train.add_argument("task", choices=sorted(TASKS.keys()))
    p_train.add_argument("--model", default="yolov8n.pt")
    p_train.add_argument("--epochs", type=int, default=80)
    p_train.add_argument("--batch", type=int, default=16)
    p_train.add_argument("--imgsz", type=int, default=IMG_SIZE)
    p_train.add_argument("--device", default="auto")
    p_train.add_argument("--project", default=str(ROOT / "runs" / "detect"))
    p_train.add_argument("--name", default=None)
    p_train.add_argument(
        "--no-plots",
        action="store_true",
        help="Skip training chart PNGs (no Arial/font download)",
    )
    p_train.add_argument(
        "--resume",
        action="store_true",
        help="Continue from runs/detect/<name>/weights/last.pt",
    )
    p_train.add_argument("--resume-from", type=Path, default=None)
    p_train.add_argument("--seed", type=int, default=0)
    p_train.set_defaults(func=cmd_train)

    p_split = sub.add_parser(
        "split-val",
        help="Move N train images per class into val (keeps train file order on disk)",
    )
    p_split.add_argument("task", choices=sorted(TASKS.keys()))
    p_split.add_argument("--per-class", type=int, default=2)
    p_split.add_argument("--dry-run", action="store_true")
    p_split.set_defaults(func=cmd_split_val)

    p_exp = sub.add_parser("export", help="Export Core ML and copy into iOS app")
    p_exp.add_argument("task", choices=sorted(TASKS.keys()))
    p_exp.add_argument("--weights", type=Path, default=None)
    p_exp.add_argument("--run-name", default=None)
    p_exp.add_argument("--no-install", action="store_true")
    p_exp.set_defaults(func=cmd_export)

    p_viz = sub.add_parser("visualize-val", help="Open val images with boxes (OpenCV, no new files)")
    p_viz.add_argument("task", choices=sorted(TASKS.keys()))
    p_viz.add_argument("--weights", type=Path, default=None)
    p_viz.add_argument("--run-name", default=None, help="e.g. teeth_smoke_test")
    p_viz.add_argument("--max-boxes", type=int, default=5, help="Top-K predictions per image (by conf)")
    p_viz.add_argument(
        "--min-conf",
        type=float,
        default=MIN_CONF,
        help=f"Min score before NMS and top-K (default {MIN_CONF}, matches iOS)",
    )
    p_viz.add_argument(
        "--infer-conf",
        "--conf",
        type=float,
        default=0.001,
        dest="infer_conf",
        help="Internal YOLO conf (keep low; display limited by --max-boxes)",
    )
    p_viz.add_argument(
        "--nms-iou",
        type=float,
        default=0.7,
        help="Same-class overlap: drop smaller box if IoU >= this (default 0.7)",
    )
    p_viz.add_argument("--no-nms", action="store_true", help="Show all overlapping same-class boxes")
    p_viz.add_argument("--gt-only", action="store_true", help="Start showing labels only (g/d/b to switch)")
    p_viz.add_argument("--save-dir", type=Path, default=None, help="Optional export JPGs to this folder")
    p_viz.add_argument("--pred-only", action="store_true", help="With --save-dir only")
    p_viz.set_defaults(func=cmd_visualize_val)

    p_lbl = sub.add_parser("label", help="GUI: draw boxes → YOLO .txt (image unchanged)")
    p_lbl.add_argument("task", choices=sorted(TASKS.keys()))
    p_lbl.add_argument("--split", choices=("train", "val", "both"), default="both")
    p_lbl.add_argument("--all", action="store_true", help="Include images that already have labels")
    p_lbl.add_argument("--image", type=Path, default=None)
    p_lbl.set_defaults(func=cmd_label)

    p_proto = sub.add_parser("prototype", help="validate → train → export")
    p_proto.add_argument("task", choices=sorted(TASKS.keys()))
    p_proto.add_argument("--model", default="yolov8n.pt")
    p_proto.add_argument("--epochs", type=int, default=80)
    p_proto.add_argument("--batch", type=int, default=16)
    p_proto.add_argument("--imgsz", type=int, default=IMG_SIZE)
    p_proto.add_argument("--device", default="auto")
    p_proto.set_defaults(func=cmd_prototype)

    return parser


def run_ide_defaults() -> int:
    print(f"IDE run: {IDE_COMMAND} (task={IDE_TASK})")
    if IDE_COMMAND == "setup":
        return cmd_setup(
            argparse.Namespace(
                python=None,
                recreate=False,
                trusted_host=IDE_SETUP_TRUSTED_HOST,
                no_upgrade_pip=False,
            )
        )
    if IDE_COMMAND == "validate":
        task = IDE_TASK if IDE_TASK in ("teeth", "face", "all") else "all"
        return cmd_validate(argparse.Namespace(task=task))
    if IDE_COMMAND == "train":
        return cmd_train(
            argparse.Namespace(
                task=IDE_TASK,
                model="yolov8n.pt",
                epochs=IDE_EPOCHS,
                batch=IDE_BATCH,
                imgsz=640,
                device=IDE_DEVICE,
                project=str(ROOT / "runs" / "detect"),
                name=None,
            )
        )
    if IDE_COMMAND == "export":
        return cmd_export(
            argparse.Namespace(task=IDE_TASK, weights=None, run_name=None, no_install=False)
        )
    if IDE_COMMAND == "prototype":
        return cmd_prototype(
            argparse.Namespace(
                task=IDE_TASK,
                model="yolov8n.pt",
                epochs=IDE_EPOCHS,
                batch=IDE_BATCH,
                imgsz=640,
                device=IDE_DEVICE,
            )
        )
    print(f"Unknown IDE_COMMAND: {IDE_COMMAND}", file=sys.stderr)
    return 2


def main(argv: list[str] | None = None) -> int:
    argv = argv if argv is not None else sys.argv[1:]
    if not argv:
        return run_ide_defaults()

    parser = build_parser()
    args = parser.parse_args(argv)
    if not getattr(args, "func", None):
        parser.print_help()
        return 2
    return int(args.func(args))


if __name__ == "__main__":
    sys.exit(main())
