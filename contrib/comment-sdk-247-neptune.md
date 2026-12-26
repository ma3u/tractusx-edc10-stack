<!-- DRAFT, 26 Dec 2026, not posted. Comment on eclipse-tractusx/tractusx-sdk#247
     "Adapt new management API V4 from EDC 0.13.0 `neptune`" -->

I have a working `neptune` dialect for Management API v4 and would like to contribute it. First I'd like to agree on the scope.

**What it does.** Controllers, models and services for `/v4` next to `jupiter` and `saturn`, picked up by the existing factories. Request bodies follow the JSON schemas of the v4 API, including the Catena-X policy schemas. `jupiter` and `saturn` behave as before. It has unit tests, a changelog entry and documentation.

**Where it runs.** I wrote it for Tractus-X EDC on Eclipse EDC 1.0. On 26 December I also ran it against the official `edc-runtime-memory` images:

| | Tractus-X EDC 0.13.0 (EDC 0.17.0) | Tractus-X EDC `main`, 53862d1c (EDC 0.18.2) |
|---|---|---|
| Create, query and delete assets, policies and contract definitions | ok | ok |
| Query negotiations and transfers | ok | ok |
| EDRs, connector discovery, agreement retirement | no `/v4` path, only `/v3` | no `/v4` path, only `/v3` |

Not tested on these two: a negotiation and a transfer with a partner. On EDC 1.0 both run.

**Questions**

1. Is this the scope you have in mind? The issue mentions tenants. In Eclipse EDC, the API per participant is `/v5`; the dialect covers `/v4` for one participant.
2. For EDRs, connector discovery and retirement on Tractus-X EDC 0.13 and `main`, `neptune` would have to use the `/v3` paths. Eclipse EDC 1.0 has no `/v3`, and no EDR API at all. Do you want one `neptune` that works with today's Tractus-X EDC, and EDC 1.0 later as a separate step? That would be my suggestion.
3. Which version line should get it: `main` only, or 0.8.x as well?

If this fits, I'll split it into small pull requests. The contribution is from Sopra Steria under Apache 2.0.

I prepared this with AI assistance and verified it locally.
