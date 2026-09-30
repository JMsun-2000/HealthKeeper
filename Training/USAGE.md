# HealthKeeper Training — command cheat sheet

Run everything from the **`Training/`** folder with the venv active:

```bash
cd Training
source .venv/bin/activate    # or: .venv/bin/python main.py …
```

Prefer **`python main.py …`** (one entry point). Same logic also lives under `scripts/` if you call those files directly.

---

## 1. One-time setup

| What | Command |
|------|---------|
| Install deps (train only) | `python main.py setup --no-upgrade-pip` |
| + Core ML export tools | `python main.py setup --no-upgrade-pip --with-export` |
| Corporate SSL issues | `python main.py setup --trusted-host --no-upgrade-pip` |

Interpreter in Cursor: **`Training/.venv/bin/python`**

---

## 2. Data layout

```text
teeth/   (or face/)
  data.yaml
  images/train/   images/val/
  labels/train/   labels/val/     ← one .txt per image, YOLO format
```

**Teeth classes (ids 0–4):** 蛀牙, 牙菌斑, 食物残渣, 牙龈出血, 牙结石  
**Face classes (0–2):** 眼睛, 鼻子, 嘴唇  

---

## 3. Labeling (create `.txt` labels)

| What | Command |
|------|---------|
| **Draw boxes (OpenCV)** — unlabeled images first | `python main.py label teeth` |
| Same, train folder only | `python main.py label teeth --split train` |
| One image | `python main.py label teeth --image teeth/images/train/photo001.jpg` |
| Edit existing labels | `python main.py label teeth --all` |

**In the window:** drag = box · **0–3** (or **0–4** teeth) = class · **u** = undo · **s** = save · **Enter** = save & next · **n** = skip · **q** = quit  

| What | Command |
|------|---------|
| **Spreadsheet → YOLO** (top-left pixels) | `python scripts/pixel_to_yolo.py teeth csv my.csv` |
| One box from pixels | `python scripts/pixel_to_yolo.py teeth box --image teeth/images/train/a.jpg --class-id 1 --x 360 --y 330 --width 64 --height 36` |
| Preview CSV without writing | add `--dry-run` |

CSV columns: `image,class_id,x,y,width,height`

---

## 4. Split val (2 images per class tag)

Moves files from `train/` → `val/` (does **not** re-sort train filenames). Picks in **sorted name order** per class (deterministic).

```bash
python main.py split-val teeth --dry-run    # preview
python main.py split-val teeth --per-class 2
python main.py validate teeth
```

One image with multiple classes counts toward each class; each file moves **once**.

---

## 5. Validate (before train)

| What | Command |
|------|---------|
| Check teeth + face | `python main.py validate all` |
| One task | `python main.py validate teeth` |

Fixes missing image/label pairs and wrong class ids.

---

## 6. Training

| What | Command |
|------|---------|
| **Smoke test** (small data) | `python main.py train teeth --device auto --epochs 10 --batch 4 --name teeth_smoke_test --no-plots` |
| Prototype | `python main.py train teeth --device auto --epochs 80 --batch 16 --name teeth_prototype` |
| OOM on MPS | `--batch 2` or `--device cpu` |
| Skip plot/font download | `--no-plots` |

**Output weights:** `runs/detect/<name>/weights/best.pt` and `last.pt` (every epoch)  
Training **shuffles batches each epoch** in memory (`--seed 0`); files on disk stay in folder order.

**Resume** (same run name as before):

```bash
python main.py train teeth --name teeth_prototype --resume --epochs 80 --batch 16 --no-plots
# or explicit checkpoint:
python main.py train teeth --resume-from runs/detect/teeth_prototype/weights/last.pt --name teeth_prototype --epochs 80
```

Training plots (if enabled): `runs/detect/<name>/` (curves, `val_batch0_*.jpg`, …)

Direct script (same as train above):

```bash
python scripts/train.py teeth --device auto --epochs 10 --batch 4 --name teeth_smoke_test --no-plots
```

---

## 7. “Testing” / inspect val (no extra JPGs)

| What | Command |
|------|---------|
| **Preview val** with boxes in a window | `python main.py visualize-val teeth --run-name teeth_smoke_test` |
| Start on ground truth | `python main.py visualize-val teeth --gt-only --run-name teeth_smoke_test` |
| Max boxes per image (top conf) | `--max-boxes 5` (default) |
| Merge same-class overlaps | default `--nms-iou 0.7` keeps **larger** box |
| **iOS parity** | Defaults live in `Training/scripts/ios_model_map.py` → `YOLOPostProcessingDefaults` in `YOLODetector.swift` (`INFER_CONF=0.001`, `MIN_CONF=0`, `MAX_DETECTIONS=5`, `SAME_CLASS_NMS_IOU=0.7`) |
| Ignore very weak hits (optional) | `--min-conf 0.01` — default **0** (only top-K limits count) |
| Low-level YOLO threshold | `--conf 0.001` or `--infer-conf` (same; use with `--max-boxes`) |

**In the window:** **d** = predictions · **g** = labels · **b** = both · **n** / **p** · **q** = quit  

Optional save to disk: `--save-dir runs/detect/my_export`

---

## 8. Predict (any image folder — ad hoc)

Uses trained `best.pt`; good for trying photos not in `val/`.

```bash
.venv/bin/yolo predict \
  model=runs/detect/teeth_smoke_test/weights/best.pt \
  source=teeth/images/val \
  imgsz=640 conf=0.25 save=False
```

To save predictions (uses disk): add `save=True project=runs/detect name=predict_teeth`

Or in Python:

```python
from ultralytics import YOLO
YOLO("runs/detect/teeth_smoke_test/weights/best.pt").predict(
    source="teeth/images/val", imgsz=640, conf=0.25, save=False
)
```

---

## 9. Export to iOS (Core ML)

| What | Command |
|------|---------|
| Export + copy into Xcode app | `python main.py export teeth --run-name teeth_smoke_test` |
| Custom weights | `python main.py export teeth --weights runs/detect/teeth_smoke_test/weights/best.pt` |
| Export only (no copy to app) | `python main.py export teeth --no-install --run-name teeth_smoke_test` |

Staged bundle: `Training/exports/TeethYOLO.mlpackage`  
Installed: `HealthKeeper/TeethYOLO.mlpackage` → rebuild app on device.

---

## 10. Full pipeline (one shot)

```bash
python main.py prototype teeth --epochs 50 --batch 8
```

Runs: **validate → train → export** (uses default run name `teeth_prototype` unless you change train flags via editing or separate steps).

---

## 11. IDE quick run (`main.py` with no args)

Edit at top of **`main.py`**: `IDE_COMMAND`, `IDE_TASK`, `IDE_EPOCHS`, … then press **Run ▶**.  
Or use **Run and Debug** → `.vscode/launch.json`.

---

## Script files (reference)

| File | Role |
|------|------|
| `main.py` | All subcommands above |
| `scripts/label_gui.py` | OpenCV labeling UI |
| `scripts/pixel_to_yolo.py` | Pixel CSV/box → YOLO txt |
| `scripts/split_val_by_class.py` | Move N images per class to val |
| `scripts/validate_dataset.py` | Dataset checks |
| `scripts/train.py` | YOLO training |
| `scripts/visualize_val.py` | Val preview window |
| `scripts/export_ios.py` | Core ML + install to app |
| `scripts/setup_env.py` | Create `.venv`, pip install |
| `scripts/ios_model_map.py` | Class names / paths (keep in sync with iOS) |

More detail: **`README.md`**
