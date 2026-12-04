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
| 3 · The real product (60–80 min) | the test goes into the product's repository; a workflow runs it in the developer toolbox (Umbrella on kind) on every pull request | job `stack` of the workflow: the EDC 1.0 stack instead of the toolbox, because the toolbox installs Umbrella 26.03.00 (EDC 0.12.0) and cannot run EDC 1.0 |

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
