#!/usr/bin/env python3
"""fdeps.py - text-based feature graph of a FlutterForge app.

Orientation, not proof: it reads imports and wiring lines, not the analyzer
(test/architecture_test.dart is the gate). Stdlib only; run from anywhere
inside an app:

    uv run --no-project scripts/fdeps.py graph [--feature F] [--json]
    uv run --no-project scripts/fdeps.py tests-for [--ref REF] [paths...]

`tests-for` is the mapping behind `ftest.sh --changed`. It prints one of
    FULL <reason>             run the full suite
    NONE                      nothing to test
    PATHS                     followed by one test path per line
and always ends with a `SUMMARY <text>` line. Rule: in doubt, FULL.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path, PurePosixPath

sys.path.insert(0, str(Path(__file__).resolve().parent))
from internal.git_changes import GitError, changed_files, git  # noqa: E402,F401

IMPORT_RE = re.compile(r"""^\s*(?:import|export)\s+['"]([^'"]+)['"]""", re.M)
DIRECTIVE_RE = re.compile(r"""^[ \t]*(?:import|export|part)(?!\s+of\b)\s+([^;]*);""", re.M)
QUOTED_RE = re.compile(r"""(['"])([^'"\n]+)\1""")
ROUTE_PATH_RE = re.compile(r"""path:\s*(Routes\.\w+|'[^']*'|"[^"]*")""")
STATE_RE = re.compile(r"\bclass\s+(\w+)\s+extends\s+(?:Cubit|Bloc)<")
REPO_RE = re.compile(r"\babstract\s+(?:interface\s+)?class\s+(I\w+Repository)\b")
REGISTER_RE = re.compile(r"\bvoid\s+(register\w+Feature)\b")
ROUTES_FN_RE = re.compile(r"^List<RouteBase>\s+(\w+Routes)\b", re.M)

FULL_FILES = {
    "pubspec.yaml", "pubspec.lock", "build.yaml", "l10n.yaml",
    "analysis_options.yaml", "test/flutter_test_config.dart",
    "lib/app.dart", "lib/main.dart",
}
FULL_DIRS = ("lib/core/", "lib/app_state/")
DOC_SUFFIXES = (".md",)


def find_root(start: Path) -> Path | None:
    cur = start.resolve()
    while True:
        if (cur / "pubspec.yaml").is_file():
            return cur
        if cur.parent == cur:
            return None
        cur = cur.parent


def read(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


def dart_files(base: Path) -> list[Path]:
    if not base.is_dir():
        return []
    return sorted(p for p in base.rglob("*.dart") if p.is_file())


def resolve_import(root: Path, pkg: str, file: Path, uri: str) -> str | None:
    """Project-relative posix path an import points to, or None."""
    if uri.startswith(f"package:{pkg}/"):
        return "lib/" + uri[len(f"package:{pkg}/"):]
    if ":" in uri:
        return None
    rel = os.path.normpath(os.path.join(os.path.dirname(file.relative_to(root).as_posix()), uri))
    return PurePosixPath(rel.replace(os.sep, "/")).as_posix()


def directive_uris(text: str) -> list[str]:
    """URIs of every import/export/part directive, including each branch of a
    conditional one (`import 'a.dart' if (dart.library.io) 'b.dart';`).
    `part of` directives are ignored: they point back at the parent."""
    uris: list[str] = []
    for m in DIRECTIVE_RE.finditer(text):
        uris.extend(u for _, u in QUOTED_RE.findall(m.group(1)))
    return uris


def imported_features(root: Path, pkg: str, file: Path) -> set[str]:
    found: set[str] = set()
    for uri in directive_uris(read(file)):
        target = resolve_import(root, pkg, file, uri)
        if target and target.startswith("lib/features/"):
            parts = target.split("/")
            if len(parts) > 3:
                found.add(parts[2])
    return found


class App:
    def __init__(self, root: Path) -> None:
        self.root = root
        m = re.search(r"^name:\s*(\S+)", read(root / "pubspec.yaml"), re.M)
        self.pkg = m.group(1) if m else ""
        fdir = root / "lib" / "features"
        self.features = sorted(p.name for p in fdir.iterdir() if p.is_dir()) if fdir.is_dir() else []
        self._uses: dict[str, set[str]] | None = None
        self._tests: dict[str, list[str]] | None = None

    # -- imports -------------------------------------------------------------
    def uses(self) -> dict[str, set[str]]:
        if self._uses is None:
            self._uses = {}
            for f in self.features:
                acc: set[str] = set()
                for file in dart_files(self.root / "lib" / "features" / f):
                    acc |= imported_features(self.root, self.pkg, file)
                acc.discard(f)
                self._uses[f] = acc & set(self.features)
        return self._uses

    def used_by(self, f: str) -> set[str]:
        return {g for g, deps in self.uses().items() if f in deps}

    def transitive_consumers(self, f: str) -> set[str]:
        seen: set[str] = set()
        todo = [f]
        while todo:
            for g in self.used_by(todo.pop()):
                if g not in seen and g != f:
                    seen.add(g)
                    todo.append(g)
        return seen

    # -- tests ---------------------------------------------------------------
    def tests(self) -> dict[str, list[str]]:
        """feature -> test paths: its own directory + outside files importing it."""
        if self._tests is None:
            result: dict[str, list[str]] = {f: [] for f in self.features}
            inside: dict[str, str] = {}
            for f in self.features:
                d = self.root / "test" / "features" / f
                if d.is_dir():
                    result[f].append(f"test/features/{f}/")
                    inside[f] = f"test/features/{f}/"
            for file in dart_files(self.root / "test"):
                rel = file.relative_to(self.root).as_posix()
                if not rel.endswith("_test.dart"):
                    continue
                for f in imported_features(self.root, self.pkg, file):
                    if f in result and not rel.startswith(inside.get(f, "\0")):
                        result[f].append(rel)
            self._tests = result
        return self._tests

    # -- wiring --------------------------------------------------------------
    def route_constants(self) -> dict[str, str]:
        text = read(self.root / "lib/core/router/route_constants.dart")
        return dict(re.findall(r"static const String (\w+)\s*=\s*'([^']*)'", text))

    def info(self, f: str) -> dict:
        base = self.root / "lib" / "features" / f
        module = base / f"{f}_module.dart"
        mtext = read(module) if module.is_file() else ""
        consts = self.route_constants()
        routes: list[str] = []
        for raw in ROUTE_PATH_RE.findall(mtext):
            if raw.startswith("Routes."):
                value = consts.get(raw[len("Routes."):], raw)
            else:
                value = raw[1:-1]
            if value not in routes:
                routes.append(value)
        locator = read(self.root / "lib/core/di/service_locator.dart")
        router = read(self.root / "lib/core/router/app_router.dart")
        m = REGISTER_RE.search(mtext)
        register = m.group(1) if m else None
        m = ROUTES_FN_RE.search(mtext)
        routes_fn = m.group(1) if m else None
        di = "-" if not register else ("yes" if f"{register}(" in locator else "no")
        nav = "-" if not routes_fn else ("yes" if f"...{routes_fn}(" in router else "no")
        states: list[str] = []
        for file in dart_files(base / "presentation" / "bloc"):
            states += STATE_RE.findall(read(file))
        repos: list[str] = []
        for file in dart_files(base / "domain" / "repositories"):
            repos += REPO_RE.findall(read(file))
        return {
            "feature": f,
            "routes": routes,
            "module": module.is_file(),
            "barrel": (base / f"{f}.dart").is_file(),
            "di": di,
            "router": nav,
            "uses": sorted(self.uses().get(f, ())),
            "used_by": sorted(self.used_by(f)),
            "state": sorted(set(states)),
            "repositories": sorted(set(repos)),
            "tests": self.tests().get(f, []),
        }

    def run_paths(self, f: str) -> list[str]:
        paths: list[str] = []
        for g in [f, *sorted(self.used_by(f))]:
            for p in self.tests().get(g, []):
                if p not in paths:
                    paths.append(p)
        return paths


def mark(value: str) -> str:
    return {"yes": "✓", "no": "✗"}.get(value, "-")


def render(info: dict, app: App) -> str:
    def line(label: str, items: list[str]) -> str:
        return f"{label:<11}{', '.join(items) if items else '—'}"

    head = (
        f"{info['feature']} — {', '.join(info['routes']) or '—'}"
        f" — DI {mark(info['di'])} — router {mark(info['router'])}"
    )
    run = app.run_paths(info["feature"])
    return "\n".join([
        head,
        line("Uses", info["uses"]),
        line("Used by", info["used_by"]),
        line("State", info["state"]),
        line("Repository", info["repositories"]),
        line("Tests", info["tests"]),
        f"{'Run':<11}" + (f"./scripts/ftest.sh {' '.join(run)}" if run else "—"),
    ])


def cmd_graph(args: argparse.Namespace) -> int:
    root = find_root(Path.cwd())
    if root is None:
        print("Could not find pubspec.yaml.", file=sys.stderr)
        return 1
    app = App(root)
    names = app.features
    if args.feature:
        if args.feature not in app.features:
            print(f"Unknown feature '{args.feature}'. Known features: {', '.join(app.features) or 'none'}")
            return 2
        names = [args.feature]
    infos = [app.info(f) for f in names]
    if args.json:
        print(json.dumps(infos, indent=2, ensure_ascii=False))
    else:
        print("\n\n".join(render(i, app) for i in infos))
    return 0


# -- tests-for ------------------------------------------------------------------

def feature_in_ref(root: Path, ref: str, feature: str) -> bool:
    res = git(root, "ls-tree", "-d", "--name-only", ref, f"lib/features/{feature}")
    return bool(res.stdout.strip())


def tests_for(root: Path, files: list[str], ref: str = "HEAD", in_git: bool = True) -> tuple[str, list[str], str]:
    """Returns (kind, paths_or_[reason], summary). kind in FULL/NONE/PATHS."""
    app = App(root)

    def full(reason: str) -> tuple[str, list[str], str]:
        return "FULL", [reason], f"{reason} → full suite"

    paths: list[str] = []
    changed_features: set[str] = set()
    direct: set[str] = set()
    transitive: set[str] = set()
    test_files: list[str] = []
    module_extra = False
    lib_changed = False
    seen_any = False

    for rel in files:
        exists = (root / rel).exists()
        name = PurePosixPath(rel).name
        if rel in FULL_FILES or rel.endswith(".arb"):
            return full(rel)
        if rel.startswith(FULL_DIRS):
            return full(rel)
        if rel.startswith("test/"):
            if rel.endswith(DOC_SUFFIXES):
                continue
            if rel.endswith("_test.dart"):
                seen_any = True
                if exists:
                    test_files.append(rel)
                continue
            return full(rel)
        if rel.startswith("lib/features/"):
            parts = rel.split("/")
            if len(parts) < 4:
                return full(rel)
            f = parts[2]
            if not (root / "lib" / "features" / f).is_dir():
                return full(rel)
            if in_git and not feature_in_ref(root, ref, f):
                return full(rel)
            seen_any = True
            lib_changed = True
            changed_features.add(f)
            if len(parts) == 4 and name == f"{f}.dart":
                transitive |= app.transitive_consumers(f)
            elif len(parts) == 4 and name == f"{f}_module.dart":
                module_extra = True
            direct |= app.used_by(f)
            continue
        if rel.startswith("lib/"):
            return full(rel)
        if rel.endswith(".dart"):
            return full(rel)
        # Non-code (docs, images, platform folders): ignored.
        if rel.endswith(DOC_SUFFIXES):
            continue

    if not seen_any:
        return "NONE", [], "nothing to test"

    ordered: list[str] = []

    def add(p: str) -> None:
        if p not in ordered:
            ordered.append(p)

    for f in sorted(changed_features):
        for p in app.tests().get(f, []):
            add(p)
    for g in sorted(direct | transitive):
        for p in app.tests().get(g, []):
            add(p)
    if module_extra:
        for p in ("test/core/di/service_locator_test.dart", "test/app_test.dart"):
            if (root / p).is_file():
                add(p)
    for p in test_files:
        add(p)
    if lib_changed and (root / "test/architecture_test.dart").is_file():
        add("test/architecture_test.dart")
    # Drop files already covered by an included directory.
    dirs = [p for p in ordered if p.endswith("/")]
    ordered = [p for p in ordered if p.endswith("/") or not any(p.startswith(d) for d in dirs)]
    if not ordered and not changed_features:
        return "NONE", [], "nothing to test (only deleted test files)"
    if not ordered:
        return full("no tests found for " + ", ".join(sorted(changed_features)))

    parts_summary: list[str] = []
    if changed_features:
        parts_summary.append(", ".join(sorted(changed_features)))
    if test_files:
        parts_summary.append(f"{len(test_files)} changed test file(s)")
    summary = " + ".join(parts_summary)
    extra = sorted((direct | transitive) - changed_features)
    if extra:
        label = "consumers" if not transitive - direct else "consumers incl. transitive"
        summary += f" (+ {label} {', '.join(extra)})"
    n = len(ordered)
    return "PATHS", ordered, f"{summary} → {n} path{'s' if n != 1 else ''}"


def cmd_tests_for(args: argparse.Namespace) -> int:
    root = find_root(Path.cwd())
    if root is None:
        print("Could not find pubspec.yaml.", file=sys.stderr)
        return 1
    ref_used = args.ref or "HEAD"
    in_git = True
    if args.paths:
        files = [os.path.relpath(os.path.abspath(p), root) for p in args.paths]
        files = [f.replace(os.sep, "/") for f in files]
        in_git = git(root, "rev-parse", "--verify", "--quiet", "HEAD^{commit}").returncode == 0
    else:
        try:
            files, ref_used, reason = changed_files(root, args.ref)
        except GitError as exc:
            print(f"fdeps: {exc}", file=sys.stderr)
            return 2
        if files is None:
            print(f"FULL {reason}")
            print(f"SUMMARY {reason} → full suite")
            return 0
    kind, items, summary = tests_for(root, files, ref_used, in_git)
    if kind == "FULL":
        print(f"FULL {items[0]}")
    elif kind == "NONE":
        print("NONE")
    else:
        print("PATHS")
        for p in items:
            print(p)
    print(f"SUMMARY {summary}")
    return 0


GRAPH_DIRS = ("lib", "test", "integration_test", "bin", "tool")


def file_graph(root: Path) -> dict[str, list[str]]:
    """File-level graph: project-relative path -> sorted project files it
    imports, exports or includes as `part` (all branches of conditional
    imports; other packages and missing files are dropped)."""
    pkg = App(root).pkg
    files = [p for d in GRAPH_DIRS for p in dart_files(root / d)]
    known = {p.relative_to(root).as_posix() for p in files}
    graph: dict[str, list[str]] = {}
    for p in files:
        targets = set()
        for uri in directive_uris(read(p)):
            t = resolve_import(root, pkg, p, uri)
            if t and t in known:
                targets.add(t)
        graph[p.relative_to(root).as_posix()] = sorted(targets)
    return graph


def cmd_imports(args: argparse.Namespace) -> int:
    root = find_root(Path.cwd())
    if root is None:
        print("Could not find pubspec.yaml.", file=sys.stderr)
        return 1
    print(json.dumps(file_graph(root), indent=1, sort_keys=True))
    return 0


def is_prod_root(f: str) -> bool:
    name = f.rsplit("/", 1)[-1]
    return (f.startswith("lib/") and "/" not in f[4:] and re.fullmatch(r"main(_\w+)?\.dart", name) is not None) \
        or f.startswith(("bin/", "tool/"))


def is_test_root(f: str) -> bool:
    return f.startswith("integration_test/") or \
        (f.startswith("test/") and (f.endswith("_test.dart") or f == "test/flutter_test_config.dart"))


def is_generated(f: str) -> bool:
    return re.search(r"\.(g|freezed|gen)\.dart$", f) is not None


def is_excluded_barrel(f: str) -> bool:
    parts = f.split("/")
    name = parts[-1]
    if len(parts) == 4 and parts[:2] == ["lib", "features"] and name == parts[2] + ".dart":
        return True
    return name == "index.dart" or name.endswith("_exports.dart")


def bfs(graph: dict[str, list[str]], roots: list[str]) -> dict[str, str | None]:
    """Reached file -> predecessor on a shortest path from the nearest root."""
    prev: dict[str, str | None] = {r: None for r in roots}
    queue = list(roots)
    for cur in queue:
        for nxt in graph.get(cur, []):
            if nxt not in prev:
                prev[nxt] = cur
                queue.append(nxt)
    return prev


def dead_report(graph: dict[str, list[str]], include_test: bool) -> dict:
    prod = bfs(graph, sorted(f for f in graph if is_prod_root(f)))
    tests = bfs(graph, sorted(f for f in graph if is_test_root(f)))

    def skipped(f: str) -> bool:
        return is_prod_root(f) or is_test_root(f) or is_generated(f) or is_excluded_barrel(f)

    scope = [f for f in sorted(graph) if f.startswith("lib/") or (include_test and f.startswith("test/"))]
    dead = [f for f in scope if not skipped(f) and f not in prod and f not in tests]
    # Clusters: connected components of the dead files (either direction).
    dead_set = set(dead)
    adj: dict[str, set[str]] = {f: set() for f in dead}
    for f in dead:
        for t in graph[f]:
            if t in dead_set:
                adj[f].add(t)
                adj[t].add(f)
    seen: set[str] = set()
    clusters: list[list[str]] = []
    for f in dead:
        if f in seen:
            continue
        comp, stack = [], [f]
        seen.add(f)
        while stack:
            cur = stack.pop()
            comp.append(cur)
            for n in adj[cur] - seen:
                seen.add(n)
                stack.append(n)
        clusters.append(sorted(comp))
    test_only = []
    for f in sorted(tests):
        if f.startswith("lib/") and f not in prod and not skipped(f):
            chain, cur = [], f
            while cur is not None:
                chain.append(cur)
                cur = tests[cur]
            test_only.append({"file": f, "path": chain[::-1]})
    checked = len([f for f in scope if not skipped(f)])
    return {"clusters": clusters, "test_only": test_only, "checked": checked,
            "skipped": len(scope) - checked}


def cmd_dead(args: argparse.Namespace) -> int:
    root = find_root(Path.cwd())
    if root is None:
        print("Could not find pubspec.yaml.", file=sys.stderr)
        return 1
    rep = dead_report(file_graph(root), args.test)
    for comp in rep["clusters"]:
        print(("CLUSTER " if len(comp) > 1 else "DEAD ") + " ".join(comp))
    for item in rep["test_only"]:
        print("TESTONLY " + " → ".join(item["path"]))
    print(f"STATS {rep['checked']} {rep['skipped']}")
    return 0


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(prog="fdeps.py", description=__doc__.split("\n")[0])
    sub = parser.add_subparsers(dest="cmd", required=True)
    g = sub.add_parser("graph", help="feature graph")
    g.add_argument("--feature")
    g.add_argument("--json", action="store_true")
    g.set_defaults(func=cmd_graph)
    t = sub.add_parser("tests-for", help="tests to run for changed files")
    t.add_argument("--ref")
    t.add_argument("paths", nargs="*")
    t.set_defaults(func=cmd_tests_for)
    i = sub.add_parser("imports", help="file-level import/export/part graph (JSON)")
    i.set_defaults(func=cmd_imports)
    d = sub.add_parser("dead", help="files reachable from neither production nor tests (used by fdead)")
    d.add_argument("--test", action="store_true", help="also check test/ helper files")
    d.set_defaults(func=cmd_dead)
    args = parser.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
