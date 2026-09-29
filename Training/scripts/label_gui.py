#!/usr/bin/env python3
"""Draw boxes on images and save YOLO label files (OpenCV window; image unchanged)."""

from __future__ import annotations

import argparse
import sys
from dataclasses import dataclass
from pathlib import Path

import cv2
import numpy as np

_SCRIPTS_DIR = Path(__file__).resolve().parent
if str(_SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))

from ios_model_map import TASKS, TRAINING_ROOT
from pixel_to_yolo import IMAGE_EXTENSIONS, label_path_for_image, pixel_tl_to_yolo

# BGR for OpenCV
PALETTE_BGR = (
    (60, 76, 231),
    (219, 152, 52),
    (15, 196, 241),
    (113, 204, 46),
    (182, 89, 155),
    (34, 126, 230),
    (156, 188, 26),
    (92, 149, 52),
)

WINDOW = "HealthKeeper label"
MAX_DISPLAY = 1280


@dataclass
class Box:
    class_id: int
    x: float
    y: float
    w: float
    h: float


def yolo_file_to_boxes(path: Path, img_w: int, img_h: int) -> list[Box]:
    if not path.is_file():
        return []
    boxes: list[Box] = []
    for line in path.read_text(encoding="utf-8").splitlines():
        parts = line.split()
        if len(parts) != 5:
            continue
        cid = int(parts[0])
        x_c, y_c, w_n, h_n = map(float, parts[1:])
        w_px = w_n * img_w
        h_px = h_n * img_h
        x_tl = x_c * img_w - w_px / 2.0
        y_tl = y_c * img_h - h_px / 2.0
        boxes.append(Box(cid, x_tl, y_tl, w_px, h_px))
    return boxes


def iter_images(task_key: str, splits: list[str], *, unlabeled_only: bool) -> list[Path]:
    spec = TASKS[task_key]
    root = spec.data_yaml.parent.resolve()
    paths: list[Path] = []
    for split in splits:
        img_dir = root / "images" / split
        if not img_dir.is_dir():
            continue
        label_dir = root / "labels" / split
        for img in sorted(img_dir.iterdir()):
            if not img.is_file() or img.suffix.lower() not in IMAGE_EXTENSIONS:
                continue
            label = label_dir / f"{img.stem}.txt"
            if unlabeled_only and label.is_file():
                continue
            paths.append(img.resolve())
    return paths


