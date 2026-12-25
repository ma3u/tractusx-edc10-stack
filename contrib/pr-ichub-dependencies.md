# chore(deps): update vulnerable backend dependencies, remove python-jose and ecdsa

## WHAT

- anyio 4.14.2, certifi 2026.10.18, cryptography 50.0.2, dnspython 2.9.2, pyasn1 0.6.5, python-multipart 0.0.34,
  urllib3 2.8.0
- `python-jose` removed: no code in the backend imports it, and no installed package requires it.
- `ecdsa` removed: only `python-jose` required it. Its `.trivyignore` entry (CVE-2024-23342) goes with it.

## WHY

These versions fix known vulnerabilities in the backend dependencies. `python-jose` and `ecdsa` have findings without a
fixed version. With this change, `pip-audit` reports 4 packages with findings instead of 13 (25 Dec 2026).

## FURTHER NOTES

- **Still open after this PR:** `starlette` (the released tractusx-sdk 0.8.x pins fastapi below 0.121, so it needs an SDK
  release first), and `filelock`, `jwcrypto` and `fastmcp`, which have their own Dependabot PRs (#732, #614, #705).
- **Overlap with Dependabot:** this PR covers the packages of #739, #711, #709, #703, #679, #664 and #621 in one step,
  tested together. If you prefer to merge those one by one, I can reduce this PR to the removal of `python-jose` and
  `ecdsa`.
- **`check-dependencies-backend` fails, and I can't fix that in this PR.** The workflow regenerates
  `DEPENDENCIES_ICHUB-BACKEND` and pushes it to the PR branch, which it can't do for a fork. Its last step would fail as
  well: it stops at any `restricted` entry, and the file on `main` already has 17. The last run on `main` failed at that
  step too. In the run for this PR, 19 packages are not verified automatically. One of them is updated here (anyio
  4.14.2, the version of #739), the others are not pinned in `requirements.txt`. The file is not changed in this PR.
- `pip check` is clean. The backend test suite passes on current `main` with this change (637 passed, 15 skipped: the S3
  tests need a storage server).

## AI disclosure

AI disclosure: this change was prepared with AI assistance. I reviewed it and tested it as described above.

Since the content is therefore not written 100% by Eclipse contributors,
[TRG 7.03](https://eclipse-tractusx.github.io/docs/release/trg-7/trg-7-03) asks for an IP review by the Eclipse IP Team
before the merge. Could a committer please request it? The PR has 1 commit and changes 2 files. It adds no new dependencies: it updates 7 and removes 2.

Contributed by Sopra Steria under the Apache License 2.0; commits signed off as matthias.buchhorn@sopra.com (ECA on
file).
