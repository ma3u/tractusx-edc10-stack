# CFM for the EDC 1.0 stack: evaluation

Status: proposal, 7 Dec 2026. Phase 0 spike done the same day (see "Phase 0 spike: results"). Nothing in the stack
was changed for it.

Question: should this stack adopt the Eclipse Component Fabric Manager (CFM) to provision its participants, instead of
`stack.sh` (`onboard_participant`, `register_holder`, `request_credentials`, ...)?

Short answer: **not now.** CFM works only on Kubernetes, and only with control planes that host many participants
(Management API v5, OAuth2 tokens from jwtlet). The Tractus-X control plane in this stack hosts a single participant
on Management API v4, so CFM can't provision it. One step is possible: a time-boxed spike that runs the upstream
distribution next to the stack, to learn the v5 and virtual connector model before Tractus-X moves there.

## What CFM is (v0.1.0, 24 Nov 2026)

v0.1.0 split the project in two:

| Repository | Release | What it holds |
|---|---|---|
| `eclipse-cfm/cfm` | v0.1.0 | A generic orchestration engine, the **Provision Manager** (`pmanager`, Go). It stores orchestration and activity definitions, executes the orchestrations over NATS JetStream, and serves a REST API. It knows nothing about dataspaces. |
| `eclipse-cfm/cfm-dataspace` | v0.1.0 | The dataspace variant, moved out of `cfm` ("Tenant Manager and agents moved out"): the **Tenant Manager** (`tmanager`, REST `/api/v1alpha1`: tenants, participant profiles, cells, dataspace profiles), the orchestration agents `jwtletagent`, `edcvagent`, `ihagent`, `regagent`, `obagent` and `sigletagent`, and the lifecycle agent `keymanagementagent`. Images moved to `ghcr.io/eclipse-cfm/cfm-dataspace/<name>`. |
| `eclipse-cfm/core-platform-distribution` | chart 0.1.0, appVersion `latest` | The Helm chart ("Eclipse Dataspace Hub (JAD) Core Platform Distribution") that deploys everything at once: EDC runtimes, CFM, the security layer, infrastructure and telemetry. |
| `eclipse-cfm/platform-images` | tag `v1.0.0-snapshot-aio` (also an older `v1.0.0-RC7`) | Control plane, IdentityHub and IssuerService images, built from the EDC **1.0.0-SNAPSHOT** all-in-one BOMs (`controlplane-all-in-one`, ...). The features are selected through `edc.feature.*`. |
| `eclipse-cfm/jwtlet` | image 0.0.2 (Rust) | RFC 8693 token exchange: a Kubernetes ServiceAccount token goes in, a participant-scoped JWT comes out, signed through Vault transit. |
| `eclipse-cfm/clearglass` | image 0.0.1 | Traefik forward-auth plugin that checks jwtlet tokens and their scopes. |

All images can be pulled anonymously from ghcr.io (checked: `pmanager:0.1.0`, `tmanager:0.1.0`, `edcvagent:0.1.0`,
`controlplane:v1.0.0-snapshot-aio`, `jwtlet:0.0.2`, `clearglass:0.0.1`).

The all-in-one BOMs are also on Maven Central at **1.0.0-RC9**, the version this stack uses. So RC9 images can be
built from `platform-images` by changing one version, but no RC9 image is published.

## Architecture sketch

What one `helm install` of the distribution brings up (namespace `edc-v`):

```
                    Traefik Gateway (Gateway API) ── clearglass forward-auth (jwt-auth)
                         │ operator APIs need a jwtlet token; DSP, DCP and DID routes are open
   ┌─────────────────────┼───────────────────────────────────────────────────────────┐
   │  Tenant Manager ──NATS──▶ Provision Manager ──NATS (cfm-stream)──▶ agents pod     │
   │  /api/v1alpha1           orchestration DAG                       (6 containers)   │
   │                                                                                  │
   │  vpa.deploy DAG:  jwtlet-agent ─▶ registration ─┐                                │
   │                                 ─▶ edcv ─▶ siglet├─▶ onboarding                   │
   │                                 ─▶ ih ──────────┘                                │
   │          │            │            │           │            │                    │
   │          ▼            ▼            ▼           ▼            ▼                    │
   │       jwtlet    IssuerService  Control plane  Siglet    IdentityHub              │
   │      (mappings) /admin/v1      /mgmt/v5       (DPS)     /identity/v1 + DCP       │
   │                 holders        participants,            credential request       │
   │                                config, profiles,                                 │
   │                                dataplanes                                        │
   │                                                                                  │
   │  keymanagementagent ◀─NATS events.keypair.>─ IdentityHub   (STS type "signature")│
   │  Postgres 17.7 (7 DBs) · Vault 2.1.2 dev (KV + transit, per participant) · NATS  │
   │  Jaeger · Prometheus · Loki · Grafana (optional)                                 │
   └──────────────────────────────────────────────────────────────────────────────────┘
```

