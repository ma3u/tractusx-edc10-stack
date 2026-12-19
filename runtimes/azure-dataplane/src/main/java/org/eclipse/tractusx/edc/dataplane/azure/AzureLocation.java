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

import org.eclipse.dataplane.domain.DataAddress;
import org.eclipse.dataplane.domain.DataAddress.EndpointProperty;

import java.net.URI;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import java.util.regex.Pattern;

/**
 * A place in Azure Storage: a blob, or a folder (blob name prefix, or ADLS Gen2 directory) in a container (file system).
 * <p>
 * Two endpoint types share it. {@code AzureStorage} names the place with a Blob service URL
 * ({@code https://<account>.blob.core.windows.net/<container>/<path>}), {@code AzureDataLake} with an ADLS Gen2 URL
 * ({@code https://<account>.dfs.core.windows.net/<filesystem>/<path>}). Both are read and written through the Blob API,
 * which works on accounts with a hierarchical namespace too (multi-protocol access), so data can move between the two
 * types. Endpoints of emulators and custom domains are path style: {@code http://azurite:10000/<account>/<container>/<path>}.
 *
 * @param endpointType {@link #AZURE_STORAGE} or {@link #AZURE_DATA_LAKE}
 * @param blobServiceUrl the Blob service endpoint of the account, without container
 * @param account the storage account
 * @param container the container (file system)
 * @param path blob name or folder, without leading and trailing slash; empty for the whole container
 * @param sasToken a SAS token that grants access, or null when the data plane's own credential is used
 */
public record AzureLocation(String endpointType, String blobServiceUrl, String account, String container, String path,
                            String sasToken) {

    public static final String AZURE_STORAGE = "AzureStorage";
    public static final String AZURE_DATA_LAKE = "AzureDataLake";
    public static final String AUTHORIZATION = "authorization";
    public static final String AUTH_TYPE = "authType";
    public static final String AUTH_TYPE_SAS = "sas";
    public static final String PATH_TYPE = "pathType";

    private static final Pattern SERVICE_HOST = Pattern.compile("^([a-z0-9]+)\\.(blob|dfs)\\.(.+)$");

    public AzureLocation {
        Objects.requireNonNull(endpointType, "endpointType");
        if (!AZURE_STORAGE.equals(endpointType) && !AZURE_DATA_LAKE.equals(endpointType)) {
            throw new IllegalArgumentException("unsupported endpoint type " + endpointType);
        }
        if (container == null || container.isBlank()) {
            throw new IllegalArgumentException("an Azure endpoint needs a container (file system)");
        }
        path = trim(path);
    }

    /**
     * Parses an endpoint URL; a SAS token in its query string is taken as the credential.
     */
    public static AzureLocation parse(String endpointType, String endpoint, String sasToken) {
        var uri = URI.create(Objects.requireNonNull(endpoint, "endpoint"));
        if (uri.getScheme() == null || uri.getHost() == null) {
            throw new IllegalArgumentException("not an absolute URL: " + endpoint);
        }
        var port = uri.getPort() == -1 ? "" : ":" + uri.getPort();
        var segments = new ArrayList<>(List.of(trim(uri.getPath()).split("/")));
        segments.removeIf(String::isEmpty);
        var matcher = SERVICE_HOST.matcher(uri.getHost());
        String account;
        String serviceUrl;
        if (matcher.matches()) {
            account = matcher.group(1);
            serviceUrl = uri.getScheme() + "://" + account + ".blob." + matcher.group(3) + port;
        } else {
            if (segments.isEmpty()) {
                throw new IllegalArgumentException("a path-style endpoint names the account first: " + endpoint);
            }
            account = segments.remove(0);
            serviceUrl = uri.getScheme() + "://" + uri.getHost() + port + "/" + account;
        }
        if (segments.isEmpty()) {
            throw new IllegalArgumentException("the endpoint names no container: " + endpoint);
        }
        var container = segments.remove(0);
        var sas = sasToken != null ? sasToken : uri.getRawQuery();
        return new AzureLocation(endpointType, serviceUrl, account, container, String.join("/", segments), sas);
    }

    /**
     * Reads a Data Plane Signaling DataAddress of type {@code AzureStorage} or {@code AzureDataLake}.
     */
    public static AzureLocation of(DataAddress address) {
        Objects.requireNonNull(address, "the data flow has no DataAddress");
        String sas = null;
        if (address.endpointProperties() != null) {
            for (var property : address.endpointProperties()) {
                if (AUTHORIZATION.equals(property.name())) {
                    sas = property.value();
                }
            }
        }
        return parse(address.endpointType(), address.endpoint(), sas);
    }

    /**
     * The endpoint URL of this place in the form of its endpoint type (Blob or dfs host), without credential.
     */
    public String endpoint() {
        var base = AZURE_DATA_LAKE.equals(endpointType) ? dfsServiceUrl() : blobServiceUrl;
        return base + "/" + container + (path.isEmpty() ? "" : "/" + path);
    }

    /**
     * The ADLS Gen2 (dfs) endpoint of the account; the Blob endpoint for path-style (emulator) endpoints.
     */
    public String dfsServiceUrl() {
        var uri = URI.create(blobServiceUrl);
        var matcher = SERVICE_HOST.matcher(uri.getHost());
        if (!matcher.matches()) {
            return blobServiceUrl;
        }
        var port = uri.getPort() == -1 ? "" : ":" + uri.getPort();
        return uri.getScheme() + "://" + account + ".dfs." + matcher.group(3) + port;
    }

    public AzureLocation withSasToken(String token) {
        return new AzureLocation(endpointType, blobServiceUrl, account, container, path, token);
    }

    public AzureLocation withPath(String newPath) {
        return new AzureLocation(endpointType, blobServiceUrl, account, container, newPath, sasToken);
    }

    public AzureLocation withEndpointType(String type) {
        return new AzureLocation(type, blobServiceUrl, account, container, path, sasToken);
    }

    /**
     * This place as a DataAddress for the other party; the SAS token goes into the {@code authorization} property.
     */
    public DataAddress toDataAddress(boolean directory) {
        var properties = new ArrayList<EndpointProperty>();
        if (sasToken != null) {
            properties.add(new EndpointProperty("string", AUTHORIZATION, sasToken));
            properties.add(new EndpointProperty("string", AUTH_TYPE, AUTH_TYPE_SAS));
        }
        properties.add(new EndpointProperty("string", PATH_TYPE, directory ? "directory" : "file"));
        return new DataAddress(endpointType, endpoint(), properties);
    }

    @Override
    public String toString() {
        // never print the SAS token
        return endpointType + " " + endpoint() + (sasToken != null ? " (SAS)" : "");
    }

    static String trim(String value) {
        if (value == null) {
            return "";
        }
        var result = value.trim();
        while (result.startsWith("/")) {
            result = result.substring(1);
        }
        while (result.endsWith("/")) {
            result = result.substring(0, result.length() - 1);
        }
        return result;
    }
}
