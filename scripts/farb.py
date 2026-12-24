#!/usr/bin/env python3
"""farb: deterministic, blocking quality gate for Flutter ARB translation files.

Implements the policy of .agents/skills/app-localization/references/target-languages.md
(sections 5 and 6). Invoked through scripts/farb.sh; all logic lives here.

Output contract (one line per finding, no colours):
  <file>:<key>: <rule>: <message>          failure (blocking)
  warn: <file>:<key>: <rule>: <message>    warning
  info: ...                                information
  farb check: <n> file(s), <f> failure(s), <w> warning(s)
Exit codes: 0 no failure, 1 at least one failure, 2 usage/config error.
File-level findings use the key "-".

Per-key exemption: a template "@key" with "x-doNotTranslate": true (language
endonyms, contact emails, codes) requires the target to equal the source exactly
(rule do-not-translate) and skips every other rule for that key. Values that are
only an email, URL/domain, number or symbols skip the script and untranslated rules,
and so does an exact copy of the source whose key is in the glossary's allow_identical.
Examples the source quotes in another script (Korean in an English lesson) count in
neither rule: every translation keeps them.

Width approximation (rule max-length, length-ratio): characters, East Asian
Wide/Fullwidth characters count 2, a placeholder counts as the length of its
name, and a plural/select counts as its widest branch.

# TODO(farb-score): implement `farb score <lang>` (advisory, never blocking,
# writes l10n_report.md): LaBSE cosine similarity EN<->target through
# sentence-transformers; back-translation by a second model scored against the
# source with sacrebleu chrF; optional MetricX-24 hybrid QE for low-resource
# languages. See target-languages.md section 6.3.
"""

import argparse
import functools
import json
import os
import re
import sys
import unicodedata

_HERE = os.path.dirname(os.path.abspath(__file__))
if _HERE not in sys.path:
    sys.path.insert(0, _HERE)
from internal import arb as arbio  # noqa: E402
from internal import git_changes as gitc  # noqa: E402
from internal.arb import DuplicateKeyError, load_strict  # noqa: E402,F401
from internal.icu import (  # noqa: E402,F401
    PLURAL_ORDER,
    IDENT,
    Arg,
    Branched,
    ParseError,
    Parser,
    Text,
    arg_kinds,
    parse_icu,
    plain,
    simple_names,
    walk,
)

WORD_RE = re.compile(r"\w", re.UNICODE)


class ConfigError(Exception):
    """Usage or configuration problem (exit code 2)."""


def char_width(ch):
    return 2 if unicodedata.east_asian_width(ch) in ("W", "F") else 1


def text_width(s):
    return sum(char_width(c) for c in s)


def node_width(nodes):
    total = 0
    for n in nodes:
        if isinstance(n, Text):
            total += text_width(n.text)
        elif isinstance(n, Arg):
            total += len(n.name)
        else:
            total += max(node_width(sub) for _, sub in n.branches)
    return total


# --------------------------------------------------------------------------
# Locale helpers, plural categories, scripts
# --------------------------------------------------------------------------


def norm_locale(loc):
    return loc.replace("-", "_")


def lang_of(loc):
    return norm_locale(loc).split("_")[0].lower()


@functools.lru_cache(maxsize=None)
def plural_info(locale):
    """{'tags': set, 'cats': {category: [ints 0..1000]}} or None if unknown."""
    from babel import Locale

    loc = None
    for cand in (norm_locale(locale), lang_of(locale)):
        try:
            loc = Locale.parse(cand, sep="_")
            break
        except Exception:
            continue
    if loc is None:
        return None
    rule = loc.plural_form
    cats = {}
    for n in range(1001):
        cats.setdefault(rule(n), []).append(n)
    return {"tags": set(rule.tags) | {"other"}, "cats": cats}


LATIN_LANGS = set(
    "en fr de es it pt nl pl sv da nb no fi cs sk sl hr ro hu ca tr id ms vi fil sw lt lv et".split()
)
SCRIPT_LANGS = {}
for _l in "ru uk bg sr be kk".split():
    SCRIPT_LANGS[_l] = {"CYRILLIC"}
