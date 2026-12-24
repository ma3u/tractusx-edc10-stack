# Tractus-X EDC end-to-end tests against the profile

First run, 24 December 2026. Tests: `eclipse-tractusx/tractusx-edc`, `main` at `53862d1c` (based on EDC 0.18.2). Target: the
Tractus-X profile on the unmodified upstream image `ghcr.io/eclipse-edc/controlplane:1.0.0`, with PostgreSQL, Vault,
IdentityHub and real DCP credentials.

**Update, 24 December, later:** change 1 below (`access`) is now in the profile. With it, **41 of 58** pass: the "with
configuration changes" column, except the policy monitor and legacy tests (3), which need changes 2 and 3. Catalog, policy
and contract definition tests were run again (`result-with-access.txt`); the monitor and legacy tests were not.

**The acceptance criterion is not met yet.** Of the 58 control plane tests that can be judged, 29 pass with the profile
as committed, and 44 pass with the configuration changes below. No code was added to the image.

| Suite | Tests | As committed | With configuration changes |
|---|---|---|---|
| CatalogTest | 8 | 2 | **8** |
| PolicyDefinitionEndToEndTest, valid policies | 30 | 27 | **30** |
| PolicyDefinitionEndToEndTest, invalid policies | 9 | 0 | 0 |
| PolicyMonitorEndToEndTest | 2 | 0 | **2** |
| LegacyPolicyEndToEndTest | 1 | 0 | **1** |
| ContractDefinitionPoliciesValidatorsTest | 5 | 0 | 2 |
| EmptyAssetSelectorValidatorTest | 3 | 0 | 1 |
| **Total** | **58** | **29** | **44** |

PolicyDefinitionEndToEndTest runs every case twice, for Management API v3 and v4. The table counts the v4 cases, sent to
v5. The 39 v3 cases fail: the image has no v3 API. The "as committed" values of the policy monitor and legacy tests come
from a run that already had change 1, which does not affect them, and with a shorter timeout (60 s, not 120 s).

## What was missing in the profile (configuration only)

1. **The Catena-X action `access` was not bound to a policy scope.** The profile rejected every access policy with this
   action (HTTP 400). My own gate did not notice, because its access policies use the action `use`. Fix:
   `edc.policy.cel.expressions.<alias>.actions=https://w3id.org/catenax/2025/9/policy/access` for BusinessPartnerNumber,
   BusinessPartnerGroup and Membership. In the profile since 24 December, also for FrameworkAgreement, the fourth term
   Tractus-X EDC allows in access policies. The gate checks the binding.
2. **Stored policies in the legacy namespace `https://w3id.org/catenax/policy/` were ignored.** The negotiation was
   finalized although it has to be terminated. This matters for databases migrated from older releases. The API itself
   rejects new policies of this kind (HTTP 400). Tried: CEL expressions for the legacy terms that are always `false`. Only the two terms of the
   test are covered (FrameworkAgreement, UsagePurpose), Tractus-X EDC checks the whole namespace. Drawback: with
   these expressions the API accepts new policies with the two terms (HTTP 200), although nobody can fulfil them.
3. **The policy monitor runs once per hour by default.** The tests set `edc.policy.monitor.period=PT5S`. With the same
   setting, expired policies end the transfer. Which interval suits production has to be decided.

## Still failing: 14 tests

- **Invalid policies, 9 tests.** Four are accepted, although Tractus-X EDC rejects them: a usage policy with an empty
  permission, different actions in one policy, an access policy with a prohibition, and mutually exclusive constraints.
  Five are rejected, but with the error type `InvalidRequest` instead of `ValidationFailure`.
- **Contract definitions, 5 tests.** The image does not check that the access policy has the action `access` and the
  contract policy the action `use`, does not forbid changing the action of a policy in use, and does not block a
  missing or empty asset selector. In Tractus-X EDC these are extensions.
- To examine next: EDC 1.0.0 can register JSON schemas at runtime, and Tractus-X EDC has its policy rules as JSON
  schemas. That could cover part of this by configuration (not tested).

## Needs a decision or the data plane

| Suite | Tests | Result |
|---|---|---|
| TransferPull, TransferWithTokenRefresh | 12 | The transfer starts, then the tests call the Tractus-X EDR API (`/v3/edrs`): 404 |
| TransferPush | 5 | 4 terminated, probably because the test participants have no push data plane (cause not checked). 1 needs in-process access |
| NegotiateEdr, RetireAgreement | 3 | EDR and retirement APIs of Tractus-X EDC do not exist on the image: 404 |
| DataFlowApi, EdrCacheApi | 13 | Need in-process access to stores, or the missing APIs |

Two of these tests report success only because they expect a 404 and the API does not exist (`retireAgreement_shouldFail_whenAgreementDoesNotExist`,
`refreshEdr_whenNotFound`). They are not counted as passed.

## Not judged

- BusinessPartnerEvent (3): the harness does not deliver callbacks. DelegatedAuth (1): its Keycloak container did not start.
- Not run: discovery, DCP and DSP TCK, dcp-tests, token refresh of the data plane, Kafka and cloud transfers.

## How the tests ran

The test bodies are unchanged. `harness.patch` (against `53862d1c`) replaces the embedded test runtime with an HTTP adapter
in front of the running image. The adapter translates:

- the Management API path from v4 to v5 per participant context, with an OAuth2 token
- `protocol` to `profile`
- `@context` as a string to a list, and expanded names (`https://w3id.org/edc/v0.0.1/ns/…`) to short ones, because v5 accepts only these
- offers in contract requests to their compact form
- `/v3/business-partner-groups` to partners and partner groups. Partners are found by DID, not by BPN
- direct writes to the policy and contract definition stores to SQL

So these tests prove the behaviour, not that a v3 or v4 client works unchanged. Each test module had its own pair of
participants, onboarded with `plain.sh` changed as in `onboarding.diff`, on a separate copy of the stack.
