#!/usr/bin/env python3
"""View val images with boxes in an OpenCV window (no extra files unless --save-dir)."""

from __future__ import annotations

import argparse
import sys
from collections import defaultdict
from enum import Enum, auto
from pathlib import Path

import cv2
import numpy as np

_SCRIPTS_DIR = Path(__file__).resolve().parent
if str(_SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))

from ios_model_map import (
    INFER_CONF,
    MAX_DETECTIONS,
    MIN_CONF,
    SAME_CLASS_NMS_IOU,
    TASKS,
    TRAINING_ROOT,
)
from label_gui import PALETTE_BGR, yolo_file_to_boxes
from pixel_to_yolo import IMAGE_EXTENSIONS, label_path_for_image

WINDOW = "HealthKeeper val preview"
MAX_DISPLAY = 1280
DEFAULT_MAX_BOXES = MAX_DETECTIONS
DEFAULT_INFER_CONF = INFER_CONF
DEFAULT_MIN_CONF = MIN_CONF
DEFAULT_NMS_IOU = SAME_CLASS_NMS_IOU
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


def xyxy_iou(a: np.ndarray, b: np.ndarray) -> float:
    ix1 = max(float(a[0]), float(b[0]))
    iy1 = max(float(a[1]), float(b[1]))
    ix2 = min(float(a[2]), float(b[2]))
    iy2 = min(float(a[3]), float(b[3]))
    iw = max(0.0, ix2 - ix1)
    ih = max(0.0, iy2 - iy1)
    inter = iw * ih
    if inter <= 0.0:
        return 0.0
    area_a = max(0.0, float(a[2]) - float(a[0])) * max(0.0, float(a[3]) - float(a[1]))
    area_b = max(0.0, float(b[2]) - float(b[0])) * max(0.0, float(b[3]) - float(b[1]))
    union = area_a + area_b - inter
    return inter / union if union > 0.0 else 0.0


def box_area_xyxy(boxes, index: int) -> float:
    x1, y1, x2, y2 = boxes.xyxy[index].cpu().numpy()
    return max(0.0, float(x2) - float(x1)) * max(0.0, float(y2) - float(y1))


def same_class_nms_larger_wins(boxes, candidate_indices: list[int], iou_threshold: float) -> list[int]:
    """Drop smaller boxes when the same class overlaps above iou_threshold."""
    by_class: dict[int, list[int]] = defaultdict(list)
    for i in candidate_indices:
        by_class[int(boxes.cls[i].item())].append(i)

    kept: list[int] = []
    for idxs in by_class.values():
        sorted_idxs = sorted(idxs, key=lambda i: box_area_xyxy(boxes, i), reverse=True)
        class_kept: list[int] = []
        for i in sorted_idxs:
            xy_i = boxes.xyxy[i].cpu().numpy()
            overlaps = False
            for j in class_kept:
                if xyxy_iou(xy_i, boxes.xyxy[j].cpu().numpy()) >= iou_threshold:
                    overlaps = True
                    break
            if not overlaps:
                class_kept.append(i)
        kept.extend(class_kept)
    return kept


def select_detection_indices(
    result,
    *,
    max_boxes: int,
    min_conf: float,
    nms_iou: float | None,
) -> list[int]:
    boxes = result.boxes
    if boxes is None or len(boxes) == 0:
        return []
    confs = boxes.conf.cpu().numpy()
    candidates = [i for i in range(len(confs)) if float(confs[i]) >= min_conf]
    if nms_iou is not None and nms_iou > 0.0:
        candidates = same_class_nms_larger_wins(boxes, candidates, nms_iou)
    candidates.sort(key=lambda i: float(confs[i]), reverse=True)
    if max_boxes <= 0:
        return candidates
    return candidates[:max_boxes]


def draw_pred_boxes(
    bgr: np.ndarray,
    result,
    class_names: tuple[str, ...],
    indices: list[int],
) -> np.ndarray:
    out = bgr.copy()
    boxes = result.boxes
    if boxes is None or not indices:
        return out
    for i in indices:
        x1, y1, x2, y2 = (int(v) for v in boxes.xyxy[i].cpu().numpy())
        cid = int(boxes.cls[i].item())
        conf = float(boxes.conf[i].item())
        color = PALETTE[cid % len(PALETTE)]
        cv2.rectangle(out, (x1, y1), (x2, y2), color, 2)
        name = class_names[cid] if cid < len(class_names) else str(cid)
        cv2.putText(
            out,
            f"P{cid} {name} {conf:.2f}",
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
    *,
    max_boxes: int,
    min_conf: float,
    infer_conf: float,
    nms_iou: float | None,
) -> tuple[np.ndarray | None, int]:
    """Returns (display frame, number of pred boxes drawn)."""
    bgr = cv2.imread(str(img_path))
    if bgr is None:
        return None, 0
    h, w = bgr.shape[:2]

    canvas = bgr
    pred_count = 0
    if mode in (OverlayMode.GT, OverlayMode.BOTH):
        label_path = label_path_for_image(img_path, None)
        gt_boxes = yolo_file_to_boxes(label_path, w, h)
        canvas = draw_gt_boxes(canvas, gt_boxes, spec.class_labels)

    if mode in (OverlayMode.PRED, OverlayMode.BOTH):
        result = model.predict(
            source=str(img_path), save=False, imgsz=640, conf=infer_conf, verbose=False
        )[0]
        topk = select_detection_indices(
            result, max_boxes=max_boxes, min_conf=min_conf, nms_iou=nms_iou
        )
        pred_count = len(topk)
        base = bgr if mode == OverlayMode.PRED else canvas
        canvas = draw_pred_boxes(base, result, spec.class_labels, topk)

    return fit_display(canvas), pred_count


