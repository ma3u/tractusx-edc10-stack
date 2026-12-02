# Issuer admin API cannot read or delete a holder whose id contains `%3A`

## Describe the Bug

A holder can be created with any `holderId`. If the id contains `%3A`, as every `did:web` DID with a port does
(`did:web:identityhub%3A7083:dave`), the holder can no longer be read or deleted through the admin API.

### Expected Behavior

`GET` and `DELETE /v1/participants/{participantContextId}/holders/{holderId}` find the holder when the id is
URL-encoded in the path.

### Observed Behavior

- With the id as it is (`…/holders/did:web:identityhub%3A7083:repro`), the server decodes `%3A` to `:` and looks up
  `did:web:identityhub:7083:repro`: 404 `Object of type Holder with ID=did:web:identityhub:7083:repro was not found`.
- With the id fully encoded (`…/holders/did%3Aweb%3Aidentityhub%253A7083%3Arepro`): 400 with an empty body.
- `POST …/holders/query` still lists the holder.

## Steps to Reproduce

1. `POST /v1/participants/issuer/holders` with
   `{"holderId": "did:web:identityhub%3A7083:repro", "did": "did:web:identityhub%3A7083:repro", "name": "repro", "properties": {}}` → 201
2. `GET /v1/participants/issuer/holders/did:web:identityhub%3A7083:repro` → 404
3. `DELETE /v1/participants/issuer/holders/did%3Aweb%3Aidentityhub%253A7083%3Arepro` → 400

## Context Information

- IssuerService 1.0.0-RC8, Docker Compose
- Java 21 (Temurin), macOS

## Possible Implementation

Either allow encoded `%` (`%25`) in the path of the admin API, or reject a `holderId` that the API cannot address
later, when the holder is created. A workaround is a holder id that is not the DID.
