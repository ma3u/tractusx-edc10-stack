# Issuer admin API can't address a holder whose id contains `%3A`

## Describe the Bug

A holder can be created with any `holderId`. If the id contains `%3A`, as every `did:web` DID with a port does
(`did:web:identityhub%3A7083:repro`), `GET`, `PATCH` and `DELETE` can't find the holder any more. It can't be deleted
through the API.

### Expected Behavior

`GET`, `PATCH` and `DELETE /v1/participants/{participantContextId}/holders/{holderId}` find the holder if the id is
URL-encoded in the path, and the `Location` header of the create response can be used.

### Observed Behavior

| Id in the path | Response |
|---|---|
| as it is: `did:web:identityhub%3A7083:repro` | 404 `Object of type Holder with ID=did:web:identityhub:7083:repro was not found` |
| URL-encoded: `did%3Aweb%3Aidentityhub%253A7083%3Arepro` | 400 `Ambiguous URI path encoding` (from Jetty, before the API is reached) |

- The `Location` header of the 201 response contains the id unencoded, so a `GET` on it returns 404.
- `POST …/holders/query` still lists the holder, and `PUT …/holders` can update it, because the id is in the body.
- Ids without `%` work: `did:web:example.com:ctl` can be read and deleted, encoded or not.

## Steps to Reproduce

1. `POST /v1/participants/issuer/holders` with
   `{"holderId": "did:web:identityhub%3A7083:repro", "did": "did:web:identityhub%3A7083:repro", "name": "repro", "properties": {}}` → 201
2. `GET /v1/participants/issuer/holders/did:web:identityhub%3A7083:repro` → 404
3. `DELETE /v1/participants/issuer/holders/did:web:identityhub%3A7083:repro` → 404
4. `DELETE /v1/participants/issuer/holders/did%3Aweb%3Aidentityhub%253A7083%3Arepro` → 400

## Context Information

- IssuerService 1.0.0, Docker Compose. The code of `main` (a0475fe7) is the same here.
- Java 21 (Temurin), macOS
- Similar, for the DID endpoint and the token check: #1296 and #1297 (both closed)

## Possible Implementation

- Allow an encoded `%` (`%25`) in the path of the admin API, and encode the id in the `Location` header.
- Or refuse a `holderId` that the API can't address later, when the holder is created.

Workaround: a holder id that is not the DID.
