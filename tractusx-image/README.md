# The thin Tractus-X control plane image

The unmodified upstream image `ghcr.io/eclipse-edc/controlplane:1.0.0` plus the extensions Tractus-X still needs as code.
The [Tractus-X profile](../tractusx-profile/README.md) stays the same. This is a local proof of concept and a proposal
(item 25 of the [contribution plan](../CONTRIBUTION-PLAN.md)): which extensions belong into such an image is the
maintainers' decision, and the image is not published.

```bash
./tractusx-image/build.sh                                      # builds tx-edc10/controlplane:1.0.0
PLAIN_IMAGE=tx-edc10/controlplane:1.0.0 ./plain.sh up          # runs the participant "plain" on it
```

## How it is built

[Dockerfile](Dockerfile): one layer on the upstream image, with the extension jars in `/app/extensions`. The start command
puts them on the class path next to the upstream jar. Nothing in the upstream image is replaced, so an update to a new EDC
release is a new `FROM` line, a rebuild of the extensions and the tests.

The alternative is an own launcher built from the upstream BOM. It is needed once an extension has to replace or remove
an upstream module. The extension below doesn't.

## What is in it

One extension, [`contract-definition-policies`](../runtimes/contract-definition-policies), after the extension of the same
name in Tractus-X EDC (`53862d1c`), with the same rules and messages:

- The access policy of a contract definition has the action `access`, the contract policy the action `use`.
- A policy that a contract definition references can't switch between the two.

A JSON schema can't check this, because it needs other stored objects. The original can't be taken over unchanged:

| | Tractus-X EDC (EDC 0.18.2) | EDC 1.0.0 |
|---|---|---|
| Where the check runs | validator on the `JsonObjectValidatorRegistry`, sees the request body | Jersey interceptor on the two v5 controllers, sees the body and the path |
| Policy lookup | `findById(id)` | `findById(participantContextId, id)`: a policy belongs to a participant context |
| Who may trigger it | the single participant | only a caller with access to the participant, so the check reveals nothing to others |
| Update without `@id` in the body | not checked | checked, with the id from the path |

It covers Management API v5, the only one in the upstream image. Contract definitions that already exist are not checked
until they are updated.

## Results, 25 December 2026

| Check | Upstream image | Thin image |
|---|---|---|
| Control plane end-to-end tests of Tractus-X EDC ([details](../tractusx-profile/e2e/RESULTS.md)) | 50 of 58 | **53 of 58** |
| Policy cases, gate (`plain-e2e.sh`), `e2e.sh` | 45 / 45, 14 / 14, 18 / 18 | 45 / 45, 14 / 14, 18 / 18 |

Both images ran the end-to-end tests one after the other in the same setup. The three tests that differ are those of this
extension. The second row for the upstream image comes from an earlier run on the same day.

## Not in it

Presentation cache, connector discovery and DID self-registration: open until the maintainers say what Catena-X requires.
The data plane (item 29) is a separate runtime.
