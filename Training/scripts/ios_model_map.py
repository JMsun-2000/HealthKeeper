"""Single source of truth aligned with HealthKeeper iOS app."""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

TRAINING_ROOT = Path(__file__).resolve().parents[1]
REPO_ROOT = TRAINING_ROOT.parent
IOS_APP_DIR = REPO_ROOT / "HealthKeeper"

IMG_SIZE = 640

# Post-processing parity: HealthKeeper/Services/YOLODetector.swift (YOLOPostProcessingDefaults)
INFER_CONF = 0.001  # YOLO predict conf / minimum raw anchor score
MIN_CONF = 0.01  # floor before same-class NMS and top-K
SAME_CLASS_NMS_IOU = 0.7  # same-class overlap: keep larger box
MAX_DETECTIONS = 5  # top-K by confidence after NMS


@dataclass(frozen=True)
class TaskSpec:
    key: str
    data_yaml: Path
    ios_bundle_name: str  # TeethYOLO / FaceYOLO (no extension)
    class_labels: tuple[str, ...]


TASKS: dict[str, TaskSpec] = {
    "teeth": TaskSpec(
        key="teeth",
        data_yaml=TRAINING_ROOT / "teeth" / "data.yaml",
        ios_bundle_name="TeethYOLO",
        class_labels=("蛀牙", "牙菌斑", "食物残渣", "牙龈出血", "牙结石"),
    ),
    "face": TaskSpec(
        key="face",
        data_yaml=TRAINING_ROOT / "face" / "data.yaml",
        ios_bundle_name="FaceYOLO",
        class_labels=("眼底充血", "眼底清澈", "嘴唇发白", "嘴唇发紫", "嘴唇红润"),
    ),
    "honglingjing": TaskSpec(
        key="honglingjing",
        data_yaml=TRAINING_ROOT / "honglingjing" / "data.yaml",
        ios_bundle_name="HonglingjingYOLO",
        class_labels=("佩戴红领巾", "未佩戴红领巾", "打闹行为"),
    ),
}
