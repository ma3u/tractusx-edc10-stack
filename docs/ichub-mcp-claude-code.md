# Ask the local Industry Core Hub from Claude Code (MCP)

The Industry Core Hub (ICHub) backend has an **MCP add-on**: an MCP server inside the backend that offers ICHub's
functions as 19 tools to an AI client (Claude Code, Claude Desktop, Cursor, VS Code with Copilot). On this stack it runs
at

```
http://127.0.0.1:19800/addons/mcp-addon/mcp      (streamable HTTP, no authentication locally)
```

With it you can ask in plain language, for example *"Who are my dataspace partners in IC-Hub?"*, and the client calls
the tool `list_known_partners` of Bob's ICHub. This guide connects Claude Code to it.

## 1. Start the stack with ICHub

```bash
./stack.sh up      # connectors, IdentityHub, IssuerService, BDRS, DTR (about 1 minute)
./ichub.sh up      # ICHub backend on localhost:19800, frontend on localhost:19300
./cx0126.sh        # optional: seeds part types, so the catalog tools have something to show
```

Check that the MCP endpoint answers, without any AI client:

```bash
./ichub-mcp.sh tools
```

```
IC-Hub MCP Addon 3.2.4
19 tools, 10 read-only
  read   list_known_partners          List all business partners registered in this IC-Hub instance.
  read   get_session_summary          Return what this MCP session currently knows from prior tool calls.
  read   get_connector_info           Tell which participant and which EDC connectors this IC-Hub stands for.
  read   list_partner_twins           Discover digital twin shells registered in a partner's DTR.
  read   get_twin_details             Fetch the full AAS shell descriptor for a specific digital twin.
  read   list_twin_submodels          List all submodels attached to a digital twin (metadata only, no data fetched).
  read   fetch_submodel               Fetch the data payload of a specific submodel from a partner's twin.
  read   fetch_partner_dpp            Fetch the Digital Product Passport from a partner's digital twin.
  read   list_my_catalog_parts        List catalog parts registered in this IC-Hub instance.
  read   fetch_dpp                    Fetch Digital Product Passports (DPPs) from this IC-Hub instance.
  write  create_catalog_part          Register a new catalog part in this IC-Hub instance.
  write  update_catalog_part          Update an existing catalog part in this IC-Hub instance.
  write  create_serialized_part       Register a single serialized part instance in this IC-Hub instance.
  write  share_catalog_part           Share a catalog part with a business partner.
  write  register_business_partner    Register a new business partner in this IC-Hub instance.
  write  create_catalog_part_twin     Create a digital twin for a catalog part in the Digital Twin Registry.
  write  create_serialized_part_twin  Create a digital twin for a serialized part instance.
  write  attach_twin_aspect           Add a submodel aspect to an existing digital twin.
  write  share_dpp                    Share a Digital Product Passport with a business partner.
```

`./ichub-mcp.sh call <tool> [json-arguments]` calls one tool the way Claude Code will:

```bash
./ichub-mcp.sh call list_known_partners
./ichub-mcp.sh call list_my_catalog_parts
```

```json
[ { "bpnl": "BPNL000000000002", "name": "Alice" } ]
[ { "catalog_part_id": "BPNL000000000001::ICH-PART-09689", "manufacturer_id": "BPNL000000000001",
    "manufacturer_part_id": "ICH-PART-09689", "name": "Sensor housing 09689", "category": "Sensor",
    "bpns": null, "status": "shared" } ]
```

## 2. Look at the add-on in the ICHub frontend (optional)

