"""Reads the plain-data Luau modules the game and the generator share.

Only literals: a module that returns a table of strings, numbers, booleans, nil and nested
tables. Anything else is an error, so a pattern that grows code is caught here.
"""

import os
import re

_TOKEN = re.compile(
    r"""
    (?P<space>\s+)
  | (?P<block>--\[(?P<eq>=*)\[.*?\](?P=eq)\])
  | (?P<comment>--[^\n]*)
  | (?P<string>"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')
  | (?P<number>0[xX][0-9a-fA-F]+|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?)
  | (?P<name>[A-Za-z_][A-Za-z0-9_]*)
  | (?P<op>[{}\[\]=,;\-])
    """,
    re.VERBOSE | re.DOTALL,
)

_ESCAPES = {"n": "\n", "t": "\t", "\\": "\\", '"': '"', "'": "'"}


def _tokens(text):
    position = 0
    found = []

    while position < len(text):
        match = _TOKEN.match(text, position)

        if match is None:
            raise ValueError(f"unexpected {text[position:position + 20]!r}")

        kind = match.lastgroup
        position = match.end()

        if kind in ("space", "block", "comment", "eq"):
            continue

        found.append((kind, match.group(kind)))

    return found


def _unquote(literal):
    body = literal[1:-1]
    return re.sub(r"\\(.)", lambda m: _ESCAPES.get(m.group(1), m.group(1)), body)


class _Parser:
    def __init__(self, tokens):
        self.tokens = tokens
        self.index = 0

    def peek(self):
        return self.tokens[self.index] if self.index < len(self.tokens) else (None, None)

    def take(self, value=None):
        token = self.peek()

        if token[0] is None or (value is not None and token[1] != value):
            raise ValueError(f"expected {value!r}, got {token[1]!r}")

        self.index += 1
        return token

    def value(self):
        kind, text = self.peek()

        if text == "{":
            return self.table()

        if text == "-":
            self.take("-")
            return -self.value()

        self.take()

        if kind == "string":
            return _unquote(text)

        if kind == "number":
            number = float(int(text, 16)) if text.lower().startswith("0x") else float(text)
            return int(number) if number.is_integer() and "." not in text and "e" not in text.lower() else number

        if kind == "name" and text in ("true", "false", "nil"):
            return {"true": True, "false": False, "nil": None}[text]

        raise ValueError(f"not a literal: {text!r}")

    def table(self):
        self.take("{")
        items = []
        fields = {}

        while self.peek()[1] != "}":
            kind, text = self.peek()
            after = self.tokens[self.index + 1][1] if self.index + 1 < len(self.tokens) else None

            if text == "[":
                self.take("[")
                key = self.value()
                self.take("]")
                self.take("=")
                fields[key] = self.value()
            elif kind == "name" and after == "=" and text not in ("true", "false", "nil"):
                self.take()
                self.take("=")
                fields[text] = self.value()
            else:
                items.append(self.value())

            if self.peek()[1] in (",", ";"):
                self.take()

        self.take("}")

        if fields and items:
            raise ValueError("a table mixes list items and fields")

        return fields if fields or not items else items


def loads(text):
    tokens = _tokens(text)
    parser = _Parser(tokens)
    parser.take("return")
    result = parser.value()

    if parser.peek()[0] is not None:
        raise ValueError("text after the returned table")

    return result


def load(path):
    with open(path, encoding="utf-8") as handle:
        return loads(handle.read())


def load_children(folder, recursive=False):
    """Every data module in a folder by file stem, skipping init.luau."""
    found = {}

    for name in sorted(os.listdir(folder)):
        path = os.path.join(folder, name)

        if os.path.isdir(path):
            if recursive:
                found.update(load_children(path, recursive=True))
        elif name.endswith(".luau") and name != "init.luau":
            found[name[: -len(".luau")]] = load(path)

    return found