def run_interactive(
    task_key: str,
    weights: Path,
    *,
    max_boxes: int,
    min_conf: float,
    infer_conf: float,
    nms_iou: float | None,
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
    index = 11

    cv2.namedWindow(WINDOW, cv2.WINDOW_NORMAL)
    print(
        "Keys: n next · p prev · d=predictions · g=ground truth · b=both · q=quit\n"
        f"Val images: {len(paths)} · weights: {weights.name}\n"
        f"Predictions: up to {max_boxes} boxes"
        + (
            f", same-class NMS IoU>={nms_iou} keeps larger"
            if nms_iou is not None and nms_iou > 0
            else ""
        )
    )

    while True:
        path = paths[index]
        frame, pred_count = frame_for_image(
            model,
            path,
            spec,
            mode,
            max_boxes=max_boxes,
            min_conf=min_conf,
            infer_conf=infer_conf,
            nms_iou=nms_iou,
        )
        if frame is None:
            print(f"Skip unreadable: {path}", file=sys.stderr)
            index = (index + 1) % len(paths)
            continue

        mode_label = {OverlayMode.PRED: "pred", OverlayMode.GT: "gt", OverlayMode.BOTH: "gt+pred"}[mode]
        bar = np.zeros((36, frame.shape[1], 3), dtype=np.uint8)
        pred_note = f"  showing {pred_count} pred box(es)" if mode != OverlayMode.GT else ""
        cv2.putText(
            bar,
            f"[{index + 1}/{len(paths)}] {path.name}  mode={mode_label}{pred_note}",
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


def save_to_dir(
    task_key: str,
    weights: Path,
    out_dir: Path,
    *,
    gt_only: bool,
    pred_only: bool,
    max_boxes: int,
    min_conf: float,
    infer_conf: float,
    nms_iou: float | None,
) -> int:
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
            result = model.predict(source=str(img_path), save=False, imgsz=640, conf=infer_conf, verbose=False)[0]
            topk = select_detection_indices(
                result, max_boxes=max_boxes, min_conf=min_conf, nms_iou=nms_iou
            )
            pred = draw_pred_boxes(bgr, result, spec.class_labels, topk)
            cv2.imwrite(str(out_dir / f"{img_path.stem}_pred.jpg"), pred)
    print(f"Saved under {out_dir}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Preview val images with boxes (OpenCV, in-memory)")
    parser.add_argument("task", choices=sorted(TASKS.keys()))
    parser.add_argument("--weights", type=Path, default=None)
    parser.add_argument("--run-name", default=None, help="Run under runs/detect (default: <task>_smoke_test)")
    parser.add_argument(
        "--max-boxes",
        type=int,
        default=DEFAULT_MAX_BOXES,
        help="Show at most this many predictions per image (top confidence first, default 5)",
    )
    parser.add_argument(
        "--min-conf",
        type=float,
        default=DEFAULT_MIN_CONF,
        help="Extra floor before top-K (default 0; raise e.g. 0.01 to drop weak hits)",
    )
    parser.add_argument(
        "--infer-conf",
        "--conf",
        type=float,
        default=DEFAULT_INFER_CONF,
        dest="infer_conf",
        help="Internal YOLO conf passed to predict (keep low; use --max-boxes to cap display)",
    )
    parser.add_argument("--gt-only", action="store_true", help="Start in ground-truth mode")
    parser.add_argument(
        "--save-dir",
        type=Path,
        default=None,
        help="Optional: write JPGs here (default: do not save)",
    )
    parser.add_argument("--pred-only", action="store_true", help="With --save-dir, skip GT files")
    parser.add_argument(
        "--nms-iou",
        type=float,
        default=DEFAULT_NMS_IOU,
        help="Same-class IoU threshold: keep larger box, drop smaller (default 0.7)",
    )
    parser.add_argument("--no-nms", action="store_true", help="Disable same-class overlap merge")
    args = parser.parse_args()
    nms_iou = None if args.no_nms else args.nms_iou

    weights = resolve_weights(args.task, args.weights, args.run_name)

    if args.save_dir is not None:
        return save_to_dir(
            args.task,
            weights,
            args.save_dir.resolve(),
            gt_only=args.gt_only,
            pred_only=args.pred_only,
            max_boxes=args.max_boxes,
            min_conf=args.min_conf,
            infer_conf=args.infer_conf,
            nms_iou=nms_iou,
        )

    initial = OverlayMode.GT if args.gt_only else OverlayMode.PRED
    return run_interactive(
        args.task,
        weights,
        max_boxes=args.max_boxes,
        min_conf=args.min_conf,
        infer_conf=args.infer_conf,
        nms_iou=nms_iou,
        initial_mode=initial,
    )


if __name__ == "__main__":
    sys.exit(main())
