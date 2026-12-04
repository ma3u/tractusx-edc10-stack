# One green check: the Community Days E2E exercise and this stack's CI

The session *AI and Test Management* of the 7th Eclipse Tractus-X Community Days (ARENA2036, Stuttgart, 4 Dec 2026)
asks every product to keep **its own end-to-end test**: in its repository, in one format (a TCK that TestLab runs),
started by GitHub Actions on every pull request, ending in **one green check**. Tutorial:
<https://eclipse-tractusx.github.io/tutorial-resources/e2e-testing>.

This stack already does that for Tractus-X EDC 1.0 and the Industry Core: GitHub Actions builds the stack from the
forks, starts it and runs TestLab, Bruno and the ICHub journey. It also runs the exercise's own Hello World test.

- Workflow: [`.github/workflows/stack-tests.yml`](../.github/workflows/stack-tests.yml)
- Runs: <https://github.com/ma3u/tractusx-edc10-stack/actions/workflows/stack-tests.yml>

## The exercise in three steps, and where this stack stands

| Exercise | What the tutorial does | Here |
|---|---|---|
| 1 · Hello World (0–20 min) | one TCK by hand, against the hello service; green, then red on purpose | the tutorial's Hello World TCK runs in CI against the workshop's hello service and a copy on the runner, green and red on purpose (job `exercise-hello`) |
| 2 · Your product against its mock (20–60 min) | an AI assistant writes the product's TCK in the Test Suite IDE; the product is a WireMock (box M), connectors, wallet and registry are real | not needed: the product runs for real on the stack (the Industry Core Hub is product `industry-core-hub` of the catalog) |
| 3 · The real product (60–80 min) | the test goes into the product's repository; a workflow runs it in the developer toolbox (Umbrella on kind) on every pull request | the Industry Core Hub's E2E test in its repository, with the tutorial's workflow ([ma3u/industry-core-hub#1](https://github.com/ma3u/industry-core-hub/pull/1), green); run against the real hub on this stack. Job `stack` of this workflow: the EDC 1.0 stack instead of the toolbox, because the toolbox installs Umbrella 26.03.00 (EDC 0.12.0) and cannot run EDC 1.0 |

The exercise's boxes on this stack:

| Box of the handout | Exercise (ARENA2036 cloud) | This stack |
|---|---|---|
| B · Test Suite IDE | <https://test-suite-txcd.test.tractus-x.com>, the team's account | the TCK files in [`industry-core/`](../industry-core) and TestLab's examples, edited as YAML |
| C · your connector, wallet, registry | `AI-Test-Dev-2` | Bob: provider connector (EDC 1.0.0-RC8), IdentityHub, DTR |
| D · partner, the Test Suite engine | `AI-Test-Dev-1` | Alice: consumer connector; TestLab runs in a container on the stack's network |
| M · your product | a WireMock of the product | the product itself: ICHub backend on `localhost:19800` |

## Step 1: Hello World, on your laptop

