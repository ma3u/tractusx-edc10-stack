-- Copies the data of a Tractus-X EDC 0.13.0 control plane into the schema of Eclipse EDC 1.0.0.
-- A proof of concept: run it on a copy of the database, see README.md.
--
--   psql -v ON_ERROR_STOP=1 -v old=tx013 -v ctx=<participant context id> -f tractusx-edc-0.13-to-edc-1.0.sql
--
--   old   schema with the 0.13.0 tables; only read
--   ctx   edc.participant.context.id of the 0.13.0 connector, also the id of the participant context in 1.0
--
-- The 1.0.0 tables are in the first schema of the search path (default: public), created by the image
-- controlplane-migrations:1.0.0. The table bpn_did (bpn, did) names the DID of every BPN that is in a partner group.

BEGIN;

-- nothing may be migrated twice, and nothing may be dropped silently
SELECT set_config('mig.ctx', :'ctx', true), set_config('mig.old', :'old', true) \g /dev/null
DO $$
DECLARE o text := current_setting('mig.old'); c text := current_setting('mig.ctx'); n bigint;
BEGIN
    SELECT count(*) INTO n FROM edc_asset WHERE participant_context_id = c;
    IF n > 0 THEN RAISE EXCEPTION 'participant context % has % assets already: migrated before?', c, n; END IF;
    EXECUTE format('SELECT count(*) FROM %I.edc_asset WHERE participant_context_id IS DISTINCT FROM %L', o, c) INTO n;
    IF n > 0 THEN RAISE EXCEPTION '% assets belong to another participant context than %', n, c; END IF;
    EXECUTE format('SELECT count(*) FROM %I.edc_policydefinitions WHERE coalesce(extensible_properties::text, ''{}'') NOT IN (''{}'', ''null'')', o) INTO n;
    IF n > 0 THEN RAISE WARNING '% policy definitions have extensible properties, which EDC 1.0 does not store', n; END IF;
    EXECUTE format('SELECT count(*) FROM %I.edc_contract_negotiation WHERE state NOT IN (1200, 1400)', o) INTO n;
    IF n > 0 THEN RAISE WARNING '% negotiations are neither FINALIZED nor TERMINATED and are not migrated', n; END IF;
    EXECUTE format('SELECT count(*) FROM %I.edc_transfer_process WHERE state NOT IN (800, 850)', o) INTO n;
    IF n > 0 THEN RAISE WARNING '% transfers are neither COMPLETED nor TERMINATED and are not migrated: start them again', n; END IF;
    EXECUTE format('SELECT count(*) FROM %I.edc_contract_agreement WHERE consumer_agent_id NOT LIKE ''did:%%'' OR provider_agent_id NOT LIKE ''did:%%''', o) INTO n;
    IF n > 0 THEN RAISE WARNING '% agreements name a party by BPN (DSP 0.8). EDC 1.0 compares with the DID and refuses transfers on them: negotiate them again', n; END IF;
    EXECUTE format('SELECT count(*) FROM %I.edc_business_partner_group g WHERE NOT EXISTS (SELECT 1 FROM bpn_did b WHERE b.bpn = g.bpn)', o) INTO n;
    IF n > 0 THEN RAISE EXCEPTION '% business partners have no DID in bpn_did: their group policies would stop working', n; END IF;
END $$;

-- Tractus-X EDC 0.13.0 stores an operand with several values as [{"@value": {"valueType": "STRING", "string": "a", ...}}, ...],
-- EDC 1.0 as ["a", ...]. It does not match the old form, so such a policy would decide wrongly: unwrap the values.
-- The consumer of such an offer stores the same list as text: "[{@value={chars=a, string=a, valueType=STRING}}, ...]".
CREATE FUNCTION pg_temp.unwrap_text(s text) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE v text[];
BEGIN
    SELECT array_agg(m[1] ORDER BY n) INTO v
    FROM regexp_matches(s, 'string=(.*?)(?:, valueType=STRING)?\}\}', 'g') WITH ORDINALITY AS x(m, n);
    -- accepted only if the values, written the old way again, give exactly the same text
    IF s IN ((SELECT '[' || string_agg(format('{@value={chars=%s, string=%s, valueType=STRING}}', e, e), ', ' ORDER BY n) || ']'
              FROM unnest(v) WITH ORDINALITY AS x(e, n)),
             (SELECT '[' || string_agg(format('{@value={valueType=STRING, chars=%s, string=%s}}', e, e), ', ' ORDER BY n) || ']'
              FROM unnest(v) WITH ORDINALITY AS x(e, n))) THEN
        RETURN to_jsonb(v);
    END IF;
    RAISE EXCEPTION 'operand in an unknown form: %', left(s, 500);
