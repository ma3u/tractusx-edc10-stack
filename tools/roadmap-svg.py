#!/usr/bin/env python3
"""Draw presentation/img/migration-roadmap.svg, the steps of the migration to Eclipse EDC 1.0.0.

Steps without dates: the contributor circle agrees on the order, the release follows. Run: python3 tools/roadmap-svg.py
"""
from pathlib import Path
from xml.sax.saxutils import escape

OUT = Path(__file__).resolve().parent.parent / "presentation" / "img" / "migration-roadmap.svg"

W, H = 1600, 760
BG, CARD, RULE = "#0d1b26", "#172f42", "#2a4558"
INK, BODY, MUTED = "#eef3f6", "#b9c7d1", "#8399a8"
ACCENT, AMBER, OK, OLD = "#4fc3f7", "#f2b632", "#3fb950", "#a77bd1"
SANS = "'DM Sans', Arial, Helvetica, sans-serif"
HEAD = "'Sora', Verdana, Arial, sans-serif"

out = []


def text(x, y, s, size=19, fill=BODY, weight=400, font=SANS):
    out.append(f'<text x="{x}" y="{y}" font-family="{font}" font-size="{size}" font-weight="{weight}" '
               f'fill="{fill}">{escape(s)}</text>')


def box(x, y, w, h, color, tag, title, lines, size=17):
    out.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="12" fill="{color}" fill-opacity="0.14" '
               f'stroke="{color}" stroke-width="2"/>')
    # Every line stays inside its box (about 0.56 em per character in DM Sans/Arial, 0.62 for the bold ones).
    for s, em in [(tag, 15 * 0.66), *((t, 21 * 0.62) for t in title), *((t, size * 0.56) for t in lines)]:
        if len(s) * em + 30 > w:
            raise SystemExit(f"too long for its box ({w} px): {s!r}")
    text(x + 16, y + 30, tag, 15, color, 700)
    for i, t in enumerate(title):
        text(x + 16, y + 60 + i * 26, t, 21, INK, 700, HEAD)
    y0 = y + 60 + len(title) * 26 + 10
    for i, t in enumerate(lines):
        text(x + 16, y0 + i * 25, t, size, BODY)


def arrow(x, y):
    out.append(f'<path d="M{x} {y - 9} L{x + 14} {y} L{x} {y + 9} Z" fill="{MUTED}"/>')


out.append(f'<rect width="{W}" height="{H}" rx="18" fill="{BG}"/>')
text(30, 46, "The migration, step by step", 22, INK, 700, HEAD)

BW, GAP, Y, BH = 288, 25, 70, 320
STEPS = [
    (OK, "DONE · DEC 2026", ["EDC 1.0.0", "runs"],
     ["Fork, stack and profile", "on Eclipse EDC 1.0.0", "Policies 45 / 45,", "own gate 14 / 14", "Discussion #3217 open"]),
    (ACCENT, "STEP 1 · AGREE", ["The steps and", "their order"],
     ["Connector weekly,", "from January 2027", "The thin image", "Who does the data plane", "The review effort"]),
    (ACCENT, "STEP 2 · TEST", ["Tractus-X EDC", "E2E tests"],
     ["Run them on the profile", "Catalog, policy and", "negotiation first", "Bring the gaps", "to the weekly"]),
    (AMBER, "STEP 3 · PREREQUISITE", ["The data plane", "on EDC 1.0"],
     ["Take over the code", "(#2841), then the new", "signalling API (#2863)", "Transfer, EDR and", "token refresh tests"]),
    (ACCENT, "STEP 4 · SWITCH", ["Profile and", "thin image"],
     ["Accepted when all", "E2E tests pass", "Upstream BOM plus", "the few extensions", "Migration guide", "Release when ready"]),
]
for i, (color, tag, title, lines) in enumerate(STEPS):
    x = 30 + i * (BW + GAP)
    box(x, Y, BW, BH, color, tag, title, lines)
    if i:
        arrow(x - GAP + 5, Y + BH // 2)

text(30, 434, "Alongside", 22, INK, 700, HEAD)
LW = (W - 60 - 3 * GAP) // 4
LANES = [
    (OK, "WAVE 1 · NOW", ["On today's releases"],
     ["BDRS #560, TestLab #145,", "three ICHub fixes", "Needs no decision on EDC 1.0"]),
    (AMBER, "WAVE 3 · AFTER STEP 1", ["SDK, TestLab, ICHub"],
     ["Management API v4 dialect,", "then TestLab and the hub", "on the SDK release"]),
    (OLD, "WAVE 4 · TO AGREE", ["Collections, stack"],
     ["Bruno collections and the", "Docker Compose stack:", "where they live"]),
    (OLD, "MEMBERS · AFTER STEP 4", ["Partner by partner"],
     ["Tractus-X EDC 0.x supported", "for at least one release", "after the first on EDC 1.0"]),
]
for i, (color, tag, title, lines) in enumerate(LANES):
    box(30 + i * (LW + GAP), 456, LW, 190, color, tag, title, lines)

text(30, 690, "No target dates: the contributor circle agrees on the steps, and the release follows.", 18, BODY, 600)
text(30, 722, "Proposed, not yet agreed with the maintainers. Status 25 Dec 2026.", 16, MUTED)

svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" role="img" '
       f'aria-label="Steps of the migration to Eclipse EDC 1.0.0 in Tractus-X: agree, test, data plane, switch">\n'
       + "\n".join(out) + "\n</svg>\n")
OUT.write_text(svg)
print(OUT)
