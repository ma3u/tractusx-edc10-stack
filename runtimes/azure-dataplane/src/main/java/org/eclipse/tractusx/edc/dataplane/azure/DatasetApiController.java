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

import jakarta.ws.rs.Consumes;
import jakarta.ws.rs.DELETE;
import jakarta.ws.rs.GET;
import jakarta.ws.rs.HeaderParam;
import jakarta.ws.rs.NotAuthorizedException;
import jakarta.ws.rs.NotFoundException;
import jakarta.ws.rs.PUT;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.PathParam;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.core.Response;

import java.security.MessageDigest;
import java.util.Map;
import java.util.TreeMap;

import static java.nio.charset.StandardCharsets.UTF_8;

/**
 * Registers the datasets of the provider data plane: {@code PUT /datasets/{id}} with
 * {@code {"endpointType": "AzureStorage" | "AzureDataLake", "endpoint": "<container URL>/<blob or folder>"}}.
 * Protected with the API key of {@code x-api-key}.
 */
@Path("/datasets")
@Consumes("application/json")
@Produces("application/json")
public class DatasetApiController {

    private final DatasetRegistry registry;
    private final byte[] apiKey;

    public DatasetApiController(DatasetRegistry registry, String apiKey) {
        this.registry = registry;
        this.apiKey = apiKey.getBytes(UTF_8);
    }

    @PUT
    @Path("/{id}")
    public Response put(@HeaderParam("x-api-key") String key, @PathParam("id") String id, DatasetEntry entry) {
        authorize(key);
        if (entry == null || entry.endpoint() == null) {
            return Response.status(400).entity(Map.of("error", "endpointType and endpoint are required")).build();
        }
        try {
            var type = entry.endpointType() == null ? AzureLocation.AZURE_STORAGE : entry.endpointType();
            var location = AzureLocation.parse(type, entry.endpoint(), null);
            if (location.sasToken() != null) {
                return Response.status(400).entity(Map.of("error", "no SAS token in a dataset endpoint")).build();
            }
            registry.put(id, location);
            return Response.ok(DatasetEntry.of(location)).build();
        } catch (IllegalArgumentException e) {
            return Response.status(400).entity(Map.of("error", e.getMessage())).build();
        }
    }

    @GET
    public Map<String, DatasetEntry> list(@HeaderParam("x-api-key") String key) {
        authorize(key);
        var result = new TreeMap<String, DatasetEntry>();
        registry.all().forEach((id, location) -> result.put(id, DatasetEntry.of(location)));
        return result;
    }

    @GET
    @Path("/{id}")
    public DatasetEntry get(@HeaderParam("x-api-key") String key, @PathParam("id") String id) {
        authorize(key);
        return registry.get(id).map(DatasetEntry::of).orElseThrow(() -> new NotFoundException("unknown dataset " + id));
    }

    @DELETE
    @Path("/{id}")
    public Response delete(@HeaderParam("x-api-key") String key, @PathParam("id") String id) {
        authorize(key);
        return registry.remove(id) ? Response.noContent().build() : Response.status(404).build();
    }

    private void authorize(String key) {
        if (key == null || !MessageDigest.isEqual(apiKey, key.getBytes(UTF_8))) {
            throw new NotAuthorizedException("x-api-key");
        }
    }

    /**
     * A dataset as the API and the dataset file write it.
     */
    public record DatasetEntry(String endpointType, String endpoint) {
        static DatasetEntry of(AzureLocation location) {
            return new DatasetEntry(location.endpointType(), location.endpoint());
        }
    }
}
