/*
 * Copyright (c) 2026 Sopra Steria SE - https://www.soprasteria.de/
 * Copyright (c) 2026 Contributors to the Eclipse Foundation
 * Author: Matthias Buchhorn-Roth <matthias.buchhorn@sopra.com>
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

// Extension of the thin Tractus-X image (tractusx-image/): access and contract policies need the right kind of action.
// Everything is compileOnly: the classes are in the upstream image already.
dependencies {
    compileOnly(libs.edc.spi.core)
    compileOnly(libs.edc.spi.controlplane)
    compileOnly(libs.edc.contractdefinition.api.v5)
    compileOnly(libs.edc.policydefinition.api.v5)

    testImplementation(libs.edc.spi.core)
    testImplementation(libs.edc.spi.controlplane)
    testImplementation(libs.junit.jupiter)
    testImplementation(libs.assertj)
    testImplementation(libs.mockito)
    testRuntimeOnly(libs.junit.launcher)
}

tasks.test {
    useJUnitPlatform()
}

// an extension jar, not a launcher: no fat jar (it would overwrite the plain one)
tasks.named("shadowJar") {
    enabled = false
}
