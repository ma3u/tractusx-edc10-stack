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

// Azure Blob Storage and ADLS Gen2 data plane for EDC 1.0: a Data Plane Signaling data plane built with the Eclipse
// Dataplane Core SDK (dataplane-sdk-java) on an EDC boot runtime, the way the Minimum Viable Dataspace builds its data
// plane. Transfer types AzureStorage-PUSH/-PULL and AzureDataLake-PUSH/-PULL.
dependencies {
    implementation(libs.edc.boot)
    implementation(libs.edc.runtime.core)
    implementation(libs.edc.http)
    implementation(libs.edc.spi.core)
    implementation(libs.dataplane.sdk.core)
    implementation(libs.dataplane.sdk.jakarta)

    implementation(libs.azure.storage.blob) {
        exclude(group = "com.azure", module = "azure-core-http-netty")
    }
    implementation(libs.azure.storage.datalake) {
        exclude(group = "com.azure", module = "azure-core-http-netty")
    }
    implementation(libs.azure.identity) {
        exclude(group = "com.azure", module = "azure-core-http-netty")
    }
    implementation(libs.azure.http.jdk)

    runtimeOnly(libs.edc.api.observability)
    runtimeOnly(libs.edc.participantcontext.core)
    runtimeOnly(libs.edc.participantcontext.config.core)
    runtimeOnly(libs.edc.configuration.filesystem)
    runtimeOnly(libs.edc.vault.hashicorp)
    runtimeOnly(libs.edc.monitor.console)

    testImplementation(libs.junit.jupiter)
    testRuntimeOnly(libs.junit.launcher)
    testImplementation(libs.assertj)
    testImplementation(libs.testcontainers.junit)
}

tasks.test {
    useJUnitPlatform()
}
