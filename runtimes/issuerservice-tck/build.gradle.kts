/*
 * Copyright (c) 2026 Contributors to the Eclipse Foundation
 *
 * See the NOTICE file(s) distributed with this work for additional
 * information regarding copyright ownership.
 *
 * This program and the accompanying materials are made available under the
 * terms of the Apache License, Version 2.0 which is available at
 * https://www.apache.org/licenses/LICENSE-2.0.
 *
 * SPDX-License-Identifier: Apache-2.0
 */

// IssuerService as the official DCP TCK sees it: the same IssuerService modules as :issuerservice, but in memory (no
// SQL, no HashiCorp Vault, no super-user seed), with what IdentityHub's own issuer TCK test sets up
// (DcpIssuerIssuanceFlowWithDockerTest and e2e-tests/tck-tests/test-attestations at v1.0.0-RC8): the issuer's
// participant context, the TCK's holder, an attestation that always answers, and the two credential definitions the
// TCK asks for. Never part of the stack; docker-compose.dcp-tck.yml / dcp-tck.sh only.
dependencies {
    implementation(libs.edc.issuance.spi)
    implementation(libs.edc.spi.ih.participantcontext)
    // the BOM on the compile path too: holder store, definition services, issuance events and the in-memory store
    implementation(libs.edc.bom.issuerservice)
    // InMemoryIssuanceProcessStore, which TckIssuanceProcessStore extends
    compileOnly(libs.edc.issuerservice.core)
    compileOnly(libs.edc.control.plane.lib)

    runtimeOnly(libs.edc.monitor.console)
    runtimeOnly(libs.bouncyCastle.bcprov)
}
