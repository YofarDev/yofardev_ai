#!/usr/bin/env python3
"""Reclaim disk space in a FlutterForge app (see fclean.sh). Standard library only.

Dry run by default: lists what would be removed, with sizes. `--apply` deletes.

Categories (all selected unless --only / --except narrow them):
  build      build/, .dart_tool/, android/.gradle, android/.kotlin, Python and
             coverage caches, and the Xcode DerivedData folders of this app
             (matched by the WorkspacePath Xcode records in them).
  renders    store screenshots rendered for other app versions
             (assets/appstore/<version>/ except the pubspec version, or the
             newest one when that is missing), assets/appstore/promo/screens,
             ux-audit/screens, graphify-out.
  deps       node_modules/ and .venv/ directories.
  worktrees  linked git worktrees inside the app (agent worktrees under
             .claude/worktrees/) with no uncommitted or untracked changes and no
             activity for --idle-hours, and the DerivedData folders of worktrees
             that no longer exist. Worktrees registered to the app in the agent
             folders outside it (../_worktrees/, ~/.zcode-executor/worktrees/,
             FCLEAN_AGENT_ROOTS) count too. A removed worktree's branch, and any
             agent branch (worktree-*, task/*) without a worktree, is deleted
             only when merged into the app's HEAD (`git branch -d`); unmerged
             branches are kept, so no commit is lost. Stale entries are pruned.

--xcode-orphans adds a machine-wide section: every Xcode DerivedData folder
whose recorded workspace no longer exists, wherever it lived. Usable outside
an app.

Safety rules: a path is removed only when git ignores it and it holds no
tracked file (outside a git repository only build/ and .dart_tool/ qualify).
Symlinks are never followed or removed. A worktree with any change is kept
(untracked files count whatever status.showUntrackedFiles says), and so is one
with images or videos git ignores, outside caches, that the main checkout lacks. --apply
checks each worktree again just before removing it: a new change, a new
image or a moved HEAD keeps it, with its branch and DerivedData, and git removes it without
--force, so git itself refuses a tree that is not clean.
"""

from __future__ import annotations

import argparse
import filecmp
import os
import plistlib
import re
import shutil
import subprocess
import sys
import time
from dataclasses import dataclass, field
from pathlib import Path

CATEGORIES = ("build", "renders", "deps", "worktrees")

# Directories never descended into while searching for caches and deps.
PRUNE = {".git", "build", ".dart_tool", "node_modules", ".venv", "Pods", ".symlinks", ".gradle"}
BUILD_TOP = ("build", ".dart_tool", "android/.gradle", "android/.kotlin")
CACHE_NAMES = {"__pycache__", ".pytest_cache", ".ruff_cache", "coverage"}
DEP_NAMES = {"node_modules", ".venv"}
MEDIA = {".png", ".jpg", ".jpeg", ".webp", ".mp4", ".mov", ".m4v"}
# Media in these folders of a worktree can be made again; everything else may be the only copy.
MEDIA_CACHES = PRUNE | CACHE_NAMES | DEP_NAMES | {"failures", "ux-audit", "graphify-out"}
STORE_BUILD = ("build/store", "build/play_listing")  # where apps stage store images, besides the configured folders
STORE_CONFIGS = ("play_listing.yaml", "store_listing.yaml", "store_shots.yaml")
RENDER_DIRS = ("assets/appstore/promo/screens", "ux-audit/screens", "graphify-out")
VERSION_DIR = re.compile(r"^\d+(\.\d+)*$")
AGENT_BRANCH = re.compile(r"^(worktree-|task/)")
REPORT_ORDER = (*CATEGORIES, "xcode-orphans")


def agent_roots(root: Path) -> list[Path]:
    """Folders whose registered worktrees fclean may remove: the app and known agent homes."""
    roots = [root, root.parent / "_worktrees", Path.home() / ".zcode-executor" / "worktrees"]
    extra = os.environ.get("FCLEAN_AGENT_ROOTS", "")
    roots += [Path(p) for p in extra.split(os.pathsep) if p]
    return [r.resolve() for r in roots]


def label(root: Path, path: Path) -> str:
    try:
        return path.relative_to(root).as_posix()
    except ValueError:
        return str(path).replace(str(Path.home()), "~", 1)


def derived_data_root() -> Path:
    override = os.environ.get("FCLEAN_DERIVED_DATA")
    if override:
        return Path(override)
    return Path.home() / "Library" / "Developer" / "Xcode" / "DerivedData"


