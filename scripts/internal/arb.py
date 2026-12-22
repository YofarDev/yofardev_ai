"""ARB file helpers shared by farb.py and fstr.sh.

Strict JSON loading (duplicate keys, non-JSON constants, non-object root) and
the l10n.yaml settings that matter to message parsing. Stdlib only, except
l10n_settings, which imports PyYAML lazily.
"""

import json
import os
import re


KEY_RE = re.compile(r"[a-z][a-zA-Z0-9]*")

# Dart reserved words, Object members, and members of the generated
# AppLocalizations class: a getter with one of these names breaks compilation.
RESERVED_KEYS = frozenset("""
assert break case catch class const continue default do else enum extends false
final finally for if in is new null rethrow return super switch this throw true
try var void while with
hashCode runtimeType toString noSuchMethod
localeName of delegate supportedLocales localizationsDelegates
""".split())


def key_error(key):
    """Why `key` cannot name a localization key, or None when it can."""
    if not KEY_RE.fullmatch(key):
        return "Key '%s' must be lowerCamelCase (e.g., dashboardWelcome)." % key
    if key in RESERVED_KEYS:
        return ("Key '%s' is a Dart reserved word or a member of the generated "
                "AppLocalizations class; choose another name." % key)
    return None


class SettingsError(Exception):
    """l10n.yaml is unreadable or malformed."""


class DuplicateKeyError(Exception):
    pass


def _reject_constant(value):
    raise ValueError("non-JSON numeric constant %s" % value)


def _pairs(pairs):
    out = {}
    for k, v in pairs:
        if k in out:
            raise DuplicateKeyError(k)
        out[k] = v
    return out


def load_strict(path):
    """Return (dict, None) or (None, error message)."""
    try:
        with open(path, "r", encoding="utf-8") as f:
            text = f.read()
        data = json.loads(text, object_pairs_hook=_pairs, parse_constant=_reject_constant)
    except DuplicateKeyError as e:
        return None, "duplicate key %s" % json.dumps(str(e.args[0]), ensure_ascii=False)
    except (ValueError, UnicodeDecodeError, OSError) as e:
        return None, "invalid JSON: %s" % e
    if not isinstance(data, dict):
        return None, "root is not a JSON object"
    return data, None


def l10n_settings(root):
    """Settings from <root>/l10n.yaml with gen-l10n defaults.

    Returns {"arb_dir", "template", "output_dir", "output_file", "relax",
    "escaping"}; output_dir is None when l10n.yaml sets none. Raises SettingsError.
    """
    import yaml

    settings = {}
    l10n_path = os.path.join(root, "l10n.yaml")
    if os.path.isfile(l10n_path):
        try:
            with open(l10n_path, "r", encoding="utf-8") as f:
                settings = yaml.safe_load(f) or {}
        except (yaml.YAMLError, OSError) as e:
            raise SettingsError("invalid l10n.yaml: %s" % e)
        if not isinstance(settings, dict):
            raise SettingsError("invalid l10n.yaml: root must be a mapping")
    arb_dir = settings.get("arb-dir", "lib/l10n")
    template = settings.get("template-arb-file", "app_en.arb")
    if not isinstance(arb_dir, str) or not isinstance(template, str):
        raise SettingsError("invalid l10n.yaml: arb-dir and template-arb-file must be strings")
    return {
        "arb_dir": arb_dir,
        "template": template,
        "output_dir": settings.get("output-dir"),
        "output_file": settings.get("output-localization-file") or "app_localizations.dart",
        "relax": settings.get("relax-syntax", False) is True,
        "escaping": settings.get("use-escaping", False) is True,
    }
