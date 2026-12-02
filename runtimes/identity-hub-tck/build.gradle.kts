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

// IdentityHub as the official DCP TCK sees it: the same IdentityHub modules as :identity-hub, but in memory (no SQL,
// no HashiCorp Vault, no super-user seed), with the hooks IdentityHub's own TCK tests install
// (e2e-tests/tck-tests at v1.0.0-RC8): the TCK's scope format, and the credential request the TCK's credentials
// answer, so the Storage API accepts them. Never part of the stack; docker-compose.dcp-tck.yml / dcp-tck.sh only.
dependencies {
    implementation(libs.edc.ih.spi)
    implementation(libs.edc.ih.holder.request.spi)
    implementation(libs.edc.spi.ih.participantcontext)
    // the BOM on the compile path too: the DID document's Service type
    implementation(libs.edc.bom.identityhub)
    runtimeOnly(libs.edc.monitor.console)
    runtimeOnly(libs.bouncyCastle.bcprov)
}
