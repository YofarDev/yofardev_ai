# /// script
# requires-python = ">=3.13,<3.14"
# dependencies = ["numpy"]
# ///
"""Adds voices to a Phonon Core ML bundle (iOS), from their checkpoint files.

A checkpoint voice holds a speaker latent; a bundle holds that latent already
projected by the model. This does the projection that the exporter does, with
the weight read from the checkpoint, and lists the voices in bundle.json in
place of the ones it had.

Usage: coreml_voice.py <model.q8.gguf> <source bundle.json> <bundle dir> <voice.safetensors>...
"""

import hashlib
import json
import struct
import sys
from pathlib import Path

import numpy as np

WEIGHT = "speaker_wavs.output_proj.weight"
BF16 = 30
SIZES = {0: 1, 1: 1, 2: 2, 3: 2, 4: 4, 5: 4, 6: 4, 7: 1, 10: 8, 11: 8, 12: 8}


def projection(gguf):
    """The speaker projection, a tensor of the GGUF checkpoint."""
    with open(gguf, "rb") as f:
        def u32():
            return struct.unpack("<I", f.read(4))[0]

        def u64():
            return struct.unpack("<Q", f.read(8))[0]

        def string():
            return f.read(u64()).decode()

        def value(kind):
            if kind == 8:
                return string()
            if kind == 9:
                inner, count = u32(), u64()
                return [value(inner) for _ in range(count)]
            return f.read(SIZES[kind])

        if f.read(4) != b"GGUF":
            raise SystemExit(f"not a GGUF file: {gguf}")
        u32()
        tensor_count, meta_count = u64(), u64()
        meta = {}
        for _ in range(meta_count):
            key = string()
            meta[key] = value(u32())
        tensors = []
        for _ in range(tensor_count):
            name = string()
            dims = [u64() for _ in range(u32())]
            tensors.append((name, dims, u32(), u64()))
        alignment = struct.unpack("<I", meta.get("general.alignment", struct.pack("<I", 32)))[0]
        data = (f.tell() + alignment - 1) // alignment * alignment
        _, dims, kind, offset = next(t for t in tensors if t[0].endswith(WEIGHT))
        if kind != BF16:
            raise SystemExit(f"{WEIGHT} is not BF16 any more (type {kind})")
        f.seek(data + offset)
        raw = np.frombuffer(f.read(2 * dims[0] * dims[1]), dtype="<u2")
        return (raw.astype("<u4") << 16).view("<f4").reshape(dims[1], dims[0])


def latent(path):
    """A checkpoint voice: its frames, one per row."""
    raw = Path(path).read_bytes()
    size = struct.unpack("<Q", raw[:8])[0]
    header = json.loads(raw[8:8 + size])
    start, end = header["speaker_wavs"]["data_offsets"]
    values = np.frombuffer(raw[8 + size + start:8 + size + end], dtype="<f4")
    return values.reshape(header["speaker_wavs"]["shape"])[0].T


def bundle_voice(embedding):
    """The file the exporter writes for a voice."""
    data = embedding.astype("<f4").tobytes()
    header = json.dumps(
        {"emb": {"dtype": "F32", "shape": [1, *embedding.shape], "data_offsets": [0, len(data)]}},
        separators=(",", ":"),
    ).encode()
    header += b" " * (-len(header) % 8)
    return struct.pack("<Q", len(header)) + header + data


def main(gguf, source_bundle, out, voices):
    weight = projection(gguf)
    out = Path(out)
    (out / "voices").mkdir(parents=True, exist_ok=True)
    bundle = json.loads(Path(source_bundle).read_text())
    bundle["files"] = [f for f in bundle["files"] if not f["path"].startswith("voices/")]
    bundle["voices"] = []
    for path in voices:
        name = Path(path).stem
        content = bundle_voice(latent(path) @ weight.T)
        (out / "voices" / f"{name}.safetensors").write_bytes(content)
        bundle["files"].append({
            "path": f"voices/{name}.safetensors",
            "sha256": hashlib.sha256(content).hexdigest(),
            "size": len(content),
        })
        bundle["voices"].append(name)
    (out / "bundle.json").write_text(json.dumps(bundle, indent=2, ensure_ascii=False) + "\n")


if __name__ == "__main__":
    if len(sys.argv) < 5:
        raise SystemExit(__doc__)
    main(sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:])