The frontend (http://127.0.0.1:19300) explains the add-on. Open **KIT features** (the grid icon at the bottom left) and
go to the **MCP Addon** card:

![The MCP Addon card in ICHub's KIT features](screenshots/ichub-mcp-1-kit.jpg)

Open it and switch on the feature **MCP Tools**. An MCP icon appears in the left navigation:

![MCP Tools switched on; the MCP icon in the navigation](screenshots/ichub-mcp-2-feature-on.jpg)

The icon opens the add-on's own page: what it does, the tools, and the compatible clients. (The screenshots here are
from upstream's frontend, which lists 18 tools; `./ichub.sh up` now builds the frontend from the fork, which lists 19,
`get_connector_info` among them:)

![The fork's frontend lists get_connector_info](screenshots/ichub-mcp-6-fork-tool-table.jpg)

![The MCP add-on page in ICHub](screenshots/ichub-mcp-3-docs-page.jpg)

Under **Getting Started → Connect your client → Claude Code** it shows the command for an ICHub with authentication.
On this stack, authentication is off (see section 5), so you need neither the API key nor the header:

![The Claude Code instructions of the add-on page](screenshots/ichub-mcp-4-claude-code-tab.jpg)

The frontend switch only shows or hides that page. The MCP endpoint runs whenever the backend runs
(`addons.mcp_addon.enabled`, on by default).

## 3. Connect Claude Code

In the folder you start Claude Code from, either for this project only (writes `.mcp.json`, which you can commit and
share):

```bash
claude mcp add --transport http --scope project ichub-local http://127.0.0.1:19800/addons/mcp-addon/mcp
```

or just for yourself, in every folder:

```bash
claude mcp add --transport http --scope user ichub-local http://127.0.0.1:19800/addons/mcp-addon/mcp
```

The project variant writes this `.mcp.json`:

```json
{
  "mcpServers": {
    "ichub-local": {
      "type": "http",
      "url": "http://127.0.0.1:19800/addons/mcp-addon/mcp"
    }
  }
}
```

Claude Code does not trust a server from a project's `.mcp.json` by itself:

```bash
claude mcp get ichub-local
```

```
ichub-local:
  Scope: Project config (shared via .mcp.json)
  Status: ⏸ Pending approval (run `claude` to approve)
  Type: http
  URL: http://127.0.0.1:19800/addons/mcp-addon/mcp
```

Start a **new** Claude Code session in that folder (`claude`, or a new session in the Claude desktop app) and approve
`ichub-local` when it asks. Then `/mcp` shows it as connected with 19 tools. A session that was already running does
not load it.

## 4. Ask

A session on this stack. Asked about AAS items, Claude Code called `ichub-local` (`list_my_catalog_parts`) and
found Bob's shared catalog part (an excerpt of the terminal, rendered from its text; `[…]` marks lines left out):

![Claude Code calling ichub-local](screenshots/ichub-mcp-5-claude-code-session.png)

Prompts that work on the seeded stack:

| Ask | Tool Claude Code calls | Answer on this stack |
|---|---|---|
| Who are my dataspace partners in IC-Hub? | `list_known_partners` | Alice, `BPNL000000000002`, and Bob himself as *Bob (self)* |
| Which catalog parts do I have, and are they shared? | `list_my_catalog_parts` | Sensor housing 09689, category Sensor, shared (the number changes with every `./ichub-journey.sh` run) |
| Which company and which EDC version is this IC-Hub? | `get_connector_info` | `Bob (self): Tractus-X EDC 1.0 (neptune)`, consumer and provider on Management API v4 |
| Which digital twins does Alice offer me? | `list_partner_twins` (through Bob's consumer connector, the DTR and EDC 1.0) | Alice's shells |
| Show the submodels of that twin and fetch the part type information | `list_twin_submodels`, `fetch_submodel` | the aspect data, read over the dataspace |
| Create a catalog part "Brake caliper" in category Brakes | `create_catalog_part` | first a preview, see below |

Asked which company and EDC version the IC-Hub is, Claude Code called `get_connector_info` (again an excerpt of the
terminal, rendered from its text). This answer is from before `./ichub-journey.sh` registered Bob in his own ICHub,
so the name was empty and the BPNL identified him; now the answer names him *Bob (self)*:

![Claude Code calling get_connector_info](screenshots/ichub-mcp-7-get-connector-info.png)

Claude Code asks you before every tool call, unless you allow the tool (for example the read-only ones) in
`/permissions`.

**Write tools have a second safety step in ICHub itself.** With `addons.mcp_addon.require_confirmation_for_writes`
(on by default), the first call of a write tool only returns a preview and stages the action; it runs when the client
calls the tool again with the same arguments. In practice Claude shows you the preview and asks whether to go ahead.

## 5. Authentication

`./ichub.sh up` starts ICHub with `authorization.enabled: false` (see `industry-core/ichub/make_config.py`), so the
endpoint is open to anything on your machine, which is fine for a local test stack and nothing else. An ICHub with
authorization on accepts either:

- its **API key**: `claude mcp add --transport http ichub https://<ichub-host>/addons/mcp-addon/mcp --header "Authorization: Bearer <api-key>"`
  (`ICHUB_API_KEY=<api-key> ./ichub-mcp.sh tools` for the check script);
- or **Keycloak**: the add-on is then an OAuth proxy to Keycloak, and Claude Code opens the browser for the login (`/mcp` → *Authenticate*).

Newer ICHub builds call the add-on **MCP KIT**: path `/addons/mcp-kit/mcp` instead of `/addons/mcp-addon/mcp`, and 20
tools (two more read-only ones: `fetch_partner_catalog`, `fetch_partner_asset`). The check script works with both:

```bash
ICHUB_MCP_URL=https://<ichub-backend-host>/addons/mcp-kit/mcp ICHUB_API_KEY=<api-key> ./ichub-mcp.sh tools
```

## 6. A remote ICHub: the Community Days sandbox (Caesar)

At the Tractus-X Community Days 2026 (Stuttgart, 3 December) the Railway-X sandbox ran an ICHub with the MCP KIT for
the participant **Caesar** (`BPNL000000000065`). Ask the Caesar team for the API key; keep it out of `.mcp.json`:

```bash
claude mcp add --transport http --scope local caesar-ichub \
  https://caesar-ichub-backend.partner.sandbox.railway-x.de/addons/mcp-kit/mcp \
  --header "Authorization: Bearer <api-key>"
claude mcp get caesar-ichub      # Scope: Local config (private to you in this project), Status: ✔ Connected
```

`--scope local` stores the server and its key in your own `~/.claude.json`, for this project folder only, and needs no
approval (unlike a project server from `.mcp.json`). Start a new `claude` session to use it. The check script without
Claude Code:

```bash
ICHUB_MCP_URL=https://caesar-ichub-backend.partner.sandbox.railway-x.de/addons/mcp-kit/mcp ICHUB_API_KEY=<api-key> \
  ./ichub-mcp.sh call list_known_partners
```

What its read-only tools answered on 3 December 2026, 17:00 (no write tools were called):

| Tool | Result |
|---|---|
| `tools/list` | `IC-Hub MCP KIT 3.2.4`, 20 tools, 11 read-only |
| `list_known_partners` | Kleo Batteries GmbH `BPNL00000000015G`, Caesar (self) `BPNL000000000065`, Artemis `BPNL00000000043D`, HARTING Stiftung & Co. KG `BPNL000000000342`, Train Operator `BPNL00000000061Z`, Siemens Mobility `BPNL00000000071A`: the same six that GitHub Copilot in VS Code listed at the demo with the same server |
| `list_my_catalog_parts` | 2 shared parts: Rover-Part (`003-0203-2024`), Rover-Wheels (`12344411`) |
| `fetch_partner_catalog` Kleo, registry offers | one DigitalTwinRegistry offer (policy: DataExchangeGovernance 1.0, Membership active, purpose `cx.core.digitalTwinRegistry:1`) |
| `fetch_partner_catalog` HARTING | one DigitalTwinRegistry offer (`dt-registry`) from HARTING's own connector, same policy |
| `fetch_partner_catalog` Artemis | Artemis' connector answers **502**; `list_partner_twins` returns `[]` |
| `fetch_partner_catalog` Train Operator, Siemens Mobility | fails inside ICHub: `'NoneType' object has no attribute 'find_connector_by_bpn'` (no connector found for the BPN, and the tool crashes instead of saying so) |
| `list_partner_twins` Kleo | 1 twin, `Thermal_Requirement`, 4 submodels: SingleLevelBomAsPlanned 3.0.0, SingleLevelUsageAsPlanned 3.0.0, PartTypeInformation 1.0.0, Requirement 1.0.0 (read over the dataspace: catalog, negotiation, Kleo's DTR) |
| `fetch_submodel` Kleo, PartTypeInformation | `status: governance_not_found`, no data: Caesar's ICHub has no usage policy for that aspect, so it does not negotiate for it |

So discovery across the dataspace works from an AI client; reading aspect data needs the governance policies on the
consumer ICHub, and two partners need a connector entry (or a clearer error) on Caesar's side.

## 7. EDC 0.12 and EDC 1.0: one MCP server per ICHub

The MCP tools only call ICHub's own functions; ICHub talks to its own connectors through the
[Tractus-X SDK](https://github.com/eclipse-tractusx/tractusx-sdk), and the SDK speaks one *dialect* per connector:

| SDK dialect | Connector | Management API | Where |
|---|---|---|---|
| `jupiter` | Tractus-X EDC 0.8 to 0.10 | v3, DSP 0.8 | older deployments |
| `saturn` | Tractus-X EDC 0.11 and later | v3, DSP 2025-1 | the Railway-X sandbox (EDC 0.12), ICHub's default |
| `neptune` | Tractus-X EDC 1.0 | v4, DSP 2025-1 | this stack; branch `feat/edc-1.0-management-api-v4` of [ma3u/tractusx-sdk](https://github.com/ma3u/tractusx-sdk) |

So the MCP server handles both versions, each ICHub for its own connector. One AI client uses both at once:

![One AI client, two ICHub MCP servers on EDC 0.12 and EDC 1.0](uml/ichub-mcp-edc-versions.png)

(PlantUML source: [`uml/ichub-mcp-edc-versions.puml`](uml/ichub-mcp-edc-versions.puml); render with
`plantuml -tpng docs/uml/ichub-mcp-edc-versions.puml`.)

The two are separate dataspaces, not two versions of one: their issuers, BDRS and DIDs differ, and the local DIDs
(`did:web:identityhub%3A7083:…`) cannot be resolved from outside. The AI client can ask both, compare and combine the
answers; data does not flow between them.

**Should one ICHub serve several EDC versions over MCP? No.** What that could mean, and why it is not needed or not wanted:

- **Partners on another EDC version:** already works without ICHub knowing. Connectors agree on the protocol: Caesar's
  EDC 0.12 offers DSP `v0.8` and `2025-1` (its `/.well-known/dspace-version`), EDC 1.0 speaks `2025-1`, so a partner's
  version is the connectors' business, not ICHub's or the AI client's.
- **Moving one's own connector from 0.12 to 1.0:** already possible. ICHub configures its consumer and provider
  connectors separately (`consumer.connector.dataspace.version`, `provider.connector.dataspace.version`), for example
  the consumer on EDC 1.0 (`neptune`) while the provider stays on 0.12 (`saturn`). Not tested on this stack yet.
- **Several dataspaces in one ICHub** (Railway-X and the local stack): a participant is one BPN with its own
  credentials, registry, database and policies. One ICHub for several would make every tool call choose an identity,
  and the AI model would choose it: one wrong choice shares a part under the wrong company. MCP's own answer is
  composition: one server per participant, and the client connects to several (section 6 and the diagram).
- **An EDC version per tool call:** the connector's API is infrastructure; a model choosing it would only add ways to
  fail.

**Which ICHub is which: `get_connector_info`.** With several ICHubs connected, the AI client has to know which company
and which EDC version each MCP server stands for. The backend of this stack adds a read-only tool for that
(branch `feat/edc-1.0-local-stack` of [ma3u/industry-core-hub](https://github.com/ma3u/industry-core-hub), not upstream):
it reads ICHub's configuration and partner table, makes no dataspace call and never returns API keys.

```bash
./ichub-mcp.sh call get_connector_info
```

```json
{
  "participant": { "bpnl": "BPNL000000000001", "name": "Bob (self)" },
  "ichub_hostname": "http://ichub-backend:8000/v1",
  "mcp_path": "/addons/mcp-addon/mcp",
  "consumer_connector": { "sdk_dialect": "neptune", "edc": "Tractus-X EDC 1.0", "management_api": "v4",
    "dataspace_protocol": "DSP 2025-1", "management_url": "http://consumer:8081/management",
    "dsp_url": "http://consumer:8081/api/v1/dsp" },
  "provider_connector": { "sdk_dialect": "neptune", "edc": "Tractus-X EDC 1.0", "management_api": "v4",
    "dataspace_protocol": "DSP 2025-1", "management_url": "http://provider-gw:8080/management",
    "dsp_url": "http://provider-gw:8080/api/v1/dsp" },
  "summary": "Bob (self): Tractus-X EDC 1.0 (neptune)"
}
```

`name` comes from ICHub's partner table: `./ichub-journey.sh` registers Bob in his own ICHub as *Bob (self)*, the way
Caesar's ICHub lists *Caesar (self)*. Without that entry `name` is `null` and only the BPNL identifies the ICHub. During a
migration the two connectors can differ, and the summary says so: `consumer Tractus-X EDC 1.0 (neptune), provider
Tractus-X EDC 0.11 and later (0.x) (saturn)`. The URLs are the ones ICHub uses, so on this stack they are names inside
the compose network. Caesar's ICHub runs upstream's MCP KIT, which does not have the tool.

## 8. Troubleshooting

| What you see | Why, and what to do |
|---|---|
| `./ichub-mcp.sh`: *No MCP answer from …* | the ICHub backend is not running: `./ichub.sh up`, or `docker logs tractus-x-edc-1-0-ichub-backend-1` |
| `claude mcp get`: *Pending approval* | approve it in a **new** session (`claude`); it is not loaded into a session that was already running |
| `/mcp`: *failed* | the backend was down when the session started; start it, then *Reconnect* in `/mcp` |
| `list_partner_twins` or `fetch_submodel` fail | they go through the connectors: run `./ichub-journey.sh` (10 checks) to see which step fails |
| *It was not possible to get the edr* (ICHub log), after the stack ran for some hours | ICHub reuses EDRs whose tokens Alice's siglet can no longer renew: `./ichub.sh edrs-reset`, then ICHub negotiates new ones |
| claude.ai in the browser cannot use it | the web chat runs in the cloud and cannot reach `127.0.0.1`; use Claude Code or Claude Desktop on the same machine |
| *406 Not Acceptable* with your own curl | the endpoint speaks streamable HTTP: send `Accept: application/json, text/event-stream`, then the `mcp-session-id` from the `initialize` answer (as `ichub-mcp.sh` does) |

## How it works

```
Claude Code ──MCP (HTTP)──> ICHub backend :19800 /addons/mcp-addon/mcp
                              │  FastMCP server, the 19 tools call ICHub's own services
                              ├── ICHub database (partners, catalog parts, twins)
                              └── Bob's connectors (EDC 1.0, Management API v4) ──DSP──> Alice's connector, DTR, data
```

The add-on's code is in [eclipse-tractusx/industry-core-hub](https://github.com/eclipse-tractusx/industry-core-hub),
`ichub-backend/managers/addons_service/mcp_addon/` (server, tools, confirmation, audit).