END $$;
CREATE FUNCTION pg_temp.unwrap(j jsonb) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    IF jsonb_typeof(j) = 'array' THEN
        RETURN coalesce((SELECT jsonb_agg(pg_temp.unwrap(e) ORDER BY n) FROM jsonb_array_elements(j) WITH ORDINALITY AS x(e, n)), '[]');
    ELSIF jsonb_typeof(j) = 'object' THEN
        IF j #>> '{@value,valueType}' = 'STRING' THEN RETURN j #> '{@value,string}'; END IF;
        RETURN coalesce((SELECT jsonb_object_agg(k, pg_temp.unwrap(v)) FROM jsonb_each(j) AS x(k, v)), '{}');
    ELSIF jsonb_typeof(j) = 'string' AND j #>> '{}' LIKE '%{@value=%' THEN
        RETURN pg_temp.unwrap_text(j #>> '{}');
    END IF;
    RETURN j;
END $$;
-- everything else stays as it is, and an unknown form stops the migration
CREATE FUNCTION pg_temp.policy(j json) RETURNS json LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE r json := j;
BEGIN
    IF j::text LIKE '%"@value"%' OR j::text LIKE '%{@value=%' THEN
        r := pg_temp.unwrap(j::jsonb)::json;
        IF r::text LIKE '%"@value"%' THEN RAISE EXCEPTION 'operand in an unknown form: %', left(r::text, 500); END IF;
    END IF;
    RETURN r;
END $$;

INSERT INTO edc_asset (asset_id, created_at, properties, private_properties, data_address, participant_context_id, dataplane_metadata)
SELECT asset_id, coalesce(created_at, 0), properties, private_properties, data_address, participant_context_id, dataplane_metadata
FROM :"old".edc_asset;

INSERT INTO edc_policydefinitions (policy_id, created_at, permissions, prohibitions, duties, profiles, inherits_from, assigner, assignee, target,
                                   policy_type, private_properties, participant_context_id)
SELECT policy_id, coalesce(created_at, 0), pg_temp.policy(permissions), pg_temp.policy(prohibitions), pg_temp.policy(duties), profiles, inherits_from, assigner, assignee, target,
       policy_type, private_properties, participant_context_id
FROM :"old".edc_policydefinitions;

INSERT INTO edc_contract_definitions (created_at, contract_definition_id, access_policy_id, contract_policy_id, assets_selector, private_properties, participant_context_id)
SELECT coalesce(created_at, 0), contract_definition_id, access_policy_id, contract_policy_id, assets_selector, private_properties, participant_context_id
FROM :"old".edc_contract_definitions;

-- the retirement moves from a table of Tractus-X EDC into the agreement; both store epoch seconds
INSERT INTO edc_contract_agreement (agr_id, provider_agent_id, consumer_agent_id, signing_date, start_date, end_date, asset_id, policy,
                                    agr_participant_context_id, agr_agreement_id, claims, retired, retirement_reason, retirement_date)
SELECT a.agr_id, a.provider_agent_id, a.consumer_agent_id, a.signing_date, a.start_date, a.end_date, a.asset_id, pg_temp.policy(a.policy),
       a.agr_participant_context_id, a.agr_agreement_id, a.claims,
       r.contract_agreement_id IS NOT NULL, r.reason, coalesce(r.agreement_retirement_date, 0)
FROM :"old".edc_contract_agreement a
LEFT JOIN :"old".edc_agreement_retirement r ON r.contract_agreement_id IN (a.agr_id, a.agr_agreement_id);

INSERT INTO edc_contract_negotiation (id, created_at, updated_at, correlation_id, counterparty_id, counterparty_address, protocol, type, state,
                                      state_count, state_timestamp, error_detail, agreement_id, contract_offers, callback_addresses, trace_context,
                                      pending, protocol_messages, participant_context_id)
SELECT id, coalesce(created_at, 0), coalesce(updated_at, created_at, 0), correlation_id, counterparty_id, counterparty_address, protocol, type, state,
       state_count, state_timestamp, error_detail, agreement_id, pg_temp.policy(contract_offers), callback_addresses, trace_context,
       pending, protocol_messages, participant_context_id
FROM :"old".edc_contract_negotiation
WHERE state IN (1200, 1400);

-- finished transfers, as history
INSERT INTO edc_transfer_process (transferprocess_id, type, state, state_count, state_time_stamp, created_at, updated_at, trace_context, error_detail,
                                  private_properties, callback_addresses, pending, transfer_type, protocol_messages, data_plane_id, correlation_id,
                                  counter_party_address, protocol, asset_id, contract_id, participant_context_id, dataplane_metadata, data_address_alias, claims)
SELECT transferprocess_id, type, state, state_count, state_time_stamp, coalesce(created_at, 0), coalesce(updated_at, created_at, 0), trace_context, error_detail,
       private_properties::json, callback_addresses, pending, transfer_type, protocol_messages, data_plane_id, correlation_id,
       counter_party_address, protocol, asset_id, contract_id, participant_context_id, dataplane_metadata, data_address_alias, claims
FROM :"old".edc_transfer_process
WHERE state IN (800, 850);

-- business partner groups: 0.13.0 keys them by BPN, 1.0 by the identity of the partner (the DID)
INSERT INTO edc_partner_group (participant_context_id, id, name, created_at)
SELECT DISTINCT :'ctx', g.name, g.name, (extract(epoch FROM now()) * 1000)::bigint
FROM :"old".edc_business_partner_group b, json_array_elements_text(b.groups) AS g(name);

INSERT INTO edc_partner (participant_context_id, id, identity, name, properties, group_ids, created_at)
SELECT :'ctx', b.bpn, d.did, b.bpn, json_build_object('bpn', b.bpn), b.groups, (extract(epoch FROM now()) * 1000)::bigint
FROM :"old".edc_business_partner_group b
JOIN bpn_did d ON d.bpn = b.bpn;

COMMIT;

SELECT * FROM (
    SELECT 1 AS n, 'assets' AS what, (SELECT count(*) FROM :"old".edc_asset) AS before, (SELECT count(*) FROM edc_asset) AS after
    UNION ALL SELECT 2, 'policy definitions', (SELECT count(*) FROM :"old".edc_policydefinitions), (SELECT count(*) FROM edc_policydefinitions)
    UNION ALL SELECT 3, 'contract definitions', (SELECT count(*) FROM :"old".edc_contract_definitions), (SELECT count(*) FROM edc_contract_definitions)
    UNION ALL SELECT 4, 'agreements', (SELECT count(*) FROM :"old".edc_contract_agreement), (SELECT count(*) FROM edc_contract_agreement)
    UNION ALL SELECT 5, 'retired agreements', (SELECT count(*) FROM :"old".edc_agreement_retirement), (SELECT count(*) FROM edc_contract_agreement WHERE retired)
    UNION ALL SELECT 6, 'negotiations', (SELECT count(*) FROM :"old".edc_contract_negotiation), (SELECT count(*) FROM edc_contract_negotiation)
    UNION ALL SELECT 7, 'transfers', (SELECT count(*) FROM :"old".edc_transfer_process), (SELECT count(*) FROM edc_transfer_process)
    UNION ALL SELECT 8, 'partners', (SELECT count(*) FROM :"old".edc_business_partner_group), (SELECT count(*) FROM edc_partner)
) t ORDER BY n;