@dataclass
class Item:
    category: str
    path: Path
    note: str = ""
    kind: str = "dir"  # dir | worktree | branch
    size: int = 0
    # Worktrees: HEAD and branch seen when planning, re-checked before removal.
    head: str = ""
    branch: str = ""
    # DerivedData of a worktree that goes: kept if that worktree is kept.
    owner: Path | None = None


@dataclass
class Plan:
    root: Path
    items: list[Item] = field(default_factory=list)
    kept: list[str] = field(default_factory=list)
    notes: list[str] = field(default_factory=list)


# -- helpers ------------------------------------------------------------------


def git(root: Path, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True)


def worktree_changes(path: Path) -> list[str] | None:
    """Uncommitted and untracked changes (None when git fails).

    Untracked files are asked for explicitly: a `status.showUntrackedFiles=no`
    config would otherwise hide new work and let the worktree be planned clean.
    Ignored files (build/, .dart_tool/) do not count.
    """
    status = git(path, "--no-optional-locks", "status", "--porcelain",
                 "--untracked-files=all", "--ignore-submodules=none")
    if status.returncode != 0:
        return None
    return [l for l in status.stdout.splitlines() if l.strip()]


def unsaved_media(path: Path, main: Path) -> int | None:
    """Images and videos git ignores in a worktree that the main checkout lacks, or holds in another version.

    `worktree_changes` does not see them, and git removes them without a word. Apps keep store renders and
    films where they like, so only caches are left out. None when git fails.
    """
    listed = git(path, "ls-files", "-z", "--others", "--ignored", "--exclude-standard")
    if listed.returncode != 0:
        return None
    staged = list(STORE_BUILD)
    for name in STORE_CONFIGS:
        try:
            staged += re.findall(r"build/[\w./-]+", (path / name).read_text(encoding="utf-8"))
        except (OSError, UnicodeDecodeError):
            pass
    staged = [s.rstrip("/") for s in staged]
    unsaved = 0
    for f in listed.stdout.split("\0"):
        if Path(f).suffix.lower() not in MEDIA or (path / f).is_symlink():
            continue
        if MEDIA_CACHES & set(Path(f).parts[:-1]) and not any(f == s or f.startswith(f"{s}/") for s in staged):
            continue
        try:
            unsaved += not filecmp.cmp(path / f, main / f, shallow=False)
        except OSError:
            unsaved += 1
    return unsaved


def is_git_repo(root: Path) -> bool:
    if shutil.which("git") is None:
        return False
    result = git(root, "rev-parse", "--show-toplevel")
    return result.returncode == 0 and Path(result.stdout.strip()).resolve() == root.resolve()


def size_of(path: Path) -> int:
    """Allocated bytes, like `du -sk` (fast C walk); 0 when unreadable."""
    result = subprocess.run(["du", "-sk", str(path)], capture_output=True, text=True)
    try:
        return int(result.stdout.split()[0]) * 1024
    except (IndexError, ValueError):
        return 0


def human(n: int) -> str:
    value = float(n)
    for unit in ("B", "K", "M", "G"):
        if value < 1024 or unit == "G":
            return f"{value:.0f}{unit}" if unit in ("B", "K") else f"{value:.1f}{unit}"
        value /= 1024
    return f"{value:.1f}G"


def removable(root: Path, path: Path, in_git: bool) -> bool:
    """True when `path` is a real directory git ignores and that holds no tracked file."""
    if path.is_symlink() or not path.is_dir():
        return False
    if not in_git:
        rel = path.relative_to(root).as_posix()
        return rel in ("build", ".dart_tool")
    rel = path.relative_to(root).as_posix()
    if git(root, "check-ignore", "-q", "--no-index", rel + "/").returncode != 0:
        return False
    tracked = git(root, "ls-files", "--", rel)
    return tracked.returncode == 0 and tracked.stdout.strip() == ""


def walk_named(root: Path, names: set[str], skip: set[Path]) -> list[Path]:
    """Directories named in `names` below root, without descending into pruned or skipped trees."""
    found: list[Path] = []
    for current, dirs, _files in os.walk(root):
        here = Path(current)
        keep = []
        for d in dirs:
            p = here / d
            if p in skip or p.is_symlink():
                continue
            if d in names:
                found.append(p)
                continue
            if d in PRUNE:
                continue
            keep.append(d)
        dirs[:] = keep
    return found