SCRIPT_LANGS.update(
    {
        "el": {"GREEK"},
        "he": {"HEBREW"},
        "iw": {"HEBREW"},
        "ar": {"ARABIC"},
        "fa": {"ARABIC"},
        "ur": {"ARABIC"},
        "hi": {"DEVANAGARI"},
        "mr": {"DEVANAGARI"},
        "ne": {"DEVANAGARI"},
        "th": {"THAI"},
        "zh": {"HAN"},
        "ja": {"HAN", "KANA"},
        "ko": {"HANGUL", "HAN"},
        "bn": {"BENGALI"},
        "ta": {"TAMIL"},
        "te": {"TELUGU"},
        "gu": {"GUJARATI"},
        "kn": {"KANNADA"},
        "ml": {"MALAYALAM"},
        "pa": {"GURMUKHI"},
        "or": {"ORIYA"},
    }
)
# A script named in the locale (sr_Latn) wins over the language's usual one.
SCRIPT_SUBTAGS = {
    "latn": {"LATIN"},
    "cyrl": {"CYRILLIC"},
    "arab": {"ARABIC"},
    "deva": {"DEVANAGARI"},
    "guru": {"GURMUKHI"},
    "beng": {"BENGALI"},
    "hebr": {"HEBREW"},
    "grek": {"GREEK"},
}


def expected_scripts(locale):
    """Scripts the locale is written in, or None when unknown."""
    for part in norm_locale(locale).lower().split("_")[1:]:
        if part in SCRIPT_SUBTAGS:
            return SCRIPT_SUBTAGS[part]
    lang = lang_of(locale)
    return {"LATIN"} if lang in LATIN_LANGS else SCRIPT_LANGS.get(lang)


KNOWN_NONLATIN = set()
for _v in SCRIPT_LANGS.values():
    KNOWN_NONLATIN |= _v
KNOWN_NONLATIN |= {"HAN", "KANA", "HANGUL"}


def script_of(ch):
    try:
        name = unicodedata.name(ch)
    except ValueError:
        return "UNKNOWN"
    words = name.split()
    while words and words[0] in ("FULLWIDTH", "HALFWIDTH"):
        words = words[1:]
    if not words:
        return "UNKNOWN"
    if "KATAKANA" in words[0] or "HIRAGANA" in words[0]:
        return "KANA"
    first = words[0]
    if first in ("CJK", "IDEOGRAPHIC"):
        return "HAN"
    if first == "HANGUL":
        return "HANGUL"
    return first


def letters_of(text):
    return [c for c in text if unicodedata.category(c).startswith("L")]


# --------------------------------------------------------------------------
# Strict JSON
# --------------------------------------------------------------------------


# --------------------------------------------------------------------------
# Glossary
# --------------------------------------------------------------------------


class Glossary:
    def __init__(self):
        self.dnt = []
        self.terms = []  # (source, {locale: [forms]})
        self.max_length = {}
        self.allow_identical = set()

    def forms_for(self, term_map, locale):
        loc = norm_locale(locale).lower()
        for cand in (loc, lang_of(locale)):
            if cand in term_map:
                return term_map[cand]
        return None


def _is_str_list(v):
    return isinstance(v, list) and all(isinstance(x, str) for x in v)


def load_glossary(path):
    import yaml

    try:
        with open(path, "r", encoding="utf-8") as f:
            data = yaml.safe_load(f)
    except (yaml.YAMLError, OSError, UnicodeDecodeError) as e:
        raise ConfigError("invalid glossary %s: %s" % (path, e))
    if data is None:
        data = {}

    def bad(msg):
        raise ConfigError("invalid glossary %s: %s" % (path, msg))

    if not isinstance(data, dict):
        bad("root must be a mapping")
    g = Glossary()
    if "version" in data and not isinstance(data["version"], int):
        bad("'version' must be an integer")
    if "notes" in data and not isinstance(data["notes"], str):
        bad("'notes' must be a string")
    dnt = data.get("do_not_translate", [])
    if not _is_str_list(dnt):
        bad("'do_not_translate' must be a list of strings")
    g.dnt = [t for t in dnt if t]
    terms = data.get("terms", [])
    if not isinstance(terms, list):
        bad("'terms' must be a list")
    for i, t in enumerate(terms):
        if not isinstance(t, dict) or not isinstance(t.get("source"), str) or not t["source"]:
            bad("terms[%d] needs a string 'source'" % i)
        if "note" in t and not isinstance(t["note"], str):
            bad("terms[%d].note must be a string" % i)
        tr = t.get("translations", {})
        if not isinstance(tr, dict):
            bad("terms[%d].translations must be a mapping" % i)
        tmap = {}
        for lk, forms in tr.items():
            if lk is False:  # YAML 1.1 parses the bare key `no` as False
                lk = "no"
            if not isinstance(lk, str):
                bad("terms[%d].translations has a non-string language key" % i)
            if isinstance(forms, str):
                forms = [forms]
            if not _is_str_list(forms):
                bad("terms[%d].translations.%s must be a string or list of strings" % (i, lk))
            tmap[norm_locale(lk).lower()] = [f for f in forms if f]
        g.terms.append((t["source"], tmap))
    reg = data.get("register", {})
    if not isinstance(reg, dict):
        bad("'register' must be a mapping")
    ml = data.get("max_length", {})
    if not isinstance(ml, dict):
        bad("'max_length' must be a mapping")
    for k, v in ml.items():
        if not isinstance(k, str) or isinstance(v, bool) or not isinstance(v, int) or v < 0:
            bad("max_length.%s must be a non-negative integer" % k)
    g.max_length = dict(ml)
    ai = data.get("allow_identical", [])
    if not _is_str_list(ai):
        bad("'allow_identical' must be a list of strings")
    g.allow_identical = set(ai)
    return g


