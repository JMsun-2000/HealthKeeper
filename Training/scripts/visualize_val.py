#!/usr/bin/env python3
"""View val images with boxes in an OpenCV window (no extra files unless --save-dir)."""

from __future__ import annotations

import argparse
import sys
from enum import Enum, auto
from pathlib import Path

import cv2
import numpy as np

_SCRIPTS_DIR = Path(__file__).resolve().parent
if str(_SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))

from ios_model_map import TASKS, TRAINING_ROOT
from label_gui import PALETTE_BGR, yolo_file_to_boxes
from pixel_to_yolo import IMAGE_EXTENSIONS, label_path_for_image

WINDOW = "HealthKeeper val preview"
MAX_DISPLAY = 1280
PALETTE = PALETTE_BGR


class OverlayMode(Enum):
    PRED = auto()
    GT = auto()
    BOTH = auto()


def draw_gt_boxes(
    bgr: np.ndarray,
    boxes: list,
    class_names: tuple[str, ...],
) -> np.ndarray:
    out = bgr.copy()
    for box in boxes:
        x1, y1 = int(box.x), int(box.y)
        x2, y2 = int(box.x + box.w), int(box.y + box.h)
        color = PALETTE[box.class_id % len(PALETTE)]
        cv2.rectangle(out, (x1, y1), (x2, y2), color, 2)
        name = class_names[box.class_id] if box.class_id < len(class_names) else str(box.class_id)
        cv2.putText(
            out,
            f"GT {box.class_id} {name}",
            (x1, max(y1 - 6, 16)),
            cv2.FONT_HERSHEY_SIMPLEX,
            0.55,
            color,
            2,
            cv2.LINE_AA,
        )
    return out


def fit_display(bgr: np.ndarray) -> np.ndarray:
    h, w = bgr.shape[:2]
    long_edge = max(w, h)
    if long_edge <= MAX_DISPLAY:
        return bgr
    scale = MAX_DISPLAY / long_edge
    return cv2.resize(
        bgr,
        (max(1, int(w * scale)), max(1, int(h * scale))),
        interpolation=cv2.INTER_AREA,
    )


def val_images(task_key: str) -> list[Path]:
    root = TASKS[task_key].data_yaml.parent
    val_dir = root / "images" / "val"
    return sorted(
        p.resolve()
        for p in val_dir.iterdir()
        if p.is_file() and p.suffix.lower() in IMAGE_EXTENSIONS
    )


def resolve_weights(task_key: str, weights: Path | None, run_name: str | None) -> Path:
    if weights is not None:
        return weights
    name = run_name or f"{task_key}_smoke_test"
    return TRAINING_ROOT / "runs" / "detect" / name / "weights" / "best.pt"


def frame_for_image(
    model,
    img_path: Path,
    spec,
    mode: OverlayMode,
    conf: float,
) -> np.ndarray | None:
    bgr = cv2.imread(str(img_path))
    if bgr is None:
        return None
    h, w = bgr.shape[:2]

    canvas = bgr
    if mode in (OverlayMode.GT, OverlayMode.BOTH):
        label_path = label_path_for_image(img_path, None)
        gt_boxes = yolo_file_to_boxes(label_path, w, h)
        canvas = draw_gt_boxes(canvas, gt_boxes, spec.class_labels)

    if mode in (OverlayMode.PRED, OverlayMode.BOTH):
        result = model.predict(source=str(img_path), save=False, imgsz=640, conf=conf, verbose=False)[0]
        if mode == OverlayMode.PRED:
            canvas = result.plot(line_width=2)
        else:
            # GT already on canvas; draw pred boxes in green-ish overlay
            pred_img = result.plot(line_width=2)
            canvas = cv2.addWeighted(canvas, 0.55, pred_img, 0.45, 0)

    return fit_display(canvas)