One control plane, one IdentityHub and one siglet host **all** participants ("virtual participant agents", VPAs).
A participant is a participant profile of a tenant. Deploying it runs the orchestration `cfm.orchestration.vpa.deploy`,
and disposing it runs `cfm.orchestration.vpa.dispose`, with compensation if a step fails. Every call from an agent to
an EDC API carries a bearer token that the agent got from jwtlet in exchange for its **Kubernetes ServiceAccount
token**. The EDC runtimes validate it against jwtlet's JWKS (`edc.iam.oauth2.issuer`, `edc.iam.oauth2.jwks.url`).

## What CFM would replace in `stack.sh`

| `stack.sh` step | CFM counterpart | Gap for this stack |
|---|---|---|
| `onboard_participant`: participant context, EC P-256 key, STS account and client secret, DID published | `ihagent`: POST `/api/identity/v1/participants`, did:web, CredentialService/ProtocolEndpoint/DataService endpoints, Vault partition `{pcid}/identityhub` | The default key is **Ed25519**; the stack uses EC P-256. `provisionStsAccount=false`: the control plane signs its own tokens (`edc.iam.sts.type=signature`, set by `keymanagementagent`) instead of using IdentityHub's STS with a client secret, which is what the fork does now. |
| `register_holder`: holder at the issuer, plus the INSERT into `custom_attestation_claims` | `regagent`: POST `/api/admin/v1/participants/issuer/holders` | The attestation claims (BPN, membership, governance) are not covered and stay a separate step. |
| `request_credentials`: Membership, Bpn and DataExchangeGovernance credentials, VC2_0_JOSE, then polling | `obagent`: credential request plus polling; on dispose it queries and revokes the credentials | Credential types come from the dataspace profile's `credentialSpecs`, so the three Catena-X credentials can be configured. Only one issuer per request is supported, which is fine here. |
| `write_connector_config`: one properties file and one JVM per participant | `edcvagent`: POST `/api/mgmt/v5/participants`, PATCH `.../config`, PUT `.../profiles` | Needs a **virtual** control plane with Management API v5. The Tractus-X fork can't host one (see below). |
| `register_dataplane`: siglet via `/v4/dataplanes`, plus `tx-data-proxy` for PUSH | `sigletagent`: transfer-type mappings, PUT `/v5/participants/{id}/dataplanes`, auth profile `oauth2_token_exchange` | The `tx-data-proxy` push data plane is not covered. |
| `onboard_issuer`: issuer participant, database attestation, three credential definitions | Seed jobs of the chart, plus a separate "DataspaceProfile" chart that isn't in the public repos | This is a Catena-X dataspace profile that would have to be written. |
| `register_bpn` (BDRS) | – | Not covered. It would need a custom agent (Go, on the `natsagent` framework) or stay a script step. |

So CFM would replace about four of the seven steps. In return it adds tenant management, rollback, and revocation on
dispose, which a demo stack that is rebuilt from scratch every time doesn't need.

## Blockers

1. **Kubernetes only.** jwtlet verifies tokens only through the Kubernetes TokenReview API. Its exchange and
   management verifiers are hard-wired (`crates/jwtlet-server/src/assembly/mod.rs`), and `[k8s] api_server_url` and
   `cluster_issuer` are required. The agents always run the token exchange. No repository has a docker-compose
   variant. This stack is Docker Compose on OrbStack, and OrbStack's Kubernetes is currently off.
