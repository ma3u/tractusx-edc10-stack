# Tractus-X profile for the upstream EDC 1.0 control plane

What Tractus-X EDC added for Catena-X, as configuration and a policy seed. With it, a Catena-X connector needs no Tractus-X EDC code: the upstream release image `ghcr.io/eclipse-edc/controlplane:1.0.0` (EDC 1.0.0, one image for all deployments, features selected by configuration) plus this profile. Plan and background: ma3u/tractusx-edc10-stack#1. The EDC team confirmed on 9 December 2026 that this is the intended shape of a profile ([Connector discussion #6341](https://github.com/eclipse-edc/Connector/discussions/6341); see "Upstream's answers" below).

The profile has two halves, because upstream loads only one of them from configuration:

| Half | File | Loaded by |
|---|---|---|
| Dataspace settings: DSP 2025-1 profile with the Catena-X vocabulary, trusted issuer, DCP scopes, JSON-LD documents | `profile.env`, `jsonld/` | the runtime, at start-up (`edc.dataspace.profiles.*`, `edc.iam.dcp.scopes.*`, `edc.jsonld.document.*`) |
| Policy set: one CEL expression per Catena-X left operand (28) | `policies/cx-policy.json` | `seed.py apply`, through Management API v5, as a job or init step. Upstream will load CEL expressions from configuration ([#6345](https://github.com/eclipse-edc/Connector/issues/6345)); partners and partner groups belong to a participant context and stay an idempotent seed per participant |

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
Since EDC 1.0.0 the set operators (`isAnyOf`, `isAllOf`, `isNoneOf`, `isPartOf`) always bind the right operand as a list
([#6355](https://github.com/eclipse-edc/Connector/pull/6355)), and a comma separated string arrives as a list of one
string. So the expressions split every element of the list.

Not covered: `Dismantler.activityType` and `Dismantler.allowedBrands`, the pre-2025 (`cx-policy-legacy`) vocabulary.

## In this stack: the participant "plain"

`compose.plain.yml` and `plain.sh` (stack root) run the image as a fourth participant, `plain` (BPNL000000000004), next to the Tractus-X EDC 1.0 connectors. It uses:

- PostgreSQL with the upstream migration image (`controlplane-migrations`, Flyway) before the runtime starts;
- HashiCorp Vault;
- siglet as data plane;
- a local OAuth2 issuer for Management API v5 (`tools/mgmt-token.py`, JWKS served by `plain-jwks`).

Images: `ghcr.io/eclipse-edc/controlplane:1.0.0` and `controlplane-migrations:1.0.0`, the EDC 1.0.0 release of 18 December 2026 (until 20 December the `eclipse-cfm/platform-images` build of EDC `1.0.0-SNAPSHOT`). `PLAIN_IMAGE` and `PLAIN_MIGRATIONS_IMAGE` override them.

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
| Tractus-X `token-interceptor` strips `Bearer ` from DSP calls unless the URL contains `/2025-1` | The profile name must be `2025-1`: the path is `/api/dsp/<participant>/2025-1`. A workaround: the EDC team says to fix it in Tractus-X EDC (drop the interceptor with 1.0), not keep it in the profile |
| Tractus-X sends `https://w3id.org/tractusx/auth/v1.0.0` in DSP messages | Cached document `jsonld/tx-auth-v1.jsonld` |
| IdentityHub 1.0 scope alias | `org.eclipse.dspace.dcp.vc.type:<Type>:read` only |
| BPN | Read from the BpnCredential, so BpnCredential is a DEFAULT scope. plain is in BDRS for the Tractus-X connectors |
| POLICY DCP scopes (prefix mapping) were not applied to the provider's agreement message | All scopes are DEFAULT, otherwise a Tractus-X consumer asking for the DataExchangeGovernanceCredential is refused. Upstream: by design, POLICY scopes apply only to catalog, contract and transfer requests; DEFAULT scopes are dataspace-wide and must be the same in every participant, so DEFAULT is the right fix |

## Upstream observations (image of 2026-12-07)

- On the image build of 7 December, `/api/check/health` answered 404 with `edc.feature.persistence=postgres`. The EDC 1.0.0 release image answers 200. Its own HEALTHCHECK uses `wget` on port 8181 by default; Compose checks port 8080.
- `web.http.protocol.virtual` is deprecated in favour of `edc.dsp.callback.virtual`; the setting still works.
- The image starts an OpenTelemetry agent; `OTEL_*_EXPORTER=none` without a collector.
- `POST /v5/celexpressions/test` takes the right operand as a string only.
- No configuration loader for CEL expressions, partners and partner groups.

## Upstream's answers (9 December 2026)

From the EDC team in [Connector discussion #6341]({D}):

| Question | Answer | What it means here |
|---|---|---|
| Shape of a profile | Yes: dataspace settings as configuration, policies as CEL expressions. Dataspace profiles and DCP scopes can also be managed through Management API v5. | Keep the shape. `edc.iam.trustedissuer.cx.id` is probably redundant next to the profile's trusted issuer: to be removed after a test run. |
| Seeding | A loader for CEL expressions from configuration is coming ([#6345](https://github.com/eclipse-edc/Connector/issues/6345)). Partners and partner groups stay a seed per participant. | The loader is in 1.0.0 ([#6348](https://github.com/eclipse-edc/Connector/pull/6348)); moving `cx-policy.json` to configuration is not tried yet. `seed.py` keeps partners and partner groups. |
| POLICY scopes on provider messages | By design. POLICY scopes are used for catalog, contract and transfer requests only; DEFAULT scopes must be the same in every participant. Docs: [eclipse-edc.github.io#280](https://github.com/eclipse-edc/eclipse-edc.github.io/pull/280). | All scopes stay DEFAULT. |
| Extensions | Build your own image from the BOM; CFM can deploy it. No presentation cache or custom DID lookup is planned upstream. | The presentation cache and DID/BPN discovery need a Tractus-X image built from the BOM. |
| Policy modelling | Right as modelled. The right operand of `isAnyOf`, `isAllOf`, `isNoneOf` and `isPartOf` will always be a list ([#6347](https://github.com/eclipse-edc/Connector/issues/6347)). In 1.0.0 ([#6355](https://github.com/eclipse-edc/Connector/pull/6355)). A comma separated string stays one element, so the expressions keep the split (Tractus-X policies use that form) and apply it to every element. Without that, 3 of the 45 cases failed on 1.0.0. |
| `/v5/celexpressions/test` | A bug in the request schema ([#6346](https://github.com/eclipse-edc/Connector/issues/6346)); a PR is welcome. | Fixed in 1.0.0: the endpoint takes a list. `seed.py test` sends lists as lists. |
| Health 404, `web.http.protocol.virtual` | From the image build of 7 December; both gone in the EDC 1.0.0 release image. | Nothing to report. The image has no `curl`, so the stack checks health with `wget`. |

## Not done

- **Drop both workarounds from #6341: prepared, waiting for a test run.** Tractus-X EDC side is fixed on `ma3u/tractusx-edc` branch `edc-1.0`, commit `63d0b64a` (pushed): the token interceptor now takes the DSP version from the message (DSP 0.8 namespace `https://w3id.org/dspace/v0.8/` in the body) instead of the URL. Bodyless calls keep `Bearer `. That covers the dataset request (`GET …/catalog/datasets/{id}`), the call that broke with any profile name other than `2025-1`: gate step 3 gets its offer through it. Unit tests: 25 of 25 in `:edc-extensions:token-interceptor`. Stack changes to make, then test:

  | File | Change |
  |---|---|
  | `jars/edc-runtime-memory.jar` | rebuild from `edc-1.0` at `63d0b64a` or later (`./gradlew :edc-controlplane:edc-runtime-memory:shadowJar`), copy in, restart the Tractus-X connectors |
  | `profile.env` | `edc.dataspace.profiles.tractusx.name=tractusx` (was `2025-1`), drop the workaround comment above it. `protocol.version=2025-1` stays |
  | `profile.env` | remove `edc.iam.trustedissuer.cx.id=…` and its comment; the issuer stays on the profile (`edc.dataspace.profiles.tractusx.trustedissuers.cx.*`) |
  | `plain.sh` | `DSP="http://plain:8082/api/dsp/$CTX/tractusx"`; `AssociateDataspaceProfile` with `["tractusx"]` and its log line |
  | `plain-e2e.sh` | `PLAIN_DSP=http://plain:8082/api/dsp/plain/tractusx`; step 5 `"profile":"tractusx"` (twice). `PROTOCOL=dataspace-protocol-http:2025-1` stays: it is the Tractus-X side's protocol |
  | plain's DID document | its `dsp` service endpoint holds the old path: `./plain.sh purge`, remove `.secrets/plain`, then `./plain.sh up` (re-onboards, new DID document) |

  Test that confirms it, all with the new jar and the renamed profile:
  1. `./plain.sh test`: the gate at **11 of 11** (45 policy cases; steps 2 to 4 are Tractus-X EDC as consumer against `/api/dsp/plain/tractusx`, including the dataset request; step 5 is plain as consumer of the Tractus-X provider; step 6 survives a restart).
  2. **Interop against Tractus-X EDC:** `./e2e.sh` still **18 of 18** with plain running (DSP 2025-1 between the Tractus-X connectors is unchanged), and no `401` in `docker logs plain` or the provider/consumer logs during the gate.
  3. Trusted issuer: steps 2, 3 and 5 pass without `edc.iam.trustedissuer.cx.id`. If credentials are refused (untrusted issuer), put the line back and record that it is not redundant.

  Then: update the interop table above, and the comments in `profile.env`.
- **After upstream's answers:** load the CEL expressions from configuration (#6345, in 1.0.0); the health 404 and the deprecated setting are gone in the EDC 1.0.0 release image.

- **Token-checked data access:** `siglet-plain` points straight at the echo backend, because `tx-data-proxy` checks tokens for the Tractus-X provider only.
- **TCKs:** the DSP, DCP and DPS TCKs against the image.
- **Migration:** of Tractus-X 0.x data (`edc_business_partner_group` to partner groups).
- **Helm values:** for the upstream images.