def pubspec_version(root: Path) -> str | None:
    try:
        text = (root / "pubspec.yaml").read_text(encoding="utf-8")
    except OSError:
        return None
    match = re.search(r"^version:\s*['\"]?([0-9][0-9.]*)", text, re.MULTILINE)
    return match.group(1) if match else None


def store_out_dir(root: Path) -> Path:
    try:
        text = (root / "store_shots.yaml").read_text(encoding="utf-8")
    except OSError:
        return root / "assets/appstore"
    match = re.search(r"^\s*out_dir:\s*['\"]?([^'\"#\s]+)", text, re.MULTILINE)
    return root / (match.group(1) if match else "assets/appstore")


def version_key(name: str) -> tuple[int, ...]:
    return tuple(int(p) for p in name.split("."))


# -- worktrees ----------------------------------------------------------------


@dataclass
class Worktree:
    path: Path
    head: str = ""
    branch: str = ""
    locked: bool = False
    prunable: bool = False


def list_worktrees(root: Path) -> list[Worktree]:
    result = git(root, "worktree", "list", "--porcelain")
    if result.returncode != 0:
        return []
    trees: list[Worktree] = []
    for block in result.stdout.strip().split("\n\n"):
        wt: Worktree | None = None
        for line in block.splitlines():
            key, _, value = line.partition(" ")
            if key == "worktree":
                wt = Worktree(Path(value))
            elif wt is None:
                continue
            elif key == "HEAD":
                wt.head = value
            elif key == "branch":
                wt.branch = value.removeprefix("refs/heads/")
            elif key == "locked":
                wt.locked = True
            elif key == "prunable":
                wt.prunable = True
        if wt is not None:
            trees.append(wt)
    return trees


def last_activity(wt: Worktree) -> float:
    """Newest checkout, commit or reset in the worktree (HEAD and its reflog).

    The index and the worktree directory are not used: any `git status` (ours
    included, without --no-optional-locks) or cleanup touches them.
    """
    stamps: list[Path] = []
    gitdir = git(wt.path, "rev-parse", "--absolute-git-dir")
    if gitdir.returncode == 0:
        g = Path(gitdir.stdout.strip())
        stamps += [g / "HEAD", g / "logs" / "HEAD"]
    newest = 0.0
    for p in stamps:
        try:
            newest = max(newest, p.stat().st_mtime)
        except OSError:
            pass
    return newest


def plan_worktrees(plan: Plan, idle_hours: float) -> set[Path]:
    """Adds removable worktrees to the plan; returns the paths that will disappear."""
    root = plan.root
    trees = list_worktrees(root)
    if not trees:
        return set()
    main_head = trees[0].head
    current = Path.cwd().resolve()
    homes = agent_roots(root)
    gone: set[Path] = set()
    freed_branches: list[str] = []
    stale = 0
    for wt in trees[1:]:
        path = wt.path
        if wt.prunable or not path.exists():
            stale += 1
            if wt.branch:
                freed_branches.append(wt.branch)
            continue
        resolved = path.resolve()
        if not any(resolved == h or h in resolved.parents for h in homes if h != resolved):
            continue
        rel = label(root, path)
        if resolved == root.resolve():
            plan.kept.append(f"{rel}: it is the folder you asked to clean")
            continue
        if current == path.resolve() or path.resolve() in current.parents:
            plan.kept.append(f"{rel}: you are inside it")
            continue
        changes = worktree_changes(path)
        if changes is None:
            plan.kept.append(f"{rel}: git status failed")
            continue
        if changes:
            plan.kept.append(f"{rel}: {len(changes)} uncommitted change(s)")
            continue
        if not wt.branch:
            reachable = git(root, "for-each-ref", "--contains", wt.head, "--count=1", "refs/heads")
            if not reachable.stdout.strip():
                plan.kept.append(f"{rel}: detached HEAD with commits on no branch")
                continue
        media = unsaved_media(path, trees[0].path)
        if media is None:
            plan.kept.append(f"{rel}: git ls-files failed")
            continue
        if media:
            plan.kept.append(f"{rel}: {media} image(s) or video(s) git ignores, not in the main checkout")
            continue
        idle = (time.time() - last_activity(wt)) / 3600
        if idle < idle_hours:
            plan.kept.append(f"{rel}: active {idle:.1f}h ago (under --idle-hours {idle_hours:g})")
            continue
        note = "clean"
        if wt.branch:
            ahead = git(root, "rev-list", "--count", f"{main_head}..{wt.head}")
            n = ahead.stdout.strip() if ahead.returncode == 0 else "?"
            note = f"branch {wt.branch} merged" if n == "0" else f"branch {wt.branch} kept, {n} commit(s) not in HEAD"
            freed_branches.append(wt.branch)
        plan.items.append(Item("worktrees", path, note, kind="worktree", head=wt.head, branch=wt.branch or ""))
        gone.add(resolved)
    if stale:
        plan.notes.append(f"{stale} stale worktree entr{'y' if stale == 1 else 'ies'} will be pruned")
    plan_branches(plan, trees, freed_branches, main_head)
    return gone