def term_regex(term, flags=0):
    pre = r"(?<!\w)" if WORD_RE.match(term[0]) else ""
    post = r"(?!\w)" if WORD_RE.match(term[-1]) else ""
    return re.compile(pre + re.escape(term) + post, flags)


# --------------------------------------------------------------------------
# Configuration discovery
# --------------------------------------------------------------------------

TEMPLATE_RE = re.compile(r"^(?P<prefix>.+?)_(?P<loc>[a-z]{2,3}(?:_[A-Z][a-z]{3})?(?:_(?:[A-Z]{2}|\d{3}))?)\.arb$")
TARGET_LOCALE_RE = re.compile(r"^[A-Za-z]{2,3}(?:_[A-Za-z0-9]{2,4}){0,2}$")


class Config:
    pass


def load_config(root, arb_dir_arg, lang_arg, glossary_arg):
    cfg = Config()
    cfg.root = root
    try:
        settings = arbio.l10n_settings(root)
    except arbio.SettingsError as e:
        raise ConfigError(str(e))
    arb_dir = settings["arb_dir"]
    template = settings["template"]
    cfg.relax = settings["relax"]
    cfg.escaping = settings["escaping"]
    if arb_dir_arg:
        cfg.arb_dir = os.path.abspath(arb_dir_arg)
    else:
        cfg.arb_dir = os.path.normpath(os.path.join(root, arb_dir))
    if not os.path.isdir(cfg.arb_dir):
        raise ConfigError("ARB directory not found: %s" % cfg.arb_dir)
    m = TEMPLATE_RE.match(os.path.basename(template))
    if not m:
        raise ConfigError("cannot derive a locale from template file name '%s'" % template)
    cfg.prefix = m.group("prefix")
    cfg.template_locale = m.group("loc")
    cfg.template_path = os.path.join(cfg.arb_dir, os.path.basename(template))
    if not os.path.isfile(cfg.template_path):
        raise ConfigError("template ARB file not found: %s" % cfg.template_path)
    targets = {}
    for name in sorted(os.listdir(cfg.arb_dir)):
        if not (name.startswith(cfg.prefix + "_") and name.endswith(".arb")):
            continue
        loc = name[len(cfg.prefix) + 1 : -len(".arb")]
        if not TARGET_LOCALE_RE.match(loc) or loc == cfg.template_locale:
            continue
        targets[loc] = os.path.join(cfg.arb_dir, name)
    cfg.targets = [(loc, targets[loc]) for loc in sorted(targets, key=lambda x: x.lower())]
    cfg.check_template = True
    if lang_arg:
        want = norm_locale(lang_arg).lower()
        if want == norm_locale(cfg.template_locale).lower():
            cfg.targets = []
        else:
            sel = [(l, p) for l, p in cfg.targets if norm_locale(l).lower() == want]
            if not sel:
                avail = [cfg.template_locale] + [l for l, _ in cfg.targets]
                raise ConfigError("unknown locale '%s'; available: %s" % (lang_arg, ", ".join(avail)))
            cfg.targets = sel
            cfg.check_template = False
    if glossary_arg:
        cfg.glossary_path = os.path.abspath(glossary_arg)
        if not os.path.isfile(cfg.glossary_path):
            raise ConfigError("glossary not found: %s" % cfg.glossary_path)
    else:
        cfg.glossary_path = os.path.join(root, "l10n", "glossary.yaml")
    return cfg


# --------------------------------------------------------------------------
# Checks
# --------------------------------------------------------------------------


