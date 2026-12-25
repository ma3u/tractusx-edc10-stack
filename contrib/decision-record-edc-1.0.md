<!-- DRAFT, 25 Dec 2026, not posted. For eclipse-tractusx/tractusx-edc:
     docs/development/decision-records/<date>-edc-1.0-profile/README.md
     Only after the contributor circle has agreed on the direction. -->

# Eclipse EDC 1.0: Tractus-X profile instead of an own control plane

## Decision

With Eclipse EDC 1.0, Tractus-X EDC will no longer maintain its own version of the control plane. The Catena-X settings
and policies become configuration, the **Tractus-X profile**, for the upstream control plane. Features that still need
code are extensions in a thin Tractus-X image on the same upstream control plane.

The switch happens only when both conditions hold:

1. A Tractus-X data plane runs on EDC 1.0 ([#2841](https://github.com/eclipse-tractusx/tractusx-edc/issues/2841), then
   [#2863](https://github.com/eclipse-tractusx/tractusx-edc/issues/2863)).
2. The end-to-end tests in `edc-tests/e2e` pass with the profile, transfer, EDR and token refresh included.

There is no target date.

## Rationale

EDC 1.0.0 offers as configuration what Tractus-X EDC implements in code today: dataspace profiles, DCP scopes, policies
as CEL expressions, and additional JSON schemas for the Management API. Every extension that is replaced by configuration
is one less to adapt at each upstream release.

A proof of concept runs the profile on the unmodified image `ghcr.io/eclipse-edc/controlplane:1.0.0`, tested with the
end-to-end tests of this repository (`53862d1c`). The test bodies are unchanged; an adapter translates the requests to
Management API v5.

| Control plane tests that can be judged: 58 | Passed |
|---|---|
| Upstream image with the profile | 50 |
| The same, with one extension (thin image) | 53 |

## Approach

### What becomes configuration

| Today in Tractus-X EDC | With the profile |
|---|---|
| Policy functions for the Catena-X left operands | 28 CEL expressions, loaded from configuration |
| JSON schemas for Catena-X policies | the same schemas, unchanged, loaded from configuration |
| Trusted issuer, DCP scopes, JSON-LD contexts, DSP profile | profile settings |
| BPN groups | partners and partner groups, seeded per participant |

### What stays code

| Feature | State |
|---|---|
| Kind of policy in contract definitions (`access` / `use`) | rebuilt for EDC 1.0.0 as an extension in the proof of concept |
| [Verifiable presentation cache](../2025-12-11-verifiable-presentation-caching/README.md) | not ported; upstream plans none |
| [DID service registration](../2025-11-27-did-service-registration/README.md) | not ported |
| [Connector discovery](../2026-01-06_service_retrieval_from_did_document/README.md) | not ported; upstream plans no custom DID lookup |

Which of these Catena-X needs on EDC 1.0 is to be decided here: *open*.

### Order

1. Data plane on EDC 1.0.
2. Extensions for the thin image.
3. Profile and image in this repository, or in one of their own: *open*.
4. End-to-end tests on Management API v5, without the adapter.
5. Migration guide in `docs/migration`, then the switch.

## Further considerations

**Breaking changes for operators.** Management API v3 and the EDR API under `/v3/edrs` don't exist in EDC 1.0. Policies in
configuration replace policy extensions. DSP 0.8 is already removed on `main`
([#2840](https://github.com/eclipse-tractusx/tractusx-edc/issues/2840)).

**Other dataspaces.** A profile per dataspace continues the split into core and dataspace-specific parts decided in
[Multi Data Space Support](../2026-01-07_multi-dataspace-support/README.md), with configuration instead of runtimes.

**Alternatives.**

- *Move the current control plane extensions to EDC 1.0.* Works, as my fork shows, but keeps all of them in maintenance.
- *Stay on EDC 0.18.* No migration effort now, but the gap to upstream grows with every
  release. How long upstream still fixes 0.x is *open*.

**Known gaps.** Policies stored in the legacy namespace `https://w3id.org/catenax/policy/` need a migration step before
the switch. The policy monitor checks once per hour by default; the interval for production has to be chosen.
