# feat(examples): CX-0126 part type twin, PartTypeInformation and TC-17 cases

## Why

The Industry Core Part Type TCK (`docs/examples/industry-core-part-type-v2.1.1`) checks one thing today: that the DTR
filters by `digitalTwinType` (TC-16). It doesn't yet check the part type twin itself, the PartTypeInformation behind it,
or which specificAssetIds a partner may see. I wrote these cases while testing the Industry Core Hub against my test
stack and have run them there since.

## What

Three new cases next to TC-16, listed in `index.yaml`, and the `.tck` bundle rebuilt:

- **`validate_part_type_twin.yaml`:** the part type twin carries `manufacturerId` (a BPNL), `manufacturerPartId` and
  `digitalTwinType=PartType`, a `urn:uuid` globalAssetId, and a PartTypeInformation submodel descriptor with a
  SUBMODEL-3.0 endpoint that is negotiated over DSP.
- **`validate_part_type_information.yaml`:** negotiates the PartTypeInformation at the asset and DSP endpoint the twin
  names, under an Industry Core usage policy, fetches it at the descriptor's `href`, and checks it against the aspect
  model, the twin's ids and the split between bill of material and usage.
- **`validate_specific_asset_id_visibility.yaml` (TC-17):** every specificAssetId the partner sees is public or
  released to it, and the partner finds the twin by the id released to it.
- `index.yaml` gets the `industry_core_usage_policy` variable (Membership, FrameworkAgreement, UsagePurpose
  `cx.core.industrycore:1`, as the KIT publishes it); `part-type-information` accepts it or `ic_usage_policy`.
- CHANGELOG (Unreleased, Added).

## Testing

- `testlab validate index.yaml`: valid. The committed `.tck` matches a fresh `testlab compile` (only `compiled_at` and
  the checksums differ).
- Unit tests on this branch: 3133 passed, 7 skipped, 1 xfailed.
- All four cases of the TCK pass against my Docker Compose stack with connectors on Eclipse EDC 1.0.0 (PostgreSQL),
  bound as `neptune` from my TestLab fork: 4 passed, 0 failed (21 Dec). The stack and its CI:
  [ma3u/tractusx-edc10-stack](https://github.com/ma3u/tractusx-edc10-stack).
- Earlier I ran them against the Tractus-X 0.12.3 umbrella on my machine; they passed there too.

## Licence: please check

The folder `industry-core-part-type-v2.1.1` is marked `LicenseRef-All-Rights-Reserved`. My three new files carry
`Apache-2.0`, because Sopra Steria contributes under the Apache License 2.0 only. In the files I changed (`index.yaml`,
the `.tck`) I left the existing licence and added the Sopra Steria copyright line. If the new cases should live
somewhere else, or the folder should change its licence, please tell me and I'll adapt the PR.

## AI disclosure

AI disclosure: this change was prepared with AI assistance. I reviewed it and tested it as described above. The files
carry the note `AGENTS.md` asks for.

Since the content is therefore not written 100% by Eclipse contributors,
[TRG 7.03](https://eclipse-tractusx.github.io/docs/release/trg-7/trg-7-03) asks for an IP review by the Eclipse IP Team
before the merge. Could a committer please request it? The PR has 2 commits, +649 lines in 6 files (3 new YAML cases,
`index.yaml`, the `.tck` bundle, CHANGELOG), and adds no dependencies.

Contributed by Sopra Steria under the Apache License 2.0; commits signed off as matthias.buchhorn@sopra.com (ECA on
file).
