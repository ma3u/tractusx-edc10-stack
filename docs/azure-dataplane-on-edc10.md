# Azure Blob Storage and ADLS Gen2 on EDC 1.0

`runtimes/azure-dataplane` is a data plane for Azure Storage on Eclipse EDC 1.0. It speaks
[Data Plane Signaling](https://github.com/eclipse-dataplane-signaling/dataplane-signaling) (DPS) with the control
plane and is built on the [Eclipse Dataplane Core Java SDK](https://github.com/eclipse-dataplane-core/dataplane-sdk-java)
1.4.0 inside an EDC 1.0 boot runtime. In the local stack, Azurite is the storage account of both sides.

```bash
./stack.sh up          # starts azurite, azure-dataplane-provider, azure-dataplane-consumer and registers them
./azure-e2e.sh         # push and pull, Blob and ADLS Gen2, between provider and consumer (24 checks)
(cd runtimes && ./gradlew :azure-dataplane:test)   # unit and Azurite tests (13)
```

## Why a separate DPS service

EDC 1.0 changed how data planes work:

- The Connector 1.0.0 has **no data plane framework**: the `data-plane-*` artifacts end at 0.18.2.
- The connector only contains the **control-plane side of DPS** (`data-protocols/data-plane-signaling`).
- Data planes are **separate services** that implement the DPS API. The Eclipse Dataplane Core project provides SDKs
  for Java, Go, Rust and .NET to build them. siglet is built on the Rust SDK.
- The Minimum Viable Dataspace builds its 1.0 data plane the same way as this module: an EDC boot runtime with the
  Java SDK (`launchers/dataplane`).

So the former Technology-Azure *data plane* extensions (`data-plane-azure-storage`) have no successor in 1.0. Their
job moves into a DPS data plane like this one. The **Key Vault** extension (`vault-azure`) is still an EDC extension;
its build fix for 1.0.0 is on the local branch `fix/edc-1.0-module-consolidation` of `eclipse-edc/Technology-Azure`.

## Transfer types

| Transfer type | Endpoint type | Endpoint |
|---|---|---|
| `AzureStorage-PUSH`, `AzureStorage-PULL` | `AzureStorage` | Blob URL: `https://<account>.blob.core.windows.net/<container>/<path>` |
| `AzureDataLake-PUSH`, `AzureDataLake-PULL` | `AzureDataLake` | ADLS Gen2 URL: `https://<account>.dfs.core.windows.net/<filesystem>/<path>` |

Both endpoint types move data through the Blob API, which ADLS Gen2 accounts (hierarchical namespace) also serve
(multi-protocol access). Sovereign clouds and path-style URLs (Azurite: `http://azurite:10000/<account>/<container>`)
work too.

The data address follows the DPS http profile. The SAS token is in the endpoint properties:

```json
{
  "endpointType": "AzureStorage",
  "endpoint": "https://acme.blob.core.windows.net/parts/bom",
  "endpointProperties": [
    {"name": "authorization", "value": "sv=…&sig=…"},
    {"name": "authType", "value": "sas"},
    {"name": "pathType", "value": "directory"}
  ]
}
```

No Azure endpoint type exists in the DPS
[endpoint type registry](https://github.com/eclipse-dataplane-signaling/endpoint-type-registry) yet. These two
definitions could be proposed there.

## Flow

```mermaid
sequenceDiagram
    participant CC as Consumer control plane
    participant CD as Consumer Azure data plane
    participant PC as Provider control plane
    participant PD as Provider Azure data plane
    participant S as Azure Storage

    Note over CC,PD: PUSH (AzureStorage-PUSH / AzureDataLake-PUSH)
    CC->>CD: prepare (dataplaneMetadata: container/path or endpoint)
    CD->>S: create container if needed, write SAS (c/w/a)
    CD-->>CC: destination data address + write SAS
    CC->>PC: DSP TransferRequest (destination)
    PC->>PD: start (datasetId)
    PD->>S: copy blobs to the destination with the write SAS
    PD-->>PC: completed
    PC-->>CC: DSP TransferCompletion

    Note over CC,PD: PULL (AzureStorage-PULL / AzureDataLake-PULL)
    CC->>PC: DSP TransferRequest
    PC->>PD: start (datasetId)
    PD-->>PC: source data address + read SAS (r, or r/l for a folder)
    PC-->>CC: DSP TransferStart (data address)
    CC->>CD: started (data address)
    CD->>S: copy into its destination with the read SAS (if it has one)
    CD-->>CC: completed
```

- The EDC control plane sends only the **dataset id** (the asset id) and the transfer request's `dataplaneMetadata`
  properties, never a source address. The provider data plane therefore keeps its own **dataset registry**: dataset
  id → storage location.
- The consumer names the destination in the transfer request's `dataplaneMetadata.properties`:
  `endpoint` (+ `endpointType`, `authorization` for a SAS of its own), or `container`/`path` below the consumer data
  plane's default destination. An empty `endpoint` on a pull means "no copy": the consumer keeps the read SAS.
- SAS tokens are scoped: a **pull** gets a read-only SAS, for a file (blob SAS), for a folder (ADLS directory SAS on a
  hierarchical namespace, otherwise a container SAS with read and list). A **push** destination gets a write-only
  container SAS (create, write, add), so the provider can neither read nor list the consumer's container. Validity:
  `tx.dataplane.azure.sas.validity` (default 1 hour; the local stack uses 15 minutes).
- Copies stream (no temporary files) and keep the content headers. Folder markers of ADLS Gen2 are skipped.
- Errors the control plane should not retry are 4xx: unknown dataset → 404, bad input → 400. The transfer is then
  terminated at once.

## Datasets (provider)

```bash
curl -X PUT http://localhost:19184/admin/datasets/my-asset -H 'x-api-key: password' -H 'content-type: application/json' \
  -d '{"endpointType":"AzureStorage","endpoint":"http://azurite:10000/devstoreaccount1/provider-data/parts"}'
```

`GET /admin/datasets`, `GET`/`DELETE /admin/datasets/<id>`. A location with a SAS is refused: the data plane signs
its own tokens. Datasets can also come from a JSON file (`tx.dataplane.azure.datasets.file`). The asset of the same id
announces the transfer types in its `dataplaneMetadata.profiles`.

## Settings

| Setting | Default | |
|---|---|---|
| `tx.dataplane.azure.id` | `azure-dataplane` | data plane id |
| `tx.dataplane.azure.controlplane.url` | | signaling endpoint of the control plane; registers it on start |
| `tx.dataplane.azure.signaling.auth` | | `none`: accept signaling calls without an `Authorization` header (local stacks only) |
| `tx.dataplane.azure.datasets.api.key` | | enables the dataset API |
| `tx.dataplane.azure.datasets.file` | | datasets as JSON |
| `tx.dataplane.azure.destination.endpoint`, `.endpointType` | | default destination of the consumer |
| `tx.dataplane.azure.account.key.alias` | `%s-key1` | vault alias of an account key (`%s` = account) |
| `tx.dataplane.azure.sas.validity` | `PT1H` | SAS validity |
| `tx.dataplane.azure.threads` | `4` | parallel copies |
| `web.http.signaling.port` / `.path` | `8083` / `/api/signaling` | DPS API |
| `web.http.datasets.port` / `.path` | `8084` / `/admin` | dataset API |

Credentials, in this order: the SAS of a data address; the account key from the vault (HashiCorp:
`edc.feature.vault=hashicorp`); otherwise `DefaultAzureCredential` (managed identity, workload identity, Azure CLI)
with a user delegation key for the SAS.

## Not ready for production yet

- **Control plane ↔ data plane authentication.** EDC 1.0 sends no `Authorization` header to a data plane registered
  without an authorization profile, while the Dataplane SDK 1.4.0 refuses calls without one. The local stack therefore
  runs with `tx.dataplane.azure.signaling.auth=none`. In production: OAuth2 (`data-plane-signaling-oauth2`) and the
  SDK's `Oauth2ClientCredentialsAuthorization`. The SDK itself is "not production-ready" according to its README.
- **Dataset registry** in memory (and the JSON file); it needs a store.
- **ADLS Gen2 with hierarchical namespace** is untested: Azurite emulates no dfs endpoint. The directory SAS path needs a
  test against a real storage account.
- **EDR of an Azure pull:** the consumer stores the EDR (with the SAS), but `/v4/edrs/<id>/dataaddress` of the
  Tractus-X 1.0 fork asks siglet for the access token of every transfer (`SigletTokenClient`) and answers 404 for an
  Azure flow. The fork should return a stored EDR that already carries its credential.
