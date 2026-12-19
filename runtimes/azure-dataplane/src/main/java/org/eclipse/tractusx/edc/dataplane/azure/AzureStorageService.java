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

import com.azure.core.util.Context;
import com.azure.storage.blob.BlobContainerClient;
import com.azure.storage.blob.models.BlobHttpHeaders;
import com.azure.storage.blob.models.BlobListDetails;
import com.azure.storage.blob.models.ListBlobsOptions;
import com.azure.storage.blob.options.BlobParallelUploadOptions;
import com.azure.storage.blob.sas.BlobContainerSasPermission;
import com.azure.storage.blob.sas.BlobSasPermission;
import com.azure.storage.blob.sas.BlobServiceSasSignatureValues;
import com.azure.storage.common.sas.SasProtocol;
import com.azure.storage.file.datalake.sas.DataLakeServiceSasSignatureValues;
import com.azure.storage.file.datalake.sas.PathSasPermission;

import java.time.Clock;
import java.time.Duration;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.List;
import java.util.function.BooleanSupplier;

/**
 * Moves data between Azure Storage locations and issues the SAS tokens of a transfer: read-only for a pull, write-only
 * for the destination of a push. Tokens are short-lived; a SAS cannot be revoked one by one, so terminating a transfer
 * does not end a token that was handed out.
 */
public class AzureStorageService {

    static final String HNS_FOLDER_MARKER = "hdi_isfolder";

    private final AzureStorageClients clients;
    private final Duration sasValidity;
    private final Clock clock;

    public AzureStorageService(AzureStorageClients clients, Duration sasValidity, Clock clock) {
        this.clients = clients;
        this.sasValidity = sasValidity;
        this.clock = clock;
    }

    /**
     * Whether the location names a single blob (file); otherwise it is a folder: a name prefix, an ADLS Gen2
     * directory, or the whole container.
     */
    public boolean isFile(AzureLocation location) {
        return !location.path().isEmpty() && clients.container(location).getBlobClient(location.path()).exists();
    }

    /**
     * Copies a blob or every blob of a folder to the destination; returns the names written.
     *
     * @param destinationIsFolder a single source blob keeps its file name in a destination folder; otherwise the
     *                            destination path is the name of the target blob
     * @param cancelled           checked between blobs, to stop a terminated transfer
     */
    public List<String> copy(AzureLocation source, AzureLocation destination, boolean destinationIsFolder, BooleanSupplier cancelled) {
        var from = clients.container(source);
        var to = clients.container(destination);
        var written = new ArrayList<String>();
        if (isFile(source)) {
            var target = destinationIsFolder ? join(destination.path(), fileName(source.path())) : destination.path();
            if (target.isEmpty()) {
                throw new IllegalArgumentException("the destination names no blob");
            }
            copyBlob(from, source.path(), to, target);
            written.add(target);
            return written;
        }
        if (!destinationIsFolder) {
            throw new IllegalArgumentException("a folder cannot be copied to a single blob: " + destination);
        }
        var prefix = source.path().isEmpty() ? null : source.path() + "/";
        var options = new ListBlobsOptions().setPrefix(prefix).setDetails(new BlobListDetails().setRetrieveMetadata(true));
        for (var item : from.listBlobs(options, null)) {
            if (cancelled.getAsBoolean()) {
                throw new IllegalStateException("transfer terminated after " + written.size() + " blobs");
            }
            var metadata = item.getMetadata();
            if (metadata != null && "true".equalsIgnoreCase(metadata.get(HNS_FOLDER_MARKER))) {
                continue; // a directory of a hierarchical namespace, not data
            }
            var relative = prefix == null ? item.getName() : item.getName().substring(prefix.length());
            var target = join(destination.path(), relative);
            copyBlob(from, item.getName(), to, target);
            written.add(target);
        }
        if (written.isEmpty()) {
            throw new IllegalArgumentException("no data at " + source);
        }
        return written;
    }