def plan_branches(plan: Plan, trees: list[Worktree], freed: list[str], main_head: str) -> None:
    """Merged branches of removed worktrees, and merged agent branches no live worktree uses."""
    root = plan.root
    in_use = {wt.branch for wt in trees if wt.branch and wt.path.exists()}
    in_use -= set(freed)
    heads = git(root, "for-each-ref", "--format=%(refname:short)", "refs/heads")
    candidates = list(dict.fromkeys(
        freed + [b for b in heads.stdout.split() if AGENT_BRANCH.match(b)]
    ))
    unmerged = 0
    for branch in candidates:
        if branch in in_use or branch == trees[0].branch:
            continue
        merged = git(root, "merge-base", "--is-ancestor", branch, main_head).returncode == 0
        if merged:
            plan.items.append(Item("worktrees", Path(branch), "merged", kind="branch"))
        else:
            unmerged += 1
    if unmerged:
        plan.notes.append(f"{unmerged} unmerged agent branch(es) kept")


# -- planning -----------------------------------------------------------------


def plan_project(root: Path, cats: set[str], idle_hours: float) -> Plan:
    plan = Plan(root)
    in_git = is_git_repo(root)
    if not in_git:
        plan.notes.append("not a git repository: only build/ and .dart_tool/ are considered")
    worktree_root = root / ".claude" / "worktrees"
    skip = {worktree_root}
    for wt in list_worktrees(root)[1:] if in_git else []:
        skip.add(wt.path)

    gone: set[Path] = set()
    if "worktrees" in cats and in_git:
        gone = plan_worktrees(plan, idle_hours)

    if "build" in cats:
        for rel in BUILD_TOP:
            p = root / rel
            if removable(root, p, in_git):
                plan.items.append(Item("build", p))
        if in_git:
            for p in walk_named(root, CACHE_NAMES, skip):
                if removable(root, p, in_git):
                    plan.items.append(Item("build", p))

    if cats & {"build", "worktrees"}:
        plan_derived_data(plan, gone, cats)

    if "renders" in cats and in_git:
        out = store_out_dir(root)
        if out.is_dir() and not out.is_symlink():
            versions = sorted(
                (d for d in out.iterdir() if d.is_dir() and VERSION_DIR.match(d.name)),
                key=lambda d: version_key(d.name),
            )
            current = pubspec_version(root)
            keep = next((d for d in versions if d.name == current), versions[-1] if versions else None)
            for d in versions:
                if d != keep and removable(root, d, in_git):
                    plan.items.append(Item("renders", d, f"keeping {keep.name}" if keep else ""))
        for rel in RENDER_DIRS:
            p = root / rel
            if removable(root, p, in_git):
                plan.items.append(Item("renders", p))

    if "deps" in cats and in_git:
        for p in walk_named(root, DEP_NAMES, skip):
            if removable(root, p, in_git):
                plan.items.append(Item("deps", p, "reinstall: npm install / uv sync"))
            else:
                plan.kept.append(f"{p.relative_to(root)}: not ignored by git")

    for item in plan.items:
        if item.kind != "branch":
            item.size = size_of(item.path)
    return plan


def plan_derived_data(plan: Plan, gone: set[Path], cats: set[str]) -> None:
    """Xcode DerivedData of this app (build) and of vanished worktrees (worktrees, else build)."""
    root = plan.root.resolve()
    trees = {wt.path.resolve() for wt in list_worktrees(plan.root) if wt.path.exists()}
    live = [t for t in trees if t not in gone and root in t.parents]
    for entry, ws in derived_data_entries():
        if any(t == ws or t in ws.parents for t in live):
            continue  # a worktree that stays keeps its DerivedData
        owner = next((g for g in gone if g == ws or g in ws.parents), None)
        under_gone = owner is not None
        if not (ws == root or root in ws.parents or under_gone):
            continue
        orphan = not ws.exists() or under_gone
        category = "worktrees" if orphan and "worktrees" in cats else "build"
        if category not in cats:
            continue
        plan.items.append(Item(category, entry, ("orphan: " if orphan else "") + "DerivedData of " + label(root, ws),
                               owner=owner))


