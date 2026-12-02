# fix(backend): do not send empty supplementalSemanticIds when a twin is shared again

## WHAT

When ICHub updates an existing shell descriptor, it sends `specificAssetIds` without `supplementalSemanticIds` where
the registry returned `[]`. The check for the ids that are updated no longer calls `len()` on a value that can be
`None`. A unit test covers the update.

## WHY

The Digital Twin Registry returns `"supplementalSemanticIds": []` for a `specificAssetId` without any, but rejects `[]`
on write (`minItems: 1`). ICHub sends back every `specificAssetId` it read, so ids the update does not touch (for
example `van`, `partInstanceId`, or the id of another customer) made the PUT fail. Sharing a twin with a second partner
failed.

## FURTHER NOTES

The new test fails without the fix. The backend test suite passes (637 passed, 15 skipped).
