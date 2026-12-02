# feat(backend): allow http connector endpoints for local test stacks

## WHAT

`provider.connector.require_https` (default `true`). With `true`, nothing changes: the submodel `href` and the DSP
endpoint written into the registry must be https. With `false`, http is accepted too. The key is documented in
`config/configuration.yml`, and three unit tests cover both settings.

## WHY

Local test stacks (Docker Compose, kind) usually speak plain http between the connector and the registry. ICHub refused
to register a twin there ("Generated href URL is malformed").

## FURTHER NOTES

The Helm chart is unchanged: production keeps the default. Should the chart offer the key as well?
