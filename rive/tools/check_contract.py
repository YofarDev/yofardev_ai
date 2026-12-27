"""Contract self-check of the UI kit and the scene posters against rive/CONTRACT.md.

Reads the contract's tables, runs `rive inspect --json` on rive/ui_kit, and also greps the shipped
bytes in assets/rive/ui/ so that a stale copy fails too. Exit code 1 on any mismatch. Run by
scripts/frive.sh. (`stage.riv` is built and checked by rive/ghibli/build.sh.)
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONTRACT = ROOT / "rive" / "CONTRACT.md"
errors: list[str] = []


def err(msg: str) -> None:
    errors.append(msg)


def ticks(s: str) -> list[str]:
    return re.findall(r"`([^`]+)`", s)


def table_after(text: str, heading_regex: str) -> list[list[str]]:
    """Rows (cells) of the first markdown table after the heading/line matching heading_regex."""
    m = re.search(heading_regex, text, re.M)
    assert m, heading_regex
    rows = []
    started = False
    for line in text[m.start():].splitlines()[(0 if m.group(0).startswith("|") else 1):]:
        if line.startswith("|"):
            started = True
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if set("".join(cells)) <= set("-: "):
                continue
            rows.append(cells)
        elif started:
            break
    return rows[1:]  # drop header


def parse_contract() -> dict:
    text = CONTRACT.read_text()
    ui_sec = text[text.index("## `assets/rive/ui/ui_kit.riv`"):]
    c: dict = {}
    ui: dict[str, dict] = {}
    for ab, size, prop, typ, vals in table_after(ui_sec, r"^\| Artboard"):
        a = ui.setdefault(ticks(ab)[0], {"size": tuple(int(v) for v in size.split("×")), "props": {}})
        values = [v.strip() for v in vals.split(",")] if typ == "enum" else None
        a["props"][ticks(prop)[0]] = (typ, values)
    c["ui"] = ui
    c["ui_max"] = int(re.search(r"`ui_kit.riv` must stay at or under (\d+) KB", text).group(1)) * 1024
    m = re.search(r"\*\*Scene posters:\*\* `assets/rive/posters/<sceneId>.webp`.*?(\d+)×(\d+), at most (\d+) KB", text, re.S)
    c["poster"] = (int(m.group(1)), int(m.group(2)), int(m.group(3)) * 1024)
    return c


def inspect(project: Path) -> dict:
    out = subprocess.run(["rive", "inspect", str(project), "--json"], capture_output=True, text=True, check=True)
    return json.loads(out.stdout)


def nodes(o: object, typ: str | None = None) -> list[dict]:
    found = []
    if isinstance(o, dict):
        if typ is None or o.get("type") == typ:
            found.append(o)
        for v in o.values():
            found += nodes(v, typ)
    elif isinstance(o, list):
        for v in o:
            found += nodes(v, typ)
    return found


TYPE_OF = {"enum": "ViewModelPropertyEnumCustom", "number": "ViewModelPropertyNumber", "trigger": "ViewModelPropertyTrigger",
           "color": "ViewModelPropertyColor", "boolean": "ViewModelPropertyBoolean"}
# rive_native 0.1.11's Drawable::onAddedDirty rejects additive (12), although
# CLI 1.7.0 accepts and renders it. One such shape makes the entire file null
# on import. Keep this aligned with the runtime before using newer blend modes.
NATIVE_BLEND_MODES = {3, *range(14, 29)}


def check_common(label: str, j: dict, artboard: str, sm: str, vm_name: str) -> tuple[dict, dict]:
    if j.get("problems"):
        err(f"{label}: inspect problems: {j['problems']}")
    if any(n.get("type", "").endswith("ImageAsset") or n.get("type") == "Image" for n in nodes(j)):
        err(f"{label}: embedded raster image (budget: vector only)")
    checked_shapes: set[str] = set()
    for n in nodes(j, "Shape"):
        shape_id = n.get("id")
        if shape_id is None or shape_id in checked_shapes:
            continue
        checked_shapes.add(shape_id)
        mode = n.get("blendModeValue")
        if isinstance(mode, int) and mode not in NATIVE_BLEND_MODES:
            err(f"{label}: `{n.get('name', n.get('id'))}` uses blend mode {mode}, unsupported by rive_native 0.1.11")
    abs_ = [a for a in j["artboards"] if a.get("name") == artboard]
    if len(abs_) != 1:
        err(f"{label}: expected one artboard `{artboard}`, got {[a.get('name') for a in j['artboards']]}")
        return {}, {}
    ab = abs_[0]
    sms = {s["id"]: s for s in nodes(ab, "StateMachine")}
    if sms.get(ab.get("defaultStateMachineId"), {}).get("name") != sm:
        err(f"{label}: default state machine is not `{sm}`")
    vms = {v["id"]: v for v in nodes(j["roots"], "ViewModel")}
    vm = vms.get(ab.get("viewModelId"))
    if not vm or vm.get("name") != vm_name:
        err(f"{label}: artboard view model is not `{vm_name}`")
        return ab, {}
    return ab, vm


def vm_props(j: dict, vm: dict) -> dict[str, tuple[str, list[str] | None]]:
    enums = {e["id"]: [v["key"] for v in e.get("children", []) if v.get("type") == "DataEnumValue"]
             for e in nodes(j["roots"], "DataEnumCustom")}
    out = {}
    for p in vm.get("children", []):
        if not p.get("type", "").startswith("ViewModelProperty"):
            continue
        out[p["name"]] = (p["type"], enums.get(p.get("enumId")))
    return out


def check_riv_bytes(path: Path, names: list[str]) -> None:
    if not path.exists():
        err(f"missing built file {path.relative_to(ROOT)}")
        return
    blob = path.read_bytes()
    for n in names:
        if n.encode() not in blob:
            err(f"{path.relative_to(ROOT)}: name `{n}` not found in the built bytes (stale build?)")


def check_ui_kit(c: dict) -> None:
    """Every UI-kit artboard: size, SM `Main`, VM `<Artboard>VM`, properties in contract order,
    no events/listeners, and every property actually consumed by a bind in the source RML."""
    proj = ROOT / "rive" / "ui_kit"
    if not proj.exists():
        err("ui_kit: no project at rive/ui_kit")
        return
    j = inspect(proj)
    got_boards = [a.get("name") for a in j["artboards"]]
    if sorted(got_boards) != sorted(c["ui"]):
        err(f"ui_kit: artboards {got_boards} != contract {list(c['ui'])}")
    src = ET.parse(proj / "ui_kit.rml").getroot()
    vm_ids = {v.get("name"): v.get("id") for v in src.findall("ViewModel")}
    for name, spec in c["ui"].items():
        ab, vm = check_common(f"ui_kit/{name}", j, name, "Main", f"{name}VM")
        if not ab:
            continue
        if (ab.get("width"), ab.get("height")) != spec["size"]:
            err(f"ui_kit/{name}: size {ab.get('width')}x{ab.get('height')} != contract {spec['size']}")
        if nodes(ab, "Event") or any(n.get("type", "").startswith("StateMachineListener") for n in nodes(ab)):
            err(f"ui_kit/{name}: has Rive events or listeners (the contract forbids both)")
        if not vm:
            continue
        got = vm_props(j, vm)
        if list(got) != list(spec["props"]):
            err(f"ui_kit/{name}: properties {list(got)} != contract order {list(spec['props'])}")
        for prop, (typ, vals) in spec["props"].items():
            if prop not in got:
                continue
            gtyp, gvals = got[prop]
            if gtyp != TYPE_OF[typ]:
                err(f"ui_kit/{name}: `{prop}` is {gtyp}, contract says {typ}")
            if vals is not None and gvals != vals:
                err(f"ui_kit/{name}: `{prop}` enum values {gvals} != contract {vals}")
        # binding proof in the source: each property feeds at least one DataBindContext
        board = next(a for a in src.findall("Artboard") if a.get("name") == name)
        vm_el = next(v for v in src.findall("ViewModel") if v.get("name") == f"{name}VM")
        used = {dbc.get("sourcePathIds", "").split("-")[-1] for dbc in board.iter("DataBindContext")
                if dbc.get("sourcePathIds", "").startswith(vm_ids[f"{name}VM"] + "-")}
        for p in vm_el:
            if p.tag.startswith("ViewModelProperty") and p.get("id") not in used:
                err(f"ui_kit/{name}: `{p.get('name')}` is declared but nothing binds to it")
    check_riv_bytes(ROOT / "assets" / "rive" / "ui" / "ui_kit.riv",
                    [n for name, spec in c["ui"].items() for n in (name, f"{name}VM", *spec["props"])] + ["Main"])
    out = ROOT / "assets" / "rive" / "ui" / "ui_kit.riv"
    if out.exists() and out.stat().st_size > c["ui_max"]:
        err(f"ui_kit.riv is {out.stat().st_size} bytes, budget {c['ui_max']}")


def check_posters(c: dict) -> None:
    w, h, budget = c["poster"]
    posters = sorted((ROOT / "assets" / "rive" / "posters").glob("*.webp"))
    if not posters:
        err("no scene poster in assets/rive/posters")
    for poster in posters:
        size, dims = poster.stat().st_size, webp_size(poster)
        if dims != (w, h) or size > budget:
            err(f"{poster.relative_to(ROOT)}: {dims} {size} B (contract {w}x{h}, <= {budget} B)")


def webp_size(path: Path) -> tuple[int, int] | None:
    b = path.read_bytes()
    if b[:4] != b"RIFF" or b[8:12] != b"WEBP":
        return None
    chunk = b[12:16]
    if chunk == b"VP8X":
        return 1 + int.from_bytes(b[24:27], "little"), 1 + int.from_bytes(b[27:30], "little")
    if chunk == b"VP8L":
        v = int.from_bytes(b[21:25], "little")
        return (v & 0x3FFF) + 1, ((v >> 14) & 0x3FFF) + 1
    if chunk == b"VP8 ":
        return int.from_bytes(b[26:28], "little") & 0x3FFF, int.from_bytes(b[28:30], "little") & 0x3FFF
    return None


def main() -> int:
    c = parse_contract()
    check_ui_kit(c)
    check_posters(c)
    if errors:
        print("✗ contract self-check failed:")
        for e in errors:
            print("  -", e)
        return 1
    print(f"✓ contract self-check: ui_kit ({len(c['ui'])} artboards) and the posters match rive/CONTRACT.md")
    return 0


if __name__ == "__main__":
    sys.exit(main())
