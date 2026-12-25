# IssuerService retries a failed claims mapping for about six hours before it rejects the request

## Describe the Bug

If a mapping with `required: true` finds no value in the attested claims, the credential can't be generated ("Failed to
apply mapping definition"). The claims are stored with the issuance process and don't change, so every retry fails the
same way. `IssuanceProcessManagerImpl.generateCredential` still returns `ERROR_RETRY`, and the process uses up the whole
`send.retry.limit`: 80 retries, about six hours with the default delays. Only then is the holder told.

### Expected Behavior

The issuance process is rejected at the first failed mapping, and the holder's request ends right away.

### Observed Behavior

The issuance process stays `APPROVED` and the holder's request stays `REQUESTED` while the issuer retries:

```
IssuanceProcess: ID ba244f0b-…. Attempt #0 failed to Record Credentials. Cause: Failed to apply mapping definition
Entity ba244f0b-… IssuanceProcess retry #1 of 80.
```

After the last retry the rejection works as intended. I checked that with `edc.issuer.issuance.send.retry.limit=3`: the
process goes to `REJECTING` and `ERRORED`, and the holder's request to `ERROR`.

| Row in the attestation table | `required` of the database attestation | Result |
|---|---|---|
| complete | `true` | credential issued |
| none | `true` | refused at once |
| there, but the column of a required mapping is empty | `true` | retried until the limit |
| none | `false` (default) | retried until the limit |

So `required: true` on the attestation helps if the whole row is missing, but not if a single value is.

## Steps to Reproduce

1. Database attestation with `"required": true` and the columns `holder_id` and `bpn`; `bpn` may be null in the table.
2. Credential definition with this attestation and the mapping
   `{"input": "bpn", "output": "credentialSubject.bpn", "required": true}`.
3. Register a holder and add its row with `bpn` = null.
4. Let the holder's IdentityHub request the credential (`POST /v1/participants/<holder>/credentials/request`).
5. `POST /v1/participants/<issuer>/issuanceprocesses/query`: the process is `APPROVED`, with `"bpn": null` in its claims.
   The holder's request stays `REQUESTED`.

## Context Information

- IdentityHub and IssuerService 1.0.0 (`identityhub-bom`, `issuerservice-bom`, SQL stores), Docker Compose. The code of
  `main` (a0475fe7) is the same here.
- Java 21 (Temurin), macOS

## Possible Implementation

- Return a fatal error instead of `ERROR_RETRY` if the mapping fails, so that the process goes to `REJECTING` at once.
  Failures that can pass, such as signing, keep the retry.
- Or apply the mappings before the process is created, and refuse the request like a failed attestation.
