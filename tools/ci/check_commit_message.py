#!/usr/bin/env python3
"""Check Commitizen-style commit messages.

Usage:
  check_commit_message.py <message-file>     one message, from the git hook
  check_commit_message.py --range A..B       every non-merge commit in A..B
"""
import re
import subprocess
import sys

TYPES = "feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert"
SUBJECT = re.compile(rf"(?:{TYPES})(?:\([a-z0-9][a-z0-9._/-]*\))?!?: (\S.*)")
SCISSORS = "# ------------------------ >8"


def problems(message):
    lines = message.split(SCISSORS)[0].rstrip().split("\n")
    subject = lines[0].rstrip()
    if subject.startswith(("Merge ", "fixup! ", "squash! ")):
        return []
    found = []
    match = SUBJECT.fullmatch(subject)
    if not match:
        found.append(f"subject must be 'type(scope): Summary', type one of {TYPES}")
    elif match.group(1)[0].islower():
        found.append("start the summary with a capital letter")
    if len(subject) > 50:
        found.append(f"subject is {len(subject)} characters; the limit is 50")
    if subject.endswith("."):
        found.append("drop the period at the end of the subject")
    if len(lines) > 1 and lines[1].strip():
        found.append("leave a blank line after the subject")
    for line in lines[2:]:
        # A single unbreakable word, such as a long link, cannot be wrapped.
        if len(line) > 72 and " " in line.strip() and "://" not in line:
            found.append(f"wrap the body at 72 characters: '{line[:40]}...'")
    return found


def git(*args):
    return subprocess.run(["git", *args], check=True, capture_output=True,
                          encoding="utf-8").stdout


def main(argv):
    if len(argv) == 2 and argv[0] == "--range":
        messages = [(sha[:7], git("log", "-1", "--format=%B", sha))
                    for sha in git("rev-list", "--no-merges", argv[1]).split()]
    elif len(argv) == 1:
        with open(argv[0], encoding="utf-8") as handle:
            text = handle.read().split(SCISSORS)[0]
        kept = [line for line in text.split("\n") if not line.startswith("#")]
        messages = [("message", "\n".join(kept).lstrip("\n"))]
    else:
        print(__doc__, file=sys.stderr)
        return 2
    failed = False
    for name, message in messages:
        for problem in problems(message):
            failed = True
            print(f"{name} '{message.split(chr(10))[0]}': {problem}", file=sys.stderr)
    if failed:
        print("See 'Commit messages' in AGENTS.md.", file=sys.stderr)
        return 1
    print(f"{len(messages)} commit message(s) OK.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
