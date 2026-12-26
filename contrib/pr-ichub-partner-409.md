# fix(backend): answer 409 for a business partner that already exists

## WHAT

`POST /partner-management/business-partner` answers 409 when the BPNL is already registered. The service checks for the
BPNL first. If two registrations run at the same time, the unique violation on commit becomes a 409 too, and the
transaction is rolled back.

## WHY

On current `main` (`5e59a98b`) the second registration of a BPNL answers 500: the unique index
`ix_business_partner_bpnl` raises an error that nobody handles.

| Request, on Postgres 16 | `main` | with this change |
|---|---|---|
| register `BPNL00000000024R` | 200 | 200 |
| register it again | 500 `Internal Server Error` | 409 `Business partner with BPNL 'BPNL00000000024R' already exists.` |

## FURTHER NOTES

- Two new unit tests: the BPNL exists already, and the registration loses the race against another one.
- The backend test suite passes on current `main` with this change (639 passed, 15 skipped: the S3 tests need a storage
  server).
- The same kind of problem as #743 (twins with a duplicate `dtrAasId`), in another endpoint. This PR does not change
  the twins.

## AI disclosure

AI disclosure: this change was prepared with AI assistance. I reviewed it and tested it as described above.

Since the content is therefore not written 100% by Eclipse contributors,
[TRG 7.03](https://eclipse-tractusx.github.io/docs/release/trg-7/trg-7-03) asks for an IP review by the Eclipse IP Team
before the merge. Could a committer please request it? The PR has 1 commit, changes 2 files, and adds no dependencies.

Contributed by Sopra Steria under the Apache License 2.0; commits signed off as matthias.buchhorn@sopra.com (ECA on
file).