class Report:
    def __init__(self, root):
        self.root = root
        self.failures = 0
        self.warnings = 0
        self.files = 0

    def rel(self, path):
        return os.path.relpath(path, self.root)

    def fail(self, path, key, rule, msg):
        self.failures += 1
        print("%s:%s: %s: %s" % (self.rel(path), key, rule, msg))

    def warn(self, path, key, rule, msg):
        self.warnings += 1
        print("warn: %s:%s: %s: %s" % (self.rel(path), key, rule, msg))

    def info(self, msg):
        print("info: " + msg)


class Msg:
    def __init__(self, raw, relax, escaping):
        self.raw = raw
        self.nodes, self.err = parse_icu(raw, relax, escaping)

    @property
    def text(self):
        return plain(self.nodes) if self.nodes is not None else self.raw

    @property
    def width(self):
        return node_width(self.nodes) if self.nodes is not None else text_width(self.raw)


def check_plurals(rep, path, key, msg, locale):
    info = plural_info(locale)
    if info is None:
        return
    for n in walk(msg.nodes):
        if not isinstance(n, Branched) or n.kind != "plural":
            continue
        keys = [k for k, _ in n.branches]
        words = set(k for k in keys if not k.startswith("="))
        exact = set(int(k[1:]) for k in keys if k.startswith("="))
        missing = []
        for cat in PLURAL_ORDER:
            ints = info["cats"].get(cat)
            if not ints:
                continue
            if cat in words or all(i in exact for i in ints):
                continue
            missing.append(cat)
        if missing:
            rep.fail(path, key, "plural-categories",
                     "plural '%s' for %s is missing categories: %s" % (n.name, locale, ", ".join(missing)))
        extra = [c for c in PLURAL_ORDER if c in words and c not in info["tags"]]
        if extra:
            rep.warn(path, key, "plural-extra",
                     "plural '%s' has categories %s that %s does not use" % (n.name, ", ".join(extra), locale))


def strip_dnt(text, dnt):
    for t in sorted(dnt, key=len, reverse=True):
        text = text.replace(t, " ")
    return text


def quoted_letters(src, cfg):
    """Letters of the source in another script than the template language's own.

    A Korean word in an English lesson is an example: every translation keeps it.
    """
    own = expected_scripts(cfg.template_locale)
    return set(c for c in letters_of(src.text) if script_of(c) not in own) if own else set()


def check_script(rep, path, key, src, tgt, locale, cfg, glossary):
    text = strip_dnt(tgt.text, glossary.dnt)
    letters = letters_of(text)
    expected = expected_scripts(locale)
    if expected == {"LATIN"}:
        src_scripts = set(script_of(c) for c in letters_of(src.text))
        found = sorted(set(script_of(c) for c in letters) & KNOWN_NONLATIN - src_scripts)
        if found:
            rep.fail(path, key, "script",
                     "Latin-script language contains %s letters not present in the source" % "/".join(found))
        return
    if not expected or len(letters) < 4:
        return
    quoted = quoted_letters(src, cfg)
    letters = [c for c in letters if c not in quoted or script_of(c) in expected]
    good = sum(1 for c in letters if script_of(c) in expected)
    if good * 2 < len(letters):
        rep.fail(path, key, "script",
                 "only %d of %d letters are %s; looks untranslated or in the wrong language"
                 % (good, len(letters), "/".join(sorted(expected))))


def ends_with_branched(nodes):
    for n in reversed(nodes):
        if isinstance(n, Text) and not n.text.strip():
            continue
        return isinstance(n, Branched)
    return False


def check_ending(rep, path, key, src, tgt):
    if (src.nodes is not None and ends_with_branched(src.nodes)) or (
        tgt.nodes is not None and ends_with_branched(tgt.nodes)
    ):
        return
    s, t = src.raw.rstrip(), tgt.raw.rstrip()
    if s.endswith("…") or s.endswith("..."):
        if not t.endswith(("…", "...", "……", "⋯")):
            rep.fail(path, key, "ending", "source ends with an ellipsis but the translation does not")
    elif s.endswith(":"):
        if not t.endswith((":", "：")):
            rep.fail(path, key, "ending", "source ends with ':' but the translation does not")


LITERAL_RES = (
    re.compile(r"[^\s@]+@[^\s@]+\.[^\s@]+"),                     # email
    re.compile(r"(?:[a-z][a-z0-9+.-]*://|www\.)\S+", re.IGNORECASE),  # URL
    re.compile(r"(?:[a-z0-9-]+\.)+[a-z]{2,}(?:/\S*)?", re.IGNORECASE),  # bare domain
)


