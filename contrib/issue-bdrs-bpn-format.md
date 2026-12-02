# Management API stores entries whose BPN is not a valid BPN

## Describe the bug

`POST /api/management/bpn-directory` stores any string as a BPN. `not-a-bpn`, `BPNL123` and the lower-case
`bpnl000000000009` all return 204 and appear in the directory. A typo stays unnoticed until a policy check cannot
resolve the partner's DID.

### To Reproduce

1. `POST /api/management/bpn-directory` with `{"bpn": "not-a-bpn", "did": "did:web:example.com:x"}` → 204
2. `GET /api/management/bpn-directory` → contains `"not-a-bpn": "did:web:example.com:x"`
3. The same for `BPNL123` and `bpnl000000000009`.

### Expected behavior

400 for a value that is not a BPN (`BPNL`, `BPNS` or `BPNA` followed by 12 upper-case letters or digits). The same
check would fit `PUT` and the `DELETE` path.

## Context Information

- Used version: `main` (0.8.0-SNAPSHOT, `bdrs-server-memory`; `ManagementApiController` has no format check), Docker Compose
- OS: macOS
- `java --version`: 21 (Temurin)

## Possible Implementation

A format check in `ManagementApiController` before the entry is stored.