The hello service answers everyone: `GET /hello`, `/parts`, `/parts/{partId}` (404 for an unknown part), `/health`.
At the Community Days it is at `https://test-suite-engine-txcd.test.tractus-x.com/hello-service`; without the
workshop, start it with Docker as its
[README](https://github.com/eclipse-tractusx/tutorial-resources/tree/main/e2e-testing/hello-service) shows.

```bash
curl https://test-suite-engine-txcd.test.tractus-x.com/hello-service/hello      # {"message": "Hello, Tractus-X!"}
curl https://test-suite-engine-txcd.test.tractus-x.com/hello-service/parts      # P-1001 Brake disc, P-1002 Brake pad set

python3.12 -m venv .venv-testlab && source .venv-testlab/bin/activate          # Python 3.12 or newer
pip install "tractusx-testlab==1.0.0a25"                                         # the tutorial's version
git clone --depth 1 https://github.com/eclipse-tractusx/tutorial-resources
cd tutorial-resources/e2e-testing/examples/hello/tck/hello                       # the finished Hello World TCK
printf 'variables:\n  service_url: https://test-suite-engine-txcd.test.tractus-x.com/hello-service\n' > /tmp/hello.yaml
testlab validate index.yaml
testlab compile index.yaml -o /tmp/hello.tck
testlab run /tmp/hello.tck --config /tmp/hello.yaml --yes
```

Result on a Mac (Python 3.12 venv, 4 Dec 2026, also kept in `practice/hello-world/` of the local workspace): **3 passed** (*The service says hello*, *An unknown part is not found*, *A part has the shape
the specification promises*). The address is not in the tests: `service_url` comes from the run config, so the same
tests run against the workshop or `http://localhost:8080`.

Red on purpose: change the expected name in `tests/reads_a_part.yaml` from `Brake disc` to `Brake drum` and run again:
`RESULT: FAIL | 2 passed 1 failed`, exit code 1. A test that has never failed has proven nothing.

## Step 1 in the browser: the Test Suite IDE

1. Open <https://test-suite-txcd.test.tractus-x.com> and sign in with the team's account (box B of the handout).
2. Click the **Test Suite IDE** icon on the left, then **Open File** and choose
   [`hello-start.zip`](https://eclipse-tractusx.github.io/tutorial-resources/e2e-testing/downloads/hello-start.zip).
3. **☰ → Environment → Variables → `service_url`**: the hello service's address.
4. **New ▾ → New Test**, open the **YAML Editor**, paste the test, **Save**: the blocks appear.
5. **Compile**, then **Run**: pick the app under test, **Next** to the end, **Run**.

The IDE produces the same plain YAML as the command line; what it builds runs in CI unchanged.

## Steps 2 and 3 for the Industry Core on EDC 1.0

The tutorial's scenario for the Industry Core Hub is *"A part published through the hub is found by a partner in the
Digital Twin Registry, and its submodel is pulled through the connector."* On this stack that runs against the real
product, no mock:

```bash
./stack.sh up && ./ichub.sh up
./ichub-journey.sh   # Bob shares a part through ICHub; Alice finds the twin in Bob's DTR and reads 3 submodels over EDC 1.0 (10 checks)
./cx0126.sh          # the same journey as TestLab TCKs: CX-0126 Part Type TCK, TC-17 as Charlie, BOM as planned, CX-0127
```

Both have a negative side, the exercise's *refusal that matters*: Charlie, admitted by the registry but not named
in the twin, does not see the part id (CX-0126 TC-17), and the Bruno collections check refusals: no token or a
forged token at the registry, an unknown twin, the id for another customer stays hidden, a usage purpose Bob did not
offer, an asset Bob never published, no token at the data plane.

## Step 3 for the Industry Core Hub: the test in the product's repository

The whole exercise of team 07 (Industry Core Hub) on EDC 1.0, box by box of the handout, with every result:
[team-07-industry-core-hub-on-edc10.md](team-07-industry-core-hub-on-edc10.md).

Step 3 of the exercise puts the test where the product lives. For the Industry Core Hub that is
[ma3u/industry-core-hub#1](https://github.com/ma3u/industry-core-hub/pull/1) (branch `test/e2e-test`, from upstream
`main`; in the fork, nothing upstream yet). It follows the tutorial's
[Industry Core Hub spec](https://eclipse-tractusx.github.io/tutorial-resources/e2e-testing/specs/industry-core-hub/):

- `tck/e2e/`: manifest `industry-core-hub-e2e` (CX-0127 v2.2.0), six tests, the AAS shell descriptor schema and seven
  schemas from the hub's OpenAPI (the required fields of every answer the tests check);
- `.github/workflows/e2e-test.yml`: the tutorial's reusable workflow with `run-in-toolbox: false`, as the spec says (the
  developer toolbox has no submodel server and does not deploy the hub): validate and compile on every pull request;
- `.tractusx`: the `e2eTests` entry.

The green check of the pull request, job
[`E2E test / Validate and compile`](https://github.com/ma3u/industry-core-hub/actions/runs/47308638234/job/144957990138)
of [run #1](https://github.com/ma3u/industry-core-hub/actions/runs/47308638234) (TestLab 1.0.0a25, as in the tutorial;
click the picture for the log):

[![E2E test of the Industry Core Hub: validate and compile, green](screenshots/ci-ichub-e2e-validate.jpg)](https://github.com/ma3u/industry-core-hub/actions/runs/47308638234/job/144957990138)

The workflow does not run the tests; this stack does. With the stack and ICHub up, the same files run with the stack's
TestLab image (SDK dialect neptune, Management API v4) on the stack's network:

```bash
git -C ../repos/industry-core-hub fetch ma3u test/e2e-test
mkdir -p /tmp/ichub-e2e && git -C ../repos/industry-core-hub archive FETCH_HEAD tck/e2e | tar -x -C /tmp/ichub-e2e
cp config/testlab-run-config.yaml /tmp/ichub-e2e/run-config.yaml
docker --context orbstack run --rm --network tractus-x-edc-1-0_default \
  -v /tmp/ichub-e2e:/w tx-testlab-neptune:local sh -c "cd /w/tck/e2e && testlab validate index.yaml \
  && testlab compile index.yaml -o /tmp/e2e.tck && testlab run /tmp/e2e.tck --config /w/run-config.yaml --yes \
  --var hub_url=http://ichub-backend:8000/v1 --var owner_bpnl=BPNL000000000001 --var engine_bpnl=BPNL000000000002"
```

Result on 4 Dec 2026 (ICHub of `feat/edc-1.0-local-stack`, Bob's connector and registry, Alice as the partner):
**3 passed, 3 failed**, and the three reds are the hub's:

| Test | Result |
|---|---|
| A shared catalog part is found and read by the partner | ✅ 5 steps, 10 checks: register, share, negotiate the registry as Alice, exactly one twin, `urn:uuid:<twin.dtrAasId>` |
| A part never registered is not found | ✅ |
| A catalog part is created, read, changed and deleted through the hub's API | ❌ the deleted part answers **500**, not 404: the service returns `None` and FastAPI's response check fails |
| A business partner is registered and gets its own number for a catalog part | ❌ a partner registered twice answers **500** (unique violation `ix_business_partner_bpnl`), not 409 |
| A shared serialized part is found by the partner, and is gone once unshared | ❌ `POST /twin-management/serialized-part-twin/unshare` answers **500**: the router calls `TwinManagementService.part_twin_unshare`, which the backend refactoring e9aba8ac (Sep 2025) removed; upstream `main` has the same bug |
| The hub finds nothing when the partner offers no matching twin | ✅ |

Red on purpose, as the spec asks: share the part with Charlie (BPNL000000000003) instead of the partner, and the
partner's lookup comes back empty (`length_equals(shell_ids) expected=1 actual=[]`). And to be sure the reds are not
the test's: with the three 500s let through, the rest of the three tests passes, except that the partner **still finds
the serialized twin after the unshare**. A shared serialized part cannot be taken back today.

Not yet in the TCK: the spec's test 6, *the hub finds and reads a twin TestLab offers as a partner*. It needs a
registry offered on the partner's side; on this stack ICHub consumes through Alice's connector, which is also
TestLab's side, and Alice offers no registry.

## Step 3: the workflow

[`stack-tests.yml`](../.github/workflows/stack-tests.yml) runs on every push and pull request, on demand and on weekday
mornings. Two jobs:

**`stack`**:

1. checks out the stack and the forks it builds on: `ma3u/tractusx-edc` (`edc-1.0`), `ma3u/bpn-did-resolution-service`,
   `ma3u/tractusx-sdk`, `ma3u/tractusx-testlab`, `ma3u/industry-core-hub`;
2. builds the EDC 1.0 control plane, BDRS and IdentityHub jars (Gradle; retried when Maven Central answers 429);
3. creates a docker context named `orbstack` on the runner's engine, so the scripts run unchanged;
4. `./stack.sh up`; then `./e2e.sh`; TestLab: `./tck.sh`, `./smoke.sh`, `./cx0126.sh`; Bruno: the three collections
   (`bru run`, JUnit results as the artifact `bruno-results`); `./ichub.sh up`, `./ichub-journey.sh`,
   `./ichub-mcp.sh`;
5. on a failure: the container logs as the artifact `container-logs`.

A suite that fails does not stop the next ones; nothing after `stack.sh up` runs if the stack did not start.

**`exercise-hello`** (about 1 minute, twice): the tutorial's Hello World TCK with `tractusx-testlab==1.0.0a25`, against
the workshop's hello service and against the hello service started on the runner; then red on purpose (the step
passes only if the changed expectation fails).

The exercise's Hello World in GitHub Actions, [run #4](https://github.com/ma3u/tractusx-edc10-stack/actions/runs/47305767211): job
[`exercise-hello (workshop)`](https://github.com/ma3u/tractusx-edc10-stack/actions/runs/47305767211/job/144948238385) against the workshop's hello service, and job
[`exercise-hello (runner)`](https://github.com/ma3u/tractusx-edc10-stack/actions/runs/47305767211/job/144948238714) against the copy on the runner, both green (click the picture for the log):

[![exercise-hello in GitHub Actions: 3 tests passed](screenshots/ci-exercise-hello-workshop.jpg)](https://github.com/ma3u/tractusx-edc10-stack/actions/runs/47305767211/job/144948238385)

All runs of the workflow: <https://github.com/ma3u/tractusx-edc10-stack/actions/workflows/stack-tests.yml>.

Run it by hand: **Actions → EDC 1.0 stack tests → Run workflow**, or `gh workflow run stack-tests.yml -R
ma3u/tractusx-edc10-stack`.

## Notes

- The workshop's hello service and Test Suite live in the ARENA2036 cloud for the Community Days; after the event the
  `workshop` run of `exercise-hello` will fail and can be dropped, the `runner` run keeps working.
- The tutorial's own CI route (chapter 8) is the developer toolbox's GitHub Action; it fits products on Umbrella
  (EDC 0.12). For EDC 1.0 this stack's job is that route.
- Local test credentials only; the stack lives only as long as the job.
