# Briefing for the Connector weekly, January 2027

Draft, 25 Dec 2026, not sent. One page to talk through: what runs, what is missing, what I need from the circle.
Background: [discussion #3217](https://github.com/eclipse-tractusx/tractusx-edc/discussions/3217).

## What runs

The Tractus-X profile on the unmodified upstream image `ghcr.io/eclipse-edc/controlplane:1.0.0`, tested with the Java
end-to-end tests of Tractus-X EDC (`main` at `53862d1c`, based on EDC 0.18.2):

- **50 of 58** control plane tests pass with configuration alone, **53 of 58** with one extension in a
  [thin image](../tractusx-image/README.md).
- An adapter translates the tests to Management API v5. They prove the behaviour, not that v3 or v4 clients work
  unchanged. Details: [RESULTS.md](../tractusx-profile/e2e/RESULTS.md).

## What is missing

| Gap | Tests | What it needs |
|---|---|---|
| Data plane, EDR and token refresh | 33, not among the 58 | the data plane on EDC 1.0, see below |
| Kind of policy in contract definitions | 3 | an extension; done in the thin image |
| Expired policies while a transfer runs | 2 | a decision on the policy monitor interval (default: one hour) |
| Stored policies in the legacy namespace | 1 | a migration step for old databases |
| Error text for a missing asset selector | 2 | refused correctly; adapt the tests, or keep the old text |
| Presentation cache, connector discovery, DID self-registration | not run | a decision on what Catena-X needs |

## The data plane in numbers

EDC 1.0.0 no longer has the data plane framework. Compared on Maven Central, 25 Dec:

- **16 data plane modules of EDC 0.18.2 have no 1.0.0 version:** 120 Java files, about 10,000 lines with comments. This is
  the upper limit for "take over the code" ([#2841](https://github.com/eclipse-tractusx/tractusx-edc/issues/2841)).
- **Two parts are already in Tractus-X EDC:** `data-plane-http` and `legacy-data-plane-signaling`, both under
  `edc-extensions`.
- **44 source files in 13 modules of Tractus-X EDC** import data plane classes of EDC. 15 of them are in `data-plane-http`.
- **S3 and Azure Blob** have no 1.0.0 release of their data plane modules either.
- **Something changes in the protocol, too:** in the new signaling, the start message no longer carries the source data
  address. The data plane has to find the backend itself.

The modules are listed in the [appendix](#appendix-data-plane-modules-without-a-100-version).

## What I'd like to agree on

1. **Data plane:** is "#2841, then #2863" still the plan, and who works on it?
2. **Extensions:** which of the presentation cache, connector discovery and DID self-registration does Catena-X need?
3. **Decision record:** may I open a pull request with the [draft](decision-record-edc-1.0.md)?
4. **Review:** who can review, and how much per week is realistic?

## What I offer

- the profile, the thin image and the test adapter as a contribution, in small pull requests;
- experience with the new signaling: a small data plane for Azure Storage, tested against EDC 1.0.0;
- help with the data plane; where and how much is to be agreed.

## Appendix: data plane modules without a 1.0.0 version

| Module (`org.eclipse.edc`, 0.18.2) | Files | Lines |
|---|---|---|
| `data-plane-spi` | 39 | 2560 |
| `data-plane-core` | 11 | 1582 |
| `data-plane-http` | 15 | 1132 |
| `data-plane-selector-spi` | 11 | 739 |
| `data-plane-signaling-transform` | 10 | 643 |
| `data-plane-store-sql` | 6 | 514 |
| `data-plane-signaling-api` | 4 | 513 |
| `data-plane-iam` | 5 | 499 |
| `data-plane-http-spi` | 4 | 466 |
| `accesstokendata-store-sql` | 6 | 442 |
| `data-plane-util` | 2 | 254 |
| `data-plane-http-oauth2-core` | 3 | 242 |
| `data-plane-selector-client` | 2 | 242 |
| `data-plane-self-registration` | 1 | 139 |
| `data-address-http-data-spi` | 1 | 34 |
| `data-plane-http-oauth2` | 0 | 0 |
| **Total** | **120** | **10,001** |

Counted from the source jars of the dependencies of `dataplane-base-bom` and `dataplane-feature-sql-bom`, plus the modules
Tractus-X EDC names in its version catalogue.