def is_literal(value):
    """True when a value is only an email, URL/domain, number or symbols: nothing to translate."""
    v = value.strip()
    if not v:
        return False
    if not letters_of(v):  # numbers, punctuation, emoji, symbols
        return True
    return any(r.fullmatch(v) for r in LITERAL_RES)


def check_translation(rep, path, key, src, tgt, locale, cfg, glossary, meta):
    lang = lang_of(locale)
    if isinstance(meta, dict) and meta.get("x-doNotTranslate") is True:
        # Endonyms, emails, codes…: the translation must be the source, byte for byte.
        if tgt.raw != src.raw:
            rep.fail(path, key, "do-not-translate",
                     "key is marked x-doNotTranslate; copy the source verbatim: %s"
                     % json.dumps(src.raw, ensure_ascii=False))
        return
    literal = is_literal(src.raw)
    if not tgt.raw.strip():
        if src.raw.strip():
            rep.fail(path, key, "empty", "translation is empty")
        return
    if tgt.err is not None:
        rep.fail(path, key, "icu-syntax", tgt.err)
    if src.nodes is not None and tgt.nodes is not None:
        sk, tk = arg_kinds(src.nodes), arg_kinds(tgt.nodes)
        if sk != tk:
            rep.fail(path, key, "placeholders",
                     "arguments differ: source %s, target %s" % (_fmt_kinds(sk), _fmt_kinds(tk)))
        elif simple_names(src.nodes) != simple_names(tgt.nodes):
            rep.fail(path, key, "placeholders",
                     "plain {name} uses differ: source %s, target %s (a plural that never shows "
                     "its number loses it)" % (sorted(simple_names(src.nodes)),
                                               sorted(simple_names(tgt.nodes))))
        else:
            for name, kind in sorted(sk.items()):
                if kind == "select":
                    a = _select_keys(src.nodes, name)
                    b = _select_keys(tgt.nodes, name)
                    if a != b:
                        rep.fail(path, key, "select-cases",
                                 "select '%s' cases differ: source %s, target %s"
                                 % (name, sorted(a), sorted(b)))
        check_plurals(rep, path, key, tgt, locale)
    # glossary
    src_text = src.text
    for term in glossary.dnt:
        if term_regex(term).search(src_text) and term not in tgt.raw:
            rep.fail(path, key, "glossary-dnt", "do-not-translate term '%s' is missing" % term)
    for source, tmap in glossary.terms:
        forms = glossary.forms_for(tmap, locale)
        if not forms:
            continue
        if term_regex(source, re.IGNORECASE).search(src_text):
            low = tgt.raw.casefold()
            if not any(f.casefold() in low for f in forms):
                rep.fail(path, key, "glossary-term",
                         "term '%s' should be translated as one of: %s" % (source, ", ".join(forms)))
    # max length
    limit = glossary.max_length.get(key)
    if limit is None:
        x = meta.get("x-maxLength") if isinstance(meta, dict) else None
        if isinstance(x, int) and not isinstance(x, bool):
            limit = x
    if limit is not None and tgt.width > limit:
        rep.fail(path, key, "max-length", "width %d exceeds the maximum %d" % (tgt.width, limit))
    # script and untranslated (skipped for literal values: email, URL, number, symbols;
    # and for a copy of the source that the glossary allows)
    identical = tgt.raw.strip() == src.raw.strip()
    exempt = literal or (identical and key in glossary.allow_identical)
    if not exempt:
        check_script(rep, path, key, src, tgt, locale, cfg, glossary)
    if not exempt and identical and lang != lang_of(cfg.template_locale):
        quoted = quoted_letters(src, cfg)
        words = [w for w in src_text.split() if WORD_RE.search(w)]
        rest = "".join(c for c in strip_dnt(src_text, glossary.dnt) if c not in quoted)
        if len(words) >= 3 and WORD_RE.search(rest):
            rep.fail(path, key, "untranslated", "translation is identical to the source")
    # whitespace
    sl = src.raw[: len(src.raw) - len(src.raw.lstrip())]
    tl = tgt.raw[: len(tgt.raw) - len(tgt.raw.lstrip())]
    sr = src.raw[len(src.raw.rstrip()):]
    tr = tgt.raw[len(tgt.raw.rstrip()):]
    if sl != tl or sr != tr:
        rep.fail(path, key, "whitespace", "leading/trailing whitespace differs from the source")
    elif src.raw.count("\n") != tgt.raw.count("\n"):
        rep.fail(path, key, "whitespace",
                 "newline count differs: source %d, target %d" % (src.raw.count("\n"), tgt.raw.count("\n")))
    check_ending(rep, path, key, src, tgt)
    # warnings
    sw = src.width
    if sw >= 10 and tgt.width > 1.8 * sw:
        rep.warn(path, key, "length-ratio", "width %d is more than 1.8x the source width %d" % (tgt.width, sw))


