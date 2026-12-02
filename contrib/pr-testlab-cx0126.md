# feat(examples): CX-0126 part type twin, PartTypeInformation and TC-17 cases

## WHAT

Three new cases in the Industry Core Part Type TCK (`docs/examples/industry-core-part-type-v2.1.1`), next to TC-16:

- **Part type twin:** `manufacturerId` (BPNL), `manufacturerPartId` and `digitalTwinType=PartType`, a `urn:uuid`
  `globalAssetId`, and a PartTypeInformation descriptor with a `SUBMODEL-3.0` endpoint negotiated over DSP.
- **PartTypeInformation:** negotiated at the asset and DSP endpoint that the twin names, under an Industry Core usage
  policy, fetched at the descriptor's `href`, and checked against the aspect model, the twin's ids and the BoM/usage split.
- **TC-17:** every `specificAssetId` the partner sees is public or released to it, and the partner finds the twin by
  the id released to it.

The `.tck` package is recompiled from the sources.

## WHY

TC-16 checks that the twin can be found; these cases check what CX-0126 requires of the twin and its aspect.

## FURTHER NOTES

- `testlab validate` and `testlab compile` pass with the TestLab on `main`.
- All four cases pass against the 0.12.3 umbrella and against EDC 1.0.0-RC8 connectors.
