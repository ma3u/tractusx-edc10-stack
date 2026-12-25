# feat(backend): allow http connector endpoints for local test stacks

## WHAT

New setting `provider.connector.require_https` (default `true`). With `true`, nothing changes: the submodel `href` and
the DSP endpoint written into the registry must be https. With `false`, http is accepted too. The key is documented in
`config/configuration.yml`, and three unit tests cover both settings.

## WHY

Local test stacks (Docker Compose, kind) usually speak plain http between the connector and the registry. The Industry
Core Hub refused to register a twin there ("Generated href URL is malformed").

## FURTHER NOTES

- Only an explicit `false` switches the check off. The setting is meant for local test stacks.
- The Helm chart is unchanged, so deployments with it keep the default. Should the chart offer the key as well?
- The backend test suite passes on current `main` with this change (640 passed, 15 skipped: the S3 tests need a storage
  server).

## AI disclosure

AI disclosure: this change was prepared with AI assistance. I reviewed it and tested it as described above.

Since the content is therefore not written 100% by Eclipse contributors,
[TRG 7.03](https://eclipse-tractusx.github.io/docs/release/trg-7/trg-7-03) asks for an IP review by the Eclipse IP Team
before the merge. Could a committer please request it? The PR has 1 commit, changes 3 files and adds 1 test file, and adds no dependencies.

Contributed by Sopra Steria under the Apache License 2.0; commits signed off as matthias.buchhorn@sopra.com (ECA on
file).
