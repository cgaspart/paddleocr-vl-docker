"""Downloads every model a PaddleX pipeline config names, verifies checksums when provided, and fails if missing."""
import hashlib
import os
import sys

import yaml
from paddlex.inference.utils.official_models import official_models


def model_names(node):
    if isinstance(node, dict):
        if "model_name" in node:
            yield node["model_name"]
        for value in node.values():
            yield from model_names(value)
    elif isinstance(node, list):
        for value in node:
            yield from model_names(value)


def dir_sha256(root: str) -> str:
    """Deterministic SHA-256 digest over relative file paths and contents inside a model directory."""
    digest = hashlib.sha256()
    for base, dirs, files in os.walk(root):
        dirs.sort()
        files.sort()
        for fname in files:
            full = os.path.join(base, fname)
            rel = os.path.relpath(full, root).replace(os.sep, "/")
            digest.update(rel.encode("utf-8") + b"\0")
            with open(full, "rb") as fh:
                while chunk := fh.read(1 << 20):
                    digest.update(chunk)
            digest.update(b"\0")
    return digest.hexdigest()


def load_checksums(path: str | None) -> dict[str, str]:
    if not path or not os.path.isfile(path):
        return {}
    expected: dict[str, str] = {}
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            sha, name = line.split(None, 1)
            expected[name.strip()] = sha.strip().lower()
    return expected


def main(argv: list[str]) -> int:
    if not argv:
        sys.exit("usage: fetch_models.py <pipeline.yaml> [checksums.sha256]")
    with open(argv[0], encoding="utf-8") as f:
        names = sorted(set(model_names(yaml.safe_load(f))))
    checksums_path = argv[1] if len(argv) > 1 else os.environ.get("MODEL_CHECKSUMS")
    expected = load_checksums(checksums_path)
    for name in names:
        path = official_models[name]  # downloads it on first access
        if not os.path.isdir(path) or not os.listdir(path):
            sys.exit(f"{name}: nothing at {path}")
        actual = dir_sha256(path)
        if expected:
            want = expected.get(name)
            if want is None:
                sys.exit(f"{name}: missing expected SHA-256 entry in {checksums_path} (got {actual})")
            if actual != want:
                sys.exit(f"{name}: SHA-256 mismatch (expected {want}, got {actual})")
        print(f"{actual}  {name}  {path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
