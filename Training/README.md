# HealthKeeper — YOLO training (maps 1:1 to iOS)

**Quick command list:** see **[USAGE.md](USAGE.md)** (label · validate · train · visualize · export).

This folder trains two separate YOLOv8 models that match the Swift app:

| Task | Put data here | iOS bundle | Class ids (`Detection.swift`) |
|------|----------------|------------|-------------------------------|
| Teeth | `teeth/` | `TeethYOLO.mlpackage` | 0 蛀牙, 1 牙菌斑, 2 食物残渣, 3 牙龈出血, 4 牙结石 |
| Face | `face/` | `FaceYOLO.mlpackage` | 0 眼睛, 1 鼻子, 2 嘴唇 |

Inference settings in the app: **640×640**, **NMS in app** → export with **`nms=False`**.

---

## 1. Folder layout (where to drop your data)

For each task (`teeth` and `face`), use the same YOLO layout:

```text
Training/
  teeth/
    data.yaml
    images/train/     ← your .jpg / .png
    images/val/
    labels/train/     ← one .txt per image (same base name)
    labels/val/
  face/
    data.yaml
    images/train/
    images/val/
    labels/train/
    labels/val/
```

**Label format** (one line per box):

```text
<class_id> <x_center> <y_center> <width> <height>
```

All coordinates normalized **0–1** relative to image size.  
Example: `1 0.52 0.61 0.08 0.06` → class **牙菌斑** on teeth model.

Image `teeth/images/train/photo001.jpg` → label `teeth/labels/train/photo001.txt`.

### Easier labeling: top-left **pixels** → YOLO (automatic)

If your tool gives **top-left** `(x, y)` plus **width/height in pixels**, use the converter (reads image size for you):

**One box:**

```bash
python scripts/pixel_to_yolo.py teeth box \
  --image teeth/images/train/photo001.jpg \
  --class-id 1 --x 360 --y 330 --width 64 --height 36
```

**Many boxes (spreadsheet):** save CSV with header  
`image,class_id,x,y,width,height` then:

```bash
python scripts/pixel_to_yolo.py teeth csv my_annotations.csv
python main.py validate teeth
```

Example row: `teeth/images/train/photo001.jpg,1,360,330,64,36`  
Add `--dry-run` to preview lines without writing files. Use `box --append` for a second box on the same image.

### Visual labeling (draw boxes in a window)

Opens each **unlabeled** image; pick a class (colored button), drag a rectangle, **Save labels** or **Save & next**. Writes `labels/.../*.txt` only — **does not edit the image**.

```bash
python main.py label teeth
python main.py label face --split train
python main.py label teeth --image teeth/images/train/photo001.jpg
python main.py label teeth --all   # edit images that already have labels
```

Uses an **OpenCV** window (avoids macOS Tk crashes). Run from Terminal:

```bash
.venv/bin/python main.py label teeth
```

**Drag** = draw box · **0–3** = class · **u** = undo · **s** = save · **Enter** = save & next · **n** = skip · **q** = quit

---

## 2. One-time setup (Mac, Apple Silicon)

You can work in **either** workspace:

- Open the whole repo `HealthKeeper/` (iOS + Training), or  
- Open **`Training/` alone** in another Cursor window — same files, same `.venv`.

Training is just a subfolder; a second window does **not** fix pip by itself. The error below is **SSL certificate trust** on your Mac/network.

**Cursor / IDE:** open `Training/`, select interpreter `Training/.venv/bin/python`, then either:

- **Run ▶** on `main.py` (edit `IDE_*` at the top of the file), or  
- **Run and Debug** → pick a config from `.vscode/launch.json` (e.g. **Training: setup**).

**Terminal:**

```bash
cd Training
python3 main.py setup --no-upgrade-pip
# Core ML export later (optional):
python3 main.py setup --no-upgrade-pip --with-export
```

**What gets installed:** one package in `requirements-train.txt` — **`ultralytics`** — which pulls **PyTorch**, OpenCV, NumPy, etc. You do **not** need TensorFlow. **`coremltools`** is only for `main.py export` (iOS).

