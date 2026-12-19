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

import com.azure.core.credential.TokenCredential;
import com.azure.core.http.HttpClient;
import com.azure.core.http.jdk.httpclient.JdkHttpClientBuilder;
import com.azure.identity.DefaultAzureCredentialBuilder;
import com.azure.storage.blob.BlobContainerClient;
import com.azure.storage.blob.BlobServiceClient;
import com.azure.storage.blob.BlobServiceClientBuilder;
import com.azure.storage.common.StorageSharedKeyCredential;
import com.azure.storage.file.datalake.DataLakeServiceClient;
import com.azure.storage.file.datalake.DataLakeServiceClientBuilder;

import java.util.Optional;
import java.util.function.Function;

/**
 * Builds the Azure SDK clients of a {@link AzureLocation}. The credential is, in this order: the SAS token of the
 * location (a destination or source the other party granted), the account key the data plane's vault holds for the
 * account, or Microsoft Entra ID through {@code DefaultAzureCredential} (managed identity, workload identity,
 * environment), which needs the Storage Blob Data roles on the account.
 */
public class AzureStorageClients {

    private final Function<String, Optional<String>> accountKeys;
    private final HttpClient httpClient = new JdkHttpClientBuilder().build();
    private TokenCredential tokenCredential;

    /**
     * @param accountKeys the account key of a storage account, if the data plane has one
     */
    public AzureStorageClients(Function<String, Optional<String>> accountKeys) {
        this.accountKeys = accountKeys;
    }

    public BlobServiceClient blobService(AzureLocation location) {
        var builder = new BlobServiceClientBuilder().endpoint(location.blobServiceUrl()).httpClient(httpClient);
        if (location.sasToken() != null) {
            return builder.sasToken(location.sasToken()).buildClient();
        }
        var key = accountKeys.apply(location.account());
        if (key.isPresent()) {
            return builder.credential(new StorageSharedKeyCredential(location.account(), key.get())).buildClient();
        }
        return builder.credential(tokenCredential()).buildClient();
    }

    public BlobContainerClient container(AzureLocation location) {
        return blobService(location).getBlobContainerClient(location.container());
    }

    /**
     * The ADLS Gen2 client of the account, with the data plane's own credential; for directory SAS tokens.
     */
    public DataLakeServiceClient dataLakeService(AzureLocation location) {
        var builder = new DataLakeServiceClientBuilder().endpoint(location.dfsServiceUrl()).httpClient(httpClient);
        var key = accountKeys.apply(location.account());
        if (key.isPresent()) {
            return builder.credential(new StorageSharedKeyCredential(location.account(), key.get())).buildClient();
        }
        return builder.credential(tokenCredential()).buildClient();
    }

    /**
     * Whether the data plane signs SAS tokens of the account with the account key; otherwise it uses a user
     * delegation key, which needs an Entra ID credential.
     */
    public boolean hasAccountKey(AzureLocation location) {
        return accountKeys.apply(location.account()).isPresent();
    }

    public StorageSharedKeyCredential sharedKey(AzureLocation location) {
        return accountKeys.apply(location.account())
                .map(key -> new StorageSharedKeyCredential(location.account(), key))
                .orElseThrow(() -> new IllegalStateException("no account key for " + location.account()));
    }

    private synchronized TokenCredential tokenCredential() {
        if (tokenCredential == null) {
            tokenCredential = new DefaultAzureCredentialBuilder().httpClient(httpClient).build();
        }
        return tokenCredential;
    }
}
