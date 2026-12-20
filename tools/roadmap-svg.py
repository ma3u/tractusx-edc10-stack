#!/usr/bin/env python3
"""Draw presentation/img/migration-roadmap.svg, the roadmap of the migration to Eclipse EDC 1.0.0.

Dates from the Tractus-X release planning board (checked 20 Dec 2026). Run: python3 tools/roadmap-svg.py
"""
from datetime import date
from pathlib import Path
from xml.sax.saxutils import escape

OUT = Path(__file__).resolve().parent.parent / "presentation" / "img" / "migration-roadmap.svg"

W, H = 1600, 760
X0, X1 = 250, 1570                      # the time axis
START, END = date(2026, 12, 1), date(2027, 10, 1)
BG, CARD, RULE = "#0d1b26", "#172f42", "#2a4558"
INK, BODY, MUTED = "#eef3f6", "#b9c7d1", "#8399a8"
ACCENT, AMBER, OK, OLD = "#4fc3f7", "#f2b632", "#3fb950", "#a77bd1"
SANS = "'DM Sans', Arial, Helvetica, sans-serif"
HEAD = "'Sora', Verdana, Arial, sans-serif"


def x(d):
    return X0 + (X1 - X0) * (d - START).days / (END - START).days


out = []


def text(x_, y_, s, size=19, fill=BODY, weight=400, anchor="start", font=SANS):
    out.append(f'<text x="{x_:.1f}" y="{y_:.1f}" font-family="{font}" font-size="{size}" font-weight="{weight}" '
               f'fill="{fill}" text-anchor="{anchor}">{escape(s)}</text>')


def bar(d0, d1, y_, label, color, sub=None, h=40):
    x0, x1 = x(d0), x(d1)
    out.append(f'<rect x="{x0:.1f}" y="{y_}" width="{x1 - x0:.1f}" height="{h}" rx="9" fill="{color}" fill-opacity="0.18" '
               f'stroke="{color}" stroke-width="2"/>')
    # A label that doesn't fit inside a short bar goes right of it (about 0.56 em per character in DM Sans/Arial).
    fits = max(len(label) * 18, len(sub or "") * 15) * 0.56 + 24 <= x1 - x0
    tx = x0 + 12 if fits else x1 + 10
    text(tx, y_ + (17 if sub else 26), label, 18, INK, 600)
    if sub:
        text(tx, y_ + 34, sub, 15, BODY)


def milestone(d, y_, label, color, below=False, big=False, anchor="middle", dx=0):
    cx, r = x(d), (13 if big else 10)
    out.append(f'<path d="M{cx:.1f} {y_ - r} L{cx + r:.1f} {y_} L{cx:.1f} {y_ + r} L{cx - r:.1f} {y_} Z" fill="{color}"/>')
    for i, line in enumerate(label.split("\n") if label else []):
        ty = (y_ + r + 22 + i * 20) if below else (y_ - r - 10 - (len(label.split("\n")) - 1 - i) * 20)
        text(cx + dx, ty, line, 17 if not big else 19, INK if big else BODY, 700 if big else 500, anchor)


out.append(f'<rect width="{W}" height="{H}" rx="18" fill="{BG}"/>')

# months
m = date(2026, 12, 1)
while m < END:
    nxt = date(m.year + (m.month == 12), m.month % 12 + 1, 1)
    out.append(f'<line x1="{x(m):.1f}" y1="50" x2="{x(m):.1f}" y2="690" stroke="{RULE}" stroke-width="1"/>')
    text((x(m) + x(nxt)) / 2, 38, m.strftime("%b %Y") if m.month in (12, 1) else m.strftime("%b"), 17, MUTED, 600, "middle")
    m = nxt

# lanes: (name, top, height)
LANES = [("Tractus-X releases", 56, 130), ("Community", 194, 162), ("My contributions", 364, 162), ("Members", 534, 152)]
for name, y_, h in LANES:
    out.append(f'<rect x="20" y="{y_}" width="{W - 40}" height="{h}" rx="12" fill="{CARD}" fill-opacity="0.55"/>')
    text(36, y_ + 32, name, 20, INK, 700, font=HEAD)

