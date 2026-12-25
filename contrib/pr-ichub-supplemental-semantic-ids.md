# fix(backend): do not send empty supplementalSemanticIds when a twin is shared again

## WHAT

When the Industry Core Hub updates an existing shell descriptor, it now sends `specificAssetIds` without
`supplementalSemanticIds` where the registry returned `[]`. The check for the ids that are updated no longer calls
`len()` on a value that can be `None`. A unit test covers the update.

## WHY

The Digital Twin Registry returns `"supplementalSemanticIds": []` for a `specificAssetId` without any, but rejects `[]`
on write (`minItems: 1`). The Hub sends back every `specificAssetId` it read, so ids the update does not touch (for
example `van`, `partInstanceId`, or the id of another customer) made the PUT fail. Sharing a twin with a second partner
failed.

## FURTHER NOTES

The new test fails without the fix. The backend test suite passes on current `main` with this change (638 passed, 15
skipped: the S3 tests need a storage server).

## AI disclosure

AI disclosure: this change was prepared with AI assistance. I reviewed it and tested it as described above.

Since the content is therefore not written 100% by Eclipse contributors,
[TRG 7.03](https://eclipse-tractusx.github.io/docs/release/trg-7/trg-7-03) asks for an IP review by the Eclipse IP Team
before the merge. Could a committer please request it? The PR has 1 commit, changes 1 file and adds 1 test file, and adds no dependencies.

Contributed by Sopra Steria under the Apache License 2.0; commits signed off as matthias.buchhorn@sopra.com (ECA on
file).
