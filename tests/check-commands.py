#!/usr/bin/env python3
"""Check that every okteto command and flag in the Markdown files exists in the CLI.

Usage: check-commands.py OKTETO_BINARY FILE...

It reads the inline code and the code blocks that start with "okteto", and
compares them with the output of "okteto <command> --help". Prints one line per
problem, and exits with 1 if there's any.
"""

import functools
import re
import shlex
import subprocess
import sys

CLI = sys.argv[1]
# Hidden or special names that --help doesn't list.
ALIASES = {"ns": "namespace", "ctx": "context"}


@functools.lru_cache(maxsize=None)
def usage(path):
    """Subcommands and flags of a command, given as a tuple of names."""
    out = subprocess.run([CLI, *path, "--help"], capture_output=True, text=True, timeout=30)
    text = out.stdout + out.stderr
    commands = set()
    # The root command groups its commands under several titles, so take every
    # indented "name  description" line before the flags.
    for line in text.split("Flags:")[0].splitlines():
        m = re.match(r"^  ([a-z][a-z-]*)\s{2,}\S", line)
        if m:
            commands.add(m.group(1))
    flags = set(re.findall(r"(?<![\w-])(--?[a-zA-Z][\w-]*)", "\n".join(
        l for l in text.splitlines() if re.match(r"^\s+(-\w, )?--", l))))
    return commands, flags


def snippets(markdown):
    """Yield (line number, code) for the inline code and the code blocks."""
    fenced = False
    for number, line in enumerate(markdown.splitlines(), 1):
        if line.strip().startswith("```"):
            fenced = not fenced
        elif fenced:
            yield number, line.strip()
        else:
            for code in re.findall(r"`([^`]+)`", line):
                yield number, code


def problem(code):
    code = re.sub(r"\s#\s.*$", "", code)
    code = code.split(" -- ")[0]
    code = re.sub(r"<[^>]*>|\$\([^)]*\)|…", "X", code)
    try:
        words = shlex.split(code)
    except ValueError:
        words = code.split()
    path, rest = (), words[1:]
    while rest and ALIASES.get(rest[0], rest[0]) in usage(path)[0]:
        path, rest = path + (ALIASES.get(rest[0], rest[0]),), rest[1:]
    if not path:
        # "okteto X", with a placeholder instead of a command, is only prose.
        if not rest or rest[0].startswith("-") or not re.fullmatch(r"[a-z][a-z-]+", rest[0]):
            return None
        return f"unknown command '{rest[0]}'"
    if rest and usage(path)[0]:
        if re.fullmatch(r"[a-z][a-z-]+", rest[0]):
            return f"unknown command '{' '.join(path)} {rest[0]}'"
    for word in rest:
        flag = word.split("=")[0]
        if re.fullmatch(r"--?[a-zA-Z][\w-]*", flag) and flag not in usage(path)[1]:
            return f"'okteto {' '.join(path)}' has no flag {flag}"
    return None


def main():
    checked, bad = 0, 0
    for name in sys.argv[2:]:
        with open(name, encoding="utf-8") as f:
            for number, code in snippets(f.read()):
                for part in re.split(r"\s*(?:&&|\|\||\||;)\s*", code):
                    if not re.match(r"^okteto\s+\S", part):
                        continue
                    checked += 1
                    message = problem(part)
                    if message:
                        bad += 1
                        print(f"{name}:{number}: {message}: {part}")
    print(f"{checked} commands checked, {bad} problems")
    sys.exit(1 if bad or not checked else 0)


main()