class OpenCVLabeler:
    def __init__(self, task_key: str, image_paths: list[Path]) -> None:
        self.task_key = task_key
        self.spec = TASKS[task_key]
        self.class_names = self.spec.class_labels
        self.image_paths = image_paths
        self.index = 0

        self.bgr: np.ndarray | None = None
        self.img_w = 0
        self.img_h = 0
        self.scale = 1.0
        self.pad_x = 0
        self.pad_y = 0
        self.disp_w = 0
        self.disp_h = 0

        self.boxes: list[Box] = []
        self.selected_class = 0
        self.drag_start: tuple[int, int] | None = None
        self.drag_end: tuple[int, int] | None = None

    def _layout(self) -> None:
        assert self.bgr is not None
        self.img_h, self.img_w = self.bgr.shape[:2]
        long_edge = max(self.img_w, self.img_h)
        self.scale = min(1.0, MAX_DISPLAY / long_edge) if long_edge > 0 else 1.0
        self.disp_w = max(1, int(self.img_w * self.scale))
        self.disp_h = max(1, int(self.img_h * self.scale))
        self.pad_x = 0
        self.pad_y = 0

    def _disp_to_img(self, x: int, y: int) -> tuple[float, float]:
        ix = (x - self.pad_x) / self.scale
        iy = (y - self.pad_y) / self.scale
        return ix, iy

    def _img_to_disp(self, x: float, y: float) -> tuple[int, int]:
        return int(self.pad_x + x * self.scale), int(self.pad_y + y * self.scale)

    def _load_image(self, path: Path) -> None:
        bgr = cv2.imread(str(path), cv2.IMREAD_COLOR)
        if bgr is None:
            raise OSError(f"Could not read image: {path}")
        self.bgr = bgr
        self._layout()
        label_path = label_path_for_image(path, None)
        self.boxes = yolo_file_to_boxes(label_path, self.img_w, self.img_h)
        self.drag_start = None
        self.drag_end = None

    def _draw_frame(self, path: Path) -> np.ndarray:
        assert self.bgr is not None
        resized = cv2.resize(self.bgr, (self.disp_w, self.disp_h), interpolation=cv2.INTER_AREA)
        canvas = resized.copy()

        for box in self.boxes:
            x1, y1 = self._img_to_disp(box.x, box.y)
            x2, y2 = self._img_to_disp(box.x + box.w, box.y + box.h)
            color = PALETTE_BGR[box.class_id % len(PALETTE_BGR)]
            cv2.rectangle(canvas, (x1, y1), (x2, y2), color, 2)
            cv2.putText(
                canvas,
                str(box.class_id),
                (x1 + 4, max(y1 + 18, 18)),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.6,
                color,
                2,
                cv2.LINE_AA,
            )

        if self.drag_start and self.drag_end:
            color = PALETTE_BGR[self.selected_class % len(PALETTE_BGR)]
            cv2.rectangle(canvas, self.drag_start, self.drag_end, color, 2)

        help_y = 22
        lines = [
            f"[{self.index + 1}/{len(self.image_paths)}] {path.name}  "
            f"class={self.selected_class} ({self.class_names[self.selected_class]})  "
            f"boxes={len(self.boxes)}",
            "Drag=box  0-3=class  u=undo  s=save  Enter=save+next  n=skip  q=quit",
        ]
        for text in lines:
            cv2.putText(
                canvas,
                text,
                (8, help_y),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.5,
                (240, 240, 240),
                1,
                cv2.LINE_AA,
            )
            help_y += 22
        return canvas

    def _on_mouse(self, event: int, x: int, y: int, _flags: int, _param: object) -> None:
        if event == cv2.EVENT_LBUTTONDOWN:
            self.drag_start = (x, y)
            self.drag_end = (x, y)
        elif event == cv2.EVENT_MOUSEMOVE and self.drag_start is not None:
            self.drag_end = (x, y)
        elif event == cv2.EVENT_LBUTTONUP and self.drag_start is not None:
            x0, y0 = self.drag_start
            self.drag_start = None
            self.drag_end = None
            ix0, iy0 = self._disp_to_img(x0, y0)
            ix1, iy1 = self._disp_to_img(x, y)
            x_tl = min(ix0, ix1)
            y_tl = min(iy0, iy1)
            w = abs(ix1 - ix0)
            h = abs(iy1 - iy0)
            if w < 3 or h < 3:
                return
            x_tl = max(0.0, min(x_tl, self.img_w - 1))
            y_tl = max(0.0, min(y_tl, self.img_h - 1))
            w = min(w, self.img_w - x_tl)
            h = min(h, self.img_h - y_tl)
            self.boxes.append(Box(self.selected_class, x_tl, y_tl, w, h))

    def _save(self, path: Path) -> None:
        label_path = label_path_for_image(path, None)
        if not self.boxes:
            if label_path.is_file():
                label_path.unlink()
            print(f"Saved (no boxes): removed/empty {label_path}")
            return
        lines: list[str] = []
        for box in self.boxes:
            line, warnings = pixel_tl_to_yolo(
                box.class_id, box.x, box.y, box.w, box.h, self.img_w, self.img_h
            )
            for w in warnings:
                print(f"WARN: {path.name}: {w}", file=sys.stderr)
            lines.append(line)
        label_path.parent.mkdir(parents=True, exist_ok=True)
        label_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
        print(f"Saved {label_path} ({len(lines)} boxes)")

    def run(self) -> int:
        if not self.image_paths:
            print("No matching images.", file=sys.stderr)
            return 1

        cv2.namedWindow(WINDOW, cv2.WINDOW_NORMAL)
        cv2.setMouseCallback(WINDOW, self._on_mouse)

        while 0 <= self.index < len(self.image_paths):
            path = self.image_paths[self.index]
            try:
                self._load_image(path)
            except OSError as exc:
                print(exc, file=sys.stderr)
                self.index += 1
                continue

            while True:
                frame = self._draw_frame(path)
                cv2.imshow(WINDOW, frame)
                key = cv2.waitKey(20) & 0xFF

                if key in (ord("q"), 27):
                    cv2.destroyAllWindows()
                    return 0
                if key in (ord("0"), ord("1"), ord("2"), ord("3")):
                    cid = key - ord("0")
                    if cid < len(self.class_names):
                        self.selected_class = cid
                elif key == ord("u") and self.boxes:
                    self.boxes.pop()
                elif key == ord("s"):
                    self._save(path)
                elif key in (ord("n"),):
                    self.index += 1
                    break
                elif key in (13, ord("\r")):  # Enter = save & next
                    self._save(path)
                    self.index += 1
                    break

        cv2.destroyAllWindows()
        print("Queue finished.")
        return 0


def run_app(
    task_key: str,
    *,
    splits: list[str],
    unlabeled_only: bool,
    image: Path | None,
) -> int:
    if image is not None:
        spec = TASKS[task_key]
        root = spec.data_yaml.parent.resolve()
        img_path = (TRAINING_ROOT / image).resolve() if not image.is_absolute() else image.resolve()
        if not str(img_path).startswith(str(root)):
            print(f"Image must be under {root}", file=sys.stderr)
            return 1
        queue = [img_path]
    else:
        queue = iter_images(task_key, splits, unlabeled_only=unlabeled_only)
    return OpenCVLabeler(task_key, queue).run()


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Draw bounding boxes and save YOLO .txt (does not modify images)",
    )
    parser.add_argument("task", choices=sorted(TASKS.keys()))
    parser.add_argument(
        "--split",
        choices=("train", "val", "both"),
        default="both",
        help="Which image folders to scan (default: train + val)",
    )
    parser.add_argument(
        "--all",
        action="store_true",
        help="Include images that already have label files (edit mode)",
    )
    parser.add_argument(
        "--image",
        type=Path,
        default=None,
        help="Open one image, e.g. teeth/images/train/photo001.jpg",
    )
    args = parser.parse_args()
    splits = ["train", "val"] if args.split == "both" else [args.split]
    return run_app(
        args.task,
        splits=splits,
        unlabeled_only=not args.all,
        image=args.image,
    )


if __name__ == "__main__":
    sys.exit(main())