def derived_data_entries() -> list[tuple[Path, Path]]:
    """(DerivedData folder, recorded workspace) for every folder with an info.plist."""
    dd = derived_data_root()
    found: list[tuple[Path, Path]] = []
    if not dd.is_dir():
        return found
    for entry in sorted(dd.iterdir()):
        info = entry / "info.plist"
        if entry.is_symlink() or not info.is_file():
            continue
        try:
            with info.open("rb") as fh:
                workspace = plistlib.load(fh).get("WorkspacePath", "")
        except (OSError, plistlib.InvalidFileException, ValueError):
            continue
        if workspace:
            found.append((entry, Path(workspace)))
    return found


def plan_xcode_orphans(exclude: set[Path]) -> Plan:
    """Machine-wide: DerivedData folders whose workspace no longer exists."""
    plan = Plan(derived_data_root())
    for entry, ws in derived_data_entries():
        if entry not in exclude and not ws.exists():
            plan.items.append(Item("xcode-orphans", entry, "workspace gone: " + label(Path("/nonexistent"), ws)))
    for item in plan.items:
        item.size = size_of(item.path)
    return plan


# -- reporting and applying ---------------------------------------------------


def display(plan: Plan, item: Item) -> str:
    if item.kind == "branch":
        return f"branch {item.path.as_posix()}"
    try:
        return item.path.relative_to(plan.root).as_posix() + ("/" if item.kind == "dir" else "")
    except ValueError:
        return str(item.path).replace(str(Path.home()), "~", 1) + "/"


def report(plan: Plan) -> int:
    print(f"== {plan.root}")
    total = 0
    for cat in REPORT_ORDER:
        items = [i for i in plan.items if i.category == cat]
        if not items:
            continue
        sub = sum(i.size for i in items)
        total += sub
        print(f"  [{cat}] {human(sub)}")
        for i in sorted(items, key=lambda i: -i.size):
            note = f"  ({i.note})" if i.note else ""
            print(f"    {human(i.size):>7}  {display(plan, i)}{note}")
    for line in plan.notes:
        print(f"  note: {line}")
    if plan.kept:
        print("  kept:")
        for line in plan.kept:
            print(f"    {line}")
    if not plan.items:
        print("  nothing to remove")
    print(f"  total: {human(total)}")
    return total


def changed_since_plan(item: Item, main: Path) -> str | None:
    """Why a planned worktree must now be kept, or None if it is as planned."""
    changes = worktree_changes(item.path)
    if changes is None:
        return "git status failed"
    if changes:
        return f"changed since the plan ({len(changes)} change(s))"
    head = git(item.path, "rev-parse", "HEAD")
    ref = git(item.path, "symbolic-ref", "-q", "--short", "HEAD")
    if head.returncode != 0 or ref.returncode not in (0, 1):
        return "git could not read HEAD"
    if head.stdout.strip() != item.head or ref.stdout.strip() != item.branch:
        return "HEAD moved since the plan"
    media = unsaved_media(item.path, main)
    if media is None:
        return "git ls-files failed"
    if media:
        return f"{media} image(s) or video(s) git ignores, not in the main checkout"
    return None


