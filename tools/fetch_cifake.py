"""Download the two pinned CIFAKE parquet splits and verify the bytes before use."""
import argparse
import hashlib
import shutil
import tempfile
from pathlib import Path
from urllib.request import urlopen


BASE = (
    "https://huggingface.co/datasets/dragonintelligence/CIFAKE-image-dataset/resolve/"
    "6eebd6090fe3c0d9d44f899a25f0a34e3c2dad31/data"
)
DIGESTS = {
    "train": "c906031ad6ac44c7d0fc21e8f9315d85cf351540b6517bd6c0de3ee2f884021b",
    "test": "7767d5285d009471175ac7985c60367d82a34088f29c67185da7af2c53b7975d",
}


def matches(path, expected):
    if not path.is_file():
        return False
    sha = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            sha.update(chunk)
    return sha.hexdigest() == expected


def fetch(folder):
    folder.mkdir(parents=True, exist_ok=True)
    for split, expected in DIGESTS.items():
        dest = folder / f"{split}.parquet"
        if matches(dest, expected):
            print(f"Verified {dest}")
            continue
        url = f"{BASE}/{split}-00000-of-00001.parquet"
        with tempfile.NamedTemporaryFile(dir=folder, delete=False) as stream:
            tmp = Path(stream.name)
        try:
            with urlopen(url, timeout=90) as response, tmp.open("wb") as stream:
                shutil.copyfileobj(response, stream)
            if not matches(tmp, expected):
                raise ValueError(f"{split} checksum mismatch")
            tmp.replace(dest)
            print(f"Verified {dest}")
        finally:
            tmp.unlink(missing_ok=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    fetch(parser.parse_args().folder)
