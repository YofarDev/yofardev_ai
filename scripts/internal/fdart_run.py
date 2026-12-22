"""Run `scripts/fdart.dart` with the shared launcher (kernel snapshot, else
`dart run`), passing stdout, stderr and the exit code through.

    python fdart_run.py <projectRoot> <fdart arguments...>

The launcher itself is `fdart_command` in rename.py (used by fstr --rename too).
"""

import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)) + "/..")
from internal import rename  # noqa: E402

# fdart's own exit codes: ok, failed, unknown name, usage.
OWN_CODES = (0, 1, 2, 64)


def main(argv):
    if len(argv) < 2:
        sys.stderr.write("usage: fdart_run.py <projectRoot> <fdart arguments...>\n")
        return 64
    root, args = argv[0], argv[1:]
    if not os.path.isfile(os.path.join(root, rename.FDART)):
        sys.stderr.write("%s is missing.\n" % rename.FDART)
        return 1
    command = rename.fdart_command(root)
    result = subprocess.run(command + args, cwd=root, capture_output=True, text=True)
    if result.returncode not in OWN_CODES and command[1] != "run":
        # The snapshot itself may be unusable (another Dart SDK): drop it.
        for name in (rename.SNAPSHOT, rename.SNAPSHOT + ".stamp"):
            try:
                os.unlink(os.path.join(root, name))
            except OSError:
                pass
        result = subprocess.run(
            ["dart", "run", rename.FDART] + args, cwd=root, capture_output=True, text=True
        )
    sys.stdout.write(result.stdout)
    sys.stderr.write(result.stderr)
    return result.returncode


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
