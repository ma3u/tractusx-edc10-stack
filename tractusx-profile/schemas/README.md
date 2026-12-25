# JSON schemas of the profile

EDC 1.0.0 validates Management API requests against JSON schemas, and more schemas can be added by configuration
(`edc.mgmt.api.schema.<group>.*`, see [profile.env](../profile.env)).

- `cx-policy/`: the Catena-X policy rules, copied unchanged from
  [eclipse-tractusx/tractusx-edc](https://github.com/eclipse-tractusx/tractusx-edc/tree/53862d1c/edc-extensions/cx-policy/src/main/resources/jsonschema/cx-policy)
  at `53862d1c` (Apache-2.0, `cx-policy/LICENSE`).
- `policy-definition-schema.json`: applies them to the policy of a `PolicyDefinition`.
- `contract-definition-asset-selector-schema.json`: optional, refuses contract definitions without an asset selector.
