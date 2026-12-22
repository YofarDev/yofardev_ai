"""fgen --check: does a feature still hold its integration invariants?

Run by fgen.sh as
    python feature_check.py [feature]

With a feature, checks that one; without, every feature under lib/features.
Read-only. The facts come from `scripts/fdart.dart feature-check` (resolved by
the Dart analyzer, so any accepted form passes: register call with extra
arguments over several lines, a custom route path, `l10n` in a local variable
or a field, renamed files, a deleted placeholder data source). This module only
decides what each fact means and prints it:

    ✓ fine   ✗ proven problem (exit 1)   ! warning   – not applicable   i note

Exit codes: 0 no ✗, 1 at least one ✗ (or the analysis could not run), 2 unknown
feature, 64 usage.
"""

import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)) + "/..")
from internal.rename import FDART, SNAPSHOT, fdart_command  # noqa: E402

LOCATOR = "lib/core/di/service_locator.dart"
ROUTER = "lib/core/router/app_router.dart"
ROUTE_CONSTANTS = "lib/core/router/route_constants.dart"
SMOKE_TEST = "test/core/di/service_locator_test.dart"

OK, ERR, WARN, NA, INFO = "✓", "✗", "!", "–", "i"


def find_root(start):
    path = os.path.abspath(start)
    while True:
        if os.path.isfile(os.path.join(path, "pubspec.yaml")) and os.path.isdir(
            os.path.join(path, "lib")
        ):
            return path
        parent = os.path.dirname(path)
        if parent == path:
            return None
        path = parent


def pascal(snake):
    return "".join(w[:1].upper() + w[1:] for w in snake.split("_") if w)


def camel(snake):
    value = pascal(snake)
    return value[:1].lower() + value[1:]