2. **The Tractus-X control plane is single-participant.** In the fork (`ma3u/tractusx-edc`, branch `edc-1.0`, EDC
   1.0.0-RC9), 13 extension modules inject `SingleParticipantContextSupplier`. Among them are cx-dataspace-protocol,
   the DSP 0.8 APIs, the bdrs-client, the STS, the VP cache and token refresh. The BPN is one runtime-wide setting
   (`tractusx.edc.participant.bpn` in `CxDataspaceProtocolExtension`). There are only two v5 APIs (EDR,
   connector discovery) against three v4 APIs. Making it a virtual runtime that `edcvagent` can provision is real
   upstream work: a BPN per participant context, v5 controllers, OAuth2 auth, and a runtime with Postgres and Vault
   instead of `edc-runtime-memory`. Upstream Tractus-X has no issue or plan for CFM or the virtual connector yet.
3. **Clients are on v4 with an API key.** TestLab, the SDK, Industry Core Hub and the Bruno collections all use
   `/v4` and `x-api-key`. With CFM each one needs v5 paths (`/v5/participants/{id}/...`) and a jwtlet token, and a
   jwtlet token needs a Kubernetes ServiceAccount token (`kubectl create token ...`). This is the same reason the
   stack chose v4 on 1 Dec 2026.
4. **Maturity.** Tenant Manager API `v1alpha1`, jwtlet 0.0.2, clearglass 0.0.1, chart appVersion `latest`, control
   plane images from SNAPSHOT builds. v0.0.10 and v0.1.0 both had breaking refactors in the same week.

## Memory on OrbStack

OrbStack has 28 GB (`memory_mib: 28672`). simpl needs about 20 GB, which leaves about 8 GB. Most values in the chart
are `resources: {}`. The only hard limits are jwtlet at 128 Mi and siglet at 512 Mi.

The first estimate was too high. The spike measured the distribution itself (working set per container from
`crictl stats`, two participants onboarded, after a transfer). The EDC 1.0 stack row is still an estimate, since the
stack was stopped.

| Part | First estimate | Measured in the spike |
|---|---|---|
| EDC 1.0 stack as it is (6 JVMs at `-Xmx512m`, DTR, Postgres, Vault, Python services, ICHub) | about 3–4 GB | not measured |
| Kubernetes (kind node: kube-system, Traefik, the Gateway API) | about 0.8–1 GB | 0.85 GB |
| CFM: pmanager, tmanager, 6 agents, keymanagement agent, jwtlet + vault-agent, clearglass (Go/Rust) | about 0.4–0.6 GB | 0.15 GB (each 4–23 MiB) |
| NATS, Postgres, Vault (distribution) | about 0.4 GB | 0.24 GB |
| Control plane, IdentityHub, IssuerService, siglet (distribution) | about 2–2.5 GB | 0.98 GB (each JVM 310–330 MiB with a 1.5 Gi limit; siglet 7 MiB). Without limits each JVM sizes its heap from the node's 28 GB. |
| Telemetry (Jaeger with a 1 Gi limit, Prometheus, Loki, Grafana) | about 1.5 GB | turned off |
| **CFM distribution without telemetry, including Kubernetes** | **about 3.5–4.5 GB** | **2.4 GiB** (`docker stats` on the kind node) |

simpl plus the EDC 1.0 stack (about 23–24 GB) fits. With the measured 2.4 GiB, simpl plus the stack plus CFM comes
to about 26 GB of 28 GB. That is tight but possible. Running CFM instead of the EDC 1.0 stack, or while simpl is
stopped, leaves more room.

## Effort