def _fmt_kinds(kinds):
    return "{" + ", ".join("%s:%s" % (k, v) for k, v in sorted(kinds.items())) + "}"


def _select_keys(nodes, name):
    out = set()
    for n in walk(nodes):
        if isinstance(n, Branched) and n.kind == "select" and n.name == name:
            out |= set(k for k, _ in n.branches)
    return out


def check_template_file(rep, cfg, tdata):
    path = cfg.template_path
    loc = cfg.template_locale
    rep.files += 1
    declared = tdata.get("@@locale")
    if declared is not None and norm_locale(str(declared)) != norm_locale(loc):
        rep.fail(path, "-", "locale", "@@locale '%s' does not match file locale '%s'" % (declared, loc))
    described = total = 0
    for key, val in tdata.items():
        if key.startswith("@"):
            continue
        if not isinstance(val, str):
            rep.fail(path, key, "json", "value is not a string")
            continue
        total += 1
        meta = tdata.get("@" + key)
        if isinstance(meta, dict) and isinstance(meta.get("description"), str) and meta["description"].strip():
            described += 1
        msg = Msg(val, cfg.relax, cfg.escaping)
        if msg.err:
            rep.fail(path, key, "icu-syntax", msg.err)
        else:
            check_plurals(rep, path, key, msg, loc)
    rep.info("%s: %d/%d keys have a description" % (rep.rel(path), described, total))


def check_target_file(rep, cfg, glossary, tmpl, tdata_meta, locale, path):
    rep.files += 1
    data, err = load_strict(path)
    if err:
        rep.fail(path, "-", "json", err)
        return
    declared = data.get("@@locale")
    if declared is not None and norm_locale(str(declared)) != norm_locale(locale):
        rep.fail(path, "-", "locale", "@@locale '%s' does not match file locale '%s'" % (declared, locale))
    for key, src in tmpl:
        if key not in data:
            rep.fail(path, key, "missing-key", "key is missing from the translation")
            continue
        val = data[key]
        if not isinstance(val, str):
            rep.fail(path, key, "json", "value is not a string")
            continue
        check_translation(rep, path, key, src, Msg(val, cfg.relax, cfg.escaping), locale, cfg, glossary,
                          tdata_meta.get("@" + key, {}))
    known = set(k for k, _ in tmpl)
    for key in data:
        if not key.startswith("@") and key not in known:
            rep.fail(path, key, "extra-key", "key does not exist in the template")


def run_check(root, arb_dir_arg, lang_arg, glossary_arg):
    cfg = load_config(root, arb_dir_arg, lang_arg, glossary_arg)
    if os.path.isfile(cfg.glossary_path):
        glossary = load_glossary(cfg.glossary_path)
    else:
        glossary = Glossary()
        print("info: no glossary at %s; glossary checks skipped" % os.path.relpath(cfg.glossary_path, root))
    rep = Report(root)
    tdata, err = load_strict(cfg.template_path)
    if err:
        rep.files += 1
        rep.fail(cfg.template_path, "-", "json", err)
        return rep
    if cfg.check_template:
        check_template_file(rep, cfg, tdata)
    tmpl = []
    for key, val in tdata.items():
        if key.startswith("@") or not isinstance(val, str):
            continue
        tmpl.append((key, Msg(val, cfg.relax, cfg.escaping)))
    for locale, path in cfg.targets:
        check_target_file(rep, cfg, glossary, tmpl, tdata, locale, path)
    return rep


# --------------------------------------------------------------------------
# diff: which translations to look at again (advisory)
# --------------------------------------------------------------------------

DIFF_LIMIT = 40


def _message_keys(data):
    return {k: v for k, v in data.items() if not k.startswith("@") and isinstance(v, str)}


def _bare(text):
    """Text without whitespace and punctuation (for the 'punctuation' tag)."""
    return "".join(c for c in text if unicodedata.category(c)[0] not in "PZC")


