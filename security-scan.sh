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
# Scans every image of the stack and the jars it runs with trivy (vulnerabilities), and prints CRITICAL/HIGH counts
# and every CRITICAL finding. Raw JSON goes to ../security/edc10-stack-<date>/ (outside git). See SECURITY.md.
#
#   ./security-scan.sh
set -euo pipefail
cd "$(dirname "$0")"

OUT="../security/edc10-stack-$(date +%Y-%m-%d)/current"
rm -rf "$OUT" && mkdir -p "$OUT"
export DOCKER_HOST
DOCKER_HOST=$(docker context inspect orbstack --format '{{.Endpoints.docker.Host}}')

docker --context orbstack compose -p tractus-x-edc-1-0 --profile connectors --profile tck --profile ichub build -q >/dev/null
IMAGES=$(docker --context orbstack compose -p tractus-x-edc-1-0 --profile connectors --profile tck --profile ichub config --images | sort -u)
JARS="jars/${CONNECTOR_JAR:-edc-controlplane-postgresql-hashicorp-vault.jar} jars/bdrs-server-memory.jar runtimes/identity-hub/build/libs/identity-hub.jar runtimes/issuerservice/build/libs/issuerservice.jar"

for image in $IMAGES tx-testlab-neptune:local; do
  trivy image -q --scanners vuln --format json -o "$OUT/image_$(echo "$image" | tr '/:' '__').json" "$image"
done
for jar in $JARS; do
  trivy rootfs -q --scanners vuln --format json -o "$OUT/jar_$(basename "$jar" .jar).json" "$jar"
done

python3 - "$OUT" <<'EOF'
import glob, json, os, sys
rows, critical = [], []
for f in sorted(glob.glob(sys.argv[1] + "/*.json")):
    name = os.path.basename(f)[:-5]
    found = {"CRITICAL": set(), "HIGH": set()}
    for result in json.load(open(f)).get("Results") or []:
        for v in result.get("Vulnerabilities") or []:
            if v["Severity"] in found:
                found[v["Severity"]].add((v["VulnerabilityID"], v["PkgName"], v.get("InstalledVersion"), v.get("FixedVersion") or "-"))
    rows.append((name, len(found["CRITICAL"]), len(found["HIGH"])))
    critical += [(name,) + c for c in sorted(found["CRITICAL"])]
print(f"{'target':60} CRIT HIGH")
for name, c, h in rows:
    print(f"{name:60} {c:4} {h:4}")
print("\nCRITICAL findings:" if critical else "\nno CRITICAL findings")
for c in critical:
    print("  " + " | ".join(map(str, c)))
EOF