# today
t = x(date(2026, 12, 20))
out.append(f'<line x1="{t:.1f}" y1="50" x2="{t:.1f}" y2="690" stroke="{OK}" stroke-width="2" stroke-dasharray="6 6"/>')
text(t + 6, 710, "today, 20 Dec", 15, OK, 600)

# lane 1: releases (milestones above and below the middle line)
yl = 121
out.append(f'<line x1="{X0}" y1="{yl}" x2="{X1}" y2="{yl}" stroke="{RULE}" stroke-width="2"/>')
milestone(date(2026, 12, 18), yl, "Eclipse EDC\n1.0.0, 18 Dec", OK, below=False, anchor="start", dx=-8)
milestone(date(2027, 2, 24), yl, "Open Planning\nR27.06, 24 Feb", ACCENT, below=False)
milestone(date(2027, 3, 17), yl, "R27.03, 17 Mar\n(planning closed)", MUTED, below=True)
milestone(date(2027, 5, 5), yl, "Feature Freeze\n5 May", AMBER, below=False)
milestone(date(2027, 5, 26), yl, "Open Planning\nR27.09, 26 May", MUTED, below=True)
milestone(date(2027, 6, 16), yl, "R27.06\n16 Jun", ACCENT, below=False, big=True)
milestone(date(2027, 9, 15), yl, "R27.09\n15 Sep", MUTED, below=False, anchor="end", dx=8)

# lane 2: community, one row per step so the labels can run past a short bar
bar(date(2026, 12, 21), date(2027, 1, 31), 210, "Discussion in tractusx-edc", ACCENT, "tractusx-dev · a decision record")
bar(date(2027, 2, 1), date(2027, 2, 23), 256, "Feature in sig-release", ACCENT, "Prep-R27.06 · a committer sets it to Backlog")
bar(date(2027, 2, 24), date(2027, 6, 16), 302, "R27.06: reviews, IP reviews, release tests", ACCENT, "committers lgblaumeiser, bmg13, AndrYurk · tests 13 May to 3 Jun")

# lane 3: my contributions
bar(date(2026, 12, 2), date(2027, 2, 23), 380, "Wave 1: BDRS #560, TestLab, ICHub", OK, "on today's releases · AI disclosed · IP review")
bar(date(2027, 6, 17), date(2027, 9, 15), 380, "Wave 4: collections, stack", OLD, "where they live: to agree")
bar(date(2027, 2, 24), date(2027, 5, 4), 426, "Wave 2: the profile upstream", AMBER, "and the migration guide (TRG 1.09)")
bar(date(2027, 3, 15), date(2027, 6, 16), 472, "Wave 3: SDK dialect, TestLab, ICHub", AMBER, "after an SDK release")
text(36, 422, "Done: fork, stack and", 15, OK, 600)
text(36, 442, "profile on EDC 1.0.0,", 15, OK, 600)
text(36, 462, "CI run #37", 15, OK, 600)

# lane 4: members
milestone(date(2027, 2, 24), 620, "Announce the breaking\nchanges on tractusx-dev", AMBER, below=False, anchor="start", dx=-8)
bar(date(2027, 6, 16), date(2027, 9, 15), 600, "Tractus-X EDC 0.x supported", OLD, "upgrade partner by partner")
text(x(date(2027, 6, 16)) - 14, 566, "Migration guide, profile and tests", 17, BODY, 500, "end")
text(x(date(2027, 6, 16)) - 14, 586, "ship with R27.06", 17, BODY, 500, "end")
milestone(date(2027, 6, 16), 578, "", ACCENT)

text(36, 745, "Proposed, not yet agreed with the maintainers. Release dates: Tractus-X release planning board, read 20 Dec 2026.",
     16, MUTED)

svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" role="img" '
       f'aria-label="Roadmap of the migration to Eclipse EDC 1.0.0 in Tractus-X, December 2026 to September 2027">\n'
       + "\n".join(out) + "\n</svg>\n")
OUT.write_text(svg)
print(OUT)
