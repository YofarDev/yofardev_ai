"""fstr: add or change localization strings in the app's ARB files.

Run by fstr.sh as
    python strings.py <projectRoot> add|update args <key> <fr> <en> [...]
    python strings.py <projectRoot> add|update from <file.json or ->

The ARB folder and file names come from l10n.yaml. `args` writes the French and
English files. `from` reads {"key": {"en": "...", "fr": "...", "de": "..."}} and
writes every language it names; each translation must pass the rules of the ARB
gate (farb.py) before anything is written.

Everything is validated first. The files are then replaced one by one and
`flutter gen-l10n` runs; if it fails or is interrupted, every file gets its
previous bytes back.
"""

import json
import os
import signal
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)) + "/..")
import farb  # noqa: E402
from internal import arb as arbio  # noqa: E402
from internal import icu  # noqa: E402

MAX_PROBLEMS = 20


class StringsError(Exception):
    """A refusal with a message for the user; nothing was changed."""


class Findings(farb.Report):
    """Collects the gate's failures instead of printing them."""

    def __init__(self, root):
        super().__init__(root)
        self.lines = []

    def fail(self, path, key, rule, msg):
        self.failures += 1
        self.lines.append("%s:%s: %s: %s" % (self.rel(path), key, rule, msg))

    def warn(self, path, key, rule, msg):
        pass


class App:
    """The app's ARB files: {locale as in the file name: path}, template first."""

    def __init__(self, root):
        self.root = root
        try:
            self.cfg = farb.load_config(root, None, None, None)
        except farb.ConfigError as e:
            raise StringsError(str(e))
        self.template = self.cfg.template_locale
        self.paths = {self.template: self.cfg.template_path}
        self.paths.update(self.cfg.targets)
        self._data = {}
        self._glossary = None

    def glossary(self):
        if self._glossary is None:
            path = self.cfg.glossary_path
            self._glossary = farb.load_glossary(path) if os.path.isfile(path) else farb.Glossary()
        return self._glossary

    def locale(self, name):
        """The app's locale written as `name` ("pt-BR" finds pt_BR), or None."""
        want = farb.norm_locale(name).lower()
        for locale in self.paths:
            if farb.norm_locale(locale).lower() == want:
                return locale
        return None

    def data(self, locale):
        """Strict JSON parse: duplicate keys are refused, so rewriting the file
        can never silently discard a translation."""
        if locale not in self._data:
            path = self.paths[locale]
            data, err = arbio.load_strict(path)
            if err is not None:
                if err.startswith("duplicate key"):
                    err = "Duplicate JSON key %s in %s." % (err[len("duplicate key "):], path)
                else:
                    err = "%s (in %s)" % (err, path)
                raise StringsError(err + "\nFix the file manually, then retry.")
            self._data[locale] = data
        return self._data[locale]

    def message(self, text):
        return farb.Msg(text, self.cfg.relax, self.cfg.escaping)

    def name(self, locale):
        return os.path.basename(self.paths[locale])


def describe(kinds):
    return ", ".join("%s (%s)" % item for item in sorted(kinds.items())) or "none"


# --- Input --------------------------------------------------------------------


def entries_from_args(app, values):
    """{key: {locale: text}} from key/French/English triples."""
    fr, en = app.locale("fr"), app.locale("en")
    for name, locale in (("French", fr), ("English", en)):
        if locale is None:
            raise StringsError(
                "%s ARB file not found in %s (languages there: %s).\n"
                "Give the languages by name instead: ./scripts/fstr.sh --from <file.json>, "
                "with {\"key\": {\"%s\": \"...\"}}"
                % (name, os.path.relpath(app.cfg.arb_dir, app.root), ", ".join(app.paths), app.template))
    entries = {}
    for i in range(0, len(values), 3):
        key, fr_text, en_text = values[i:i + 3]
        check_key(key)
        if key in entries:
            raise StringsError("Key '%s' is given twice." % key)
        kinds = []
        for label, text in (("FR", fr_text), ("EN", en_text)):
            message = app.message(text)
            if message.err is not None:
                raise StringsError("The %s message for '%s' is not a valid ICU message: %s\n    %s: %r"
                                   % (label, key, message.err, label, text))
            kinds.append(icu.arg_kinds(message.nodes))
        if kinds[0] != kinds[1]:
            raise StringsError("Argument mismatch between FR and EN strings for '%s':\n    FR: %s\n    EN: %s"
                               % (key, describe(kinds[0]), describe(kinds[1])))
        entries[key] = {fr: fr_text, en: en_text}
    return entries