def apply(plan: Plan, pub_get: bool) -> bool:
    ok = True
    root = plan.root
    # Worktrees first: one that is kept keeps its branch and DerivedData too.
    kept_trees: set[Path] = set()
    kept_branches: set[str] = set()
    main = next((wt.path for wt in list_worktrees(root)), root)
    for item in plan.items:
        if item.kind != "worktree":
            continue
        reason = changed_since_plan(item, main)
        if reason is None:
            git(root, "worktree", "unlock", str(item.path))
            # No --force: git itself refuses a tree with changes or untracked files.
            result = git(root, "worktree", "remove", str(item.path))
            if result.returncode == 0:
                continue
            ok = False
            reason = result.stderr.strip()
            print(f"  failed: {display(plan, item)}: {reason}", file=sys.stderr)
        else:
            print(f"  kept {display(plan, item)}: {reason}")
        kept_trees.add(item.path.resolve())
        if item.branch:
            kept_branches.add(item.branch)
    for item in plan.items:
        if item.kind == "worktree":
            continue
        if item.kind == "branch" and item.path.as_posix() in kept_branches:
            continue
        if item.owner is not None and item.owner in kept_trees:
            continue
        if item.kind == "branch":
            result = git(root, "branch", "-d", item.path.as_posix())
            if result.returncode != 0:
                print(f"  kept {display(plan, item)}: {result.stderr.strip()}")
            continue
        if item.path.is_symlink() or not item.path.exists():
            continue
        result = subprocess.run(["rm", "-rf", str(item.path)], capture_output=True, text=True)
        if result.returncode != 0:
            ok = False
            print(f"  failed: {display(plan, item)}: {result.stderr.strip()}", file=sys.stderr)
    if is_git_repo(root):
        git(root, "worktree", "prune")
    removed_dart_tool = any(i.path == root / ".dart_tool" for i in plan.items)
    if removed_dart_tool and pub_get:
        if shutil.which("flutter") is None:
            print("  note: flutter not on PATH; run `flutter pub get` before working on this app")
        else:
            print("  running flutter pub get...")
            result = subprocess.run(["flutter", "pub", "get"], cwd=root, capture_output=True, text=True)
            if result.returncode != 0:
                ok = False
                tail = "\n".join((result.stdout + result.stderr).strip().splitlines()[-5:])
                print(f"  flutter pub get failed:\n{tail}", file=sys.stderr)
    return ok


# -- CLI ----------------------------------------------------------------------


def parse_cats(raw: str, parser: argparse.ArgumentParser) -> set[str]:
    cats = {c.strip() for c in raw.split(",") if c.strip()}
    unknown = cats - set(CATEGORIES)
    if unknown:
        parser.error(f"unknown categor{'y' if len(unknown) == 1 else 'ies'}: {', '.join(sorted(unknown))} "
                     f"(known: {', '.join(CATEGORIES)})")
    return cats


def find_root(start: Path) -> Path | None:
    for d in (start, *start.parents):
        if (d / "pubspec.yaml").is_file():
            return d
    return None


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="fclean.sh",
        description="Reclaim disk space in FlutterForge apps. Dry run unless --apply.",
    )
    parser.add_argument("projects", nargs="*", help="app roots (default: the app containing the current directory)")
    parser.add_argument("--apply", action="store_true", help="delete what the dry run lists")
    parser.add_argument("--only", metavar="CATS", help=f"comma-separated subset of: {', '.join(CATEGORIES)}")
    parser.add_argument("--except", dest="exclude", metavar="CATS", help="comma-separated categories to skip")
    parser.add_argument("--idle-hours", type=float, default=3.0,
                        help="keep worktrees touched more recently than this (default 3)")
    parser.add_argument("--xcode-orphans", action="store_true",
                        help="also list DerivedData folders, machine-wide, whose project no longer exists")
    parser.add_argument("--no-pub-get", action="store_true",
                        help="do not run `flutter pub get` after removing .dart_tool")
    args = parser.parse_args(argv)

    cats = set(CATEGORIES)
    if args.only:
        cats = parse_cats(args.only, parser)
    if args.exclude:
        cats -= parse_cats(args.exclude, parser)

    roots: list[Path] = []
    if args.projects:
        for raw in args.projects:
            p = Path(raw).expanduser().resolve()
            if not (p / "pubspec.yaml").is_file():
                print(f"fclean: error: {raw} has no pubspec.yaml", file=sys.stderr)
                return 2
            roots.append(p)
    else:
        found = find_root(Path.cwd().resolve())
        if found is not None:
            roots.append(found)
        elif not args.xcode_orphans:
            print("fclean: error: no pubspec.yaml found above the current directory", file=sys.stderr)
            return 2

    grand = 0
    ok = True
    planned: set[Path] = set()
    plans = [plan_project(root, cats, args.idle_hours) for root in roots]
    if args.xcode_orphans:
        for plan in plans:
            planned |= {i.path for i in plan.items}
        plans.append(plan_xcode_orphans(planned))
    for plan in plans:
        grand += report(plan)
        if args.apply and plan.items:
            ok = apply(plan, not args.no_pub_get) and ok
    if len(plans) > 1:
        print(f"== all projects: {human(grand)}")
    if args.apply:
        print("Removed." if ok else "Finished with errors (see above).")
    else:
        print("Dry run: nothing was deleted. Re-run with --apply to remove the paths above.")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
