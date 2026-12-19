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

import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ConcurrentHashMap;

/**
 * The datasets this data plane serves: dataset id (the asset id the control plane sends as {@code datasetId}) to the
 * Azure location of its data. In Data Plane Signaling the control plane sends no source address, the data plane owns
 * this mapping. Held in memory, filled from a JSON file at start and through the dataset API.
 */
public class DatasetRegistry {

    private final Map<String, AzureLocation> datasets = new ConcurrentHashMap<>();

    public void put(String datasetId, AzureLocation location) {
        if (location.sasToken() != null) {
            throw new IllegalArgumentException("a dataset uses the data plane's own credential, not a SAS token");
        }
        datasets.put(datasetId, location);
    }

    public Optional<AzureLocation> get(String datasetId) {
        return Optional.ofNullable(datasetId).map(datasets::get);
    }

    public boolean remove(String datasetId) {
        return datasets.remove(datasetId) != null;
    }

    public Map<String, AzureLocation> all() {
        return Map.copyOf(datasets);
    }
}