def _change_kind(old, new, cfg):
    """'punctuation' when only punctuation/whitespace changed AND the ICU
    arguments are the same; braces are punctuation to _bare, so `{a}` -> `a`
    (a placeholder turned into text) must stay a 'text' change."""
    if _bare(old) != _bare(new):
        return "text"
    old_nodes, old_err = parse_icu(old, cfg.relax, cfg.escaping)
    new_nodes, new_err = parse_icu(new, cfg.relax, cfg.escaping)
    if old_err or new_err:
        return "text"
    return "punctuation" if arg_kinds(old_nodes) == arg_kinds(new_nodes) else "text"


def _old_arb(root, mb, path):
    """Parsed ARB at the merge-base (dict), {} when absent or unreadable."""
    text = gitc.show_at(root, mb, os.path.relpath(path, root).replace(os.sep, "/"))
    if text is None:
        return {}
    try:
        data = json.loads(text)
    except ValueError:
        return {}
    return data if isinstance(data, dict) else {}


def _plural(n, word):
    return "%d %s%s" % (n, word, "" if n == 1 else "s")


def compute_diff(root, base_arg, arb_dir_arg, lang_arg):
    """Return the diff as a dict. Raises ConfigError for usage/config/git problems."""
    try:
        label, mb = gitc.resolve_base(root, base_arg)
    except gitc.GitError as e:
        raise ConfigError("%s\nNext: pass `--base <ref>`." % e)
    cfg = load_config(root, arb_dir_arg, lang_arg, None)
    now, err = load_strict(cfg.template_path)
    if err:
        raise ConfigError("%s: %s" % (os.path.relpath(cfg.template_path, root), err))
    old = _old_arb(root, mb, cfg.template_path)
    now_m, old_m = _message_keys(now), _message_keys(old)
    added = [k for k in now_m if k not in old_m]
    deleted = [k for k in old_m if k not in now_m]
    modified = {}
    for k, v in now_m.items():
        if k in old_m and old_m[k] != v:
            modified[k] = _change_kind(old_m[k], v, cfg)
    targets = {}
    for loc, path in cfg.targets:
        tdata, terr = load_strict(path)
        if terr:
            print("warn: %s: %s (skipped)" % (os.path.relpath(path, root), terr), file=sys.stderr)
            continue
        targets[loc] = (_message_keys(tdata), _message_keys(_old_arb(root, mb, path)))

    def meta(k):
        m = now.get("@" + k)
        return m if isinstance(m, dict) else {}

    outdated, missing, stale = {}, {}, {}
    for k, change in modified.items():
        for loc, (tn, to) in targets.items():
            if k in tn and k in to and tn[k] == to[k]:
                e = outdated.setdefault(k, {"previousSource": old_m[k], "currentSource": now_m[k],
                                            "change": change, "meta": meta(k), "locales": {}})
                e["locales"][loc] = tn[k]
    for k in list(added) + list(modified):
        for loc, (tn, _to) in targets.items():
            if k not in tn:
                e = missing.setdefault(k, {"currentSource": now_m[k], "meta": meta(k), "locales": []})
                e["locales"].append(loc)
    for k in deleted:
        for loc, (tn, _to) in targets.items():
            if k in tn:
                stale.setdefault(k, []).append(loc)
    return {"base": label, "mergeBase": mb, "template": os.path.basename(cfg.template_path),
            "lang": (cfg.targets[0][0] if cfg.targets else lang_arg) if lang_arg else None,
            "nTargets": len(targets),
            "added": added, "deleted": deleted, "modified": modified,
            "outdated": outdated, "missing": missing, "stale": stale}


def diff_json(d):
    single = d["lang"] is not None
    out = {"base": d["base"], "mergeBase": d["mergeBase"][:7]}
    if single:
        out["lang"] = d["lang"]
    outdated = {}
    for k, e in d["outdated"].items():
        item = {"previousSource": e["previousSource"], "currentSource": e["currentSource"]}
        if single:
            item["currentTranslation"] = next(iter(e["locales"].values()))
        item["change"] = e["change"]
        item["meta"] = e["meta"]
        if not single:
            item["locales"] = list(e["locales"])
        outdated[k] = item
    missing = {}
    for k, e in d["missing"].items():
        item = {"currentSource": e["currentSource"], "meta": e["meta"]}
        if not single:
            item["locales"] = e["locales"]
        missing[k] = item
    out["outdated"] = outdated
    out["missing"] = missing
    out["stale"] = list(d["stale"]) if single else d["stale"]
    return out


def _bucket(lines, rows):
    for row in rows[:DIFF_LIMIT]:
        lines.append(row)
    if len(rows) > DIFF_LIMIT:
        lines.append("  … %d more (use `--json`)" % (len(rows) - DIFF_LIMIT))


