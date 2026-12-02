# chore(deps): fix HIGH findings of the backend dependencies

## WHAT

- anyio 4.14.2, certifi 2026.10.18, cryptography 50.0.2, dnspython 2.9.2, pyasn1 0.6.5, python-multipart 0.0.34,
  urllib3 2.8.0.
- python-jose removed: nothing imports it and nothing requires it.
- ecdsa removed: it came only with python-jose. Its `.trivyignore` entry (CVE-2024-23342) goes with it.

## WHY

These versions fix the HIGH findings of the backend image scan, and python-jose has an unfixed critical finding.

## FURTHER NOTES

- fastapi and starlette stay as they are, because the released tractusx-sdk 0.8.x pins fastapi below 0.121. The
  starlette findings need an SDK release first.
- `pip check` is clean, and the backend test suite passes (637 passed, 15 skipped).
- `DEPENDENCIES_ICHUB-BACKEND` is left to the dash workflow, which updates it on the PR branch.