def entries_from_file(app, source):
    """{key: {locale: text}} from a JSON file, or from stdin when it is "-"."""
    path = "/dev/stdin" if source == "-" else source
    raw, err = arbio.load_strict(path)
    if err is not None:
        raise StringsError("%s: %s" % ("stdin" if source == "-" else source, err))
    if not raw:
        raise StringsError("%s holds no key." % source)
    entries = {}
    for key, texts in raw.items():
        check_key(key)
        if not isinstance(texts, dict) or not texts:
            raise StringsError("'%s' must map languages to texts: {\"%s\": {\"%s\": \"...\"}}"
                               % (key, key, app.template))
        entries[key] = {}
        for name, text in texts.items():
            locale = app.locale(name)
            if locale is None:
                raise StringsError("'%s': no ARB file for language '%s' (languages: %s)."
                                   % (key, name, ", ".join(app.paths)))
            if locale in entries[key]:
                raise StringsError("'%s': language '%s' is given twice." % (key, locale))
            if not isinstance(text, str):
                raise StringsError("'%s': the text for '%s' is not a string." % (key, name))
            entries[key][locale] = text
    return entries


def check_key(key):
    problem = arbio.key_error(key)
    if problem:
        raise StringsError(problem)


# --- Validation ---------------------------------------------------------------


def check_existence(app, entries, update, from_file):
    """Adding never replaces a text; updating never creates a key. A --from file
    may repeat texts already in place, so it can be run again."""
    for key, texts in entries.items():
        if update:
            absent = [l for l in (texts if not from_file else [app.template]) if key not in app.data(l)]
            if absent:
                raise StringsError(
                    "Key '%s' does not exist in %s; add it with ./scripts/fstr.sh %s"
                    % (key, " and ".join(app.name(l) for l in absent),
                       "--from <file.json>, without --update" if from_file else key + ' "..." "..."'))
        elif key not in app.data(app.template) and app.template not in texts:
            raise StringsError("Key '%s' does not exist in %s: give its '%s' text too."
                               % (key, app.name(app.template), app.template))
        for locale, text in texts.items():
            if from_file and app.data(locale).get(key) == text:
                continue
            if not update and key in app.data(locale):
                raise StringsError("Key '%s' already exists in %s%s."
                                   % (key, app.name(locale), " with another text; --update replaces it" if from_file else ""))


def check_placeholders(app, entries):
    """The arguments of a new text must be those its @key metadata declares."""
    for key, texts in entries.items():
        for locale, text in texts.items():
            meta = app.data(locale).get("@" + key)
            if not isinstance(meta, dict) or not isinstance(meta.get("placeholders"), dict):
                continue
            message = app.message(text)
            if message.nodes is None:
                continue
            declared, used = sorted(meta["placeholders"]), sorted(icu.arg_kinds(message.nodes))
            if declared != used:
                raise StringsError(
                    "The new text of '%s' uses arguments %s but '@%s.placeholders' in %s declares %s.\n"
                    "    Edit '@%s.placeholders' in the ARB files first, then retry."
                    % (key, used or "none", key, app.name(locale), declared or "none", key))


def gate_failures(app, key, texts, source):
    """What the ARB gate says of these texts, given the template's text."""
    found = Findings(app.root)
    meta = app.data(app.template).get("@" + key, {})
    for locale, text in texts.items():
        path = app.paths[locale]
        message = app.message(text)
        if locale != app.template:
            farb.check_translation(found, path, key, app.message(source), message, locale, app.cfg, app.glossary(), meta)
        elif message.err is not None:
            found.fail(path, key, "icu-syntax", message.err)
        else:
            farb.check_plurals(found, path, key, message, locale)
    return found.lines


def check_with_gate(app, entries):
    """The ARB gate's rules on the given texts, before anything is written."""
    lines = []
    for key, texts in entries.items():
        source = texts.get(app.template, app.data(app.template).get(key, ""))
        lines += gate_failures(app, key, texts, source)
    if lines:
        shown = lines[:MAX_PROBLEMS]
        if len(lines) > MAX_PROBLEMS:
            shown.append("... and %d more" % (len(lines) - MAX_PROBLEMS))
        raise StringsError("The ARB gate would refuse these texts:\n    " + "\n    ".join(shown))


# --- Writing ------------------------------------------------------------------


def stage(path, data):
    """Serializes to a temp file beside the destination; returns its path."""
    fd, temp_path = tempfile.mkstemp(prefix=os.path.basename(path) + ".tmp-", dir=os.path.dirname(path))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=2, allow_nan=False)
            f.write("\n")
        os.chmod(temp_path, os.stat(path).st_mode & 0o777)
    except BaseException:
        os.unlink(temp_path)
        raise
    return temp_path


