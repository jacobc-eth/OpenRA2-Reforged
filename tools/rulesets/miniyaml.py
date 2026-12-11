"""Minimal MiniYaml reader with OpenRA's rule inheritance, for comparing rule sets offline.

load_rules(paths) -> {actor: Node} with Inherits resolved and -Removals applied (like MiniYaml.ResolveInherits).
A Node has .value (str) and .children (ordered dict key -> Node). Keys keep their @suffix.
"""
import re
from collections import OrderedDict


class Node:
    __slots__ = ("value", "children")

    def __init__(self, value="", children=None):
        self.value = value
        self.children = children if children is not None else OrderedDict()

    def get(self, path, default=None):
        n = self
        for k in path.split("/"):
            if k not in n.children:
                return default
            n = n.children[k]
        return n.value

    def copy(self):
        return Node(self.value, OrderedDict((k, v.copy()) for k, v in self.children.items()))

    def __repr__(self):
        return f"Node({self.value!r}, {list(self.children)})"


def parse_file(path):
    """Returns a list of (key, Node) top-level entries (duplicates kept in order)."""
    root = []
    stack = [(-1, None)]  # (indent, node)
    with open(path, encoding="utf-8-sig") as f:
        for raw in f:
            line = raw.rstrip("\n").rstrip("\r")
            stripped = line.lstrip("\t")
            indent = len(line) - len(stripped)
            # comments: '#' starts a comment unless escaped
            body = re.sub(r"(?<!\\)#.*$", "", stripped).rstrip()
            if not body:
                continue
            if ":" in body:
                key, _, value = body.partition(":")
                key, value = key.strip(), value.strip()
            else:
                key, value = body.strip(), ""
            node = Node(value)
            while stack and stack[-1][0] >= indent:
                stack.pop()
            parent = stack[-1][1]
            if parent is None:
                root.append((key, node))
            else:
                if key in parent.children:
                    merge_into(parent.children[key], node)
                else:
                    parent.children[key] = node
            stack.append((indent, parent.children[key] if parent is not None else node))
    return root


def merge_into(base, over):
    """Merge `over` into `base` (later definition wins, children merged recursively, -Key removes)."""
    if over.value != "" or not over.children:
        base.value = over.value
    for k, v in over.children.items():
        if k.startswith("-"):
            base.children.pop(k[1:], None)
        elif k in base.children:
            merge_into(base.children[k], v)
        else:
            base.children[k] = v.copy()
    return base


def load_raw(paths):
    tree = OrderedDict()
    for p in paths:
        for key, node in parse_file(p):
            if key.startswith("-"):
                tree.pop(key[1:], None)
            elif key in tree:
                merge_into(tree[key], node)
            else:
                tree[key] = node
    return tree


def resolve(tree, name, cache, stack=()):
    if name in cache:
        return cache[name]
    if name in stack:
        raise ValueError("inheritance loop at " + name)
    src = tree[name]
    out = Node(src.value)
    # Inherits first (in order), then own nodes on top.
    for k, v in src.children.items():
        if k == "Inherits" or k.startswith("Inherits@"):
            parent = v.value
            if parent not in tree:
                continue
            merge_into(out, resolve(tree, parent, cache, stack + (name,)).copy())
    for k, v in src.children.items():
        if k == "Inherits" or k.startswith("Inherits@"):
            continue
        if k.startswith("-"):
            out.children.pop(k[1:], None)
        elif k in out.children:
            merge_into(out.children[k], v)
        else:
            out.children[k] = v.copy()
    cache[name] = out
    return out


def load_rules(paths):
    tree = load_raw(paths)
    cache = {}
    return {k: resolve(tree, k, cache) for k in tree if not k.startswith("^")}


def traits(node, prefix):
    """All children whose key is `prefix` or `prefix@tag`."""
    return [(k, v) for k, v in node.children.items() if k == prefix or k.startswith(prefix + "@")]
