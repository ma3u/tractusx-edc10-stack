# Wave 1: ready to open

Drafts for the first upstream contributions from [CONTRIBUTION-PLAN.md](../CONTRIBUTION-PLAN.md). Every branch is cut
from the current upstream `main` and signed off. Nothing new is opened upstream yet.

**18 Dec, Sopra Steria contribution:** all five branches are rewritten locally as
`Matthias Buchhorn-Roth <matthias.buchhorn@sopra.com>` (author, committer, sign-off) with the Sopra Steria
copyright in the headers ([tools/sopra-steria-header.py](../tools/sopra-steria-header.py)). The three new TestLab cases
now carry the Apache-2.0 header TestLab requires instead of the "all rights reserved" text copied from upstream, and the
`.tck` package is recompiled. The fork still has the old commits. The ECA on the Sopra Steria address is signed and
Sopra Steria Germany approved the contribution (18 Dec) (see [Sopra Steria as the contributor](../CONTRIBUTION-PLAN.md#sopra-steria-as-the-contributor)).
The rewritten heads are local branches `sopra-steria/<branch>` in `repos/<repo>`; to publish one:
`git push --force-with-lease ma3u sopra-steria/<branch>:<branch>` (for #560 this updates the open PR).
Note for the TestLab PR: upstream's `index.yaml` and `validate_dtr_filterability.yaml` in this folder still say
"all rights reserved"; ask the maintainers whether that is intended.

| # | Kind | Upstream | Branch on the fork | Draft | Checked |
|---|---|---|---|---|---|
| 2 | PR [#560](https://github.com/eclipse-tractusx/bpn-did-resolution-service/pull/560) (open; all checks green since 18 Dec) | eclipse-tractusx/bpn-did-resolution-service | [`feat/vcdm2-presentations`](https://github.com/ma3u/bpn-did-resolution-service/tree/feat/vcdm2-presentations) | [pr-bdrs-vcdm2.md](pr-bdrs-vcdm2.md) | checkstyle, 25 tests of the authentication module |
| 1 | PR | eclipse-tractusx/tractusx-testlab | [`contrib/cx0126-part-type-cases`](https://github.com/ma3u/tractusx-testlab/tree/contrib/cx0126-part-type-cases) | [pr-testlab-cx0126.md](pr-testlab-cx0126.md) | `testlab validate` and `compile` with upstream TestLab; unit tests unchanged against `main` |
| 3 | PR | eclipse-tractusx/industry-core-hub | [`fix/dtr-empty-supplemental-semantic-ids`](https://github.com/ma3u/industry-core-hub/tree/fix/dtr-empty-supplemental-semantic-ids) | [pr-ichub-supplemental-semantic-ids.md](pr-ichub-supplemental-semantic-ids.md) | new test fails without the fix; backend suite 637 passed |
| 4 | PR | eclipse-tractusx/industry-core-hub | [`feat/connector-require-https`](https://github.com/ma3u/industry-core-hub/tree/feat/connector-require-https) | [pr-ichub-require-https.md](pr-ichub-require-https.md) | 3 new tests, config tests |
| 5 | PR | eclipse-tractusx/industry-core-hub | [`chore/backend-dependency-findings`](https://github.com/ma3u/industry-core-hub/tree/chore/backend-dependency-findings) | [pr-ichub-dependencies.md](pr-ichub-dependencies.md) | `pip check`; backend suite 637 passed |
| 6 | issue [#1393](https://github.com/eclipse-edc/IdentityHub/issues/1393) (open) | eclipse-edc/IdentityHub | - | [issue-issuer-empty-claims.md](issue-issuer-empty-claims.md) | reproduced 25 Dec 2026 on EDC 1.0.0 |
| 7 | issue [#1394](https://github.com/eclipse-edc/IdentityHub/issues/1394) (open) | eclipse-edc/IdentityHub | - | [issue-issuer-holder-did-id.md](issue-issuer-holder-did-id.md) | reproduced 25 Dec 2026 on EDC 1.0.0 |
| 8 | issue [#576](https://github.com/eclipse-tractusx/bpn-did-resolution-service/issues/576) (open) | eclipse-tractusx/bpn-did-resolution-service | - | [issue-bdrs-bpn-format.md](issue-bdrs-bpn-format.md) | reproduced 25 Dec 2026 on upstream `main` |

Order: 2, 1, 6–8, 3–5.