    /**
     * The source with a read-only SAS token: a blob SAS for a file, a directory SAS for an ADLS Gen2 directory on an
     * account with a hierarchical namespace, and a container SAS (read, list) for any other folder. A container SAS
     * grants the whole container, so a folder dataset should have a container of its own.
     */
    public AzureLocation readAccess(AzureLocation source, boolean file) {
        var expiry = expiry();
        var container = clients.container(source.withSasToken(null));
        String token;
        if (file) {
            var values = new BlobServiceSasSignatureValues(expiry, new BlobSasPermission().setReadPermission(true))
                    .setProtocol(protocol(source));
            var blob = container.getBlobClient(source.path());
            token = clients.hasAccountKey(source)
                    ? blob.generateSas(values)
                    : blob.generateUserDelegationSas(values, userDelegationKey(source, expiry));
        } else if (AzureLocation.AZURE_DATA_LAKE.equals(source.endpointType()) && !source.path().isEmpty() && hasHierarchicalNamespace(source)) {
            var values = new DataLakeServiceSasSignatureValues(expiry, new PathSasPermission().setReadPermission(true).setListPermission(true))
                    .setProtocol(protocol(source));
            var directory = clients.dataLakeService(source).getFileSystemClient(source.container()).getDirectoryClient(source.path());
            token = clients.hasAccountKey(source)
                    ? directory.generateSas(values)
                    : directory.generateUserDelegationSas(values, clients.dataLakeService(source)
                    .getUserDelegationKey(now(), expiry));
        } else {
            var values = new BlobServiceSasSignatureValues(expiry, new BlobContainerSasPermission().setReadPermission(true).setListPermission(true))
                    .setProtocol(protocol(source));
            token = clients.hasAccountKey(source)
                    ? container.generateSas(values)
                    : container.generateUserDelegationSas(values, userDelegationKey(source, expiry));
        }
        return source.withSasToken(token);
    }

    /**
     * The destination of a push with a write-only SAS token (create, write, add) on its container; creates the
     * container if it does not exist.
     */
    public AzureLocation writeAccess(AzureLocation destination) {
        var expiry = expiry();
        var container = clients.container(destination.withSasToken(null));
        container.createIfNotExists();
        var permission = new BlobContainerSasPermission().setCreatePermission(true).setWritePermission(true).setAddPermission(true);
        var values = new BlobServiceSasSignatureValues(expiry, permission).setProtocol(protocol(destination));
        var token = clients.hasAccountKey(destination)
                ? container.generateSas(values)
                : container.generateUserDelegationSas(values, userDelegationKey(destination, expiry));
        return destination.withSasToken(token);
    }

    private void copyBlob(BlobContainerClient from, String sourceName, BlobContainerClient to, String targetName) {
        var source = from.getBlobClient(sourceName);
        var properties = source.getProperties();
        var headers = new BlobHttpHeaders()
                .setContentType(properties.getContentType())
                .setContentEncoding(properties.getContentEncoding())
                .setContentLanguage(properties.getContentLanguage())
                .setContentDisposition(properties.getContentDisposition());
        try (var in = source.openInputStream()) {
            var options = new BlobParallelUploadOptions(in).setHeaders(headers);
            to.getBlobClient(targetName).uploadWithResponse(options, null, Context.NONE);
        }
    }

    private boolean hasHierarchicalNamespace(AzureLocation location) {
        try {
            return Boolean.TRUE.equals(clients.blobService(location.withSasToken(null)).getAccountInfo().isHierarchicalNamespaceEnabled());
        } catch (RuntimeException e) {
            return false; // emulators and restricted credentials do not answer: treat as flat namespace
        }
    }

    private com.azure.storage.blob.models.UserDelegationKey userDelegationKey(AzureLocation location, OffsetDateTime expiry) {
        return clients.blobService(location.withSasToken(null)).getUserDelegationKey(now(), expiry);
    }

    private SasProtocol protocol(AzureLocation location) {
        return location.blobServiceUrl().startsWith("https:") ? SasProtocol.HTTPS_ONLY : SasProtocol.HTTPS_HTTP;
    }

    private OffsetDateTime now() {
        return OffsetDateTime.now(clock.withZone(ZoneOffset.UTC)).minusMinutes(5); // clock skew
    }

    private OffsetDateTime expiry() {
        return OffsetDateTime.now(clock.withZone(ZoneOffset.UTC)).plus(sasValidity);
    }

    static String fileName(String path) {
        var index = path.lastIndexOf('/');
        return index < 0 ? path : path.substring(index + 1);
    }

    static String join(String folder, String name) {
        var f = AzureLocation.trim(folder);
        return f.isEmpty() ? name : f + "/" + name;
    }
}
