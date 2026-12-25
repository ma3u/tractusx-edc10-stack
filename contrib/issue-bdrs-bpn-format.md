# Management API stores entries whose BPN is not a valid BPN

## Describe the bug

`POST` and `PUT /api/management/bpn-directory` store any string as a BPN. A typo is accepted with 204 and stays
unnoticed until a partner's DID can't be resolved from the real BPN.

### To Reproduce

1. Start `bdrs-server-memory` and send `POST /api/management/bpn-directory` with
   `{"bpn": "not-a-bpn", "did": "did:web:example.com:2"}` → 204
2. `GET /api/management/bpn-directory` → contains `"not-a-bpn": "did:web:example.com:2"`

The same happens with these values:

| `bpn` | Request | Response |
|---|---|---|
| `BPNL123` (too short) | `POST` | 204, stored |
| `bpnl000000000009` (lower case) | `POST` | 204, stored |
| `" BPNL000000000002"` (leading space) | `POST` | 204, stored |
| `""` (empty) | `POST` | 204, stored |
| `put-not-a-bpn` | `PUT` | 204, stored |

Only a missing `bpn` is refused (400).

### Expected behavior

`POST` and `PUT` return 400 for a value that is not a BPN. BPDM uses the pattern `^BPN[LSA][0-9A-Z]{12}$`
(`BPN_PATTERN` in `PoolConstraintsV7`).

## Context Information

- Used version: `main` (3a18ab4, 0.8.0-SNAPSHOT), `bdrs-server-memory`. `ManagementApiController` passes the value to the
  store unchecked, in 0.7.0 as well. The SQL store has no format check either (`bpn VARCHAR NOT NULL`); I read that in
  the code and didn't run it.
- OS: macOS 27.3
- `java --version`: 21.0.5 (Temurin)

## Possible Implementation

- A format check in `ManagementApiController` (or `BpnMapping`) for `POST` and `PUT`.
- `DELETE` should keep accepting any value, so that malformed entries that already exist can be removed.
- Some tests use short values such as `BPN12345` through the management API and would need valid BPNs.

I prepared this issue with AI assistance and verified it locally.
