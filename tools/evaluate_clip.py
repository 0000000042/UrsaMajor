"""Evaluate the original CLIP detector on a fixed balanced GRIP test-set subset.

The optional network step reads selected ZIP members through HTTP range requests.
Images remain in the user-selected cache and retain their upstream usage terms.
"""
import argparse
import csv
import hashlib
import io
import json
import sys
import threading
import time
import zipfile
import zlib
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))
from clipdet_app import Detector


ARCHIVE = "https://www.grip.unina.it/download/prog/DMimageDetection/test_set.zip"
GROUPS = (
    "real_coco_valid", "real_imagenet_val", "real_ffhq", "real_lsun",
    "sdxl_cocoval", "dalle3_cocoval", "stable_diffusion_256", "glide_text2img_valid",
)
PER_GROUP_SPLIT = 12


def manifest(entries):
    rows = []
    for group in GROUPS:
        pools = [[], []]
        for entry in entries:
            path = Path(entry.filename)
            if path.parent.as_posix() != f"test_set/{group}" or entry.is_dir():
                continue
            # Repeated source stems (where available) stay in the same partition.
            key = hashlib.sha256(path.stem.encode()).hexdigest()
            pools[int(key[:2], 16) % 2].append((key, path.name, entry.CRC))
        for split, pool in zip(("calibration", "evaluation"), pools):
            if len(pool) < PER_GROUP_SPLIT:
                raise ValueError(f"Dataset group is unavailable: {group}")
            for _, name, crc in sorted(pool)[:PER_GROUP_SPLIT]:
                rows.append(dict(group=group, split=split, name=name, crc=crc))
    return rows


def fetch(cache):
    from remotezip import RemoteZip
    local = threading.local()
    with RemoteZip(ARCHIVE, timeout=60) as archive:
        rows = manifest(archive.infolist())

    def obtain(row):
        group, name = row["group"], row["name"]
        output = cache / group / name
        output.parent.mkdir(exist_ok=True, parents=True)
        if output.is_file() and zlib.crc32(output.read_bytes()) == row["crc"]:
            return
        if not hasattr(local, "archive"):
            local.archive = RemoteZip(ARCHIVE, timeout=60)
        for attempt in range(3):
            try:
                payload = local.archive.read(f"test_set/{group}/{name}")
                if zlib.crc32(payload) != row["crc"]:
                    raise ValueError(f"Corrupt image: {name}")
                output.write_bytes(payload)
                return
            except (OSError, zipfile.BadZipFile):
                if attempt == 2:
                    raise
                time.sleep(1)
    with ThreadPoolExecutor(max_workers=4) as executor:
        list(executor.map(obtain, rows))
    (cache / "manifest.json").write_text(json.dumps(rows, indent=2), encoding="utf-8")
    print(f"Verified {len(rows)} samples", flush=True)


def accuracy(rows, threshold):
    values = np.asarray([r["score"] for r in rows])
    truth = np.asarray([not r["group"].startswith("real_") for r in rows])
    pred = values > threshold
    return dict(real_recall=float((~pred[~truth]).mean()), fake_recall=float(pred[truth].mean()),
                accuracy=float((pred == truth).mean()))


def evaluate(model, cache, out):
    rows = json.loads((cache / "manifest.json").read_text(encoding="utf-8"))
    det = Detector(model)
    with out.open("w", newline="", encoding="utf-8") as file:
        writer = csv.DictWriter(file, fieldnames=["group", "split", "name", "crc", "score"])
        writer.writeheader()
        for row in rows:
            data = (cache / row["group"] / row["name"]).read_bytes()
            if zlib.crc32(data) != row["crc"]:
                raise ValueError(f"Corrupt cached image: {row['name']}")
            with Image.open(io.BytesIO(data)) as image:
                row["score"] = float(det.llr([ImageOps.exif_transpose(image)])[0])
            writer.writerow(row)
            file.flush()
    cal = [r for r in rows if r["split"] == "calibration"]
    test = [r for r in rows if r["split"] == "evaluation"]
    # Fix the search grid and tie-breaking before looking at evaluation labels.
    grid = np.arange(-3, 3.01, .1)
    threshold = round(float(max(grid, key=lambda x: (accuracy(cal, x)["accuracy"], -abs(x)))), 1)
    print(json.dumps({"threshold": threshold, "n_per_split": len(cal),
                      "cal_default": accuracy(cal, 0), "cal_tuned": accuracy(cal, threshold),
                      "test_default": accuracy(test, 0), "test_tuned": accuracy(test, threshold)}, indent=2))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cache", type=Path)
    parser.add_argument("--fetch", action="store_true")
    parser.add_argument("--model", type=Path)
    parser.add_argument("--scores", type=Path, default=Path("grip-scores.csv"))
    args = parser.parse_args()
    if args.fetch:
        fetch(args.cache)
    if args.model:
        evaluate(args.model, args.cache, args.scores)
    if not (args.model or args.fetch):
        parser.error("Supply --fetch or --model.")
