# Team 07 on Tractus-X EDC 1.0: the Industry Core Hub E2E test

The 7th Eclipse Tractus-X Community Days (ARENA2036, Stuttgart, 3–4 December 2026) ran the session *One green check
for every product* (AI and Test Management). Every team got a handout with its product, its spec and the workshop's
systems; team 07 got the **Industry Core Hub**
([handout, page 7](https://github.com/eclipse-tractusx/tutorial-resources/blob/main/e2e-testing/admin/handouts/community-days-2026/session-1-teams-01-09.pdf)).
The workshop runs on Tractus-X EDC 0.12 in the ARENA2036 cloud. This page does team 07's exercise on
**Tractus-X EDC 1.0**, against the real hub on this stack, and lists every result with its live link.

**Results in one table** (4 December 2026):

| What | Result | Live link |
|---|---|---|
| The mission: the E2E test in the product's repository, pull request with one green check | ✅ green | [ma3u/industry-core-hub#1](https://github.com/ma3u/industry-core-hub/pull/1), check [E2E test / Validate and compile](https://github.com/ma3u/industry-core-hub/actions/runs/47309458574) |
| The test against the real hub on EDC 1.0 (6 tests) | ✅ 6/6 after the fixes; before them 3 passed, 3 failed: **three bugs in the hub** | [`tck/e2e`](https://github.com/ma3u/industry-core-hub/tree/test/e2e-test/tck/e2e) |
| The three hub bugs fixed, with 16 unit tests (backend suite 653 passed) | ✅ in the stack's hub | [ma3u/industry-core-hub#2](https://github.com/ma3u/industry-core-hub/pull/2) |
| Red on purpose | ✅ fails as the spec predicts | [`register_and_share.yaml`](https://github.com/ma3u/industry-core-hub/blob/test/e2e-test/tck/e2e/tests/register_and_share.yaml) |
| The same test against the tutorial's mock (box M) | 1 passed, 2 failed: **the mock departs from the hub's OpenAPI** | [the mock](https://github.com/eclipse-tractusx/tutorial-resources/tree/main/e2e-testing/mocks/industry-core-hub) |
| The ICHub journey: share as Bob, find and read as Alice over EDC 1.0 | ✅ 10/10 checks | [`ichub-journey.sh`](../ichub-journey.sh) |
| Step 1 of the exercise, Hello World, in GitHub Actions | ✅ green, and red on purpose | [run #4](https://github.com/ma3u/tractusx-edc10-stack/actions/runs/47305767211) of [`stack-tests.yml`](../.github/workflows/stack-tests.yml) |

## 1 · The handout, box by box, on EDC 1.0

The handout holds workshop credentials (sign-in for the Test Suite IDE, a Bruno environment with keys from the
desk). They are not used here and not repeated: this page needs none of them.

| Box of the handout | Workshop (ARENA2036 cloud, EDC 0.12) | On EDC 1.0 (this stack) |
|---|---|---|
| **A** · product, repository, spec | Industry Core Hub, [eclipse-tractusx/industry-core-hub](https://github.com/eclipse-tractusx/industry-core-hub), [spec](https://eclipse-tractusx.github.io/tutorial-resources/e2e-testing/specs/industry-core-hub/) (draft, spec 1.0) | the same spec; the repository is the fork [ma3u/industry-core-hub](https://github.com/ma3u/industry-core-hub) (upstream pull requests wait for the Eclipse Contributor Agreement) |
| **B** · the IDE | Test Suite IDE, the team's account | the TCK as YAML files, validated with TestLab 1.0.0a25 (the tutorial's version); the IDE produces the same files |
| **M** · the product's mock | WireMock at the workshop's engine, shared by the teams | the **real hub**: ICHub backend on `localhost:19800` (`ichub-backend:8000` on the stack's network); the tutorial's WireMock started locally for the comparison in section 5 |
| **C** · your side, the system under test | connector `edc-ai-test-dev-2`, the DTR sandbox | **Bob**, `BPNL000000000001`: provider connector (EDC 1.0.0-RC8, Management API v4), IdentityHub, DTR, submodel server, the hub |
| **D** · partner side, where the test runs from | connector `edc-ai-test-dev-1`, held by the Test Suite | **Alice**, `BPNL000000000002`: consumer connector; TestLab runs in a container on the stack's network (SDK dialect neptune) |
| Needs from the toolbox | connector, wallet, BDRS, DTR, submodel server | all on the stack, plus **Charlie** (`BPNL000000000003`), a partner who is not named in the share |

Names such as `ichub-backend:8000` or `backend:8080` exist only on the stack's Docker network. From the Mac, use the
published ports (`localhost:19800` for the hub) or OrbStack's container names, `<service>.tractus-x-edc-1-0.orb.local`:
the echo backend behind Bob's test assets is <http://backend.tractus-x-edc-1-0.orb.local:8080/>.

## 2 · Step 1: Hello World

The tutorial's first test, by hand and in CI. On a Mac with Python 3.12 and `tractusx-testlab==1.0.0a25`: 3 passed,
then red on purpose (*Brake disc* changed to *Brake drum*). In GitHub Actions, job `exercise-hello` of this stack's
workflow runs it twice, against the workshop's hello service and against a copy started on the runner, each green and
then red on purpose. The commands are in [e2e-exercise-and-ci.md](e2e-exercise-and-ci.md#step-1-hello-world-on-your-laptop).

[![exercise-hello in GitHub Actions: 3 tests passed](screenshots/ci-exercise-hello-workshop.jpg)](https://github.com/ma3u/tractusx-edc10-stack/actions/runs/47305767211/job/144948238385)

Job [`exercise-hello (workshop)`](https://github.com/ma3u/tractusx-edc10-stack/actions/runs/47305767211/job/144948238385),
job [`exercise-hello (runner)`](https://github.com/ma3u/tractusx-edc10-stack/actions/runs/47305767211/job/144948238714).

## 3 · The journey the test tells, on EDC 1.0

What the handout says the test proves: *a part registered in the hub and shared with a partner becomes a twin the
partner finds and reads through the owner's connector.* Before writing the test, the journey by hand, with the stack's
script:

```bash
./stack.sh up && ./ichub.sh up
./ichub-journey.sh
```

![ichub-journey.sh: 10 checks passed](screenshots/team07-ichub-journey.png)

Bob registers himself and Alice as partners, creates a catalog part and shares it with Alice: one call, and the hub
creates the twin with three aspects, the connector offers and the registry entry. Alice's side finds Bob's registry by
his BPN, finds the twin by the part number, sees the customer part id shared with her and reads all three submodels
over EDC 1.0.

## 4 · Steps 2 and 3: the E2E test in the product's repository

The pull request: [ma3u/industry-core-hub#1](https://github.com/ma3u/industry-core-hub/pull/1), branch
[`test/e2e-test`](https://github.com/ma3u/industry-core-hub/tree/test/e2e-test) from upstream `main`, two commits,
signed off.

| File | What it is |
|---|---|
| [`tck/e2e/index.yaml`](https://github.com/ma3u/industry-core-hub/blob/test/e2e-test/tck/e2e/index.yaml) | the manifest: id `industry-core-hub-e2e`, CX-0127 v2.2.0, dataspace saturn, connector on both sides, DTR on the SUT; variables `hub_url`, `owner_bpnl`, `engine_bpnl` and the registry's usage policy |
| [`tck/e2e/tests/`](https://github.com/ma3u/industry-core-hub/tree/test/e2e-test/tck/e2e/tests) | six tests, one file each (below) |
| [`tck/e2e/schemas/`](https://github.com/ma3u/industry-core-hub/tree/test/e2e-test/tck/e2e/schemas) | the AAS shell descriptor (from the tutorial) and seven schemas from the hub's OpenAPI: every answer the tests check is held to the required fields of its OpenAPI model |
| [`.github/workflows/e2e-test.yml`](https://github.com/ma3u/industry-core-hub/blob/test/e2e-test/.github/workflows/e2e-test.yml) | the tutorial's reusable workflow, `run-in-toolbox: false` as the spec says |
| [`.tractusx`](https://github.com/ma3u/industry-core-hub/blob/test/e2e-test/.tractusx) | the `e2eTests` entry |

The tests, as the spec lists them:

| # | Test | Side of the hub | Steps |
|---|---|---|---|
| 1 | [`register_and_share.yaml`](https://github.com/ma3u/industry-core-hub/blob/test/e2e-test/tck/e2e/tests/register_and_share.yaml): a shared catalog part is found and read by the partner | provider | mint an id, register the part, share it with `engine_bpnl`, negotiate the registry as the partner, look the part id up: exactly one twin, `urn:uuid:<twin.dtrAasId>` of the share |
| 2 | [`unknown_part_is_not_found.yaml`](https://github.com/ma3u/industry-core-hub/blob/test/e2e-test/tck/e2e/tests/unknown_part_is_not_found.yaml) | provider | a fresh id: the lookup is empty |
| 3 | [`catalog_part_round_trip.yaml`](https://github.com/ma3u/industry-core-hub/blob/test/e2e-test/tck/e2e/tests/catalog_part_round_trip.yaml) | API | create, read, rename, read, delete, read (404 with ErrorDetail), list (gone) |
| 4 | [`partner_and_mapping.yaml`](https://github.com/ma3u/industry-core-hub/blob/test/e2e-test/tck/e2e/tests/partner_and_mapping.yaml) | API | register the partner (200, or 409 when known), read it, create a part, map it to the partner's own part id, read the mapping |
| 5 | [`serialized_part_share_and_unshare.yaml`](https://github.com/ma3u/industry-core-hub/blob/test/e2e-test/tck/e2e/tests/serialized_part_share_and_unshare.yaml) | provider | part, mapping, serialized part, twin, share; the partner finds it by `partInstanceId`; unshare; the partner finds nothing; the twin still exists for the owner |
| 7 | [`hub_misses_unshared_twin.yaml`](https://github.com/ma3u/industry-core-hub/blob/test/e2e-test/tck/e2e/tests/hub_misses_unshared_twin.yaml) | consumer | the hub searches the partner's registries for a random id: no shell |

Not yet written: test 6 of the spec, *the hub finds and reads a twin TestLab offers as a partner*. It needs a registry
offered on the partner's side. On this stack the hub consumes through Alice's connector, which is also TestLab's side,
and Alice offers no registry; the developer toolbox has none either.

### The green check

The workflow validates and compiles the test on every pull request with TestLab 1.0.0a25; it does not run it, because
the developer toolbox has no submodel server and does not deploy the hub (the spec says `run-in-toolbox: false`).

[![E2E test of the Industry Core Hub: validate and compile, green](screenshots/ci-ichub-e2e-validate.jpg)](https://github.com/ma3u/industry-core-hub/actions/runs/47308638234/job/144957990138)

The pull request with all of the repository's own checks (backend unit tests, Helm deployment tests, image builds,
CodeQL, KICS, licence headers, secret scan) and the E2E test: 15 passed, the toolbox run skipped as intended:

[![The pull request: all checks have passed, 1 skipped, 15 successful](screenshots/team07-pr-checks.png)](https://github.com/ma3u/industry-core-hub/pull/1)

Runs: [#1](https://github.com/ma3u/industry-core-hub/actions/runs/47308638234) (first commit),
[#2](https://github.com/ma3u/industry-core-hub/actions/runs/47309458574) (test 7 accepts both names of the empty
list). All runs: <https://github.com/ma3u/industry-core-hub/actions/workflows/e2e-test.yml>.

### The test against the real hub on EDC 1.0

The workflow cannot run it; the stack can. TestLab's runner image of this stack (SDK dialect neptune, Management API
v4) on the stack's network, with the stack's run configuration:

```bash
git -C ../repos/industry-core-hub fetch ma3u test/e2e-test
mkdir -p /tmp/ichub-e2e && git -C ../repos/industry-core-hub archive FETCH_HEAD tck/e2e | tar -x -C /tmp/ichub-e2e
cp config/testlab-run-config.yaml /tmp/ichub-e2e/run-config.yaml
docker --context orbstack run --rm --network tractus-x-edc-1-0_default \
  -v /tmp/ichub-e2e:/w tx-testlab-neptune:local sh -c "cd /w/tck/e2e && testlab validate index.yaml \
  && testlab compile index.yaml -o /tmp/e2e.tck && testlab run /tmp/e2e.tck --config /w/run-config.yaml --yes \
  --var hub_url=http://ichub-backend:8000/v1 --var owner_bpnl=BPNL000000000001 --var engine_bpnl=BPNL000000000002"
```

![TestLab against the real ICHub on EDC 1.0, before the fixes: 3 passed, 3 failed](screenshots/team07-tck-real-ichub.png)

Test 1, the journey of the spec, step by step: the hub answers, the share names a twin, Alice's connector negotiates
access to Bob's registry over EDC 1.0 and the lookup finds exactly that twin (10 checks):

![Test 1 step by step: 5 steps passed, 10 checks](screenshots/team07-test1-steps.png)

### The three red tests are the hub's

| Test | The hub answers | The spec expects | Why |
|---|---|---|---|
| 3 · catalog part round trip | **500** for a deleted part | 404 with ErrorDetail | the service returns `None`; FastAPI's response check against `CatalogPartDetailsReadWithStatus` fails (`ichub-backend/controllers/fastapi/routers/provider/v1/part_management.py`, line 51) |
| 4 · partner and mapping | **500** for a partner registered twice | 409 | the unique violation `ix_business_partner_bpnl` from Postgres is not turned into a conflict |
| 5 · serialized part, share and unshare | **500** for every unshare | 2xx, and the partner no longer finds the twin | the router calls `TwinManagementService.part_twin_unshare`, which the backend refactoring [e9aba8ac](https://github.com/eclipse-tractusx/industry-core-hub/commit/e9aba8acab845da0e737743f3888a4b5b3940fd4) (September 2025) removed; upstream `main` has the same bug |

Two checks that the reds are not the test's:

- **The rest of each red test passes.** A copy of the tests that lets the three 500s through runs every later step:
  tests 3 and 4 pass completely (rename, mapping, *no longer listed*). Test 5 fails one step later: after the unshare,
  **the partner still finds the serialized twin**. A shared serialized part cannot be taken back today.
- **Red on purpose**, as the spec asks: share the part with Charlie instead of the partner. The partner's lookup comes
  back empty, so test 1 fails for exactly that reason:

![Red on purpose: shared with Charlie, the partner finds nothing](screenshots/team07-red-on-purpose.png)

### Fixed: 6/6 against the hub

The three bugs are fixed in [ma3u/industry-core-hub#2](https://github.com/ma3u/industry-core-hub/pull/2) (branch
`fix/e2e-test-findings`, one commit per bug), and the same commits are on `feat/edc-1.0-local-stack`, which
`./ichub.sh up` builds. The tests did not change: they expected 404, 409 and a working unshare from the start.

| Call | Before | After |
|---|---|---|
| `GET` a deleted catalog part | 500 | 404 with ErrorDetail |
| register a partner twice | 500 | 409 |
| unshare a serialized twin | 500, and the partner kept finding it | 201; the BPN is removed from the twin's specific asset IDs in the registry, the share is cancelled, the partner's lookup is empty; sharing again reactivates it |

```
✓ A shared catalog part is found and read by the partner                      PASS
✓ A part never registered is not found                                        PASS
✓ A catalog part is created, read, changed and deleted through the hub's API  PASS
✓ A business partner is registered and gets its own number for a catalog part PASS
✓ A shared serialized part is found by the partner, and is gone once unshared PASS
✓ The hub finds nothing when the partner offers no matching twin              PASS
RESULT: PASS  |  6 passed  0 failed  0 skipped
```

The ICHub journey stays 10/10 on the rebuilt hub, and the backend's own suite passes (653 passed, 15 skipped, with
16 new unit tests for the three fixes). Still open in the hub: four other `GET` routes answer `200 null` instead of
404 for an unknown id (`business-partner/{bpnl}`, `catalog-part-twin/{id}`, `catalog-part-twin/{m}/{p}`,
`serialized-part-twin/{id}`).

## 5 · The same test against the tutorial's mock (box M)

In the workshop the test talks to a WireMock of the hub (box M). The mock's stubs are in the tutorial
([`mocks/industry-core-hub/wiremock`](https://github.com/eclipse-tractusx/tutorial-resources/tree/main/e2e-testing/mocks/industry-core-hub/wiremock)).
The workshop's instance is shared by all teams and keeps scenario state, so it was only read, never changed; the
comparison ran against the same stubs started locally, as the tutorial's
[mocks README](https://github.com/eclipse-tractusx/tutorial-resources/blob/main/e2e-testing/mocks/README.md) shows,
on the stack's network:

```bash
docker --context orbstack run -d --rm --name ichub-mock --network tractus-x-edc-1-0_default -p 127.0.0.1:8089:8080 \
  -v "$PWD/industry-core-hub/wiremock:/home/wiremock:ro" wiremock/wiremock:3.13.2 --global-response-templating
curl -X POST localhost:8089/__admin/scenarios/reset    # before each test: the stubs follow scenario states
```

The tests that talk to the hub alone (3, 4, 7), with `--var hub_url=http://ichub-mock:8080/mock/industry-core-hub/v1`:

![TestLab against the tutorial's mock: 1 passed, 2 failed](screenshots/team07-tck-mock.png)

| Answer | The mock | The real hub and its OpenAPI |
|---|---|---|
| `status` of a catalog part | `"draft"`, a string | an integer, enum 0–3 (`SharingStatus`: draft, pending, registered, shared) |
| `POST /part-management/catalog-part/create-partner-mapping` | `businessPartner` and `customerPartId` only | also `manufacturerId`, `manufacturerPartId`, `name`, all required by `PartnerCatalogPartRead` |
| `POST /discover/shells`, nothing found | `shellDescriptors: []` | `shellDescriptors: []` when it reached a registry, `shell_descriptors: []` when it found none |

The first two are the mock's; a test built on the mock alone would expect what the hub never answers. The third was
the test's: it now accepts both names, as long as no shell comes back, and is green against the mock and the hub.

## 6 · The stack's own CI

The stack's workflow [`stack-tests.yml`](../.github/workflows/stack-tests.yml) builds the EDC 1.0 stack from the forks
on a GitHub runner and runs its suites on every push: the stack's end-to-end checks, TestLab (EDC E2E TCK,
connector-dtr-smoke, CX-0126 Part Type TCK and the Industry Core suites), the three Bruno collections, the ICHub
journey and its MCP add-on, and the exercise's Hello World. All runs:
<https://github.com/ma3u/tractusx-edc10-stack/actions/workflows/stack-tests.yml>.

## 7 · What is open

| Open | Why |
|---|---|
| Test 6 of the spec (the hub as consumer of a twin TestLab offers) | needs a registry offered on the partner's side |
| The test runs in the pull request, not only validate and compile | the developer toolbox installs EDC 0.12 (Umbrella 26.03.00), has no submodel server and does not deploy the hub |
| The test and the three hub fixes as pull requests upstream | upstream contributions wait for the Eclipse Contributor Agreement |
| `200 null` instead of 404 on four other `GET` routes of the hub | not yet covered by a test |
| The Test Suite IDE (box B) | needs the team's sign-in; the files it would produce are the ones above |
