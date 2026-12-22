"""ICU message parser (Flutter gen-l10n flavour), stdlib only.

Shared by farb.py and fstr.sh. Plural rules (which need Babel) stay in farb.py.
"""

import re

PLURAL_ORDER = ["zero", "one", "two", "few", "many", "other"]
IDENT = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
# What gen-l10n accepts after `{name, date,` or `{name, time,`: an intl skeleton.
DATE_FORMAT = re.compile(r":\s*:\s*[A-Za-z0-9_|]+\s*}")


class ParseError(Exception):
    """ICU syntax error."""


# --------------------------------------------------------------------------
# ICU parser (Flutter gen-l10n flavour)
# --------------------------------------------------------------------------


class Text:
    def __init__(self, text):
        self.text = text


class Arg:
    def __init__(self, name):
        self.name = name


class Branched:
    """plural or select argument."""

    def __init__(self, kind, name, branches):
        self.kind = kind
        self.name = name
        self.branches = branches  # list of (key, [nodes])


class Parser:
    def __init__(self, s, relax=False, escaping=False):
        self.s = s
        self.i = 0
        self.relax = relax
        self.escaping = escaping

    def parse(self):
        nodes = self.message(top=True)
        return nodes

    def ws(self):
        while self.i < len(self.s) and self.s[self.i].isspace():
            self.i += 1

    def message(self, top):
        s, n = self.s, len(self.s)
        nodes, buf = [], []

        def flush():
            if buf:
                nodes.append(Text("".join(buf)))
                del buf[:]

        while self.i < n:
            c = s[self.i]
            if c == "{":
                start = self.i
                if self.relax:
                    try:
                        node = self.argument()
                    except ParseError:
                        self.i = start + 1
                        buf.append("{")
                        continue
                else:
                    node = self.argument()
                flush()
                nodes.append(node)
            elif c == "}":
                if not top:
                    break
                if self.relax:
                    buf.append("}")
                    self.i += 1
                else:
                    raise ParseError("unmatched '}' at position %d" % self.i)
            elif self.escaping and c == "'":
                nxt = s[self.i + 1] if self.i + 1 < n else ""
                if nxt == "'":
                    buf.append("'")
                    self.i += 2
                elif nxt in ("{", "}"):
                    self.i += 1
                    while self.i < n:
                        if s[self.i] == "'":
                            if self.i + 1 < n and s[self.i + 1] == "'":
                                buf.append("'")
                                self.i += 2
                                continue
                            self.i += 1
                            break
                        buf.append(s[self.i])
                        self.i += 1
                else:
                    buf.append("'")
                    self.i += 1
            else:
                buf.append(c)
                self.i += 1
        flush()
        return nodes

    def expect(self, ch, what):
        if self.i >= len(self.s) or self.s[self.i] != ch:
            raise ParseError("expected %s at position %d" % (what, self.i))
        self.i += 1

    def argument(self):
        start = self.i
        self.i += 1  # '{'
        self.ws()
        m = IDENT.match(self.s, self.i)
        if not m:
            raise ParseError("'{' at position %d does not start a valid argument" % start)
        name = m.group(0)
        self.i = m.end()
        self.ws()
        if self.i < len(self.s) and self.s[self.i] == "}":
            self.i += 1
            return Arg(name)
        self.expect(",", "',' or '}' after argument name '%s'" % name)
        self.ws()
        m = IDENT.match(self.s, self.i)
        if not m:
            raise ParseError("missing argument type for '%s' at position %d" % (name, self.i))
        kind = m.group(0)
        if kind in ("date", "time"):
            self.i = m.end()
            self.ws()
            self.expect(",", "',' after '%s'" % kind)
            self.ws()
            m = DATE_FORMAT.match(self.s, self.i)
            if not m:
                raise ParseError("expected a format such as '::yMMMd' for '%s' at position %d" % (name, self.i))
            self.i = m.end()
            return Arg(name)
        if kind not in ("plural", "select"):
            raise ParseError("unsupported argument type '%s' for '%s'" % (kind, name))
        self.i = m.end()
        self.ws()
        self.expect(",", "',' after '%s'" % kind)
        self.ws()
        if kind == "plural" and re.compile(r"offset\s*:").match(self.s, self.i):
            raise ParseError("Flutter does not support 'offset:' (plural '%s')" % name)
        branches = self.branches(kind, name)
        return Branched(kind, name, branches)

    def branches(self, kind, name):
        branches, seen = [], set()
        key_re = re.compile(r"=\d+|[A-Za-z_][A-Za-z0-9_]*") if kind == "plural" else IDENT
        while True:
            self.ws()
            if self.i >= len(self.s):
                raise ParseError("unterminated %s '%s'" % (kind, name))
            if self.s[self.i] == "}":
                self.i += 1
                break
            m = key_re.match(self.s, self.i)
            if not m:
                raise ParseError("invalid %s branch key in '%s' at position %d" % (kind, name, self.i))
            key = m.group(0)
            if key.startswith("=") and key not in ("=0", "=1", "=2"):
                raise ParseError("Flutter only accepts =0, =1 and =2 as exact cases, not '%s' in '%s'" % (key, name))
            if kind == "plural" and not key.startswith("=") and key not in PLURAL_ORDER:
                raise ParseError("unknown plural keyword '%s' in '%s'" % (key, name))
            if key in seen:
                raise ParseError("duplicate branch '%s' in '%s'" % (key, name))
            seen.add(key)
            self.i = m.end()
            self.ws()
            self.expect("{", "'{' after branch key '%s'" % key)
            msg = self.message(top=False)
            if self.i >= len(self.s):
                raise ParseError("unterminated branch '%s' in '%s'" % (key, name))
            self.expect("}", "'}' closing branch '%s'" % key)
            branches.append((key, msg))
        if "other" not in seen:
            raise ParseError("%s '%s' has no 'other' branch" % (kind, name))
        return branches


def parse_icu(s, relax=False, escaping=False):
    """Return (nodes, None) or (None, error message)."""
    try:
        return Parser(s, relax, escaping).parse(), None
    except ParseError as e:
        return None, str(e)


def walk(nodes):
    for n in nodes:
        yield n
        if isinstance(n, Branched):
            for _, sub in n.branches:
                for x in walk(sub):
                    yield x


def arg_kinds(nodes):
    """name -> 'simple' | 'plural' | 'select' (structured kinds win over simple)."""
    kinds = {}
    for n in walk(nodes):
        if isinstance(n, Arg):
            kinds.setdefault(n.name, "simple")
        elif isinstance(n, Branched):
            kinds[n.name] = n.kind
    return kinds


def simple_names(nodes):
    """Names used as a plain {name} anywhere, including inside plural/select branches."""
    return set(n.name for n in walk(nodes) if isinstance(n, Arg))


def plain(nodes):
    """Literal text only (no argument names); branches joined by spaces."""
    out = []
    for n in nodes:
        if isinstance(n, Text):
            out.append(n.text)
        elif isinstance(n, Branched):
            out.append(" ".join(plain(sub) for _, sub in n.branches))
    return "".join(out)
