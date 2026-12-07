#!/usr/bin/env python3
"""Results table for a GitHub Actions run's Summary page.

Reads what the suites printed (saved with tee) and Bruno's JUnit files, and writes Markdown: one row per suite with
its counts, and below it every test with ✅, ❌ or ⏭. Colours in the console output are ignored.

    tools/ci-summary.py OUT_DIR [BRUNO_DIR] >> "$GITHUB_STEP_SUMMARY"

OUT_DIR holds <suite>.txt files; the suites it knows are listed in SUITES, in this order. A suite without its file
did not run and is shown as such.
"""
import pathlib
import re
import sys
import xml.etree.ElementTree as ET

SUITES = [  # file stem, title, kind
    ("e2e", "Data exchange (e2e.sh)", "checks"),
    ("tck", "TestLab: Tractus-X EDC E2E TCK (tck.sh)", "testlab"),
    ("smoke", "TestLab: connector-dtr-smoke (smoke.sh)", "testlab"),
    ("cx0126", "TestLab: CX-0126 Part Type TCK and the Industry Core suites (cx0126.sh)", "testlab"),
    ("dps-tck", "Data Plane Signaling TCK: siglet, tx-data-proxy (dps-tck.sh)", "dps"),
    ("ichub-journey", "Industry Core Hub journey (ichub-journey.sh)", "checks"),
    ("ichub-mcp", "ICHub MCP add-on (ichub-mcp.sh)", "exit"),
    ("hello", "Community Days exercise: Hello World TCK", "testlab"),
]
ANSI = re.compile(r"\x1b\[[0-9;]*m")
ROW = re.compile(r"^║\s+([✓✗-])\s+(.+?)\s+(PASS|FAIL|SKIP|ERROR)\s+[\d.]+s\s*║$")
ICON = {"PASS": "✅", "FAIL": "❌", "ERROR": "❌", "SKIP": "⏭"}


def testlab(text: str) -> list[tuple[str, str]]:
    """Rows of every TCK RUN SUMMARY box: (result, test name)."""
    rows, inside = [], False
    for line in text.splitlines():
        if "TCK RUN SUMMARY" in line:
            inside = True
        elif inside and line.startswith("╚"):
            inside = False
        elif inside and (m := ROW.match(line)):
            rows.append((m.group(3), m.group(2)))
    return rows


def checks(text: str) -> list[tuple[str, str]]:
    """Lines '  ✓ text' and '  ✗ text' of the stack's shell scripts."""
    rows = []
    for line in text.splitlines():
        m = re.match(r"^\s+([✓✗])\s+(.+)$", line)
        if m:
            rows.append(("PASS" if m.group(1) == "✓" else "FAIL", m.group(2).strip()))
    return rows


def dps(text: str) -> list[tuple[str, str]]:
    """Lines '    PASS|KNOWN|FAILED  <target> <case>[: reason]' of dps-tck.sh; a known failure is shown as skipped."""
    rows = []
    for line in text.splitlines():
        m = re.match(r"^\s+(PASS|KNOWN|FAILED)\s+(.+)$", line)
        if m:
            rows.append(({"PASS": "PASS", "KNOWN": "SKIP", "FAILED": "FAIL"}[m.group(1)], m.group(2).strip()))
    return rows


def bruno(path: pathlib.Path) -> list[tuple[str, str]]:
    rows = []
    for case in ET.parse(path).getroot().iter("testcase"):
        failed = case.find("failure") is not None or case.find("error") is not None
        skipped = case.find("skipped") is not None
        rows.append(("SKIP" if skipped else "FAIL" if failed else "PASS", case.get("name", "?")))
    return rows


def main() -> None:
    out = pathlib.Path(sys.argv[1])
    bruno_dir = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else None
    suites = []
    for stem, title, kind in SUITES:
        f = out / f"{stem}.txt"
        if not f.exists():
            continue
        text = ANSI.sub("", f.read_text(errors="replace")).replace("\r", "")
        if kind == "testlab":
            rows = testlab(text)
        elif kind == "checks":
            rows = checks(text)
        elif kind == "dps":
            rows = dps(text)
        else:
            code = (out / f"{stem}.exit").read_text().strip() if (out / f"{stem}.exit").exists() else "?"
            rows = [("PASS" if code == "0" else "FAIL", "tools listed, get_connector_info answered")]
        if not rows:  # the suite stopped before it printed a result
            rows = [("FAIL", "no result: see the step's log")]
        suites.append((title, rows))
    if bruno_dir and bruno_dir.is_dir():
        for xml in sorted(bruno_dir.glob("*.xml")):
            suites.append((f"Bruno: {xml.stem}", bruno(xml)))

    print("## Test results\n")
    print("| | Suite | Passed | Failed | Skipped |")
    print("|---|---|---:|---:|---:|")
    for title, rows in suites:
        n = {k: sum(1 for r, _ in rows if r == k) for k in ("PASS", "FAIL", "SKIP")}
        n["FAIL"] += sum(1 for r, _ in rows if r == "ERROR")
        print(f"| {'❌' if n['FAIL'] else '✅'} | {title} | {n['PASS']} | {n['FAIL']} | {n['SKIP']} |")
    for title, rows in suites:
        failed = any(r in ("FAIL", "ERROR") for r, _ in rows)
        print(f"\n<details{' open' if failed else ''}><summary>{'❌' if failed else '✅'} {title}</summary>\n")
        for r, name in rows:
            print(f"- {ICON[r]} {name}")
        print("\n</details>")


if __name__ == "__main__":
    main()
