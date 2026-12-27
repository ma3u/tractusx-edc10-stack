# Database: from Tractus-X EDC 0.13.0 to Eclipse EDC 1.0.0

A proof of concept for the open point "the path for an existing 0.x database" in the
[contribution plan](../../CONTRIBUTION-PLAN.md#breaking-changes-for-members). Tested on 26 and 27 Dec 2026 with test data only.
Not for production.

## Result

- **There is no upgrade in place.** Eclipse EDC 1.0.0 ships one script that creates a new schema. On a database of
  Tractus-X EDC 0.13.0 the image `controlplane-migrations:1.0.0` stops with an error, with its default settings and with
  the Flyway baseline options. It changes no table of the connector in either case.
- **The data can be copied.** [tractusx-edc-0.13-to-edc-1.0.sql](tractusx-edc-0.13-to-edc-1.0.sql) copies it into the new
  schema, and the upstream image `controlplane:1.0.0` with the Tractus-X profile works with it: copied policies decide who
  sees which offer, and a new transfer on a copied agreement starts.

| Data | What happens |
|---|---|
| assets, contract definitions | copied, content unchanged |
| policy definitions, contract agreements | copied, ids unchanged. Operands with several values are rewritten, see below |
| retired agreements | the separate table of Tractus-X EDC becomes a field of the agreement |
| finished negotiations and transfers | copied as history |
| business partner groups | become partners and partner groups. The key changes from the BPN to the DID, so the script needs a list of BPNs and DIDs and stops if one is missing |
| running negotiations and transfers | not copied; they have to be started again |
| EDRs, access tokens, data plane state, policy monitor, leases | not copied; they belong to the old data plane |
| BPNs per agreement (`edc_contract_agreement_bpns`) | not copied; EDC 1.0 has no place for them |

## Operands with several values

Tractus-X EDC 0.13.0 stores a list such as two partner groups or two usage purposes as
`[{"@value": {"valueType": "STRING", "string": "a", ...}}, ...]`, EDC 1.0.0 as `["a", ...]`. EDC 1.0.0 with the Tractus-X
profile cannot evaluate the old form and refuses: the offer disappears for everybody, and transfers on such an agreement
are terminated. The script therefore rewrites these lists in policies, agreements and stored offers, and stops if it finds
a form it does not know. The first version (26 Dec) copied them unchanged; do not use it.

## Limits

- **Agreements made over DSP 0.8 will not work in 1.0.** They name the parties by BPN, and EDC 1.0.0 compares the DID of
  the partner with the agreement (`ContractValidationServiceImpl`). The script warns; they have to be negotiated again.
  This comes from reading the code, not from a test.
- **Not tested:** a migrated connector with a partner that still runs Tractus-X EDC 0.13.0 or the Tractus-X EDC 1.0 port. In
  the test both sides were migrated and ran the upstream image.
- A retired agreement is retired on the provider's side only, as in 0.13.0. The consumer learns it when the provider
  refuses the transfer.
- Older versions first upgrade to Tractus-X EDC 0.13.0, whose own migrations bring the schema to the expected state.
- The secrets in the vault are not part of this. EDC 1.0 also has settings per participant context.

## How to run it

Work on a copy of the database, with the old connector stopped.

1. Move the old tables out of the way: `ALTER SCHEMA public RENAME TO tx013; CREATE SCHEMA public;`
2. Create the new schema with the image `ghcr.io/eclipse-edc/controlplane-migrations:1.0.0`.
3. Create the list of partners: `CREATE TABLE bpn_did (bpn varchar PRIMARY KEY, did varchar NOT NULL);` and fill it, for
   example from BDRS.
4. Copy the data. `ctx` is the `edc.participant.context.id` of the old connector:

   ```bash
   psql -v ON_ERROR_STOP=1 -v old=tx013 -v ctx=<participant context id> -f tractusx-edc-0.13-to-edc-1.0.sql
   ```

5. Create the participant context with the same id in EDC 1.0 (Management API v5), then compare the counts the script
   prints.

The script only reads the old schema, runs in one transaction and refuses a second run.

## How it was tested

The data comes from the end-to-end tests of Tractus-X EDC at tag 0.13.0 with their PostgreSQL runtime and mock identities:
real negotiations over DSP 2025-1, one retired agreement, one running transfer, Catena-X policies and partner groups. Four
databases were copied (two providers, two consumers). On the richest one the content of assets, policies and agreements was
compared with the original, and every entity was read back through the API.

On 27 Dec both sides of the same agreements were migrated and started as two EDC 1.0.0 control planes, with the identities
and credentials of this stack (IdentityHub, IssuerService) and siglet as the data plane. Ten checks passed:

- catalog: a partner sees the offers its groups and its BPN allow, and no others; this includes a policy with two groups
  and one that excludes groups (`isNoneOf`);
- a new transfer on the copied agreement starts on both sides, and the provider's data plane accepts the access token and
  refuses a forged one;
- a transfer on the retired agreement is refused;
- a new negotiation on a copied offer is finalized, and refused for a partner outside the group.
