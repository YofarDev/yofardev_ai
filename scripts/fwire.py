"""Wire a generated feature module into the app (used by fgen.sh).

Inserts, at the `// fgen:` markers:
  lib/core/di/service_locator.dart        import + register<Feature>Feature(getIt);
  lib/core/router/app_router.dart         import + ...<feature>Routes(getIt),
  lib/core/router/route_constants.dart    static const String <feature> = '/<snake>';
  test/core/di/service_locator_test.dart  imports + repository resolution check,
                                          and (optional marker) the fresh-cubit check

Usage:
  fwire.py check APP_ROOT SNAKE PASCAL CAMEL PROJECT   # before generation
  fwire.py apply APP_ROOT SNAKE PASCAL CAMEL PROJECT   # after publishing
  fwire.py apply --target DIR APP_ROOT SNAKE PASCAL CAMEL PROJECT
      # same, but on copies kept in DIR (seeded from APP_ROOT): the app is not
      # touched. Several features can be applied one after the other to the
      # same DIR; fgen --batch publishes DIR's files afterwards.
  ... add --screen-only (anywhere) for a feature with a module routes function
      only (no register function, no repository, no cubit): wires just the
      router and the route constant; the DI markers are neither required nor
      touched.

`check` runs before anything is written: it exits 1 on a route-constant
collision and 3 when a marker is missing (naming the marker line to add), so
fgen never publishes a half-wired feature.
`apply` wires every file whose marker exists and prints the exact manual edit
for any file without one (a marker removed after `check`); it exits 2 when
something was left to do by hand.
Optional markers (`// fgen:route-cubits`, added after the first apps were
generated) are never required: without one, `apply` prints the line to add as
a note and still exits 0.
Prints the paths it changed (one per line, prefixed `wired:`) so the caller
can format them.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path


def plan(snake: str, pascal: str, camel: str, project: str,
         screen_only: bool = False) -> list[dict]:
    module = f"features/{snake}/{snake}_module.dart"
    steps = [
        {
            "path": "lib/core/di/service_locator.dart",
            "marker": "// fgen:register-features",
            "imports": [f"import '../../{module}';"],
            "line": f"register{pascal}Feature(getIt);",
        },
        {
            "path": "lib/core/router/app_router.dart",
            "marker": "// fgen:routes",
            "imports": [f"import '../../{module}';"],
            "line": f"...{camel}Routes(getIt),",
        },
        {
            "path": "lib/core/router/route_constants.dart",
            "marker": "// fgen:route-constants",
            "imports": [],
            "line": f"static const String {camel} = '/{snake}';",
        },
        {
            "path": "test/core/di/service_locator_test.dart",
            "marker": "// fgen:resolve",
            "imports": [
                f"import 'package:{project}/features/{snake}/data/repositories/{snake}_repository_impl.dart';",
                f"import 'package:{project}/features/{snake}/domain/repositories/{snake}_repository.dart';",
            ],
            "line": f"expect(getIt<{pascal}Repository>(), isA<{pascal}RepositoryImpl>());",
        },
        {
            "path": "test/core/di/service_locator_test.dart",
            "marker": "// fgen:route-cubits",
            "imports": [
                f"import 'package:{project}/features/{snake}/presentation/bloc/{snake}_cubit.dart';",
            ],
            "line": f"expectFreshInstances<{pascal}Cubit>();",
            "optional": True,
        },
    ]
    if screen_only:
        # No registrations, repository or cubit: only the route is wired.
        di_paths = {"lib/core/di/service_locator.dart", "test/core/di/service_locator_test.dart"}
        steps = [s for s in steps if s["path"] not in di_paths]
    return steps


def read(path: Path) -> str:
    # open(newline="") keeps CRLF intact on every Python (Path.read_text only
    # takes newline= from 3.13, and `uv run --no-project` pins no version).
    if not path.exists():
        return ""
    with path.open(encoding="utf-8", newline="") as handle:
        return handle.read()


def write(path: Path, text: str) -> None:
    with path.open("w", encoding="utf-8", newline="") as handle:
        handle.write(text)


def marker_line(text: str, marker: str) -> str | None:
    return next((ln.rstrip("\r") for ln in text.split("\n") if ln.strip() == marker), None)


def add_imports(text: str, imports: list[str]) -> str:
    missing = [i for i in imports if i not in text]
    if not missing:
        return text
    lines = text.split("\n")
    last = -1
    n = 0
    while n < len(lines):
        if lines[n].startswith("import "):
            while n < len(lines) and ";" not in lines[n]:
                n += 1  # multi-line directive: run to its closing `;`
            last = n
        n += 1
    cr = "\r" if "\r\n" in text else ""  # keep the file's own line endings
    lines[last + 1:last + 1] = [m + cr for m in missing]
    return "\n".join(lines)


def route_constant_exists(constants: Path, camel: str) -> bool:
    return re.search(rf"\bstatic const String {re.escape(camel)}\b", read(constants)) is not None


def apply_feature(app: Path, snake: str, pascal: str, camel: str, project: str,
                  screen_only: bool = False, target: Path | None = None
                  ) -> tuple[list[str], list[str], list[str]]:
    """Wires one feature; returns (wired paths, optional notes, manual edits).

    With `target`, the wiring files are read from and written to that
    directory (a staged copy, seeded from `app` for a file not yet there)
    instead of the app, so a caller can apply several features to staged
    copies and publish them afterwards (fgen --batch).
    """
    root = target if target is not None else app
    wired: list[str] = []
    manual: list[str] = []
    notes: list[str] = []
    for step in plan(snake, pascal, camel, project, screen_only):
        path = root / step["path"]
        if target is not None and not path.exists() and (app / step["path"]).exists():
            path.parent.mkdir(parents=True, exist_ok=True)
            write(path, read(app / step["path"]))
        text = read(path)
        eol = "\r\n" if "\r\n" in text else "\n"
        marker = marker_line(text, step["marker"])
        if marker is None:
            (notes if step.get("optional") else manual).append(
                f"  {step['path']}: no '{step['marker']}' marker. Add"
                + "".join(f"\n      {i}" for i in step["imports"])
                + f"\n      {step['line']}"
            )
            continue
        indent = marker[: len(marker) - len(marker.lstrip())]
        text = text.replace(marker, f"{indent}{step['line']}{eol}{marker}", 1)
        write(path, add_imports(text, step["imports"]))
        wired.append(step["path"])
    return wired, notes, manual


def main(argv: list[str]) -> int:
    screen_only = "--screen-only" in argv
    argv = [a for a in argv if a != "--screen-only"]
    target: Path | None = None
    if "--target" in argv:
        at = argv.index("--target")
        if at + 1 >= len(argv):
            print(__doc__, file=sys.stderr)
            return 64
        target = Path(argv[at + 1])
        argv = argv[:at] + argv[at + 2:]
    if len(argv) != 6 or argv[0] not in {"check", "apply"} or (target and argv[0] != "apply"):
        print(__doc__, file=sys.stderr)
        return 64
    mode, root, snake, pascal, camel, project = argv
    app = Path(root)
    steps = plan(snake, pascal, camel, project, screen_only)

    constants = app / "lib/core/router/route_constants.dart"
    if target is not None and (target / "lib/core/router/route_constants.dart").exists():
        constants = target / "lib/core/router/route_constants.dart"
    if re.search(rf"\bstatic const String {re.escape(camel)}\b", read(constants)):
        print(f"Route constant 'Routes.{camel}' already exists in {constants}.", file=sys.stderr)
        return 1
    if mode == "check":
        absent = [s for s in steps
                  if not s.get("optional") and marker_line(read(app / s["path"]), s["marker"]) is None]
        if absent:
            print("Missing fgen markers (add each line where new entries belong, then re-run):",
                  file=sys.stderr)
            print("\n".join(f"  {s['path']}: {s['marker']}" for s in absent), file=sys.stderr)
            return 3
        return 0

    wired, notes, manual = apply_feature(app, snake, pascal, camel, project, screen_only, target)
    for path in wired:
        print(f"wired: {path}")
    if notes:
        print("Optional, by hand (marker missing):")
        print("\n".join(notes))
    if manual:
        print("Wire these by hand (markers missing):", file=sys.stderr)
        print("\n".join(manual), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
