"""git_changes.py - shared git helpers of the FlutterForge tools (stdlib only).

Used by fdeps.py (`ftest --changed`), farb.py (`farb diff`) and, later,
fl10n (`--changed`). Git is always called through `subprocess` with list
arguments, never through a shell string.

    git(root, *argv)                      -> CompletedProcess
    in_git_repo(root)                     -> bool
    resolve_base(root, base)              -> (label, merge-base sha)
    changed_files(root, ref)              -> (files | None, base used, full-reason)
    changed_line_ranges(root, base_sha)   -> {path: [(start, end), ...]}
    show_at(root, rev, path)              -> file content at rev, or None
"""

from __future__ import annotations

import re
import subprocess
from pathlib import Path


class GitError(Exception):
    pass


def git(root: Path, *argv: str) -> subprocess.CompletedProcess:
    return subprocess.run(["git", *argv], cwd=root, capture_output=True, text=True)


def in_git_repo(root: Path) -> bool:
    try:
        return git(root, "rev-parse", "--is-inside-work-tree").returncode == 0
    except OSError:
        return False


def _commit_exists(root: Path, ref: str) -> bool:
    return git(root, "rev-parse", "--verify", "--quiet", f"{ref}^{{commit}}").returncode == 0


def merge_base(root: Path, ref: str) -> str:
    """`git merge-base REF HEAD`; GitError if ref or the merge-base is missing."""
    if not _commit_exists(root, ref):
        raise GitError(f"git ref '{ref}' does not resolve")
    res = git(root, "merge-base", ref, "HEAD")
    sha = res.stdout.strip()
    if res.returncode != 0 or not sha:
        raise GitError(f"no merge-base between '{ref}' and HEAD")
    return sha


def resolve_base(root: Path, base: str | None) -> tuple[str, str]:
    """(label, merge-base sha). Without `base`: main, else master, else HEAD."""
    if not in_git_repo(root):
        raise GitError("not inside a git repository")
    if not _commit_exists(root, "HEAD"):
        raise GitError("the repository has no commits yet")
    if base:
        return base, merge_base(root, base)
    for name in ("main", "master"):
        if _commit_exists(root, name):
            return name, merge_base(root, name)
    return "HEAD", git(root, "rev-parse", "HEAD").stdout.strip()


def changed_files(root: Path, ref: str | None) -> tuple[list[str] | None, str, str | None]:
    """(files, base used, full-reason). files is None when the run must be full.

    An explicit `ref` is compared through `git merge-base REF HEAD`, so commits
    added to REF after the branch point do not count. No ref means HEAD
    (staged + unstaged changes). Untracked files are included.
    """
    explicit = ref is not None
    use = ref or "HEAD"
    if not in_git_repo(root):
        if explicit:
            raise GitError("not inside a git repository, cannot resolve " + use)
        return None, use, "not a git repository"
    if not _commit_exists(root, use):
        if explicit:
            raise GitError(f"git ref '{use}' does not resolve")
        return None, use, "no commits yet" if not _commit_exists(root, "HEAD") \
            else f"ref {use} does not resolve"
    if explicit:
        use = merge_base(root, use)
    diff = git(root, "diff", "--name-only", "--no-renames", "--relative", use, "--", ".")
    other = git(root, "ls-files", "--others", "--exclude-standard")
    if diff.returncode != 0:
        raise GitError(diff.stderr.strip() or "git diff failed")
    files = sorted({*diff.stdout.splitlines(), *other.stdout.splitlines()} - {""})
    return files, use, None


_HUNK_RE = re.compile(r"^@@ -\S+ \+(\d+)(?:,(\d+))? @@")


def changed_line_ranges(root: Path, base_sha: str) -> dict[str, list[tuple[int, int]]]:
    """Added or modified line ranges (1-based, inclusive) of the working tree
    against `base_sha`, from the `+c,d` hunk headers of `git diff -U0`.
    Untracked files count whole. Pure deletions yield no range."""
    # The user's git config can change prefixes or run an external diff tool.
    res = git(root, "diff", "-U0", "--no-color", "--no-ext-diff", "--src-prefix=a/", "--dst-prefix=b/",
              "--no-renames", "--relative", base_sha, "--", ".")
    if res.returncode != 0:
        raise GitError(res.stderr.strip() or "git diff failed")
    out: dict[str, list[tuple[int, int]]] = {}
    current: str | None = None
    for line in res.stdout.splitlines():
        if line.startswith("+++ "):
            # git ends the name with a tab when it holds a space.
            name = line[4:].rstrip("\t")
            current = None if name == "/dev/null" else name.removeprefix("b/")
            if current is not None:
                out.setdefault(current, [])
            continue
        m = _HUNK_RE.match(line)
        if m and current is not None:
            start = int(m.group(1))
            count = 1 if m.group(2) is None else int(m.group(2))
            if count > 0:
                out[current].append((start, start + count - 1))
    other = git(root, "ls-files", "--others", "--exclude-standard")
    for rel in other.stdout.splitlines():
        try:
            n = len((Path(root) / rel).read_text(encoding="utf-8", errors="replace").splitlines())
        except OSError:
            continue
        if n:
            out[rel] = [(1, n)]
    return {k: v for k, v in out.items() if v}


def show_at(root: Path, rev: str, path: str) -> str | None:
    """Content of `path` (relative to `root`) at `rev`, or None when absent."""
    res = git(root, "show", f"{rev}:./{path}")
    return res.stdout if res.returncode == 0 else None


def _cli(argv: list[str]) -> int:
    """`git_changes.py ranges ROOT [REF]`: prints `#BASE<TAB>label<TAB>sha`, then
    `path<TAB>start<TAB>end` per changed range. Exit 2 with the reason on stderr."""
    import sys

    if len(argv) < 2 or argv[0] != "ranges":
        print("usage: git_changes.py ranges ROOT [REF]", file=sys.stderr)
        return 2
    root = Path(argv[1])
    ref = argv[2] if len(argv) > 2 and argv[2] else None
    try:
        if not in_git_repo(root):
            raise GitError("not inside a git repository")
        if not _commit_exists(root, "HEAD"):
            raise GitError("the repository has no commits yet")
        if ref:
            sha, label = merge_base(root, ref), f"merge-base({ref})"
        else:
            sha, label = git(root, "rev-parse", "HEAD").stdout.strip(), "HEAD"
        ranges = changed_line_ranges(root, sha)
    except GitError as exc:
        print(str(exc), file=sys.stderr)
        return 2
    print(f"#BASE\t{label}\t{sha[:7]}")
    for path, spans in sorted(ranges.items()):
        if path.endswith(".dart"):
            for a, b in spans:
                print(f"{path}\t{a}\t{b}")
    return 0


if __name__ == "__main__":
    import sys

    raise SystemExit(_cli(sys.argv[1:]))
