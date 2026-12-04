#!/usr/bin/env bash
#  Copyright (c) 2026 Contributors to the Eclipse Foundation
#
#  See the NOTICE file(s) distributed with this work for additional
#  information regarding copyright ownership.
#
#  This program and the accompanying materials are made available under the
#  terms of the Apache License, Version 2.0 which is available at
#  https://www.apache.org/licenses/LICENSE-2.0.
#
#  SPDX-License-Identifier: Apache-2.0
#
# The Industry Core Hub journey on the EDC 1.0 stack, through ICHub's own API (needs ./stack.sh up and ./ichub.sh up):
#
#   provider (Bob, BPNL...01)  Bob himself and Alice as business partners -> catalog part -> share with Alice: twin, 3 aspects and the
#                              registry and submodel offers on the EDC 1.0 provider
#   consumer (Alice's side)    discover Bob's registries (discovery-mock -> connector discovery -> catalog by dct:type)
#                              -> find the twin by part number -> read its submodels (contracts over EDC 1.0)
#
# Prints one line per check and exits non-zero when one fails.
set -uo pipefail
API=${ICHUB_API:-http://localhost:19800/v1}
BOB=BPNL000000000001
ALICE=BPNL000000000002
RUN=$(date +%s | tail -c 6)
PART="ICH-PART-$RUN"
FAILED=0

check() { # name, condition (python expression over `r`), json
  if python3 -c "import json,sys; r=json.loads(sys.argv[1]); sys.exit(0 if ($2) else 1)" "$3" 2>/dev/null; then
    printf '  \033[32m✓\033[0m %s\n' "$1"
  else
    printf '  \033[31m✗\033[0m %s\n' "$1"; echo "    ${3:0:400}"; FAILED=$((FAILED + 1))
  fi
}
post() { curl -s -m 300 -H 'Content-Type: application/json' -X POST "$API$1" -d "$2"; }

printf '\033[1mprovider: Bob shares %s with Alice\033[0m\n' "$PART"
# Bob in his own partner table, as "Bob (self)" like Caesar's ICHub: get_connector_info names him from it.
post /partner-management/business-partner "{\"bpnl\":\"$BOB\",\"name\":\"Bob (self)\"}" >/dev/null # 500 when he exists already
r=$(curl -s "$API/partner-management/business-partner/$BOB")
check "business partner Bob (self)" "r.get('bpnl') == '$BOB'" "$r"
post /partner-management/business-partner "{\"bpnl\":\"$ALICE\",\"name\":\"Alice\"}" >/dev/null # 500 when she exists already
r=$(curl -s "$API/partner-management/business-partner/$ALICE")
check "business partner Alice" "r.get('bpnl') == '$ALICE'" "$r"
r=$(post /part-management/catalog-part "{\"manufacturerId\":\"$BOB\",\"manufacturerPartId\":\"$PART\",\"name\":\"Sensor housing $RUN\",\"category\":\"Sensor\"}")
check "catalog part created" "r.get('manufacturerPartId') == '$PART'" "$r"
r=$(post /share/catalog-part "{\"manufacturerId\":\"$BOB\",\"manufacturerPartId\":\"$PART\",\"businessPartnerNumber\":\"$ALICE\",\"customerPartId\":\"ALICE-$RUN\"}")
check "shared: twin with PartTypeInformation, SingleLevelBomAsPlanned, SingleLevelUsageAsPlanned" \
  "sorted(a['semanticId'].split('#')[1] for a in r['twin']['allAspects']) == ['PartTypeInformation', 'SingleLevelBomAsPlanned', 'SingleLevelUsageAsPlanned']" "$r"

printf '\033[1mconsumer: Alice\047s side finds and reads it\033[0m\n'
curl -s -X DELETE "$API/discover/cache" >/dev/null
r=$(post /discover/registries "{\"counterPartyId\":\"$BOB\"}")
check "Bob's registry found by BPN" "len(r) >= 1 and all(x.get('asset_id') for x in r)" "$r"
r=$(post /discover/shells "{\"counterPartyId\":\"$BOB\",\"querySpec\":[{\"name\":\"manufacturerPartId\",\"value\":\"$PART\"}]}")
# one result per registry offer: the same registry may be offered more than once (e.g. by the CX-0126 seed)
check "twin found by part number" "r.get('shellsFound', 0) >= 1 and len({s['id'] for s in r['shellDescriptors']}) == 1" "$r"
check "Alice sees the customerPartId shared with her" \
  "{(a['name'], a['value']) for a in r['shellDescriptors'][0]['specificAssetIds']} >= {('manufacturerPartId', '$PART'), ('customerPartId', 'ALICE-$RUN'), ('digitalTwinType', 'PartType')}" "$r"
SHELL_ID=$(python3 -c "import json,sys; print(json.loads(sys.argv[1])['shellDescriptors'][0]['id'])" "$r" 2>/dev/null)

GOVERNANCE=$(python3 - <<'EOF'
import json
policy = {"permission": [{"action": "use", "constraint": [{"and": [
    {"leftOperand": "FrameworkAgreement", "operator": "eq", "rightOperand": "DataExchangeGovernance:1.0"},
    {"leftOperand": "Membership", "operator": "eq", "rightOperand": "active"},
    {"leftOperand": "UsagePurpose", "operator": "isAnyOf", "rightOperand": "cx.core.industrycore:1"}]}]}]}
aspects = ["urn:samm:io.catenax.part_type_information:1.0.0#PartTypeInformation",
           "urn:samm:io.catenax.single_level_bom_as_planned:3.0.0#SingleLevelBomAsPlanned",
           "urn:samm:io.catenax.single_level_usage_as_planned:3.0.0#SingleLevelUsageAsPlanned"]
print(json.dumps({a: [policy] for a in aspects}))
EOF
)
r=$(post /discover/shell/submodels "{\"counterPartyId\":\"$BOB\",\"id\":\"$SHELL_ID\",\"governance\":$GOVERNANCE}")
check "3 submodels read over EDC 1.0" "sum(1 for v in r['submodelDescriptors'].values() if v.get('status') == 'success') == 3 and len(r['submodels']) == 3" "$r"
check "PartTypeInformation carries the part number" \
  "any(v.get('partTypeInformation', {}).get('manufacturerPartId') == '$PART' for v in r['submodels'].values())" "$r"
check "all three aspects belong to the shared twin (same catenaXId)" "len({v.get('catenaXId') for v in r['submodels'].values()}) == 1" "$r"

echo
if [ "$FAILED" -eq 0 ]; then
  printf '\033[1;32mICHub journey on EDC 1.0: all checks passed (part %s)\033[0m\n' "$PART"
else
  printf '\033[1;31mICHub journey on EDC 1.0: %s check(s) failed (part %s)\033[0m\n' "$FAILED" "$PART"
fi
exit "$FAILED"
