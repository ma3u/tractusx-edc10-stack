# Wave 1: ready to open

Drafts for the first upstream contributions from [CONTRIBUTION-PLAN.md](../CONTRIBUTION-PLAN.md). Every branch is cut
from the current upstream `main`, signed off, and pushed to the `ma3u` fork. Nothing is opened upstream yet.

| # | Kind | Upstream | Branch on the fork | Draft | Checked |
|---|---|---|---|---|---|
| 2 | PR [#560](https://github.com/eclipse-tractusx/bpn-did-resolution-service/pull/560) (open; ECA check failing) | eclipse-tractusx/bpn-did-resolution-service | [`feat/vcdm2-presentations`](https://github.com/ma3u/bpn-did-resolution-service/tree/feat/vcdm2-presentations) | [pr-bdrs-vcdm2.md](pr-bdrs-vcdm2.md) | checkstyle, 25 tests of the authentication module |
| 1 | PR | eclipse-tractusx/tractusx-testlab | [`contrib/cx0126-part-type-cases`](https://github.com/ma3u/tractusx-testlab/tree/contrib/cx0126-part-type-cases) | [pr-testlab-cx0126.md](pr-testlab-cx0126.md) | `testlab validate` and `compile` with upstream TestLab; unit tests unchanged against `main` |
| 3 | PR | eclipse-tractusx/industry-core-hub | [`fix/dtr-empty-supplemental-semantic-ids`](https://github.com/ma3u/industry-core-hub/tree/fix/dtr-empty-supplemental-semantic-ids) | [pr-ichub-supplemental-semantic-ids.md](pr-ichub-supplemental-semantic-ids.md) | new test fails without the fix; backend suite 637 passed |
| 4 | PR | eclipse-tractusx/industry-core-hub | [`feat/connector-require-https`](https://github.com/ma3u/industry-core-hub/tree/feat/connector-require-https) | [pr-ichub-require-https.md](pr-ichub-require-https.md) | 3 new tests, config tests |
| 5 | PR | eclipse-tractusx/industry-core-hub | [`chore/backend-dependency-findings`](https://github.com/ma3u/industry-core-hub/tree/chore/backend-dependency-findings) | [pr-ichub-dependencies.md](pr-ichub-dependencies.md) | `pip check`; backend suite 637 passed |
| 6 | issue | eclipse-edc/IdentityHub | - | [issue-issuer-empty-claims.md](issue-issuer-empty-claims.md) | reproduced 2 Dec 2026 |
| 7 | issue | eclipse-edc/IdentityHub | - | [issue-issuer-holder-did-id.md](issue-issuer-holder-did-id.md) | reproduced 2 Dec 2026 |
| 8 | issue | eclipse-tractusx/bpn-did-resolution-service | - | [issue-bdrs-bpn-format.md](issue-bdrs-bpn-format.md) | reproduced 2 Dec 2026 |

Order: 2, 1, 6–8, 3–5.
