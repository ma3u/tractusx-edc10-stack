#!/usr/bin/env python3
"""Add the Sopra Steria copyright notice the Group OSPO asked for (15 Dec 2026) to the license headers of a commit.

    python3 sopra-steria-header.py --base <upstream base> [files...]

Without files it takes the files the HEAD commit adds or changes. It is idempotent, so it can run as the exec step of
`git rebase <base> -x ...` over a whole branch.

- A file that exists in <base> (changed upstream file) gets one more copyright line after the existing ones:
      Copyright (c) 2026 Sopra Steria SE - https://www.soprasteria.de/
- A file that is new against <base> gets the Sopra Steria line before "Contributors to the Eclipse Foundation" and,
  after the copyright lines, the author:
      Author: Matthias Buchhorn-Roth <matthias.buchhorn@soprasteria.com>
  A new file that copied a proprietary "All rights reserved" header gets the Apache-2.0 text instead.
- Files without a license header (requirements.txt, generated bundles) are left alone.
"""
import argparse, pathlib, re, subprocess, sys

YEAR = "2026"
HOLDER = f"Copyright (c) {YEAR} Sopra Steria SE - https://www.soprasteria.de/"
AUTHOR = "Author: Matthias Buchhorn-Roth <matthias.buchhorn@soprasteria.com>"
COPYRIGHT = re.compile(r"^(?P<prefix>\s*(?:#+|\*|//)?\s*)Copyright \(c\)")
PROPRIETARY = [
    "This program and the accompanying materials are proprietary.",
    "All rights reserved. No part of this work may be used, copied,",
    "modified, or distributed without the prior written permission of",
    "the copyright holder.",
]
APACHE = [
    "This program and the accompanying materials are made available under the",
    "terms of the Apache License, Version 2.0 which is available at",
    "https://www.apache.org/licenses/LICENSE-2.0.",
    "",
    "Unless required by applicable law or agreed to in writing, software",
    'distributed under the License is distributed on an "AS IS" BASIS, WITHOUT',
    "WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the",
    "License for the specific language governing permissions and limitations",
    "under the License.",
]
HEAD_LINES = 40


def git(*a):
    return subprocess.run(["git", *a], capture_output=True, text=True)


def changed_in_head():
    out = git("diff-tree", "--no-commit-id", "--name-status", "-r", "--root", "HEAD").stdout
    return [l.split("\t")[-1] for l in out.splitlines() if l and l[0] in "AM"]


def is_new(base, path):
    return git("cat-file", "-e", f"{base}:{path}").returncode != 0


def fix(path: pathlib.Path, new: bool) -> str:
    try:
        text = path.read_text()
    except (UnicodeDecodeError, FileNotFoundError):
        return "skip (binary or gone)"
    lines = text.split("\n")
    head = lines[:HEAD_LINES]
    if any("Sopra Steria SE" in l for l in head):
        return "ok (already there)"
    idx = [i for i, l in enumerate(head) if COPYRIGHT.match(l)]
    if not idx:
        return "skip (no license header)"
    prefix = COPYRIGHT.match(lines[idx[0]]).group("prefix")
    blank = prefix.rstrip()
    last = idx[-1]
    if not new:
        lines.insert(last + 1, prefix + HOLDER)
        path.write_text("\n".join(lines))
        return "changed file: copyright line"
    contrib = next((i for i in idx if "Contributors to the Eclipse Foundation" in lines[i]), None)
    lines.insert(contrib if contrib is not None else last + 1, prefix + HOLDER)
    last += 1
    lines[last + 1:last + 1] = [blank, prefix + AUTHOR]
    note = "new file: copyright and author"
    body = [l[len(prefix):] if l.startswith(prefix) else l for l in lines[:HEAD_LINES + 3]]
    if PROPRIETARY[0] in body:
        start = body.index(PROPRIETARY[0])
        lines[start:start + len(PROPRIETARY)] = [(prefix + t) if t else blank for t in APACHE]
        lines = [l.replace("LicenseRef-All-Rights-Reserved", "Apache-2.0") if "SPDX-License-Identifier" in l else l
                 for l in lines]
        note += ", Apache-2.0 instead of all rights reserved"
    path.write_text("\n".join(lines))
    return note


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True, help="the upstream commit the branch starts from")
    ap.add_argument("files", nargs="*")
    a = ap.parse_args()
    root = pathlib.Path(git("rev-parse", "--show-toplevel").stdout.strip())
    for f in a.files or changed_in_head():
        print(f"{f}: {fix(root / f, is_new(a.base, f))}")


if __name__ == "__main__":
    sys.exit(main())
