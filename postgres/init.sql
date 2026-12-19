-- Databases of the local Tractus-X EDC 1.0 stack (local test credentials only)
CREATE USER ih WITH PASSWORD 'ih';
CREATE DATABASE identityhub OWNER ih;
CREATE USER issuer WITH PASSWORD 'issuer';
CREATE DATABASE issuer OWNER issuer;
CREATE USER dtr WITH PASSWORD 'dtr';
CREATE DATABASE dtr OWNER dtr;
CREATE USER ichub WITH PASSWORD 'ichub';
CREATE DATABASE ichub OWNER ichub;
\connect issuer
-- Claims of the database attestation the IssuerService reads when it issues the Catena-X credentials
CREATE TABLE custom_attestation_claims (
    holder_id          VARCHAR PRIMARY KEY,
    holder_identifier  VARCHAR NOT NULL,
    member_of          VARCHAR NOT NULL,
    bpn                VARCHAR NOT NULL,
    group_name         VARCHAR NOT NULL,
    use_case           VARCHAR NOT NULL,
    contract_template  VARCHAR NOT NULL,
    contract_version   VARCHAR NOT NULL,
    -- IssuerService 1.0: a database attestation reads only the rows of its own participant context
    participant_context_id VARCHAR NOT NULL DEFAULT 'issuer'
);
ALTER TABLE custom_attestation_claims OWNER TO issuer;
