# IssuerService approves a credential request without attested claims and retries it for hours

## Describe the Bug

When the attestation of a credential request finds no claims for the holder, the IssuerService still approves the
issuance process. Building the credential then fails ("Failed to apply mapping definition", because the credential
definition's required mappings have no input). The failure is treated as transient and retried with the
`send.retry.limit` budget (80 retries, about six hours, since #1137). The holder is never told: its credential request
stays `REQUESTED` the whole time.

### Expected Behavior

A request whose attestation yields nothing for a required mapping is rejected right away, through the rejection path of
#1161. The issuance process ends in an error state, and the holder's request ends as rejected.

### Observed Behavior

The issuance process is `APPROVED` with `"claims": {}` and stays `APPROVED`. The log repeats every retry:

```
IssuanceProcess: ID c3c3b0ab-…. Attempt #2 failed to Record Credentials. Cause: Failed to apply mapping definition
Entity c3c3b0ab-… IssuanceProcess retry #1 of 80.
```

After almost two hours the process was at retry 21 of 80. The holder's request (`GET /v1/participants/<holder>/credentials/request/<id>`) stays `REQUESTED`.

## Steps to Reproduce

1. IssuerService with a database attestation (`custom_attestation_claims`) and a credential definition for
   `MembershipCredential` whose mappings `holder_identifier` and `member_of` are `required: true`.
2. Register a holder (`POST /v1/participants/issuer/holders`) **without** adding a row for it to the attestation table.
3. Let the holder's IdentityHub request the credential:
   `POST /v1/participants/<holder>/credentials/request` with `{"issuerDid": "<issuer DID>", "credentials": [{"format": "VC2_0_JOSE", "type": "MembershipCredential", "id": "membership-credential"}]}`.
4. `POST /v1/participants/issuer/issuanceprocesses/query`: the process is `APPROVED` with empty claims.
5. The holder's request stays `REQUESTED`; the issuer log shows the retries above.

A runnable version is folder `02-Onboard`, requests 06–08, of the Bruno collection
https://github.com/ma3u/tractusx-edc10-onboarding.

## Context Information

- IdentityHub and IssuerService 1.0.0-RC8 (`identityhub-bom`, `issuerservice-bom`, SQL stores), Docker Compose
- Java 21 (Temurin), macOS

## Possible Implementation

- Treat an empty attestation result for a required mapping as a rejection, before the process is approved.
- Or: treat "Failed to apply mapping definition" as a fatal error, not a retryable one, and send the rejection to the holder.
