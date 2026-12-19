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

import com.azure.core.util.BinaryData;
import com.azure.storage.blob.BlobServiceClientBuilder;
import com.azure.storage.blob.models.BlobHttpHeaders;
import com.azure.storage.blob.models.BlobItem;
import com.azure.storage.blob.models.BlobStorageException;
import com.azure.storage.blob.options.BlobParallelUploadOptions;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.testcontainers.containers.GenericContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

import java.time.Clock;
import java.time.Duration;
import java.util.Optional;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/**
 * Against Azurite, the Azure Storage emulator. Its account key is the published development key, not a secret.
 */
@Testcontainers
class AzureStorageServiceTest {

    static final String ACCOUNT = "devstoreaccount1";
    static final String KEY = "Eby8vdM02xNOcqFlqUwJPLlmEtlCDXJ1OUzFT50uSRZ6IFsuFq2UVErCz4I6tq/K1SZFPTOtr/KBHBeksoGMGw==";

    @Container
    static final GenericContainer<?> AZURITE = new GenericContainer<>("mcr.microsoft.com/azure-storage/azurite:3.35.0")
            .withCommand("azurite-blob", "--blobHost", "0.0.0.0", "--skipApiVersionCheck", "--loose")
            .withExposedPorts(10000);

    private final AzureStorageClients clients = new AzureStorageClients(account -> ACCOUNT.equals(account) ? Optional.of(KEY) : Optional.empty());
    private final AzureStorageService service = new AzureStorageService(clients, Duration.ofMinutes(10), Clock.systemUTC());
    private String source;
    private String target;

    static String serviceUrl() {
        return "http://%s:%d/%s".formatted(AZURITE.getHost(), AZURITE.getMappedPort(10000), ACCOUNT);
    }

    static AzureLocation location(String container, String path) {
        return AzureLocation.parse("AzureStorage", serviceUrl() + "/" + container + "/" + path, null);
    }

    @BeforeEach
    void setUp() {
        source = "src-" + UUID.randomUUID();
        target = "dst-" + UUID.randomUUID();
        var container = clients.container(location(source, ""));
        container.create();
        upload(container.getBlobClient("parts/bom.json"), "{\"bom\":1}", "application/json");
        upload(container.getBlobClient("parts/sub/a.csv"), "a,b\n1,2\n", "text/csv");
        upload(container.getBlobClient("other.txt"), "other", "text/plain");
    }

    @Test
    void copiesFileIntoFolder_keepingNameAndContentType() {
        clients.container(location(target, "")).create();

        var written = service.copy(location(source, "parts/bom.json"), location(target, "in/flow-1"), true, () -> false);

        assertThat(written).containsExactly("in/flow-1/bom.json");
        var blob = clients.container(location(target, "")).getBlobClient("in/flow-1/bom.json");
        assertThat(blob.downloadContent().toString()).isEqualTo("{\"bom\":1}");
        assertThat(blob.getProperties().getContentType()).isEqualTo("application/json");
    }

    @Test
    void copiesFolder_keepingRelativeNames() {
        clients.container(location(target, "")).create();

        var written = service.copy(location(source, "parts"), location(target, "x"), true, () -> false);

        assertThat(written).containsExactlyInAnyOrder("x/bom.json", "x/sub/a.csv");
        assertThat(clients.container(location(target, "")).listBlobs().stream().map(BlobItem::getName))
                .containsExactlyInAnyOrder("x/bom.json", "x/sub/a.csv");
    }

    @Test
    void failsOnEmptyFolder_andOnFolderToFile() {
        clients.container(location(target, "")).create();
        assertThatThrownBy(() -> service.copy(location(source, "missing"), location(target, ""), true, () -> false))
                .hasMessageContaining("no data");
        assertThatThrownBy(() -> service.copy(location(source, "parts"), location(target, "f.json"), false, () -> false))
                .hasMessageContaining("single blob");
    }

    @Test
    void stopsWhenCancelled() {
        clients.container(location(target, "")).create();
        assertThatThrownBy(() -> service.copy(location(source, "parts"), location(target, ""), true, () -> true))
                .hasMessageContaining("terminated");
    }

    @Test
    void readAccessToFile_readsOnlyThatBlob() {
        var file = location(source, "parts/bom.json");
        assertThat(service.isFile(file)).isTrue();

        var access = service.readAccess(file, true);

        var sasBlob = new BlobServiceClientBuilder().endpoint(access.blobServiceUrl()).sasToken(access.sasToken()).buildClient()
                .getBlobContainerClient(source);
        assertThat(sasBlob.getBlobClient("parts/bom.json").downloadContent().toString()).isEqualTo("{\"bom\":1}");
        assertThatThrownBy(() -> sasBlob.getBlobClient("other.txt").downloadContent()).isInstanceOf(BlobStorageException.class);
        assertThatThrownBy(() -> sasBlob.getBlobClient("parts/bom.json").upload(BinaryData.fromString("x"), true))
                .isInstanceOf(BlobStorageException.class);
    }

    @Test
    void readAccessToFolder_listsAndReads_butDoesNotWrite() {
        var folder = location(source, "parts");
        assertThat(service.isFile(folder)).isFalse();

        var access = service.readAccess(folder, false);

        // the consumer side copies with nothing but the SAS
        clients.container(location(target, "")).create();
        var written = service.copy(access, location(target, "pulled"), true, () -> false);
        assertThat(written).containsExactlyInAnyOrder("pulled/bom.json", "pulled/sub/a.csv");
        var sasContainer = new BlobServiceClientBuilder().endpoint(access.blobServiceUrl()).sasToken(access.sasToken()).buildClient()
                .getBlobContainerClient(source);
        assertThatThrownBy(() -> sasContainer.getBlobClient("parts/new.txt").upload(BinaryData.fromString("x"), true))
                .isInstanceOf(BlobStorageException.class);
    }

    @Test
    void writeAccess_createsContainer_andOnlyWrites() {
        var destination = service.writeAccess(location(target, "flow-2"));

        // the provider side pushes with nothing but the SAS
        var written = service.copy(location(source, "parts/bom.json"), destination, true, () -> false);
        assertThat(written).containsExactly("flow-2/bom.json");
        var sasContainer = new BlobServiceClientBuilder().endpoint(destination.blobServiceUrl()).sasToken(destination.sasToken()).buildClient()
                .getBlobContainerClient(target);
        assertThatThrownBy(() -> sasContainer.getBlobClient("flow-2/bom.json").downloadContent()).isInstanceOf(BlobStorageException.class);
        assertThatThrownBy(() -> sasContainer.listBlobs().stream().count()).isInstanceOf(BlobStorageException.class);
    }

    private static void upload(com.azure.storage.blob.BlobClient blob, String content, String contentType) {
        var data = BinaryData.fromString(content);
        blob.uploadWithResponse(new BlobParallelUploadOptions(data).setHeaders(new BlobHttpHeaders().setContentType(contentType)), null, null);
    }
}