def read_text(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return f.read()
    except OSError:
        return None


# --- The analyzer ----------------------------------------------------------------


def run_fdart(root, features):
    """The JSON of `fdart feature-check`, as {feature: facts}. Raises RuntimeError."""
    if not os.path.isfile(os.path.join(root, FDART)):
        raise RuntimeError("%s is missing: this app predates fgen --check." % FDART)
    tail = ["feature-check"] + list(features) + ["--json"]
    command = fdart_command(root)
    result = subprocess.run(command + tail, cwd=root, capture_output=True, text=True)
    if result.returncode not in (0, 1, 64) and command[1] != "run":
        # Not one of fdart's own exit codes: the snapshot may be unusable (for
        # instance built by another Dart SDK). Drop it and use `dart run`.
        for name in (SNAPSHOT, SNAPSHOT + ".stamp"):
            try:
                os.unlink(os.path.join(root, name))
            except OSError:
                pass
        result = subprocess.run(
            ["dart", "run", FDART] + tail, cwd=root, capture_output=True, text=True
        )
    if result.returncode != 0:
        raise RuntimeError(
            "fdart feature-check failed (exit %d): %s"
            % (result.returncode, (result.stderr or result.stdout).strip())
        )
    try:
        data = json.loads(result.stdout)
        return {f["feature"]: f for f in data["features"]}
    except (ValueError, KeyError, TypeError) as e:
        raise RuntimeError("fdart feature-check printed unexpected JSON: %s" % e)


# --- Judging the facts -------------------------------------------------------------


def mode_label(facts):
    module = facts["module"]
    if module["registerFunction"] is None and module["routesFunction"] is not None:
        return "screen-only"
    base = "lib/features/%s/" % facts["feature"]
    files = [f for f in facts["files"] if f.startswith(base)]
    parts = ["default"]
    if any("/domain/services/" in f for f in files):
        parts.append("service")
    if any("/data/" in f and f.endswith("_dto.dart") for f in files):
        parts.append("dto")
    return " + ".join(parts)


def evaluate(facts, root):
    """([(level, text)], next hint or None) for one feature."""
    name = facts["feature"]
    module = facts["module"]
    register = module["registerFunction"]
    registers = module.get("registerFunctions") or ([register] if register else [])
    routes = module["routesFunction"]
    rows = []
    hints = []  # (row index, hint) for ✗ rows, in order

    def add(level, text, hint=None):
        rows.append((level, text))
        if level == ERR and hint:
            hints.append(hint)

    # Module
    module_ok = module["exists"]
    if not module["exists"]:
        add(ERR, "Module: lib/features/%s/%s_module.dart missing" % (name, name),
            "create lib/features/%s/%s_module.dart with register%sFeature and %sRoutes "
            "(see lib/features/home/home_module.dart)" % (name, name, pascal(name), camel(name)))
    elif register is None and routes is None:
        module_ok = False
        add(ERR, "Module: %s declares no routes function and no register function" % module["file"],
            "declare %sRoutes(GetIt) (and register%sFeature if the feature has data) in %s"
            % (camel(name), pascal(name), module["file"]))
    else:
        names = ", ".join(registers + ([routes] if routes else []))
        if module["reexported"]:
            add(INFO, "Module: %s (re-exported from another file)" % names)
        else:
            add(OK, "Module: %s" % names)

    screen_only = module_ok and not registers

    # DI
    if module_ok:
        if not registers:
            add(NA, "DI: screen-only feature, nothing to register")
        for fn in registers:
            # Calls recorded without a function name belong to the only one.
            calls = [c for c in facts["registerCalls"] if c.get("function", fn) == fn]
            if not calls:
                add(ERR, "DI: %s is never called under lib/" % fn,
                    "call %s(getIt); in setupServiceLocator (%s, at the // fgen:register-features "
                    "marker) and import %s" % (fn, LOCATOR, module["file"]))
                continue
            good = [c for c in calls if c["fromSetup"]]
            if good:
                add(OK, "DI: %s called from %s" % (fn, good[0]["file"]))
            else:
                where = ", ".join(
                    "%s:%d%s" % (c["file"], c["line"], " in %s" % c["caller"] if c["caller"] else "")
                    for c in calls
                )
                add(WARN, "DI: %s called from %s, not from setupServiceLocator" % (fn, where))

    # Router
    if module_ok:
        if routes is None:
            add(NA, "Router: no routes function")
        else:
            uses = [u for u in facts["routesUses"] if u["used"]]
            if not uses:
                add(ERR, "Router: %s is never spread into a route list under lib/" % routes,
                    "add ...%s(getIt), to the routes list in %s (at the // fgen:routes marker) "
                    "and import %s" % (routes, ROUTER, module["file"]))
            else:
                # A route list is fed by a spread, a `routes:` argument, or a
                # tear-off that is called later; any other use proves nothing.
                placed = [u for u in uses
                          if u["spread"] or u.get("inRoutesArgument") or u.get("tearOff")]
                spread = [u for u in placed if u["spread"]]
                if not placed:
                    first = uses[0]
                    add(WARN, "Router: %s is used but never spread into a route list (%s:%d)"
                        % (routes, first["file"], first["line"]))
                else:
                    verb = "spread" if spread else "used"
                    paths = facts["routePaths"]
                    shown = "route %s" % ", ".join(paths) if paths else "no GoRoute path resolved"
                    add(OK, "Router: %s %s in %s; %s" % (routes, verb, (spread or placed)[0]["file"], shown))
    missing_constants = []
    unimported = []  # files that use Routes.x without importing the class
    for const in facts["routeConstants"]:
        if const.get("prefixResolved", True) is False:
            if const["file"] not in unimported:
                unimported.append(const["file"])
        elif not const["exists"] and const["name"] not in missing_constants:
            missing_constants.append(const["name"])
    for file in unimported:
        add(ERR, "Router: Routes is not imported in %s" % file,
            "import the Routes class (%s) in %s" % (ROUTE_CONSTANTS, file))
    for const_name in missing_constants:
        add(ERR, "Router: Routes.%s is used by the feature and does not exist (%s)" % (const_name, ROUTE_CONSTANTS),
            "add static const String %s = '/%s'; to %s (at the // fgen:route-constants marker)"
            % (const_name, name, ROUTE_CONSTANTS))

    # DI smoke test
    if module_ok:
        if screen_only:
            add(NA, "DI smoke test: screen-only feature, nothing to resolve")
        else:
            text = read_text(os.path.join(root, SMOKE_TEST))
            if text is None:
                add(WARN, "DI smoke test: %s not found" % SMOKE_TEST)
            elif "features/%s/" % name not in text:
                add(WARN, "DI smoke test: no check mentions %s (%s)" % (name, SMOKE_TEST))
            else:
                add(OK, "DI smoke test: %s references %s" % (SMOKE_TEST, name))

    # Localization
    l10n = facts["l10n"]
    keys = l10n["keys"]
    unresolved_missing = [k["name"] for k in keys if not k["resolved"] and not k["inTemplate"]]
    unresolved_present = [k["name"] for k in keys if not k["resolved"] and k["inTemplate"]]
    resolved_missing = [k["name"] for k in keys if k["resolved"] and not k["inTemplate"]]
    if not l10n["generated"]:
        add(INFO, "Localization: generated %s missing, not checked (./scripts/fcodegen.sh --l10n)"
            % l10n["class"])
    elif not l10n["templateFound"]:
        add(INFO, "Localization: template ARB file not found, not checked")
    else:
        if unresolved_missing:
            first = unresolved_missing[0]
            add(ERR, "Localization: %s used but not in the template ARB (and not generated)"
                % ", ".join(unresolved_missing),
                "./scripts/fstr.sh %s \"<French>\" \"<English>\"" % first)
        if unresolved_present:
            add(WARN, "Localization: %s in the template ARB but %s does not have it: "
                "generated code is out of date (./scripts/fcodegen.sh --l10n)"
                % (", ".join(unresolved_present), l10n["class"]))
        if resolved_missing:
            add(WARN, "Localization: %s generated but missing from the template ARB"
                % ", ".join(resolved_missing))
        # gen-l10n resolves fr_CA through fr, then the template: a regional file
        # only holds overrides, so a key is missing there only if its base
        # language files (when any) lack it too.
        fallbacks = l10n.get("fallbacks", {})
        by_locale = {}
        for key in keys:
            if key["inTemplate"]:
                for locale in key["missingIn"]:
                    chain = fallbacks.get(locale)
                    if chain is not None and (not chain or any(
                            base not in key["missingIn"] for base in chain)):
                        continue
                    by_locale.setdefault(locale, []).append(key["name"])
        if by_locale:
            summary = ", ".join("%d missing in %s" % (len(v), k) for k, v in sorted(by_locale.items()))
            add(WARN, "Localization: %s (./scripts/farb.sh diff)" % summary)
        if not (unresolved_missing or unresolved_present or resolved_missing or by_locale):
            if keys:
                add(OK, "Localization: %d key%s used, all in the template ARB"
                    % (len(keys), "" if len(keys) == 1 else "s"))
            else:
                add(NA, "Localization: no localized text")

    # Generated
    base = "lib/features/%s/" % name
    missing_parts = [p for p in facts["parts"] if not p["exists"]]
    for part in missing_parts:
        owner_dir = os.path.dirname(part["file"])
        path = os.path.normpath(os.path.join(owner_dir, part["uri"]))
        shown = path[len(base):] if path.startswith(base) else path
        hint = ("./scripts/fcodegen.sh --models" if part["generated"]
                else "restore %s" % path)
        add(ERR, "Generated: %s missing" % shown, hint)
    if not facts["analyzed"]:
        add(INFO, "Generated: the analyzer could not resolve every file, generated code not fully checked")
    elif not missing_parts and facts["generatedErrors"]:
        errors = facts["generatedErrors"]
        first = errors[0]
        add(WARN, "Generated: generated code looks out of date: %d analyzer error%s, first %s:%d %s "
            "(./scripts/fcodegen.sh --models)"
            % (len(errors), "" if len(errors) == 1 else "s", first["file"], first["line"],
               first["message"].splitlines()[0]))
    elif not missing_parts:
        generated = [p for p in facts["parts"] if p["generated"]]
        if generated:
            add(OK, "Generated: %d generated file%s present"
                % (len(generated), "" if len(generated) == 1 else "s"))
        else:
            add(NA, "Generated: no generated files")

    return rows, (hints[0] if hints else None)


def render(facts, root):
    rows, hint = evaluate(facts, root)
    lines = ["%s (%s)" % (facts["feature"], mode_label(facts))]
    lines += ["%s %s" % (level, text) for level, text in rows]
    if hint:
        lines += ["", "Next: %s" % hint]
    failed = any(level == ERR for level, _ in rows)
    warnings = sum(1 for level, _ in rows if level == WARN)
    return "\n".join(lines), failed, warnings


# --- Entry point -------------------------------------------------------------------


def main(argv):
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    if len(argv) > 1 or (argv and argv[0].startswith("-")):
        print("Usage: fgen.sh [feature] --check", file=sys.stderr)
        return 64
    root = find_root(os.getcwd())
    if root is None:
        print("Error: No Flutter application found: looked for pubspec.yaml and lib/ in the "
              "current directory and its ancestors.", file=sys.stderr)
        return 1
    features_dir = os.path.join(root, "lib", "features")
    known = sorted(
        name for name in (os.listdir(features_dir) if os.path.isdir(features_dir) else [])
        if os.path.isdir(os.path.join(features_dir, name))
    )
    if argv:
        wanted = re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", argv[0]).lower()
        if wanted not in known:
            print("Error: unknown feature '%s'. Known features: %s"
                  % (argv[0], ", ".join(known) if known else "none"), file=sys.stderr)
            return 2
        selected = [wanted]
    else:
        selected = known
    if not selected:
        print("FGEN ok features=0 warnings=0")
        return 0
    try:
        facts = run_fdart(root, selected)
    except RuntimeError as e:
        print("Error: %s" % e, file=sys.stderr)
        return 1
    blocks = []
    failed = []
    warnings = 0
    for name in selected:
        if name not in facts:
            print("Error: fdart returned no result for '%s'." % name, file=sys.stderr)
            return 1
        text, bad, count = render(facts[name], root)
        blocks.append(text)
        warnings += count
        if bad:
            failed.append(name)
    print("\n\n".join(blocks))
    if not argv:
        print()
        if failed:
            print("FGEN failed features=%s" % ",".join(failed))
        else:
            print("FGEN ok features=%d warnings=%d" % (len(selected), warnings))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
