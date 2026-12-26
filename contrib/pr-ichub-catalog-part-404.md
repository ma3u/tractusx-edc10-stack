# fix(backend): answer 404 for a catalog part that does not exist

## WHAT

`GET /part-management/catalog-part/{manufacturerId}/{manufacturerPartId}` answers 404 when the part does not exist, as
the `DELETE` on the same path does.

## WHY

On current `main` (`5e59a98b`) it answers 500: the service returns `None`, and the response model of the route does not
allow it.

| Request, on Postgres 16 | `main` | with this change |
|---|---|---|
| get a part that does not exist | 500 `Internal Server Error` | 404 `Catalog part 'missing' of manufacturer 'BPNL00000000024R' not found.` |

## FURTHER NOTES

- Two new unit tests: a missing part and an existing one.
- The backend test suite passes on current `main` with this change (639 passed, 15 skipped: the S3 tests need a storage
  server).

## AI disclosure

AI disclosure: this change was prepared with AI assistance. I reviewed it and tested it as described above.

Since the content is therefore not written 100% by Eclipse contributors,
[TRG 7.03](https://eclipse-tractusx.github.io/docs/release/trg-7/trg-7-03) asks for an IP review by the Eclipse IP Team
before the merge. Could a committer please request it? The PR has 1 commit, changes 1 file and adds 1 test file, and adds no dependencies.

Contributed by Sopra Steria under the Apache License 2.0; commits signed off as matthias.buchhorn@sopra.com (ECA on
file).