def run_interactive(
    task_key: str,
    weights: Path,
    *,
    conf: float,
    initial_mode: OverlayMode,
) -> int:
    from ultralytics import YOLO

    paths = val_images(task_key)
    if not paths:
        print("No val images found.", file=sys.stderr)
        return 1
    if not weights.is_file():
        print(f"Weights not found: {weights}", file=sys.stderr)
        return 1

    spec = TASKS[task_key]
    model = YOLO(str(weights))
    mode = initial_mode
    index = 0

    cv2.namedWindow(WINDOW, cv2.WINDOW_NORMAL)
    print(
        "Keys: n/→ next · p/← prev · d=predictions · g=ground truth · b=both · q=quit\n"
        f"Val images: {len(paths)} · weights: {weights.name}"
    )

    while True:
        path = paths[index]
        frame = frame_for_image(model, path, spec, mode, conf)
        if frame is None:
            print(f"Skip unreadable: {path}", file=sys.stderr)
            index = (index + 1) % len(paths)
            continue

        mode_label = {OverlayMode.PRED: "pred", OverlayMode.GT: "gt", OverlayMode.BOTH: "gt+pred"}[mode]
        bar = np.zeros((36, frame.shape[1], 3), dtype=np.uint8)
        cv2.putText(
            bar,
            f"[{index + 1}/{len(paths)}] {path.name}  mode={mode_label}  conf>={conf}",
            (8, 24),
            cv2.FONT_HERSHEY_SIMPLEX,
            0.55,
            (230, 230, 230),
            1,
            cv2.LINE_AA,
        )
        shown = np.vstack([bar, frame])
        cv2.imshow(WINDOW, shown)
        key = cv2.waitKey(0) & 0xFF

        if key in (ord("q"), 27):
            break
        if key == ord("n"):
            index = (index + 1) % len(paths)
        elif key == ord("p"):
            index = (index - 1) % len(paths)
        elif key == ord("d"):
            mode = OverlayMode.PRED
        elif key == ord("g"):
            mode = OverlayMode.GT
        elif key == ord("b"):
            mode = OverlayMode.BOTH

    cv2.destroyAllWindows()
    return 0


def save_to_dir(task_key: str, weights: Path, out_dir: Path, *, gt_only: bool, pred_only: bool) -> int:
    from ultralytics import YOLO

    spec = TASKS[task_key]
    out_dir.mkdir(parents=True, exist_ok=True)
    paths = val_images(task_key)
    do_gt = not pred_only
    do_pred = not gt_only
    model = YOLO(str(weights)) if do_pred else None

    for img_path in paths:
        bgr = cv2.imread(str(img_path))
        if bgr is None:
            continue
        h, w = bgr.shape[:2]
        if do_gt:
            gt = draw_gt_boxes(bgr, yolo_file_to_boxes(label_path_for_image(img_path, None), w, h), spec.class_labels)
            cv2.imwrite(str(out_dir / f"{img_path.stem}_gt.jpg"), gt)
        if do_pred and model is not None:
            pred = model.predict(source=str(img_path), save=False, imgsz=640, conf=0.25, verbose=False)[0].plot(
                line_width=2
            )
            cv2.imwrite(str(out_dir / f"{img_path.stem}_pred.jpg"), pred)
    print(f"Saved under {out_dir}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Preview val images with boxes (OpenCV, in-memory)")
    parser.add_argument("task", choices=sorted(TASKS.keys()))
    parser.add_argument("--weights", type=Path, default=None)
    parser.add_argument("--run-name", default=None, help="Run under runs/detect (default: <task>_smoke_test)")
    parser.add_argument("--conf", type=float, default=0.25, help="Prediction confidence threshold")
    parser.add_argument("--gt-only", action="store_true", help="Start in ground-truth mode")
    parser.add_argument(
        "--save-dir",
        type=Path,
        default=None,
        help="Optional: write JPGs here (default: do not save)",
    )
    parser.add_argument("--pred-only", action="store_true", help="With --save-dir, skip GT files")
    args = parser.parse_args()

    weights = resolve_weights(args.task, args.weights, args.run_name)

    if args.save_dir is not None:
        return save_to_dir(
            args.task,
            weights,
            args.save_dir.resolve(),
            gt_only=args.gt_only,
            pred_only=args.pred_only,
        )

    initial = OverlayMode.GT if args.gt_only else OverlayMode.PRED
    return run_interactive(args.task, weights, conf=args.conf, initial_mode=initial)


if __name__ == "__main__":
    sys.exit(main())
