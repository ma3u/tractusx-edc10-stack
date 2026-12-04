# Demo runbook: Industry Core on Tractus-X EDC 1.0

For the 7th Tractus-X Community Days, Stuttgart, Thu 3 / Fri 4 Dec 2026. The audience is Stephan Bauer and the
maintainers of tractusx-edc, the SDK, TestLab and ICHub. The demo takes about 15 minutes, plus questions.

Slides: the "Tractus-X EDC 1.0" part of the
[Community Days deck](https://ma3u.github.io/MinimumViableHealthDataspacev2/presentations/tractus-x-community-days/).
Background: [docs/industry-core-on-edc10.md](docs/industry-core-on-edc10.md). Contribution waves and the questions:
[CONTRIBUTION-PLAN.md](CONTRIBUTION-PLAN.md).

## The evening before

1. **Checkouts on the right branches.** The TCK runner image is built from them:

   ```bash
   git -C ../repos/tractusx-testlab switch feat/edc-1.0-management-api-v4
   git -C ../repos/tractusx-sdk switch feat/edc-1.0-management-api-v4
   git -C ../repos/industry-core-hub switch feat/edc-1.0-local-stack
   git -C ../repos/bpn-did-resolution-service switch feat/vcdm2-presentations
   ```

2. **A full green run.** It rebuilds the TestLab image and takes about 15 minutes:

   ```bash
   ./stack.sh down && ./stack.sh up && ./ichub.sh up
   ./e2e.sh && REBUILD=1 ./tck.sh && ./smoke.sh && ./cx0126.sh && ./ichub-journey.sh && ./dcp-tck.sh
   ```

3. **Bruno from the command line**, all three collections:

   ```bash
   (cd ../bruno/tractusx-edc10-data-exchange && bru run -r --env edc10-local)
   (cd ../bruno/tractusx-edc10-industry-core && bru run --env edc10-local --sandbox safe -r)
   (cd ../bruno/tractusx-edc10-onboarding && tools/sync-secrets.sh && bru run --env edc10-local --sandbox safe -r)
   ```

   Expected: 18 requests and 41 tests; 121 requests and 271 tests; 33 requests and 80 tests.

4. **Offline fallback.** Keep `docs/screenshots/` and the deck open in a browser tab; the venue Wi-Fi isn't needed for
   the stack, only for the deck (or open `index.html` from the MVHD checkout). The deck's slide 11 (`#/10`) plays the
   Bruno click path below as an animation, recorded on this stack: it stands in if Bruno or the stack fails.

5. **Laptop:** OrbStack running, power connected, notifications off, terminal font large (about 18 pt), Bruno zoom 125 %.

## 30 minutes before

```bash
cd ~/projects/tractus-x/edc-1.0-stack
./stack.sh down && ./stack.sh up && ./ichub.sh up     # about 2 minutes
./e2e.sh                                              # warm-up: 18 passed, 0 failed
(cd ../bruno/tractusx-edc10-onboarding && tools/sync-secrets.sh)   # Bob's STS secret is new on every up
```

Open:

- Bruno Desktop with the workspace, environment `edc10-local`, collection "Tractus-X EDC 1.0 Industry Core" expanded.
  Warm-up: Runner → Run 121 Requests once (121 passed, 0 failed); the collection cleans up after itself.
- ICHub frontend http://localhost:19300 and the backend API http://localhost:19800/docs.
- Two terminal tabs in `edc-1.0-stack`.
- The deck on the slide "Tractus-X EDC on 1.0.0-RC8".

## The demo (15 minutes)

| Time | What | Where | What to say |
|---|---|---|---|
| 0:00 | What was ported, and why now | deck | upstream main is on EDC 0.18.2 since 1 Dec; our fork runs on 1.0.0-RC8; 44 commits, 280 files |
| 2:00 | The stack: three connectors, IdentityHub, IssuerService, BDRS, DTR, ICHub | terminal: `./stack.sh status` | single participant runtime, Management API v4, DSP 2025-1, DCP, VCDM 2.0 JOSE credentials |
| 3:00 | Identity: Bob's DID document and wallet | Bruno onboarding `01-Identity` 01 and 02 | three VCDM 2.0 credentials from the stack's own issuer |
| 4:00 | Bob provides: registry and PartTypeInformation offers, Alice-only policy | Bruno IC `01-Provide`, run the folder | the access policy is a two-BPN list operand: a 1.0 fix (`46d988a5`) |
| 5:30 | Alice consumes: catalog, contract, EDR, twin by part number, submodel | Bruno IC `02-Consume`, step by step, stop at 06 and 11 | the `Edc-Bpn` header now comes from `tx-data-proxy` (DID to BPN) |
| 7:30 | Refusals | Bruno IC `03-Refusals` 02 (forged token) and 05 (hidden id) | it fails closed |
| 8:15 | Charlie, a partner without released ids | Bruno IC `04-Partner` 05 and 07 | the negotiation ends TERMINATED, "Policy in scope catalog not fulfilled" |
| 9:00 | The whole suite in the Runner | Bruno IC: `07-Cleanup` first, then the [click path](#bruno-click-path) steps 5 and 6 | 121 requests, 271 tests, about 100 s; BOM as planned (CX-0126), serialized parts (CX-0127), the negotiation step by step and the rest of the registry API run along |
| 10:30 | ICHub on EDC 1.0 | terminal: `./ichub-journey.sh`; then the frontend | ICHub runs with the SDK dialect `neptune` |
| 11:30 | TestLab: the Tractus-X EDC E2E TCK live | terminal: `./tck.sh` (about 30 s) | 4 of 4; the CX-0126 cases are the TestLab PR in wave 1 |
| 12:30 | Findings and the contribution waves | deck | BDRS PR #560 is open; the ECA check waits for the Eclipse help desk (#8138) |
| 14:00 | Questions to the maintainers | deck | the five questions |

If time is short, skip the onboarding step and the ICHub frontend: Bruno IC 01–03 and `./tck.sh` carry the story.
If it is very short, show only the click path below.

## Bruno click path

The same path as the animation on the deck's slide 11 (`#/10`); the animation was recorded with 77 requests, before
`08-Negotiation-step-by-step` and `09-Registry-API` were added. Bruno Desktop 3.4, collection
"Tractus-X EDC 1.0 Industry Core" (`../bruno/tractusx-edc10-industry-core`).

| Step | Click | What the audience sees |
|---|---|---|
| 1 | Sidebar: **Tractus-X EDC 1.0 Industry Core** | the collection's *Overview*: 121 requests, the documentation with roles, journey and what is tested |
| 2 | Top right: the environment selector → **edc10-local** | the local stack: Bob, Alice and Charlie on EDC 1.0.0-RC8 |
| 3 | Sidebar: **00-Preflight → 02-All three connectors have a pull data plane**, then **Send** | `200 OK`: the data planes of the provider (`siglet-provider`, `HttpData-PULL`; `tx-pusher-provider`, `HttpData-PUSH`) |
| 4 | Response tab **Tests** | "Tests (4), Passed: 4, Failed: 0": provider status 200, a pull data plane for provider, consumer and partner |
| 5 | Tab **Runner** → **Run 121 Requests** | the requests run in order; each line shows its status and its checks, green |
| 6 | Wait about 100 s; scroll to the end | "All 121 · Passed 121 · Failed 0", the last lines are `09-Registry-API` with `204 No Content` |

Notes:

- **Before step 5,** run `07-Cleanup` if you sent requests of `01-Provide` by hand; otherwise the Runner's `01-Provide`
  can meet the leftovers (409). The Runner ends with its own cleanup.
- **Step 3 needs no earlier request.** Any request in `02-Consume` and later uses variables set by `01-Provide`; send
  those only in order.
- **The same run without the app:** `cd ../bruno/tractusx-edc10-industry-core && bru run --env edc10-local --sandbox safe -r`
  (121 requests, 271 / 271 tests). `--reporter-html <file>` writes a report to show in a browser.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `tck.sh` or `smoke.sh` prints "bound as 'neptune', but this TCK certifies against 'saturn'" | the TestLab image was built from another TestLab branch | `git -C ../repos/tractusx-testlab switch feat/edc-1.0-management-api-v4`, then `REBUILD=1 ./tck.sh` |
| Bruno can't connect | the environment uses `localhost`, which the app resolves to `::1` | use `127.0.0.1` (the `edc10-local` environment does) |
| onboarding: STS 401 | Bob's secret is new after each `stack.sh up` | `tools/sync-secrets.sh` in the onboarding collection |
| catalog or negotiation fails with "BPN not found" | BDRS was recreated and has no entries | `./stack.sh bdrs` |
| transfer: no data plane | the siglets were restarted | `./stack.sh dataplanes` |
| ICHub finds no twins at Bob (log: "not possible to get the edr") after the stack ran for some hours | ICHub reuses EDRs whose tokens siglet can no longer renew | `./ichub.sh edrs-reset` |
| DSP 401 after a few minutes | an expired cached presentation (fixed in `f2e4137e`) | check that the jar in `jars/` is from the current `edc-1.0` branch; restart the stack |
| a Bruno IC run fails at `01-Provide` with 409 | an earlier run stopped before its cleanup | run `07-Cleanup`, then again |
| docker commands hit the wrong engine | another docker context is active | every script uses `--context orbstack`; for your own commands add it too |
| anything else | | `./stack.sh down && ./stack.sh up && ./ichub.sh up` (about 2 minutes) and show the screenshots meanwhile |

## Ports

| Service | Port |
|---|---|
| Management API v4 of Bob / Alice / Charlie (`x-api-key: password`) | 19181 / 29181 / 39181 |
| IdentityHub: Identity, credentials (DCP), DIDs, STS | 17081, 17082, 17083, 17084 |
| IssuerService: admin, DCP issuance, DID | 10013, 10012, 10016 |
| BDRS: management, directory | 18581, 18582 |
| DTR (AAS API) | 14243 |
| ICHub backend / frontend | 19800 / 19300 |

All keys and secrets of the stack are local test values. Don't show `.secrets/` on the projector all the same.