def diff_text(d):
    lines = ["ARB changes since %s (merge-base %s), source: %s" % (d["base"], d["mergeBase"][:7], d["template"])]
    nA, nD, nM = len(d["added"]), len(d["deleted"]), len(d["modified"])
    if not (nA or nD or nM):
        lines.append("No key changed in the source ARB file.")
        return "\n".join(lines)
    punct = sum(1 for c in d["modified"].values() if c == "punctuation")
    lines.append("%-11s %s" % ("Added", _plural(nA, "key")))
    mod = "%-11s %s" % ("Modified", _plural(nM, "key"))
    if punct:
        mod += " (%d punctuation/whitespace only: review the adaptation)" % punct
    lines.append(mod)
    lines.append("%-11s %s" % ("Deleted", _plural(nD, "key")))
    single = d["lang"] is not None

    def width(keys):
        return max(len(k) for k in keys) + 2

    if d["outdated"]:
        lines += ["", "Potentially outdated translations"]
        w = width(d["outdated"])
        rows = []
        for k, e in d["outdated"].items():
            row = "  %-*s %s" % (w, k, _plural(len(e["locales"]), "locale"))
            if e["change"] == "punctuation":
                row += "   (punctuation/whitespace)"
            rows.append(row)
        _bucket(lines, rows)
    if d["missing"]:
        lines += ["", "Missing translations"]
        w = width(d["missing"])
        _bucket(lines, ["  %-*s %s" % (w, k, _plural(len(e["locales"]), "locale"))
                        for k, e in d["missing"].items()])
    if d["stale"]:
        lines += ["", "Still present after deletion"]
        w = width(d["stale"])
        _bucket(lines, ["  %-*s %s (%s)" % (w, k, _plural(len(v), "locale"), ", ".join(v))
                        for k, v in d["stale"].items()])
    if not (d["outdated"] or d["missing"] or d["stale"]):
        lines += ["", "Nothing to review in %s." % ("this locale" if single else "the target files")]
    return "\n".join(lines)


def run_diff(root, base_arg, arb_dir_arg, lang_arg, as_json):
    d = compute_diff(root, base_arg, arb_dir_arg, lang_arg)
    if as_json:
        print(json.dumps(diff_json(d), ensure_ascii=False, indent=1))
    else:
        print(diff_text(d))
    return 0


# --------------------------------------------------------------------------
# CLI
# --------------------------------------------------------------------------


def build_parser():
    p = argparse.ArgumentParser(prog="farb", description="Quality gate for Flutter ARB translation files.")
    p.add_argument("--root", default=None, help="project root (default: current directory)")
    sub = p.add_subparsers(dest="cmd")
    c = sub.add_parser("check", help="run the blocking gate")
    c.add_argument("arb_dir", nargs="?", default=None)
    c.add_argument("--lang", default=None)
    c.add_argument("--glossary", default=None)
    d = sub.add_parser("diff", help="advisory: translations to review after source changes")
    d.add_argument("arb_dir", nargs="?", default=None)
    d.add_argument("--base", default=None, help="compare against merge-base of REF and HEAD (default: main, master, HEAD)")
    d.add_argument("--lang", default=None)
    d.add_argument("--json", action="store_true")
    s = sub.add_parser("score", help="advisory scoring (not implemented yet)")
    s.add_argument("lang")
    return p


def main(argv=None):
    parser = build_parser()
    try:
        args = parser.parse_args(argv)
    except SystemExit as e:
        return e.code if isinstance(e.code, int) else 2
    if args.cmd == "score":
        print("farb score: not implemented yet (advisory LaBSE + back-translation; see target-languages.md §6.3)")
        return 0
    if args.cmd not in ("check", "diff"):
        parser.print_usage(sys.stderr)
        return 2
    root = os.path.abspath(args.root or os.getcwd())
    if args.cmd == "diff":
        try:
            return run_diff(root, args.base, args.arb_dir, args.lang, args.json)
        except ConfigError as e:
            print("farb: error: %s" % e, file=sys.stderr)
            return 2
    try:
        rep = run_check(root, args.arb_dir, args.lang, args.glossary)
    except ConfigError as e:
        print("farb: error: %s" % e, file=sys.stderr)
        return 2
    print("farb check: %d file(s), %d failure(s), %d warning(s)" % (rep.files, rep.failures, rep.warnings))
    return 1 if rep.failures else 0


if __name__ == "__main__":
    sys.exit(main())
