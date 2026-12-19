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

package org.eclipse.tractusx.edc.dataplane.azure;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class AzureLocationTest {

    @Test
    void parsesBlobEndpoint() {
        var location = AzureLocation.parse("AzureStorage", "https://acme.blob.core.windows.net/parts/2026/12/bom.json", null);
        assertThat(location.account()).isEqualTo("acme");
        assertThat(location.blobServiceUrl()).isEqualTo("https://acme.blob.core.windows.net");
        assertThat(location.container()).isEqualTo("parts");
        assertThat(location.path()).isEqualTo("2026/12/bom.json");
        assertThat(location.endpoint()).isEqualTo("https://acme.blob.core.windows.net/parts/2026/12/bom.json");
    }

    @Test
    void parsesDataLakeEndpoint_andKeepsItsForm() {
        var location = AzureLocation.parse("AzureDataLake", "https://acme.dfs.core.windows.net/lake/raw/", null);
        assertThat(location.blobServiceUrl()).isEqualTo("https://acme.blob.core.windows.net");
        assertThat(location.dfsServiceUrl()).isEqualTo("https://acme.dfs.core.windows.net");
        assertThat(location.container()).isEqualTo("lake");
        assertThat(location.path()).isEqualTo("raw");
        assertThat(location.endpoint()).isEqualTo("https://acme.dfs.core.windows.net/lake/raw");
        assertThat(location.withEndpointType("AzureStorage").endpoint()).isEqualTo("https://acme.blob.core.windows.net/lake/raw");
    }

    @Test
    void parsesSovereignCloudEndpoint() {
        var location = AzureLocation.parse("AzureStorage", "https://acme.blob.core.chinacloudapi.cn/parts", null);
        assertThat(location.dfsServiceUrl()).isEqualTo("https://acme.dfs.core.chinacloudapi.cn");
    }

    @Test
    void parsesPathStyleEmulatorEndpoint() {
        var location = AzureLocation.parse("AzureStorage", "http://azurite:10000/devstoreaccount1/incoming", null);
        assertThat(location.account()).isEqualTo("devstoreaccount1");
        assertThat(location.blobServiceUrl()).isEqualTo("http://azurite:10000/devstoreaccount1");
        assertThat(location.container()).isEqualTo("incoming");
        assertThat(location.path()).isEmpty();
        assertThat(location.dfsServiceUrl()).isEqualTo(location.blobServiceUrl());
    }

    @Test
    void takesSasFromQuery_andNeverPrintsIt() {
        var location = AzureLocation.parse("AzureStorage", "https://acme.blob.core.windows.net/parts/a.json?sv=2025&sig=secret", null);
        assertThat(location.sasToken()).isEqualTo("sv=2025&sig=secret");
        assertThat(location.toString()).doesNotContain("secret");
        assertThat(location.endpoint()).doesNotContain("sig=");
        var address = location.toDataAddress(false);
        assertThat(address.endpointProperties()).anySatisfy(p -> {
            assertThat(p.name()).isEqualTo("authorization");
            assertThat(p.value()).isEqualTo("sv=2025&sig=secret");
        });
        assertThat(AzureLocation.of(address)).isEqualTo(location);
    }

    @Test
    void rejectsEndpointWithoutContainer_andUnknownType() {
        assertThatThrownBy(() -> AzureLocation.parse("AzureStorage", "https://acme.blob.core.windows.net/", null))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> AzureLocation.parse("AmazonS3", "https://acme.blob.core.windows.net/c", null))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