`setup` builds a CA bundle from macOS Keychain (Autodesk forward-trust CAs) and retries with `--trusted-host` if verify fails.

After setup, the same interpreter is `Training/.venv/bin/python` (no need to `source activate` if you always use that interpreter in the IDE).

Uses **PyTorch MPS** when available (M-series Mac). Your M5 Pro / 48 GB is fine for **`yolov8n`** prototype runs.

### If setup fails with `CERTIFICATE_VERIFY_FAILED`

Your log shows pip cannot verify `files.pythonhosted.org` (often corporate HTTPS inspection or macOS Python missing root certs). Try **in order**:

1. **Install Certificates** (if you use python.org Python): run  
   `Install Certificates.command` from that Python’s folder in `/Applications`.
2. **Homebrew Python** (recommended on Apple Silicon):  
   `brew install python@3.12` → `python3 main.py setup --recreate --python python3.12`
3. **Company proxy**: ask IT for the root CA `.pem`, then:  
   `export SSL_CERT_FILE=/path/to/ca.pem` and `export REQUESTS_CA_BUNDLE="$SSL_CERT_FILE"` → `python3 main.py setup`
4. **Prototype workaround** (less secure):  
   `python3 main.py setup --trusted-host --no-upgrade-pip`

### If setup fails with `503` on `files.pythonhosted.org`

Your corporate proxy may **block PyPI wheel downloads** (not a YOLO issue). `pypi.org` can work while `files.pythonhosted.org` returns 503.

**Fix:** connect to **phone hotspot or home Wi‑Fi**, run `python3 main.py setup --no-upgrade-pip` once, then switch back. Or ask IT to allow `https://files.pythonhosted.org`.

Until setup succeeds, `train.py` will fail with `No module named 'ultralytics'`.

In Cursor: **Command Palette → Python: Select Interpreter** → choose `Training/.venv/bin/python` so the terminal and notebooks use the same env.

---

## 3. Validate before training

```bash
cd Training
python main.py validate all
# or: python main.py validate teeth
```

Fix any missing label pairs or class ids outside the allowed range.

---

## 4. Train (prototype)

```bash
python main.py train teeth --device auto --epochs 80 --batch 16
python main.py train face  --device auto --epochs 80 --batch 16
```

Weights land in:

```text
Training/runs/detect/teeth_prototype/weights/best.pt
Training/runs/detect/face_prototype/weights/best.pt
```

If MPS runs out of memory: `--batch 8` or `--device cpu`.

All-in-one (validate → train → export):

```bash
python main.py prototype teeth --epochs 50 --batch 8
```

---

## 5. Export Core ML and install into Xcode project

```bash
python main.py export teeth
python main.py export face
```

This:

1. Exports Core ML with `imgsz=640`, `nms=False`
2. Copies to `Training/exports/<Name>.mlpackage`
3. Installs into `HealthKeeper/TeethYOLO.mlpackage` and `HealthKeeper/FaceYOLO.mlpackage`

Rebuild the iOS app on a **physical device** (camera). The orange “demo data” banner should disappear when the real model loads.

To export only (no copy into app):

```bash
python main.py export teeth --no-install
```

Custom weights path:

```bash
python main.py export teeth --weights runs/detect/teeth_prototype/weights/best.pt
```

---

## 6. Prototype data tips

- **Minimum to run the pipeline:** at least a few train + val images with matching labels (validation warns if empty).
- **Minimum to be useful:** ~50–100 labeled images per task for a smoke test; more for real accuracy.
- Keep **~80% train / 20% val**; use disjoint scenes/people in val when possible.

---

## 7. Stay in sync with iOS

If you change class names or order in the app (`HealthKeeper/Models/Detection.swift`), update:

- `Training/teeth/data.yaml` / `Training/face/data.yaml`
- `Training/scripts/ios_model_map.py`

Then retrain and re-export.