def write(app, entries):
    """Writes the texts and regenerates; False when gen-l10n refused them (every
    file then holds its previous bytes)."""
    touched = [l for l in app.paths if any(l in texts for texts in entries.values())]
    before = {}
    for locale in touched:
        with open(app.paths[locale], "rb") as f:
            before[locale] = f.read()
    # New keys go last; a changed key keeps its place and its @key metadata.
    for key, texts in entries.items():
        for locale, text in texts.items():
            app.data(locale)[key] = text
    staged = {}
    try:
        for locale in touched:
            staged[locale] = stage(app.paths[locale], app.data(locale))
        for locale in touched:
            os.replace(staged[locale], app.paths[locale])
            del staged[locale]
        run = subprocess.run(["flutter", "gen-l10n"], cwd=app.root, text=True, errors="replace",
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        done = run.returncode == 0
        if not done:
            print(run.stdout, file=sys.stderr)
    except BaseException:
        restore(app, before)
        raise
    finally:
        for temp_path in staged.values():
            os.unlink(temp_path)
    if not done:
        restore(app, before)
    return done


def restore(app, before):
    for locale, content in before.items():
        with open(app.paths[locale], "wb") as f:
            f.write(content)


# --- Report -------------------------------------------------------------------


def report(app, entries, keys, update, from_file):
    for key, texts in entries.items():
        if not texts:
            continue
        shown = texts if len(texts) <= 2 else [app.template] if app.template in texts else []
        parts = ["%s %r" % (l.upper(), texts[l]) for l in shown]
        if len(texts) > 2:
            parts.append("%d languages" % len(texts))
        print("    %s: %s" % (key, " / ".join(parts)))
    written = [l for l in app.paths if any(l in texts for texts in entries.values())]
    changed = sum(1 for texts in entries.values() if texts)
    if update:
        print("FSTR ok updated=%d other_locales_unchanged=%d" % (changed, len(app.paths) - len(written)))
        if len(written) < len(app.paths):
            print("Other locales keep their old text: ./scripts/farb.sh diff --lang <xx> --json lists what to "
                  "retranslate; write it with ./scripts/fstr.sh --update --from <file.json>.")
    else:
        print("FSTR ok added=%d languages=%s" % (changed, ",".join(written) or "none"))
    # Translations left in place that no longer fit a changed source text.
    stale = {}
    for key, texts in entries.items():
        if app.template in texts:
            for locale in app.paths:
                kept = app.data(locale).get(key)
                if locale not in texts and isinstance(kept, str) \
                        and gate_failures(app, key, {locale: kept}, texts[app.template]):
                    stale.setdefault(key, []).append(locale)
    for key, locales in stale.items():
        print("The gate fails until '%s' is changed too in: %s (its text there no longer fits)."
              % (key, ", ".join(locales)))
    missing = [l for l in app.paths if any(key not in app.data(l) for key in keys)]
    if missing:
        example = next(key for key in keys if key not in app.data(missing[0]))
        print("Still missing in %d language(s), and the gate fails until they are there: %s"
              % (len(missing), ", ".join(missing)))
        print("Next: ./scripts/fstr.sh --from <file.json>, with {\"%s\": {\"%s\": \"...\"%s}}"
              % (example, missing[0], ", ..." if len(missing) > 1 else ""))


def main(argv):
    root, mode, source = argv[1], argv[2], argv[3]
    update, from_file = mode == "update", source == "from"
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    try:
        app = App(root)
        entries = entries_from_file(app, argv[4]) if from_file else entries_from_args(app, argv[4:])
        keys = list(entries)
        for locale in app.paths:
            app.data(locale)  # a file that cannot be read stops here, before any write
        app.glossary()
        check_existence(app, entries, update, from_file)
        check_placeholders(app, entries)
        if from_file:
            check_with_gate(app, entries)
            for key, texts in entries.items():
                entries[key] = {l: t for l, t in texts.items() if app.data(l).get(key) != t}
    except (StringsError, farb.ConfigError, OSError) as e:
        print("\n[!] %s" % e, file=sys.stderr)
        return 1
    if any(entries.values()):
        if not write(app, entries):
            print("\nError: 'flutter gen-l10n' FAILED (check the message syntax, e.g. ICU plural/select).\n"
                  "    The ARB files were restored to their previous content; nothing was changed.",
                  file=sys.stderr)
            return 1
    else:
        print("Every text is already in place.")
    report(app, entries, keys, update, from_file)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
