# Wave 1: opened upstream

The texts of my first upstream contributions from [CONTRIBUTION-PLAN.md](../CONTRIBUTION-PLAN.md). The last one was
opened on 26 Dec 2026; each file here matches the text upstream on that day.

- **Commits:** authored and signed off as `Matthias Buchhorn-Roth <matthias.buchhorn@sopra.com>`, with the Sopra Steria
  copyright in the headers (see [Sopra Steria as the contributor](../CONTRIBUTION-PLAN.md#sopra-steria-as-the-contributor)).
- **AI:** the pull requests disclose AI assistance and ask for an IP review
  ([TRG 7.03](https://eclipse-tractusx.github.io/docs/release/trg-7/trg-7-03)).
- **Waiting for:** the reviews and IP reviews of the pull requests, and answers on the issues.

| # | Kind | Upstream | Branch on the fork | Draft | Checked |
|---|---|---|---|---|---|
| 2 | PR [#560](https://github.com/eclipse-tractusx/bpn-did-resolution-service/pull/560) (open; all checks green since 18 Dec) | eclipse-tractusx/bpn-did-resolution-service | [`feat/vcdm2-presentations`](https://github.com/ma3u/bpn-did-resolution-service/tree/feat/vcdm2-presentations) | [pr-bdrs-vcdm2.md](pr-bdrs-vcdm2.md) | checkstyle, 25 tests of the authentication module |
| 1 | PR [#145](https://github.com/eclipse-tractusx/tractusx-testlab/pull/145) (open) | eclipse-tractusx/tractusx-testlab | [`contrib/cx0126-part-type-cases`](https://github.com/ma3u/tractusx-testlab/tree/contrib/cx0126-part-type-cases) | [pr-testlab-cx0126.md](pr-testlab-cx0126.md) | `testlab validate` and `compile` with upstream TestLab; unit tests unchanged against `main` |
| 3 | PR [#746](https://github.com/eclipse-tractusx/industry-core-hub/pull/746) (open) | eclipse-tractusx/industry-core-hub | [`contrib/dtr-empty-supplemental-semantic-ids`](https://github.com/ma3u/industry-core-hub/tree/contrib/dtr-empty-supplemental-semantic-ids) | [pr-ichub-supplemental-semantic-ids.md](pr-ichub-supplemental-semantic-ids.md) | new test fails without the fix; backend suite 638 passed |
| 4 | PR [#747](https://github.com/eclipse-tractusx/industry-core-hub/pull/747) (open) | eclipse-tractusx/industry-core-hub | [`contrib/connector-require-https`](https://github.com/ma3u/industry-core-hub/tree/contrib/connector-require-https) | [pr-ichub-require-https.md](pr-ichub-require-https.md) | 3 new tests; backend suite 640 passed |
| 5 | PR [#748](https://github.com/eclipse-tractusx/industry-core-hub/pull/748) (open) | eclipse-tractusx/industry-core-hub | [`contrib/backend-dependency-findings`](https://github.com/ma3u/industry-core-hub/tree/contrib/backend-dependency-findings) | [pr-ichub-dependencies.md](pr-ichub-dependencies.md) | `pip check`; backend suite 637 passed |
| 6 | issue [#1393](https://github.com/eclipse-edc/IdentityHub/issues/1393) (open) | eclipse-edc/IdentityHub | - | [issue-issuer-empty-claims.md](issue-issuer-empty-claims.md) | reproduced 25 Dec 2026 on EDC 1.0.0 |
| 7 | issue [#1394](https://github.com/eclipse-edc/IdentityHub/issues/1394) (open) | eclipse-edc/IdentityHub | - | [issue-issuer-holder-did-id.md](issue-issuer-holder-did-id.md) | reproduced 25 Dec 2026 on EDC 1.0.0 |
| 8 | issue [#576](https://github.com/eclipse-tractusx/bpn-did-resolution-service/issues/576) (open) | eclipse-tractusx/bpn-did-resolution-service | - | [issue-bdrs-bpn-format.md](issue-bdrs-bpn-format.md) | reproduced 25 Dec 2026 on upstream `main` |
| 30 | PR [#749](https://github.com/eclipse-tractusx/industry-core-hub/pull/749) (open) | eclipse-tractusx/industry-core-hub | [`contrib/partner-already-exists-409`](https://github.com/ma3u/industry-core-hub/tree/contrib/partner-already-exists-409) | [pr-ichub-partner-409.md](pr-ichub-partner-409.md) | 500 reproduced on `main` with Postgres; 2 new tests; backend suite 639 passed |
| 31 | PR [#750](https://github.com/eclipse-tractusx/industry-core-hub/pull/750) (open) | eclipse-tractusx/industry-core-hub | [`contrib/catalog-part-not-found-404`](https://github.com/ma3u/industry-core-hub/tree/contrib/catalog-part-not-found-404) | [pr-ichub-catalog-part-404.md](pr-ichub-catalog-part-404.md) | 500 reproduced on `main` with Postgres; 2 new tests; backend suite 639 passed |
| 32 | PR [#751](https://github.com/eclipse-tractusx/industry-core-hub/pull/751) (open) | eclipse-tractusx/industry-core-hub | [`contrib/frontend-healthcheck-ipv4`](https://github.com/ma3u/industry-core-hub/tree/contrib/frontend-healthcheck-ipv4) | [pr-ichub-frontend-healthcheck.md](pr-ichub-frontend-healthcheck.md) | both commands run in the base image with the `nginx.conf` of `main` |

Posted 26 Dec 2026: the [comment on tractusx-sdk#247](https://github.com/eclipse-tractusx/tractusx-sdk/issues/247#issuecomment-8094566415) about the scope of item 17, text in
[comment-sdk-247-neptune.md](comment-sdk-247-neptune.md).

## Next: drafts

Not posted or sent. The briefing and the decision record are for step 1 of
[From agreement to release](../CONTRIBUTION-PLAN.md#from-agreement-to-release):

- [briefing-connector-weekly.md](briefing-connector-weekly.md): what runs, what is missing, the data plane in numbers,
  the questions
- [decision-record-edc-1.0.md](decision-record-edc-1.0.md): the draft decision record for tractusx-edc