| Phase | What | Estimate |
|---|---|---|
| 0. Spike (**done**, 7 Dec 2026) | A separate kind cluster in OrbStack (OrbStack's Kubernetes stayed off), the Gateway API CRDs and Traefik, CoreDNS rewrites for `identity.`/`issuer.cpd.localhost`. `core-platform-distribution` without telemetry and with memory limits, two tenants, catalog, negotiation and pull transfer between them. Upstream EDC SNAPSHOT, no Tractus-X. | half a day, including the seven gaps below |
| 1. Catena-X profile on upstream EDC | Build `platform-images` against RC9. Write a dataspace profile with the three Catena-X credential definitions, database attestation and claims. Handle the BDRS step (script, or a custom agent at about 1–2 days). Check Ed25519 against BDRS and the verifier. | 3–5 days |
| 2. Tractus-X control plane as a virtual runtime | Remove the `SingleParticipantContextSupplier` dependencies in 13 modules, add a BPN per participant, v5 APIs, OAuth2, and Postgres/Vault per participant. Move Bruno, TestLab, the SDK and ICHub to v5 with bearer tokens. Most of this belongs upstream in `eclipse-tractusx/tractusx-edc`, not in this stack. | several weeks, plus upstream alignment |

Only phase 2 brings CFM's value (provisioned Tractus-X participants) to this stack.

## Phase 0 spike: results

Setup: kind cluster `cfm-spike` in OrbStack with its own kubeconfig. Traefik 43.1.0 (Gateway API provider), Gateway
API v1.7.0, and `core-platform-distribution` at 4401034 installed unmodified, with overrides only: no telemetry
backends, no JDWP, memory limits. Scripts and a rebuild guide are in `~/projects/tractus-x/experiments/cfm-spike/`
(outside this repository). The install took 3.5 minutes, and every pod became ready on the first try.

What worked, all through the platform's own APIs with jwtlet tokens (no API key anywhere):

1. **Issuer, Catena-X style.** A database attestation over `custom_attestation_claims` (the same pattern as
   `stack.sh`), with the credential definitions `MembershipCredential` and `BpnCredential` (VC2_0_JOSE, CX context).
2. **Dataspace profile** in the Tenant Manager, with `credentialSpecs` for both credentials. It was deployed to the
   seeded cell.
3. **Two participants** (`did:web:identity.cpd.localhost:bob2` and `alice2`), each a tenant with a participant
   profile. Every VPA went `pending` → `active` in about 6 seconds. The agents created the following:
   - a participant context in the control plane, with Vault partition, STS type `signature` and an Ed25519 key;
   - a participant context and DID in IdentityHub;
   - the holder at the issuer;
   - the credential request, with both credentials `ISSUED` and stored in the wallet;
   - the DSP profile association `http-dsp-profile-2025-1`;
   - the siglet data plane registration (`http-pull`).
4. **Catalog → negotiation (`FINALIZED`) → pull transfer (`STARTED`) → EDR → data.** All of it went over Management
   API v5. The DSP calls went through the Traefik gateway (`http://cpd.localhost/api/dsp/<pcid>/http-dsp-profile-2025-1`)
   with DCP presentations of the MembershipCredential. The consumer then fetched the EDR from siglet's token API and
   pulled the data from the provider's backend.

What needed manual work. These are the gaps a Tractus-X adoption would have to close:

| # | Gap | What I did | Kind |
|---|---|---|---|
| 1 | The chart seeds only a cell and the issuer's tenant. The dataspace profile, attestation, credential definitions and claims come from a "DataspaceProfile" chart that isn't public. | Wrote them (`onboard.sh`) | missing content |
| 2 | A participant profile without `vpaProperties` still reports every VPA `active`, but it has no DSP profile association and no data plane. The edcv and siglet agents only log "nothing to configure". | Set `cfm.connector.dataspaceProfiles` and `cfm.dataplane.{transferTypeMappings, authorization}` | silent misconfiguration |
| 3 | DCP default scopes are runtime-wide bootstrap config (`edc.iam.dcp.scopes.*`, EDC decision record 2026-01-30). The chart has no setting for them, and PATCHing them into a participant's config has no effect. Without them every catalog request fails with `Scope string invalid`. | Patched the control plane ConfigMap and restarted the control plane (`dcp-scopes-patch.sh`, needed again after every `helm upgrade`) | chart gap |
| 4 | siglet rejects `http` refresh endpoints. The chart has `edc.siglet.refreshEndpointPolicy.allowHttp`, but the siglet Deployment carries no checksum of its ConfigMap, so a `helm upgrade` doesn't roll it. | Set `allowHttp: true` and restarted siglet by hand | chart gap |
| 5 | **Dispose is broken.** Deleting a participant profile marks all VPAs `disposed`, but every agent's dispose activity fails validation (`'participantContextId' failed on the 'required' tag`). The control plane and IdentityHub contexts stay behind, and deploying the same DID again fails with 409 (`ParticipantContext with identity ... already exists`). | Redeployed under new DIDs (`bob2`, `alice2`); the first pair is orphaned | **bug in cfm-dataspace 0.1.0**, reported as [eclipse-cfm/cfm-dataspace#8](https://github.com/eclipse-cfm/cfm-dataspace/issues/8) and [#9](https://github.com/eclipse-cfm/cfm-dataspace/issues/9) |
| 6 | No client can read a consumer's EDR out of the box. siglet's token API needs scope `siglet-token-api` with `sub` = participant context, and the only jwtlet mapping with `siglet-token` is the `redline` ServiceAccount bound to context `redline`. | Added a `consumer-app` ServiceAccount and a jwtlet mapping (alice2, `siglet-token`) | missing wiring for consumer apps |
| 7 | With the telemetry backends off, every component still logs OTLP export errors, because `telemetry-config` keeps pointing at Jaeger, Loki and Prometheus. | Ignored | noise |

Also learned:
- The transfer type a consumer requests is the **key** of the siglet mapping (`http-pull`), not its `transferType`
  value.
- Operator access works only as a Kubernetes ServiceAccount token exchanged at jwtlet: `kubectl create token`, then a
  token exchange with `resource=<participantContextId>`. Profiles and cells need `tenant-manager-api:admin`. Bruno,
  TestLab or ICHub would each need such a ServiceAccount, plus a jwtlet mapping per participant.
- The backend behind siglet in the spike was `http-echo` and did not check the token. A real backend verifies the
  token at siglet `POST /tokens/verify`, which is what `tx-data-proxy` already does in this stack.

Not covered by the spike: the Tractus-X control plane (blocker 2 is unchanged), BDRS, policies with constraints (CEL
expressions), push transfer, persistence across restarts (Vault runs in dev mode in memory).

## Recommendation

1. **Don't add CFM to the stack now.** Keep the single-participant path on Management API v4 and the
   `stack.sh` onboarding. Keep the row in `INDUSTRY-CORE-PLAN.md` ("CFM ... not installed") as it is, but add the
   Kubernetes-only finding.
2. **Phase 0 is done** (see above). The model works upstream end to end. It confirms that CFM can provision a
   Catena-X-style credential set: database attestation, Membership and BPN credentials. But it took seven manual
   fixes, one of them a real dispose bug. The dispose bug (gap 5) is reported upstream as
   [eclipse-cfm/cfm-dataspace#8](https://github.com/eclipse-cfm/cfm-dataspace/issues/8) (missing
   `participantContextId` in the dispose payload) and [#9](https://github.com/eclipse-cfm/cfm-dataspace/issues/9)
   (failed dispose reported as `disposed`). Still open to report: the DCP scopes and the siglet rollout (gaps 3 and
   4) on `core-platform-distribution`.
3. **Look at it again when** one of these happens: Tractus-X EDC decides to support the virtual connector or
   Management API v5; TestLab or the SDK move to v5; `platform-images` publishes a release image instead of a
   SNAPSHOT image; or the Tenant Manager API leaves `v1alpha1`.

## Sources

- Releases: <https://github.com/eclipse-cfm/cfm/releases/tag/v0.1.0>,
  <https://github.com/eclipse-cfm/cfm-dataspace/releases/tag/v0.1.0>
- Read at: `cfm` ad35ff9 (30 Nov 2026), `cfm-dataspace` 68ac257 (26 Nov), `core-platform-distribution` 4401034
  (4 Dec), `platform-images` 2f2bdc0 (30 Nov), plus `jwtlet` (main)
- Agents: `cfm-dataspace/agent/orchestration/{jwtletagent,edcv,ih,registration,onboarding,siglet}/activity/activity.go`,
  `agent/lifecycle/keymanagementagent`. Order of the DAG: `core-platform-distribution/templates/hooks/provision-manager-seed-job.yaml`
- Fork: `forks/tractusx-edc` (branch `edc-1.0`, 46d988a5), `CxDataspaceProtocolExtension.java`
