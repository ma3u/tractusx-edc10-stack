# Tractus-X profile for the upstream EDC 1.0 control plane

What Tractus-X EDC added for Catena-X, as configuration and a policy seed. With it, a Catena-X connector needs no Tractus-X EDC code: the upstream image `ghcr.io/eclipse-cfm/platform-images/controlplane` (EDC 1.0, one image for all deployments, features selected by configuration) plus this profile. Plan and background: ma3u/tractusx-edc10-stack#1.

The profile has two halves, because upstream loads only one of them from configuration:

| Half | File | Loaded by |
|---|---|---|
| Dataspace settings: DSP 2025-1 profile with the Catena-X vocabulary, trusted issuer, DCP scopes, JSON-LD documents | `profile.env`, `jsonld/` | the runtime, at start-up (`edc.dataspace.profiles.*`, `edc.iam.dcp.scopes.*`, `edc.jsonld.document.*`) |
| Policy set: one CEL expression per Catena-X left operand (28) | `policies/cx-policy.json` | `seed.py apply`, through Management API v5. CEL expressions have no configuration loader upstream, so this runs as a job or init step |

`policies/cx-policy.tests.json` holds 45 cases (credentials, expired credentials, BPN lists, partner groups, dates, contract terms). `seed.py test` runs them on the CEL engine of a running control plane (`POST /v5/celexpressions/test`).

## The policy set

It mirrors what Tractus-X EDC's `cx-policy` evaluates: the same left operands (namespace `https://w3id.org/catenax/2025/9/policy/`), operators and policy scopes.

| Left operands | Checks | Scopes |
|---|---|---|
| `Membership`, `FrameworkAgreement`, `Dismantler` | valid credential of the counterparty (`ctx.agent.claims.vc`): MembershipCredential; `<subtype>Credential` with `contractVersion`; DismantlerCredential | all |
| `BusinessPartnerNumber` | BPN from the counterparty's BpnCredential (Tractus-X used BDRS) | all |
| `BusinessPartnerGroup` | partner group of the counterparty's DID (`ctx.partners`, Management API v5 `/partners`, `/partnergroups`) instead of Tractus-X BPN groups | all |
| `UsagePurpose`, `ContractReference`, `Liability`, `Warranty*`, `Jurisdiction*`, `Affiliates*`, `UsageRestriction`, `Confidential*`, `DataFrequency`, `ExclusiveUsage`, `Precedence`, `VersionChanges`, `ContractTermination` | the right operand is a valid value, the term is accepted (as in Tractus-X) | negotiation, transfer |
| `DataUsageEndDefinition` | valid value | negotiation, transfer, policy monitor |
| `DataUsageEndDate`, `DataProvisioningEndDate`, `DataUsageEndDurationDays`, `DataProvisioningEndDurationDays` | `now` against the date, or against the agreement's signing day plus N days | transfer, policy monitor |

A right operand list is accepted as a list, as a comma separated string, or (one element, compacted by JSON-LD) as a single string.

Not covered: `Dismantler.activityType` and `Dismantler.allowedBrands`, the pre-2025 (`cx-policy-legacy`) vocabulary.

## In this stack: the participant "plain"

`compose.plain.yml` and `plain.sh` (stack root) run the image as a fourth participant, `plain` (BPNL000000000004), next to the Tractus-X EDC 1.0 connectors. It uses:

- PostgreSQL with the upstream migration image (`controlplane-migrations`, Flyway) before the runtime starts;
- HashiCorp Vault;
- siglet as data plane;
- a local OAuth2 issuer for Management API v5 (`tools/mgmt-token.py`, JWKS served by `plain-jwks`).

Images are pinned by digest (build of 2026-12-07, EDC `1.0.0-SNAPSHOT`).

```bash
./stack.sh up        # the Tractus-X EDC 1.0 stack
./plain.sh up        # onboard plain, migrations, runtime, participant context, policy seed, demo partners and offers
./plain.sh test      # 45 policy cases and the gate (plain-e2e.sh)
./plain.sh token     # a Management API v5 token, e.g. curl -H "authorization: Bearer $(./plain.sh token)" localhost:49181/api/mgmt/v5/participants/plain
./plain.sh down      # or purge: also drops the database
```

`plain.sh up` is idempotent. The participant context, profile association, data plane, CEL expressions and demo data are upserted.

### Gate (`plain-e2e.sh`), 2026-12-07: 11 passed, 0 failed

1. 45 of 45 policy cases on the running engine.
2. The Tractus-X consumer (BPNL000000000002, partner group tier1) sees both offers of plain: a BPN list and a partner group. The partner (BPNL000000000003, tier2) sees none.
3. The consumer negotiates both offers under FrameworkAgreement, UsagePurpose, ContractReference and DataUsageEndDate: FINALIZED.
4. HttpData-PULL transfer: STARTED. The consumer holds the access token issued by `siglet-plain`.
5. plain as consumer (Management API v5): catalog of the Tractus-X provider, negotiation FINALIZED.
6. Restart of plain: the 28 expressions and the offers are still there (PostgreSQL).

The stack's own `e2e.sh` stays at 18 of 18 with plain running.

## Interop with Tractus-X EDC

| Topic | What a Tractus-X profile has to do |
|---|---|
| Tractus-X `token-interceptor` strips `Bearer ` from DSP calls unless the URL contains `/2025-1` | The profile name must be `2025-1`: the path is `/api/dsp/<participant>/2025-1` |
| Tractus-X sends `https://w3id.org/tractusx/auth/v1.0.0` in DSP messages | Cached document `jsonld/tx-auth-v1.jsonld` |
| IdentityHub 1.0 scope alias | `org.eclipse.dspace.dcp.vc.type:<Type>:read` only |
| BPN | Read from the BpnCredential, so BpnCredential is a DEFAULT scope. plain is in BDRS for the Tractus-X connectors |
| POLICY DCP scopes (prefix mapping) were not applied to the provider's agreement message | All scopes are DEFAULT, otherwise a Tractus-X consumer asking for the DataExchangeGovernanceCredential is refused |

## Upstream observations (image of 2026-12-07)

- With `edc.feature.persistence=postgres`, `/api/check/health` answers 404, so the image's own HEALTHCHECK reports unhealthy. Readiness, liveness and startup answer 200. Compose checks readiness instead.
- `web.http.protocol.virtual` is deprecated in favour of `edc.dsp.callback.virtual`; the setting still works.
- The image starts an OpenTelemetry agent; `OTEL_*_EXPORTER=none` without a collector.
- `POST /v5/celexpressions/test` takes the right operand as a string only.
- No configuration loader for CEL expressions, partners and partner groups.

## Not done

- **Token-checked data access:** `siglet-plain` points straight at the echo backend, because `tx-data-proxy` checks tokens for the Tractus-X provider only.
- **TCKs:** the DSP, DCP and DPS TCKs against the image.
- **Migration:** of Tractus-X 0.x data (`edc_business_partner_group` to partner groups).
- **Helm values:** for the upstream images.
