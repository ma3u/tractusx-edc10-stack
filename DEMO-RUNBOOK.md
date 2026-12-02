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

   Expected: 18 requests and 41 tests; 77 requests and 186 tests; 33 requests and 80 tests.

4. **Offline fallback.** Keep `docs/screenshots/` and the deck open in a browser tab; the venue Wi-Fi isn't needed for
   the stack, only for the deck (or open `index.html` from the MVHD checkout).

5. **Laptop:** OrbStack running, power connected, notifications off, terminal font large (about 18 pt), Bruno zoom 125 %.

## 30 minutes before

```bash
cd ~/projects/tractus-x/edc-1.0-stack
./stack.sh down && ./stack.sh up && ./ichub.sh up     # about 2 minutes
./e2e.sh                                              # warm-up: 18 passed, 0 failed
(cd ../bruno/tractusx-edc10-onboarding && tools/sync-secrets.sh)   # Bob's STS secret is new on every up
```

Open:

- Bruno with the workspace, environment `edc10-local`, collection `tractusx-edc10-industry-core` expanded.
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
| 8:00 | Refusals | Bruno IC `03-Refusals` 02 (forged token) and 05 (hidden id) | it fails closed |
| 9:00 | Charlie, a partner without released ids | Bruno IC `04-Partner` 05 and 07 | the negotiation ends TERMINATED, "Policy in scope catalog not fulfilled" |
| 10:00 | ICHub on EDC 1.0 | terminal: `./ichub-journey.sh`; then the frontend | ICHub runs with the SDK dialect `neptune` |
| 11:30 | TestLab: the Tractus-X EDC E2E TCK live | terminal: `./tck.sh` (about 30 s) | 4 of 4; the CX-0126 cases are the TestLab PR in wave 1 |
| 12:30 | Findings and the contribution waves | deck | BDRS PR #560 is open; the ECA check waits for the Eclipse help desk (#8138) |
| 14:00 | Questions to the maintainers | deck | the five questions |

If time is short, skip the onboarding step and the ICHub frontend: Bruno IC 01–03 and `./tck.sh` carry the story.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `tck.sh` or `smoke.sh` prints "bound as 'neptune', but this TCK certifies against 'saturn'" | the TestLab image was built from another TestLab branch | `git -C ../repos/tractusx-testlab switch feat/edc-1.0-management-api-v4`, then `REBUILD=1 ./tck.sh` |
| Bruno can't connect | the environment uses `localhost`, which the app resolves to `::1` | use `127.0.0.1` (the `edc10-local` environment does) |
| onboarding: STS 401 | Bob's secret is new after each `stack.sh up` | `tools/sync-secrets.sh` in the onboarding collection |
| catalog or negotiation fails with "BPN not found" | BDRS was recreated and has no entries | `./stack.sh bdrs` |
| transfer: no data plane | the siglets were restarted | `./stack.sh dataplanes` |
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
